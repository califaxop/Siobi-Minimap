# Siobi Navigation — Architecture (Milestone 1 proposal)

Read with `NAVIGATION_TECHNICAL_AUDIT.md`: every API named here is documented in Forever 71309 but
still **to verify** in game. This is a proposal for review, not built yet.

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
6. **Honesty over coverage.**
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
| `GroundRouting.lua` | Connects arbitrary points (player, destination) into the graph: candidate nearby nodes, walking-edge estimates, the straight-line fallback. | WorldData, Coords |
| `RouteEngine.lua` | Dijkstra over time costs with availability filters. Best available route, plus the best route needing an unlock. Pure: graph in, route out. | — (data passed in) |
| `Navigation.lua` | Lifecycle (Start / Stop), the active route, step progression, deviation and recalculation policy, throttled position tracking, the callback registry, the public API. | everything above |
| `MapRenderer.lua` | World map: data provider, pins, route lines. | Navigation (read-only) |
| `MinimapRenderer.lua` | Minimap overlay: local segment, next target, destination marker, edge arrow. | Navigation, Coords |
| `NavigationUI.lua` | Compact status panel, `/smm nav` output, manual-confirm buttons. | Navigation |
| `Recorder.lua` (dev/verification) | `/smm nav record`: captures positions, flight-master routes and timings in game so data can be promoted to **Verified**. | Coords, Transport |

Each file is small, exposes one table under `ns`, and is tested offline in `tests/`.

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

- **Within reach:** a walking edge, cost = distance ÷ speed, labelled **Approximate**.
- **START to GOAL directly** (same continent): the same kind of walking edge, also Approximate.
  This keeps short trips sensible ("just walk there").

### 5.2 Availability (per edge, evaluated per query)

| State | Meaning | Used in "best available"? |
|---|---|---|
| `available` | Passes faction, discovery and prerequisites; confidence Verified or Approximate | yes |
| `undiscovered` | Flight node not discovered (`isUndiscovered`) | no → "faster after unlock" |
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

**Wording.** The UI never says "optimal". It says **"Fastest known route"** when every step is
Verified with measured times, otherwise **"Estimated route (approximate)"**. "No known route" is
shown when the graph can't reach the goal; then only the labelled bearing fallback is offered.

### 5.4 Times

| Mode | Default source | Upgrade path |
|---|---|---|
| Walk / ground | distance ÷ `GetUnitSpeed` run speed (mounted speed when mounted) × detour factor (configurable, default 1.3) | Verified ground edges carry measured seconds |
| Flight | path length (TaxiPathNode geometry) ÷ configurable taxi speed + configurable take-off/landing overhead | **Learned**: real duration measured by `UnitOnTaxi` start/stop for that From → To pair |
| Boat / zeppelin / airship | path length ÷ configurable transport speed; wait = configurable (default: unknown, shown as "wait: unknown") | **Learned** from confirmed boardings and arrivals |

Learned timings are stored account-wide (`SiobiMinimapDB.nav.learned`). They are labelled
"measured" with the sample count.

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
- **Transport steps** need confirmation. The UI shows **"Board the zeppelin to Grom'gol"** with
  **I'm aboard** and **I've arrived** buttons. Without a confirmation, the step completes only on
  strong evidence (on the far continent within the arrival radius of the far dock). Boarding is
  never assumed.
- **Caching.** The last route is cached by (start node set, goal, availability fingerprint). The
  fingerprint is the discovery set + faction + settings hash.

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
- **Style.** Bronze `{0.86, 0.66, 0.36}` (Border.BRONZE), 2-unit lines at 70% alpha. Transport
  segments are dashed. Kept clear of the player arrow (the first 8 units from the centre aren't
  drawn).

## 8. Interfaces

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
N.GetRoute()                           -- copy of the route (steps, totals, status) or nil
N.Start() / N.Stop() / N.IsNavigating()
N.RegisterCallback(event, fn, owner)   -- events: "WAYPOINT_CHANGED", "ROUTE_CHANGED",
N.UnregisterCallback(event, owner)     --   "STEP_CHANGED", "ARRIVED", "STOPPED", "STATUS"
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
- `/smm nav record …`: verification tools.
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
| Graph coverage thin at first | Clearly labelled straight-line fallback. Coverage grows by data only (M7). |
