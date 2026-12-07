-- Coordinates for navigation (docs/NAVIGATION_ARCHITECTURE.md §3). Verified on Forever (audit §B.10a):
--   world x = north, world y = west (yards); map x = east, map y = south (0..1);
--   UnitPosition returns (world x, world y, z, continent) in the map->world vector's order;
--   facing: radians, 0 = north, counter-clockwise.
-- Pure functions take numbers; the thin wrappers around the client return nil when it gives nothing.
local _, ns = ...
local C = {}
ns.Coords = C

local function XY(vec)
  if type(vec) ~= "table" then return nil end
  local x, y = vec.x, vec.y
  if (x == nil or y == nil) and vec.GetXY then x, y = vec:GetXY() end
  if type(x) == "number" and type(y) == "number" then return x, y end
end
C.XY = XY

local function Vec(x, y)
  if CreateVector2D then return CreateVector2D(x, y) end
  return { x = x, y = y }
end

-- map (uiMapID, 0..1) -> continent, world x, world y
function C.MapToWorld(map, x, y)
  if not (map and x and y and C_Map and C_Map.GetWorldPosFromMapPos) then return nil end
  local ok, cont, wpos = pcall(C_Map.GetWorldPosFromMapPos, map, Vec(x, y))
  if not ok or not cont then return nil end
  local wx, wy = XY(wpos)
  if not wx then return nil end
  return cont, wx, wy
end

-- continent + world -> x, y (0..1) on the given map; nil when the point isn't on that map's continent
function C.WorldToMap(cont, wx, wy, map)
  if not (cont and wx and wy and C_Map and C_Map.GetMapPosFromWorldPos) then return nil end
  local ok, got, mpos = pcall(C_Map.GetMapPosFromWorldPos, cont, Vec(wx, wy), map)
  if not ok or not got then return nil end
  if map and got ~= map then return nil end
  local x, y = XY(mpos)
  if not x then return nil end
  return x, y, got
end

-- the player: map, x, y (the best map for the player)
function C.PlayerMap()
  if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
  local map = C_Map.GetBestMapForUnit("player")
  if not map then return nil end
  local x, y = XY(C_Map.GetPlayerMapPosition(map, "player"))
  if not x then return map end
  return map, x, y
end

-- the player in world yards: continent, x, y, and where it came from ("unit" or "map"); nil if neither works
function C.PlayerWorld()
  if UnitPosition then
    local ok, x, y, _, inst = pcall(UnitPosition, "player")
    if ok and type(x) == "number" and type(y) == "number" and inst then return inst, x, y, "unit" end
  end
  local map, mx, my = C.PlayerMap()
  if map and mx then
    local cont, wx, wy = C.MapToWorld(map, mx, my)
    if cont then return cont, wx, wy, "map" end
  end
end

function C.Distance(ax, ay, bx, by)
  local dx, dy = bx - ax, by - ay
  return math.sqrt(dx * dx + dy * dy)
end

-- the direction from a to b, in degrees clockwise from north (0 north, 90 east)
function C.Bearing(ax, ay, bx, by)
  local north, east = bx - ax, -(by - ay)          -- world y grows west
  local deg = math.deg(math.atan2(east, north))
  if deg < 0 then deg = deg + 360 end
  return deg
end

local COMPASS = { "north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest" }
function C.Compass(deg)
  return COMPASS[math.floor(((deg or 0) + 22.5) / 45) % 8 + 1]
end

-- the player's facing as a bearing (degrees clockwise from north); nil if the client gives none
function C.FacingBearing()
  local f = GetPlayerFacing and GetPlayerFacing()
  if type(f) ~= "number" then return nil end
  return (360 - math.deg(f)) % 360
end

-- a world point relative to the player, on the minimap: right, up in minimap units (for M4's renderer).
-- facing: radians (counter-clockwise from north) when the minimap rotates, nil when it doesn't.
-- scale: minimap units per yard (half the map's width / the view radius; checked by eye in M4).
function C.ToMinimap(px, py, wx, wy, facing, scale)
  local east, north = -(wy - py), wx - px
  if facing then
    local c, s = math.cos(facing), math.sin(facing)
    east, north = east * c + north * s, -east * s + north * c
  end
  return east * scale, north * scale
end

-- "42.1, 65.3" (the game's own way of showing map coordinates)
function C.Format(x, y)
  if not (x and y) then return "?" end
  return string.format("%.1f, %.1f", x * 100, y * 100)
end
