-- Waypoints (docs/NAVIGATION_ARCHITECTURE.md §4): the active one is per character
-- (SiobiMinimapCharDB.nav.active); saved ones are account-wide (SiobiMinimapDB.nav.saved).
-- A waypoint keeps the map it was set on and its world position, so it can be shown on any map.
local _, ns = ...
local W = {}
ns.Waypoint = W
local C = ns.Coords

local function Copy(t)
  if type(t) ~= "table" then return t end
  local o = {}
  for k, v in pairs(t) do o[k] = Copy(v) end
  return o
end
W.Copy = Copy

local function MapName(map)
  local info = map and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
  return info and info.name
end
W.MapName = MapName

-- the zone (or the most specific map) at a point of a map, for names and the status line
local function ZoneAt(map, x, y)
  if C_Map and C_Map.GetMapInfoAtPosition then
    local ok, info = pcall(C_Map.GetMapInfoAtPosition, map, x, y)
    if ok and info and info.mapID then return info.mapID, info.name end
  end
  return map, MapName(map)
end

-- a new waypoint table, or nil and why
function W.Make(map, x, y, opts)
  opts = opts or {}
  if type(map) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then return nil, "a map and x, y are needed" end
  if x < 0 or x > 1 or y < 0 or y > 1 then return nil, "x and y go from 0 to 1" end
  local cont, wx, wy = C.MapToWorld(map, x, y)
  if not cont then return nil, "this map has no position in the world (a dungeon's or the whole world's map)" end
  local zone, zoneName = ZoneAt(map, x, y)
  local zx, zy = x, y
  if zone ~= map then
    local ax, ay = C.WorldToMap(cont, wx, wy, zone)
    if ax then zx, zy = ax, ay else zone, zoneName = map, MapName(map) end
  end
  return {
    map = map, x = x, y = y, continent = cont, wx = wx, wy = wy,
    zone = zone, zoneName = zoneName, zx = zx, zy = zy,
    name = (opts.name and opts.name ~= "") and opts.name or format("%s %s", zoneName or "?", C.Format(zx, zy)),
    note = opts.note, source = opts.source or "api", sourceRef = opts.sourceRef, faction = opts.faction,
    created = time and time() or 0,
  }
end

function W.GetActive() return ns.charDB and ns.charDB.nav.active end
function W.SetActive(wp) ns.charDB.nav.active = wp end
function W.ClearActive() ns.charDB.nav.active = nil end

local function NewID()
  local nav = ns.db.nav
  local id = "w" .. nav.nextID
  nav.nextID = nav.nextID + 1
  return id
end

-- saves the active waypoint (or a saved one by id) under a name; returns its id
function W.Save(id, name, note)
  local saved = ns.db.nav.saved
  local wp
  if id then
    wp = saved[id]
    if not wp then return nil, "no saved waypoint " .. tostring(id) end
  else
    local active = W.GetActive()
    if not active then return nil, "no active waypoint" end
    if active.id and saved[active.id] then
      wp = saved[active.id]
    else
      wp = Copy(active)
      wp.id = NewID()
      active.id = wp.id
      saved[wp.id] = wp
    end
  end
  if name and name ~= "" then wp.name = name end
  if note then wp.note = note ~= "" and note or nil end
  local active = W.GetActive()
  if active and active.id == wp.id then active.name, active.note = wp.name, wp.note end
  return wp.id
end

function W.RemoveSaved(id)
  if not ns.db.nav.saved[id] then return false end
  ns.db.nav.saved[id] = nil
  local active = W.GetActive()
  if active and active.id == id then active.id = nil end
  return true
end

function W.ListSaved()
  local list = {}
  for _, wp in pairs(ns.db.nav.saved) do list[#list + 1] = Copy(wp) end
  table.sort(list, function(a, b)
    local an, bn = tostring(a.name):lower(), tostring(b.name):lower()
    if an ~= bn then return an < bn end
    return tostring(a.id) < tostring(b.id)
  end)
  return list
end

-- a saved waypoint by id, or by name (exact, ignoring case; else the only one starting with it)
function W.Find(key)
  local saved = ns.db.nav.saved
  if not key or key == "" then return nil end
  if saved[key] then return saved[key] end
  local low, prefix, n = key:lower(), nil, 0
  for _, wp in pairs(saved) do
    local name = tostring(wp.name):lower()
    if name == low then return wp end
    if name:sub(1, #low) == low then prefix, n = wp, n + 1 end
  end
  if n == 1 then return prefix end
  return nil, n > 1 and "more than one saved waypoint starts with that" or "no saved waypoint by that name"
end
