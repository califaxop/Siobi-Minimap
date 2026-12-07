-- The navigation status panel (VALIDATION §2): under the minimap while navigating,
--   Westfall · 1240 yd
--   Approximate · Head southwest
--   ! Crossing not verified (water)
-- drawn like the coordinates box (the tooltip border tinted bronze over a dark background).
-- Shift+drag moves it; /smm nav panel reset puts it back. Off with /smm nav panel off.
local _, ns = ...
local SP = {}
ns.StatusPanel = SP
local BRONZE = { 0.86, 0.66, 0.36 }
local LINES, WIDTH = 3, 220

local CLASS = { VERIFIED = "Verified route", APPROXIMATE = "Approximate route", DIRECTION_ONLY = "Direction only" }

-- the panel's text from a status (pure: tested offline)
function SP.Lines(s)
  if not s then return {} end
  local T = ns.Ground and ns.Ground.TEXT or {}
  local L = {}
  local dist = s.routeLeft and format("%d yd", s.routeLeft + 0.5) or (s.distance and format("%d yd", s.distance + 0.5)) or s.text
  L[1] = tostring(s.name) .. (dist and (" · " .. dist) or "")
  local class = CLASS[s.conf] or tostring(s.conf)
  if s.conf == "DIRECTION_ONLY" and s.routeLeft then class = "Approximate route, partly direction only" end
  L[2] = class .. (s.guidance and (" · " .. s.guidance.text) or "") .. (s.offRoute and " (off the route)" or "")
  local w
  for _, x in ipairs(s.warnings or {}) do
    if x.code ~= "OTHER_CONTINENT" then w = x break end
  end
  if not w and s.reason then w = { text = T[s.reason] or s.reason } end
  if w then L[3] = "! " .. (w.text or w.code) end
  return L
end

function SP.Ensure()
  if SP.frame then return SP.frame end
  local f = CreateFrame("Frame", "SiobiMinimapNavPanel", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(WIDTH, 16 + LINES * 13)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(0.03, 0.03, 0.03, 0.7)
    f:SetBackdropBorderColor(BRONZE[1], BRONZE[2], BRONZE[3], 1)
  end
  f.text = {}
  for i = 1, LINES do
    local t = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -7 - (i - 1) * 13)
    t:SetPoint("RIGHT", f, "RIGHT", -8, 0)
    if t.SetJustifyH then t:SetJustifyH("LEFT") end
    if t.SetWordWrap then t:SetWordWrap(false) end
    f.text[i] = t
  end
  if f.text[1].SetTextColor then f.text[1]:SetTextColor(BRONZE[1], BRONZE[2], BRONZE[3]) end
  if f.text[3].SetTextColor then f.text[3]:SetTextColor(1, 0.82, 0.2) end
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) if IsShiftKeyDown and IsShiftKeyDown() then self:StartMoving() end end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint(1)
    ns.db.nav.panelPos = { p, rp, x, y }
  end)
  f:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText("Siobi Minimap", BRONZE[1], BRONZE[2], BRONZE[3])
    for _, l in ipairs(ns.Nav.StatusLines()) do GameTooltip:AddLine(l, 1, 1, 1, true) end
    GameTooltip:AddLine("Shift+drag to move", 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  f:SetScript("OnLeave", function() GameTooltip:Hide() end)
  SP.frame = f
  SP.Place()
  f:Hide()
  return f
end

function SP.Place()
  local f = SP.frame
  if not f then return end
  f:ClearAllPoints()
  local pos = ns.db.nav.panelPos
  if pos then
    f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  else
    local anchor = (ns.Border and ns.Border.frame) or Minimap
    f:SetPoint("TOP", anchor, "BOTTOM", 0, -4)
  end
end

function SP.Update(s)
  local f = SP.Ensure()
  if not (ns.db.nav.statusPanel and s and SiobiMinimap.Navigation and SiobiMinimap.Navigation.IsNavigating()) then f:Hide() return end
  local L = SP.Lines(s)
  -- the panel grows to fit its longest line (up to 420 px), so nothing is cut off
  local need = WIDTH
  for i = 1, LINES do
    f.text[i]:SetText(L[i] or "")
    local w = f.text[i].GetStringWidth and f.text[i]:GetStringWidth() or 0
    if w + 16 > need then need = w + 16 end
  end
  if f.SetWidth then f:SetWidth(math.min(420, math.ceil(need))) end
  f:SetHeight(16 + math.max(1, #L) * 13)
  f:Show()
end

function SP.Add()
  if SP.added or not (ns.db.nav.enabled and SiobiMinimap.Navigation) then return end
  SP.added = true
  local nav = SiobiMinimap.Navigation
  nav.RegisterCallback("STATUS", function(_, s) ns.Try("status panel", SP.Update, s) end, "SiobiMinimapPanel")
  nav.RegisterCallback("ROUTE_CHANGED", function() ns.Try("status panel", SP.Update, nav.GetStatus()) end, "SiobiMinimapPanel")
  for _, e in ipairs({ "WAYPOINT_CHANGED", "STOPPED", "ARRIVED" }) do
    nav.RegisterCallback(e, function() ns.Try("status panel", SP.Update, nav.GetStatus()) end, "SiobiMinimapPanel")
  end
end

ns.On("PLAYER_LOGIN", function() SP.Add() end)
