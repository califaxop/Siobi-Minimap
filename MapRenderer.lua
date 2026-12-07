-- The route on the world map (ARCHITECTURE §7): pooled Line regions on a frame over the map's
-- canvas, re-laid when the map, the canvas or the route changes (zoom and pan move the canvas, so
-- the lines follow without per-frame work). Only computed walks are drawn as lines; a
-- direction-only leg is a short row of pale-blue dots from its start toward its target, never a
-- line. Warnings are yellow diamonds. Read-only on Navigation; nothing here touches pins.
local _, ns = ...
local C, D = ns.Coords, ns.RouteDraw
local R = { drawn = 0 }
ns.MapRenderer = R

local WIDTH_PX = 3          -- on screen, whatever the zoom
local DOTS, DOT_GAP, DOT_PX = 5, 9, 4

local function Enabled()
  return ns.db and ns.db.nav.enabled and ns.db.nav.worldMapRoute and SiobiMinimap.Navigation
end

function R.Ensure()
  if R.frame then return true end
  local map = _G.WorldMapFrame
  if not (map and map.GetCanvas) then return false end
  local canvas = map:GetCanvas()
  if not canvas then return false end
  local f = CreateFrame("Frame", nil, canvas)
  f:SetAllPoints(canvas)
  if f.EnableMouse then f:EnableMouse(false) end
  if canvas.GetFrameLevel then f:SetFrameLevel((canvas:GetFrameLevel() or 1) + 1) end
  R.frame, R.map, R.canvas = f, map, canvas
  R.lines = D.Pool(f, "line", "ARTWORK")
  R.dots = D.Pool(f, "texture", "OVERLAY")
  R.marks = D.Pool(f, "texture", "OVERLAY")
  return true
end

local function ReleaseAll()
  R.lines:ReleaseAll(); R.dots:ReleaseAll(); R.marks:ReleaseAll()
end

-- one canvas unit in screen pixels (the map's zoom times the frame's own scale)
local function PxToCanvas(px)
  local s = R.map.GetCanvasScale and R.map:GetCanvasScale() or 1
  return px / ((s and s > 0) and s or 1)
end

function R.Clear()
  if R.frame then ReleaseAll() end
  R.drawn = 0
end

-- draws the active route on the shown map
function R.Draw()
  if not R.Ensure() then return end
  ReleaseAll()
  R.drawn = 0
  if not Enabled() or not (R.map.IsShown and R.map:IsShown()) then return end
  local plan = ns.Nav.CurrentPlan()
  if not plan then return end
  local mapID = R.map:GetMapID()
  local W, H = R.canvas:GetWidth() or 0, R.canvas:GetHeight() or 0
  if W <= 0 or H <= 0 or not mapID then return end
  local cont = plan.cont
  local function M(x, y) return C.WorldToMap(cont, x, y, mapID) end
  local parts = D.Parts(plan)
  -- the computed walk
  if parts.walk and (ns.db.nav.showApproximate or parts.walkConf == "VERIFIED") then
    local style = D.STYLE[parts.walkConf] or D.STYLE.APPROXIMATE
    local thick = PxToCanvas(WIDTH_PX * style.width / 1.5)
    local pts = parts.walk
    local px, py = M(pts[1], pts[2])
    for i = 3, #pts - 1, 2 do
      local qx, qy = M(pts[i], pts[i + 1])
      if px and qx then
        local x0, y0, x1, y1 = D.Clip(px, py, qx, qy, 0, 0, 1, 1)
        if x0 then
          local l = R.lines:Acquire()
          l:SetStartPoint("TOPLEFT", R.frame, x0 * W, -y0 * H)
          l:SetEndPoint("TOPLEFT", R.frame, x1 * W, -y1 * H)
          l:SetThickness(thick)
          D.Color(l, style)
          R.drawn = R.drawn + 1
        end
      end
      px, py = qx, qy
    end
  end
  -- direction only: dots from where the leg starts (you, for a whole direction-only plan) toward its target
  local dirs = parts.directions
  for _, lg in ipairs(dirs) do
    local fx, fy = lg.from.x, lg.from.y
    if #dirs == 1 and not parts.walk then
      local pc, x, y = C.PlayerWorld()
      if pc == cont then fx, fy = x, y end
    end
    local ax, ay = M(fx, fy)
    local bx, by = M(lg.to.x, lg.to.y)
    if ax and bx then
      local dx, dy = (bx - ax) * W, (by - ay) * H
      local len = math.sqrt(dx * dx + dy * dy)
      if len > 0 then
        local gap, size = PxToCanvas(DOT_GAP), PxToCanvas(DOT_PX)
        for k = 1, DOTS do
          local d = k * gap
          if d < len then
            local x, y = ax * W + dx / len * d, ay * H + dy / len * d
            if x >= 0 and x <= W and y >= 0 and y <= H then
              local t = R.dots:Acquire()
              t:SetSize(size, size)
              t:SetPoint("CENTER", R.frame, "TOPLEFT", x, -y)
              D.Color(t, D.STYLE.DIRECTION, 1 - (k - 1) / (DOTS + 1))
            end
          end
        end
      end
    end
  end
  -- warnings: a yellow diamond with a dark centre at each spot (the status line names them)
  local size, inner = PxToCanvas(11), PxToCanvas(5)
  for _, w in ipairs(parts.warnings) do
    local x, y = M(w.x, w.y)
    if x and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
      for k, sz in ipairs({ size, inner }) do
        local t = R.marks:Acquire()
        t:SetSize(sz, sz)
        t:SetPoint("CENTER", R.frame, "TOPLEFT", x * W, -y * H)
        if t.SetRotation then t:SetRotation(math.pi / 4) end
        if t.SetDrawLayer then t:SetDrawLayer("OVERLAY", k) end
        if k == 1 then D.Color(t, D.STYLE.WARNING) elseif t.SetColorTexture then t:SetColorTexture(0.1, 0.07, 0.02, 1) end
      end
    end
  end
end

-- the map's data provider: redraws when the map, its canvas or its size change
local function DefineMixin()
  if SiobiNavRouteProviderMixin then return end
  SiobiNavRouteProviderMixin = CreateFromMixins(MapCanvasDataProviderMixin)
  function SiobiNavRouteProviderMixin:RefreshAllData() ns.Try("map route", R.Draw) end
  function SiobiNavRouteProviderMixin:RemoveAllData() R.Clear() end
  function SiobiNavRouteProviderMixin:OnMapChanged() ns.Try("map route", R.Draw) end
  function SiobiNavRouteProviderMixin:OnCanvasScaleChanged() ns.Try("map route", R.Draw) end
  function SiobiNavRouteProviderMixin:OnCanvasSizeChanged() ns.Try("map route", R.Draw) end
end

function R.Refresh()
  if R.map and R.map.IsShown and R.map:IsShown() then ns.Try("map route", R.Draw) end
end

function R.Add()
  if R.provider or not (ns.db.nav.enabled and SiobiMinimap.Navigation) then return end
  local map = _G.WorldMapFrame
  if not (map and map.AddDataProvider and MapCanvasDataProviderMixin) then return end
  DefineMixin()
  R.provider = CreateFromMixins(SiobiNavRouteProviderMixin)
  map:AddDataProvider(R.provider)
  local nav = SiobiMinimap.Navigation
  for _, e in ipairs({ "ROUTE_CHANGED", "WAYPOINT_CHANGED", "STATUS", "STOPPED" }) do
    nav.RegisterCallback(e, function() R.Refresh() end, "SiobiMinimapMapRoute")
  end
end

ns.On("PLAYER_LOGIN", function() R.Add() end)
