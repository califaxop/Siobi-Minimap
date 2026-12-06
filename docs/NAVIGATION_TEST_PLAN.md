# Siobi Navigation — Test Plan

**Status values:**

- **Not run**
- **Pass (offline)**: `tests/run.lua` on the mock. It never proves what the client draws.
- **Pass (in game, date, build)**: reported from the game.
- **Fail**: with notes.

Nothing is marked passed unless it was actually run. All entries start as **Not run**.

Each in-game test names its setup. Standard setup:

- Siobi Minimap test build, `/reload`.
- `/smm probe nav` printed once per session and pasted when reporting.

## 0. Probe (M2, first)

| ID | Test | Expected | Status |
|---|---|---|---|
| P1 | `/smm probe nav` in a city, outdoors | Every listed function present/missing; position from both sources agrees within 1 yd | Not run |
| P2 | Probe inside a dungeon | Whether `UnitPosition` / `GetPlayerMapPosition` return nil | Not run |
| P3 | Probe at each minimap zoom level | `GetViewRadius` values; marker drawn on a known icon lines up (by eye) | Not run |
| P4 | Probe in a zone with flight masters | `GetTaxiNodesForMap` count; undiscovered count matches the flight master's map | Not run |
| P5 | Probe with a quest in the log | Whether `C_QuestLog.GetNextWaypoint` returns coordinates on Forever | Not run |
| P6 | Probe while flying | `UnitOnTaxi` true; `GetPlayerFacing` value (nil?) | Not run |

## 1. Waypoints

| ID | Test | Status |
|---|---|---|
| W1 | Alt+click on the world map creates a waypoint at that spot (pin appears; status shows name/zone/distance) | Not run |
| W2 | Plain click, Ctrl+click and right-click still do what they did (zoom in, Blizzard waypoint, zoom out) | Not run |
| W3 | Click the waypoint pin → navigation starts | Not run |
| W4 | Set a second waypoint → replaces the active one | Not run |
| W5 | `/smm nav clear` → no active waypoint, pins and overlay gone | Not run |
| W6 | Save, name, note, re-select, remove a saved waypoint | Not run |
| W7 | `/reload` and logout/login keep the active and saved waypoints | Not run |
| W8 | Change zone; change continent (boat/zeppelin): waypoint unchanged, distance updates or shows "other continent" | Not run |
| W9 | Pick a flight master pin / dungeon entrance / Blizzard user waypoint as destination | Not run |
| W10 | Second character: own active waypoint, shared saved list | Not run |

## 2. World map

| ID | Test | Status |
|---|---|---|
| M1 | Route drawn on zone map, continent map, city map | Not run |
| M2 | Zoom in/out and pan: lines and pins stay on the right places | Not run |
| M3 | Switch maps while open: route redrawn for the shown map; off-map parts hidden | Not run |
| M4 | Questie pins still show and click; no overlap errors | Not run |
| M5 | Open the map in combat: no errors, no blocked-action messages | Not run |
| M6 | A map-resizing addon (if you use one) | Not run |

## 3. Minimap

| ID | Test | Status |
|---|---|---|
| N1 | Fixed minimap: route segment points the right way; walk along it | Not run |
| N2 | Rotating minimap: turn on the spot: route stays on the ground under it | Not run |
| N3 | Destination in each of the four corners (both modes) | Not run |
| N4 | Zoom in/out: route scales with the map | Not run |
| N5 | Zone and map transitions (incl. indoor/hybrid map) | Not run |
| N6 | Border, header, coordinates, zoom buttons, queue eye unchanged; Hereabouts attached below unchanged | Not run |
| N7 | Route overlay off (setting) while navigation continues | Not run |

## 4. Ground routing

| ID | Test | Status |
|---|---|---|
| G1 | Short local route (same town) | Not run |
| G2 | Long same-zone route | Not run |
| G3 | Inter-zone route (via a curated crossing) | Not run |
| G4 | Approximate route is labelled as such | Not run |
| G5 | No data → labelled bearing only, never called a route | Not run |
| G6 | Walk off the route → recalculates within ~10 s | Not run |
| G7 | Destination changed mid-route → new route | Not run |

## 5. Transportation

| ID | Test | Status |
|---|---|---|
| T1 | Discovered flight path used; departure flight master named | Not run |
| T2 | Undiscovered flight path not used; shown as "faster after unlock" if it would be | Not run |
| T3 | Multi-hop flight; learned time stored after landing | Not run |
| T4 | Other faction's flight master never used | Not run |
| T5 | Boat route: go to dock → "I'm aboard" → arrival → next step | Not run |
| T6 | Zeppelin route, same | Not run |
| T7 | Airship (only if Forever has one) | Not run |
| T8 | Unknown wait shown as unknown, not as a number | Not run |
| T9 | Missed transport → "other route" recalculates | Not run |
| T10 | Alternative route comparison shown with its unlock | Not run |

## 6. Persistence and compatibility

| ID | Test | Status |
|---|---|---|
| C1 | Existing 1.1.0 settings untouched after updating (buttons in menu, housed buttons, on/off) | Not run |
| C2 | Existing `/smm` commands unchanged (`probe`, `probe rect/square`, `buttons`, `on/off`, `errors`) | Not run |
| C3 | Navigation disabled → behaves as 1.1.0 (no frames, no events beyond setup) | Not run |
| C4 | Hereabouts absent | Not run |
| C5 | Hereabouts present, its "Show on map" uses Siobi navigation | Not run |
| C6 | Questie present | Not run |
| C7 | Another minimap addon present → minimap renderer stays off, world map still works | Not run |
| C8 | `/smm errors` empty after a full session of the above | Not run |

## 7. Offline suites (added per milestone)

| Suite | Milestone | Status |
|---|---|---|
| Coordinate transforms (map↔world vs UiMapAssignment; minimap-local, four corners, both rotation modes) | M2 / M4 | Not run |
| Waypoint CRUD and persistence | M2 | Not run |
| Dijkstra and availability states | M3 | Not run |
| Generated data integrity | M3 | Not run |
| Deviation / recalculation timing | M3 | Not run |
| Render pooling (no growth) | M4 | Not run |
| Transport availability and alternatives | M5 | Not run |
| API contract (API 4 unchanged, API 5 shape) | M2 / M6 | Not run |
