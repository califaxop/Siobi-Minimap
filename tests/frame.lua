-- Siobi Minimap's offline tests for the frame look (1.2.0, the default): lua5.1 tests/frame.lua (from
-- the addon's folder). The same stand-in as tests/run.lua, with effective scales that follow each
-- frame's parents. What the real client draws is checked in game, never claimed from these.
dofile("tests/mock.lua")
local obj = MOCK.obj
-- effective scales: a frame's scale times its parents'
MOCK.methods.GetEffectiveScale = function(s)
  local e, f, n = 1, s, 0
  while f and n < 20 do e = e * (rawget(f, "_scale") or 1); f = rawget(f, "_parent"); n = n + 1 end
  return e
end
MOCK.methods.IsMouseOver = function(s) return rawget(s, "_over") or false end
MOCK.methods.IsVisible = function(s) return s._shown end
MOCK.methods.SetVertexColor = function(s, r, g, b, a) s._vc = { r, g, b, a } end
MOCK.methods.SetTextColor = function(s, r, g, b) s._color = { r, g, b } end
MOCK.methods.SetFrameStrata = function(s, v) s._strata = v end
MOCK.methods.GetFrameStrata = function(s) return s._strata or "LOW" end
MOCK.methods.SetRotation = function(s, r) s._rot = r end
MOCK.methods.SetFont = function(s, p, z, fl) s._font = { p, z, fl } end
MOCK.methods.GetFont = function(s) local v = rawget(s, "_font"); if v then return v[1], v[2], v[3] end return "Fonts\\FRIZQT__.TTF", 12, "" end
MOCK.methods.SetJustifyH = function(s, v) s._justifyH = v end
MOCK.methods.SetScript = function(s, n, f) s._scripts[n] = f end
MOCK.methods.GetScript = function(s, n) return s._scripts[n] end
MOCK.now = 100
GetTime = function() return MOCK.now end
MOCK.zone = "Durotar"
GetMinimapZoneText = function() return MOCK.zone end
MOCK.zoomed = 0
Minimap_ZoomIn = function() MOCK.zoomed = MOCK.zoomed + 1 end
Minimap_ZoomOut = function() MOCK.zoomed = MOCK.zoomed - 1 end
-- sizes Blizzard gives the row's buttons (test values)
MinimapCluster.Tracking._w, MinimapCluster.Tracking._h = 17, 17
MinimapCluster.Tracking.Button._w, MinimapCluster.Tracking.Button._h = 23, 23
GameTimeFrame._w, GameTimeFrame._h = 34, 23
GameTimeFrame.StateTexture._w, GameTimeFrame.StateTexture._h = 23, 23
AddonCompartmentFrame._w, AddonCompartmentFrame._h = 22, 22
TimeManagerClockButton._w, TimeManagerClockButton._h = 40, 16
MinimapCluster.DielFrame._w, MinimapCluster.DielFrame._h = 42, 42
MinimapCluster.IndicatorFrame.MailFrame = obj("MailFrame"); MinimapCluster.IndicatorFrame.MailFrame._shown = false
MinimapCluster.IndicatorFrame.MailFrame._w, MinimapCluster.IndicatorFrame.MailFrame._h = 20, 20
-- parents, as Forever has them (the cluster's children; the map in its container)
for _, b in ipairs({ MinimapCluster.Tracking, GameTimeFrame, AddonCompartmentFrame, TimeManagerClockButton,
  MinimapCluster.IndicatorFrame, MinimapCluster.ZoneTextButton, MinimapCluster.MinimapContainer }) do b._parent = MinimapCluster end
MinimapCluster.Tracking.Button._parent = MinimapCluster.Tracking
GameTimeFrame.StateTexture._parent = GameTimeFrame
MinimapCluster.IndicatorFrame.MailFrame._parent = MinimapCluster.IndicatorFrame
Minimap._parent = MinimapCluster.MinimapContainer
MinimapCluster.DielFrame._parent = MinimapCluster.MinimapContainer
MinimapCluster.MinimapContainer.PlayerCoords._parent = MinimapCluster.MinimapContainer
MinimapCluster.MinimapContainer.PlayerCoords.CoordText._parent = MinimapCluster.MinimapContainer.PlayerCoords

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
local function pt(f, i) return f._points[i or 1] end
-- run the driver for t seconds in steps of dt
local function Run(t, dt)
  dt = dt or 0.02
  local d = ns.Look.driver
  for _ = 1, math.floor(t / dt + 0.5) do MOCK.now = MOCK.now + dt; d._scripts.OnUpdate(d, dt) end
end

MOCK.Fire("ADDON_LOADED", "SiobiMinimap")
MOCK.Fire("PLAYER_LOGIN")
local L, Q, B = ns.Look, ns.Square, ns.Border
local f = SiobiMinimapFrame

test("the frame look is the default: no header, no clock plate, no coordinates' box; API 5 says so", function()
  assert(SiobiMinimapDB.look == "frame" and Q.frameLook and L.on)
  assert(SiobiMinimap.API == 5 and SiobiMinimap.GetLook() == "frame")
  assert(not Q.header and Q.plate == nil and not Q.coords and SiobiMinimapCoords == nil, "the header's code never ran")
  assert(MinimapCluster.ZoneTextButton._alpha == 0, "the zone's plate (and Blizzard's zone text) hidden; the button stays")
  assert(MinimapCluster.ZoneTextButton._shown ~= false)
  assert(next(ns.errors) == nil, "no errors caught")
end)

test("Hereabouts' SetZoneShown changes nothing in the frame look", function()
  SiobiMinimap.SetZoneShown(false)
  assert(not Q.header and Q.plate == nil and #TimeManagerClockButton._points == 1 and pt(TimeManagerClockButton)[2] == f)
  SiobiMinimap.SetZoneShown(true)
end)

test("compass: N, E, S, W in the lip, 4 in from the bronze (S 4 higher, clear of the divider), ticks inward", function()
  local edge = 259 / 2 - (0.5 + 4 + 4.5)   -- 120.5
  local want = { N = { 0, edge }, E = { edge, 0 }, S = { 0, -(edge - 4) }, W = { -edge, 0 } }
  for _, c in ipairs(L.compass) do
    local p = pt(c.text)
    local w = want[c.name]
    assert(p[1] == "CENTER" and p[2] == Minimap and near(p[4], w[1]) and near(p[5], w[2]), c.name .. ": " .. p[4] .. ", " .. p[5])
    assert(c.text._shown and c.text._text == c.name)
    assert(near(c.text._color[1], 0.86))
    local t = pt(c.tick)
    -- the tick 1 + 4.5 + 1.5 further in
    assert(near(math.abs(t[4]) + math.abs(t[5]), (c.name == "S" and edge - 4 or edge) - 7), c.name .. " tick")
    if c.name == "S" then assert(-t[5] + 1.5 < 259 / 2 - 1, "S's tick above the divider") end
    if c.name == "N" or c.name == "S" then assert(c.tick._w == 1 and c.tick._h == 3) else assert(c.tick._w == 3 and c.tick._h == 1) end
  end
  -- above the map (on our frame), below the corner buttons (their level is the frame's + 4)
  assert(GameTimeFrame._level == (f._level or 2) + 4)
end)

test("the divider: one pixel at the map's bottom edge, from band to band, bronze at 0.7, kept whole", function()
  local d = L.divider
  assert(d._h == 1 and d._tex == "Interface\\Buttons\\WHITE8X8")
  assert(near(d._vc[1], 0.86) and near(d._vc[4], 0.7))
  local a, b = pt(d, 1), pt(d, 2)
  assert(a[1] == "BOTTOMLEFT" and a[2] == Minimap and a[3] == "BOTTOMLEFT" and near(a[4], 0.5) and a[5] == 0)
  assert(b[1] == "BOTTOMRIGHT" and b[2] == Minimap and near(b[4], -0.5))
  assert(B.border.pieces.L._shown and B.border.pieces.R._shown, "the side borders stay")
end)

test("the frame square round the map: no row under it, no caption bar; Edit Mode's box the frame", function()
  assert(L.Extra() == 0 and L.row == nil)
  local p = pt(f, 2)
  assert(p[1] == "BOTTOMRIGHT" and p[2] == Minimap and near(p[5], -3))
  assert(near(MinimapCluster._h, 265) and MinimapCluster._w == 265, MinimapCluster._h)
end)

local function K(b) return b:GetEffectiveScale() / f:GetEffectiveScale() end

test("the top: tracking, the zone's islet, the moon, centred as one group inside the border, under N", function()
  local t = L.islet
  assert(L.title == nil, "no plaque hanging off the top-left corner")
  local p = pt(t)
  local top = 3 + 0.5 + 4 + 9 + 1 + 3 + 1   -- under N and its tick
  assert(p[1] == "TOPLEFT" and p[2] == f and p[3] == "TOPLEFT" and near(p[5], -top), "islet top " .. tostring(p[5]))
  assert(t._h == 20 and t._level == (f._level or 2) + 3)
  assert(t.text._text == "Durotar" and t.text._font[2] == 14 and near(t.text._color[1], 0.91) and near(t.text._color[2], 0.77))
  assert(t.text._justifyH == "CENTER" and pt(t.text)[1] == "CENTER")
  assert(#t.edges == 4 and near(t.edges[1]._vc[1], 0.86) and t.edges[1]._h == 1, "1 px bronze edge")
  local w = t._w
  assert(near(w, L.zoneW + 16), "the name plus 8 each side: " .. w)
  -- the group: tracking | 6 | islet | 6 | moon, centred on the frame
  local g = L.topGroup
  local tw = g.track.w
  assert(near(g.x0 * 2 + g.w, 265), "centred")
  assert(near(L.isletX, g.x0 + tw + 6) and near(L.dielX - 10, L.isletX + w + 6), "6 each side")
  local cy = -(top + 10)
  local tb = MinimapCluster.Tracking
  local tp = pt(tb)
  assert(tp[1] == "CENTER" and tp[2] == f and tp[3] == "TOPLEFT" and near(tp[5] * K(tb), cy) and near(tp[4] * K(tb), g.x0 + tw / 2))
  assert(near(23 * K(tb.Button), 20 / (43 / 46)), "tracking art the islet's height")
  local d = MinimapCluster.DielFrame
  assert(near(42 * K(d), 20) and near(pt(d)[5] * K(d), cy) and near(pt(d)[4] * K(d), L.dielX))
  -- N above it, centred, clear of the name
  local N = L.compass[1]
  assert(N.name == "N" and pt(N.text)[4] == 0 and (129.5 - pt(N.tick)[5]) + 3 + 1.5 < top, "N and its tick above the islet")
  -- full alpha, at rest too
  Run(0.5)
  assert(tb._alpha == 1 and d._alpha == 1 and (t._alpha or 1) == 1)
  -- Blizzard's zone button over the islet, invisible, clickable (its tooltip has the whole name)
  local z = MinimapCluster.ZoneTextButton
  assert(pt(z)[2] == t and z._alpha == 0 and z._level == (f._level or 2) + 4 and near(z._w, w))
  -- a long subzone: the islet widens until it meets the icons' room, then the name is cut short
  t.text.GetStringWidth = function() return 400 end
  MOCK.zone = "The Very Long Name Of A Subzone In Durotar"; MOCK.Fire("ZONE_CHANGED")
  assert(t.text._text == MOCK.zone)
  assert(near(L.topGroup.x0, 3.5 + 4) and near(L.topGroup.w, 265 - 2 * 7.5), "the group fills the inside: " .. L.topGroup.x0)
  assert(near(t.text._w, t._w - 16))
  t.text.GetStringWidth = nil
  MOCK.zone = "Durotar"; MOCK.Fire("ZONE_CHANGED")
  assert(near(t._w, w))
end)

test("the coordinates: Blizzard's text on the map's glass, bottom right, above the lip, 11, gold, no box", function()
  local pc = MinimapCluster.MinimapContainer.PlayerCoords
  local text = pc.CoordText
  local c = pt(text)
  assert(c[1] == "BOTTOMRIGHT" and c[2] == Minimap and c[3] == "BOTTOMRIGHT")
  assert(near(c[4], -(0.5 + 4)) and near(c[5], 0.5 + 4), c[4] .. ", " .. c[5])
  assert(text._justifyH == "RIGHT")
  assert(text._color[1] == 1 and near(text._color[2], 0.82))
  assert(text._font[2] == 11, "smaller than the zone")
  assert(pc._level == (f._level or 2) + 3)
end)

test("the bottom left: the clock, the calendar, 4 apart, each 18 tall, clear of W and S", function()
  local sl = L.slots
  assert(#sl == 2 and sl[1][1].b == TimeManagerClockButton and sl[2][1].b == GameTimeFrame, "clock, calendar (no fold slot asked for)")
  assert(sl[2][2] and sl[2][2].b == AddonCompartmentFrame and #sl[2] == 2, "the add-on count in the calendar's slot")
  assert(near(sl[1].x, 3.5 + 4), "inset by the band and PAD")
  assert(near(sl[2].x, sl[1].x + sl[1].w + 4), "4 apart")
  assert(near(sl[2][2].x, sl[2][1].x + sl[2][1].wPlaced + 1), "immediately beside the calendar")
  for _, it in ipairs(L.items) do
    local p = pt(it.b)
    assert(p[1] == "CENTER" and p[2] == f and p[3] == "BOTTOMLEFT" and near(p[5] * K(it.b) + (it.dy or 0) * K(it.b), 3.5 + 4 + 9), "on the row's middle")
  end
  assert(near(23 * K(GameTimeFrame), 18 / (44 / 46)), "calendar art 18")
  assert(near(TimeManagerClockButton._h * K(TimeManagerClockButton), 18), "clock 18")
  assert(L.rowEnd <= 265 / 2 - 14 + 1e-9, "S's room kept: " .. L.rowEnd)
  Run(0.5)
  assert(GameTimeFrame._alpha == 1 and TimeManagerClockButton._alpha == 1 and AddonCompartmentFrame._alpha == 1, "full alpha at rest")
  -- the queue eye (when queued) above the row, not on it
  QueueStatusButton = obj("QueueStatusButton"); QueueStatusButton.IsInDefaultPosition = function() return true end
  ns.Square.PlaceQueue()
  assert(near(pt(QueueStatusButton)[5], 4.5 + 18 + 2))
  QueueStatusButton = nil
  -- placed again: the same (scales measured, not compounded)
  local s1 = GameTimeFrame._scale
  MinimapCluster:UpdateMinimapConfig(); L.PlaceChrome(); L.PlaceChrome()
  assert(near(GameTimeFrame._scale, s1))
end)

test("Hereabouts' fold: a third slot after the calendar's, 4 apart, 18 square; given back, the row closes up", function()
  local slot = SiobiMinimap.SetFoldSlot(true)
  assert(slot == L.slot and slot._shown and #L.slots == 3)
  local s3 = L.slots[3]
  assert(near(s3.x, L.slots[2].x + L.slots[2].w + 4) and near(slot._w, 18) and near(slot._h, 18))
  local p = pt(slot)
  assert(p[1] == "CENTER" and p[2] == f and p[3] == "BOTTOMLEFT" and near(p[4], s3.x + 9) and near(p[5], 16.5))
  assert(SiobiMinimap.SetFoldSlot(true) == slot, "asked again: the same")
  assert(SiobiMinimap.SetFoldSlot(false) == nil and not slot._shown and #L.slots == 2)
end)

test("mail: beside the calendar in its slot while there's mail (not a slot of its own); too wide, the row shrinks before S", function()
  local mail = MinimapCluster.IndicatorFrame.MailFrame
  mail._shown = true
  L.PlaceChrome()
  assert(#L.slots == 2 and #L.slots[2] == 3 and L.slots[2][3].b == MinimapCluster.IndicatorFrame)
  SiobiMinimap.SetFoldSlot(true)
  GameTimeFrame.StateTexture._w = 120
  L.PlaceChrome()
  assert(L.shrink < 1 and near(L.rowEnd, 265 / 2 - 14), L.shrink .. " " .. L.rowEnd)
  GameTimeFrame.StateTexture._w = 23
  mail._shown = false
  SiobiMinimap.SetFoldSlot(false)
  assert(#L.slots[2] == 2 and L.shrink == 1)
end)

test("hover: only the zoom buttons come and go (with a short delay); the border a touch warmer; nothing dims", function()
  local zin, zout = Minimap.ZoomIn, Minimap.ZoomOut
  Run(0.5)
  assert(not zin._shown and not zout._shown, "zoom hidden at rest")
  assert(GameTimeFrame._alpha == 1 and MinimapCluster.DielFrame._alpha == 1 and TimeManagerClockButton._alpha == 1)
  assert(near(B.border.pieces.T._vc[1], 1) and near(B.border.pieces.T._vc[3], 1), "the border uncoloured at rest")
  Minimap._over = true
  Run(0.08)
  assert(zin._shown and zin._alpha > 0 and zin._alpha < 1, "fading in")
  Run(0.1)
  assert(zin._shown and zout._shown and near(zin._alpha, 1) and GameTimeFrame._alpha == 1)
  assert(near(B.border.pieces.T._vc[2], 1 - 0.14 * 0.5) and near(B.border.pieces.T._vc[3], 1 - 0.5 * 0.5), "the border a touch warmer")
  -- from the map onto the clock: Blizzard hides the zoom buttons as it leaves the map; shown again
  Minimap._over = false; TimeManagerClockButton._over = true
  Minimap:OnLeave()
  Run(0.02)
  assert(zin._shown, "no flicker")
  TimeManagerClockButton._over = false
  Run(0.2)
  assert(zin._shown, "the leave delay")
  Run(0.3)
  assert(not zin._shown and GameTimeFrame._alpha == 1, "zoom gone; the rest stays")
  assert(near(B.border.pieces.T._vc[3], 1))
end)

test("zoom: + over - in the map's bottom right, over the coordinates (not on them); the wheel zooms", function()
  local p = pt(Minimap.ZoomOut)
  local edge = 259 / 2 - 0.5 - 4
  assert(near(p[4], edge - 17 / 2))
  local bottom = p[5] - 9 / 2
  local coordTop = -259 / 2 + 0.5 + 4 + 12
  assert(bottom >= coordTop + 1e-9 and near(bottom, -edge + 18), "above the coordinates: " .. bottom)
  assert(L.wheel and Minimap._scripts.OnMouseWheel)
  Minimap._scripts.OnMouseWheel(Minimap, 1); Minimap._scripts.OnMouseWheel(Minimap, 1); Minimap._scripts.OnMouseWheel(Minimap, -1)
  assert(MOCK.zoomed == 1)
end)

test("for Hereabouts (API 5): joined below, the frame stays square; no SetNameplate", function()
  assert(SiobiMinimap.SetNameplate == nil)
  SiobiMinimap.SetJoinedBelow(true)
  assert(L.Extra() == 0 and near(pt(f, 2)[5], -3) and near(MinimapCluster._h, 265))
  assert(pt(L.islet)[2] == f, "the islet stays inside our frame")
  SiobiMinimap.SetJoinedBelow(false)
  assert(near(pt(f, 2)[5], -3))
  assert(next(ns.errors) == nil, "no errors caught")
end)

test("Hereabouts' border made by us is tinted with ours (one housing)", function()
  local holder = CreateFrame("Frame", "HereaboutsAttachedBorder", UIParent)
  local o = SiobiMinimap.NewBorder(holder)
  assert(o and B.made[o])
  Minimap._over = true; Run(0.3)
  assert(near(o.pieces.B._vc[3], 0.75))
  Minimap._over = false; Run(0.6)
  assert(near(o.pieces.B._vc[3], 1))
end)

test("rotate minimap: the letters slide along the lip to their directions (facing west: N on the right)", function()
  MOCK.cvars.rotateMinimap = "1"
  GetPlayerFacing = function() return math.pi / 2 end
  MinimapCluster:UpdateMinimapConfig()
  assert(L.rotating)
  Run(0.02)
  local edge = 259 / 2 - 9
  local N, E = L.compass[1], L.compass[2]
  assert(near(pt(N.text)[4], edge) and near(pt(N.text)[5], 0, 1e-6), "N on the right")
  assert(near(pt(E.text)[4], 0, 1e-6) and near(pt(E.text)[5], -(edge - 4)), "E at the bottom, S's height")
  assert(near(N.tick._rot, -math.pi / 2) and N.tick._shown)
  -- 45 degrees: on the lip's corner, never inside it
  GetPlayerFacing = function() return math.pi / 4 end
  Run(0.02)
  assert(near(pt(N.text)[4], edge) and near(pt(N.text)[5], edge))
  -- no facing (an instance): fixed again, N at the top
  GetPlayerFacing = function() return nil end
  Run(0.02)
  assert(near(pt(N.text)[4], 0) and near(pt(N.text)[5], edge))
  MOCK.cvars.rotateMinimap = "0"; GetPlayerFacing = nil
  MinimapCluster:UpdateMinimapConfig()
  assert(not L.rotating)
end)

test("Edit Mode, a loading screen and Blizzard's header calls don't bring the header back", function()
  MinimapCluster:SetHeaderUnderneath(true)
  MinimapCluster:SetEditModeScale()
  MOCK.Fire("PLAYER_ENTERING_WORLD")
  MOCK.loaded.Blizzard_TimeManager = true; MOCK.Fire("ADDON_LOADED", "Blizzard_TimeManager")
  assert(not Q.header and Q.plate == nil and SiobiMinimapCoords == nil)
  assert(pt(AddonCompartmentFrame)[2] == f, "the add-on button back in our row (Blizzard had hung it under the calendar)")
  assert(MinimapCluster.ZoneTextButton._alpha == 0)
  MinimapCluster:Layout()
  assert(near(MinimapCluster._h, 265), "Edit Mode's box: the frame")
  assert(next(ns.errors) == nil, "no errors caught")
end)

test("/smm look header: saved, after a /reload", function()
  SlashCmdList.SIOBIMINIMAP("look header")
  assert(SiobiMinimapDB.look == "header" and PRINTS[#PRINTS]:find("after a /reload"))
  assert(SiobiMinimap.GetLook() == "frame", "this session keeps the look it started with")
  SlashCmdList.SIOBIMINIMAP("look frame")
  assert(SiobiMinimapDB.look == "frame")
end)

io.write(format("\n%d passed, %d failed\n", passed, failed))
if failed > 0 then os.exit(1) end
