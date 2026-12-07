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
| P1 | `/smm probe nav` in a city | Each function present or missing; position from both sources agrees | Not run |
| P2 | Same, inside any dungeon you enter | Whether position is available there (else navigation pauses with a message) | Not run |
| P3 | Same at two minimap zoom levels | `GetViewRadius` values; a probe marker sits on a known icon | Not run |
| P4 | Same in a zone with flight masters | Discovery list matches what the flight master shows | Not run |
| P5 | Same with a quest in the log | Whether native quest waypoints are filled (expected: maybe not; Hereabouts is the source either way) | Not run |

## 1. Waypoints

| ID | Test | Status |
|---|---|---|
| W1 | Alt+click on the world map creates a waypoint (pin, status line) | Not run |
| W2 | Plain click, Ctrl+click and right-click behave as before | Not run |
| W3 | Click the pin → navigation starts | Not run |
| W4 | New waypoint replaces the active one | Not run |
| W5 | `/smm nav clear` removes pin and overlays | Not run |
| W6 | Save / name / note / re-select / remove | Not run |
| W7 | `/reload` and logout keep active and saved waypoints | Not run |
| W8 | Zone and continent change: waypoint kept, distance updates or shows "other continent" | Not run |
| W9 | Flight master / dungeon entrance / Blizzard waypoint as destination | Not run |
| W10 | Second character: own active waypoint, shared saved list | Not run |

## 2. Route quality states and labels

| ID | Test | Status |
|---|---|---|
| Q1 | A route through computed ground segments is drawn as **Approximate** (lighter line) and named so | Not run |
| Q2 | Where no ground data exists, only the **direction-only** indicator shows (no line along the ground; "Direction only — no known path") | Not run |
| Q3 | A verified segment (after an optional verification) is drawn solid and named "verified" | Not run |
| Q4 | The status line summarises step quality ("3 of 5 steps verified · times estimated") | Not run |
| Q5 | No screen anywhere says "optimal", "road" or "exact time" for estimated data | Not run |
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
| G3 | A city or bridge area flagged in coverage → direction only there, labelled | Not run |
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

## 9. Offline suites

| Suite | Milestone | Status |
|---|---|---|
| Coordinate transforms (vs UiMapAssignment; minimap four corners × two modes) | M2 / M4 | Not run |
| Waypoint CRUD and persistence | M2 | Not run |
| Generated data integrity (sources, IDs, ends; no direct-bearing edges in data) | M3 | Not run |
| Dijkstra and availability (unverified never routed) | M3 | Not run |
| Ground states and labels (verified / approximate / bearing) | M3 / M4 | Not run |
| Transport state machine (all transitions, never auto-boarded) | M5 | Not run |
| Time records (estimate / calibrated / measured display) | M5 | Not run |
| Coverage computation | M3 | Not run |
| API contract (API 4 unchanged; API 5 incl. `SetDestination` candidates) | M2 / M6 | Not run |
