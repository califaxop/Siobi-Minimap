# Siobi Navigation — Test Plan (revised after review)

**Status values:**

- **Not run**
- **Pass (offline)**: `tests/run.lua` on the mock. It never proves what the client draws.
- **Pass (in game, date, build)**: reported from the game.
- **Fail**: with notes.

Nothing is marked passed unless it was actually run. All entries start as **Not run**.

**In-game tests are done in normal play** (wherever you are, on trips you'd take anyway). None of
them is a data-collection survey.

## 0. Probe (M2)

| ID | Test | Expected | Status |
|---|---|---|---|
| P1 | `/smm probe nav` in a city | Each function present or missing; position from both sources agrees | **Pass (in game, 2026-12-07, 71309)**: audit §B.10a |
| P2 | Same, inside any dungeon you enter | Whether position is available there (else navigation pauses with a message) | Not run |
| P3 | Same at two minimap zoom levels | `GetViewRadius` values; a probe marker sits on a known icon | Not run |
| P4 | Same in a zone with flight masters | Discovery list matches what the flight master shows | Not run |
| P5 | Same with a quest in the log | Whether native quest waypoints are filled (expected: maybe not; Hereabouts is the source either way) | Not run |

## 1. Waypoints

| ID | Test | Status |
|---|---|---|
| W1 | Alt+click on the world map creates a waypoint (pin, status line) | **Pass (in game, 2026-12-07, 71309)** |
| W2 | Plain click, Ctrl+click and right-click behave as before | **Pass (in game, 2026-12-07, 71309)** |
| W3 | Click the pin → navigation starts | Not run |
| W4 | New waypoint replaces the active one | Not run |
| W5 | `/smm nav clear` removes pin and overlays | Not run |
| W6 | Save / name / note / re-select / remove | **Pass (in game, 2026-12-07, 71309)** for save and list (note, go, remove: offline only) |
| W7 | `/reload` and logout keep active and saved waypoints | **Pass (in game, 2026-12-07, 71309)** (/reload) |
| W8 | Zone and continent change: waypoint kept, distance updates or shows "other continent" | **Partly pass (in game, 2026-12-07, 71309, test3)**: in Kalimdor with an Elwynn waypoint, "other continent" names both continents and the route is direction only with the reason; a Durotar waypoint shows distance, heading and "Outside the validated region". Changing continent with a waypoint set: not run |
| W9 | Flight master / dungeon entrance / Blizzard waypoint as destination | **Pass (in game, 2026-12-07, 71309)** for flight masters. Dungeon entrances: no client API on Forever (audit §B.10a). Blizzard pin (`/smm nav pin`): offline only |
| W10 | Second character: own active waypoint, shared saved list | **Pass (in game, 2026-12-07, 71309)** |
| W11 | Walking to the pin: "arrived" within 10 yd, waypoint cleared | **Pass (in game, 2026-12-07, 71309)** |
| W12 | World map opened in combat: no blocked action, `/smm errors` empty | **Pass (in game, 2026-12-07, 71309)** |

## 2. Route quality states and labels

| ID | Test | Status |
|---|---|---|
| Q1 | A route through computed ground segments is drawn as **`APPROXIMATE`** (lighter line) and named so, with warning markers | Not run |
| Q2 | Where no ground data exists, only the **`DIRECTION_ONLY`** indicator shows (no line along the ground; "Direction only — no known path"; "Head southwest") | Not run |
| Q3 | A verified segment (after an optional verification) is drawn solid and named "verified" | Not run |
| Q4 | The status line summarises step quality ("3 of 5 steps verified · times estimated") | Not run |
| Q5 | No screen anywhere says "optimal", "road" or "exact time" for estimated data | Not run |
| Q7 | Across an unknown crossing the status reads: destination · "Ground route: Approximate" · "Next guidance: Head …" · "Warning: Crossing not verified" | Not run |
| Q8 | Nothing becomes `VERIFIED` without an explicitly approved traversal | Not run (offline + in game) |
| Q6 | An `unverified` edge (for example an unnamed Forever transport) never appears in a route | Not run (offline + in game) |

## 3. World map

| ID | Test | Status |
|---|---|---|
| M1 | Route on zone, continent and city maps | Not run |
| M2 | Zoom and pan keep lines on place | Not run |
| M3 | Switching maps redraws; off-map parts hidden | Not run |
| M4 | Questie pins still show and click | Not run |
| M5 | Map opened in combat: no errors or blocked actions | Not run |

## 4. Minimap

| ID | Test | Status |
|---|---|---|
| N1 | Fixed minimap: segment points the right way while walking | Not run |
| N2 | Rotating minimap: turning on the spot keeps the route on the ground | Not run |
| N3 | Target in each of the four corners, both modes | Not run |
| N4 | Zoom in/out scales the route | Not run |
| N5 | Zone, map and indoor transitions | Not run |
| N6 | Border, header, coordinates, zoom buttons, queue eye, Hereabouts below: unchanged | Not run |
| N7 | Route overlay off while navigation continues | Not run |

## 5. Ground routing

| ID | Test | Status |
|---|---|---|
| G1 | Short trip in your current zone | Not run |
| G2 | Inter-zone trip through a computed zone crossing | Not run |
| G3 | A destination inside a structure or cave → last leg `DIRECTION_ONLY`, "entrance unknown" | Not run |
| G6 | Outside region EWD (before approval): every ground leg `DIRECTION_ONLY` + "Outside validated region" | Not run |
| G4 | Walking off route → recalculation within ~10 s | Not run |
| G5 | Destination changed mid-route → new route | Not run |

## 6. Transportation

| ID | Test | Status |
|---|---|---|
| T1 | Discovered flight used; departure flight master named | Not run |
| T2 | Undiscovered flight not used; shown as "faster after unlock" when it would be | Not run |
| T3 | Taking a flight and landing advance automatically (`UnitOnTaxi`); time stored as measured | Not run |
| T4 | Other faction's flight master never used | Not run |
| T5 | Boat or zeppelin: APPROACHING → READY_TO_BOARD prompt at the dock → **Boarded** → IN_TRANSIT → **Arrived** → next step | Not run |
| T6 | Arriving without pressing anything: the navigator asks before advancing (never assumes) | Not run |
| T7 | **Other route** at the dock → recalculation | Not run |
| T8 | Wait shown as "unknown — assumed ~N min", never as a departure time | Not run |
| T9 | Estimated times shown with "~" and "(estimated)"; measured with count and date | Not run |
| T10 | One measured flight → other flights show "(estimated, calibrated)" | Not run |

## 7. Coverage diagnostics

| ID | Test | Status |
|---|---|---|
| D1 | `/smm nav coverage` lists geographic, node, connection and verified-route coverage per zone | Not run |
| D2 | A zone with no ground network shows geographic ✓ but low connection coverage (not "covered") | Not run |
| D3 | `/smm probe` shows nav counts: nodes, edges by confidence, renderer states | Not run |

## 8. Persistence and compatibility

| ID | Test | Status |
|---|---|---|
| C1 | 1.1.0 settings untouched after updating | Not run |
| C2 | Existing `/smm` commands unchanged | Not run |
| C3 | Navigation disabled → behaves as 1.1.0 | Not run |
| C4 | Hereabouts absent | Not run |
| C5 | Hereabouts present: "Show on map" sends candidates; Siobi routes to the best one | Not run |
| C6 | Questie present (and absent: navigation still works; quest destinations need Hereabouts + Questie) | Not run |
| C7 | Other minimap addon: minimap renderer off, world map fine | Not run |
| C8 | `/smm errors` empty after a session | Not run |

## 8a. Regional validation gate — DMB (details: `NAVIGATION_VALIDATION.md`)

The gate region is **DMB** (Durotar, Mulgore, The Barrens), approved 2026-12-07 because the tester
plays Horde. EWD (Elwynn, Westfall, Duskwood) is generated and checked offline only
(`docs/validation/EWD_REPORT.md`).

Offline, all 30 catalogue routes (DMB-01 … DMB-30):

| ID | Test | Status |
|---|---|---|
| V1 | Every route returns guidance (0 hard failures) | **Pass (offline, 2026-12-07, gen_ground 3)**: 28 planned, 2 in game only, 0 errors |
| V2 | Independent obstacle check: 0 unwarned hits | **Pass (offline, 2026-12-07)**: 138 obstacles named, 0 unwarned (EWD: 111, 0) |
| V3 | Overlays: geometry sits on the map art; crossings on computed border cells | Not run |
| V4 | Report generated, with geographic, route-data and traversal measures kept apart | **Pass (offline)**: `docs/validation/DMB_REPORT.md` |

Traversal sample (player; `/smm nav test go <ID>` → `result …`):

| Route | Shown class / warnings | Outcome | Verdict | Status |
|---|---|---|---|---|
| DMB-11 Valley of Trials → Razor Hill | — | — | — | Not run |
| DMB-04 Razor Hill → Sen'jin Village | — | — | — | Not run |
| DMB-07 Razor Hill → Far Watch Post → The Crossroads | — | — | — | Not run |
| DMB-18 Razor Hill → Skull Rock | — | — | — | Not run |
| DMB-13 The Crossroads → its flight master | — | — | — | Not run |
| DMB-02 The Crossroads → The Forgotten Pools | — | — | — | Not run |
| DMB-12 Camp Narache → Bloodhoof Village | — | — | — | Not run |
| DMB-08 Bloodhoof Village → Camp Taurajo | — | — | — | Not run |

Screenshots (player): world map and minimap, fixed and rotating, of one route per class, plus DMB-07
and DMB-11. **Status: Not run.** A screenshot is never counted as traversal.

## 9. Offline suites

| Suite | Milestone | Status |
|---|---|---|
| Coordinate transforms (vs UiMapAssignment; minimap four corners × two modes) | M2 / M4 | **Pass (offline, 2026-12-07)** for map↔world, bearing, compass, facing (with the in-game walk's numbers), minimap offsets fixed/rotating, and the four corners fixed, facing west and facing south (M4). Zone-map coordinates from UiMapAssignment agree with Goldshire's known 42, 65 (validation report) |
| Waypoint CRUD and persistence | M2 | **Pass (offline, 2026-12-07)**, incl. a second character, arrival, the click handler's modifiers and combat deferral |
| Generated data integrity (sources, IDs, ends; no `DIRECTION_ONLY` edges or geometry in data; no ground data outside approved regions) | M3 | **Pass (offline, 2026-12-07)**: every record has a source (0 dropped at load); the generator refuses regions not in `approved.json` |
| Dijkstra and availability (unverified never routed) | M3 / M5 | Ground Dijkstra: **pass (offline, 2026-12-07)**. Flights and boats aren't routed before M5, so availability is tested there |
| Ground classes and labels (`VERIFIED` / `APPROXIMATE` / `DIRECTION_ONLY`); route class = weakest segment; guidance always returned | M3 / M4 | **Pass (offline, 2026-12-07)** for M3: classes, weakest leg, never `VERIFIED` by itself, guidance on every plan incl. nonsense coordinates. Labels on the map: M4 |
| Independent obstacle check (every water / structure / steep hit on a path has its warning) | M3 / Gate | **Pass (offline, 2026-12-07)**: 28 catalogue routes, 0 unwarned of 55 obstacles met (`tools/validate_region.py`) |
| Renderer: no `Line` regions for `DIRECTION_ONLY` | M4 | **Pass (offline, 2026-12-07)**: world map and minimap, plus lines inside the square and clear of the arrow (fixed and rotating), canvas bounds, pooling, switches |
| Transport state machine (all transitions, never auto-boarded) | M5 | Not run |
| Time records (estimate / calibrated / measured display) | M5 | Not run |
| Coverage computation | M3 | **Pass (offline, 2026-12-07)** (`GetCoverage`, `/smm nav coverage`) |
| API contract (API 4 unchanged; API 5 incl. `SetDestination` candidates) | M2 / M6 | **Pass (offline, 2026-12-07)** for M2 |
