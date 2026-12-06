# Siobi Navigation — Data Schema (Milestone 1 proposal)

World data lives in `Data/*.lua` and is loaded into `ns.NavData`. The engine reads only what is
described here. Coverage grows by adding rows, never by changing code.

## 1. Sources and confidence

| Source | Allowed for | Default confidence |
|---|---|---|
| Client tables of the current Forever build (`TaxiNodes`, `TaxiPath`, `TaxiPathNode`, `UiMapAssignment`, `AreaTable`, `Map`), read with `tools/` scripts from wago.tools DB2 exports | Node positions, flight edges, flight and transport geometry, dock stops, map rectangles | **approximate** (the client ships it; the server may differ) |
| In-game observation via `Recorder.lua` (positions, flight-master route lists, measured flights and voyages) | Anything | **verified** |
| Questie's Forever database (through Hereabouts, at runtime) | Quest-related destinations only, not graph data | n/a (destinations) |
| Hand-entered data without either of the above | — | **unverified** (kept for review; never routed) |

Rules:

- Never fabricate. A row without a `src` is rejected at load.
- **Confidence levels:**
  - `verified`: confirmed on WoW Forever, either observed in game or recorded with `Recorder`.
  - `approximate`: client data or estimated geometry. Usable, but always labelled.
  - `unverified`: insufficient evidence. Loaded for the probe and review, **never** routed.
- **Time confidence is separate from existence.** Every time is one of:
  - `measured`: learned in game, with a sample count;
  - `estimated`: from geometry ÷ a configurable speed;
  - `unknown`.

## 2. Files

```text
Data/
  Taxi.lua          generated  flight-master nodes + directed flight edges (+ geometry refs)
  TaxiPaths.lua     generated  simplified flight / transport polylines (world yards), by path ID
  Transport.lua     generated + curated  docks, towers, transport edges (from transport TaxiPaths)
  Ground_EK.lua     curated    ground nodes + edges, Eastern Kingdoms
  Ground_Kalimdor.lua curated  ground nodes + edges, Kalimdor
  Ground_Forever.lua curated   Forever's own zones (Mount Hyjal, Zephras Isle, Riverglades, Shen'dralas)
  Overrides.lua     curated    corrections: disable / re-confidence / rename / add notes, by ID
```

`tools/gen_nav_data.py` builds the generated files from the DB2 CSVs of a named build. The build
number is written into each file's header. `tools/` is excluded from the release zip.

## 3. Node

```lua
N{ id = "taxi:23",                 -- unique, namespaced: taxi:<TaxiNodes.ID>, dock:<path>:<n>, gnd:<slug>, ent:<slug>
   name = "Orgrimmar",             -- display name (client name where there is one)
   kind = "flightmaster",          -- flightmaster | dock | zeppelin | airship | tram | zoneentrance |
                                   -- junction | dungeon | raid | hub | portal
   continent = 1,                  -- Map ID (0 Eastern Kingdoms, 1 Kalimdor, 2991 Zephras Isle, …)
   wx = 1676.2, wy = -4313.5,      -- world yards (client Pos / UnitPosition axes)
   map = 1454, x = 0.454, y = 0.639, -- optional display hint (uiMap + normalised); recomputed if absent
   faction = nil,                  -- nil = both | "Alliance" | "Horde"
   requires = nil,                 -- list of prerequisite refs (§6), all must hold
   radius = 15,                    -- arrival radius, yards (default 15)
   conf = "approximate",           -- verified | approximate | unverified
   src = "db2:TaxiNodes@71309",    -- or "rec:<date>:<char>" / "manual:<who>" — always present
   note = nil }
```

## 4. Edge (directed)

```lua
E{ id = "fl:23>25",
   from = "taxi:23", to = "taxi:25",
   mode = "flight",                -- walk | ground | flight | boat | zeppelin | airship | tram | portal | other
   name = nil,                     -- e.g. "Zeppelin to Grom'gol" (transports)
   travel = nil,                   -- seconds if known; nil → estimated from geometry at runtime
   travelKind = "estimated",       -- measured | estimated | unknown
   wait = nil, waitKind = "unknown", -- expected wait at boarding, seconds
   transfer = 0,                   -- fixed overhead (dismount, talk to flight master, take-off)
   faction = nil, requires = nil,
   needsConfirm = false,           -- true for boats / zeppelins / airships (manual confirmation)
   geom = "tp:6",                  -- optional: TaxiPaths.lua polyline ID, or inline { {wx,wy}, … }
   cost = 110,                     -- copper (flights), informational
   conf = "approximate", src = "db2:TaxiPath@71309#6", note = nil }
```

- **Directed by default.** A both-ways connection is two edges. A transport that serves A → B and
  B → A from different piers is two edges with different `from` nodes.
- **Total cost** at query time = `travel(or estimate) + wait(or configured default) + transfer`.
  The parts are kept separately so the UI can show them.

## 5. Generated content (what the DB2 data gives, build 71309)

**Flight masters**

- `TaxiNodes` rows that pass all of these:
  - `Flags` has bit 1024 (visible flight node);
  - the name doesn't start with `Quest Path`, `zzOLD`, `Transport,` or `Generic,`;
  - a `TaxiPath` touches the node.
- Faction comes from `Flags` bit 1 (Alliance) / bit 2 (Horde); both or neither → nil. To confirm
  against `C_TaxiMap` `faction` in game.

**Flight edges**

- Every `TaxiPath` (From → To) between two included flight masters, whose path nodes have no dock
  stops (`Flags` 2 with `Delay`).
- Geometry comes from `TaxiPathNode` (simplified by Douglas–Peucker to about 10 yd error, to keep
  the file small).

**Transport edges**

- Every `TaxiPath` whose nodes include dock stops (`Flags = 2`, `Delay > 0`). There are 15 in 71309.
- Each stop becomes a `dock` node (from the path node's world position).
- Each consecutive stop pair becomes an edge with `needsConfirm = true`.
- The mode is set by the curated file. It is generated as `other` and set to boat / zeppelin /
  airship only from the path's client name or an in-game observation.
- Unnamed paths (IDs 11167, 11391, 11398, 11457, 11616) stay `unverified` until observed.
- The `Delay` (seconds at the dock) is kept as `dockDelay`. It describes the dock stop, **not** a
  departure schedule. Waits remain configurable estimates.

**Not generated**

- Ground nodes and edges.
- Dungeon entrances. At runtime these come from `C_EncounterJournal.GetDungeonEntrancesForMap` if
  Forever fills it, or Hereabouts' existing entrance data via the API.
- Any time value.

## 6. Prerequisites (`requires`)

A small closed vocabulary, each with a runtime check that returns true, false or nil (unknown):

```lua
{ quest = 1234 }            -- C_QuestLog.IsQuestFlaggedCompleted
{ level = 40 }              -- UnitLevel("player")
{ faction = "Horde" }       -- UnitFactionGroup
{ taxi = 23 }               -- C_TaxiMap discovery (isUndiscovered == false)
{ rep = { 529, 5 } }        -- reputation standing ≥
{ manual = "key" }          -- the player says so (settings)
```

- **Unknown (nil)** makes the edge `unknown`, not available.
- **False** makes it `prerequisite`, shown only as an unlock alternative.

## 7. Ground data (curated)

A ground node is a place a player can stand that connects things:

- a road junction;
- a zone border crossing;
- a pass entrance (for example the Badlands–Searing Gorge gate);
- a town's flight master or dock approach.

Ground edges follow walkable routes. Each has:

- either a recorded polyline (`Recorder`: walk it in game; points every 20 yd) → `verified`;
- or just its two ends → `approximate`, drawn as a straight segment and labelled.

Impassable terrain is avoided only by **which edges exist**: there is no edge over a mountain
range. The client offers no terrain data, so this is the only honest way.

## 8. SavedVariables

**Account: `SiobiMinimapDB.nav`**

```lua
SiobiMinimapDB.nav = {
  enabled = true, worldMapRoute = true, minimapRoute = true, statusPanel = true,
  showApproximate = true,          -- draw approximate segments (always labelled)
  mirrorNative = false,            -- next target → native user waypoint (decision §R2)
  tomtom = false,                  -- forward next target to TomTom
  clickModifier = "ALT",
  speeds = { walkFactor = 1.3, taxi = nil, boat = nil, zeppelin = nil },   -- nil = "unknown"
  waits  = { boat = nil, zeppelin = nil, airship = nil },                   -- nil = "unknown"
  notify = { arrive = true, step = true, sound = false },
  saved = { [id] = waypoint, ... },                 -- named waypoints (schema in ARCHITECTURE §4)
  learned = { ["fl:23>25"] = { s = 312.4, n = 3 }, ... }, -- measured seconds (running mean, count)
}
```

**Character: `SiobiMinimapCharDB.nav`** (new `SavedVariablesPerCharacter`)

```lua
SiobiMinimapCharDB.nav = {
  active = waypoint or nil, step = 3, routeKey = "...",
  taxiSeen = { [nodeID] = true },  -- cache of discovered nodes; refreshed from the API, never trusted over it
}
```

- Defaults are merged deeply into `nav` only. Existing top-level keys (`enabled`, `buttonsInMenu`,
  `housed`) are untouched.
- Nothing from `Data/` is stored.
- `learned` keeps one mean and count per edge. It is not a log.
