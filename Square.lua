-- Making Blizzard's own minimap square (docs/M1_TECHNICAL_BREAKDOWN.md §3, §4, §6). Nothing is
-- replaced: the real Minimap keeps drawing the map, the player arrow, pins and tracking; it only
-- gets a square mask and a square size, and Forever's round frame is hidden for ours (Border.lua).
-- Blizzard puts the round mask and frame back in MinimapCluster:UpdateMinimapConfig (at load and
-- whenever "rotate minimap" changes), so a hook (it runs after Blizzard's code, changing none of
-- it) puts ours back each time.
local _, ns = ...
local Q = {}
ns.Square = Q

local SQUARE = "Interface\\Buttons\\WHITE8X8"
Q.applied = false

local function Rotating()
  local ok, v = pcall(GetCVar, "rotateMinimap")
  return ok and v == "1"
end

-- Forever's round frame: hidden (alpha 0, so Blizzard's own Show / SetAtlas calls change nothing)
local function HideRound()
  for _, name in ipairs({ "MinimapCompassTexture", "MinimapCompassTextureUnderlay" }) do
    local t = _G[name]
    if t and t.SetAlpha then t:SetAlpha(0) end
  end
end

-- the day / night badge (Forever's DielFrame) on the frame's top right corner, as it sits on the
-- ring's upper right. Forever scales it against the minimap's Edit Mode size; the offset follows.
local function PlaceDiel()
  local diel = MinimapCluster and MinimapCluster.DielFrame
  local f = ns.Border.frame
  if not (diel and f) then return end
  local s = diel:GetScale()
  if not s or s <= 0 then s = 1 end
  diel:ClearAllPoints()
  diel:SetPoint("CENTER", f, "TOPRIGHT", -22 / s, -22 / s)
end

-- the indoor / special map (Blizzard_HybridMinimap) has its own round mask
local function SquareHybrid()
  local h = _G.HybridMinimap
  if h and h.CircleMask and h.CircleMask.SetTexture then
    h.CircleMask:SetTexture(SQUARE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    Q.hybrid = true
  end
end

-- Blizzard puts the map's container at the cluster's top middle, 10 to the right (the ring's art
-- isn't centred). Our frame is wider than the ring, and the cluster sits against the screen's right
-- edge, so the container hangs from the cluster's right side instead: all of it stays on screen.
-- Edit Mode's "header underneath" moves it to the bottom; that's followed.
Q.headerUnderneath = false
local function PlaceContainer(container)
  local scale = container:GetScale()
  if not scale or scale <= 0 then scale = 1 end
  container:ClearAllPoints()
  if Q.headerUnderneath then
    container:SetPoint("BOTTOMRIGHT", MinimapCluster, "BOTTOMRIGHT", 0, 30 / scale)
  else
    container:SetPoint("TOPRIGHT", MinimapCluster, "TOPRIGHT", 0, -30 / scale)
  end
end

function Q.Apply()
  local m = _G.Minimap
  if not m then return end
  m:SetMaskTexture(SQUARE)
  m:SetSize(ns.MAP, ns.MAP)
  local outer = ns.MAP + 2 * (ns.BAND - ns.OVERLAP)
  local container = MinimapCluster and MinimapCluster.MinimapContainer
  if container then container:SetSize(outer, outer); PlaceContainer(container) end
  if MinimapBackdrop then MinimapBackdrop:SetSize(outer, outer) end
  HideRound()
  ns.Border.SetRotating(Rotating())
  ns.Border.Layout()
  PlaceDiel()
  SquareHybrid()
  Q.applied = true
end

-- other addons (and LibDBIcon's buttons) ask the minimap's shape
local function Shape() return "SQUARE" end

-- a click in the square's corners pings too (Blizzard's own click handler only pings inside a
-- circle of half the map's width; it still runs as before for everywhere else)
local function CornerPing(self)
  local x, y = GetCursorPosition()
  local s = self:GetEffectiveScale()
  local cx, cy = self:GetCenter()
  x, y = x / s - cx, y / s - cy
  local half = self:GetWidth() / 2
  if math.sqrt(x * x + y * y) >= half and math.abs(x) <= half and math.abs(y) <= half then
    self:PingLocation(x, y)
  end
end

function Q.Start()
  local m = _G.Minimap
  if not (m and MinimapCluster) then ns.Print("this client has no minimap frame to make square.") return end
  ns.Border.Create(m)
  GetMinimapShape = Shape
  if MinimapCluster.UpdateMinimapConfig then
    hooksecurefunc(MinimapCluster, "UpdateMinimapConfig", function() ns.Try("square", Q.Apply) end)
  end
  if MinimapCluster.SetHeaderUnderneath then
    hooksecurefunc(MinimapCluster, "SetHeaderUnderneath", function(_, under)
      Q.headerUnderneath = under and true or false
      ns.Try("square", Q.Apply)
    end)
  end
  if MinimapCluster.SetEditModeScale then
    hooksecurefunc(MinimapCluster, "SetEditModeScale", function() ns.Try("square", Q.Apply) end)
  end
  m:HookScript("OnMouseUp", function(self) ns.Try("ping", CornerPing, self) end)
  Q.Apply()
end

ns.On("PLAYER_LOGIN", function()
  if not (ns.db and ns.db.enabled) then return end
  Q.Start()
end)
-- the indoor map loads on demand; square it when it does. And again on each loading screen, after
-- Blizzard's own setup (it can switch the indoor map on and off there).
ns.On("ADDON_LOADED", function(name)
  if name == "Blizzard_HybridMinimap" and Q.applied then SquareHybrid() end
end)
ns.On("PLAYER_ENTERING_WORLD", function()
  if Q.applied then Q.Apply() end
end)
