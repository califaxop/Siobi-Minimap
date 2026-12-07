# Siobi Navigation — Implementation Plan (revised after review)

> **Decision 2026-12-07: computed ground routes dropped.** After in-game tests in Durotar (test5,
> test6), the route line computed from terrain wasn't good enough to follow, and making it good
> would need routes walked in game. 1.2.0 ships waypoints with direction-only guidance: distance,
> heading, the status panel and the minimap marker (a diamond in view, a chevron at the edge).
> The route code, ground data, flight and boat tables and the test tools were removed from the
> addon (test7). The offline tools and reports stay in `tools/` and `docs/validation/` for the
> record; milestones 3–4's routing parts and the gate below no longer apply.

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
| No runtime terrain pathfinding | Ground network **computed offline from Forever's terrain** (`APPROXIMATE`, with warnings). `DIRECTION_ONLY` where none exists; never fails outright | Approximate route (lighter line) / "Direction only — no known path" (chevron, no line) |
| Native quest locations may be empty | Destinations from Hereabouts (Questie data) through the API | — |
| Structures known only as footprints (no walkable floors: no bridges, interiors, caves) | Footprints blocked; water crossings warned; `DIRECTION_ONLY` into structures and caves | "Crossing not verified", "Inside a structure — entrance unknown" |
| Geographic proximity ≠ traversability | Validation gate on region EWD before any expansion (`NAVIGATION_VALIDATION.md`) | Classes + warnings everywhere |

## Review decisions

| # | Question | Proposal |
|---|---|---|
| R1 | World-map click to set a waypoint | **Alt+click** (configurable) |
| R2 | Mirror the next target into the game's own waypoint and arrow | Yes, **off by default** until tested |
| R3 | Client-data flights and transports usable before seen in game | Yes, as **Approximate**, labelled. The 5 unnamed Forever transport paths stay unverified (not routed) until seen |
| R4 | Saved waypoints account-wide, the active destination per character | Yes |
| R5 | Assumed speeds and waits | **You approve the defaults at M5** (I propose numbers then, each marked as an assumption). Until approved, times show as "unknown" and only flight-vs-flight order is ranked by length |
| R6 | TomTom forwarding | Off by default |
| R7 | Offline terrain processing for ground routes | **Yes, region EWD first, then the validation gate.** If no-go: anchors + `DIRECTION_ONLY` only |
| R8 | Questie NPC patrol paths as ground evidence | **Evidence only.** They never make a segment `VERIFIED` (NPCs ignore some player obstacles) |
| R9 | Gate criteria and the traversal sample | 8 traversals; 0 false confidence, 0 unwarned obstacle hits, 0 hard failures (VALIDATION §8). For you to confirm or change |
| R10 | Detour threshold | >1.3× length, or >40 yd off route for >15 s (proposed; raw log kept) |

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

**Proposed split (risk review):** test0 is the probe only, so the coordinate and API facts are
confirmed before anything is built on them. test1 is the rest, with the world-map layer behind an
off switch.

**Exit:** probe results reported; waypoint tests pass in normal play.

## Milestone 3 — Database build + route engine (ground: region EWD only)

**Status: done offline (2026-12-07, 1.2.0-test2).** Results: `docs/validation/EWD_REPORT.md`.
Changes from the plan below:

- `RouteEngine.lua` routes **on foot only**. Flights and boats are generated and loaded, but are
  not routed until M5, when their availability (flight masters you've visited) and times exist;
  the Dijkstra/availability tests for flights move to M5 with them.
- Warnings are derived at run time from the grid, not stored per segment (VALIDATION §3).
- New warning codes: `LARGE_STRUCTURE`, `STEEP_DESTINATION`, `WATER_DESTINATION`, `NO_PATH`.
- Network nodes include sub-zones (`kind = "subzone"`, the walkable cell nearest the sub-zone's
  middle) and zone crossings (`kind = "zonecrossing"`).
- The spike's go/no-go: **go** for EWD. The grid and network build in seconds per region; the
  offline check finds 0 unwarned obstacles on the catalogue's paths; how well paths follow the real
  roads is for the traversals.

1. **Client-table database** (`tools/gen_nav_data.py`, run by Claude), **all continents**:
   - places (372 `AreaPOI`), flight masters, docks;
   - flight edges and geometry;
   - transport edges;
   - zones;
   - generated-file headers and a diff report.

   These are not ground routing, so the gate doesn't hold them.
2. **Ground network for region EWD only** (Elwynn Forest, Westfall, Duskwood;
   `tools/gen_ground.py`, run by Claude). The generator refuses regions not listed in
   `tools/validation/approved.json`. It covers:
   - terrain heights, water, and structure placements with footprints (from the terrain object
     files);
   - terrain holes and per-cell area IDs;
   - the walkability grid, zone crossings, anchor-to-anchor paths, simplified polylines;
   - **per-segment warnings** (VALIDATION §3).
3. `WorldData.lua` (load, index, validate, coverage).
4. `RouteEngine.lua` (Dijkstra, availability, unlock alternative).
5. `GroundRouting.lua`:
   - attach to the computed network;
   - classes `VERIFIED` / `APPROXIMATE` / `DIRECTION_ONLY`, and warnings;
   - compass guidance;
   - **never fails outright** (falls back to `DIRECTION_ONLY`);
   - outside EWD, every ground leg is `DIRECTION_ONLY` + "Outside validated region".
6. `Navigation.lua`: steps, arrival, deviation, throttled recalculation, cache.
7. `/smm nav coverage`.
8. **Validation tooling** (VALIDATION §4):
   - `tools/validation/regions/EWD.json` (30 routes, 8-route traversal sample);
   - `tools/validate_region.py`, which runs the shipped Lua route code under lua5.1;
   - the **independent obstacle check**;
   - overlay images for review (not published);
   - the first draft of `docs/validation/EWD_REPORT.md`.

**Offline tests:**

- Dijkstra (time not distance; directed; unreachable).
- Availability (unverified never used; undiscovered only as an alternative).
- Data integrity (ends exist; unique IDs; every row has a source).
- `DIRECTION_ONLY` never appears as an edge in data and never gets geometry.
- The route class is the weakest of its segments.
- Nothing becomes `VERIFIED` without an approved override.
- Guidance is always returned when position is known.
- Every water crossing, structure footprint hit and near-limit slope on a path carries its warning.

**In game:** nothing required. If you like, have a look at the overlay pictures.

## Milestone 4 — Rendering (+ traversal tools)

**Status: built (2026-12-07, 1.2.0-test4); offline tests pass; in-game checks pending.** Files:
`RouteDraw.lua` (pools, clipping, styles), `MapRenderer.lua`, `MinimapRenderer.lua`,
`StatusPanel.lua`, `NavTest.lua`, `Data/Validation_EWD.lua` (generated by `validate_region.py`;
test builds only — drop it from the toc for a release). Notes:

- Warnings on the world map are yellow diamonds (no "!" text: a font string on the zoomed canvas
  doesn't keep its size reliably). The status panel and `/smm nav` name them.
- The minimap's scale (half the side = `GetViewRadius()`) is checked by eye in game;
  `/smm nav test scale <factor>` adjusts it if the marker and the game's own icon disagree.
- Settings: `/smm nav map | minimap | panel on | off`; Shift+drag moves the panel.

1. World-map renderer:
   - data provider, pins, pooled lines;
   - `VERIFIED`, `APPROXIMATE` and transport styles;
   - warning markers;
   - the `DIRECTION_ONLY` indicator, never a line;
   - no pin churn in combat.
2. Minimap renderer:
   - child of `Minimap`, clipped, mouse off;
   - rotation-aware;
   - local segment, next target, destination, edge chevron.
3. Overlay on/off settings, independent of navigation.
4. Status line: destination, class, next guidance, warnings (VALIDATION §2 example).
5. `/smm nav test …` traversal tools (test builds only; VALIDATION §6B).

**Offline:**

- transforms for four corners × both rotation modes;
- pooling;
- no `Line` regions for `DIRECTION_ONLY`.

**In game:** the map and minimap checks in the test plan.

## Gate — Region DMB validation (VALIDATION §8)

**Changed 2026-12-07:** the gate region is DMB (Durotar, Mulgore, The Barrens), approved in writing,
because the tester plays Horde. EWD stays generated and checked offline. gen_ground 3 (finer slope
from the terrain's triangles) applies to both.

1. Claude: the final report, the overlays, the independent check, and a recommendation against
   the criteria.
2. You:
   - the **8 sample traversals** (`/smm nav test go …` → `result …`);
   - world-map and minimap screenshots of one route per class, plus DMB-07 and DMB-11.

   That's roughly one evening of riding in three neighbouring zones.
3. Review together. **Nothing outside EWD and DMB is generated until you approve.**

By default M5 and later wait for this approval too. They don't touch ground data, so they can
start earlier if you say so.

## Milestone 4b — Ground expansion (only after gate approval)

Region by region (for example the rest of Eastern Kingdoms in a few regions, then Kalimdor, then
Forever's zones). Each region gets:

- a catalogue file;
- the offline report and independent check;
- **2–3 traversals** (more only if the check finds new obstacle types);
- your approval in `approved.json`.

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

1. Walkable structure floors (bridges, city interiors) from the client's structure geometry, if the
   gate report shows it matters. Until then, structures are footprints only.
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
| M3 | — | Look at the overlay pictures |
| M4 | Look at the map and minimap while navigating | — |
| Gate | 8 sample traversals in Durotar, Mulgore and The Barrens; screenshots of the map and minimap | — |
| M4b (each region) | 2–3 traversals | — |
| M5 | Approve assumed speeds and waits; press Boarded / Arrived on your next boat or zeppelin; **open any flight master once per continent** (the client's API doesn't say which flights you know, audit §B.10a) | Fly a route so timings become measured |
| M6 | Try "Show on map" from Hereabouts | — |
| M7 | Review the coverage report | Verify a specific flagged spot with `/smm nav record` |

**No milestone requires visiting zones, flight masters, docks or roads for data collection.** The
gate's 8 traversals check the system's honesty; they aren't a survey.

## What is reliable, what is estimated, what is manual

| Reliable (client data/API) | Estimated (labelled) | Manual (player) |
|---|---|---|
| Waypoints, map transforms, distances | Flight and voyage times until measured | Boarding and arrival confirmation |
| Flight network and discovery, faction | Transport waits | Optional verification of specific records |
| Transport docks and directions (named paths) | Ground routes computed from terrain (`APPROXIMATE` + warnings) | Gate traversals; explicitly approved upgrades to `VERIFIED` |
| Named places, zones, dungeon entrances | Detour factor for direction-only legs | — |
| Quest destinations (via Hereabouts and Questie) | — | — |
