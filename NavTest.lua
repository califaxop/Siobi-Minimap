-- /smm nav test: the traversal tools for the validation gate (docs/NAVIGATION_VALIDATION.md §6B).
-- Test builds only (a version with "-test"). A test run guides you to the route's first stop, then
-- logs your walk every 2 s from there: the distance walked, how far and how long you were off the
-- route, the plans shown (class, warnings) and your notes, until you record the outcome.
-- The log is kept in SiobiMinimapDB.nav.validation. A screenshot alone is never a traversal.
local addonName, ns = ...
local C = ns.Coords
local T = {}
ns.NavTest = T

local EVERY = 2            -- s between log points
local START_RADIUS = 30    -- yd from the first stop where the log begins
local OFF = 40             -- yd off the route (R10)
local DETOUR_RATIO, DETOUR_OFF_S = 1.3, 15
local RESULTS = { reached = true, detour = true, blocked = true, gaveup = true }

function T.Version()
  local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  return get and get(addonName, "Version") or "?"
end
function T.Enabled() return tostring(T.Version()):find("%-test") ~= nil or T.force end

-- the test catalogue: the one on your continent, else the first by name (test builds carry one)
local function Catalogue()
  local all = ns.NavData and ns.NavData.validation
  if not all then return nil end
  local cont = C.PlayerWorld()
  local ids = {}
  for k in pairs(all) do ids[#ids + 1] = k end
  table.sort(ids)
  for _, k in ipairs(ids) do if all[k].cont == cont then return all[k] end end
  return ids[1] and all[ids[1]]
end

function T.Find(id)
  local cat = Catalogue()
  if not (cat and id) then return nil end
  id = id:upper()
  if id:match("^%d+$") then id = format("%s-%02d", cat.region, tonumber(id)) end
  for _, r in ipairs(cat.routes) do if r.id == id then return r, cat end end
  for _, c in pairs(ns.NavData.validation) do
    for _, r in ipairs(c.routes) do if r.id == id then return r, c end end
  end
end

local function InSample(cat, id)
  for _, s in ipairs(cat.sample or {}) do if s == id then return true end end
end

local function Store()
  local v = ns.db.nav.validation
  if type(v) ~= "table" then v = {}; ns.db.nav.validation = v end
  return v
end

local function R1(v) return math.floor(v * 10 + 0.5) / 10 end

-- a plan as logged: class, lengths, warnings (code and place), the path
local function Snapshot(plan, elapsed)
  local s = { at = elapsed, stop = T.active and T.active.stop, conf = plan.conf, reason = plan.reason, length = plan.length and R1(plan.length),
    straight = plan.straight and R1(plan.straight), warnings = {}, points = {} }
  for _, w in ipairs(plan.warnings or {}) do
    s.warnings[#s.warnings + 1] = { code = w.code, x = w.x and R1(w.x), y = w.y and R1(w.y) }
  end
  for i, v in ipairs(plan.points or {}) do s.points[i] = math.floor(v + 0.5) end
  return s
end

local function SetStop(run, k)
  local stop = run.stops[k]
  local nav = SiobiMinimap.Navigation
  local map = ns.Nav.ContinentMap(run.cont)
  local x, y = C.WorldToMap(run.cont, stop.x, stop.y, map)
  if not x then ns.Print("can't place " .. stop.name .. " on the map.") return false end
  run.stop = k          -- before the waypoint: its first plan is logged for this stop
  local id, err = nav.SetWaypoint(map, x, y, { name = run.id .. ": " .. stop.name, source = "test", sourceRef = run.id })
  if not id then ns.Print(err) return false end
  return true
end

local function Begin(run)
  run.started = time and time() or 0
  run.track = {}
  ns.Print(format("%s: the log has started at %s. Follow the guidance; /smm nav test here <note> marks a spot.", run.id, run.stops[1].name))
  SetStop(run, 2)
end

-- every 2 s while a test runs
function T.Step()
  local run = T.active
  if not run then return end
  local cont, px, py = C.PlayerWorld()
  if not cont or cont ~= run.cont then return end
  if not run.started then
    local s = run.stops[1]
    if math.sqrt((px - s.x) ^ 2 + (py - s.y) ^ 2) <= START_RADIUS then Begin(run) end
    return
  end
  local tr = run.track
  local n = #tr
  if n >= 2 then
    run.walked = run.walked + math.sqrt((px - tr[n - 1]) ^ 2 + (py - tr[n]) ^ 2)
  end
  tr[n + 1] = R1(px); tr[n + 2] = R1(py)
  local plan = ns.Nav.CurrentPlan()
  if plan and plan.points then
    local p = ns.Route.Progress(plan, px, py)
    if p then
      if p.off > run.maxOff then run.maxOff = R1(p.off) end
      if p.off > OFF then
        run.offTime = run.offTime + EVERY
        run.offRun = run.offRun + EVERY
        if run.offRun > run.offRunMax then run.offRunMax = run.offRun end
      else
        run.offRun = 0
      end
    end
  end
end

local function OnRoute(_, plan)
  local run = T.active
  if not (run and run.started and plan) then return end
  if #run.plans < 12 then
    run.plans[#run.plans + 1] = Snapshot(plan, (time and time() or 0) - run.started)
  end
end

local function OnArrived()
  local run = T.active
  if not (run and run.started) then return end
  if run.stop < #run.stops then
    ns.Print(format("%s: reached %s.", run.id, run.stops[run.stop].name))
    SetStop(run, run.stop + 1)
  else
    run.arrived = true
    ns.Print(format("%s: reached the last stop. Record it: /smm nav test result reached | detour | blocked | gaveup [note]", run.id))
  end
end

local function Ticker(on)
  if on and not T.ticker and C_Timer and C_Timer.NewTicker then
    T.ticker = C_Timer.NewTicker(EVERY, function() ns.Try("nav test", T.Step) end)
  elseif not on and T.ticker then
    T.ticker:Cancel(); T.ticker = nil
  end
end

function T.Go(id)
  local r, cat = T.Find(id)
  if not r then return nil, "no such test route (/smm nav test list)" end
  if r.unresolved then return nil, r.id .. " can't be placed from client data: " .. r.unresolved end
  local stops = {}
  for i, s in ipairs(r.stops) do stops[i] = { name = s.name, x = s.x, y = s.y } end
  if r.ingame then
    -- the last stop is yours: the active waypoint (for example the Deadmines entrance you Alt+clicked)
    local wp = SiobiMinimap.Navigation.GetActiveWaypoint()
    if not (wp and wp.continent == cat.cont) then
      return nil, r.id .. " ends at a place only the game shows: set a waypoint there first (Alt+click the map), then /smm nav test go " .. r.id
    end
    stops[#stops] = { name = r.stops[#r.stops].name, x = wp.wx, y = wp.wy }
  end
  if T.active then T.Stop("replaced") end
  local run = { id = r.id, cont = cat.cont, stops = stops, build = select(2, GetBuildInfo()), version = T.Version(),
    date = date and date("%Y-%m-%d %H:%M") or "", walked = 0, maxOff = 0, offTime = 0, offRun = 0, offRunMax = 0,
    plans = {}, notes = {}, stop = 1 }
  T.active = run
  local v = Store()
  v[r.id] = v[r.id] or { runs = {} }
  table.insert(v[r.id].runs, run)
  Ticker(true)
  local cont, px, py = C.PlayerWorld()
  if cont == cat.cont and math.sqrt((px - stops[1].x) ^ 2 + (py - stops[1].y) ^ 2) <= START_RADIUS then
    Begin(run)
  else
    SetStop(run, 1)
    ns.Print(format("%s: go to the start, %s. The log starts within %d yd of it.", r.id, stops[1].name, START_RADIUS))
  end
  return run
end

-- outcome + R10's detour test on the raw numbers
function T.Summary(run)
  -- the route's length: the first plan shown for each leg (stop), summed
  local len, seen = 0, {}
  for _, p in ipairs(run.plans) do
    if p.stop and not seen[p.stop] then seen[p.stop] = true; len = len + (p.length or p.straight or 0) end
  end
  if len == 0 then len = nil end
  local ratio = len and len > 0 and run.walked / len or nil
  local auto = (ratio and ratio > DETOUR_RATIO) or run.offRunMax > DETOUR_OFF_S
  return { ratio = ratio, length = len, autoDetour = auto and true or false }
end

function T.Result(word, note)
  local run = T.active
  if not run then return nil, "no test running (/smm nav test go <route>)" end
  word = (word or ""):lower()
  if not RESULTS[word] then return nil, "the outcome is one of: reached, detour, blocked, gaveup" end
  run.result, run.resultNote = word, (note ~= "" and note or nil)
  local cont, px, py = C.PlayerWorld()
  if cont then run.resultAt = { R1(px), R1(py) } end
  run.ended = time and time() or 0
  local s = T.Summary(run)
  run.ratio, run.autoDetour = s.ratio and R1(s.ratio), s.autoDetour
  T.active = nil
  Ticker(false)
  return run
end

function T.Stop(why)
  local run = T.active
  if not run then return end
  run.result = run.result or why or "stopped"
  T.active = nil
  Ticker(false)
end

function T.Note(text)
  local run = T.active
  if not run then return nil, "no test running" end
  local cont, px, py = C.PlayerWorld()
  local map, mx, my = C.PlayerMap()
  local info = map and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
  local n = { text = text, x = px and R1(px), y = py and R1(py), at = run.started and ((time and time() or 0) - run.started) or 0,
    where = mx and format("%s %s", info and info.name or "", C.Format(mx, my)) or nil }
  table.insert(run.notes, n)
  return n
end

-- one line per route that has a run (its latest)
function T.ReportLines()
  local cat = Catalogue()
  local v = Store()
  local L = {}
  for _, r in ipairs(cat and cat.routes or {}) do
    local e = v[r.id]
    local run = e and e.runs[#e.runs]
    if run then
      local p = run.plans[1]
      local nw = p and #p.warnings or 0
      L[#L + 1] = format("%s: %s%s — %s; walked %d yd%s, max off %d yd, off-route %d s (longest %d s)%s; %d notes%s",
        r.id, p and p.conf or "no plan", p and format(" (%d warnings)", nw) or "",
        run.result or (T.active == run and "running" or "no result"), run.walked + 0.5,
        run.ratio and format(" (%.2f× the route)", run.ratio) or "", run.maxOff + 0.5, run.offTime, run.offRunMax,
        run.autoDetour and ", DETOUR by R10" or "", #run.notes, run.date ~= "" and (", " .. run.date) or "")
    end
  end
  return L
end

local HELP = {
  "/smm nav test list: the region's test routes (* = the traversal sample)",
  "/smm nav test go <route>: guides you to its start, then logs the walk (e.g. /smm nav test go 07)",
  "/smm nav test here <note>: marks a spot (e.g. \"no bridge here\")",
  "/smm nav test result reached | detour | blocked | gaveup [note]: records the outcome",
  "/smm nav test report: one line per tested route; /smm nav test stop: stops without an outcome",
  "/smm nav test scale <factor>: the minimap overlay's scale, to check by eye (default 1)",
}

function T.Slash(rest)
  if not T.Enabled() then ns.Print("the test tools are in test builds only.") return end
  local cmd, arg = (rest or ""):match("^(%S*)%s*(.-)%s*$")
  cmd = (cmd or ""):lower()
  local cat = Catalogue()
  if cmd == "list" then
    if not cat then ns.Print("no test routes in this build.") return end
    for _, r in ipairs(cat.routes) do
      local names = {}
      for _, s in ipairs(r.stops) do names[#names + 1] = s.name end
      ns.Print(format("%s%s %s (%s)%s", r.id, InSample(cat, r.id) and "*" or "", table.concat(names, " → "), r.category,
        r.unresolved and " — can't be placed" or (r.ingame and " — set the end yourself" or "")))
    end
  elseif cmd == "go" then
    local run, err = T.Go(arg)
    if not run then ns.Print(err) end
  elseif cmd == "here" then
    local n, err = T.Note(arg ~= "" and arg or "(no note)")
    ns.Print(n and ("noted" .. (n.where and (" at " .. n.where) or "") .. ": " .. n.text) or err)
  elseif cmd == "result" then
    local word, note = arg:match("^(%S*)%s*(.-)$")
    local run, err = T.Result(word, note)
    if not run then ns.Print(err) return end
    ns.Print(format("%s: %s recorded. /smm nav test report for the summary.", run.id, run.result))
  elseif cmd == "stop" then
    if not T.active then ns.Print("no test running.") return end
    T.Stop(); ns.Print("test stopped (no outcome recorded).")
  elseif cmd == "report" then
    local L = T.ReportLines()
    if #L == 0 then ns.Print("no test runs yet.") end
    for _, l in ipairs(L) do ns.Print(l) end
  elseif cmd == "scale" then
    local f = tonumber(arg)
    if not f or f <= 0 then ns.Print("minimap scale: " .. tostring(ns.db.nav.minimapScale or 1)) return end
    ns.db.nav.minimapScale = f
    if ns.MinimapRenderer then ns.MinimapRenderer.Refresh() end
    ns.Print("minimap overlay scale: " .. f)
  else
    for _, l in ipairs(HELP) do ns.Print(l) end
  end
end

function T.Add()
  if T.added or not SiobiMinimap.Navigation then return end
  T.added = true
  local nav = SiobiMinimap.Navigation
  nav.RegisterCallback("ROUTE_CHANGED", OnRoute, "SiobiMinimapNavTest")
  nav.RegisterCallback("ARRIVED", OnArrived, "SiobiMinimapNavTest")
end

ns.On("PLAYER_LOGIN", function() T.Add() end)
