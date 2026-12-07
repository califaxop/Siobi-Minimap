-- Siobi Minimap's stand-in for the game (tests/run.lua, tests/frame.lua): just enough of Forever's
-- minimap cluster for the addon's files to load and run.
local events, hooks = {}, {}
MOCK = { cvars = { rotateMinimap = "0" }, loaded = {}, cursor = { 0, 0 }, pings = {} }
local function obj(name)
  local o = { _scripts = {}, _shown = true, _alpha = 1, _points = {}, _name = name, _w = 0, _h = 0, _scale = 1 }
  return setmetatable(o, { __index = function(t, k)
    local m = MOCK.methods[k]
    if m then return m end
    if type(k) ~= "string" or not k:match("^%u") then return nil end
    if k:find("^Create") then return function() return obj() end end
    if k:find("^Get") or k:find("^Is") then return function() return nil end end
    return function() end
  end })
end
MOCK.methods = {
  SetScript = function(s, n, f) s._scripts[n] = f end,
  HookScript = function(s, n, f) local p = s._scripts[n]; s._scripts[n] = p and function(...) p(...); f(...) end or f end,
  RegisterEvent = function(s, e) events[e] = events[e] or {}; table.insert(events[e], s) end,
  Show = function(s) s._shown = true end, Hide = function(s) s._shown = false end,
  SetShown = function(s, v) s._shown = v and true or false end, IsShown = function(s) return s._shown end,
  SetAlpha = function(s, a) s._alpha = a end, GetAlpha = function(s) return s._alpha end,
  SetSize = function(s, w, h) s._w, s._h = w, h end, GetWidth = function(s) return s._w end, GetHeight = function(s) return s._h end,
  SetWidth = function(s, w) s._w = w end, SetHeight = function(s, h) s._h = h end,
  SetPoint = function(s, ...) table.insert(s._points, { ... }) end,
  GetNumPoints = function(s) return #s._points end, GetPoint = function(s, i) return unpack(s._points[i]) end, ClearAllPoints = function(s) s._points = {} end,
  SetTexture = function(s, t, ...) s._tex = t end, SetTexCoord = function(s, ...) s._coords = { ... } end,
  SetMaskTexture = function(s, t) s._mask = t end,
  GetScale = function(s) return s._scale end, SetScale = function(s, v) s._scale = v end, GetEffectiveScale = function() return 1 end,
  GetCenter = function() return 500, 500 end,
  PingLocation = function(s, x, y) table.insert(MOCK.pings, { x, y }) end,
  GetFrameLevel = function(s) return s._level or 2 end,
  CreateTexture = function(s) local t = obj(); s._textures = s._textures or {}; table.insert(s._textures, t); return t end,
  CreateMaskTexture = function() return obj() end,
}
CreateFrame = function(_, name, parent) local f = obj(name); f._parent = parent; if name then _G[name] = f end; return f end
hooksecurefunc = function(t, name, fn) local orig = t[name]; rawset(t, name, function(...) local r = orig(...); fn(...); return r end) end
GetCVar = function(n) return MOCK.cvars[n] end
GetCursorPosition = function() return MOCK.cursor[1], MOCK.cursor[2] end
GetBuildInfo = function() return "1.60.1", "71139", "", 16001 end
C_AddOns = { IsAddOnLoaded = function(n) return MOCK.loaded[n] or false end, GetAddOnMetadata = function() return "1.0.1" end }
SlashCmdList = {}
format = string.format
PRINTS = {}
print = function(...) local t = {}; for i = 1, select("#", ...) do t[i] = tostring(select(i, ...)) end; PRINTS[#PRINTS + 1] = table.concat(t, " ") end
-- Forever's atlases, as the client reported them in game (2x file 8026708)
local ATLAS = {
  ["UI-HUD-Minimap-Frame-Circle"] = { file = 8026708, width = 253, height = 253, leftTexCoord = 509 / 1024, rightTexCoord = 1015 / 1024, topTexCoord = 1 / 1024, bottomTexCoord = 507 / 1024 },
  ["UI-HUD-Minimap-Frame-Pointer"] = { file = 8026708, width = 253, height = 253, leftTexCoord = 1 / 1024, rightTexCoord = 507 / 1024, topTexCoord = 509 / 1024, bottomTexCoord = 1015 / 1024 },
}
ATLAS["UI-HUD-UnitFrame-Player-PortraitOn"] = { file = 8036209, width = 198, height = 71, leftTexCoord = 1203 / 2048, rightTexCoord = 1599 / 2048, topTexCoord = 1 / 1024, bottomTexCoord = 143 / 1024 }
C_Texture = { GetAtlasInfo = function(n) return ATLAS[n] end }
-- Blizzard's NineSliceUtil: the "Dialog" layout (the Game Menu's border) makes its nine pieces
NineSliceUtil = { ApplyLayoutByName = function(container, name)
  MOCK.layout = name
  for _, k in ipairs({ "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner", "TopEdge", "BottomEdge", "LeftEdge", "RightEdge" }) do
    container[k] = obj(k)
  end
end }
-- Forever's minimap, as far as the addon touches it
Minimap = obj("Minimap"); Minimap._w, Minimap._h = 198, 198
Minimap.ZoomIn, Minimap.ZoomOut, Minimap.ZoomHitArea = obj("ZoomIn"), obj("ZoomOut"), obj("ZoomHitArea")
Minimap.ZoomIn._shown, Minimap.ZoomOut._shown = false, false
-- Blizzard's MinimapMixin:OnLeave: hides the zoom buttons
Minimap.OnLeave = function(self) self.ZoomIn:Hide(); self.ZoomOut:Hide() end
MOCK.methods.GetParent = function(s) return s._parent end
MinimapBackdrop = obj("MinimapBackdrop")
MinimapCompassTexture = obj("MinimapCompassTexture"); MinimapCompassTextureUnderlay = obj("MinimapCompassTextureUnderlay")
MinimapCluster = obj("MinimapCluster")
MinimapCluster.MinimapContainer = obj("MinimapContainer")
MinimapCluster.ZoneTextButton = obj("ZoneTextButton"); MinimapCluster.ZoneTextButton._w, MinimapCluster.ZoneTextButton._h = 152, 23
MinimapCluster.ZoneTextButton.StateTexture = obj("StateTexture"); MinimapCluster.ZoneTextButton.AddTexture = obj("AddTexture")
-- Blizzard's MinimapZoneTextButtonMixin:OnButtonStateChanged (Camelot): the plate's art back at the atlas's size
MinimapCluster.ZoneTextButton.OnButtonStateChanged = function(self) self.StateTexture:SetWidth(152); self.AddTexture:SetWidth(152) end
MinimapZoneText = obj("MinimapZoneText")
TimeManagerClockButton = obj("TimeManagerClockButton"); TimeManagerClockButton._w = 40
MinimapCluster.Tracking = obj("Tracking"); MinimapCluster.Tracking._w = 17
MinimapCluster.Tracking.Button = obj("TrackingButton"); MinimapCluster.Tracking.Button._w = 23
MinimapCluster.IndicatorFrame = obj("IndicatorFrame")
MinimapCluster.MinimapContainer.PlayerCoords = obj("PlayerCoords")
MinimapCluster.MinimapContainer.PlayerCoords.CoordText = obj("CoordText")
MOCK.methods.SetText = function(s, t) s._text = t end
MOCK.methods.SetFormattedText = function(s, f, ...) s._text = string.format(f, ...) end
MOCK.methods.GetText = function(s) return s._text end
MOCK.methods.SetVertexColor = function() end
MOCK.methods.SetColorTexture = function() end
-- Blizzard's ResizeLayoutFrame Layout: the cluster to its parts' extents plus 20
MinimapCluster.Layout = function(self) self:SetSize(285, 300) end
-- LibDBIcon-1.0, as far as we use it
MOCK.placed = 0
local DBIcon = { radius = 5, objects = { a = {}, b = {} } }
function DBIcon:SetButtonRadius(r) self.radius = r; MOCK.placed = MOCK.placed + 2; MOCK.shapeSeen = GetMinimapShape and GetMinimapShape() end
function DBIcon:GetButtonList() return { "a", "b" } end
DBIcon.menu, DBIcon.hidden = {}, {}
function DBIcon:IsButtonInCompartment(n) return self.menu[n] or false end
function DBIcon:AddButtonToCompartment(n) self.menu[n] = true end
function DBIcon:RemoveButtonFromCompartment(n) self.menu[n] = nil end
function DBIcon:Hide(n) self.hidden[n] = true end
function DBIcon.RegisterCallback(owner, event, fn) DBIcon.cb = fn end
AddonCompartmentFrame = obj("AddonCompartmentFrame")
AddonCompartmentFrame.StateTexture, AddonCompartmentFrame.AddTexture = obj("ACState"), obj("ACAdd")
AddonCompartmentFrame.Text = obj("ACText")
GameTimeFrame = obj("GameTimeFrame")
GameTimeFrame.StateTexture = obj("CalState")
BackdropTemplateMixin = {}
MOCK.methods.SetBackdrop = function(s, b) s._backdrop = b end
MOCK.methods.SetBackdropColor = function() end
MOCK.methods.SetBackdropBorderColor = function(s, r, g, b) s._border = { r, g, b } end
MOCK.methods.SetFrameLevel = function(s, l) s._level = l end
LibStub = function(name, silent) if name == "LibDBIcon-1.0" then return DBIcon end end
unpack = unpack or table.unpack
MinimapCluster.DielFrame = obj("DielFrame")
-- Blizzard's own UpdateMinimapConfig: the round mask and frame, back at the atlas's size
MinimapCluster.UpdateMinimapConfig = function(self)
  Minimap:SetMaskTexture("ui-hud-minimap-frame-generic-mask")
  self.MinimapContainer:SetSize(253, 253)
  MinimapBackdrop:SetSize(253, 253)
  MinimapCompassTexture:SetAlpha(1)   -- (a real SetAtlas doesn't change alpha; this checks we'd survive if it did)
  self.ZoneTextButton:SetFrameLevel(10)
end
MinimapCluster.SetEditModeScale = function() end
-- Edit Mode's "header underneath": Blizzard resets the container's points
MinimapCluster.SetHeaderUnderneath = function(self, under)
  self.MinimapContainer:ClearAllPoints(); self.MinimapContainer:SetPoint("TOP", self, "TOP", 10, -30)
  self.ZoneTextButton:ClearAllPoints(); self.ZoneTextButton:SetPoint("TOP", self, "TOP", 10, 0)
  AddonCompartmentFrame:ClearAllPoints(); AddonCompartmentFrame:SetPoint("TOP", GameTimeFrame, "BOTTOM", 0, 1)
end
function MOCK.Fire(e, ...) for _, f in ipairs(events[e] or {}) do if f._scripts.OnEvent then f._scripts.OnEvent(f, e, ...) end end end
MOCK.obj, MOCK.DBIcon, MOCK.ATLAS = obj, DBIcon, ATLAS
