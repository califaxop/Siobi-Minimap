## Annotations (hand-written, 2026-12-07)

DMB replaced EWD as the traversal region (approved in writing 2026-12-07: the tester plays Horde).
EWD stays generated and checked offline.

### Reading the results

- **Valley of Trials → Razor Hill (DMB-11) is 2.9× the straight line.** The direct way out of the
  valley passes under a 155 × 94 yd structure (fileDataID 113265, 58 yd tall; probably a rock arch).
  Structures are known only as boxes, so the route goes round by the river. Expected to show as a
  detour in the traversal; the fix is reading structures' real shapes (next correction).
- **Camp Narache → Bloodhoof Village (DMB-12)** is 1.86× the straight line: the ramp off Red Cloud
  Mesa only opened with gen_ground 3 (below). Starts and ends inside building boxes.
- **No path:** DMB-09 (Echo Isles, across the sea; the sea is never routed), DMB-10 (the Merchant
  Coast's middle), DMB-18 (Skull Rock, a cave closed in the grid).
- **Outside the region:** DMB-05 and DMB-16 end at the Orgrimmar and Thunder Bluff flight masters;
  the cities are their own zones and aren't in DMB.
- **In game only:** DMB-14 (Razor Hill Barracks door) and DMB-20 (Burning Blade Coven entrance):
  their sub-zones have no terrain of their own, so the end is the waypoint you set.

### Corrections made during this validation

- gen_ground 3: the 4-yd squares smoothed narrow ramps and canyon roads into cliffs (the Valley of
  Trials and Red Cloud Mesa were sealed). A cell the coarse slope rule blocks stays open, as steep
  ground with a warning, when the terrain's triangles show a walkable way across it.
- The independent check reads slope from the same triangles (2-yd detail).
- Steep ground inside a large structure's area keeps both warnings (a new cell class).
- gen_ground 4 (roads): routes follow the roads. A cell is road where at least 40% of its ground
  shows a road texture, read from the terrain's own texture layers (tex0 files); a texture is a
  road when its client file name has "road" or "cobblestone" (names from wago.tools' file list of the
  client, kept in `tools/validation/textures.json`). Roads cost 0.6 of open ground, so a route joins
  the nearest road, follows it and leaves it near the destination; road anchors every ~170 yd put
  every road in the network. Steepness now also comes from the triangles, and a steep road stays
  warned. Prompted by an in-game report (test5): a Durotar route led into a canyon.

### Recommended corrections (not made yet)

- Read structures' collision shapes (WMO groups) instead of boxes: arches, gateways and doors
  would open, and most "Inside a structure" ends would get a walked route to the door.

### Recommendation

**Not yet a gate decision.** The offline criteria hold (0 unwarned obstacle hits, 0
`DIRECTION_ONLY` legs with a line, 0 engine errors); the 8 traversals are next.
