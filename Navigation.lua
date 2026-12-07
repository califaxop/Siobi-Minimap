-- Navigation: the public API (API 5, docs/NAVIGATION_ARCHITECTURE.md §8.1), the status, /smm nav.
-- Guidance is direction only: distance and heading to the waypoint. Computed ground routes were
-- tried and dropped (2026-12-07): without walked routes they weren't good enough to follow.
local _, ns = ...
local C, W = ns.Coords, ns.Waypoint
local N = {}
ns.Nav = N

N.CONF = { VERIFIED = "VERIFIED", APPROXIMATE = "APPROXIMATE", DIRECTION_ONLY = "DIRECTION_ONLY" }
local NOT_YET = "not supported: guidance is direction only"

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

local status
function N.LastStatus() return status end
-- kept for callers of earlier test builds: there are no computed routes
function N.CurrentPlan() return nil end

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
    s.text = "your position isn't available here"
  elseif cont ~= wp.continent then
    s.otherContinent = true
    s.reason = "OTHER_CONTINENT"
    s.text = format("on another continent (you're in %s, the destination is in %s)", ContinentName(cont), ContinentName(wp.continent))
  else
    s.distance = C.Distance(px, py, wp.wx, wp.wy)
    s.bearing = C.Bearing(px, py, wp.wx, wp.wy)
    s.compass = C.Compass(s.bearing)
    s.text = format("%d yd, head %s", s.distance + 0.5, s.compass)
  end
  s.guidance = s.compass and { compass = s.compass, text = "Head " .. s.compass, x = wp.wx, y = wp.wy } or nil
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
  if s.guidance then L[#L + 1] = "Heading: " .. s.guidance.compass end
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
    status = nil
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
  status = nil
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
  status = nil
  Watch()
  Fire("WAYPOINT_CHANGED", nil)
end

function N.GetActiveWaypoint() return W.Copy(W.GetActive()) end
function N.GetStatus() return W.Copy(Compute()) end
-- no computed routes: guidance is direction only (kept in the API for callers)
function N.GetRoute()
  if not W.GetActive() then return nil, "no waypoint" end
  return nil, "no routes: guidance is direction only (distance and heading)"
end
function N.GetCoverage() return { regions = {}, counts = {}, dropped = 0, flights = "not supported", transports = "not supported" } end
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
  SiobiMinimap.Navigation = public
  ns.On("PLAYER_LOGIN", function() Watch() end)
end

-- /smm nav ----------------------------------------------------------------------------------------
local HELP = {
  "/smm nav: where you're going",
  "/smm nav here [name] (a waypoint where you stand), /smm nav set <x> <y> [name] (on your zone's map, e.g. 42.1 65.3)",
  "/smm nav pin (Blizzard's map pin as the destination), /smm nav clear, /smm nav stop, /smm nav start",
  "/smm nav save [name], /smm nav note <text>, /smm nav list, /smm nav go <name>, /smm nav remove <name>",
  "/smm nav minimap | panel on | off (the destination marker on the minimap, the status panel; Shift+drag moves the panel, /smm nav panel reset)",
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
  elseif cmd == "scale" then
    local f = tonumber(rest)
    if f and f > 0 then ns.db.nav.minimapScale = f end
    ns.Print("minimap marker scale: " .. tostring(ns.db.nav.minimapScale or 1))
    if ns.MinimapRenderer then ns.MinimapRenderer.Refresh() end
  elseif cmd == "minimap" or cmd == "panel" then
    local key = ({ minimap = "minimapRoute", panel = "statusPanel" })[cmd]
    local word = rest:lower()
    if cmd == "panel" and word == "reset" then
      ns.db.nav.panelPos = nil
      if ns.StatusPanel then ns.StatusPanel.Place() end
      ns.Print("status panel back under the minimap.")
      return
    end
    if word == "on" or word == "off" then ns.db.nav[key] = (word == "on") end
    ns.Print(format("%s: %s", ({ minimap = "destination on the minimap", panel = "status panel" })[cmd],
      ns.db.nav[key] and "on" or "off"))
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
