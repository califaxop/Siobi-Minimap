-- The destination on the minimap (ARCHITECTURE §7): one frame, child of Blizzard's Minimap, clipped
-- to it, mouse off. It draws the destination (a diamond) when it's in view and otherwise a chevron
-- at the edge pointing to it. It follows the minimap's rotation setting and zoom.
local _, ns = ...
local C, D = ns.Coords, ns.RouteDraw
local MR = { drawn = 0 }
ns.MinimapRenderer = MR

local EDGE = 7            -- units in from the edge for the chevron
local FAST, SLOW = 0.05, 0.25

local function Enabled()
  return ns.db and ns.db.nav.enabled and ns.db.nav.minimapRoute and SiobiMinimap.Navigation
    and ns.Square and ns.Square.applied
end

function MR.Ensure()
  if MR.frame then return true end
  if not Minimap then return false end
  local f = CreateFrame("Frame", nil, Minimap)
  f:SetAllPoints(Minimap)
  if f.SetClipsChildren then f:SetClipsChildren(true) end
  if f.EnableMouse then f:EnableMouse(false) end
  if f.SetFrameLevel then f:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 1) end
  MR.frame = f
  MR.marks = D.Pool(f, "texture", "OVERLAY")
  f:SetScript("OnUpdate", function(_, el) MR.OnUpdate(el) end)
  return true
end

-- yards to minimap units: half the minimap's side is the view radius (adjustable for checking by eye)
function MR.Scale()
  local r = C_Minimap and C_Minimap.GetViewRadius and C_Minimap.GetViewRadius()
  if not (r and r > 0) then return nil end
  local half = (Minimap:GetWidth() or 0) / 2
  if half <= 0 then return nil end
  return half / r * (ns.db.nav.minimapScale or 1), half
end

local function Rotating() return GetCVar and GetCVar("rotateMinimap") == "1" end

local function Mark(x, y, size, style, rot, sub, alpha)
  local t = MR.marks:Acquire()
  t:SetSize(size[1], size[2])
  t:SetPoint("CENTER", MR.frame, "CENTER", x, y)
  if t.SetRotation then t:SetRotation(rot or 0) end
  if t.SetDrawLayer then t:SetDrawLayer("OVERLAY", sub or 1) end
  D.Color(t, style, alpha)
  return t
end

-- a chevron (two short bars) with its tip at (x, y) pointing at angle a (radians, from +x, counter-clockwise)
local function Chevron(x, y, a, style)
  local L = 9
  for _, s in ipairs({ 1, -1 }) do
    local b = a + s * 2.4        -- each arm runs back from the tip at about 137°
    Mark(x + math.cos(b) * L / 2, y + math.sin(b) * L / 2, { L, 2.5 }, style, b, 2)
  end
end

-- where a direction from the centre meets the square's edge (inset)
local function EdgePoint(dx, dy, half)
  local m = math.max(math.abs(dx), math.abs(dy))
  if m == 0 then return 0, 0 end
  local k = (half - EDGE) / m
  return dx * k, dy * k
end

function MR.Draw()
  if not MR.Ensure() then return end
  MR.marks:ReleaseAll()
  MR.drawn = 0
  if not Enabled() then return end
  local wp = ns.Nav.IsNavigating() and ns.Waypoint.GetActive()
  local cont, px, py, src = C.PlayerWorld()
  local scale, half = MR.Scale()
  if not (wp and cont == wp.continent and scale and src == "unit") then return end
  local facing = Rotating() and GetPlayerFacing and GetPlayerFacing() or nil
  local tx, ty = C.ToMinimap(px, py, wp.wx, wp.wy, facing, scale)
  if math.abs(tx) <= half - EDGE and math.abs(ty) <= half - EDGE then
    Mark(tx, ty, { 9, 9 }, D.STYLE.VERIFIED, math.pi / 4, 3, 1.25)
  else
    local ex, ey = EdgePoint(tx, ty, half)
    Chevron(ex, ey, math.atan2(ty, tx), D.STYLE.VERIFIED)
  end
  MR.drawn = 1
end

-- quick while you move or turn, slow while you stand; once a second when there's nothing to draw
local acc, last = 0, nil
function MR.OnUpdate(el)
  acc = acc + el
  if acc < FAST then return end
  if not (Enabled() and ns.Nav.IsNavigating()) then
    if acc < 1 then return end
    acc = 0
    if MR.drawn > 0 or MR.marks:Count() > 0 then ns.Try("minimap route", MR.Draw) end
    return
  end
  local _, px, py = C.PlayerWorld()
  local f = GetPlayerFacing and GetPlayerFacing() or 0
  local moving = not last or last[1] ~= px or last[2] ~= py or last[3] ~= f
  if not moving and acc < SLOW then return end
  acc = 0
  last = { px, py, f }
  ns.Try("minimap route", MR.Draw)
end

function MR.Refresh()
  acc = 1
  if MR.frame then ns.Try("minimap route", MR.Draw) end
end

function MR.Add()
  if MR.added or not (ns.db.nav.enabled and SiobiMinimap.Navigation) then return end
  MR.added = true
  MR.Ensure()
  local nav = SiobiMinimap.Navigation
  for _, e in ipairs({ "WAYPOINT_CHANGED", "STOPPED" }) do
    nav.RegisterCallback(e, function() MR.Refresh() end, "SiobiMinimapMinimapRoute")
  end
  ns.On("MINIMAP_UPDATE_ZOOM", function() MR.Refresh() end)
end

ns.On("PLAYER_LOGIN", function() MR.Add() end)
