-- Siobi Minimap's offline tests: lua5.1 tests/run.lua (from the addon's folder). The addon's files,
-- in the toc's order, on a stand-in for the game; then the checks. What the real client draws is
-- checked in game (/smm probe), never claimed from these.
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

local ns = {}
for line in io.lines("SiobiMinimap.toc") do
  line = line:gsub("%s+$", "")
  if line:match("%.lua$") and not line:match("^#") then assert(loadfile((line:gsub("\\", "/"))))("SiobiMinimap", ns) end
end

local passed, failed = 0, 0
local function test(name, fn)
  local ok, err = pcall(fn)
  if ok then passed = passed + 1; io.write("ok    " .. name .. "\n")
  else failed = failed + 1; io.write("FAIL  " .. name .. "\n      " .. tostring(err) .. "\n") end
end
local function near(a, b, eps) return math.abs(a - b) < (eps or 1e-6) end

MOCK.Fire("ADDON_LOADED", "SiobiMinimap")
MOCK.Fire("PLAYER_LOGIN")
local MASK = "Interface\\Buttons\\WHITE8X8"
local F = function() return SiobiMinimapFrame end

test("login: the real Minimap gets a square mask and its size; Forever's round frame is hidden", function()
  assert(Minimap._mask == MASK, tostring(Minimap._mask))
  assert(Minimap._w == 259 and Minimap._h == 259)
  assert(MinimapCluster.MinimapContainer._w == 265, "the container fits the frame: " .. MinimapCluster.MinimapContainer._w)
  assert(MinimapCompassTexture._alpha == 0 and MinimapCompassTextureUnderlay._alpha == 0)
  assert(GetMinimapShape() == "SQUARE")
  assert(next(ns.errors) == nil, "no errors caught")
end)

test("Blizzard's UpdateMinimapConfig (load, rotate) puts the round mask back: ours goes back on after it", function()
  MinimapCluster:UpdateMinimapConfig()
  assert(Minimap._mask == MASK and MinimapCompassTexture._alpha == 0)
  assert(MinimapCluster.MinimapContainer._w == 265 and MinimapBackdrop._w == 265)
  assert(MinimapCluster.ZoneTextButton._level == 11, "the header back over the frame: " .. tostring(MinimapCluster.ZoneTextButton._level))
end)

test("the frame: the player frame's own border (its pieces, live), its band on the frame's edge, the map under it", function()
  local f = F()
  local P = ns.Border.border.pieces
  assert(ns.Border.kind == "unitframe" and P.TL._tex == 8036209, "drawn from the game's file")
  -- the top right corner: x 380..392, y 21..33 of the 396 x 142 art; the top left the same, mirrored
  local L, R = 1203 / 2048, 1599 / 2048
  local c = P.TR._coords
  assert(near(c[1], L + (R - L) * 380 / 396) and near(c[2], L + (R - L) * 392 / 396))
  local m = P.TL._coords
  assert(near(m[1], c[2]) and near(m[2], c[1]), "mirrored")
  assert(P.TL._w == 6 and P.T._h == 6 and P.L._w == 6)
  -- the band 3.5; the map 3 under it: 259 (still 265 across)
  assert(ns.LINE == 3.5 and ns.INSET == 3 and ns.MAP == 259 and Minimap._w == 259)
  assert(f._points[1][4] == -3 and f._points[1][5] == 3)
  assert(ns.Border.bg._level == 1, "the background below the map")
end)

test("the header's buttons sit inside the frame at its top left, clear of the border, over the map", function()
  local z = MinimapCluster.ZoneTextButton
  local p = z._points[1]
  -- the tracking button (17, its button 23) hangs 3 off the plate's left: its left edge 10 in
  assert(MinimapCluster.Tracking._points[1][1] == "RIGHT" and MinimapCluster.Tracking._points[1][4] == -3)
  assert(GameTimeFrame._points[1][1] == "TOPLEFT" and GameTimeFrame._points[1][4] == -4 + 3, "the calendar 3 further from the plate")
  assert(AddonCompartmentFrame.Text._points[1][4] == 0.3 and AddonCompartmentFrame.Text._points[1][5] == 0.5, "14 on its box")
  assert(p[1] == "TOPLEFT" and p[2] == F() and p[4] == 3.5 + 4 + 8.5 + 11.5 + 3 and p[5] == -7.5, p[4] .. " " .. p[5])
  assert(#z._points == 1)
  local a = AddonCompartmentFrame._points
  -- its art's box touching the calendar's art (which ends 0.5 inside it): its middle 9.25 - 0.5 right of it, 0.6 down
  assert(#a == 1 and a[1][1] == "CENTER" and a[1][2] == GameTimeFrame.StateTexture and a[1][3] == "RIGHT"
    and near(a[1][4], -0.5 + 37 / 46 * 23 / 2) and near(a[1][5], -0.6), "the add-on button, right of the calendar's art")
  assert(AddonCompartmentFrame.StateTexture._points[1][1] == "CENTER", "its art centred in it")
  assert(GameTimeFrame._level == 11 and AddonCompartmentFrame._level == 11 and MinimapCluster.Tracking._level == 11)
  -- the plate keeps its 152 (the sun has room); the row ends at 219.75 (the add-on button's right)
  assert(ns.Square.plate == 152 and z._w == 152, tostring(ns.Square.plate))
  assert(near(ns.Square.rowEnd, 27.5 + 6 + 152 - 4 + 23 + (-0.5 + 37 / 46 * 23 / 2 + 23 / 2)), tostring(ns.Square.rowEnd))
  MinimapCluster:SetHeaderUnderneath(true)   -- Blizzard re-places them; ours again
  assert(#z._points == 1 and z._points[1][1] == "TOPLEFT" and AddonCompartmentFrame._points[1][2] == GameTimeFrame.StateTexture)
  MinimapCluster:SetHeaderUnderneath(false)
end)

test("the day / night badge: in line with the header's row, right of the add-on button, never touching the border, after Edit Mode rescales too", function()
  local d = MinimapCluster.DielFrame
  d._w = 42
  MinimapCluster:SetEditModeScale(1)
  -- the room: the row's end (224.75) to the border (265 - 3.5) = 41.75; the sun 26, its frame 2.5 in
  -- from the border (its art about 2 more: 4.5, like the tracking button's on the left)
  assert(ns.Square.dielSize == 26, tostring(ns.Square.dielSize))
  local k = 26 / 42
  assert(near(d._scale, k))
  local p = d._points[1]
  assert(#d._points == 1 and p[1] == "CENTER" and p[2] == F() and p[3] == "TOPLEFT")
  assert(near(p[4] * k, 246) and near(p[5] * k, -19), (p[4] * k) .. " " .. (p[5] * k))
  -- clear of the border: top 19 - 13 = 6 (border to 3.5), right 246 + 13 = 259 (border from 261.5)
  assert(19 - 13 > 3.5 and 246 + 13 == 265 - 3.5 - 2.5 and 246 - 13 - 224.75 > 6)
  d._scale = 2; MinimapCluster:SetEditModeScale(0.5)   -- Forever re-scales it: ours goes back on
  assert(near(d._scale, k))
  MinimapCluster:SetEditModeScale(1)
end)

test("Edit Mode's box is exactly the frame (no header row above it now), after Blizzard's Layout and at any Edit Mode size", function()
  local c = MinimapCluster.MinimapContainer
  local p = c._points[1]
  assert(#c._points == 1 and p[1] == "TOP" and p[2] == MinimapCluster and p[4] == 0 and p[5] == 0)
  assert(MinimapCluster._w == 265 and MinimapCluster._h == 265, MinimapCluster._w .. " x " .. MinimapCluster._h)
  MinimapCluster:Layout()
  assert(MinimapCluster._w == 265 and MinimapCluster._h == 265, "ours again after Blizzard's Layout")
  c._scale = 0.8; MinimapCluster:SetEditModeScale(0.8)
  assert(near(MinimapCluster._w, 212) and near(MinimapCluster._h, 212), "Edit Mode's size setting: " .. MinimapCluster._w)
  c._scale = 1; MinimapCluster:SetEditModeScale(1)
end)

test("coordinates: inside the frame at the map's bottom middle, clear of the border, in a bordered box only while there's text", function()
  local pc = MinimapCluster.MinimapContainer.PlayerCoords
  local p = pc._points[1]
  assert(p[1] == "BOTTOM" and p[2] == Minimap and p[4] == 0 and p[5] == 9.5, tostring(p[5]))
  local back = ns.Square.coordsBack
  assert(back._backdrop.edgeFile == "Interface\\Tooltips\\UI-Tooltip-Border" and back._backdrop.edgeSize == 12, "Hereabouts' border")
  assert(back._border[1] == 0.86 and back._border[3] == 0.36, "bronze")
  pc.CoordText:SetFormattedText("%.1f, %.1f", 50.6, 27.2)
  assert(back._shown, "box with text")
  pc.CoordText:SetText("")
  assert(not back._shown, "no box without")
end)

test("zoom buttons: inside the frame in its bottom right corner (+ over -), clear of the border, shown all the time", function()
  local p = Minimap.ZoomIn._points[1]
  local edge = 129.5 - 0.5 - 4                       -- the map's half, less what's under the border, less 4
  assert(p[1] == "CENTER" and p[2] == Minimap and p[4] == edge - 8.5, tostring(p[4]))
  local o = Minimap.ZoomOut._points[1]
  assert(o[4] == edge - 8.5 and o[5] == -edge + 4.5, "- in the corner: " .. tostring(o[5]))
  assert(p[5] == -edge + 4.5 + 4.5 + 2 + 8.5, "+ just above it: " .. tostring(p[5]))
  assert(Minimap.ZoomIn._level == 10, "over the frame (7)")
  assert(Minimap.ZoomIn._shown and Minimap.ZoomOut._shown, "shown")
  Minimap.ZoomIn:Hide(); Minimap.ZoomOut:Hide()
  Minimap:OnLeave()                       -- Blizzard hides them when the mouse leaves the map
  assert(Minimap.ZoomIn._shown and Minimap.ZoomOut._shown, "shown again after Blizzard's OnLeave")
end)

test("clicks in the map's corners ping; inside the circle Blizzard's own click does it (we don't double it)", function()
  MOCK.pings = {}
  MOCK.cursor = { 500 + 120, 500 + 120 }   -- a corner: outside the circle, inside the square
  Minimap._scripts.OnMouseUp(Minimap, "LeftButton")
  assert(#MOCK.pings == 1 and MOCK.pings[1][1] == 120)
  MOCK.cursor = { 500 + 20, 500 + 20 }
  Minimap._scripts.OnMouseUp(Minimap, "LeftButton")
  assert(#MOCK.pings == 1, "inside: left to Blizzard")
end)

test("the indoor map's own round mask gets ours when it loads", function()
  HybridMinimap = obj("HybridMinimap"); HybridMinimap.CircleMask = obj()
  MOCK.Fire("ADDON_LOADED", "Blizzard_HybridMinimap")
  assert(HybridMinimap.CircleMask._tex == MASK and ns.Square.hybrid)
end)

test("/smm probe reports without an error; rect and square switch the map's height", function()
  PRINTS = {}
  SlashCmdList.SIOBIMINIMAP("probe")
  local text = table.concat(PRINTS, "\n")
  assert(text:find("SQUARE", 1, true) and text:find("Edit Mode box (the cluster): 265 x 265", 1, true), text)
  assert(text:find("header inside top left: true", 1, true), text)
  SlashCmdList.SIOBIMINIMAP("probe rect"); assert(Minimap._h == 170)
  SlashCmdList.SIOBIMINIMAP("probe square"); assert(Minimap._h == 259)
  assert(next(ns.errors) == nil, "no errors caught")
end)

test("minimap buttons (LibDBIcon): placed again by LibDBIcon itself once the shape is SQUARE", function()
  assert(MOCK.placed >= 2 and MOCK.shapeSeen == "SQUARE" and DBIcon.radius == 5, "radius kept")
  assert(ns.Square.buttons == "2 placed again", tostring(ns.Square.buttons))
end)

test("addons' minimap buttons go in Blizzard's add-on button by default; /smm buttons map takes ours back out", function()
  assert(DBIcon.menu.a and DBIcon.menu.b and DBIcon.hidden.a and DBIcon.hidden.b)
  assert(ns.Square.housed == "2 in the add-on button" and SiobiMinimapDB.housed.a)
  assert(DBIcon.cb, "listens for buttons made later")
  SlashCmdList.SIOBIMINIMAP("buttons map"); ns.Square.HouseButtons()
  assert(not DBIcon.menu.a and not SiobiMinimapDB.housed.a and ns.Square.housed == "on the map")
  SlashCmdList.SIOBIMINIMAP("buttons menu"); ns.Square.HouseButtons()
  assert(DBIcon.menu.a)
end)

test("for Hereabouts: SiobiMinimap (API 3+): the frame, the border's size, a border like ours, joined below four corners and flush", function()
  assert(SiobiMinimap and SiobiMinimap.API >= 3 and SiobiMinimap.GetFrame() == F())
  local b = SiobiMinimap.GetBorder()
  assert(b.kind == "unitframe" and b.line == 3.5 and b.inset == 3 and b.size == 6)
  -- a border like ours on another frame, its top open (a list joined below the minimap)
  local other = obj("Other")
  local ob = SiobiMinimap.NewBorder(other)
  ob:Layout(true, false)
  assert(ob.kind == "unitframe" and not ob.pieces.TL._shown and not ob.pieces.T._shown and ob.pieces.BL._shown)
  assert(ob.pieces.L._points[1][3] == 0, "its left side runs to its top")
  -- ours joined below: our bottom corners and line go, the sides run down, no fill under the map
  local P = ns.Border.border.pieces
  SiobiMinimap.SetJoinedBelow(true)
  assert(not P.BL._shown and not P.BR._shown and not P.B._shown and P.TL._shown and not ns.Border.bg._shown)
  assert(P.L._points[2][1] == "BOTTOMLEFT" and P.L._points[2][3] == 0, "the left side runs to the bottom")
  SiobiMinimap.SetJoinedBelow(false)
  assert(P.BL._shown and P.B._shown and ns.Border.bg._shown and P.L._points[2][3] == 6)
end)

test("off: saved for the next /reload", function()
  SlashCmdList.SIOBIMINIMAP("off"); assert(SiobiMinimapDB.enabled == false)
  SlashCmdList.SIOBIMINIMAP("on"); assert(SiobiMinimapDB.enabled == true)
end)

test("quest area rings at a round edge: size 0 and hidden (quest, task, archaeology); outline and fill untouched", function()
  local set = {}
  for _, k in ipairs({ "Quest", "Task", "Arch" }) do
    for _, part in ipairs({ "RingScalar", "RingAlpha", "InsideAlpha", "OutsideAlpha" }) do
      local name = "Set" .. k .. "Blob" .. part
      rawset(Minimap, name, function(_, v) set[name] = v end)
    end
  end
  ns.Square.Apply()
  for _, k in ipairs({ "Quest", "Task", "Arch" }) do
    assert(set["Set" .. k .. "BlobRingScalar"] == 0 and set["Set" .. k .. "BlobRingAlpha"] == 0, k)
    assert(set["Set" .. k .. "BlobInsideAlpha"] == nil and set["Set" .. k .. "BlobOutsideAlpha"] == nil, k .. ": its area untouched")
  end
  assert(ns.Square.blobRings == 3)
  for name in pairs(set) do rawset(Minimap, name, nil) end
end)

test("the group finder's eye: bottom left corner when in its default spot, left alone when moved", function()
  local b = CreateFrame("Button", "QueueStatusButton")
  local default = true
  rawset(b, "IsInDefaultPosition", function() return default end)
  rawset(b, "GetEffectiveScale", function() return 0.5 end)   -- (its own scale: the map's is 1 in the stand-in)
  ns.Square.PlaceQueue()
  local p = b._points[1]
  assert(p and p[1] == "BOTTOMLEFT" and p[2] == Minimap and p[3] == "BOTTOMLEFT", "anchored in the map's bottom left")
  local inset = (ns.LINE - ns.INSET) + ns.PAD
  assert(math.abs(p[4] - inset * 2) < 1e-9 and math.abs(p[5] - inset * 2) < 1e-9, "clear of the border, in its own scale: " .. tostring(p[4]))
  assert(ns.Square.queue == "bottom left corner")
  default = false
  b._points = {}
  ns.Square.PlaceQueue()
  assert(#b._points == 0 and ns.Square.queue:find("Edit Mode"), "moved in Edit Mode: not touched")
  _G.QueueStatusButton = nil
end)

test("the add-on button: its box as big on screen as the tracking button's (its scale from both frames, measured, and both arts)", function()
  local ac, tb = AddonCompartmentFrame, MinimapCluster.Tracking.Button
  ac._w, ac._h, tb._h = 23, 22, 23
  ac.GetEffectiveScale = function(s) return 0.85 * s._scale end   -- drawn smaller, as in game
  MinimapCluster:UpdateMinimapConfig()
  -- its box (36 of 44 rows of its art) as tall as the tracking button's (43 of 46)
  local box = function() return ac._scale * 0.85 * 22 * 36 / 44 end
  assert(near(box(), 23 * 43 / 46), tostring(ac._scale))
  local first = ac._scale
  MinimapCluster:UpdateMinimapConfig()   -- again: it doesn't grow each time
  assert(near(ac._scale, first) and near(box(), 23 * 43 / 46) and near(ns.Square.compartmentScale, first))
  -- the row ends after it at its size on screen
  assert(ns.Square.rowEnd > 27.5 + 6 + ns.Square.plate - 4 + 23 - 0.5 + 37 / 46 * 23 / 2 + 23 / 2, tostring(ns.Square.rowEnd))
  ac.GetEffectiveScale = nil; ac._w, ac._h, ac._scale, tb._h = 0, 0, 1, 0
  MinimapCluster:UpdateMinimapConfig()
end)

test("for Hereabouts (API 4): its bar names the zone: the zone's text goes, the plate holds the clock, centred; the sun 30 at the row's end", function()
  local z, Q = MinimapCluster.ZoneTextButton, ns.Square
  local d = MinimapCluster.DielFrame
  d._w = 42
  assert(SiobiMinimap.API >= 4 and Q.zoneShown and MinimapZoneText._alpha == 1)
  assert(#TimeManagerClockButton._points == 0, "Blizzard's clock left alone while we name the zone")
  -- (test 8) its own spot (a test value), kept and put back exactly
  TimeManagerClockButton:SetPoint("RIGHT", z, "RIGHT", -7, 2)
  SiobiMinimap.SetZoneShown(false)
  -- no clock font to measure here: 34
  assert(MinimapZoneText._alpha == 0 and Q.plate == 34 and z._w == 34 and z.StateTexture._w == 34)
  local c = TimeManagerClockButton._points
  assert(#c == 1 and c[1][1] == "CENTER" and c[1][2] == z and c[1][4] == 0 and c[1][5] == 0, "the clock on the plate's middle")
  -- tracking, the calendar and the add-on button keep their places on the shorter row
  assert(AddonCompartmentFrame._points[1][2] == GameTimeFrame.StateTexture and GameTimeFrame._level == 11 and MinimapCluster.Tracking._level == 11)
  assert(near(Q.rowEnd, 27.5 + 6 + 34 - 4 + 23 - 0.5 + 37 / 46 * 23 / 2 + 23 / 2), tostring(Q.rowEnd))
  -- the sun: 30, its frame 2.5 in from the border, its top clear of the band
  assert(Q.dielSize == 30, tostring(Q.dielSize))
  local k = 30 / 42
  local p = d._points[1]
  assert(near(p[4] * k, 265 - 3.5 - 2.5 - 15) and near(p[5] * k, -19), (p[4] * k) .. " " .. (p[5] * k))
  assert(19 - 15 > 3.5)
  -- a hover: Blizzard puts the art back at 152; ours after it
  z:OnButtonStateChanged()
  assert(z.StateTexture._w == 34 and z.AddTexture._w == 34)
  -- Blizzard's UpdateMinimapConfig and Edit Mode: still without the zone
  MinimapCluster:UpdateMinimapConfig()
  assert(MinimapZoneText._alpha == 0 and Q.plate == 34 and Q.dielSize == 30)
  -- the clock's text: the add-on button's font at its size on screen (its 0.9 and its scale), centred
  -- on the plate; the plate "00:00" measured in it: 26.3 across: 27 + 5 each side
  local T = obj("TimeManagerClockTicker"); TimeManagerClockTicker = T
  T:SetPoint("LEFT", TimeManagerClockButton, "LEFT", 6, -1)
  T._font = { "Fonts\\ARIALN.TTF", 14, "OUTLINE" }
  T.GetFont = function(s) return s._font[1], s._font[2], s._font[3] end
  T.SetFont = function(s, a, b, c) s._font = { a, b, c } end
  local AT = obj("ACText"); AddonCompartmentFrame.Text = AT
  AT.GetFont = function() return "Fonts\\FRIZQT__.TTF", 10, "" end
  AT.GetEffectiveScale = function() return 0.9 * 1.2 end
  T.GetEffectiveScale = function() return 1 end
  MOCK.methods.GetStringWidth = function(s) return s._text == "00:00" and s._font and 26.3 or nil end
  MOCK.methods.SetFont = function(s, a, b, c) s._font = { a, b, c } end
  MinimapCluster:UpdateMinimapConfig()
  assert(T._font[1] == "Fonts\\FRIZQT__.TTF" and near(T._font[2], 10.8), tostring(T._font[2]))
  assert(T._points[1][1] == "CENTER" and T._points[1][2] == z and T._points[1][4] == 0)
  assert(Q.plate == 37 and z._w == 37, tostring(Q.plate))
  -- back: Blizzard's font and spot
  SiobiMinimap.SetZoneShown(true)
  assert(T._font[1] == "Fonts\\ARIALN.TTF" and T._font[2] == 14 and #T._points == 1 and T._points[1][1] == "LEFT"
    and T._points[1][2] == TimeManagerClockButton and T._points[1][4] == 6 and T._points[1][5] == -1, "the ticker's own spot back")
  SiobiMinimap.SetZoneShown(false)
  MOCK.methods.GetStringWidth = nil; MOCK.methods.SetFont = nil; TimeManagerClockTicker = nil; AddonCompartmentFrame.Text = nil
  -- back: the zone, Blizzard's clock spot, the sun 26
  SiobiMinimap.SetZoneShown(true)
  c = TimeManagerClockButton._points
  assert(MinimapZoneText._alpha == 1 and Q.plate == 152 and z.StateTexture._w == 152 and Q.dielSize == 26)
  assert(#c == 1 and c[1][1] == "RIGHT" and c[1][2] == z and c[1][4] == -7 and c[1][5] == 2, "the clock's own spot back")
  assert(next(ns.errors) == nil, "no errors caught")
end)

test("/smm probe nav: no error with none of the navigation functions present; read only", function()
  PRINTS = {}
  SlashCmdList.SIOBIMINIMAP("probe nav chat")
  local all = table.concat(PRINTS, "\n")
  assert(all:find("functions: 0 of") or all:find("functions: %d+ of"), all)
  assert(all:find("Next: turn until"), "the walk step is asked for")
  SlashCmdList.SIOBIMINIMAP("probe nav")      -- the window (mock frames): no error either
  assert(next(ns.errors) == nil, "no errors caught")
end)

test("/smm probe nav: positions compared both ways, and the walk between two runs measured in each system", function()
  local V = function(x, y) return { x = x, y = y } end
  local pos = { 0.5, 0.5 }
  local calls = {}
  C_Map = {
    GetBestMapForUnit = function() return 1429 end,
    GetMapInfo = function(id) if id == 1429 then return { name = "Elwynn Forest", mapType = 3, parentMapID = 1415 } end
      if id == 1415 then return { name = "Eastern Kingdoms", mapType = 2, parentMapID = 946 } end end,
    GetPlayerMapPosition = function() return V(pos[1], pos[2]) end,
    -- a made-up linear map (the test checks the arithmetic, not the game's numbers)
    GetWorldPosFromMapPos = function(_, v) return 0, V(-9000 - v.y * 1000, 0 - v.x * 1000) end,
    GetMapPosFromWorldPos = function(c, v) return 1429, V(-v.y / 1000, (-9000 - v.x) / 1000) end,
    HasUserWaypoint = function() return false end,
    CanSetUserWaypointOnMap = function() return true end,
    SetUserWaypoint = function() calls[#calls + 1] = "SetUserWaypoint" end,
    ClearUserWaypoint = function() calls[#calls + 1] = "ClearUserWaypoint" end,
  }
  UnitPosition = function() local _, w = C_Map.GetWorldPosFromMapPos(1429, V(pos[1], pos[2])); return w.x, w.y, 0, 0 end
  GetPlayerFacing = function() return 0 end
  C_TaxiMap = { GetTaxiNodesForMap = function() return { { nodeID = 2, name = "Stormwind", isUndiscovered = false, position = V(0.4, 0.3) } } end }
  PRINTS = {}
  SlashCmdList.SIOBIMINIMAP("probe nav chat")
  local all = table.concat(PRINTS, "\n")
  assert(all:find("map: 1429 Elwynn Forest"), all)
  assert(all:find("continent map: 1415 Eastern Kingdoms"), all)
  assert(all:find("as given 0.0 yd apart"), all)
  assert(all:find("fields isUndiscovered,name,nodeID,position"), all)
  pos[2] = 0.49                               -- walked north: map y down by 0.01
  PRINTS = {}
  SlashCmdList.SIOBIMINIMAP("probe nav chat")
  all = table.concat(PRINTS, "\n")
  assert(all:find("map dx %+0.00000 dy %-0.01000"), all)
  assert(all:find("world dx %+10.0 dy %+0.0"), all)
  assert(#calls == 0, "nothing set or cleared")
  C_Map, UnitPosition, GetPlayerFacing, C_TaxiMap = nil, nil, nil, nil
  assert(next(ns.errors) == nil, "no errors caught")
end)

-- navigation (milestone 2) ------------------------------------------------------------------------
-- A made-up world (the tests check our arithmetic and logic, not the game's numbers). Axes as verified
-- on Forever (audit §B.10a): world x = north, world y = west; map x = east, map y = south.
local MAPS = {
  [1415] = { name = "Eastern Kingdoms", mapType = 2, cont = 0, top = 4000, H = 20000, left = 4000, W = 10000 },
  [1429] = { name = "Elwynn Forest", mapType = 3, parentMapID = 1415, cont = 0, top = -8500, H = 1600, left = 600, W = 2400 },
  [1454] = { name = "Orgrimmar", mapType = 3, parentMapID = 1414, cont = 1, top = 2500, H = 935, left = -4000, W = 1400 },
  [1414] = { name = "Kalimdor", mapType = 2, cont = 1, top = 10000, H = 20000, left = 4000, W = 12000 },
  [1411] = { name = "Durotar", mapType = 3, parentMapID = 1414, cont = 1, top = 1808.3, H = 3525, left = -1962.5, W = 5287.5 },
  [999] = { name = "A dungeon", mapType = 4 },
}
local function V(x, y) return { x = x, y = y } end
local function toWorld(id, x, y) local m = MAPS[id]; return m.top - y * m.H, m.left - x * m.W end
local function toMap(id, wx, wy) local m = MAPS[id]; return (m.left - wy) / m.W, (m.top - wx) / m.H end
local function inside(id, wx, wy) local x, y = toMap(id, wx, wy); return x >= 0 and x <= 1 and y >= 0 and y <= 1 end
MOCK.player = { map = 1429, x = 0.5, y = 0.5 }
local function NavMocks()
  C_Map = {
    GetMapInfo = function(id) local m = MAPS[id]; return m and { mapID = id, name = m.name, mapType = m.mapType, parentMapID = m.parentMapID } end,
    GetWorldPosFromMapPos = function(id, v) local m = MAPS[id]; if not (m and m.cont) then return nil end; return m.cont, V(toWorld(id, v.x, v.y)) end,
    GetMapPosFromWorldPos = function(cont, v, override)
      if override then local m = MAPS[override]; if m and m.cont == cont then return override, V(toMap(override, v.x, v.y)) end; return nil end
      if cont == 0 and inside(1429, v.x, v.y) then return 1429, V(toMap(1429, v.x, v.y)) end
      if cont == 0 then return 1415, V(toMap(1415, v.x, v.y)) end
      if inside(1454, v.x, v.y) or not inside(1411, v.x, v.y) then return 1454, V(toMap(1454, v.x, v.y)) end
      return 1411, V(toMap(1411, v.x, v.y))
    end,
    GetMapInfoAtPosition = function(id, x, y)
      if id ~= 1415 then return nil end
      local wx, wy = toWorld(1415, x, y)
      if inside(1429, wx, wy) then return { mapID = 1429, name = "Elwynn Forest" } end
    end,
    GetBestMapForUnit = function() return MOCK.player.map end,
    GetPlayerMapPosition = function(id) if id == MOCK.player.map then return V(MOCK.player.x, MOCK.player.y) end end,
    HasUserWaypoint = function() return MOCK.userPin ~= nil end,
    GetUserWaypoint = function() return MOCK.userPin end,
  }
  UnitPosition = function()
    local p = MOCK.player; local wx, wy = toWorld(p.map, p.x, p.y); return wx, wy, 0, MAPS[p.map].cont
  end
  C_Timer = { NewTicker = function(_, fn) MOCK.tick = fn; return { Cancel = function() MOCK.tick = nil end } end }
  time = os.time
end
NavMocks()
local N = SiobiMinimap.Navigation

test("navigation: defaults filled key by key (yours kept), per-character table, API 5 with API 4 unchanged", function()
  assert(SiobiMinimap.API == 5 and N, "API 5 and the Navigation table")
  for _, k in ipairs({ "GetFrame", "GetBorder", "NewBorder", "SetJoinedBelow", "SetZoneShown", "Border" }) do assert(SiobiMinimap[k], k) end
  for _, k in ipairs({ "SetWaypoint", "SetDestination", "ClearWaypoint", "GetActiveWaypoint", "GetRoute", "Start", "Stop", "IsNavigating",
    "RegisterCallback", "UnregisterCallback", "ListSaved", "Save", "RemoveSaved", "Activate", "ConfirmBoarded", "ConfirmArrived",
    "MissedTransport", "GetCoverage", "SetWaypointFromQuest", "GetStatus" }) do assert(type(N[k]) == "function", k) end
  assert(N.CONF.DIRECTION_ONLY == "DIRECTION_ONLY" and N.CONF.VERIFIED and N.CONF.APPROXIMATE)
  assert(SiobiMinimapDB.nav.clickModifier == "ALT" and SiobiMinimapDB.nav.mirrorNative == false and SiobiMinimapDB.nav.notify.arrive == true)
  assert(SiobiMinimapDB.enabled == true and SiobiMinimapDB.buttonsInMenu ~= nil, "top-level keys untouched")
  assert(type(SiobiMinimapCharDB.nav) == "table")
  local t = { a = 1, sub = { b = false } }
  ns.Fill(t, { a = 2, c = 3, sub = { b = true, d = 4 } })
  assert(t.a == 1 and t.c == 3 and t.sub.b == false and t.sub.d == 4, "never overwrites")
  local route, why = N.GetRoute()
  assert(route == nil and why == "no waypoint")
  assert(N.SetWaypointFromQuest(123) == nil)
end)

test("ns.Off removes a handler", function()
  local n = 0
  local fn = function() n = n + 1 end
  ns.On("SIOBI_TEST_EVENT", fn)
  MOCK.Fire("SIOBI_TEST_EVENT"); ns.Off("SIOBI_TEST_EVENT", fn); MOCK.Fire("SIOBI_TEST_EVENT")
  assert(n == 1)
end)

test("coordinates: map <-> world both ways; bearing and compass; minimap offsets fixed and rotating", function()
  local C = ns.Coords
  local cont, wx, wy = C.MapToWorld(1429, 0.25, 0.75)
  assert(cont == 0 and near(wx, -8500 - 1200) and near(wy, 600 - 600))
  local x, y = C.WorldToMap(cont, wx, wy, 1429)
  assert(near(x, 0.25) and near(y, 0.75))
  assert(C.WorldToMap(1, wx, wy, 1429) == nil, "another continent's map: nothing")
  assert(C.MapToWorld(999, 0.5, 0.5) == nil, "no world position")
  -- bearings: north is +x, east is -y
  assert(near(C.Bearing(0, 0, 10, 0), 0) and near(C.Bearing(0, 0, 0, -10), 90) and near(C.Bearing(0, 0, -10, 0), 180) and near(C.Bearing(0, 0, 0, 10), 270))
  assert(C.Compass(0) == "north" and C.Compass(225) == "southwest" and C.Compass(350) == "north" and C.Compass(100) == "east")
  -- the walk measured in game: 75.6 yd east and 6.5 north while facing 4.80 rad -> 4.9 deg north of east
  assert(near(C.Bearing(0, 0, 6.5, -75.6), 85.1, 0.1))
  GetPlayerFacing = function() return 4.7985 end
  assert(near(C.FacingBearing(), 85.07, 0.1), "the facing the game gave matches the walk")
  GetPlayerFacing = nil
  -- the minimap: a point 10 yd north is straight up when fixed; facing west (pi/2), north is to the right
  local r, u = C.ToMinimap(0, 0, 10, 0, nil, 1)
  assert(near(r, 0) and near(u, 10))
  r, u = C.ToMinimap(0, 0, 10, 0, math.pi / 2, 1)
  assert(near(r, 10) and near(u, 0))
  r, u = C.ToMinimap(0, 0, 0, 10, math.pi / 2, 2)     -- 10 yd west, facing west: straight up, scaled
  assert(near(r, 0) and near(u, 20))
end)

test("waypoints: set (named for the zone under it), replaced, errors explained; active per character, saved account-wide", function()
  local changed = {}
  N.RegisterCallback("WAYPOINT_CHANGED", function(_, wp) changed[#changed + 1] = wp or false end, "test")
  -- on the continent's map, a point inside Elwynn: named for Elwynn with Elwynn's coordinates
  local cx, cy = toMap(1415, toWorld(1429, 0.421, 0.653))
  assert(N.SetWaypoint(1415, cx, cy))
  local a = N.GetActiveWaypoint()
  assert(a.name == "Elwynn Forest 42.1, 65.3" and a.zone == 1429 and a.continent == 0, a.name)
  assert(SiobiMinimapCharDB.nav.active and SiobiMinimapCharDB.nav.active.name == a.name, "kept per character")
  a.name = "changed"; assert(N.GetActiveWaypoint().name ~= "changed", "callers get copies")
  assert(#changed == 1 and changed[1].name == "Elwynn Forest 42.1, 65.3")
  -- a new one replaces it
  N.SetWaypoint(1429, 0.1, 0.2, { name = "Goldshire", note = "inn" })
  assert(N.GetActiveWaypoint().name == "Goldshire" and #changed == 2)
  local _, err = N.SetWaypoint(999, 0.5, 0.5); assert(err and err:find("no position in the world"))
  _, err = N.SetWaypoint(1429, 1.5, 0.5); assert(err and err:find("0 to 1"))
  -- save, list, find, activate, remove
  local id = N.Save(nil, "Goldshire inn")
  assert(SiobiMinimapDB.nav.saved[id].name == "Goldshire inn" and SiobiMinimapDB.nav.saved[id].note == "inn")
  N.SetWaypoint(1429, 0.8, 0.8, { name = "Abbey", save = true })
  local list = N.ListSaved()
  assert(#list == 2 and list[1].name == "Abbey" and list[2].name == "Goldshire inn")
  assert(N.Activate("gold") == id and N.GetActiveWaypoint().name == "Goldshire inn", "a unique prefix finds it")
  assert(N.RemoveSaved(id) and #N.ListSaved() == 1)
  N.UnregisterCallback("WAYPOINT_CHANGED", "test")
  N.ClearWaypoint()
  assert(#changed == 4 and N.GetActiveWaypoint() == nil and SiobiMinimapCharDB.nav.active == nil)
end)

test("another character: its own active waypoint, the same saved list", function()
  N.SetWaypoint(1429, 0.3, 0.3, { name = "Mine" })
  local mine = SiobiMinimapCharDB
  SiobiMinimapCharDB = nil
  MOCK.Fire("ADDON_LOADED", "SiobiMinimap")
  assert(N.GetActiveWaypoint() == nil and #N.ListSaved() == 1 and N.ListSaved()[1].name == "Abbey")
  SiobiMinimapCharDB = mine
  MOCK.Fire("ADDON_LOADED", "SiobiMinimap")
  assert(N.GetActiveWaypoint().name == "Mine", "back on the first character")
  N.ClearWaypoint()
end)

test("guidance: direction only (never a route) outside ground data, distance and heading; arrival within 10 yd clears it", function()
  local ewd = ns.Ground.regions.EWD
  ns.Ground.regions.EWD = nil          -- no ground data here
  MOCK.player = { map = 1429, x = 0.5, y = 0.5 }
  local got = {}
  N.RegisterCallback("STATUS", function(_, s) got.status = s end, "test")
  N.RegisterCallback("ARRIVED", function(_, wp) got.arrived = wp end, "test")
  -- 100 yd south-west of the player
  local px, py = toWorld(1429, 0.5, 0.5)
  local tx, ty = toMap(1429, px - 70.7107, py + 70.7107)
  N.SetWaypoint(1429, tx, ty, { name = "Stone" })
  assert(N.IsNavigating() and MOCK.tick, "a ticker while navigating")
  local s = got.status
  assert(s and s.conf == "DIRECTION_ONLY" and near(s.distance, 100, 0.01) and s.compass == "southwest", tostring(s and s.compass))
  local lines = table.concat(ns.Nav.StatusLines(), "\n")
  assert(lines:find("Destination: Stone") and lines:find("100 yd in a straight line") and lines:find("Next guidance: Head southwest")
    and lines:find("Direction only — Outside the validated region"), lines)
  assert(not lines:find("[Rr]oute:%s*[Aa]pprox") and not lines:find("[Vv]erified"), "never claims a route")
  N.Stop(); assert(not N.IsNavigating() and MOCK.tick == nil and N.GetActiveWaypoint(), "stop keeps the waypoint")
  N.Start(); assert(MOCK.tick)
  -- another continent: no distance, said so
  MOCK.player = { map = 1454, x = 0.5, y = 0.5 }
  MOCK.tick()
  assert(N.GetStatus().otherContinent and not N.GetStatus().distance)
  local oc = table.concat(ns.Nav.StatusLines(), "\n")
  assert(oc:find("you're in Kalimdor, the destination is in Eastern Kingdoms") and oc:find("Direction only — On another continent"), oc)
  local _, why = N.GetRoute(); assert(why:find("flights and boats aren't routed yet"), why)
  -- walk to within 10 yd
  local ax, ay = toMap(1429, px - 70.7107 + 5, py + 70.7107)
  MOCK.player = { map = 1429, x = ax, y = ay }
  PRINTS = {}
  MOCK.tick()
  assert(got.arrived and got.arrived.name == "Stone" and N.GetActiveWaypoint() == nil and MOCK.tick == nil)
  assert(table.concat(PRINTS, "\n"):find("arrived: Stone"))
  N.UnregisterCallback("STATUS", "test"); N.UnregisterCallback("ARRIVED", "test")
  ns.Ground.regions.EWD = ewd
end)

test("SetDestination (for Hereabouts): the nearest point on your continent", function()
  MOCK.player = { map = 1429, x = 0.5, y = 0.5 }
  N.SetDestination({ name = "Kobolds", source = "Hereabouts", questID = 60, points = {
    { map = 1454, x = 0.5, y = 0.5 }, { map = 1429, x = 0.9, y = 0.9 }, { map = 1429, x = 0.55, y = 0.5 } } })
  local a = N.GetActiveWaypoint()
  assert(a.name == "Kobolds" and near(a.x, 0.55) and a.source == "Hereabouts" and a.sourceRef == 60)
  N.SetDestination({ name = "Far", points = { { 1454, 0.2, 0.2 } } })
  assert(N.GetActiveWaypoint().map == 1454, "only another continent's point: used")
  assert(N.SetDestination({ points = { { 999, 0.5, 0.5 } } }) == nil)
  N.ClearWaypoint()
end)

test("world map: Alt+click sets a waypoint and shows the pin; plain, Ctrl, Shift and right clicks are left alone; in combat the pin waits", function()
  MOCK.mods = { alt = false, ctrl = false, shift = false }
  IsAltKeyDown = function() return MOCK.mods.alt end
  IsControlKeyDown = function() return MOCK.mods.ctrl end
  IsShiftKeyDown = function() return MOCK.mods.shift end
  InCombatLockdown = function() return MOCK.combat end
  CreateFromMixins = function(...) local o = {}; for i = 1, select("#", ...) do for k, v in pairs((select(i, ...))) do o[k] = v end end; return o end
  MapCanvasPinMixin = {}
  MapCanvasDataProviderMixin = { OnAdded = function(self, m) self.owningMap = m end, OnRemoved = function(self) self.owningMap = nil end,
    GetMap = function(self) return self.owningMap end }
  local pins = {}
  WorldMapFrame = { mapID = 1429, shown = true, handlers = {} }
  function WorldMapFrame:AddDataProvider(p) p:OnAdded(self) end
  function WorldMapFrame:AddCanvasClickHandler(fn, prio) self.handlers[#self.handlers + 1] = { fn = fn, prio = prio } end
  function WorldMapFrame:GetMapID() return self.mapID end
  function WorldMapFrame:IsShown() return self.shown end
  function WorldMapFrame:AcquirePin(t, wp, x, y) pins[#pins + 1] = { t = t, name = wp.name, x = x, y = y } end
  function WorldMapFrame:RemoveAllPinsByTemplate() for i = #pins, 1, -1 do pins[i] = nil end end
  function WorldMapFrame:GetCanvas() return { GetWidth = function() return 1000 end, GetHeight = function() return 700 end, GetEffectiveScale = function() return 1 end } end
  function WorldMapFrame:GetCanvasScale() return 1 end
  C_TaxiMap = { GetTaxiNodesForMap = function() return { { nodeID = 2, name = "Stormwind, Elwynn", position = V(0.3, 0.4) } } end }
  ns.MapPins.Add()
  local h = WorldMapFrame.handlers[1]
  assert(h and h.prio < 90, "after Blizzard's Ctrl+click (90)")
  assert(h.fn(WorldMapFrame, "LeftButton", 0.6, 0.6) == false and N.GetActiveWaypoint() == nil, "plain click: the map's")
  MOCK.mods.ctrl = true
  assert(h.fn(WorldMapFrame, "LeftButton", 0.6, 0.6) == false, "Ctrl+click: Blizzard's pin")
  MOCK.mods = { alt = true, ctrl = true, shift = false }
  assert(h.fn(WorldMapFrame, "LeftButton", 0.6, 0.6) == false, "Ctrl+Alt: not ours")
  MOCK.mods = { alt = true, ctrl = false, shift = false }
  assert(h.fn(WorldMapFrame, "RightButton", 0.6, 0.6) == false, "right click: zoom out, as before")
  assert(h.fn(WorldMapFrame, "LeftButton", 0.6, 0.6) == true)
  assert(N.GetActiveWaypoint().name == "Elwynn Forest 60.0, 60.0" and #pins == 1 and near(pins[1].x, 0.6), tostring(#pins))
  -- on a flight master's icon (within 12 units on screen): named for it, placed on it
  h.fn(WorldMapFrame, "LeftButton", 0.305, 0.405)
  assert(N.GetActiveWaypoint().name == "Flight master: Stormwind, Elwynn" and near(N.GetActiveWaypoint().x, 0.3) and #pins == 1)
  -- the continent's map shows it too (converted through the world position)
  WorldMapFrame.mapID = 1415; ns.MapPins.provider:RefreshAllData()
  local ex, ey = toMap(1415, toWorld(1429, 0.3, 0.4))
  assert(#pins == 1 and near(pins[1].x, ex) and near(pins[1].y, ey))
  -- another continent's map: no pin
  WorldMapFrame.mapID = 1454; ns.MapPins.provider:RefreshAllData(); assert(#pins == 0)
  WorldMapFrame.mapID = 1429; ns.MapPins.provider:RefreshAllData()
  -- in combat: data changes, pins wait for the end of combat
  MOCK.combat = true
  h.fn(WorldMapFrame, "LeftButton", 0.7, 0.7)
  assert(near(N.GetActiveWaypoint().x, 0.7) and near(pins[1].x, 0.3), "no pin work in combat")
  MOCK.combat = false
  MOCK.Fire("PLAYER_REGEN_ENABLED")
  assert(#pins == 1 and near(pins[1].x, 0.7))
  N.ClearWaypoint(); assert(#pins == 0)
  MOCK.mods = { alt = false, ctrl = false, shift = false }
  C_TaxiMap = nil
end)

test("/smm nav: set, here, save, list, go, note, remove, clear, stop, start; names keep their case", function()
  MOCK.player = { map = 1429, x = 0.5, y = 0.5 }
  PRINTS = {}
  SlashCmdList.SIOBIMINIMAP("nav set 42.1 65.3 Goldshire Inn")
  local a = N.GetActiveWaypoint()
  assert(a.name == "Goldshire Inn" and near(a.x, 0.421) and near(a.y, 0.653))
  SlashCmdList.SIOBIMINIMAP("nav save")
  SlashCmdList.SIOBIMINIMAP("nav note Ask for Innkeeper Farley")
  SlashCmdList.SIOBIMINIMAP("nav here Here I stand")
  assert(N.GetActiveWaypoint().name == "Here I stand" and near(N.GetActiveWaypoint().x, 0.5))
  SlashCmdList.SIOBIMINIMAP("nav go goldshire inn")
  assert(N.GetActiveWaypoint().name == "Goldshire Inn" and N.GetActiveWaypoint().note == "Ask for Innkeeper Farley")
  PRINTS = {}; SlashCmdList.SIOBIMINIMAP("nav list")
  assert(table.concat(PRINTS, "\n"):find("Goldshire Inn %(Elwynn Forest 42.1, 65.3%): Ask for Innkeeper Farley"), table.concat(PRINTS, "\n"))
  PRINTS = {}; SlashCmdList.SIOBIMINIMAP("nav")
  assert(table.concat(PRINTS, "\n"):find("Ground route: "))
  PRINTS = {}; SlashCmdList.SIOBIMINIMAP("nav route"); SlashCmdList.SIOBIMINIMAP("nav coverage")
  assert(table.concat(PRINTS, "\n"):find("route: APPROXIMATE") and table.concat(PRINTS, "\n"):find("ground routes %(EWD"), table.concat(PRINTS, "\n"))
  SlashCmdList.SIOBIMINIMAP("nav stop"); assert(not N.IsNavigating())
  SlashCmdList.SIOBIMINIMAP("nav start"); assert(N.IsNavigating())
  MOCK.userPin = { uiMapID = 1429, position = V(0.2, 0.3) }
  PRINTS = {}; SlashCmdList.SIOBIMINIMAP("nav pin"); assert(near(N.GetActiveWaypoint().x, 0.2) and N.GetActiveWaypoint().source == "blizzard", table.concat(PRINTS, "|"))
  SlashCmdList.SIOBIMINIMAP("nav remove Goldshire Inn")
  SlashCmdList.SIOBIMINIMAP("nav clear")
  assert(N.GetActiveWaypoint() == nil and #N.ListSaved() == 1)
  PRINTS = {}; SlashCmdList.SIOBIMINIMAP("nav debug"); SlashCmdList.SIOBIMINIMAP("nav help")
  assert(next(ns.errors) == nil, "no errors caught")
end)

-- ground routing (milestone 3) -------------------------------------------------------------------
local G, RE = ns.Ground, ns.Route
local ALPHA = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+/"
local function run(v, n) local a = function(i) return ALPHA:sub(i + 1, i + 1) end return a(v) .. a(math.floor(n / 64)) .. a(n % 64) end
local function codes(W) local t = {} for _, w in ipairs(W) do t[#t + 1] = w.code end return table.concat(t, ",") end

test("ground: the grid decodes; every obstacle on a line is named; blocked cells are caught", function()
  local CL = G.CLASS
  local mid = run(CL.WALK + 16, 2) .. run(CL.SWIM + 16, 1) .. run(CL.WALK + 16, 1) .. run(CL.BIG + 16, 1)
    .. run(CL.STEEP + 16, 2) .. run(CL.STEEP + 32, 2) .. run(CL.WALK + 32, 1)
  local R = { region = "T", cont = 99, cell = 10, x0 = 0, y0 = 0, rows = 3, cols = 10, zones = { 1, 2 },
    grid = { run(CL.WALK + 16, 10), mid, run(CL.B_STRUCT + 16, 10) }, nodes = {}, edges = {} }
  G.AddRegion(R)
  assert(G.Cell(R, 2, 3) == CL.SWIM and select(2, G.Cell(R, 2, 3)) == 1 and select(2, G.Cell(R, 2, 9)) == 2)
  assert(G.Cell(R, 9, 9) == CL.OUT, "outside the grid")
  local W, blocked = G.Warnings(R, { -15, -5, -15, -95 })
  assert(codes(W) == "CROSSING_UNVERIFIED,STRUCTURE_AT_CROSSING,LARGE_STRUCTURE,STEEP,ZONE_TRANSITION_UNVERIFIED" and not blocked, codes(W))
  local _, b2 = G.Warnings(R, { -5, -5, -25, -5 }); assert(b2, "into the structure row: blocked")
  -- a point in the structure: snapped to walkable ground nearby, with why
  local at = G.Locate(99, -25, -45)
  assert(at.walkable and at.snapped and at.reason == "INSIDE_STRUCTURE" and at.r == 2, tostring(at.reason))
  assert(G.Locate(99, 500, 500).reason == "OUTSIDE_VALIDATED_REGION")
  G.regions.T = nil
end)

local P = {}
for _, p in ipairs(ns.NavData.places) do P[p.name] = P[p.name] or p end
for _, p in ipairs(ns.NavData.flightmasters) do P[p.name] = P[p.name] or p end
local function plan(a, b) return RE.Plan(0, P[a].wx, P[a].wy, P[b].wx, P[b].wy) end
-- a named place's node on the ground data (on walkable ground, unlike some places' own points)
local function node(name) for _, n in ipairs(ns.NavData.ground.EWD.nodes) do if n.name == name then return n end end end

test("routes (Elwynn, Westfall, Duskwood data): approximate at best, obstacles named, never failing", function()
  ns.WorldData.Load()
  local A, B = node("Goldshire"), node("Sentinel Hill")
  local p = RE.Plan(0, A.x, A.y, B.x, B.y)
  assert(p.conf == "APPROXIMATE" and p.points and #p.points >= 4, tostring(p.conf) .. " " .. tostring(p.reason))
  assert(near(p.points[1], A.x) and near(p.points[2], A.y) and near(p.points[#p.points - 1], B.x) and near(p.points[#p.points], B.y))
  assert(p.length >= p.straight and p.length < 2 * p.straight, p.length .. " vs " .. p.straight)
  assert(codes(p.warnings):find("ZONE_TRANSITION_UNVERIFIED"), "Elwynn into Westfall: the border is named")
  -- the grid walks at the ends never cross a blocked cell
  local _, blocked = G.Warnings(G.regions.EWD, { p.points[1], p.points[2], p.points[3], p.points[4] })
  assert(not blocked)
  -- progress and guidance along it
  local pr = RE.Progress(p, p.points[1], p.points[2])
  assert(pr.off < 1 and near(pr.left, p.length, 1))
  local g = RE.Guidance(p, p.points[1], p.points[2], pr)
  assert(g.text:match("^Head %a+$"))
  -- a destination in a building: walked to the nearest open ground, then direction only, with why
  local q = plan("Goldshire", "Northshire Abbey")
  assert(q.conf == "DIRECTION_ONLY" and q.partial and q.legs[1].conf == "APPROXIMATE" and q.legs[2].reason == "INSIDE_STRUCTURE", tostring(q.legs[2] and q.legs[2].reason))
  -- outside the region (Stormwind's flight master is in the city, which isn't in this region)
  local o = plan("Goldshire", "Stormwind, Elwynn")
  assert(o.conf == "DIRECTION_ONLY" and o.reason == "OUTSIDE_VALIDATED_REGION" and o.compass and not o.points)
  -- another continent's coordinates, nonsense coordinates: direction only, no error
  assert(RE.Plan(1, 0, 0, 10, 10).conf == "DIRECTION_ONLY")
  assert(RE.Plan(0, 1e7, 1e7, -1e7, -1e7).conf == "DIRECTION_ONLY")
  -- never VERIFIED by itself
  for _, pair in ipairs({ { "Goldshire", "Darkshire" }, { "Sentinel Hill", "Moonbrook" }, { "Darkshire", "Raven Hill" } }) do
    local r = plan(pair[1], pair[2])
    assert(r.conf ~= "VERIFIED" and (r.conf == "APPROXIMATE" or r.reason or r.partial), pair[1] .. " " .. r.conf)
  end
  -- the status wording for a walk with a direction-only start
  local L = table.concat(ns.Nav.StatusLines({ name = "Sentinel Hill", distance = 120, routeLeft = 90, conf = "DIRECTION_ONLY",
    startReason = "INSIDE_STRUCTURE", guidance = { text = "Head east" },
    warnings = { { code = "INSIDE_STRUCTURE", text = "x" }, { code = "STEEP", text = "Steep terrain" } } }), "\n")
  assert(L:find("Ground route: direction only at first %(Inside a structure — entrance unknown%), then approximate")
    and L:find("Warning: Steep terrain") and not L:find("Warning: x"), L)
  -- coverage
  local cov = N.GetCoverage()
  local byId = {} for _, r in ipairs(cov.regions) do byId[r.id] = r end
  assert(#cov.regions == 2 and byId.EWD and byId.DMB and cov.dropped == 0 and cov.counts.flights > 0)
  local zn = {} for _, z in ipairs(byId.EWD.zones) do zn[#zn + 1] = z.name end
  assert(table.concat(zn, ",") == "Elwynn Forest,Duskwood,Westfall", table.concat(zn, ","))
  zn = {} for _, z in ipairs(byId.DMB.zones) do zn[#zn + 1] = z.name end
  table.sort(zn)
  assert(table.concat(zn, ",") == "Durotar,Mulgore,The Barrens" and byId.DMB.cont == 1, table.concat(zn, ","))
end)

test("navigation follows a route: planned once, kept while you're on it, planned again when you leave it", function()
  local t = 1000
  GetTime = function() return t end
  MOCK.player = { map = 1429, x = 0.5, y = 0.5 }
  local n = 0
  N.RegisterCallback("ROUTE_CHANGED", function() n = n + 1 end, "test")
  local gx, gy = toMap(1429, P.Goldshire.wx, P.Goldshire.wy)
  N.SetWaypoint(1429, gx, gy, { name = "Goldshire" })
  local s = N.GetStatus()
  assert(n == 1 and s.conf == "APPROXIMATE" and s.routeLeft and s.guidance, tostring(s.conf) .. " " .. tostring(s.reason))
  local lines = table.concat(ns.Nav.StatusLines(), "\n")
  assert(lines:find("Ground route: Approximate %(computed from the terrain, not walked%)") and lines:find("along the route")
    and lines:find("Next guidance: Head %a+"), lines)
  MOCK.tick(); MOCK.tick(); assert(n == 1, "same place: same route")
  -- 300 yd to the side: off the route; planned again only after a few seconds
  local px, py = toWorld(1429, 0.5, 0.5)
  local ox, oy = toMap(1429, px, py - 300)
  MOCK.player = { map = 1429, x = ox, y = oy }
  MOCK.tick(); assert(n == 1 and N.GetStatus().offRoute)
  t = t + 4; MOCK.tick(); assert(n == 2, "planned again")
  N.UnregisterCallback("ROUTE_CHANGED", "test")
  N.ClearWaypoint()
  GetTime = nil
  assert(next(ns.errors) == nil, "no errors caught")
end)

-- rendering and the test tools (milestone 4) -------------------------------------------------------
MOCK.methods.SetStartPoint = function(s, p, f, x, y) s._a = { x, y } end
MOCK.methods.SetEndPoint = function(s, p, f, x, y) s._b = { x, y } end

test("minimap transform: the four corners, fixed and rotating", function()
  local C = ns.Coords
  local r = 150
  -- north, west offsets -> expected right, up when fixed (NE, NW, SE, SW)
  for _, k in ipairs({ { r, -r, 1, 1 }, { r, r, -1, 1 }, { -r, -r, 1, -1 }, { -r, r, -1, -1 } }) do
    local x, y = C.ToMinimap(0, 0, k[1], k[2], nil, 1)
    assert(near(x, k[3] * r) and near(y, k[4] * r), "fixed")
    -- facing west: north is to the right, east is down
    x, y = C.ToMinimap(0, 0, k[1], k[2], math.pi / 2, 1)
    assert(near(x, k[1]) and near(y, k[2]), "facing west")
    -- facing south: everything turned half round
    x, y = C.ToMinimap(0, 0, k[1], k[2], math.pi, 1)
    assert(near(x, -k[3] * r) and near(y, -k[4] * r), "facing south")
  end
end)

test("route drawing: minimap lines inside the square and clear of the arrow (fixed and rotating); map lines on the canvas; pools reused", function()
  ns.Square.applied = true
  C_Minimap = { GetViewRadius = function() return 150 end }
  Minimap._w, Minimap._h = 198, 198
  MOCK.player = { map = 1429, x = 0.5, y = 0.5 }
  local gx, gy = toMap(1429, P.Goldshire.wx, P.Goldshire.wy)
  N.SetWaypoint(1429, gx, gy, { name = "Goldshire" })
  local MR = ns.MinimapRenderer
  local function check()
    MR.Draw()
    assert(MR.drawn > 0, "a route near you is drawn")
    for _, l in ipairs(MR.lines.used) do
      for _, pt in ipairs({ l._a, l._b }) do
        assert(math.abs(pt[1]) <= 99.001 and math.abs(pt[2]) <= 99.001, "inside the square")
        assert(pt[1] ^ 2 + pt[2] ^ 2 >= 64 - 1e-6, "clear of the player arrow")
      end
    end
  end
  check()
  MOCK.cvars.rotateMinimap = "1"; GetPlayerFacing = function() return 1.0 end
  check()
  local total = #MR.lines.used + #MR.lines.free
  MR.Draw(); MR.Draw()
  assert(#MR.lines.used + #MR.lines.free == total, "pooled: nothing new made on a redraw")
  MOCK.cvars.rotateMinimap = "0"; GetPlayerFacing = nil
  -- the world map
  local R = ns.MapRenderer
  WorldMapFrame.mapID, WorldMapFrame.shown = 1429, true
  R.Draw()
  assert(R.drawn > 0 and R.lines:Count() == R.drawn)
  for _, l in ipairs(R.lines.used) do
    for _, pt in ipairs({ l._a, l._b }) do assert(pt[1] >= -1e-6 and pt[1] <= 1000 + 1e-6 and pt[2] <= 1e-6 and pt[2] >= -700 - 1e-6) end
  end
  local mtotal = #R.lines.used + #R.lines.free
  R.Draw(); assert(#R.lines.used + #R.lines.free == mtotal)
  -- switched off: nothing drawn
  ns.db.nav.minimapRoute, ns.db.nav.worldMapRoute = false, false
  MR.Draw(); R.Draw()
  assert(MR.lines:Count() == 0 and R.lines:Count() == 0)
  ns.db.nav.minimapRoute, ns.db.nav.worldMapRoute = true, true
  -- direction only: never a line, on either map; a chevron or diamond and dots instead
  local ewd = ns.Ground.regions.EWD
  ns.Ground.regions.EWD = nil
  N.SetWaypoint(1429, gx, gy, { name = "Goldshire" })
  assert(N.GetRoute().conf == "DIRECTION_ONLY")
  MR.Draw(); R.Draw()
  assert(MR.lines:Count() == 0 and MR.marks:Count() > 0, "minimap: no line, a marker")
  assert(R.lines:Count() == 0 and R.dots:Count() > 0, "world map: no line, dots")
  ns.Ground.regions.EWD = ewd
  N.ClearWaypoint()
  MR.Draw(); R.Draw()
  assert(MR.lines:Count() == 0 and MR.marks:Count() == 0 and R.lines:Count() == 0 and R.dots:Count() == 0, "cleared with the waypoint")
end)

test("status panel: the destination, the class and heading, the first warning ahead", function()
  local L = ns.StatusPanel.Lines({ name = "Westfall", distance = 1240, conf = "APPROXIMATE", guidance = { text = "Head southwest" },
    warnings = { { code = "CROSSING_UNVERIFIED", text = "Crossing not verified (water)" } } })
  assert(L[1] == "Westfall · 1240 yd" and L[2] == "Approximate route · Head southwest" and L[3] == "! Crossing not verified (water)", table.concat(L, "|"))
  L = ns.StatusPanel.Lines({ name = "X", distance = 50, conf = "DIRECTION_ONLY", reason = "OUTSIDE_VALIDATED_REGION", guidance = { text = "Head north" } })
  assert(L[2] == "Direction only · Head north" and L[3] == "! Outside the validated region — no ground data", table.concat(L, "|"))
end)

test("roads: routes follow the painted roads (Razor Hill to Sen'jin Village)", function()
  ns.WorldData.Load()
  local R = G.regions.DMB
  local function nd(name) for _, n in ipairs(ns.NavData.ground.DMB.nodes) do if n.name == name then return n end end end
  local A, B = nd("Razor Hill"), nd("Sen'jin Village")
  local p = RE.Plan(1, A.x, A.y, B.x, B.y)
  assert(p.points and p.length and p.length < 1.4 * p.straight, tostring(p.length) .. " vs " .. tostring(p.straight))
  local onRoad, total = 0, 0
  for i = 1, #p.points - 3, 2 do
    local ax, ay, bx, by = p.points[i], p.points[i + 1], p.points[i + 2], p.points[i + 3]
    local L = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
    for k = 0, math.floor(L / 4) do
      local t = L > 0 and (k * 4 / L) or 0
      local r, c = G.CellOf(R, ax + (bx - ax) * t, ay + (by - ay) * t)
      local cls = G.Cell(R, r, c)
      total = total + 1
      if cls == G.CLASS.ROAD or cls == G.CLASS.ROAD_STEEP then onRoad = onRoad + 1 end
    end
  end
  assert(onRoad / total >= 0.5, format("%.2f of the route on road", onRoad / total))
end)

test("/smm nav test: test builds only; go guides to the start, logs the walk, notes, result, report", function()
  local T = ns.NavTest
  T.Add()
  PRINTS = {}; SlashCmdList.SIOBIMINIMAP("nav test list")
  assert(table.concat(PRINTS, "\n"):find("test builds only"))
  T.force = true
  PRINTS = {}; SlashCmdList.SIOBIMINIMAP("nav test list")
  assert(#PRINTS == 30 and table.concat(PRINTS, "\n"):find("DMB%-07%* Razor Hill → Far Watch Post → The Crossroads"), table.concat(PRINTS, "\n"))
  assert(table.concat(PRINTS, "\n"):find("DMB%-14 .- set the end yourself"))
  -- starts away from Razor Hill: guided there first
  MOCK.player = { map = 1411, x = 0.3, y = 0.3 }
  local run = T.Go("07")
  assert(run and not run.started and N.GetActiveWaypoint().name == "DMB-07: Razor Hill")
  T.Step(); assert(not run.started)
  -- at Razor Hill: the log starts and the next stop is set
  local r = T.Find("DMB-07")
  local sx, sy = toMap(1411, r.stops[1].x, r.stops[1].y)
  MOCK.player = { map = 1411, x = sx, y = sy }
  T.Step()
  assert(run.started and N.GetActiveWaypoint().name == "DMB-07: Far Watch Post" and run.stop == 2)
  assert(#run.plans >= 1 and run.plans[1].stop == 2 and run.plans[1].conf, "the plan shown is logged")
  -- walk 100 yd west, then note a spot
  local wx, wy = r.stops[1].x, r.stops[1].y
  for k = 1, 5 do
    local mx, my = toMap(1411, wx, wy + 20 * k)
    MOCK.player = { map = 1411, x = mx, y = my }
    T.Step()
  end
  assert(near(run.walked, 80, 0.5) and #run.track == 10, run.walked .. " " .. #run.track)
  PRINTS = {}; SlashCmdList.SIOBIMINIMAP("nav test here no bridge here")
  assert(#run.notes == 1 and run.notes[1].text == "no bridge here")
  assert(T.Result("sideways") == nil, "outcomes are checked")
  SlashCmdList.SIOBIMINIMAP("nav test result gaveup testing the tools")
  assert(run.result == "gaveup" and run.resultNote == "testing the tools" and T.active == nil)
  assert(SiobiMinimapDB.nav.validation["DMB-07"].runs[1] == run, "kept in the saved variables")
  PRINTS = {}; SlashCmdList.SIOBIMINIMAP("nav test report")
  assert(table.concat(PRINTS, "\n"):find("DMB%-07: %u+.- — gaveup; walked 80 yd"), table.concat(PRINTS, "\n"))
  -- the in-game-only route needs your own end point
  N.ClearWaypoint()
  local _, err = T.Go("14"); assert(err and err:find("set a waypoint there first"))
  T.force = nil
  N.ClearWaypoint()
  assert(next(ns.errors) == nil, "no errors caught")
end)

io.write(string.format("\n%d passed, %d failed\n", passed, failed))
os.exit(failed == 0 and 0 or 1)
