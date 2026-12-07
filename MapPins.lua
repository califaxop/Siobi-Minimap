-- The world map (docs/NAVIGATION_ARCHITECTURE.md §7): one data provider with the destination pin,
-- and Alt+click (the clickModifier setting) on the map to set a waypoint there. Plain clicks,
-- Ctrl+click (Blizzard's own map pin) and right-clicks are left to the map: our click handler runs
-- after Blizzard's (priority 80 < 90) and only answers the chosen modifier with the left button.
-- No pins are made or removed in combat: the map's pins wait until combat ends.
local _, ns = ...
local C, W = ns.Coords, ns.Waypoint
local M = { state = "not added" }
ns.MapPins = M
local TEMPLATE = "SiobiNavPinTemplate"
local PRIORITY = 80

local function InCombat() return InCombatLockdown and InCombatLockdown() end

function M.ModifierDown()
  local mod = ns.db and ns.db.nav.clickModifier or "ALT"
  local alt, ctrl, shift = IsAltKeyDown and IsAltKeyDown(), IsControlKeyDown and IsControlKeyDown(), IsShiftKeyDown and IsShiftKeyDown()
  if mod == "SHIFT" then return shift and not alt and not ctrl end
  return alt and not ctrl and not shift
end

-- a flight master under the click (the map's own icons): its node, so the waypoint is named for it
local SNAP = 12   -- on-screen units
function M.TaxiNear(map, mapID, x, y)
  if not (C_TaxiMap and C_TaxiMap.GetTaxiNodesForMap) then return nil end
  local ok, nodes = pcall(C_TaxiMap.GetTaxiNodesForMap, mapID)
  if not ok or type(nodes) ~= "table" then return nil end
  local w, h = 1, 1
  local okc, canvas = pcall(map.GetCanvas, map)
  if okc and canvas then
    local s = (map.GetCanvasScale and map:GetCanvasScale() or 1) * (canvas:GetEffectiveScale() or 1)
    w, h = (canvas:GetWidth() or 1) * s, (canvas:GetHeight() or 1) * s
  end
  local best, bestD
  for _, nd in ipairs(nodes) do
    local nx, ny = C.XY(nd.position)
    if nx then
      local d = math.sqrt(((nx - x) * w) ^ 2 + ((ny - y) * h) ^ 2)
      if d <= SNAP and (not bestD or d < bestD) then best, bestD = nd, d end
    end
  end
  if best then return best, C.XY(best.position) end
end

-- the canvas click handler: (map, button, x, y) with x, y from 0 to 1 on the shown map
function M.OnCanvasClick(map, button, x, y)
  if button ~= "LeftButton" or not M.ModifierDown() then return false end
  local nav = SiobiMinimap.Navigation
  if not nav then return false end
  local mapID = map:GetMapID()
  local opts = { source = "map" }
  local node, nx, ny = M.TaxiNear(map, mapID, x, y)
  if node then
    x, y = nx, ny
    opts = { source = "taxi", sourceRef = node.nodeID, name = "Flight master: " .. tostring(node.name) }
  end
  local id, err = nav.SetWaypoint(mapID, x, y, opts)
  if not id then ns.Print(err) end
  return true
end

-- the pin and the provider: made at login, once Blizzard's map canvas mixins are surely there
local function DefineMixins()
if SiobiNavPinMixin then return end
SiobiNavPinMixin = CreateFromMixins(MapCanvasPinMixin)

function SiobiNavPinMixin:OnLoad()
  self:SetScalingLimits(1, 1.0, 1.2)
  self.Outer:SetRotation(math.pi / 4)
  self.Inner:SetRotation(math.pi / 4)
  self.Glow:SetRotation(math.pi / 4)
end

function SiobiNavPinMixin:OnAcquired(wp, x, y)
  self:UseFrameLevelType("PIN_FRAME_LEVEL_WAYPOINT_LOCATION")
  self.wp = wp
  self:SetPosition(x, y)
end

function SiobiNavPinMixin:OnMouseEnter()
  local tip = GameTooltip
  tip:SetOwner(self, "ANCHOR_RIGHT")
  tip:SetText("Siobi Minimap", 0.86, 0.66, 0.36)
  local nav = SiobiMinimap.Navigation
  for _, l in ipairs(ns.Nav.StatusLines()) do tip:AddLine(l, 1, 1, 1, true) end
  local mod = (ns.db.nav.clickModifier == "SHIFT") and "Shift" or "Alt"
  tip:AddLine(nav and not nav.IsNavigating() and "Click: start guidance" or " ", 0.6, 0.6, 0.6)
  tip:AddLine(mod .. "+click: remove", 0.6, 0.6, 0.6)
  tip:Show()
end

function SiobiNavPinMixin:OnMouseLeave() GameTooltip:Hide() end

function SiobiNavPinMixin:OnMouseClickAction(button)
  local nav = SiobiMinimap.Navigation
  if button ~= "LeftButton" or not nav then return end
  if M.ModifierDown() then nav.ClearWaypoint()
  elseif not nav.IsNavigating() then nav.Start() end
  GameTooltip:Hide()
end

-- the provider ------------------------------------------------------------------------------------
SiobiNavProviderMixin = CreateFromMixins(MapCanvasDataProviderMixin)

function SiobiNavProviderMixin:OnAdded(map)
  MapCanvasDataProviderMixin.OnAdded(self, map)
  map:AddCanvasClickHandler(M.OnCanvasClick, PRIORITY)
end

function SiobiNavProviderMixin:OnRemoved(map)
  map:RemoveCanvasClickHandler(M.OnCanvasClick, PRIORITY)
  MapCanvasDataProviderMixin.OnRemoved(self, map)
end

function SiobiNavProviderMixin:RemoveAllData()
  if InCombat() then M.pending = true return end
  self:GetMap():RemoveAllPinsByTemplate(TEMPLATE)
end
function SiobiNavProviderMixin:RefreshAllData() M.RefreshProvider(self) end

end

-- where the active waypoint sits on the shown map (nil when it isn't on it)
function M.Where(wp, mapID)
  if not (wp and mapID) then return nil end
  if wp.map == mapID then return wp.x, wp.y end
  local x, y = C.WorldToMap(wp.continent, wp.wx, wp.wy, mapID)
  if x and x >= 0 and x <= 1 and y >= 0 and y <= 1 then return x, y end
end

function M.RefreshProvider(self)
  if InCombat() then M.pending = true return end
  M.pending = nil
  local map = self:GetMap()
  map:RemoveAllPinsByTemplate(TEMPLATE)
  local wp = W.GetActive()
  local x, y = M.Where(wp, map:GetMapID())
  if x then map:AcquirePin(TEMPLATE, W.Copy(wp), x, y) end
end

function M.Refresh()
  local p = M.provider
  if not (p and p:GetMap()) then return end
  if InCombat() then M.pending = true return end
  if p:GetMap():IsShown() then p:RefreshAllData() else M.pending = true end
end

function M.Add()
  if M.provider or not ns.db.nav.enabled or not SiobiMinimap.Navigation then return end
  local map = _G.WorldMapFrame
  if not (map and map.AddDataProvider and MapCanvasPinMixin and MapCanvasDataProviderMixin) then
    M.state = "world map not available"
    return
  end
  DefineMixins()
  M.provider = CreateFromMixins(SiobiNavProviderMixin)
  map:AddDataProvider(M.provider)
  M.state = "added"
  SiobiMinimap.Navigation.RegisterCallback("WAYPOINT_CHANGED", function() ns.Try("map pins", M.Refresh) end, "SiobiMinimapMapPins")
  ns.On("PLAYER_REGEN_ENABLED", function() if M.pending then M.Refresh() end end)
end

ns.On("PLAYER_LOGIN", function() M.Add() end)
