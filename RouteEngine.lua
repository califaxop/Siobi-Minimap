-- Route engine (ARCHITECTURE §5.6). Plans a ground route from a point to a point:
--   start -> (short grid walk) -> network nodes -> (Dijkstra over the computed network) -> nodes ->
--   (short grid walk) -> destination,
-- or a direct grid walk when the two are close. Never fails: without a path it returns a
-- DIRECTION_ONLY plan that says why (docs/NAVIGATION_VALIDATION.md §2).
-- Milestone 3 routes on foot only. Flights and boats are loaded (WorldData) but not routed until
-- their availability and times are known (milestone 5); an unverified connection is never routed.
-- Pure Lua over world coordinates: tools/validate_region.py runs this same file.
local _, ns = ...
local G = ns.Ground
local E = {}
ns.Route = E

local CONF = G.CONF
local DIRECT_MAX = 300      -- yd: try a direct grid walk below this straight-line distance
local ATTACH_RADIUS = 48    -- cells (400 yd): how far a point may be from the network
local STRAIGHTEN = 6        -- yd

local function Dist(ax, ay, bx, by) return math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2) end
E.Dist = Dist

-- compass from world coordinates (north = +x, east = -y), 8 points
local POINTS = { "north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest" }
function E.Bearing(ax, ay, bx, by)
  local deg = math.deg(math.atan2(-(by - ay), bx - ax)) % 360
  return deg, POINTS[math.floor((deg + 22.5) / 45) % 8 + 1]
end

-- the network as an adjacency list (built once per region)
local function Graph(R)
  if R.adj then return R.adj end
  local adj = {}
  for i, e in ipairs(R.edges) do
    local a, b, len, pts = e[1], e[2], e[3], e[4]
    local cost = e[5] or len      -- weighted: roads cost less than open ground
    local na = R.nodes[a]
    -- geometry runs a -> b; check rather than assume
    if na and Dist(pts[1], pts[2], na.x, na.y) > Dist(pts[#pts - 1], pts[#pts], na.x, na.y) then
      local rev = {}
      for k = #pts - 1, 1, -2 do rev[#rev + 1] = pts[k]; rev[#rev + 1] = pts[k + 1] end
      e[4] = rev
    end
    adj[a] = adj[a] or {}; adj[b] = adj[b] or {}
    table.insert(adj[a], { to = b, len = len, cost = cost, edge = i, fwd = true })
    table.insert(adj[b], { to = a, len = len, cost = cost, edge = i, fwd = false })
  end
  R.adj = adj
  return adj
end

local function Append(dst, pts, reverse)
  local n = #pts
  local first, last, step = 1, n - 1, 2
  if reverse then first, last, step = n - 1, 1, -2 end
  for k = first, last, step do
    local x, y = pts[k], pts[k + 1]
    local lx, ly = dst[#dst - 1], dst[#dst]
    if not lx or math.abs(lx - x) > 0.05 or math.abs(ly - y) > 0.05 then
      dst[#dst + 1] = x; dst[#dst + 1] = y
    end
  end
  return dst
end

local function DirectionOnly(cont, sx, sy, tx, ty, code, extra)
  local deg, compass = E.Bearing(sx, sy, tx, ty)
  local plan = {
    conf = CONF.DIRECTION_ONLY, reason = code, cont = cont,
    from = { x = sx, y = sy }, to = { x = tx, y = ty },
    straight = Dist(sx, sy, tx, ty), bearing = deg, compass = compass,
    warnings = { { code = code, x = sx, y = sy, severity = "break", text = G.TEXT[code] } },
    legs = { { mode = "direction", conf = CONF.DIRECTION_ONLY, from = { x = sx, y = sy }, to = { x = tx, y = ty },
      length = Dist(sx, sy, tx, ty), reason = code } },
  }
  if extra then for k, v in pairs(extra) do plan[k] = v end end
  return plan
end

-- Dijkstra over the network from several start nodes (with their attach costs) to the cheapest of
-- several goal nodes (with theirs). Returns the node sequence and cost.
local function Network(R, starts, goals)
  local adj = Graph(R)
  local dist, prev, via = {}, {}, {}
  local heap = {}
  for _, h in ipairs(starts) do
    if h.cost < (dist[h.node.n] or math.huge) then
      dist[h.node.n] = h.cost; prev[h.node.n] = nil
      G.Push(heap, h.cost, h.node.n)
    end
  end
  local goalCost = {}
  for _, h in ipairs(goals) do
    if h.cost < (goalCost[h.node.n] or math.huge) then goalCost[h.node.n] = h.cost end
  end
  local best, bestN = math.huge, nil
  while #heap > 0 do
    local d, n = G.Pop(heap)
    if d > best then break end
    if d <= (dist[n] or math.huge) then
      if goalCost[n] and d + goalCost[n] < best then best, bestN = d + goalCost[n], n end
      for _, a in ipairs(adj[n] or {}) do
        local nd = d + a.cost
        if nd < (dist[a.to] or math.huge) then
          dist[a.to] = nd; prev[a.to] = n; via[a.to] = a
          G.Push(heap, nd, a.to)
        end
      end
    end
  end
  if not bestN then return nil end
  local seq, hops = {}, {}
  local n = bestN
  while n do
    table.insert(seq, 1, n)
    if via[n] and prev[n] then table.insert(hops, 1, via[n]) end
    n = prev[n]
  end
  return seq, hops, best
end

-- the plan: { conf, reason?, legs, points = {x1, y1, ...}, length, straight, warnings, compass, ... }
function E.Plan(cont, sx, sy, tx, ty)
  local S, T = G.Locate(cont, sx, sy), G.Locate(cont, tx, ty)
  if not S.walkable and S.reason == "OUTSIDE_VALIDATED_REGION" or not T.walkable and T.reason == "OUTSIDE_VALIDATED_REGION" then
    return DirectionOnly(cont, sx, sy, tx, ty, "OUTSIDE_VALIDATED_REGION")
  end
  if S.region ~= T.region then return DirectionOnly(cont, sx, sy, tx, ty, "OUTSIDE_VALIDATED_REGION") end
  local R = S.region
  if not T.walkable then
    return DirectionOnly(cont, sx, sy, tx, ty, T.reason ~= "OUTSIDE_VALIDATED_REGION" and T.reason or "NO_PATH")
  end
  if not S.walkable then
    return DirectionOnly(cont, sx, sy, tx, ty, "NO_PATH", { startReason = S.reason })
  end
  local straight = Dist(sx, sy, tx, ty)
  local pts, cost, nodes

  -- close by: one grid walk
  if straight <= DIRECT_MAX then
    local rad = math.ceil(straight / R.cell) + 12
    local _, goal = G.Search(R, S.r, S.c, { radius = rad, want = 0, goal = { T.r, T.c }, slack = 0 })
    if goal then pts, cost = G.Straighten(R, goal.path, STRAIGHTEN), goal.cost end
  end

  -- otherwise (or if that walk is long): through the network
  if not pts or cost > 1.5 * straight + 50 then
    local sh = G.Search(R, S.r, S.c, { radius = ATTACH_RADIUS, want = 4 })
    local th = G.Search(R, T.r, T.c, { radius = ATTACH_RADIUS, want = 4 })
    if #sh > 0 and #th > 0 then
      local seq, hops, ncost = Network(R, sh, th)
      if seq and (not cost or ncost < cost) then
        local first, last
        for _, h in ipairs(sh) do if h.node.n == seq[1] then first = h end end
        for _, h in ipairs(th) do if h.node.n == seq[#seq] then last = h end end
        local p = Append({}, G.Straighten(R, first.path, STRAIGHTEN))
        for _, a in ipairs(hops) do Append(p, R.edges[a.edge][4], not a.fwd) end
        Append(p, G.Straighten(R, last.path, STRAIGHTEN), true)
        pts, cost, nodes = p, ncost, seq
      end
    end
  end

  if not pts then
    local plan = DirectionOnly(cont, sx, sy, tx, ty, "NO_PATH")
    -- say what else is known about either end (a building, a cave, an island)
    for _, at in ipairs({ { S, sx, sy }, { T, tx, ty } }) do
      local L = at[1]
      if L.snapped then
        table.insert(plan.warnings, { code = L.reason, x = at[2], y = at[3], severity = "caution", text = G.TEXT[L.reason] })
      end
    end
    return plan
  end

  -- the walk starts and ends at the points themselves (the grid walk ends at cell centres)
  if S.snapped then
    -- you're inside a structure (or a hole): the walk starts at open ground nearby, and the way
    -- there is direction only, never a line through the walls
  elseif Dist(sx, sy, pts[1], pts[2]) > 0.5 then table.insert(pts, 1, sy); table.insert(pts, 1, sx)
  else pts[1], pts[2] = sx, sy end
  if T.snapped then
    -- the destination itself isn't reachable on the grid: the walk ends at the nearest walkable
    -- cell, and the last stretch is direction only, with why
  elseif Dist(tx, ty, pts[#pts - 1], pts[#pts]) > 0.5 then
    pts[#pts + 1] = tx; pts[#pts + 1] = ty
  else
    pts[#pts - 1], pts[#pts] = tx, ty
  end
  local warnings = G.Warnings(R, pts)
  local length = G.Length(pts)
  local deg, compass = E.Bearing(sx, sy, tx, ty)
  local plan = {
    conf = CONF.APPROXIMATE, cont = cont, region = R.region, from = { x = sx, y = sy }, to = { x = tx, y = ty },
    points = pts, length = length, cost = cost, straight = straight, bearing = deg, compass = compass,
    warnings = warnings, nodes = nodes,
    legs = { { mode = "walk", conf = CONF.APPROXIMATE, from = { x = pts[1], y = pts[2] },
      to = { x = pts[#pts - 1], y = pts[#pts] }, length = length, warnings = warnings } },
  }
  if S.snapped then
    table.insert(warnings, 1, { code = S.reason, x = sx, y = sy, severity = "break", text = G.TEXT[S.reason], atStart = true })
    table.insert(plan.legs, 1, { mode = "direction", conf = CONF.DIRECTION_ONLY, from = { x = sx, y = sy },
      to = { x = pts[1], y = pts[2] }, length = Dist(sx, sy, pts[1], pts[2]), reason = S.reason })
    plan.conf = CONF.DIRECTION_ONLY
    plan.partial = true
    plan.startReason = S.reason
  end
  if T.snapped then
    local ex, ey = pts[#pts - 1], pts[#pts]
    local w = { code = T.reason, x = ex, y = ey, severity = "break", text = G.TEXT[T.reason] }
    table.insert(warnings, w)
    plan.legs[#plan.legs + 1] = { mode = "direction", conf = CONF.DIRECTION_ONLY, from = { x = ex, y = ey }, to = { x = tx, y = ty },
      length = Dist(ex, ey, tx, ty), reason = T.reason }
    plan.conf = CONF.DIRECTION_ONLY     -- the route's class is its weakest leg (§2)
    plan.partial = true
    plan.endReason = T.reason
  end
  return plan
end

-- where the player is along a plan's points: nearest segment (searching from `from`),
-- distance off the route, the projected point, and the distance left along the route
function E.Progress(plan, px, py, from)
  local pts = plan.points
  if not pts then return nil end
  local bestD, bestI, bx, by, bt = math.huge, 1, pts[1], pts[2], 0
  local start = math.max(1, (from or 1) - 2)
  for i = start, #pts / 2 - 1 do
    local ax, ay, cx, cy = pts[2 * i - 1], pts[2 * i], pts[2 * i + 1], pts[2 * i + 2]
    local dx, dy = cx - ax, cy - ay
    local L2 = dx * dx + dy * dy
    local t = L2 > 0 and math.max(0, math.min(1, ((px - ax) * dx + (py - ay) * dy) / L2)) or 0
    local qx, qy = ax + dx * t, ay + dy * t
    local d = Dist(px, py, qx, qy)
    if d < bestD then bestD, bestI, bx, by, bt = d, i, qx, qy, t end
  end
  local left = Dist(bx, by, pts[2 * bestI + 1], pts[2 * bestI + 2])
  for i = bestI + 1, #pts / 2 - 1 do left = left + Dist(pts[2 * i - 1], pts[2 * i], pts[2 * i + 1], pts[2 * i + 2]) end
  return { seg = bestI, off = bestD, x = bx, y = by, left = left }
end

-- the next guidance: the heading toward the route a little way ahead of where you are
function E.Guidance(plan, px, py, prog, ahead)
  ahead = ahead or 40
  local pts = plan.points
  if not pts or not prog then
    local deg, compass = E.Bearing(px, py, plan.to.x, plan.to.y)
    return { compass = compass, bearing = deg, text = "Head " .. compass }
  end
  local i, x, y, need = prog.seg, prog.x, prog.y, ahead
  while i <= #pts / 2 - 1 do
    local nx, ny = pts[2 * i + 1], pts[2 * i + 2]
    local d = Dist(x, y, nx, ny)
    if d >= need then
      x, y = x + (nx - x) * need / d, y + (ny - y) * need / d
      break
    end
    need = need - d
    x, y = nx, ny
    i = i + 1
  end
  if Dist(px, py, x, y) < 3 then x, y = plan.to.x, plan.to.y end
  local deg, compass = E.Bearing(px, py, x, y)
  return { compass = compass, bearing = deg, text = "Head " .. compass, x = x, y = y }
end

-- warnings still ahead of you (within `range` yd along the route)
function E.Ahead(plan, prog, range)
  if not prog or not plan.points then return plan.warnings or {} end
  local out = {}
  local done = (plan.length or 0) - prog.left
  for _, w in ipairs(plan.warnings or {}) do
    local p = E.Progress(plan, w.x, w.y)
    local at = p and (plan.length - p.left) or 0
    if at >= done - 10 and at - done <= (range or math.huge) then out[#out + 1] = w end
  end
  return out
end
