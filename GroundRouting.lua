-- Ground routing (docs/NAVIGATION_VALIDATION.md, ARCHITECTURE §5.5). Reads a region's computed grid
-- and network (Data/Ground_<ID>.lua, built offline from Forever's terrain) and:
--   * names every obstacle a path meets (warnings), from the grid, never silently;
--   * connects any point to the network with a short least-cost walk on the grid (APPROXIMATE);
--   * says DIRECTION_ONLY, with why, when no such walk exists.
-- Pure Lua over world coordinates: the offline validator runs this same file.
local _, ns = ...
local G = {}
ns.Ground = G

G.CONF = { VERIFIED = "VERIFIED", APPROXIMATE = "APPROXIMATE", DIRECTION_ONLY = "DIRECTION_ONLY" }
-- cell classes (must match tools/gen_ground.py)
local OUT, WALK, STEEP, SWIM, BIG, B_SLOPE, B_STRUCT, B_HOLE, B_SEA, BIG_STEEP, ROAD, ROAD_STEEP = 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11
G.CLASS = { OUT = OUT, WALK = WALK, STEEP = STEEP, SWIM = SWIM, BIG = BIG, B_SLOPE = B_SLOPE, B_STRUCT = B_STRUCT, B_HOLE = B_HOLE, B_SEA = B_SEA,
  BIG_STEEP = BIG_STEEP,    -- steep ground inside a large structure's area
  ROAD = ROAD,               -- painted with a road texture: preferred (tools/gen_ground.py)
  ROAD_STEEP = ROAD_STEEP } -- a road on steep ground: preferred, and warned as steep
local WALKABLE = { [WALK] = true, [STEEP] = true, [SWIM] = true, [BIG] = true, [BIG_STEEP] = true, [ROAD] = true, [ROAD_STEEP] = true }
local COST = { [WALK] = 1.0, [STEEP] = 1.3, [SWIM] = 1.7, [BIG] = 1.0, [BIG_STEEP] = 1.3, [ROAD] = 0.6, [ROAD_STEEP] = 0.8 }
G.WALKABLE = WALKABLE

-- warning texts (VALIDATION §3); severity "caution" keeps the segment APPROXIMATE
G.TEXT = {
  CROSSING_UNVERIFIED = "Crossing not verified (water)",
  STRUCTURE_AT_CROSSING = "Structure at the crossing (not verified as a bridge)",
  STEEP = "Steep terrain",
  ZONE_TRANSITION_UNVERIFIED = "Zone transition not verified",
  LARGE_STRUCTURE = "Passes a large structure's area (city or cave) — not verified",
  INSIDE_STRUCTURE = "Inside a structure — entrance unknown",
  CAVE_ENTRANCE_UNKNOWN = "Cave or tunnel — entrance unknown",
  STEEP_DESTINATION = "Destination on terrain too steep to walk",
  WATER_DESTINATION = "Destination in the sea or lava",
  OUTSIDE_VALIDATED_REGION = "Outside the validated region — no ground data",
  OTHER_CONTINENT = "On another continent — flights and boats aren't routed yet",
  NO_PATH = "No computed path",
}

local ALPHA = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+/"
local VAL = {}
for i = 1, #ALPHA do VAL[ALPHA:byte(i)] = i - 1 end

-- regions -----------------------------------------------------------------------------------------
local regions = {}       -- id -> region (grid decoded on first use)
G.regions = regions

local function Decode(R)
  if R.rowsDecoded then return end
  local rows = {}
  for r, s in ipairs(R.grid) do
    local parts = {}
    for i = 1, #s, 3 do
      local v = s:sub(i, i)
      local n = VAL[s:byte(i + 1)] * 64 + VAL[s:byte(i + 2)]
      parts[#parts + 1] = string.rep(v, n)
    end
    rows[r] = table.concat(parts)
  end
  R.rowsDecoded = rows
end

function G.AddRegion(R)
  regions[R.region] = R
  R.nodeAt = {}
  for _, n in ipairs(R.nodes) do
    local r, c = G.CellOf(R, n.x, n.y)
    R.nodeAt[r * 100000 + c] = n
  end
end

function G.CellOf(R, x, y)
  return math.floor((R.x0 - x) / R.cell) + 1, math.floor((R.y0 - y) / R.cell) + 1
end

function G.CellCenter(R, r, c)
  return R.x0 - (r - 0.5) * R.cell, R.y0 - (c - 0.5) * R.cell
end

-- class and zone index of a cell (0, 0 outside the grid)
function G.Cell(R, r, c)
  Decode(R)
  local row = R.rowsDecoded[r]
  if not row or c < 1 or c > #row then return OUT, 0 end
  local v = VAL[row:byte(c)] or 0
  return v % 16, math.floor(v / 16)
end

-- the region (on this continent) whose grid has the point inside its validated zones
function G.RegionAt(cont, x, y)
  for _, R in pairs(regions) do
    if R.cont == cont then
      local r, c = G.CellOf(R, x, y)
      if r >= 1 and r <= R.rows and c >= 1 and c <= R.cols then
        local cls, z = G.Cell(R, r, c)
        if z > 0 then return R, r, c, cls end
      end
    end
  end
end

-- cells a segment passes through, every quarter cell (as tools/gen_ground.py does)
local function Raster(R, x0, y0, x1, y1, out)
  local d = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
  local n = math.max(1, math.floor(d / (R.cell / 4)))
  for k = 0, n do
    local t = k / n
    local x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
    local r, c = G.CellOf(R, x, y)
    local last = out[#out]
    if not last or last.r ~= r or last.c ~= c then out[#out + 1] = { r = r, c = c, x = x, y = y } end
  end
  return out
end

local function NearClass(R, r, c, cls, rad)
  for dr = -rad, rad do
    for dc = -rad, rad do
      if G.Cell(R, r + dr, c + dc) == cls then return true end
    end
  end
  return false
end

-- warnings along a polyline {x1, y1, x2, y2, ...}; blocked = true if it crosses a blocked cell
function G.Warnings(R, pts)
  local cells = {}
  for i = 1, #pts - 2, 2 do Raster(R, pts[i], pts[i + 1], pts[i + 2], pts[i + 3], cells) end
  local W, blocked = {}, false
  -- a warning covers a stretch: (x, y) where it starts, (x2, y2) where it ends
  local function add(code, cell)
    for _, w in ipairs(W) do
      if w.code == code and ((w.x2 - cell.x) ^ 2 + (w.y2 - cell.y) ^ 2 < 900) then return w end
    end
    local w = { code = code, x = cell.x, y = cell.y, x2 = cell.x, y2 = cell.y, severity = "caution", text = G.TEXT[code] }
    W[#W + 1] = w
    return w
  end
  local function extend(w, cell) if w then w.x2, w.y2 = cell.x, cell.y end end
  local swimW, steepW, bigW
  local swimStart, steepRun, prevZone, bigRun = nil, 0, nil, false
  for i, cell in ipairs(cells) do
    local cls, z = G.Cell(R, cell.r, cell.c)
    if not WALKABLE[cls] then blocked = true end
    if cls == SWIM then
      if not swimStart then
        swimStart = cell
        swimW = add("CROSSING_UNVERIFIED", cell)
      end
      extend(swimW, cell)
      if NearClass(R, cell.r, cell.c, B_STRUCT, 2) then extend(add("STRUCTURE_AT_CROSSING", swimStart), cell) end
    else
      swimStart, swimW = nil, nil
    end
    if cls == STEEP or cls == BIG_STEEP or cls == ROAD_STEEP then
      steepRun = steepRun + 1
      if steepRun == 1 then steepW = add("STEEP", cell) end     -- one cell is enough (a single quad can be over 50°)
      extend(steepW, cell)
    else
      steepRun, steepW = 0, nil
    end
    if cls == BIG or cls == BIG_STEEP then
      if not bigRun then bigW = add("LARGE_STRUCTURE", cell) end
      extend(bigW, cell)
      bigRun = true
    else
      bigRun, bigW = false, nil
    end
    if prevZone and z > 0 and prevZone > 0 and z ~= prevZone then add("ZONE_TRANSITION_UNVERIFIED", cell) end
    if z > 0 then prevZone = z end
  end
  return W, blocked
end

-- why a non-walkable cell can't be reached
local function Why(cls)
  if cls == B_STRUCT then return "INSIDE_STRUCTURE"
  elseif cls == B_HOLE then return "CAVE_ENTRANCE_UNKNOWN"
  elseif cls == B_SLOPE then return "STEEP_DESTINATION"
  elseif cls == B_SEA then return "WATER_DESTINATION"
  end
  return "OUTSIDE_VALIDATED_REGION"
end
G.Why = Why

-- a small binary heap
local function Push(h, cost, item)
  local n = #h + 1
  h[n] = { cost, item }
  while n > 1 do
    local p = math.floor(n / 2)
    if h[p][1] <= h[n][1] then break end
    h[p], h[n] = h[n], h[p]
    n = p
  end
end
local function Pop(h)
  local top = h[1]
  local n = #h
  h[1] = h[n]; h[n] = nil; n = n - 1
  local i = 1
  while true do
    local l, r, m = 2 * i, 2 * i + 1, i
    if l <= n and h[l][1] < h[m][1] then m = l end
    if r <= n and h[r][1] < h[m][1] then m = r end
    if m == i then break end
    h[m], h[i] = h[i], h[m]
    i = m
  end
  return top[1], top[2]
end
G.Push, G.Pop = Push, Pop

local SQRT2 = math.sqrt(2)
local DIRS = { { 0, 1, 1 }, { 1, 0, 1 }, { 0, -1, 1 }, { -1, 0, 1 }, { 1, 1, SQRT2 }, { 1, -1, SQRT2 }, { -1, 1, SQRT2 }, { -1, -1, SQRT2 } }

-- a short least-cost walk on the grid from a cell: returns the network nodes it reaches (up to
-- want) and, if goal (r, c) is given and reached, the direct path to it. Each hit: { node or goal,
-- cost (yards weighted), path = {x1, y1, ...} from the start to the hit }
function G.Search(R, r0, c0, opts)
  local radius = opts.radius or 36
  local want = opts.want or 3
  local cell = R.cell
  local dist, prev = {}, {}
  local key0 = r0 * 100000 + c0
  dist[key0] = 0
  local heap = { { 0, key0 } }
  local hits, goalHit = {}, nil
  local stopAt
  while #heap > 0 do
    local d, k = Pop(heap)
    if d <= (dist[k] or math.huge) then
      if stopAt and d > stopAt then break end
      local r, c = math.floor(k / 100000), k % 100000
      local node = R.nodeAt[k]
      if node and want > 0 then
        hits[#hits + 1] = { node = node, cost = d, key = k }
        if #hits == 1 then stopAt = d + (opts.slack or 120) end
        if #hits >= want then break end
      end
      if opts.goal and r == opts.goal[1] and c == opts.goal[2] then
        goalHit = { cost = d, key = k }
        if not stopAt then stopAt = d + (opts.slack or 120) end
      end
      local cls = G.Cell(R, r, c)
      local base = COST[cls] or 1
      for _, dir in ipairs(DIRS) do
        local rr, cc = r + dir[1], c + dir[2]
        if math.abs(rr - r0) <= radius and math.abs(cc - c0) <= radius then
          local ncls = G.Cell(R, rr, cc)
          if WALKABLE[ncls] then
            local okMove = true
            if dir[3] ~= 1 then     -- no cutting a corner past a blocked cell
              okMove = WALKABLE[(G.Cell(R, r + dir[1], c))] and WALKABLE[(G.Cell(R, r, c + dir[2]))]
            end
            if okMove then
              local nd = d + cell * dir[3] * (base + COST[ncls]) / 2
              local nk = rr * 100000 + cc
              if nd < (dist[nk] or math.huge) then
                dist[nk] = nd; prev[nk] = k
                Push(heap, nd, nk)
              end
            end
          end
        end
      end
    end
  end
  local function PathTo(k)
    local ks = {}
    while k do ks[#ks + 1] = k; k = prev[k] end
    local pts = {}
    for i = #ks, 1, -1 do
      local r, c = math.floor(ks[i] / 100000), ks[i] % 100000
      local x, y = G.CellCenter(R, r, c)
      pts[#pts + 1] = x; pts[#pts + 1] = y
    end
    return pts
  end
  for _, h in ipairs(hits) do h.path = PathTo(h.key) end
  if goalHit then goalHit.path = PathTo(goalHit.key) end
  return hits, goalHit
end

-- Douglas-Peucker on {x1, y1, ...}
function G.Simplify(pts, eps)
  local n = #pts / 2
  if n < 3 then return pts end
  local keep = { [1] = true, [n] = true }
  local stack = { { 1, n } }
  while #stack > 0 do
    local s = table.remove(stack)
    local a, b = s[1], s[2]
    local ax, ay, bx, by = pts[2 * a - 1], pts[2 * a], pts[2 * b - 1], pts[2 * b]
    local L = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
    if L < 1e-9 then L = 1e-9 end
    local best, bi = -1, nil
    for i = a + 1, b - 1 do
      local px, py = pts[2 * i - 1], pts[2 * i]
      local d = math.abs((by - ay) * (px - ax) - (bx - ax) * (py - ay)) / L
      if d > best then best, bi = d, i end
    end
    if bi and best > eps then
      keep[bi] = true
      stack[#stack + 1] = { a, bi }; stack[#stack + 1] = { bi, b }
    end
  end
  local out = {}
  for i = 1, n do if keep[i] then out[#out + 1] = pts[2 * i - 1]; out[#out + 1] = pts[2 * i] end end
  return out
end

function G.Length(pts)
  local L = 0
  for i = 1, #pts - 2, 2 do L = L + math.sqrt((pts[i + 2] - pts[i]) ^ 2 + (pts[i + 3] - pts[i + 1]) ^ 2) end
  return L
end

-- Where a point stands on the ground data: { region, r, c, cls, walkable, reason }
-- reason (when not walkable): a VALIDATION §3 code for the DIRECTION_ONLY leg
function G.Locate(cont, x, y)
  local R, r, c, cls = G.RegionAt(cont, x, y)
  if not R then return { reason = "OUTSIDE_VALIDATED_REGION" } end
  if WALKABLE[cls] then return { region = R, r = r, c = c, cls = cls, walkable = true } end
  -- the nearest walkable cell close by (a doorway, a cave mouth, a river bank)
  for rad = 1, 12 do     -- 100 yd, as tools/gen_ground.py nearest_walkable
    local best
    for dr = -rad, rad do
      for dc = -rad, rad do
        if math.max(math.abs(dr), math.abs(dc)) == rad and WALKABLE[(G.Cell(R, r + dr, c + dc))] then
          local d = dr * dr + dc * dc
          if not best or d < best[1] then best = { d, r + dr, c + dc } end
        end
      end
    end
    if best then
      return { region = R, r = best[2], c = best[3], cls = G.Cell(R, best[2], best[3]), walkable = true,
        snapped = true, reason = Why(cls), x0 = x, y0 = y }
    end
  end
  return { region = R, r = r, c = c, cls = cls, reason = Why(cls) }
end

-- simplify a grid path without leaving walkable cells: from each kept point, go as far ahead as
-- the straight line stays on walkable ground and within eps of the cells it replaces
function G.Straighten(R, pts, eps)
  local n = #pts / 2
  if n < 3 then return pts end
  local out = { pts[1], pts[2] }
  local i = 1
  while i < n do
    local best = i + 1
    for j = i + 2, math.min(n, i + 80) do
      local ax, ay, bx, by = pts[2 * i - 1], pts[2 * i], pts[2 * j - 1], pts[2 * j]
      local L = math.max(1e-9, math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2))
      local ok = true
      for k = i + 1, j - 1 do
        local px, py = pts[2 * k - 1], pts[2 * k]
        if math.abs((by - ay) * (px - ax) - (bx - ax) * (py - ay)) / L > eps then ok = false break end
      end
      if ok then
        local _, blocked = G.Warnings(R, { ax, ay, bx, by })
        ok = not blocked
      end
      if ok then best = j else break end
    end
    out[#out + 1] = pts[2 * best - 1]; out[#out + 1] = pts[2 * best]
    i = best
  end
  return out
end
