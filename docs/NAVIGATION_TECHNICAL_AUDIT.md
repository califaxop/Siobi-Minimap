# Siobi Navigation — Technical Audit (Milestone 1)

> **Revised after review:** the four client limits found here (no durations, no schedules or live
> transport state, no runtime terrain pathfinding, native quest locations possibly empty) are
> accepted constraints. How the design works around them without player surveys is in
> `NAVIGATION_ARCHITECTURE.md` §0, §2a and §5.5.

Starting point: Siobi Minimap 1.1.0 (`main`, commit 3286d74). Target client: WoW Forever 1.60.1.71309
(Interface 16001).

**What this audit is based on**

- The addon's source.
- Blizzard's UI code for build **1.60.1 (71309)**. This comes from the `forever` branch of the
  public mirror Gethe/wow-ui-source (commit e52e9b1). It includes
  `Blizzard_APIDocumentationGenerated`, the client's own description of its API.
- The client data tables (DB2) for build 1.60.1.71309, from wago.tools.

**Nothing below was run in the game.** "Documented" means the client's API documentation lists the
function. "Used by Blizzard" means Forever's own UI code calls it. Neither proves the function behaves
as described on Forever's servers. Every runtime claim is marked **to verify**. Milestone 2 starts
with an in-game probe (§B.10) that checks each one.

---

## A. Existing architecture

### A.1 Files and load order

`SiobiMinimap.toc`:

- **Interface:** 16001.
- **SavedVariables:** `SiobiMinimapDB` (account-wide). There is no per-character table.
- **OptionalDeps:** `Blizzard_HybridMinimap`, `Blizzard_TimeManager`.
- **Load order:**

| Order | File | Lines | Role |
|---|---|---|---|
| 1 | `Core.lua` | 65 | Layout constants (`ns.MAP` 258, `ns.OUTER` 265, `ns.LINE`, `ns.INSET`, `ns.PAD`). Defaults. `ns.Print`, `ns.Try`, the event hub `ns.On`, the slash command. |
| 2 | `Border.lua` | 160 | The frame round the map (`SiobiMinimapFrame`), the dark background, joined-below mode, the public `SiobiMinimap` table (API 4). |
| 3 | `Square.lua` | 557 | Squares Blizzard's own `Minimap`: mask, size, header row, sun, coordinates box, zoom buttons, queue eye, LibDBIcon buttons, corner pings, hooks. |
| 4 | `Probe.lua` | 87 | `/smm probe`: a read-only report in chat. |

Other files:

- `Media/`: `Border.tga`, `Logo.tga`, `Logo-400.png`.
- `tests/run.lua`: offline tests on a mock of the game (lua5.1). They never claim what the client draws.

### A.2 Initialisation

1. **File load.** `Core.lua` creates the event frame. `Border.lua` creates the global
   `SiobiMinimap` table. Nothing else is created until login.
2. **`ADDON_LOADED` (ours).**
   - `Core` creates or reads `SiobiMinimapDB` and fills in **top-level** defaults. The merge is
     shallow: nested tables would not get new keys.
   - `Square` sets `GetMinimapShape = function() return "SQUARE" end` early, so LibDBIcon
     buttons made after us are placed on the square.
3. **`PLAYER_LOGIN`.** If `db.enabled`, `Square.Start()`:
   - `Border.Create(Minimap)`.
   - Hooks, applied after Blizzard's code and changing none of it:
     - `hooksecurefunc` on `MinimapCluster` `Layout`, `UpdateMinimapConfig`,
       `SetHeaderUnderneath` and `SetEditModeScale`.
     - `QueueStatusButton.UpdateDefaultAnchor`.
     - `ZoneTextButton.OnButtonStateChanged`.
     - `Minimap.OnLeave`.
     - `Minimap:HookScript("OnMouseUp")` for pings in the corners.
   - Then `Square.Apply()`, and the LibDBIcon button refresh and housing.
4. **`PLAYER_ENTERING_WORLD`.** `Apply()` runs again. On the first one, buttons are refreshed again.
5. **`ADDON_LOADED` for `Blizzard_HybridMinimap` / `Blizzard_TimeManager`.** Squares the indoor
   map's mask and re-places the header.

### A.3 SavedVariables

`SiobiMinimapDB = { enabled = true, buttonsInMenu = true, housed = { [buttonName] = true } }`.

- Defaults are filled in only where a key is nil. Existing values are never overwritten.
- **Implications for navigation:**
  - Nested navigation settings need a deep defaults merge for the `nav` sub-table only. Existing
    keys stay untouched.
  - Per-character state needs a new `## SavedVariablesPerCharacter:` line in the toc.

### A.4 Events and error handling

- **`ns.On(event, fn)`.** Registers the event once on a shared frame and keeps a list of handlers.
  Every handler runs inside `ns.Try(event, fn, ...)`.
- **`ns.Try(where, fn, ...)`.**
  - Runs the function with `pcall`.
  - The first error per `where` is printed. Later ones are counted in `ns.errors[where]`.
  - `/smm errors` lists them.
  - Nothing is re-thrown into Blizzard's code.
- **Navigation will use the same hub and `ns.Try`.** There is no unregister. Navigation needs
  it, for per-frame or position updates that must stop cleanly, so M2 adds `ns.Off(event, fn)` to
  Core.lua. That is a small and backward-compatible change.

### A.5 Minimap construction, layout and frame levels

Siobi does **not** replace the minimap. Blizzard's `Minimap` (type Minimap) keeps drawing the map,
the player arrow, blips, quest areas and tracking. Siobi changes:

- **Mask and size.** `Minimap:SetMaskTexture(WHITE8X8)` and `Minimap:SetSize(258, 258)`. The
  container and backdrop become 265 × 265.
- **Border.** `SiobiMinimapFrame` (`ns.Border.frame`) is a child of `Minimap` at
  **Minimap level + 5**, anchored 3.5 outside the map on every side. The border is nine
  textures, either cut from the atlas `UI-HUD-UnitFrame-Player-PortraitOn` or drawn from
  `Media/Border.tga`.
- **Background.** `SiobiMinimapBackground` sits at Minimap level − 1 (dark fill under the map).
- **Header** (tracking, zone plate, clock, calendar, add-on button) is at border level + 4 (+5 for
  the inner buttons).
- **Coordinates box** is at border level + 2 / + 3.
- **Zoom buttons** are at border level + 3, in the bottom-right corner.
- **Queue eye** goes in the bottom-left corner.
- **The sun (DielFrame)** is at border level + 4.
- **Hidden:**
  - Blizzard's round frame: `MinimapCompassTexture` and its underlay, at alpha 0.
  - The quest, task and archaeology blob rings.
- **Rotation.** Driven by the CVar `rotateMinimap`, read through `CVarCallbackRegistry` in
  Forever's `Blizzard_Minimap/Camelot/Minimap.lua`. The client rotates the map; Siobi keeps the
  square mask. Whether the square's corners stay filled while rotating was a by-eye check in
  `/smm probe`.

**For a route overlay**, the free band is Minimap level + 1 … + 4. That is above the map and under
the border. Lines drawn there are covered by the border's inner 3.5 units, which is the clean look
we want.

### A.6 Public API (version 4)

`SiobiMinimap` (global, set in Border.lua):

| Member | Behaviour |
|---|---|
| `API = 4` | Version number. |
| `GetFrame()` | `SiobiMinimapFrame` (or nil before login). |
| `GetBorder()` / `.Border` | `{ kind = "unitframe"\|"drawn", line, inset, size }` |
| `NewBorder(parent)` | A border like ours on another frame; `:Layout(openTop, openBottom)`. |
| `SetJoinedBelow(on)` | Hereabouts joined below: our bottom corners and line go. |
| `SetZoneShown(on)` | Hereabouts' bar names the zone: the header drops its zone text. |

Hereabouts 3.1.0 uses all of these (Tracker.lua `AttachBorder`, `PlaceFrame`). Navigation must
not change any of them.

### A.7 Slash commands and diagnostics

`/smm` (also `/sminimap`) has these subcommands:

- `probe`.
- `probe rect` and `probe square`.
- `on` and `off`.
- `buttons menu` and `buttons map`.
- `errors`.

Anything else prints help. Navigation adds a `nav` subcommand and its own probe section. No
existing word changes meaning.

### A.8 Taint posture today

- **No secure templates or protected functions are called.**
- **`GetMinimapShape` is a global we define.** It is not a Blizzard function. LibDBIcon reads it.
- **Hooks are post-hooks** (`hooksecurefunc`, `HookScript`), so Blizzard's code runs unchanged.
- **Main risk: Edit Mode**, which owns MinimapCluster. Siobi re-applies its layout after each
  Blizzard layout call.

Navigation must keep this posture:

- Post-hooks only.
- No replaced Blizzard functions or mixin methods.
- Nothing parented to Blizzard secure frames.

---

## B. WoW Forever API compatibility

Each row gives:

- **Signature:** the documented arguments → returns.
- **Doc:** listed in the client's API documentation for 71309.
- **Blz:** called by Forever's own UI code.
- **Flags:** what the documentation says about restrictions.

Most map functions carry `SecretArguments = AllowedWhenUntainted`, the client's "secret values"
system: addon (tainted) code may not pass secret values into them. Our inputs are plain numbers
from our own data, the cursor or the map, never secrets, so this does not block us. It does
**forbid** passing through any value the client marks as secret (none of the values we plan to use
are documented as secret returns).

### B.1 World map (WorldMapFrame) — the canvas

Forever's `WorldMapFrame` is the modern **MapCanvas**.

- `Blizzard_WorldMap.toc` loads the shared `Blizzard_WorldMap.lua`, which requires
  `Blizzard_MapCanvas` and `Blizzard_SharedMapDataProviders`.
- On top of that it loads small `Camelot/*` overrides (navbar and overlay placement only).

Mixin methods (`Blizzard_MapCanvas.lua`), all present in 71309:

| Method | Use for navigation |
|---|---|
| `GetMapID()`, `SetMapID(id)` | Current map shown. |
| `AddDataProvider(provider)` | Our route and waypoint provider, like Blizzard's own. |
| `AcquirePin(template, ...)`, `RemoveAllPinsByTemplate(t)` | Pins for waypoint, stops, destination. |
| `SetPinPosition(pin, nx, ny)` | Normalised map position → canvas position; follows zoom and pan. |
| `GetCanvas()`, `GetCanvasContainer()`, `GetCanvasScale()`, `GetCanvasZoomPercent()` | Drawing lines in canvas space. |
| `GetNormalizedCursorPosition()` | Cursor → normalised map x, y. Already accounts for zoom and pan. |
| `AddCanvasClickHandler(handler, priority)` | Clicks on the map. Blizzard's own user-waypoint provider uses priority 90. |
| `GetGlobalPinScale()`, `GetPinFrameLevelsManager()` | Pin sizing and levels. |
| Callback `OnMapChanged` (data providers get `OnMapChanged`) | Redraw when the map changes. |

Forever's standard data providers include:

- `WaypointLocationDataProvider`: the user waypoint.
- `SuperTrackWaypointDataProvider`.
- `FlightPointDataProvider`.
- `DungeonEntranceDataProvider`.
- `QuestDataProvider`, `QuestBlobDataProvider` and `VignetteDataProvider`.
- `MapLinkDataProvider`.
- `AreaPOIDataProvider`.
- Others.

**Conclusion.** A MapCanvas data provider with our own pin templates is the supported way to draw on
Forever's world map. It is the same mechanism Blizzard's providers and HereBeDragons-Pins (used by
Questie, HandyNotes and TomTom) use. Lines can be drawn with `Line` regions on a frame parented
to `GetCanvas()`; positions come from normalised map coordinates × canvas size.

- **Taint risk (to verify):** in Retail, pins acquired by addon code during combat could cause
  "action blocked" errors through protected pin calls. Mitigations:
  - Never acquire or release pins in combat; defer to `PLAYER_REGEN_ENABLED`.
  - Don't use `SetPassThroughButtons` on our pins.
  - Don't modify Blizzard pins or mixins.
- `C_Map.OpenWorldMap(uiMapID)` is flagged **HasRestrictions**: call it only from a click, never
  from timers or in combat.

### B.2 Map IDs, map hierarchy and coordinate transforms (`C_Map`)

| Function | Signature | Notes |
|---|---|---|
| `C_Map.GetBestMapForUnit` | `(unitToken) → uiMapID?` | Doc, Blz. May be nil (loading, some instances). |
| `C_Map.GetPlayerMapPosition` | `(uiMapID, unitToken) → Vector2D?` | Doc, Blz (Forever's minimap and world map use it). **nil in instances** in modern clients (to verify on Forever). |
| `C_Map.GetMapInfo` | `(uiMapID) → {mapID, name, mapType, parentMapID, flags}` | Doc. `mapType`: Cosmic 0, World 1, Continent 2, Zone 3, Dungeon 4, Micro 5, Orphan 6. |
| `C_Map.GetMapChildrenInfo` | `(uiMapID, mapType?, allDescendants?) → {UiMapDetails}` | Doc. Lists zones under a continent. |
| `C_Map.GetMapInfoAtPosition` | `(uiMapID, x, y, ignoreZoneMapPositionData?) → UiMapDetails` | Doc. Which zone is under a continent-map point. |
| `C_Map.GetWorldPosFromMapPos` | `(uiMapID, Vector2D) → continentID, Vector2D` | Doc. **Map coordinates → world coordinates (yards).** |
| `C_Map.GetMapPosFromWorldPos` | `(continentID, Vector2D, overrideUiMapID?) → uiMapID, Vector2D` | Doc. World → map. |
| `C_Map.GetMapRectOnMap` | `(uiMapID, topUiMapID) → minX, maxX, minY, maxY` | Doc. Zone rectangle inside a continent map. |
| `C_Map.GetMapWorldSize` | `(uiMapID) → width, height` | Doc. Yards across a map (distances). |
| `C_Map.GetMapLinksForMap` | `(uiMapID) → {areaPoiID, position, name, atlasName, linkedUiMapID}` | Doc. Map links. Returns for Forever maps to verify. |
| `C_Map.GetFallbackWorldMapID` | `() → uiMapID` | Doc. |
| Events | `ZONE_CHANGED`, `ZONE_CHANGED_INDOORS`, `ZONE_CHANGED_NEW_AREA`, `PLAYER_MAP_CHANGED(old, new)`, `NEW_WMO_CHUNK`, `WORLD_MAP_OPEN(uiMapID?)` | Doc. |

**Conclusion.** Map coordinates are never treated as distances.

- **Canonical position.** Every position is turned into **continent + world yards** with
  `GetWorldPosFromMapPos`. Distance and bearing are computed there.
- **Drawing.** Positions are converted back to the shown map's normalised coordinates with
  `GetMapPosFromWorldPos(continent, pos, shownMapID)`.
- **What this handles:** different map sizes, zones vs continents, zoom and pan (the canvas does
  those), and zone transitions.

**Client maps (UiMap, 60 entries in 71309):**

- 51 zones and cities, including Forever's own: Mount Hyjal 2482, Zephras Isle 2521/2665,
  Riverglades 2548 and Shen'dralas 2652.
- Kalimdor and Eastern Kingdoms (1414/1415 plus second entries 1463/1464 — to explain in game).
- Azeroth 947.
- Battlegrounds.

`UiMapAssignment` (61 rows) holds each map's world rectangle (`Region` min/max), so the world ↔ map
transform can also be computed offline for data generation and tests.

### B.3 World-map mouse coordinates and clicks

- **Cursor position:** `WorldMapFrame:GetNormalizedCursorPosition()` (MapCanvas; Blz).
- **Clicks:**
  - `WorldMapFrame:AddCanvasClickHandler(fn(canvas, button, cursorX, cursorY), priority)`.
  - Handlers run in priority order. One returning true consumes the click.
  - Blizzard's user-waypoint handler (priority 90) places a pin when you Ctrl+click.
- **Plan:** our handler only acts with **a modifier the game does not use** (proposed: Alt+click;
  configurable). It runs at a lower priority than Blizzard's and returns false for every other
  click, so map navigation (zoom in on click, right-click to go up) is unchanged. It is checked for
  conflicts with Questie / TomTom / HandyNotes bindings in game.

### B.4 World-map pins of other systems (selecting them as destinations)

| Source | How we can read it | Status |
|---|---|---|
| Blizzard user waypoint | `C_Map.GetUserWaypoint() → UiMapPoint`, `HasUserWaypoint()`, event `USER_WAYPOINT_UPDATED` | Doc. Hereabouts already calls `SetUserWaypoint` in this client (3.x) and nothing was reported broken; to confirm with the probe. |
| Flight masters | `C_TaxiMap.GetTaxiNodesForMap(uiMapID) → {nodeID, position, name, atlasName, faction, textureKit, isUndiscovered}` | Doc, Blz (Forever's `FlightPointDataProvider` uses it on the world map, guarded by `C_TaxiMap.ShouldMapShowTaxiNodes`). |
| Dungeon entrances | `C_EncounterJournal.GetDungeonEntrancesForMap(uiMapID) → {areaPoiID, position, name, description, atlasName, journalInstanceID}` | Doc. Forever's world map loads `DungeonEntranceDataProvider`. Content on Forever to verify. |
| Area POIs | `C_AreaPoiInfo.GetAreaPOIForMap`, `GetAreaPOIInfo(uiMapID?, id)` | Doc. |
| Quest POIs | `C_QuestLog.GetQuestsOnMap(uiMapID)`, `GetNextWaypoint(questID) → mapID, x, y`, `GetNextWaypointForMap`, `GetNextWaypointText` | Doc. **Forever uses the Vanilla quest log UI** (`Blizzard_UIPanels_Game/Vanilla/QuestLogFrame`). Whether the server fills quest POIs is **unknown**. That is why Questie and Hereabouts carry their own data. Treat as optional. |
| Questie's pins | Drawn through HereBeDragons-Pins as frames on the canvas. There is no stable public API to read "the pin under the cursor". | **Not read.** Questie locations come through Hereabouts (which already reads Questie's database) via our API, not by inspecting Questie's frames. |
| Hereabouts locations | Hereabouts calls `SiobiMinimap.Navigation.SetWaypoint(...)` | Integration API (§11 of the brief). |

Pins we cannot reliably identify are reached through the integration API, not through frame
inspection.

### B.5 Minimap: position, facing, rotation, zoom, radius

| Function | Signature | Notes |
|---|---|---|
| `UnitPosition` | `(unitToken) → positionX, positionY, positionZ, mapID` (documented names) | Doc. World yards plus instance ID. Community references say the first value is the world Y (north) axis; **axis order to verify** with the probe. **Restricted in instances** in modern clients (returns nil); to verify on Forever. Fallback: `GetPlayerMapPosition` + `GetWorldPosFromMapPos`. |
| `GetPlayerFacing` | `() → result?` (radians) | Doc. Nilable. When it is nil (taxi? cutscenes?) is to verify. 0 = north, counter-clockwise, per community references; **to verify**. |
| `GetUnitSpeed` | `(unit) → current, run, flight, swim` (yards/s) | Doc. For time estimates and movement state. |
| `IsMounted`, `IsFlying(unit?)`, `IsIndoors`, `UnitOnTaxi(unit)`, `UnitInVehicle(unit)` | bool | Doc. |
| `C_Minimap.GetViewRadius` | `() → yards` | Doc. **The key to minimap drawing**: yards from the centre to the edge at the current zoom. Whether it is half the square's side or the old circle's radius on our square map must be **verified** (probe: compare a known object's offset). |
| `Minimap:GetZoom()`, `GetZoomLevels()`, `SetZoom()` | frame API | Doc. Event `MINIMAP_UPDATE_ZOOM`. |
| CVar `rotateMinimap` | "0" / "1" | Read with `GetCVar` (Siobi's probe already does). Forever caches it through `CVarCallbackRegistry`. |
| `C_Minimap.IsRotateMinimapIgnored()` | bool | Doc. When true, the map doesn't rotate even with the CVar on. |
| `C_Minimap.GetUiMapID()` | `→ uiMapID?` | Doc. |
| `C_Minimap.ShouldUseHybridMinimap()` | bool | Doc. Indoor maps (Siobi already squares HybridMinimap's mask). |

**Transform for the overlay.**

1. `d = (wx − px, wy − py)` in yards.
2. If the minimap rotates, rotate `d` by the player's facing.
3. Scale by `(MAP / 2) / GetViewRadius()`.
4. Clamp to the square.

This depends on three things to verify in game: the world-axis directions of `UnitPosition` (its X
is north–south in Blizzard's world space), the sign of the facing, and the view radius on a square
map. The plan makes these the first probe items and keeps the math in one small function
(`Coords.lua`) with offline tests for all four corners and both rotation modes.

### B.6 Drawing primitives

| Region API | Signature | Notes |
|---|---|---|
| `Frame:CreateLine(name?, layer?, template?, sub?)` | → Line | Doc (`SimpleFrameAPI`). |
| `Line:SetStartPoint(point, relativeTo, x, y)`, `SetEndPoint(...)`, `SetThickness(t)` | | Doc. **`Line:ClearAllPoints` is marked `IsProtectedFunction`: never call it.** Re-anchor with SetStart/EndPoint instead. |
| `Texture:SetRotation(radians, pivot?)` | | Doc. For arrows. |
| `Frame:SetClipsChildren(bool)`, `DoesClipChildren()` | | Doc. Clips the overlay to the square map. |

Lines and textures are pooled and reused, never created per frame.

### B.7 Native waypoint and in-world navigation

| Function | Signature | Notes |
|---|---|---|
| `C_Map.SetUserWaypoint` | `(UiMapPoint) → wasSet` | Doc. `CanSetUserWaypointOnMap(uiMapID)` first. |
| `C_Map.ClearUserWaypoint`, `GetUserWaypoint`, `HasUserWaypoint`, `GetUserWaypointPositionForMap` | | Doc. Event `USER_WAYPOINT_UPDATED`. |
| `C_SuperTrack.SetSuperTrackedUserWaypoint(bool)`, `IsSuperTrackingUserWaypoint`, `GetSuperTrackedQuestID`, … | | Doc. Event `SUPER_TRACKING_CHANGED`, `SUPER_TRACKING_PATH_UPDATED`. |
| `C_Navigation.GetDistance()`, `GetTargetState()`, `GetFrame()`, `HasValidScreenPosition()` | | Doc. The in-world arrow (`Blizzard_QuestNavigation/SuperTrackedFrame`, present in Forever). Event `NAVIGATION_DESTINATION_REACHED(isWaypoint)`. |

**Proposal (optional, on by default after testing).** Siobi Navigation can mirror *the next step's
target* (the flight master, the dock, the destination) into the native user waypoint. Blizzard's
in-world arrow and distance then point at it.

- This is the one game-wide waypoint; the user's own Ctrl+click waypoint uses it too.
- Siobi only writes it while navigating with the option on, and puts back nothing it didn't set.

### B.8 Flight paths

Two separate API families exist.

**1. Any time** (documented; used by Forever's world map). Returns every flight node on a map with:

- faction (Neutral 0, Horde 1, Alliance 2)
- **`isUndiscovered`**

This is **per-character discovery state**, available without visiting a flight master. To verify:
that it is filled on Forever for every zone, and its value right after logging in.

```text
C_TaxiMap.GetTaxiNodesForMap(uiMapID) → { nodeID, position, name, atlasName, faction, textureKit, isUndiscovered }
C_TaxiMap.ShouldMapShowTaxiNodes(uiMapID) → bool
C_TaxiMap.GetAllTaxiNodes(uiMapID) → { nodeID, position, name, state = Current|Reachable|Unreachable, slotIndex, ... }
```

**2. At a flight master only** (the taxi map open; used by Forever's `TaxiFrame.lua` and
`FM_FlightPathDataProvider.lua`). These are legacy, undocumented globals that Blizzard's own Forever
code calls:

- `NumTaxiNodes()`, `TaxiNodeName(i)`, `TaxiNodePosition(i)`, `TaxiNodeCost(i)`.
- `TaxiNodeGetType(i)` → `"CURRENT"`, `"REACHABLE"`, `"DISTANT"` or `"NONE"`.
- `GetNumRoutes(i)`.
- `TaxiGetNodeSlot(i, hop, isSource)`: the hop-by-hop route the game would fly.
- `TakeTaxiNode(i)`.
- Events `TAXIMAP_OPENED(system)`, `TAXIMAP_CLOSED`, `TAXI_NODE_STATUS_CHANGED`.

**Flight state.** `UnitOnTaxi("player")` tells us we are flying.

- Start and end can be detected by polling it (throttled) or by `PLAYER_CONTROL_LOST` /
  `PLAYER_CONTROL_GAINED`. Those two events are **not** in the 71309 docs, so they are to verify.
- A flight's real duration can be **measured** in game.

**Static client data (DB2, build 71309).**

- **`TaxiNodes`:** 101 rows (51 Eastern Kingdoms, 47 Kalimdor, 2 Alterac Valley, 1 Zephras Isle).
  - Each row has a name, world position (`Pos`), continent, faction flags and mount creatures.
  - Flags bit 1 / bit 2 match Alliance / Horde nodes (Stormwind 1025, the Sepulcher 1026, Booty Bay
    1024 = neutral). This matches names but is to confirm against `faction` in game.
  - Some rows are not flight masters: quest paths ("Quest Path 9571: …"), stale entries
    ("zzOLD…") and generic targets. They are excluded by rule, not by hand.
- **`TaxiPath`:** 328 **directed** edges `(From, To, Cost in copper)`.
- **`TaxiPathNode`:** 10,965 points. This is the **flight geometry** (world coordinates per path).
- **There are no flight durations anywhere in the client.** A duration can only be:
  1. estimated as path length ÷ taxi speed, where the speed is an assumption and configurable; or
  2. **measured** in game (see the architecture's learned-timings store).

### B.9 Boats, zeppelins and other transports

There is **no transport API** in the client documentation. What exists:

**1. Transport routes in `TaxiPath` / `TaxiPathNode`.** Vanilla-style transports follow taxi paths;
docks are path nodes with `Flags = 2` and a `Delay` (60 s, one 30 s pair). 15 such paths are in
71309:

- Booty Bay ↔ Ratchet (241).
- Grom'gol ↔ Orgrimmar (285, 301).
- Orgrimmar zeppelins / Undercity (302).
- Menethil ships (292, 295).
- Rut'theran ↔ Auberdine (293).
- Feathermoon ↔ Feralas (303).
- Ironforge → Dun Baldar (314: flag 1, not a boat).
- Naxxramas (436).
- Five unnamed Forever-era paths (11167, 11391, 11398, 11457, 11616). Two of them reach continent
  2991 (Zephras Isle).

This is **client data from the Forever build**. It does not prove the server runs those transports.

**2. `TransportAnimation`:** 49 client-animated transports (elevators, trams; Deeprun Tram–like
six-car sets). Their cycle times are explicit (`TimeIndex` in ms).

**Not knowable from the client:**

- transport speeds, so voyage durations are unknown;
- departure schedules, which are server-side;
- whether a transport is currently docked.

**Plan:**

- **Data.** Docks and directions come from client paths, labelled **Approximate** until seen in game.
- **Durations and waits.** Configurable estimates, clearly labelled.
- **Learned timings.** Measured in game: player position jumps along the path, zone changes, and
  arrival at the far dock, each confirmed by the player with **manual confirmation** ("I'm on the
  boat", "I've arrived").
- **Not done:** schedules are never shown, and boarding is never assumed.

### B.10 In-game verification needed before relying on each item (the M2 probe)

`/smm probe nav` (read-only) will print:

- Each function above: present (`type(...) == "function"`) or missing.
- Player position from `UnitPosition` and from `GetPlayerMapPosition` → world. Do they agree?
- Facing, and the `rotateMinimap` CVar.
- `C_Minimap.GetViewRadius()` at each zoom level. Then a by-eye check: stand at a flight master,
  zoom out, and check the drawn marker sits on the minimap's flight-master icon.
- `GetTaxiNodesForMap` for the current zone: count, and how many are undiscovered.
- `GetQuestsOnMap` / `GetNextWaypoint` for the first quest in the log (filled or empty on Forever?).
- `GetDungeonEntrancesForMap` for the current zone.
- `HasUserWaypoint`, and super-track state.
- `UnitOnTaxi` and `IsIndoors`.

Each item in §B is **Documented / Used-by-Blizzard** today. It moves to **Verified on Forever**
only after you report the probe's result from the game.

### B.10a Probe results (in game, 2026-12-07, build 71309, Orgrimmar, test0)

Two runs, with a 76 yd walk between them.

| Item | Result | Status |
|---|---|---|
| Functions | All 52 probed functions present | **Verified on Forever** |
| Map ↔ world | `GetWorldPosFromMapPos` and `GetMapPosFromWorldPos` round trip exactly (map 1454 → continent 1 → map 1454) | **Verified** |
| `UnitPosition` | Same order as the map→world vector (0.0–0.1 yd apart); 4th return = continent ID (1) | **Verified** |
| World axes | Walking 75.6 yd map-east and 6.5 yd map-north: world x **+6.5**, world y **−75.6**. So **world x = north, world y = west**. Map x = east, map y = south | **Verified** |
| Facing | 4.80 rad while walking 4.9° north of east (from the map deltas, with 1402.6 × 935.4 yd map size). So **0 = north, counter-clockwise, radians** | **Verified** |
| Minimap view radius | 150 yd at zoom 0, 25 yd at zoom 5 (6 levels); map width 259; rotation not ignored | Read; **scale vs drawn map to check by eye (M4)** |
| Flight masters | `GetTaxiNodesForMap` on Orgrimmar returns **all 38 Kalimdor flight nodes**: the client's 22 Horde rows plus 16 Alliance rows. It marks **none** undiscovered. Fields: atlasName, faction, isUndiscovered, name, nodeID, position | **`isUndiscovered` is not usable for discovery.** Discovery comes only from what a flight master shows (`TaxiNodeGetType`) |
| Native quest locations | `GetQuestsOnMap` 0; `GetNextWaypoint` 0 of 25 log quests | **Empty on Forever**, as expected. Quest destinations come from Hereabouts |
| Dungeon entrances | `GetDungeonEntrancesForMap`: 0 on Orgrimmar **and on Kalimdor** | **Empty on Forever.** Use client data or Hereabouts' sources (M3) |
| Area POIs (API) | 0 on Orgrimmar | Use client tables (`AreaPOI`) |
| Blizzard's map pin | None placed; `CanSetUserWaypointOnMap` true | Present |
| World map | `WorldMapFrame` present at login; all canvas methods present; pin and provider mixins present; `CreateLine` present | **Verified** |
| `MapCanvasPinTemplate` | Not found. It isn't in Blizzard's source either (Blizzard's pins define their own templates), so this was the probe's wrong guess | The addon ships its own virtual pin template |
| `GetUnitSpeed` | run 9.8 yd/s (standing still) | Present |

### B.11 Summary — what is possible

| Capability | Verdict |
|---|---|
| Read map coordinates, convert between maps and world yards | **Supported** (documented C_Map transforms; to verify on Forever). |
| Draw on the world map (pins, lines), follow zoom, pan, map changes | **Supported** via a MapCanvas data provider (same mechanism as Blizzard and HereBeDragons). |
| Correctly aligned minimap overlay, rotating and not | **Supported in principle.** Needs `UnitPosition`/facing/`GetViewRadius` verified on the square map. Fails in instances if `UnitPosition` is restricted → map-position fallback, or hide. |
| Discovered flight paths | **Supported** via `GetTaxiNodesForMap().isUndiscovered` (to verify), plus what the flight master shows. |
| Flight connections | **Client data** (`TaxiPath`: 328 directed edges with geometry). Confirmable in game at each flight master (`GetNumRoutes`/`TaxiGetNodeSlot`). |
| Flight durations | **Not in the client.** Estimate (labelled) → measured in game. |
| Boats / zeppelins | Docks and paths in client data (labelled). **No schedules, no live state, no API.** Manual confirmation. |
| Terrain-aware ground pathfinding | **Not possible.** The client exposes no terrain or navmesh data. Curated ground nodes and edges + a labelled straight-line bearing fallback. |
| Quest destinations | Through Hereabouts (Questie data) via our API. `C_QuestLog.GetNextWaypoint` only if the probe shows Forever fills it. |
| Native waypoint arrow | **Supported** (user waypoint + super-track; Hereabouts already uses it). |

---

## C. Compatibility with other systems

| System | What it does | Risk | Plan |
|---|---|---|---|
| Blizzard world map | MapCanvas, many data providers, user waypoint on Ctrl+click (priority 90) | Taint from addon pins in combat; click conflicts | Our own provider and pin templates. No pin acquire/release in combat. Alt+click (configurable) at lower priority. Never consume other clicks. |
| Blizzard minimap | Draws map and blips natively; rotation by CVar | Our overlay covering blips or the arrow | Overlay frame at Minimap level +1, clipped, mouse-disabled. Lines thin and translucent. No textures at the player's centre. |
| Siobi border, header, zoom, coords | Levels +2 … +5 over the map | Overlay drawn over them | Overlay below +2. The border's inner band hides line ends. |
| Hereabouts | Joins below the minimap (API 4). Has its own `ns.SetWaypoint` (user waypoint + TomTom + opens map). | Two systems writing the user waypoint | Hereabouts calls `SiobiMinimap.Navigation.SetWaypoint` when it exists (API ≥ 5), else keeps its current behaviour. Siobi owns route and state; Hereabouts never routes. |
| Questie | World-map and minimap pins through HereBeDragons-Pins; its own TomTom hooks | Our overlay over its minimap icons; click modifiers | Overlay level under HBD minimap pins (HBD parents to Minimap; exact level to check in game). Alt+click checked against Questie's map bindings. Never touch its frames. |
| TomTom | Own arrow and waypoints; also consumes map clicks (its own modifier) | Duplicate arrows | Optional: send the next step to TomTom (like Hereabouts does). Off by default. Never read its waypoints. |
| Other minimap addons (SexyMap, BasicMinimap, Leatrix, ElvUI, FlareUI …) | Reshape the minimap | Already flagged by `/smm probe` | Navigation's minimap renderer turns off if Siobi's square isn't applied. The world-map renderer still works. |
| Map-size addons (Leatrix Maps, Mapster) | Resize or scale the world map | Coordinates | We use normalised canvas coordinates. No assumptions about pixels. |
| Edit Mode | Owns MinimapCluster | Rescaling | Overlay sizes follow `Minimap:GetWidth()` each draw. Hook the existing `SetEditModeScale` path. |

Nothing outside Siobi Minimap is modified by this audit or by the proposal.
