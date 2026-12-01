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

-- The cluster (Edit Mode's minimap box) is sized by Blizzard to all its parts plus 20 of padding,
-- and the header and the map sit 10 right of its middle (the round ring's art isn't centred). Ours
-- is: the box is exactly the header's row and the frame, and the header, the frame and the map all
-- share one middle. Edit Mode's "header underneath" puts the row at the bottom; that's followed.
-- (Blizzard re-sizes the cluster in its Layout and re-places these in SetHeaderUnderneath; hooks put
-- ours back after each, changing none of Blizzard's code.)
Q.headerUnderneath = false
local function Outer() return ns.MAP + 2 * (ns.BAND - ns.OVERLAP) end

local function PlaceContainer(container)
  local scale = container:GetScale()
  if not scale or scale <= 0 then scale = 1 end
  container:ClearAllPoints()
  if Q.headerUnderneath then
    container:SetPoint("BOTTOM", MinimapCluster, "BOTTOM", 0, ns.HEADER / scale)
  else
    container:SetPoint("TOP", MinimapCluster, "TOP", 0, -ns.HEADER / scale)
  end
end

local function PlaceHeader()
  local z = MinimapCluster.ZoneTextButton
  if not z then return end
  z:ClearAllPoints()
  if Q.headerUnderneath then z:SetPoint("BOTTOM", MinimapCluster, "BOTTOM", 0, 8)
  else z:SetPoint("TOP", MinimapCluster, "TOP", 0, 0) end
end

local fitting = false
function Q.FitCluster()
  local c = MinimapCluster
  local container = c and c.MinimapContainer
  if not container or fitting then return end
  fitting = true
  local s = container:GetScale()
  if not s or s <= 0 then s = 1 end
  local side = Outer() * s
  c:SetSize(side, ns.HEADER + side)
  fitting = false
end

-- The player's coordinates (Blizzard's own MinimapCluster.MinimapContainer.PlayerCoords, shown by
-- the "minimap coordinates" setting): inside the frame, at the map's bottom middle, over a soft dark
-- backing (Hereabouts' black at half) so they read on any ground. Blizzard still writes the text.
local function PlaceCoords()
  local container = MinimapCluster and MinimapCluster.MinimapContainer
  local pc = container and container.PlayerCoords
  local f = ns.Border.frame
  if not (pc and f) then return end
  pc:ClearAllPoints()
  pc:SetPoint("BOTTOM", Minimap, "BOTTOM", 0, ns.OVERLAP + 4)
  pc:SetFrameLevel(f:GetFrameLevel() + 2)
  if not Q.coordsBack then
    local back = pc:CreateTexture(nil, "BACKGROUND")
    back:SetTexture("Interface\\Buttons\\WHITE8X8")
    back:SetVertexColor(0, 0, 0, 0.5)
    back:SetPoint("CENTER", pc, "CENTER", 0, 0)
    back:SetSize(74, 15)
    Q.coordsBack = back
    local text = pc.CoordText
    if text then
      -- Blizzard empties the text when there's no position (or the setting is off): no backing then
      local function Sync() back:SetShown((text:GetText() or "") ~= "") end
      hooksecurefunc(text, "SetText", Sync)
      hooksecurefunc(text, "SetFormattedText", Sync)
      Sync()
    end
  end
  Q.coords = true
end

-- Minimap buttons from other addons (LibDBIcon-1.0, used by most): it places each one round the
-- map's edge by asking GetMinimapShape(), but only when the button is made or moved. Buttons made
-- before we said "SQUARE" sat on a circle inside the map; they're placed again, by LibDBIcon itself.
function Q.RefreshButtons()
  local lib = LibStub and LibStub("LibDBIcon-1.0", true)
  if not lib then Q.buttons = "no LibDBIcon" return end
  if type(lib.SetButtonRadius) == "function" and type(lib.radius) == "number" then
    lib:SetButtonRadius(lib.radius)        -- its own call: re-places every button, keeps its radius
    local n = 0
    if type(lib.GetButtonList) == "function" then n = #lib:GetButtonList() end
    Q.buttons = n .. " placed again"
  else
    Q.buttons = "LibDBIcon without SetButtonRadius"
  end
end

function Q.Apply()
  local m = _G.Minimap
  if not m then return end
  m:SetMaskTexture(SQUARE)
  m:SetSize(ns.MAP, ns.MAP)
  local outer = Outer()
  local container = MinimapCluster and MinimapCluster.MinimapContainer
  if container then container:SetSize(outer, outer); PlaceContainer(container) end
  if MinimapBackdrop then MinimapBackdrop:SetSize(outer, outer) end
  PlaceHeader()
  Q.FitCluster()
  HideRound()
  ns.Border.SetRotating(Rotating())
  ns.Border.Layout()
  PlaceDiel()
  PlaceCoords()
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
  if MinimapCluster.Layout then
    hooksecurefunc(MinimapCluster, "Layout", function() ns.Try("cluster", Q.FitCluster) end)
  end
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
  ns.Try("buttons", Q.RefreshButtons)
end

-- say "SQUARE" as early as we can (our own saved settings are read), so buttons made after us are
-- placed on the square from the start
ns.On("ADDON_LOADED", function(name)
  if name == ns.name and ns.db and ns.db.enabled then GetMinimapShape = Shape end
end)
ns.On("PLAYER_LOGIN", function()
  if not (ns.db and ns.db.enabled) then return end
  Q.Start()
end)
-- the indoor map loads on demand; square it when it does. And again on each loading screen, after
-- Blizzard's own setup (it can switch the indoor map on and off there).
ns.On("ADDON_LOADED", function(name)
  if name == "Blizzard_HybridMinimap" and Q.applied then SquareHybrid() end
end)
local firstWorld = true
ns.On("PLAYER_ENTERING_WORLD", function()
  if not Q.applied then return end
  Q.Apply()
  if firstWorld then firstWorld = false; Q.RefreshButtons() end   -- buttons some addons make late
end)
