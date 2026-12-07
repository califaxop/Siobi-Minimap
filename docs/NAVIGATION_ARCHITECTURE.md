# Siobi Navigation — Architecture (Milestone 1 proposal)

Read with `NAVIGATION_TECHNICAL_AUDIT.md`: every API named here is documented in Forever 71309 but
still **to verify** in game. This is a proposal for review, not built yet.

## 0. What this is (revised after review)

Siobi Navigation is a **best-available navigation system**, not a GPS or a terrain navigation
engine. It routes with the best data that exists, says how good each part is, and stays useful with
**no player data collection at all**. These four client limits are accepted constraints:

1. Flight and voyage durations are not exposed.
2. Transport schedules and live transport state are not exposed.
3. Terrain-aware pathfinding is not available at runtime.
4. Native quest-location APIs may be empty on Forever. Quest destinations come from Hereabouts
   (Questie data).

The intended workflow:

1. Claude builds the initial database from compatible sources (§2a).
2. Siobi reads character-specific facts from the client (discovered flight masters, faction, level).
3. Missing timings are estimated and labelled.
4. The player confirms boarding and arrival on transports.
5. Optionally, the player verifies a specific missing location or route.
6. New verified data drops in without engine changes.

Step 5 is never required.

## 1. Principles

1. **An extension.** Navigation is a set of new files. Existing files change only where noted
   (§9). The square minimap, border, header and API 4 behave exactly as before.
2. **Navigation off = Siobi Minimap 1.1.0.**
   - No events are registered beyond setup.
   - No frames are created until first use.
   - No `OnUpdate` runs.
3. **One canonical coordinate system.** Routing works in **continent + world yards**. Map
   coordinates (uiMapID + normalised x, y) exist only at the edges: input from clicks and the API,
   output to renderers.
4. **Calculation is independent of drawing.** The route engine returns plain tables. Renderers
   only read them.
5. **Data is separate from code.** World data lives in `Data/*.lua` files, generated or curated.
   The engine never names a zone, node or transport.
6. **Best available, always labelled.** Every route is shown with how good each step is. A
   straight line is only ever a *direction*, never a road or route.
7. **Honesty over coverage.**
   - Every node and edge carries a confidence.
   - Every time is labelled measured, estimated or unknown.
   - Unverified edges never enter a route presented as usable.

## 2. Modules

New files, in load order (after the existing four):

| File | Responsibility | Depends on |
|---|---|---|
| `Coords.lua` | World ↔ map transforms. Player position (with fallbacks). Distance and bearing. World → minimap-local (rotation, view radius, square clamp). Pure functions plus thin wrappers over `C_Map`, `UnitPosition`, `GetPlayerFacing` and `C_Minimap.GetViewRadius`. | Core |
| `Data/Nodes_*.lua`, `Data/Taxi.lua`, `Data/Transport.lua`, `Data/Ground_*.lua`, `Data/Overrides.lua` | Static world data (`NAVIGATION_DATA_SCHEMA.md`). | — |
| `WorldData.lua` | Loads the data files into one indexed graph (nodes by ID, outgoing edges, spatial buckets per continent). Validates the schema at load and counts problems for the probe. | Data, Coords |
| `Waypoint.lua` | Waypoint objects, the active destination, saved and named waypoints, persistence, map-click creation. | Coords, Core |
| `Transport.lua` | Availability of flight and transport edges for this character: discovery, faction, the flight master's live route list, learned timings, manual confirmation state. | WorldData |
| `GroundRouting.lua` | Connects arbitrary points (player, destination) into the graph: the computed ground network (§5.5), Approximate attachments, and `DIRECTION_ONLY` links where nothing better exists. Attaches warnings; computes the compass guidance. | WorldData, Coords |
| `RouteEngine.lua` | Dijkstra over time costs with availability filters. Best available route, plus the best route needing an unlock. Pure: graph in, route out. | — (data passed in) |
| `Navigation.lua` | Lifecycle (Start / Stop), the active route, step progression, deviation and recalculation policy, throttled position tracking, the callback registry, the public API. | everything above |
| `MapRenderer.lua` | World map: data provider, pins, route lines. | Navigation (read-only) |
| `MinimapRenderer.lua` | Minimap overlay: local segment, next target, destination marker, edge arrow. | Navigation, Coords |
| `NavigationUI.lua` | Compact status panel, `/smm nav` output, manual-confirm buttons. | Navigation |
| `Recorder.lua` (**optional**) | `/smm nav record`: verify one specific missing or doubtful place or road. Timings are measured automatically as you travel anyway. Never needed for navigation to work. | Coords, Transport |

Each file is small, exposes one table under `ns`, and is tested offline in `tests/`.

## 2a. Where the data comes from (no player surveying)

Sources were reviewed in this order. The player is the last resort, and only for specific records.

| # | Source | What it gives | Compatibility / licence | Used as |
|---|---|---|---|---|
| 1 | **Forever client tables** (build 71309, via wago.tools DB2) | 101 taxi nodes, 328 directed flight paths with full flight geometry (10,965 points), 15 transport paths with dock stops, **372 named places with world positions** (`AreaPOI`: towns, outposts, landmarks), 1,404 areas, 60 maps with world rectangles (`UiMapAssignment`), 333 area triggers | Forever's own data. Coordinates are native. Facts derived from it go into our data files (no Blizzard art) | Nodes, flights, transports, geographic coverage |
| 2 | **Forever client terrain** (ADT tiles via wago.tools CASC; Eastern Kingdoms alone is 736 tiles of heights and water; checked downloadable) | Heightmap and water for every tile, Forever's new zones included | Native. Processed **offline by Claude**; only derived polylines are shipped | **Computed ground routes** (§5.5) |
| 3 | **Forever client APIs** (runtime) | Discovered flight masters, faction, position, map transforms, dungeon entrances (if filled) | Native | Character-specific availability |
| 4 | **Questie's Forever database** (runtime, when installed; Hereabouts already reads it) | Quest NPC and objective locations, dungeon entrances, 61 flight-master and 56 innkeeper NPCs, **503 NPC patrol paths** (22,934 points) | **GPLv3. Not bundled** into Siobi (All Rights Reserved). Read at runtime only, from the user's own Questie | Quest destinations (through Hereabouts); optional extra evidence for ground routes (patrol paths are walked by NPCs) |
| 5 | **Hereabouts' own data** (dungeon entrances, progression places) | Destinations | Our addon | Destinations through the API |
| 6 | Vanilla / Classic emulator data (creature spawns, navmeshes "mmaps") | Roads via navmesh | **Excluded.** Your standing rule excludes emulator data. Its terrain is vanilla, not Forever (new zones and changes missing); GPL | Not used (can be revisited only with your approval and per-zone validation) |
| 7 | Wowhead and similar sites | Coordinates | **Excluded** (standing rule; unreachable from here) | Not used |
| 8 | Other addons (TomTom, HandyNotes, gathering "Routes") | No travel networks | — | Nothing to take |
| 9 | **Player** (optional) | Measured flight/voyage times; a verified walk of one missing road | Native | Improves specific records only |

Nothing from an excluded source is substituted silently. Where a source can't fill a gap, the gap is
shown (§7, coverage).

## 3. Coordinates

```text
Map point   { uiMapID, x, y }                -- 0..1, what the player clicked / an API gave us
World point { continent, wx, wy }            -- yards; what routing uses
```

- **Map → world.** `C_Map.GetWorldPosFromMapPos(uiMapID, CreateVector2D(x, y))` → `continent, pos`.
- **World → map** (for drawing on whatever map is shown):
  `C_Map.GetMapPosFromWorldPos(continent, pos, shownMapID)`. A point outside the shown map gives
  a value outside 0..1 or nothing; the renderer clips it.
- **Player position.**
  - **First choice:** `UnitPosition("player")` (world yards + instance).
  - **Fallback:** `C_Map.GetBestMapForUnit` + `GetPlayerMapPosition` → world.
  - **Neither:** position is "unknown". Navigation pauses with a status line; it never guesses.
- **Distance:** Euclidean in yards, same continent only. Across continents there is no distance;
  only the route's segments have one.
- **Minimap-local:**
  1. `d = target − player` (yards).
  2. If `rotateMinimap` is on and `not C_Minimap.IsRotateMinimapIgnored()`, rotate `d` by
     −facing.
  3. Pixels = `d × (Minimap:GetWidth()/2) / GetViewRadius()`.
  4. Inside the square → draw. Outside → clamp to the square's edge as an edge marker.
- The axis order and signs are confirmed by the M2 probe before M4 depends on them. The function
  is unit-tested for all four corners and both modes.

## 4. Waypoints

```lua
-- one waypoint
{ id = "w123", map = 1446, x = 0.512, y = 0.287,            -- what was set (kept exactly)
  continent = 1, wx = -7155.2, wy = -3790.4,                -- derived (recomputed on load)
  name = "Steamwheedle Port", note = nil,
  source = "worldmap" | "api" | "pin:taxi" | "pin:dungeon" | "pin:userwaypoint" | "slash",
  sourceRef = "Hereabouts" | nodeID | ..., faction = nil | "Alliance" | "Horde",
  created = time() }
```

- **One active destination.** It is per character.
- **Saved waypoints.** Account-wide. Each is named, may have a note, may be faction-tagged.
- **Actions.** Activate a saved one, replace the active one, clear it, remove a saved one.
- **World-map click.** With the modifier (default Alt), a click sets the active destination at
  `GetNormalizedCursorPosition()` on `GetMapID()`. A small menu offers Navigate, Save as…, and
  Cancel. The waypoint pin's own click (re)starts navigation.
- **Existing pins.** Flight masters (`GetTaxiNodesForMap`), dungeon entrances
  (`GetDungeonEntrancesForMap`) and the Blizzard user waypoint are offered by a modified click on
  the map. This is done by matching the click to their **data**, read through the APIs, never by
  inspecting their frames. Questie and Hereabouts locations arrive through the API.

## 5. Graph and routing

### 5.1 The graph

- **Nodes** (schema doc): flight masters, docks, zeppelin towers, zone entrances, road junctions,
  dungeon entrances, hubs.
- **Edges** are directed: walk, ground, flight, boat, zeppelin, airship, tram, portal (future), and
  others.
- **Edge cost** = travel seconds + expected wait + transfer.

Two dynamic nodes are added per query: **START** (the player) and **GOAL** (the destination).
`GroundRouting` connects each to the k nearest reachable graph nodes on the same continent.

- **Attachment** uses the computed ground network (§5.5) when the point lies on or near it: the
  path from the point to the nearest network vertex is computed the same way and is
  **Approximate**.
- **Where no network reaches** (gaps, regions not yet approved at the validation gate): a
  **`DIRECTION_ONLY`** link
  with a cost estimate (distance ÷ speed × detour factor). It lets the engine compare options,
  but it is drawn and named only as a **direction**, never as a path (§5.5, §7).
- **START to GOAL directly** (same continent) is considered the same way, so short trips stay
  sensible ("just go there").

### 5.2 Availability (per edge, evaluated per query)

| State | Meaning | Used in "best available"? |
|---|---|---|
| `available` | Passes faction, discovery and prerequisites; confidence Verified or Approximate | yes |
| `undiscovered` | Flight node not seen as known at a flight master (`TaxiNodeGetType`, remembered per character). `isUndiscovered` is **not** used: on Forever it marks nothing undiscovered, the opposite faction's nodes included (audit §B.10a). Never seen → `unknown`, not "discovered" | no → "faster after unlock" |
| `prerequisite` | Needs a quest, level or reputation we can check and haven't met | no → "faster after unlock" |
| `unavailable` | Wrong faction, or known closed | no |
| `unknown` | We can't tell (discovery API empty, unknown condition) | no; may be offered as "possibly faster" with a warning |
| `unverified` (confidence) | No evidence the connection exists on Forever | **never** |

### 5.3 Algorithm

- **Dijkstra** with a binary heap over edge costs in seconds. All costs are non-negative, so
  Dijkstra is exact for the loaded graph.
- **A\*** is not proposed. Routes span continents and transports, so a straight-line heuristic
  isn't admissible across them, and graph sizes are small (hundreds of nodes), so Dijkstra is
  cheap.
- **Two runs per query:**
  1. Over `available` edges → **the route**.
  2. Also over `undiscovered` / `prerequisite` edges → **an alternative**. It is shown only if it
     saves more than a threshold (default 20%, at least 60 s), and says what unlock it needs.
- **Output** (plain table):

  ```text
  steps[] = { kind, from, to, edgeIDs, mode, estSeconds, timeKind = measured|estimated|unknown,
              confidence = verified|approximate, instruction, transportName?, needsConfirm? }
  ```

  plus totals and `status`.

**Wording.** The UI never says "optimal". It shows one of:

- **"Best available route"** + the step quality summary (§7a);
- **"Fastest known route"**, only when every step is Verified with measured times;
- **"Direction only"**, when no graph path exists and only a bearing can be given.

### 5.4 Times

| Mode | Default source | Upgrade path |
|---|---|---|
| Walk / ground | computed path length ÷ the player's current speed (`GetUnitSpeed`). `DIRECTION_ONLY` links: straight distance × detour factor (configurable, default 1.4) ÷ speed | Verified walks carry measured seconds |
| Flight | flight-path length from the client's own flight geometry ÷ an **assumed taxi speed** + an assumed take-off/landing overhead | **Calibration**: one measured flight fixes the speed for all flights (still labelled *estimated*, "calibrated from N flights"). **Measured** per path once that path is flown |
| Boat / zeppelin / airship | path length ÷ an assumed transport speed. Wait: an **assumed average wait** per mode (configurable), because schedules are unknowable | Calibrated by any measured voyage. Measured per route once sailed |

Every time shown carries its kind:

- **"~12 min (estimated)"**;
- **"~12 min (estimated, calibrated)"**;
- **"11 min 40 s (measured, 3×)"**;
- **"wait unknown — assumed ~5 min"**.

Estimated times are rounded to whole minutes and always carry "~". They are **never shown as exact
flight or voyage times**.

The assumed speeds and waits are settings, with defaults you approve at M5 (implementation-plan
decision R5). The order of flights by time does not depend on the assumed speed. Only comparisons
between flying and walking do, and that is why measuring a single flight improves every route.

Learned timings are stored account-wide (`SiobiMinimapDB.nav.learned`) per edge: estimate, mean
measured seconds, count, last date, source.

### 5.5 Ground navigation: three explicit classes

**Validation gate:** see `NAVIGATION_VALIDATION.md`. Ground routing is built and validated in one
region first (Elwynn, Westfall, Duskwood), and goes no further until you approve. Classes are the
constants `VERIFIED` / `APPROXIMATE` / `DIRECTION_ONLY`. Segments carry named warnings ("Crossing
not verified"). The engine never fails outright: it falls back to `DIRECTION_ONLY` with a compass
heading.

| State | Meaning | Source | How it is shown |
|---|---|---|---|
| **`VERIFIED`** | A traversable route, confirmed | A recorded traversal, explicitly approved (never automatic). The client has no trustworthy ground-road geometry, so at the start there are none | Solid bronze line. "Route (verified)" |
| **`APPROXIMATE`** | Computed from terrain data, not confirmed traversable. Carries warnings at water crossings, structures, steep ground and zone transitions | **Computed offline from Forever's terrain** (below), optionally supported by Questie patrol paths at runtime | Lighter bronze line, "Approximate", warning markers |
| **`DIRECTION_ONLY`** | Directional guidance only. **Not a path** | Nothing better exists between these points | No line along the ground: an arrow or chevron toward the target, a different colour, the label "Direction only — no known path" and a compass heading ("Head southwest") |

**Computed ground network** (Claude, offline, `tools/gen_ground.py`):

1. Download each continent's terrain tiles (heights, water) from the Forever build.
2. Build a coarse walkability grid (about 8–17 yd cells): the slope limit, deep water as swim-only
   (higher cost), map edges blocked, and **structure footprints blocked** (structure placements with
   bounding boxes are in Forever's terrain object files). Record per-cell flags for water, structure,
   near-limit slope and area ID, so warnings can be attached (VALIDATION §3).
3. Choose anchor points from client data: the 372 named places (`AreaPOI`), flight masters,
   transport docks, dungeon entrances, and **zone-border crossings** (cells on a zone boundary that
   are walkable on both sides, from `UiMapAssignment`).
4. Run least-cost paths between neighbouring anchors on the grid (offline A\* — a terrain
   heuristic is fine there). Simplify the paths and ship them as polylines with their lengths.
5. Ship only derived polylines and lengths, never the terrain itself.

**Known limits, documented and shown in diagnostics:**

- **Structures are known only as bounding boxes**, not as walkable floors. So paths go around
  buildings and walls, and never through bridges: a structure over water is **not assumed to be a
  bridge**. Water crossings carry "Crossing not verified". Destinations inside structures or
  caves get a `DIRECTION_ONLY` last leg ("entrance unknown").
- **Trees, fences and small props aren't modelled.**
- **The result is a plausible walkable route, not "the road".** It is labelled **Approximate**
  and is never called optimal or a road.
- **Forever's new zones are included** (same process), with the same limits.

**Feasibility.** Fetching one terrain tile and its object file from this build worked (1 of 736 Eastern Kingdoms tiles;
its heights and water are present, and its object file lists 8 structure placements with sizes). Processing whole continents, and how well the result matches
the real roads, is unproven: it is milestone M3's first spike, with a go/no-go. If it fails, ground
routing falls back to anchors + `DIRECTION_ONLY` (every leg labelled), and the system is still useful
for flights and transports.

**Spike result (M3, 2026-12-07): go for region EWD.** 80 tiles of Elwynn, Westfall and Duskwood
build into an 8.3-yd grid and a 549-node network in seconds; the offline check found no unwarned
obstacle on the test routes (`docs/validation/EWD_REPORT.md`). Whether paths follow the real roads
is for the gate's traversals.

## 6. Navigation lifecycle

```text
idle ──SetWaypoint/Start──▶ routing ──route──▶ navigating(step i) ──arrive──▶ step i+1 … ──▶ arrived
          ▲                     │ no route                │ deviated / invalid             │
          └──── Stop/Clear ◀────┴──── fallback(bearing) ◀─┴──── recalc (throttled) ◀──────┘
```

- **Tracking.** A ticker runs only while navigating, at 0.2 s by default. It reads the position
  and updates the remaining distance on the current step.
- **Step advance.** When the player is within an arrival radius of the step's end node (default
  15 yd; per-node override) or the step's completion event fires:
  - Flight: `UnitOnTaxi` true → false near the target.
  - Transport: manual "Arrived" or position on the far continent.
- **Deviation.** Distance from the current segment exceeds max(60 yd, 25% of the segment) for 5 s
  → recalculate. Recalculation is rate-limited to once per 10 s.
- **Invalidation.** The route is recalculated when any of these happen:
  - the destination changes;
  - the continent changes unexpectedly;
  - a discovery or faction change (`TAXI_NODE_STATUS_CHANGED`);
  - the data reloads;
  - a manual "missed it / take another route".
- **Transport steps** run their own state machine (§6.1). Boarding and arrival are **never**
  assumed.
- **Caching.** The last route is cached by (start node set, goal, availability fingerprint). The
  fingerprint is the discovery set + faction + settings hash.

### 6.1 Transport steps (boat, zeppelin, airship, other): manual confirmation

```text
APPROACHING ──within dock radius──▶ READY_TO_BOARD ──[Boarded] (player)──▶ BOARDED
     ▲                                   │ [Other route] / walked away > 100 yd     │ (immediately)
     │                                   ▼                                           ▼
     └──────────── recalc ◀─────── MISSED (player)                              IN_TRANSIT
                                                                                    │ position on the far continent near the far
                                                                                    │ dock, OR player presses [Arrived] at any time
                                                                                    ▼
CONTINUE (next step) ◀── ARRIVAL_CONFIRMED ◀──[Arrived] (player)── ARRIVAL_CONFIRMATION_REQUIRED
```

| State | Shown to the player | Leaves on |
|---|---|---|
| `APPROACHING` | "Go to the zeppelin tower (Orgrimmar) — Zeppelin to Grom'gol" | Within the dock's radius |
| `READY_TO_BOARD` | Optional prompt (on by default): "You're at the boarding point. Board when it arrives, then press **Boarded**." The wait is shown as assumed or unknown. | **Boarded** button; **Other route** → recalc |
| `BOARDED` | "Boarded — Zeppelin to Grom'gol" | Immediately → `IN_TRANSIT` |
| `IN_TRANSIT` | "In transit to Grom'gol. Press **Arrived** when you get off." The minimap overlay is paused. | **Arrived** button; or arrival evidence → `ARRIVAL_CONFIRMATION_REQUIRED` |
| `ARRIVAL_CONFIRMATION_REQUIRED` | "Looks like you've reached Grom'gol — confirm?" (only after evidence: far continent and within the far dock's radius) | **Arrived** → `ARRIVAL_CONFIRMED`; **Not yet** → back to `IN_TRANSIT` |
| `ARRIVAL_CONFIRMED` | Voyage time measured from Boarded to Arrived (optional; stored as a measurement) | Immediately → `CONTINUE` |
| `CONTINUE` | The next segment starts | — |

Further rules:

- **The transport itself is never detected.** The prompts are about **where you are**, never
  "the boat is here".
- **If you never press Boarded,** and you show up on the far continent, the navigator asks before
  advancing. If you show up somewhere else, it recalculates from there.
- **Flights** are handled the same way, with one difference: `UnitOnTaxi("player")` is a direct
  client signal. Taking a flight and landing advance automatically, with no buttons; that is
  observation, not assumption.

## 7. Rendering

- **World map** (`MapRenderer`):
  - One data provider added to `WorldMapFrame`. Pins: destination, route stops (by mode), and the
    saved waypoints (optional).
  - Route lines are pooled `Line` regions on a frame over `GetCanvas()`. They are re-laid on
    `OnMapChanged` and canvas size changes (zoom and pan move the canvas itself, so lines follow
    without per-frame work).
  - Segments on other maps are converted with `GetMapPosFromWorldPos(shownMap)` and clipped.
  - Ground and transport segments use different line styles (solid bronze vs dashed or
    lighter).
  - Nothing is acquired or released in combat.
- **Minimap** (`MinimapRenderer`):
  - One frame, child of **`Minimap`** (not the Siobi border), sized to it, `SetClipsChildren(true)`,
    mouse disabled, level Minimap + 1.
  - It draws:
    - the current step's local polyline (only points within ~2 view radii);
    - a next-target marker;
    - the destination marker when in view;
    - an edge marker when off-map.
  - Updates while navigating:
    - **while moving or turning:** every 0.05 s;
    - **while standing still:** every 0.25 s;
    - on `MINIMAP_UPDATE_ZOOM`.
  - It hides itself when Siobi's square isn't applied, or when position is unknown (instances
    without `UnitPosition`).
- **Style.** Kept clear of the player arrow (the first 8 units from the centre aren't drawn).

  | What | How it is drawn |
  |---|---|
  | Verified route | Bronze `{0.86, 0.66, 0.36}` (Border.BRONZE), 2-unit lines at 80% alpha |
  | Approximate route | The same bronze, lighter: 50% alpha, 1.5 units |
  | Transport | Dashed |
  | `DIRECTION_ONLY` | **No ground line.** A chevron arrow at the minimap's edge (pointing toward the target) and a dotted pale-blue tick mark on the world map from you toward the target. Labelled "Direction only". It is visually distinct, so it is never mistaken for a route. |
  | Warnings | A small "!" marker at the spot on the world map; listed in the status line ("Crossing not verified") |

## 7a. Coverage (diagnostics: `/smm nav coverage`)

Four separate measures. A zone being listed never implies it is navigable.

| Measure | Definition | Reported as |
|---|---|---|
| **Geographic** | The zone/map exists in our data with a world rectangle | per continent: zones represented / zones in the client |
| **Node** | Important places present: flight masters, docks/towers, named settlements, dungeon entrances, zone crossings | per zone: counts by kind |
| **Connection** | Travel connections known: flight edges, transport edges, computed or verified ground segments joining the zone's nodes | per zone: % of nodes in the largest connected component; flight/transport edge counts |
| **Verified route** | Connections validated in game (walked, flown, sailed, confirmed) | per zone and overall: verified edges / all edges, by mode |

The status line also says, per route: "**3 of 5 steps verified · 2 approximate · times estimated**".

## 8. Interfaces

### 8.0 Quest and other destinations from Hereabouts

Siobi doesn't read quest data itself and doesn't rely on native quest waypoints.
`SetWaypointFromQuest` uses the native API only if the probe shows Forever fills it; otherwise it
returns `nil, "unsupported"`.

Hereabouts (which already reads Questie's Forever data) sends destinations as **candidates**:

```lua
N.SetDestination({
  name = "Kill: Defias Pillager", source = "Hereabouts",
  kind = "questgiver" | "objective" | "turnin" | "dungeon" | "progression" | "flightmaster" | "other",
  questID = 123, npcID = 456,                 -- optional references (Questie IDs)
  points = { {map=1436, x=0.42, y=0.31}, ... },-- one or more candidate locations (spawns)
})
```

- **Several points.** Siobi routes to the one with the lowest route cost (for many spawns, the
  nearest few by straight distance are evaluated).
- **Points inside dungeons.** Hereabouts sends the entrance instead, as it already does.
- **IDs are only carried along**, for display and links. Siobi never looks them up, so Questie's
  data stays the single source.

### 8.1 Public API (API 5)

`SiobiMinimap.API` becomes **5**. Every API 4 member is unchanged. New: `SiobiMinimap.Navigation`
(nil when navigation is disabled in settings, so callers can feature-test).

```lua
local N = SiobiMinimap.Navigation
N.SetWaypoint(uiMapID, x, y, opts)     -- opts: { name, note, source, save = bool, start = true }
                                       -- → waypointID or nil, err
N.SetWaypointFromQuest(questID, opts)  -- only if C_QuestLog.GetNextWaypoint works on Forever (probe);
                                       -- else nil, "unsupported" (Hereabouts passes coordinates instead)
N.ClearWaypoint()
N.GetActiveWaypoint()                  -- copy of the waypoint table or nil
N.GetRoute()                           -- copy of the route or nil: steps, totals, status, and per ground
                                       -- segment: conf (N.CONF.*), warnings, plus route.conf (weakest)
                                       -- and route.guidance = { compass = "southwest", text = "Head southwest" }
N.CONF                                 -- { VERIFIED, APPROXIMATE, DIRECTION_ONLY } (read-only)
N.Start() / N.Stop() / N.IsNavigating()
N.RegisterCallback(event, fn, owner)   -- events: "WAYPOINT_CHANGED", "ROUTE_CHANGED",
N.UnregisterCallback(event, owner)     --   "STEP_CHANGED", "ARRIVED", "STOPPED", "STATUS"
N.SetDestination(candidates)          -- §8.0 (Hereabouts and other callers; several points allowed)
N.ConfirmBoarded() / N.ConfirmArrived() / N.MissedTransport()   -- §6.1 (also UI buttons)
N.GetCoverage()                        -- §7a numbers
N.ListSaved() / N.Save(id, name, note) / N.RemoveSaved(id) / N.Activate(id)
```

- Callbacks run inside `ns.Try`. Returned tables are copies.
- **Hereabouts** checks `SiobiMinimap and (SiobiMinimap.API or 0) >= 5 and SiobiMinimap.Navigation`.
  Then its "Show on map" calls `N.SetWaypoint` (quest objectives, NPCs, dungeon and raid entrances,
  flight masters). Otherwise it keeps 3.1.0's behaviour.
- Hereabouts never routes.

### 8.2 Slash commands (additions)

The `/smm nav` subcommands:

- `/smm nav`: status.
- `/smm nav clear`.
- `/smm nav stop`.
- `/smm nav start`.
- `/smm nav list`.
- `/smm nav go <saved name>`.
- `/smm nav debug`: route dump, availability counts, renderer state.
- `/smm nav coverage [zone]`: the four coverage measures (§7a).
- `/smm nav boarded` / `arrived` / `missed`: the transport confirmations, also as buttons.
- `/smm nav record …`: verification tools.
- `/smm nav test list | go <ID> | here <note> | result <outcome> [note] | report`: regional
  traversal validation (test builds only; VALIDATION §6B).
- `/smm probe nav`: the API probe (audit §B.10).

The plain `/smm probe` also gains a short navigation section (counts, status). Existing subcommands
are unchanged.

## 9. Changes to existing files

| File | Change |
|---|---|
| `SiobiMinimap.toc` | New files after Probe.lua. `## SavedVariablesPerCharacter: SiobiMinimapCharDB`. |
| `Core.lua` | `ns.Off(event, fn)`. Deep defaults for `db.nav` and `charDB.nav`. `nav` slash dispatch → `ns.NavSlash`. |
| `Border.lua` | `API = 5`. The `Navigation` field is filled by Navigation.lua (Border.lua itself unchanged otherwise). |
| `Probe.lua` | `probe nav` dispatch and a short status block. |
| `Square.lua` | **No change planned.** The minimap renderer reads `ns.Square.applied`. |

## 10. Persistence

- **`SiobiMinimapDB.nav` (account):**
  - settings: enabled, overlays, styles, speeds, waits, modifier key, native-waypoint mirroring,
    TomTom forwarding;
  - `saved` waypoints;
  - `learned` timings.
- **`SiobiMinimapCharDB.nav` (character):**
  - the active waypoint;
  - the last route's step index (to resume after `/reload`);
  - a cached discovered-node set: only a cache, refreshed from the API, never trusted over it.
- **Static data is never copied into SavedVariables.** Details are in the schema doc.

## 11. Performance

- Nothing runs while not navigating.
- The ticker is 5 Hz, plus up to 20 Hz minimap drawing only while moving or turning.
- Dijkstra runs on route changes only. The cost is O(E log V) on a graph of a few hundred nodes,
  well under a millisecond in Lua.
- Pools for pins, lines and markers. No table churn in the per-frame path: preallocated vectors.
- Stop releases pins (outside combat), hides frames and cancels tickers.

## 12. Risks

| Risk | Mitigation |
|---|---|
| `UnitPosition` restricted on Forever (or everywhere) | Map-position fallback. If both fail, navigation pauses (stated), never guesses. |
| View radius ≠ half the square | Calibrate once with the probe (factor stored per client build). |
| Pins taint in combat | Defer pin work to out of combat. No protected calls. |
| Transport data present in the client but not running on the server | Approximate until seen. Manual confirmation. "Report wrong route" in `/smm nav debug` output. |
| Computed ground routes poor in cities, at bridges and in caves | Structure footprints blocked; named warnings; `DIRECTION_ONLY` into structures and caves. Validation gate on one region before any expansion (VALIDATION). |
| A plausible computed path looks trustworthy but isn't walkable (false confidence) | Never `VERIFIED` without an approved traversal. An independent offline obstacle check must find zero unwarned hits. Traversal sample scored for false confidence. |
| Terrain processing fails or is too costly | Go/no-go at the regional validation gate. Fallback: anchors + `DIRECTION_ONLY`. Flights and transports are unaffected. |
| Assumed speeds and waits are wrong | Always shown as estimates. One measured flight or voyage calibrates all the others. |
| Graph coverage thin in some zones | Coverage diagnostics say so. Labelled direction-only fallback. Coverage grows by data only (M7). |
