-- Navigation: the public API (API 5, docs/NAVIGATION_ARCHITECTURE.md §8.1), the status, /smm nav.
-- Milestone 3: ground routes inside validated regions (RouteEngine), APPROXIMATE at best and with
-- every obstacle named; elsewhere DIRECTION_ONLY with why (docs/NAVIGATION_VALIDATION.md §2).
-- Nothing is drawn yet (milestone 4).
local _, ns = ...
local C, W = ns.Coords, ns.Waypoint
local N = {}
ns.Nav = N

N.CONF = { VERIFIED = "VERIFIED", APPROXIMATE = "APPROXIMATE", DIRECTION_ONLY = "DIRECTION_ONLY" }
local NOT_YET = "not yet (flights and boats come in a later milestone)"
local OFF_ROUTE = 40        -- yd off the route before it's planned again (R10)
local REPLAN_EVERY = 3      -- s, at most
local AHEAD = 400           -- yd: warnings shown ahead of you

-- callbacks: one function per event and owner
local callbacks = {}
local EVENTS = { WAYPOINT_CHANGED = true, ROUTE_CHANGED = true, STEP_CHANGED = true, ARRIVED = true, STOPPED = true, STATUS = true }
local function Fire(event, ...)
  for _, c in ipairs(callbacks[event] or {}) do ns.Try("callback " .. event, c.fn, event, ...) end
end
N.Fire = Fire

function N.RegisterCallback(event, fn, owner)
  if not EVENTS[event] then return false, "unknown event" end
  if type(fn) ~= "function" then return false, "a function is needed" end
  owner = owner or fn
  N.UnregisterCallback(event, owner)
  callbacks[event] = callbacks[event] or {}
  table.insert(callbacks[event], { fn = fn, owner = owner })
  return true
end

function N.UnregisterCallback(event, owner)
  local list = callbacks[event]
  if not list then return end
  for i = #list, 1, -1 do if list[i].owner == owner or list[i].fn == owner then table.remove(list, i) end end
end

-- route -------------------------------------------------------------------------------------------
local status
local route        -- { plan, key (the waypoint), at (time planned), seg (progress), offSince }

local function Now() return GetTime and GetTime() or os.time() end

local function WpKey(wp) return format("%s:%.1f:%.1f", tostring(wp.continent), wp.wx, wp.wy) end

-- plans again when the waypoint changed, you left the route, or a direction-only plan is stale
local function UpdateRoute(wp, cont, px, py)
  if not (ns.Route and wp and cont and cont == wp.continent) then route = nil return nil end
  local key, now = WpKey(wp), Now()
  local again = not route or route.key ~= key
  local prog
  if not again then
    local plan = route.plan
    if plan.points then
      prog = ns.Route.Progress(plan, px, py, route.seg)
      if prog.off > OFF_ROUTE then
        route.offSince = route.offSince or now
        if now - route.offSince >= REPLAN_EVERY and now - route.at >= REPLAN_EVERY then again = true end
      else
        route.offSince = nil
        route.seg = prog.seg
      end
    elseif now - route.at >= 10 and ns.Route.Dist(px, py, plan.from.x, plan.from.y) > 100 then
      again = true      -- direction only: try again once you've moved on
    end
  end
  if again then
    ns.WorldData.Load()
    local ok, plan = pcall(ns.Route.Plan, cont, px, py, wp.wx, wp.wy)
    if not ok then
      ns.Print("route error (please report): " .. tostring(plan))
      plan = { conf = N.CONF.DIRECTION_ONLY, reason = "NO_PATH", to = { x = wp.wx, y = wp.wy }, from = { x = px, y = py },
        warnings = { { code = "NO_PATH", text = ns.Ground.TEXT.NO_PATH, severity = "break" } } }
    end
    route = { plan = plan, key = key, at = now, seg = 1 }
    prog = plan.points and ns.Route.Progress(plan, px, py, 1)
    Fire("ROUTE_CHANGED", W.Copy(plan))
  end
  return route.plan, prog
end
N.UpdateRoute = UpdateRoute

function N.LastStatus() return status end

-- for the renderers (read only, not copied: they run often): the current plan and how far along you are
function N.CurrentPlan()
  if not (route and N.IsNavigating()) then return nil end
  return route.plan, route.seg
end

-- status ------------------------------------------------------------------------------------------

-- a continent's name from the client's map table (Data/Zones.lua), else its number
local function ContinentName(cont)
  local Z = ns.NavData and ns.NavData.zones or {}
  local best
  for id, z in pairs(Z) do
    if z.type == 2 and z.cont == cont and (not best or id < best) then best = id end
  end
  return best and Z[best].name or ("continent " .. tostring(cont))
end
N.ContinentName = ContinentName

-- the continent's own uiMap (for a waypoint from world coordinates)
function N.ContinentMap(cont)
  local Z = ns.NavData and ns.NavData.zones or {}
  local best
  for id, z in pairs(Z) do
    if z.type == 2 and z.cont == cont and (not best or id < best) then best = id end
  end
  return best
end

local function Compute()
  local wp = W.GetActive()
  if not wp then return nil end
  local s = { name = wp.name, zone = wp.zoneName, note = wp.note, conf = N.CONF.DIRECTION_ONLY,
    navigating = N.IsNavigating() }
  local cont, px, py = C.PlayerWorld()
  if not cont then
    route = nil
    s.text = "your position isn't available here"
  elseif cont ~= wp.continent then
    s.otherContinent = true
    s.reason = "OTHER_CONTINENT"
    route = nil
    s.text = format("on another continent (you're in %s, the destination is in %s)", ContinentName(cont), ContinentName(wp.continent))
  else
    s.distance = C.Distance(px, py, wp.wx, wp.wy)
    s.bearing = C.Bearing(px, py, wp.wx, wp.wy)
    s.compass = C.Compass(s.bearing)
    s.text = format("%d yd, head %s", s.distance + 0.5, s.compass)
  end
  s.guidance = s.compass and { compass = s.compass, text = "Head " .. s.compass } or nil
  if s.distance then
    local plan, prog = UpdateRoute(wp, cont, px, py)
    if plan then
      s.conf, s.reason, s.region = plan.conf, plan.reason, plan.region
      if plan.points then
        s.routeLeft = prog and prog.left
        s.offRoute = prog and prog.off > OFF_ROUTE or nil
        s.guidance = ns.Route.Guidance(plan, px, py, (not s.offRoute) and prog or nil)
        s.warnings = ns.Route.Ahead(plan, prog, AHEAD)
        s.startReason, s.endReason = plan.startReason, plan.endReason
      else
        s.warnings = plan.warnings
      end
    end
  end
  return s
end

-- the lines shown by /smm nav and in the pin's tooltip
function N.StatusLines(s)
  s = s or Compute()
  if not s then return { "No destination. Alt+click the world map to set one." } end
  local L = {}
  local name = tostring(s.name)
  L[#L + 1] = "Destination: " .. name .. (s.zone and name:sub(1, #s.zone) ~= s.zone and (" (" .. s.zone .. ")") or "")
  L[#L + 1] = "Distance: " .. (s.distance and format("%d yd in a straight line", s.distance + 0.5) or s.text)
    .. (s.routeLeft and format(", about %d yd along the route", s.routeLeft + 0.5) or "")
  local T = ns.Ground and ns.Ground.TEXT or {}
  if s.conf == N.CONF.APPROXIMATE then
    L[#L + 1] = "Ground route: Approximate (computed from the terrain, not walked)"
  elseif s.conf == N.CONF.VERIFIED then
    L[#L + 1] = "Ground route: Verified"
  elseif s.routeLeft then
    local parts = {}
    if s.startReason then parts[#parts + 1] = "direction only at first (" .. (T[s.startReason] or s.startReason) .. ")" end
    parts[#parts + 1] = "approximate"
    if s.endReason then parts[#parts + 1] = "direction only at the end (" .. (T[s.endReason] or s.endReason) .. ")" end
    L[#L + 1] = "Ground route: " .. table.concat(parts, ", then ")
  else
    L[#L + 1] = "Ground route: Direction only" .. (s.reason and (" — " .. (T[s.reason] or s.reason)) or "")
  end
  if s.guidance then L[#L + 1] = "Next guidance: " .. s.guidance.text .. (s.offRoute and " (off the route)" or "") end
  local n = 0
  for _, w in ipairs(s.warnings or {}) do
    if w.code ~= s.reason and w.code ~= s.startReason and w.code ~= s.endReason and n < 3 then n = n + 1; L[#L + 1] = "Warning: " .. (w.text or w.code) end
  end
  if s.note then L[#L + 1] = "Note: " .. s.note end
  if not s.navigating then L[#L + 1] = "(guidance stopped: /smm nav start)" end
  return L
end

local ticker
local Watch
local function Tick()
  if not N.IsNavigating() then return end
  local s = Compute()
  if not s then return end
  local wp = W.GetActive()
  local radius = ns.db.nav.arriveRadius or 10
  -- arrival counts only after you've been away from it (a waypoint set where you stand isn't "arrived")
  if s.distance and s.distance > 2 * radius then wp.armed = true end
  if s.distance and s.distance <= radius and wp.armed then
    local name = wp.name
    W.ClearActive()
    status, route = nil, nil
    if ns.db.nav.notify.arrive then ns.Print("arrived: " .. tostring(name) .. ".") end
    Watch()
    Fire("ARRIVED", W.Copy(wp))
    Fire("WAYPOINT_CHANGED", nil)
    return
  end
  local key = s.compass and format("%s:%s:%d:%d", s.guidance and s.guidance.compass or s.compass, tostring(s.conf),
    #(s.warnings or {}), math.floor((s.distance or 0) / 5)) or s.text
  if status and s.guidance and status.guidance and s.guidance.compass ~= status.guidance.compass then
    Fire("STEP_CHANGED", W.Copy(s.guidance))
  end
  if not status or status.key ~= key then
    s.key = key
    status = s
    Fire("STATUS", W.Copy(s))
  end
end

function Watch()
  local want = N.IsNavigating()
  if want and not ticker and C_Timer and C_Timer.NewTicker then
    ticker = C_Timer.NewTicker(0.5, function() ns.Try("nav tick", Tick) end)
  elseif not want and ticker then
    ticker:Cancel(); ticker = nil
  end
end
N.Tick = Tick

-- API ---------------------------------------------------------------------------------------------
function N.IsNavigating()
  return W.GetActive() ~= nil and not (ns.charDB and ns.charDB.nav.stopped)
end

function N.Start()
  if not W.GetActive() then return false, "no active waypoint" end
  ns.charDB.nav.stopped = nil
  Watch(); Tick()
  return true
end

function N.Stop()
  if not ns.charDB then return end
  ns.charDB.nav.stopped = true
  status = nil
  Watch()
  Fire("STOPPED")
end

local function Activate(wp, opts)
  wp.armed = nil
  W.SetActive(wp)
  status, route = nil, nil
  if opts and opts.start == false then ns.charDB.nav.stopped = true else ns.charDB.nav.stopped = nil end
  Fire("WAYPOINT_CHANGED", W.Copy(wp))
  Watch(); Tick()
end

-- opts: { name, note, source, sourceRef, save = bool, start = true }
function N.SetWaypoint(map, x, y, opts)
  if not ns.charDB then return nil, "not loaded yet" end
  local wp, err = W.Make(map, x, y, opts)
  if not wp then return nil, err end
  Activate(wp, opts)
  if opts and opts.save then W.Save(nil, wp.name, wp.note) end
  local a = W.GetActive()
  return a and a.id or "active"
end

-- candidates (Hereabouts and others, §8.0): { name, source, kind, questID, npcID, note, points = { {map, x, y, name}, ... } }
-- picks the point nearest you on your continent, else the first that has a world position
function N.SetDestination(c)
  if type(c) ~= "table" or type(c.points) ~= "table" then return nil, "candidates need points" end
  local cont, px, py = C.PlayerWorld()
  local best, bestD, first
  for _, p in ipairs(c.points) do
    local map, x, y = p.map or p[1], p.x or p[2], p.y or p[3]
    local pc, wx, wy = C.MapToWorld(map, x, y)
    if pc then
      first = first or p
      if cont and pc == cont then
        local d = C.Distance(px, py, wx, wy)
        if not bestD or d < bestD then best, bestD = p, d end
      end
    end
  end
  local p = best or first
  if not p then return nil, "none of the points has a world position" end
  return N.SetWaypoint(p.map or p[1], p.x or p[2], p.y or p[3], {
    name = p.name or c.name, note = c.note, source = c.source or "api",
    sourceRef = c.questID or c.npcID or c.sourceRef, start = c.start })
end

function N.SetWaypointFromQuest()
  return nil, "unsupported: Forever's quest log gives no locations (send points with SetDestination)"
end

function N.ClearWaypoint()
  if not W.GetActive() then return end
  W.ClearActive()
  status, route = nil, nil
  Watch()
  Fire("WAYPOINT_CHANGED", nil)
end

function N.GetActiveWaypoint() return W.Copy(W.GetActive()) end
function N.GetStatus() return W.Copy(Compute()) end
-- the current plan: { conf, reason?, legs, points = {x1, y1, ...} (world yards), length, warnings, ... }
function N.GetRoute()
  if not route then Compute() end
  if not route then
    local s = Compute()
    if not s then return nil, "no waypoint" end
    if s.otherContinent then return nil, "no route: the destination is " .. s.text .. "; flights and boats aren't routed yet" end
    return nil, "no route: " .. tostring(s.text)
  end
  return W.Copy(route.plan)
end
function N.GetCoverage() return ns.WorldData.Coverage() end
function N.ConfirmBoarded() return false, NOT_YET end
function N.ConfirmArrived() return false, NOT_YET end
function N.MissedTransport() return false, NOT_YET end

function N.ListSaved() return W.ListSaved() end
function N.Save(id, name, note) return W.Save(id, name, note) end
function N.RemoveSaved(id) return W.RemoveSaved(id) end
function N.Activate(id)
  local wp, err = W.Find(id)
  if not wp then return nil, err end
  Activate(W.Copy(wp))
  return wp.id
end

-- the public table: a copy of the functions, so callers can't replace ours
local public = {}
for _, k in ipairs({ "CONF", "SetWaypoint", "SetDestination", "SetWaypointFromQuest", "ClearWaypoint", "GetActiveWaypoint",
  "GetStatus", "GetRoute", "Start", "Stop", "IsNavigating", "RegisterCallback", "UnregisterCallback", "ConfirmBoarded",
  "ConfirmArrived", "MissedTransport", "GetCoverage", "ListSaved", "Save", "RemoveSaved", "Activate" }) do
  public[k] = N[k]
end
public.CONF = W.Copy(N.CONF)

-- called by Core once the saved settings are in
function ns.NavLoaded()
  if not ns.db.nav.enabled then return end
  ns.Try("world data", ns.WorldData.Load)
  SiobiMinimap.Navigation = public
  ns.On("PLAYER_LOGIN", function() Watch() end)
end

-- /smm nav ----------------------------------------------------------------------------------------
local HELP = {
  "/smm nav: where you're going",
  "/smm nav here [name] (a waypoint where you stand), /smm nav set <x> <y> [name] (on your zone's map, e.g. 42.1 65.3)",
  "/smm nav pin (Blizzard's map pin as the destination), /smm nav clear, /smm nav stop, /smm nav start",
  "/smm nav save [name], /smm nav note <text>, /smm nav list, /smm nav go <name>, /smm nav remove <name>",
  "/smm nav route (the planned route), /smm nav coverage (where ground routes exist)",
  "/smm nav map | minimap | panel on | off (what's drawn; Shift+drag moves the panel, /smm nav panel reset)",
  "/smm nav on | off (after a /reload), /smm nav debug. On the world map: Alt+click sets a waypoint; Alt+click the pin removes it.",
}

function ns.NavSlash(msg)
  local cmd, rest = (msg or ""):match("^(%S*)%s*(.-)%s*$")
  cmd = (cmd or ""):lower()
  if cmd == "on" or cmd == "off" then
    ns.db.nav.enabled = (cmd == "on")
    ns.Print("navigation " .. cmd .. " after a /reload.")
    return
  end
  if not SiobiMinimap.Navigation then ns.Print("navigation is off (/smm nav on, then /reload).") return end
  if cmd == "" or cmd == "status" then
    for _, l in ipairs(N.StatusLines()) do ns.Print(l) end
  elseif cmd == "help" then
    for _, l in ipairs(HELP) do ns.Print(l) end
  elseif cmd == "here" then
    local map, x, y = C.PlayerMap()
    if not x then ns.Print("your position isn't available here.") return end
    local _, err = N.SetWaypoint(map, x, y, { name = rest ~= "" and rest or nil, source = "here" })
    if err then ns.Print(err) else ns.Print("waypoint: " .. W.GetActive().name) end
  elseif cmd == "set" then
    local xs, ys, name = rest:match("^([%d%.]+)[,%s]+([%d%.]+)%s*(.-)$")
    local map = C.PlayerMap()
    if not (xs and map) then ns.Print("/smm nav set <x> <y> [name], e.g. /smm nav set 42.1 65.3 Goldshire") return end
    local _, err = N.SetWaypoint(map, tonumber(xs) / 100, tonumber(ys) / 100, { name = name ~= "" and name or nil, source = "slash" })
    if err then ns.Print(err) else ns.Print("waypoint: " .. W.GetActive().name) end
  elseif cmd == "pin" then
    local w = C_Map and C_Map.HasUserWaypoint and C_Map.HasUserWaypoint() and C_Map.GetUserWaypoint()
    local x, y
    if w then x, y = C.XY(w.position) end
    if not x then ns.Print("there's no map pin (Ctrl+click the world map to place one).") return end
    local _, err = N.SetWaypoint(w.uiMapID, x, y, { source = "blizzard" })
    if err then ns.Print(err) else ns.Print("waypoint from the map pin: " .. W.GetActive().name) end
  elseif cmd == "clear" then
    N.ClearWaypoint(); ns.Print("waypoint cleared.")
  elseif cmd == "stop" then
    N.Stop(); ns.Print("guidance stopped (the waypoint stays; /smm nav start).")
  elseif cmd == "start" then
    local ok, err = N.Start()
    ns.Print(ok and "guidance on." or err)
  elseif cmd == "save" then
    local id, err = W.Save(nil, rest ~= "" and rest or nil)
    ns.Print(id and ("saved: " .. ns.db.nav.saved[id].name) or err)
  elseif cmd == "note" then
    local wp = W.GetActive()
    if not wp then ns.Print("no active waypoint.") return end
    wp.note = rest ~= "" and rest or nil
    if wp.id and ns.db.nav.saved[wp.id] then ns.db.nav.saved[wp.id].note = wp.note end
    ns.Print(wp.note and ("note: " .. wp.note) or "note removed.")
  elseif cmd == "list" then
    local list = W.ListSaved()
    if #list == 0 then ns.Print("no saved waypoints.") return end
    for _, wp in ipairs(list) do
      ns.Print(format("%s (%s %s)%s", wp.name, tostring(wp.zoneName), C.Format(wp.zx, wp.zy), wp.note and (": " .. wp.note) or ""))
    end
  elseif cmd == "go" then
    local id, err = N.Activate(rest)
    ns.Print(id and ("going to " .. W.GetActive().name) or err)
  elseif cmd == "remove" then
    local wp, err = W.Find(rest)
    if not wp then ns.Print(err) return end
    W.RemoveSaved(wp.id); ns.Print("removed: " .. wp.name)
  elseif cmd == "route" then
    local plan, err = N.GetRoute()
    if not plan then ns.Print(err) return end
    local len = plan.length and format("%d yd along the path (straight line %d yd)", plan.length + 0.5, (plan.straight or 0) + 0.5)
      or format("no path (straight line %d yd)", (plan.straight or 0) + 0.5)
    ns.Print(format("route: %s%s, %s, %d points, %d warnings%s", plan.conf,
      plan.reason and (" (" .. plan.reason .. ")") or "", len, plan.points and #plan.points / 2 or 0,
      #(plan.warnings or {}), plan.region and (", region " .. plan.region) or ""))
    for i, w in ipairs(plan.warnings or {}) do
      if i > 8 then ns.Print("...") break end
      local where = ""
      if w.x then
        -- named on the zone map under the point (the same way waypoints are named)
        local map = C.PlayerMap()
        local mx, my = map and C.WorldToMap(plan.cont, w.x, w.y, map)
        local info = map and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
        if mx then where = format(" at %s%s", info and info.name and (info.name .. " ") or "", C.Format(mx, my)) end
      end
      ns.Print(format("  %s%s", w.text or w.code, where))
    end
  elseif cmd == "coverage" then
    local cov = N.GetCoverage()
    if #cov.regions == 0 then ns.Print("no ground data: every route is direction only.") end
    for _, r in ipairs(cov.regions) do
      local z = {}
      for _, zz in ipairs(r.zones) do z[#z + 1] = zz.name end
      ns.Print(format("ground routes (%s, %s): %s — %d nodes, %d paths, from %s", r.id, r.conf:lower(), table.concat(z, ", "),
        r.nodes, r.edges, r.src))
    end
    ns.Print("elsewhere: direction only. Flights and boats: " .. cov.flights .. ".")
  elseif cmd == "test" then
    ns.NavTest.Slash(rest)
  elseif cmd == "map" or cmd == "minimap" or cmd == "panel" then
    local key = ({ map = "worldMapRoute", minimap = "minimapRoute", panel = "statusPanel" })[cmd]
    local word = rest:lower()
    if cmd == "panel" and word == "reset" then
      ns.db.nav.panelPos = nil
      if ns.StatusPanel then ns.StatusPanel.Place() end
      ns.Print("status panel back under the minimap.")
      return
    end
    if word == "on" or word == "off" then ns.db.nav[key] = (word == "on") end
    ns.Print(format("%s: %s", ({ map = "route on the world map", minimap = "route on the minimap", panel = "status panel" })[cmd],
      ns.db.nav[key] and "on" or "off"))
    if ns.MapRenderer then ns.MapRenderer.Refresh() end
    if ns.MinimapRenderer then ns.MinimapRenderer.Refresh() end
    if ns.StatusPanel and ns.StatusPanel.frame then ns.StatusPanel.Update(N.GetStatus()) end
  elseif cmd == "debug" then
    local wp = W.GetActive()
    ns.Print(format("navigating %s, stopped %s, ticker %s, callbacks %d events", tostring(N.IsNavigating()),
      tostring(ns.charDB.nav.stopped), tostring(ticker ~= nil), (function() local n = 0 for _ in pairs(callbacks) do n = n + 1 end return n end)()))
    if wp then
      ns.Print(format("active: map %s %.4f, %.4f; zone %s %s; continent %s world %.1f, %.1f; source %s",
        tostring(wp.map), wp.x, wp.y, tostring(wp.zone), C.Format(wp.zx, wp.zy), tostring(wp.continent), wp.wx, wp.wy, tostring(wp.source)))
    end
    local cont, px, py, src = C.PlayerWorld()
    ns.Print(format("you: continent %s, %s, %s (from %s); map pins %s", tostring(cont), px and format("%.1f", px) or "?",
      py and format("%.1f", py) or "?", tostring(src), tostring(ns.MapPins and ns.MapPins.state or "not added")))
  else
    for _, l in ipairs(HELP) do ns.Print(l) end
  end
end
