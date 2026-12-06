# Siobi Navigation — Implementation Plan

Each milestone ends with:

- offline tests (`lua5.1 tests/run.lua` plus new nav tests);
- a test build `SiobiMinimap-1.2.0-testN.zip`;
- the in-game checks from `NAVIGATION_TEST_PLAN.md` that you run and report.

The next milestone starts only after you approve and no critical defect is open. Work happens on
release branches, and nothing goes to `main` until "ship".

**Proposed version:** 1.2.0 for the whole Navigation feature, with test builds per milestone. If
you'd rather ship part of it early (for example waypoints alone after M2), that could be 1.2.0, and
the rest 1.3.0.

## Review decisions (please answer before M2)

| # | Question | Proposal |
|---|---|---|
| R1 | World-map click to set a waypoint: which modifier? | **Alt+click** (Blizzard uses Ctrl+click for its own waypoint). Configurable. |
| R2 | Mirror the next step's target into the game's own user waypoint, so Blizzard's in-world arrow and distance show it? | **Yes, but off by default until tested.** It is the single game-wide waypoint the player's own Ctrl+click also uses. |
| R3 | Client-data flights and transports (not yet seen in game): usable as **Approximate**, labelled? | **Yes.** Otherwise no flight routing exists until every path is walked in game. They become **Verified** as you fly them (Recorder). |
| R4 | Saved waypoints account-wide (faction-tagged) and the active destination per character? | **Yes.** |
| R5 | Default speeds, take-off overhead and transport waits are unknown. Ship them as "unknown" (route shows "time unknown" for those legs), or as configurable estimates? | **Configurable estimates you set or approve**, always labelled *estimated*, replaced by measured times as you travel. |
| R6 | Forward the next target to TomTom when installed? | Off by default (Hereabouts already does TomTom; avoids two arrows). |

## Milestone 2 — Waypoint foundation (+ probe)

**Build**

1. `Core.lua`:
   - `ns.Off`;
   - deep defaults for `nav`;
   - `SiobiMinimapCharDB` (toc line);
   - `/smm nav` dispatch.
2. `Coords.lua`:
   - map ↔ world;
   - player position with fallback;
   - distance and bearing.
   Minimap-local transform code is written now but not used yet.
3. `Probe.lua`: `/smm probe nav` (audit §B.10). **First deliverable of M2.** You run it and report.
4. `Waypoint.lua`:
   - the waypoint object;
   - active destination per character;
   - saved / named / notes;
   - replace, clear, remove, re-select;
   - persistence and reload.
5. World-map Alt+click → set destination, using the canvas click handler at a lower priority than
   Blizzard's (decision R1). A minimal destination pin (MapRenderer stub: pin only, no lines).
6. Selecting supported pins as destinations: taxi nodes, dungeon entrances and the user waypoint, by
   data lookup (audit §B.4).
7. `Navigation.lua` skeleton: state, Start / Stop, callbacks. API 5 with `SetWaypoint`,
   `ClearWaypoint`, `GetActiveWaypoint` and callbacks (route functions return nil, "not yet").
8. Status line: destination, zone, straight-line distance, labelled **"direction only — no route
   yet"**.

**Tests**

- **Offline:** coordinate transforms against `UiMapAssignment` rectangles (known points), waypoint
  CRUD and persistence round-trip, API argument validation, the click handler ignoring unmodified
  clicks.
- **In game:**
  - the probe;
  - waypoint create, replace, clear, save, reload;
  - zone and continent changes;
  - the Questie and Hereabouts present cases.

**Exit**

- The probe has resolved the to-verify items that M3–M4 depend on: `UnitPosition` axes, facing
  sign, view radius, `isUndiscovered`.

## Milestone 3 — Data + route engine (ground first)

**Build**

1. `tools/gen_nav_data.py` → `Data/Taxi.lua`, `Data/TaxiPaths.lua`, `Data/Transport.lua` (generated
   from DB2 71309; schema §5). Ground files start empty, plus a small curated seed: one or two zones
   you pick, walked with Recorder.
2. `WorldData.lua`: load, index, validate. Counts go to the probe.
3. `RouteEngine.lua`: Dijkstra with availability filtering, two-run "unlock alternative", route
   output.
4. `GroundRouting.lua`: START / GOAL attachment, walking estimates, the labelled bearing fallback.
5. `Navigation.lua`:
   - step tracking;
   - arrival radius;
   - deviation detection;
   - throttled recalculation;
   - route cache and invalidation.
6. `Recorder.lua`: `/smm nav record start|point|stop|export` for ground polylines and nodes. The
   export prints Lua rows to copy (the addon can't write files).

**Tests**

- **Offline:**
  - Dijkstra on synthetic graphs: shortest by time, not distance; directed edges; unreachable;
    ties.
  - Availability states: an unverified edge is never used; undiscovered → alternative only;
    unknown → excluded.
  - Deviation and recalculation timing with a mock clock.
  - Generated-data integrity: every edge's ends exist, no duplicate IDs, every row has `src`.
- **In game:**
  - short local route;
  - long same-zone route;
  - inter-zone route;
  - missing data → fallback;
  - walking off-route → recalculation.

## Milestone 4 — Rendering

**Build**

1. `MapRenderer.lua`:
   - data provider;
   - pins (destination, stops);
   - pooled `Line`s on the canvas;
   - redraw on map change and size change;
   - segments on other maps clipped;
   - no pin churn in combat.
2. `MinimapRenderer.lua`:
   - overlay child of `Minimap` (level +1, clipped, mouse off);
   - local segment, next-target marker, destination marker, edge marker;
   - rotation-aware transform from `Coords`;
   - zoom via `MINIMAP_UPDATE_ZOOM`;
   - hidden if the square isn't applied or position is unknown.
3. Settings: route overlay on/off (world map and minimap separately), independent of navigation.

**Tests**

- **Offline:** world → minimap transform for both rotation modes and all four corners; clamping;
  line pooling (no growth across 1,000 redraws).
- **In game:**
  - map sizes, zoom, pan;
  - continent ↔ zone ↔ city maps;
  - Questie pins still clickable;
  - minimap rotating and fixed, turning on the spot;
  - all four corners;
  - zoom in and out;
  - zone transitions;
  - the Siobi border and header untouched;
  - Hereabouts attached below.

## Milestone 5 — Transportation

**Build**

1. `Transport.lua`:
   - flight availability: faction plus discovery from `GetTaxiNodesForMap`, refreshed on
     `TAXI_NODE_STATUS_CHANGED`;
   - flight-master confirmation: on `TAXIMAP_OPENED`, read `GetNumRoutes`/`TaxiGetNodeSlot` and
     promote the seen edges to **verified**, stored as learned facts;
   - learned flight times (`UnitOnTaxi` start/stop, matched to the expected edge).
2. Transport steps:
   - go to the dock;
   - show the transport name, destination and next step;
   - **I'm aboard** / **I've arrived** confirmation;
   - completion on the far continent near the far dock;
   - "missed it / other route" → recalculation.
3. Times: estimated (labelled) until measured. Waits are configurable or unknown. No schedules.

**Tests**

- **Offline:** discovered vs undiscovered routing; faction filter; multi-hop flights; transport with
  unknown wait; unavailable edge; alternative route comparison.
- **In game:** a discovered flight path, an undiscovered one, a multi-hop flight, the wrong
  faction's node, one boat, one zeppelin, and a manual confirmation (airship only if Forever has
  one: to check in game).

## Milestone 6 — Navigation UI + Hereabouts integration

**Build**

1. `NavigationUI.lua`: a compact status panel. It shows:
   - destination;
   - zone;
   - remaining distance;
   - current method;
   - next step;
   - next transport;
   - estimated remaining time;
   - Verified / Approximate status;
   - progress.

   It is anchored to the Siobi frame without changing it (below or beside it, configurable, and
   hidden when Hereabouts is attached and shows the same line). It also carries the confirm
   buttons.
2. The final API 5 in `docs/NAVIGATION_API.md`.
3. Hereabouts (separate branch in its repo): "Show on map" → `SiobiMinimap.Navigation.SetWaypoint`
   when API ≥ 5, else unchanged. Optionally, Hereabouts' bar shows Siobi's next step via callbacks.

**Tests**

- Hereabouts absent and present.
- Questie present.
- The API used from `/run`.
- Reload and logout mid-route (resume).
- Multiple characters (active destinations don't mix; saved list shared).

## Milestone 7 — Data expansion and final validation

1. Fill ground data zone by zone with Recorder walks (you, or anyone using `/smm nav record`).
   Promote client-data flights and transports to verified as they are flown and sailed.
2. Coverage report in `/smm nav debug coverage`: per zone, the counts of nodes and edges by
   confidence.
3. Final regression of the whole `NAVIGATION_TEST_PLAN.md`. README and CurseForge text. Ship on
   "ship".

## What can be built reliably, what needs data, what needs manual fallback

| Reliable (client API, after probe) | Needs curated / recorded data | Manual fallback |
|---|---|---|
| Waypoints from map clicks, saved waypoints, persistence | Ground nodes and edges (all zones) | Boarding and arrival on boats, zeppelins, airships |
| World ↔ map transforms, distance, bearing | Transport mode names and the unnamed Forever paths | Times for any leg not yet measured (labelled estimates) |
| World-map pins and lines; minimap overlay (if `UnitPosition` works) | Forever's own zones (Hyjal, Zephras Isle, Riverglades, Shen'dralas) | Position unknown in instances → navigation pauses |
| Flight discovery (`isUndiscovered`), faction | Learned flight and voyage durations | "Missed it / take another route" |
| Flight edges, flight and transport geometry (client tables) | Prerequisites (quests, levels) per edge | Straight-line bearing where there's no route (labelled) |
