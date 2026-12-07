# Siobi Navigation — Implementation Plan (revised after review)

Siobi Navigation is a **best-available** navigation system, not a GPS or a terrain engine. The
database is built by Claude from compatible sources. **Navigation must be useful without any player
data collection.** Player input is limited to two things:

- confirming boarding and arrival on boats and zeppelins;
- optionally verifying specific records.

Each milestone ends with:

- offline tests;
- a test build `SiobiMinimap-1.2.0-testN.zip`;
- the in-game checks in `NAVIGATION_TEST_PLAN.md`.

Those checks are a short list you run in normal play, never a survey. The next milestone starts
only after your approval, with no critical defect open. Work happens on release branches, and
nothing reaches `main` until "ship".

## Accepted limitations and their fallbacks

| Limitation | Fallback | Shown as |
|---|---|---|
| No flight or voyage durations in the client | Length ÷ assumed speed. One measured trip calibrates the mode; per-route measurements replace estimates as you travel | "~12 min (estimated)", "(measured, 3×)" |
| No transport schedules or live state | Assumed average wait (setting). Manual boarding and arrival confirmation. An optional prompt at the dock | "wait unknown — assumed ~5 min"; Boarded / Arrived buttons |
| No runtime terrain pathfinding | Ground network **computed offline from Forever's terrain** (approximate). Direct bearing where none exists | Approximate route (lighter line) / "Direction only — no known path" (chevron, no line) |
| Native quest locations may be empty | Destinations from Hereabouts (Questie data) through the API | — |
| No building, bridge or cave data in the first terrain pass | Flagged zones. Direct bearing inside them | Coverage flags; "Direction only" |

## Review decisions

| # | Question | Proposal |
|---|---|---|
| R1 | World-map click to set a waypoint | **Alt+click** (configurable) |
| R2 | Mirror the next target into the game's own waypoint and arrow | Yes, **off by default** until tested |
| R3 | Client-data flights and transports usable before seen in game | Yes, as **Approximate**, labelled. The 5 unnamed Forever transport paths stay unverified (not routed) until seen |
| R4 | Saved waypoints account-wide, the active destination per character | Yes |
| R5 | Assumed speeds and waits | **You approve the defaults at M5** (I propose numbers then, each marked as an assumption). Until approved, times show as "unknown" and only flight-vs-flight order is ranked by length |
| R6 | TomTom forwarding | Off by default |
| R7 | Offline terrain processing for ground routes (new) | **Yes, as an M3 spike with a go/no-go.** If no-go: anchors + direct bearing only |

## Milestone 2 — Waypoints and the in-game API check

1. `/smm probe nav`: one command, run once, in a city. It answers the to-verify items from the audit
   (position axes, facing, view radius, flight discovery, quest waypoints, dungeon entrances). No
   travel is needed.
2. Core additions: `ns.Off`, deep `nav` defaults, `SiobiMinimapCharDB`, `/smm nav`.
3. `Coords.lua`.
4. `Waypoint.lua` (active, saved, named, notes, persistence).
5. Alt+click on the world map; destination pin; picking flight masters, dungeon entrances and the
   Blizzard user waypoint as destinations.
6. API 5 skeleton: `SetWaypoint`, `SetDestination` (candidates), `ClearWaypoint`,
   `GetActiveWaypoint`, callbacks.
7. Status line: destination, zone, distance, **"Direction only"** (no routing yet).

**Exit:** probe results reported; waypoint tests pass in normal play.

## Milestone 3 — Database build + route engine

1. **Client-table database** (`tools/gen_nav_data.py`, run by Claude):
   - places (372 `AreaPOI`), flight masters, docks;
   - flight edges and geometry;
   - transport edges;
   - zones;
   - generated-file headers and a diff report.
2. **Terrain spike** (`tools/gen_ground.py`, run by Claude), on one continent region first (for
   example Elwynn, Westfall and Duskwood). It covers:
   - download → walkability grid → zone crossings → anchor-to-anchor paths → simplified polylines;
   - size and quality report;
   - an overlay picture of the computed paths on the client's own map art (for your by-eye review,
     not published).

   **Go/no-go with you**, then all continents, Forever's zones included.
3. `WorldData.lua` (load, index, validate, coverage).
4. `RouteEngine.lua` (Dijkstra, availability, unlock alternative).
5. `GroundRouting.lua` (attach to the computed network; direct-bearing links where needed).
6. `Navigation.lua`: steps, arrival, deviation, throttled recalculation, cache.
7. `/smm nav coverage`.

**Offline tests:**

- Dijkstra (time not distance; directed; unreachable).
- Availability (unverified never used; undiscovered only as an alternative).
- Data integrity (ends exist; unique IDs; every row has a source).
- Direct bearing never appears as a ground edge.

**In game** (normal play): a short trip in your current zone; one inter-zone trip; walking off route.

## Milestone 4 — Rendering

1. World-map renderer:
   - data provider, pins, pooled lines;
   - verified, approximate and transport styles;
   - the **direction-only** indicator distinct from routes;
   - no pin churn in combat.
2. Minimap renderer:
   - child of `Minimap`, clipped, mouse off;
   - rotation-aware;
   - local segment, next target, destination, edge chevron.
3. Overlay on/off settings, independent of navigation.

**Offline:** transforms for four corners × both rotation modes; pooling. **In game:** the map and
minimap checks in the test plan, done wherever you happen to be.

## Milestone 5 — Transportation

1. Flight availability: discovery and faction. A flight master's live route list confirms the edges
   it shows (automatic when you open one).
2. Flight timing: `UnitOnTaxi` start/stop → `learned` (automatic). Calibration factor.
3. The transport state machine (ARCHITECTURE §6.1):
   - approaching → ready to board (optional prompt) → boarded → in transit → arrival confirmation
     → arrived → continue;
   - plus missed / other route.
4. Assumed speeds and waits: **you approve the defaults (R5).** Labels everywhere.

**Offline:** discovered vs undiscovered; faction; multi-hop; every state-machine transition,
including "never pressed Boarded"; unknown wait; alternatives. **In game:** the next flight and the
next boat or zeppelin you take anyway.

## Milestone 6 — Status UI + Hereabouts

1. Status panel:
   - destination, zone, remaining distance, method;
   - next step, next transport;
   - estimated time (labelled);
   - step-quality summary;
   - progress;
   - Boarded / Arrived / Other route buttons.
2. `docs/NAVIGATION_API.md`, the final API 5.
3. Hereabouts (separate branch): "Show on map" → `SetDestination` with candidate points when
   API ≥ 5; quest givers, objectives, turn-ins, dungeon and progression places. Otherwise 3.1.0
   behaviour.

## Milestone 7 — Quality pass (Claude-driven)

1. Building-collision pass for cities and bridges, if M3's results show it matters. Same offline
   process, adding the client's building geometry.
2. Re-generate for the current Forever build; diff report.
3. Coverage report reviewed with you. Zones flagged poor get a direction-only status, **not**
   player surveys.
4. Optional: merge any timings or verifications you've accumulated (`learned`, `verified`) into
   `Data/Overrides.lua`.
5. Final regression; README; ship on "ship".

## Player participation, by milestone

| Milestone | You | Optional |
|---|---|---|
| M2 | Run `/smm probe nav` once; set, save and clear a few waypoints | — |
| M3 | Review the terrain spike picture; take one or two routes you'd take anyway | — |
| M4 | Look at the map and minimap while navigating | — |
| M5 | Approve assumed speeds and waits; press Boarded / Arrived on your next boat or zeppelin | Fly a route so timings become measured |
| M6 | Try "Show on map" from Hereabouts | — |
| M7 | Review the coverage report | Verify a specific flagged spot with `/smm nav record` |

**No milestone requires visiting zones, flight masters, docks or roads for data collection.**

## What is reliable, what is estimated, what is manual

| Reliable (client data/API) | Estimated (labelled) | Manual (player) |
|---|---|---|
| Waypoints, map transforms, distances | Flight and voyage times until measured | Boarding and arrival confirmation |
| Flight network and discovery, faction | Transport waits | Optional verification of specific records |
| Transport docks and directions (named paths) | Ground routes computed from terrain | — |
| Named places, zones, dungeon entrances | Detour factor for direction-only legs | — |
| Quest destinations (via Hereabouts and Questie) | — | — |
