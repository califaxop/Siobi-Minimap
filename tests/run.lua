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
  if line ~= "" and not line:match("^#") then assert(loadfile(line))("SiobiMinimap", ns) end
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
  assert(SiobiMinimap.API == 4 and Q.zoneShown and MinimapZoneText._alpha == 1)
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

io.write(string.format("\n%d passed, %d failed\n", passed, failed))
os.exit(failed == 0 and 0 or 1)
