# Siobi Navigation — Ground Routing Validation Gate

Ground routing is built and judged **one region at a time**. The first region is **Elwynn Forest,
Westfall and Duskwood** (region `EWD`). No other region or continent gets computed ground routes
until the `EWD` report has been reviewed and **explicitly approved**. Flights and transports are not
ground routing and are not held by this gate; outside approved regions their ground legs are
`DIRECTION_ONLY`.

**The go/no-go question is not "how many routes were generated".** It is whether the system
reliably tells routes you can walk apart from uncertain guidance.

## 1. Principle

Being close on the map does not prove you can walk between two points. A computed path is never
shown as verified just because it follows plausible terrain or looks reasonable on the map.

The routing must allow for these obstacles and never route through them silently:

- buildings;
- walls;
- rivers without a known bridge;
- cliffs and mountains;
- caves and tunnels;
- zone transitions;
- anything else the data can't show.

## 2. Confidence classes

Every ground segment, and every route, has exactly one class. The constants are
`N.CONF = { VERIFIED = "VERIFIED", APPROXIMATE = "APPROXIMATE", DIRECTION_ONLY = "DIRECTION_ONLY" }`.
They're available to the route engine, the renderers, the status line and the API.

| Class | When | Drawn as |
|---|---|---|
| `VERIFIED` | Supported by trustworthy route geometry, or by an actual traversal that a person explicitly confirmed (§6). **The client has no trustworthy ground-road geometry**, so at the start no ground segment is `VERIFIED`. | Standard line: solid bronze, 80% alpha, 2 units |
| `APPROXIMATE` | A path computed from terrain data, not confirmed traversable | Lighter line (50% alpha, 1.5 units), labelled **"Approximate"**, warning markers at each flagged spot |
| `DIRECTION_ONLY` | No reliable traversable path could be computed | **Never a line.** An edge chevron on the minimap; a short dotted pale-blue tick on the world map; text "Head southwest" |

**Rules:**

- **A route's class is the weakest class among its ground segments.** The status line also counts
  them: "2 approximate · 1 direction only".
- **Approximate never upgrades to verified automatically** (§6).
- **No false precision.** There is no percentage, score or "90% sure". The class plus named
  warnings is the whole statement.
- **Never fail outright.** If the destination has coordinates, the engine always returns guidance:
  the best computed path where one exists, otherwise `DIRECTION_ONLY` with a compass heading. The
  only "no guidance" result is "position unknown" (instances without position), and it says so.

**Example.** The destination is across a river whose crossing the data doesn't know:

```
Destination:    Westfall
Ground route:   Approximate
Next guidance:  Head southwest
Warning:        Crossing not verified
```

The approximate line is drawn up to the river and continues on the other side. A warning marker
sits at the crossing, and **no bridge is implied**.

## 3. Obstacles: what the data can and cannot show

Everything here comes from Forever's own client files (build 71309). There are no hand-drawn roads,
bridges or caves.

| Obstacle | Data available | What the computation does | Result |
|---|---|---|---|
| Buildings and enclosed structures | **Structure placements with bounding boxes**, in the terrain object files. Confirmed present: an Elwynn tile has 8 placements with sizes, plus prop placements. | Structure footprints are blocked for path-finding. A destination inside a footprint has an unknown entrance. | Paths route around structures. The last leg into a structure is `DIRECTION_ONLY` with "Inside a structure — entrance unknown" |
| City walls, enclosed settlements, very large structures | The same placements; walls are part of the large city structures | **Boxes over 250 yd are not blocked** (blocking them closes large open areas: Stormwind's box reaches over west Elwynn). They are walkable and warned. | `APPROXIMATE` + "Passes a large structure's area (city or cave) — not verified" (`LARGE_STRUCTURE`) |
| Rivers, missing bridges | Water layers in the terrain tiles (confirmed present). Bridges are structures, but a structure over water is **not assumed to be a bridge**. | Water is swim-only, at a higher cost. Any water crossing gets a warning. | `APPROXIMATE` + **"Crossing not verified"**. If a structure spans the crossing: "Structure at crossing (not verified as a bridge)" |
| Mountains, cliffs | Terrain heights | Cells steeper than the slope limit are blocked. Near-limit cells are flagged. The limit is an **assumption**, tuned by traversal results. | Blocked → path around, or `DIRECTION_ONLY`. Near limit → "Steep terrain" |
| Caves, tunnels | Terrain holes (an opening flag per terrain cell; **to confirm in the spike**) and structure interiors | The destination is below the terrain or inside a structure | Last leg `DIRECTION_ONLY` + "Cave or tunnel — entrance unknown" |
| Zone boundaries | Per-cell area IDs in the terrain tiles, and map rectangles | A crossing is computed where both sides are walkable | `APPROXIMATE` + "Zone transition not verified" until traversed |
| Props, fences, trees, invisible walls, phasing, server-side blocks | **None reliable** | Not modelled | Documented limitation. This is why `APPROXIMATE` stays approximate without a traversal. |

**Warning record** (on the route; world yards; a warning covers a stretch, from where it starts to
where it ends):

```lua
{ code = "CROSSING_UNVERIFIED", x = -10176, y = 704, x2 = -10251, y2 = 726, severity = "caution", text = "Crossing not verified (water)" }
```

Warnings are **not stored** in the data: the router derives them from the grid along each path, at
run time, so a path can't carry stale ones. The codes are:

- `CROSSING_UNVERIFIED`;
- `STRUCTURE_AT_CROSSING`;
- `STEEP`;
- `ZONE_TRANSITION_UNVERIFIED`;
- `LARGE_STRUCTURE` (added in M3, see the table);
- `INSIDE_STRUCTURE` (a stop inside a building box: that end is direction only);
- `CAVE_ENTRANCE_UNKNOWN`;
- `STEEP_DESTINATION`, `WATER_DESTINATION` (a stop on ground too steep to stand on, or in the sea or
  lava, with no open ground within 100 yd);
- `NO_PATH` (both ends are on open ground, but the grid joins them by no path);
- `OUTSIDE_VALIDATED_REGION`.

Severity:

- **`caution`**: the segment stays `APPROXIMATE`, with the warning shown.
- **`break`**: the part beyond that point is `DIRECTION_ONLY`.

**Guidance text.** "Head southwest" is the 8-point compass direction from your position to the
next point on the route (or to the destination, for direction-only). It's computed on the zone map,
where north is up, so it doesn't depend on the unverified facing convention.

## 4. Separation and extensibility

- **Calculation and rendering stay separate.** `GroundRouting.lua` and `RouteEngine.lua` produce
  route tables (segments, classes, warnings, guidance). `MapRenderer` and `MinimapRenderer` only
  read them. The offline validator runs **the same Lua route code** under lua5.1 against the same
  generated data, so it tests what ships.
- **Regions are data.** Each region is one file, `tools/validation/regions/<ID>.json`:
  - its zones (AreaTable IDs);
  - its test routes;
  - its traversal sample.

  `tools/validate_region.py <ID>` writes:
  - `docs/validation/<ID>_REPORT.md`;
  - overlay images (for review only; they're never published or committed, because they include
    the client's map art).

  Adding a region needs a new file and a run, not code changes.
- **Approval is data too.** `tools/validation/approved.json` lists the approved regions. The ground
  generator refuses to emit ground data for regions not on that list.

## 5. Region EWD: test routes

**How endpoints are chosen.** They come from client data:

- a named place (`AreaPOI`) position;
- a flight master (`TaxiNodes`);
- for sub-zones without a point, the centre of that sub-zone's terrain cells (by area ID);
- for the dungeon entrance, the in-game dungeon-entrance API.

The **"Tests"** column says what each route is meant to stress. It is **not a prediction of the
result**: the data decides the class, and traversal decides whether that class was right.

| ID | From → To | Category | Tests |
|---|---|---|---|
| EWD-01 | Goldshire → Stone Cairn Lake | Open terrain | Baseline open ground |
| EWD-02 | Sentinel Hill → Saldean's Farm | Open terrain | Baseline open ground |
| EWD-03 | Sentinel Hill → The Dust Plains | Open terrain | Long open leg; dry ground |
| EWD-04 | Goldshire → Eastvale Logging Camp | Road | Long east–west leg through forest edge |
| EWD-05 | Goldshire → Stormwind, Elwynn (flight master) | Road junction, city entrance | City wall and gate: must not pass through walls |
| EWD-06 | Darkshire → Raven Hill | Road | Long Duskwood leg; forest; graveyard structures |
| EWD-07 | Goldshire → Westbrook Garrison → Furlbrow's Pumpkin Farm | River, zone transition | Elwynn→Westfall crossing: is a crossing found or warned? |
| EWD-08 | Goldshire → Darkshire | River, zone transition, forest | Elwynn→Duskwood crossing |
| EWD-09 | Brackwell Pumpkin Patch → Ridgepoint Tower | River | Eastern Elwynn water |
| EWD-10 | Darkshire → The Hushed Bank | River bank | Waterside destination; no crossing implied |
| EWD-11 | Northshire Abbey → Goldshire | Settlement exit | Leaving an enclosed valley; building footprints |
| EWD-12 | Moonbrook → Deadmines entrance | Settlement, enclosed entrance | Entrance inside a structure (in-game endpoint only) |
| EWD-13 | Sentinel Hill → Sentinel Hill, Westfall (flight master) | Settlement interior | Short leg among structures |
| EWD-14 | Darkshire → Darkshire, Duskwood (flight master) | Settlement interior | Short leg among structures |
| EWD-15 | Twilight Grove → Brightwood Grove | Forest | Dense forest, no roads |
| EWD-16 | Tower of Azora → Brackwell Pumpkin Patch | Forest | Forest + tower structure at the start |
| EWD-17 | Sentinel Hill → Raven Hill | Zone transition | Westfall→Duskwood through hills |
| EWD-18 | Furlbrow's Pumpkin Farm → Goldshire | Zone transition | The reverse of EWD-07 (directed edges) |
| EWD-19 | Darkshire → Goldshire | Zone transition | The reverse of EWD-08 |
| EWD-20 | Goldshire → Jasperlode Mine | Cave | Underground destination: entrance unknown unless found |
| EWD-21 | Sentinel Hill → Jangolode Mine | Cave | Underground destination |
| EWD-22 | Darkshire → Roland's Doom | Cave | Underground destination |
| EWD-23 | Goldshire → Stormwind Mountains | Impassable | Mountain area: must not show a walkable line onto cliffs |
| EWD-24 | Goldshire → Thunder Falls | Cliffs, water | Waterfall and cliff area |
| EWD-25 | Sentinel Hill → Westfall Lighthouse | Coast, cliff | Coastal cliff destination |
| EWD-26 | Sentinel Hill → Gold Coast Quarry | Pit | Excavated pit: slope handling |
| EWD-27 | Darkshire → Manor Mistmantle | Enclosed building | Destination inside a structure |
| EWD-28 | Sentinel Hill → The Great Sea | Water destination | Must not route onto open sea; expect direction only |
| EWD-29 | Darkshire → Vul'Gol Ogre Mound | Mound or cave | Mound or cave; structure or terrain opening |
| EWD-30 | Westbrook Garrison → Stendel's Pond | Water body | Lake shore vs crossing |

**Traversal sample** (asked of the player: **8 routes**, the rest are reviewed offline):

| Route | Why it's in the sample |
|---|---|
| EWD-07 | Zone border and river crossing |
| EWD-08 | Zone border and river crossing |
| EWD-05 | City wall and gate |
| EWD-17 | Hills between zones |
| EWD-20 | Cave destination |
| EWD-11 | Leaving an enclosed valley |
| EWD-15 | Forest |
| EWD-26 | Slopes |

## 6. Validation process

### A. Geographic and visual validation (Claude offline + one in-game look)

| Check | How | Who |
|---|---|---|
| Geometry on the world map | Overlay each route on the zone's own map art; check the projection with the same transforms the addon uses | Offline |
| Geometry on the minimap | The offline transform suite; in game, a screenshot at 3 or 4 points on 2 routes | Offline + player |
| Player and destination coordinates | Endpoints vs client data; in game, `/smm nav test go` shows both positions | Offline + player |
| No unwarned obstacle crossing | **Independent check**: rasterize every computed segment against water, structure footprints and the slope grid. Any hit without the matching warning fails. | Offline |
| Zone transitions | Each crossing sits on a computed border cell, walkable on both sides | Offline |
| Classes visually distinct | Render test, plus world-map and minimap screenshots of one route per class | Offline + player |
| Direction-only never looks like a path | Render test: no `Line` regions exist for `DIRECTION_ONLY` segments; screenshot | Offline + player |

### B. Actual traversal validation (player, the 8 sample routes)

In-game tools (test builds only):

- **`/smm nav test list`**: lists the region's routes.
- **`/smm nav test go EWD-07`**: sets the route and starts a traversal log. Positions are recorded
  every 2 s (only while the test is active). The log keeps the distance walked, the maximum
  distance off the route, and time spent off the route.
- **`/smm nav test here <note>`**: marks a problem spot at your position (for example "no bridge
  here").
- **`/smm nav test result reached|detour|blocked|gaveup [note]`**: records the outcome.
- **`/smm nav test report`**: prints a one-line summary per tested route, for a screenshot. The full
  log is in `SiobiMinimapDB.nav.validation`, if you want to send the file.

The "detour" threshold is **proposed**: walked distance more than 1.3× the route length, or more
than 40 yd off the route for more than 15 s. It's adjustable, and the log keeps the raw numbers
either way.

**A screenshot alone is never counted as traversal.** Only a recorded log with an outcome counts.

### Scoring each traversed route

| Shown | Traversal | Verdict |
|---|---|---|
| `APPROXIMATE`, no warning on the problem spot | blocked, or a big detour | **FALSE CONFIDENCE** (the failure that matters) |
| `APPROXIMATE` with a warning at the problem spot | blocked or detour there | Correct: the warning earned its place |
| `APPROXIMATE` with warnings | reached as drawn | Conservative: acceptable; counts as warning noise |
| `APPROXIMATE`, no warnings | reached as drawn | Correct |
| `DIRECTION_ONLY` leg | any | Correct if no line was drawn and the heading pointed the right way |
| No guidance at all (with position known) | — | **HARD FAILURE** |

### Upgrading to VERIFIED

Upgrades are never automatic. A segment becomes `VERIFIED` only when **all three** hold:

1. A traversal log shows it was followed within the corridor.
2. The outcome was `reached`.
3. It was explicitly approved at the gate review, then written to `Data/Overrides.lua` with the
   log's date and build.

Before that, the player's own result is stored as a "verification candidate", and the segment stays
`APPROXIMATE`.

## 7. The regional report (`docs/validation/EWD_REPORT.md`)

Generated, then annotated. Sections:

1. **Counts.** Test routes; classified `VERIFIED` / `APPROXIMATE` / `DIRECTION_ONLY` (per route and
   per segment); traversed; reached; routing failures; false-confidence results; hard failures;
   unwarned obstacle hits from the independent check.
2. **Three separate measures, never merged:**
   - **Geographic coverage:** cells or sub-zones in the region the grid represents.
   - **Route-data coverage:** catalogue routes with a computed path, and named places attached to
     the network.
   - **Traversal validation:** routes actually walked, and their verdicts.
3. **Per route:** class, warnings with locations, length, guidance text; traversal outcome if any.
4. **Known problem locations**, with coordinates and the evidence for each (a warning, the
   independent check, or a traversal note).
5. **Data sources:** files and fileDataIDs, build, generator version.
6. **Known limitations** (the last row of §3, plus anything found).
7. **Recommended corrections:** for example slope-limit tuning, footprint padding, or warning
   thresholds.

## 8. The gate

**Presented together for review:**

1. World-map screenshots, from the game: at least one route per class, plus EWD-07 and EWD-08.
2. Minimap screenshots, from the game: the same routes, fixed and rotating.
3. Representative route examples, with offline overlays of all 30.
4. Traversal results: the 8-route table with verdicts.
5. Known limitations and unresolved issues.
6. Claude's recommendation, measured against the criteria below.

**Recommendation criteria** (proposed; they follow your stated go/no-go):

| Criterion | Required for "recommend expansion" |
|---|---|
| False-confidence results in the traversal sample | **0** |
| Unwarned obstacle hits (independent offline check, all 30 routes) | **0** |
| Hard failures (no guidance while position is known) | **0** |
| `DIRECTION_ONLY` drawn as a line, anywhere | **0** |
| Routes that successfully produced a full path | **No minimum.** Many direction-only results is acceptable if they're honest |
| Warning noise (conservative verdicts) | Reported. If it's more than half, tuning is recommended, but it doesn't block |

Eight traversals can't prove reliability. They can find false confidence. The report says so.

**Until you approve in writing, nothing is generated outside `EWD`.** After approval, each new
region gets its own catalogue file and offline report. Your traversal sample there is smaller (2–3
routes), unless the offline check finds new obstacle types.
