-- The route on the minimap (ARCHITECTURE §7): one frame, child of Blizzard's Minimap, clipped to
-- it, mouse off. It draws the route near you (lines), the next point to head for (a dot), the
-- destination (a diamond) and, when the destination is out of view or the plan is direction only,
-- a chevron at the edge pointing to it. It follows the minimap's rotation setting and zoom.
-- The first few units around the centre stay clear for the player arrow.
local _, ns = ...
local C, D = ns.Coords, ns.RouteDraw
local MR = { drawn = 0 }
ns.MinimapRenderer = MR

local CLEAR = 8           -- units around the centre left undrawn (the player arrow)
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
  MR.lines = D.Pool(f, "line", "ARTWORK")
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
  MR.lines:ReleaseAll(); MR.marks:ReleaseAll()
  MR.drawn = 0
  if not Enabled() then return end
  local plan, seg = ns.Nav.CurrentPlan()
  local cont, px, py, src = C.PlayerWorld()
  local scale, half = MR.Scale()
  if not (plan and cont == plan.cont and scale and src == "unit") then return end
  local facing = Rotating() and GetPlayerFacing and GetPlayerFacing() or nil
  local function P(x, y) return C.ToMinimap(px, py, x, y, facing, scale) end
  local parts = D.Parts(plan)
  local reach = half * 2 / scale            -- yards: draw points within two half-widths
  -- the walk near you, from just behind where you are
  if parts.walk and (ns.db.nav.showApproximate or parts.walkConf == "VERIFIED") then
    local style = D.STYLE[parts.walkConf] or D.STYLE.APPROXIMATE
    local pts = parts.walk
    local first = math.max(1, (seg or 1) - 1)
    for i = 2 * first - 1, #pts - 3, 2 do
      local ax, ay, bx, by = pts[i], pts[i + 1], pts[i + 2], pts[i + 3]
      -- skip segments wholly far away (both ends beyond reach on the same side is enough of a test)
      local near = math.min(math.abs(ax - px), math.abs(bx - px)) < reach + 50 or math.min(math.abs(ay - py), math.abs(by - py)) < reach + 50
      if near then
        local x0, y0 = P(ax, ay)
        local x1, y1 = P(bx, by)
        local cx0, cy0, cx1, cy1 = D.Clip(x0, y0, x1, y1, -half, -half, half, half)
        if cx0 then
          for _, piece in ipairs(D.OutsideCircle(cx0, cy0, cx1, cy1, CLEAR)) do
            local l = MR.lines:Acquire()
            l:SetStartPoint("CENTER", MR.frame, piece[1], piece[2])
            l:SetEndPoint("CENTER", MR.frame, piece[3], piece[4])
            l:SetThickness(style.width)
            D.Color(l, style)
            MR.drawn = MR.drawn + 1
          end
        end
      end
    end
  end
  -- the next point to head for
  local st = ns.Nav.LastStatus and ns.Nav.LastStatus()
  local g = st and st.guidance
  if g and g.x and parts.walk then
    local x, y = P(g.x, g.y)
    if math.abs(x) < half - 3 and math.abs(y) < half - 3 and (x * x + y * y) > CLEAR * CLEAR then
      Mark(x, y, { 4, 4 }, D.STYLE.APPROXIMATE, 0, 3, 1.8)
    end
  end
  -- the destination, or a chevron at the edge toward it
  local tx, ty = P(plan.to.x, plan.to.y)
  local inView = math.abs(tx) <= half - EDGE and math.abs(ty) <= half - EDGE
  local direct = not parts.walk
  if inView then
    Mark(tx, ty, { 9, 9 }, direct and D.STYLE.DIRECTION or D.STYLE.VERIFIED, math.pi / 4, 3, direct and 1 or 1.25)
  else
    local ex, ey = EdgePoint(tx, ty, half)
    Chevron(ex, ey, math.atan2(ty, tx), direct and D.STYLE.DIRECTION or D.STYLE.VERIFIED)
  end
end

-- quick while you move or turn, slow while you stand; once a second when there's nothing to draw
local acc, last = 0, nil
function MR.OnUpdate(el)
  acc = acc + el
  if acc < FAST then return end
  if not (Enabled() and ns.Nav.CurrentPlan()) then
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
  for _, e in ipairs({ "ROUTE_CHANGED", "WAYPOINT_CHANGED", "STOPPED" }) do
    nav.RegisterCallback(e, function() MR.Refresh() end, "SiobiMinimapMinimapRoute")
  end
  ns.On("MINIMAP_UPDATE_ZOOM", function() MR.Refresh() end)
end

ns.On("PLAYER_LOGIN", function() MR.Add() end)
