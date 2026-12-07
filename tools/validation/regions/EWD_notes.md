## Annotations (hand-written, 2026-12-07)

### Reading the results

- **Most `DIRECTION_ONLY` results come from where the catalogue's stops are, not from failed
  routing.** The client's points for Sentinel Hill, Westbrook Garrison and Northshire Abbey lie
  inside building boxes, so every route starting or ending there walks from open ground beside the
  building and gives only a direction for the last 30–60 yd ("Inside a structure — entrance
  unknown"). In game you start where you stand, so this mostly affects these test endpoints.
  Routes affected: EWD-02, 03, 07, 11, 13, 17, 26, 30 (start) and EWD-04, 07, 09, 20, 22 (end).
- **No-path results** (`NO_PATH`), each honest about why:
  - EWD-15 (Twilight Grove): the grove's ground is a pocket closed off by slopes over 50° in the
    grid. In the game it is reachable on foot, so either the slope rule is too strict there or the
    way in is narrower than a cell. A traversal sample route: expected to show where.
  - EWD-21 (Jangolode Mine): the mine's sub-zone middle is inside the mine's entrance structure;
    the nearest open cell is a pocket inside that box.
  - EWD-24 (Thunder Falls): the falls' middle sits among cliffs and water with no grid path.
  - EWD-25 (Westfall Lighthouse): the sub-zone's middle falls on a rock in the sea; the lighthouse
    itself stands on the cliff, which the area-middle rule misses.
- **EWD-05** (Stormwind's flight master) is outside the region: Stormwind City is its own zone and
  isn't in EWD. Correct as `OUTSIDE_VALIDATED_REGION`.
- **EWD-23** (Stormwind Mountains) can't be placed from client data: no terrain carries its area ID
  (80) in build 71309 and there is no named place for it. It stays unresolved rather than being
  given a guessed point.
- **EWD-28** (The Great Sea) ends in the sea: `WATER_DESTINATION`, direction only, as intended.
- **EWD-11** (Northshire Abbey → Goldshire) is twice the straight line (ratio 1.98): the path
  leaves the valley to the east of the abbey and comes down the river. A traversal sample route;
  if the real road is shorter, that is a detour (R10) and the slope rule or the building boxes at
  the valley mouth are the suspects.

### Problem locations to watch in the traversals

| Where | Why |
|---|---|
| Elwynn's rivers between Goldshire and the Duskwood border (EWD-08, 19) | Three water crossings, all "Crossing not verified": the bridges are not in the data as walkable floors |
| Twilight Grove (EWD-15) | No path in the grid (above) |
| The valley mouth south of Northshire (EWD-11) | Long way round |
| Westfall–Duskwood border hills (EWD-17) | Zone crossing and steep ground together |

### Known limitations

- Buildings are known only as boxes: a box blocks everything inside it at its height, including
  open courtyards, and a bridge over water is never assumed to be a bridge.
- Structures larger than 250 yd (14 here, among them Stormwind's box, which reaches over west
  Elwynn, and the one over Twilight Grove) are walkable and warned ("Passes a large structure's area"), because blocking them
  would close large open areas.
- Caves: Forever's terrain has very few holes in this region (18 cells), so mine entrances are
  mostly inside structure boxes rather than holes.
- Trees, fences, props, invisible walls and phasing are not in the data at all.
- Sub-zone stops use the middle of the sub-zone's terrain, which can be a poor stand-in for the
  place itself (the lighthouse).
- The independent check uses the same physical thresholds as the generator (it re-derives them per
  yard from the raw terrain, so it catches where the 8.3-yd grid hides something). It can't find
  obstacles the data doesn't contain.

### Corrections made during this validation

- Water: one wet terrain unit now makes a cell a crossing (it took two); a narrow stream on EWD-11
  was being crossed without a warning.
- Steep ground: a single steep cell now warns (it took two in a row).
- A warning now covers its whole stretch, not only where it starts.
- A start inside a building no longer draws a line through the walls: that part is direction only.
- The ground generator now uses the same flight masters as the tables (an unused Northshire node
  was in the network).
- gen_ground 3 (found on region DMB, applied here too): the 4-yd squares hid narrow ramps and
  canyon roads. A cell the coarse slope rule blocks stays open, as steep ground with a warning,
  when the terrain's triangles (corners and centre of each square, 2-yd detail) show a walkable
  way across it. Twilight Grove (EWD-15) is now reachable; Northshire → Goldshire (EWD-11) is
  1.79× the straight line (was 1.98×). The independent check now reads slope from the same
  triangles. Steep ground inside a large structure's area keeps both warnings.
- gen_ground 4 (roads): routes follow the roads. A cell is road where at least 40% of its ground
  shows a road texture, read from the terrain's own texture layers (tex0 files); a texture is a
  road when its client file name has "road" or "cobblestone" (names from wago.tools' file list of the
  client, kept in `tools/validation/textures.json`). Roads cost 0.6 of open ground, so a route joins
  the nearest road, follows it and leaves it near the destination; road anchors every ~170 yd put
  every road in the network. Steepness now also comes from the triangles, and a steep road stays
  warned. Prompted by an in-game report (test5): a Durotar route led into a canyon.

### Recommended corrections (not made yet)

- When the open ground nearest a stop is a sealed pocket, try the next-nearest open ground that
  reaches the network (EWD-21).
- Review the 50° slope limit against the traversals at Twilight Grove and Northshire.
- Use a named place or flight master over a sub-zone's middle where one exists nearby.

### Recommendation

**Checked offline only.** The traversal gate moved to region DMB (Durotar, Mulgore, The Barrens),
approved 2026-12-07, because the in-game tester plays Horde. The offline criteria hold (0 unwarned obstacle hits, 0
`DIRECTION_ONLY` legs with a line, 0 engine errors), but the gate needs the 8 traversals, which
need the drawn routes and the test tools of milestone 4.
