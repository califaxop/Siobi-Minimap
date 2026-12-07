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

test("compass: N, E, S, W in the lip, 4 in from the bronze, ticks on their inward sides", function()
  local edge = 259 / 2 - (0.5 + 4 + 4.5)   -- 120.5
  local want = { N = { 0, edge }, E = { edge, 0 }, S = { 0, -edge }, W = { -edge, 0 } }
  for _, c in ipairs(L.compass) do
    local p = pt(c.text)
    local w = want[c.name]
    assert(p[1] == "CENTER" and p[2] == Minimap and near(p[4], w[1]) and near(p[5], w[2]), c.name .. ": " .. p[4] .. ", " .. p[5])
    assert(c.text._shown and c.text._text == c.name)
    assert(near(c.text._color[1], 0.86))
    local t = pt(c.tick)
    -- the tick 1 + 4.5 + 1.5 further in
    assert(near(math.abs(t[4]) + math.abs(t[5]), edge - 7), c.name .. " tick")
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

test("alone: our own nameplate row inside the frame's bottom: the zone left, the coordinates right, gold, no box", function()
  -- the frame reaches 18 (the row) + 0.5 (to the band) further down; Edit Mode's box with it
  assert(near(L.Extra(), 18.5))
  local p = pt(f, 2)
  assert(p[1] == "BOTTOMRIGHT" and p[2] == Minimap and near(p[5], -(3 + 18.5)))
  assert(near(MinimapCluster._h, 265 + 18.5) and MinimapCluster._w == 265, MinimapCluster._h)
  local row = L.row
  assert(row._shown and row._h == 18 and not row.fill._shown, "our background fills it (no list joined)")
  assert(pt(row, 1)[2] == Minimap and pt(row, 1)[3] == "BOTTOMLEFT" and pt(row, 1)[5] == 0, "right under the divider")
  assert(row.zone._text == "Durotar" and near(row.zone._color[1], 0.91) and pt(row.zone)[4] == 6)
  local text = MinimapCluster.MinimapContainer.PlayerCoords.CoordText
  local c = pt(text)
  assert(c[1] == "RIGHT" and c[2] == row and c[4] == -6 and c[5] == 0, "the coordinates at the row's right")
  assert(text._color[1] == 1 and near(text._color[2], 0.82))
  -- the zone's button over the zone's text, clickable
  local z = MinimapCluster.ZoneTextButton
  assert(pt(z)[2] == row.zone and z._level == (f._level or 2) + 4)
  MOCK.zone = "Razor Hill"; MOCK.Fire("ZONE_CHANGED")
  assert(row.zone._text == "Razor Hill")
end)

test("the corner buttons: one row at the top left, each art 16 tall, clear of N; the sun at the top right", function()
  local items = L.items
  assert(#items == 4, "tracking, the clock, the calendar, the add-on button (no mail)")
  assert(items[1].b == MinimapCluster.Tracking and items[2].b == TimeManagerClockButton and items[3].b == GameTimeFrame and items[4].b == AddonCompartmentFrame)
  assert(near(items[1].x, 3.5 + 4), "inset by the band and PAD")
  assert(L.rowEnd <= 265 / 2 - 14 + 1e-9, "N's room kept: " .. L.rowEnd)
  -- the tracking button's art (its Button, 23) 16 / (43/46) tall on screen
  local tb = MinimapCluster.Tracking.Button
  assert(near(23 * tb:GetEffectiveScale() / f:GetEffectiveScale(), 16 / (43 / 46)), "tracking art")
  assert(near(23 * GameTimeFrame:GetEffectiveScale() / f:GetEffectiveScale(), 16 / (44 / 46)), "calendar art")
  -- each on the row's middle (16.5 down), left to right, 2 apart
  for i, it in ipairs(items) do
    local p = pt(it.b)
    local k = it.b:GetEffectiveScale() / f:GetEffectiveScale()
    assert(p[1] == "CENTER" and p[2] == f and p[3] == "TOPLEFT" and near(p[5] * k, -16.5), "row middle " .. i)
    assert(near(p[4] * k, it.x + it.wPlaced / 2), "placed " .. i)
    if i > 1 then assert(near(it.x, items[i - 1].x + items[i - 1].wPlaced + 2 * L.shrink)) end
  end
  -- the clock: its text on its button's middle, no plate
  assert(TimeManagerClockButton._h > 0)
  -- the sun, 20 across, at the right, on the row's middle
  local d = MinimapCluster.DielFrame
  local k = d:GetEffectiveScale() / f:GetEffectiveScale()
  assert(near(42 * k, 20))
  assert(near(pt(d)[4] * k, 265 - 3.5 - 4 - 10) and near(pt(d)[5] * k, -16.5))
  -- placed again: the same (scales measured, not compounded)
  local s1 = MinimapCluster.Tracking._scale
  MinimapCluster:UpdateMinimapConfig(); L.PlaceChrome(); L.PlaceChrome()
  assert(near(MinimapCluster.Tracking._scale, s1) and near(42 * d:GetEffectiveScale() / f:GetEffectiveScale(), 20))
end)

test("mail: the indicator joins the row while there's mail; a row too wide shrinks rather than reach N", function()
  local mail = MinimapCluster.IndicatorFrame.MailFrame
  mail._shown = true
  TimeManagerClockButton._w = 40
  L.PlaceChrome()
  assert(#L.items == 5 and L.items[5].b == MinimapCluster.IndicatorFrame)
  assert(L.rowEnd <= 265 / 2 - 14 + 1e-9, "N's room kept: " .. L.rowEnd)
  -- a much wider calendar: everything scales down to fit
  GameTimeFrame.StateTexture._w = 60
  L.PlaceChrome()
  assert(L.shrink < 1 and near(L.rowEnd, 265 / 2 - 14), L.shrink .. " " .. L.rowEnd)
  GameTimeFrame.StateTexture._w = 23
  mail._shown = false
  L.PlaceChrome()
  assert(#L.items == 4 and L.shrink == 1)
end)

test("quiet until used: dim at rest, full while the cursor is over the map, a short delay before they fade back", function()
  local zin, zout = Minimap.ZoomIn, Minimap.ZoomOut
  Run(0.5)
  assert(near(GameTimeFrame._alpha, 0.55) and near(MinimapCluster.DielFrame._alpha, 0.55) and near(TimeManagerClockButton._alpha, 0.55))
  assert(not zin._shown and not zout._shown, "zoom hidden at rest")
  assert(near(B.border.pieces.T._vc[1], 1) and near(B.border.pieces.T._vc[3], 1), "the border uncoloured at rest")
  Minimap._over = true
  Run(0.08)
  assert(GameTimeFrame._alpha > 0.55 and GameTimeFrame._alpha < 1, "fading in")
  Run(0.1)
  assert(near(GameTimeFrame._alpha, 1) and zin._shown and zout._shown and near(zin._alpha, 1))
  assert(near(B.border.pieces.T._vc[2], 1 - 0.14 * 0.5) and near(B.border.pieces.T._vc[3], 1 - 0.5 * 0.5), "the border a touch warmer")
  -- from the map onto the clock: Blizzard hides the zoom buttons as it leaves the map; still full, shown again
  Minimap._over = false; TimeManagerClockButton._over = true
  Minimap:OnLeave()
  Run(0.02)
  assert(zin._shown and near(GameTimeFrame._alpha, 1), "no flicker")
  TimeManagerClockButton._over = false
  Run(0.2)
  assert(near(GameTimeFrame._alpha, 1), "the leave delay")
  Run(0.3)
  assert(near(GameTimeFrame._alpha, 0.55) and not zin._shown, "faded back")
  assert(near(B.border.pieces.T._vc[3], 1))
  -- the zone, the coordinates, the compass and the divider never fade
  assert(L.row._alpha == 1 and L.compass[1].text._alpha == 1 and L.divider._alpha == 1)
end)

test("zoom: + over - in the map's bottom right (the header's sizes), above the divider and clear of S; the wheel zooms", function()
  local p = pt(Minimap.ZoomOut)
  local edge = 259 / 2 - 0.5 - 4
  assert(near(p[4], edge - 17 / 2) and near(p[5], -edge + 9 / 2))
  assert(p[4] - 17 / 2 > 10, "clear of S")
  assert(L.wheel and Minimap._scripts.OnMouseWheel)
  Minimap._scripts.OnMouseWheel(Minimap, 1); Minimap._scripts.OnMouseWheel(Minimap, 1); Minimap._scripts.OnMouseWheel(Minimap, -1)
  assert(MOCK.zoomed == 1)
end)

test("for Hereabouts (API 5): its bar as the nameplate: our frame square, the coordinates on its bar left of its buttons", function()
  local bar = CreateFrame("Button", "HereaboutsBar", UIParent)
  bar._w, bar._h, bar._strata, bar._level = 230, 18, "MEDIUM", 15
  local zt = obj("HereaboutsZone"); zt._parent = bar
  SiobiMinimap.SetJoinedBelow(true)
  assert(near(L.Extra(), 18) and L.row.fill._shown, "joined, before the bar: our row on its own fill")
  SiobiMinimap.SetNameplate(bar, zt, 53)
  assert(L.plate and L.Extra() == 0 and near(pt(f, 2)[5], -3), "square again: the list starts at the map's bottom edge")
  assert(near(MinimapCluster._h, 265))
  assert(not L.row._shown, "our row goes")
  local pc = MinimapCluster.MinimapContainer.PlayerCoords
  local c = pt(pc.CoordText)
  assert(c[1] == "RIGHT" and c[2] == bar and near(c[4], -53) and c[5] == 0)
  assert(pc._strata == "MEDIUM" and pc._level == 18, "over the bar's background")
  -- the zone gets the rest: 230 - 4 - 53, less the coordinates (none written yet)
  assert(near(zt._w, 230 - 4 - 53), tostring(zt._w))
  pc.CoordText._text = "52.3, 41.7"
  pc.CoordText.GetStringWidth = function() return 60 end
  pc.CoordText:SetText("52.3, 41.7")
  assert(near(zt._w, 230 - 4 - 53 - 60 - 6), "room for the coordinates: " .. tostring(zt._w))
  pc.CoordText.GetStringWidth = function() return 40 end
  pc.CoordText:SetText("5.3, 1.7")
  assert(near(zt._w, 230 - 4 - 53 - 60 - 6), "no jitter while you walk")
  -- the zone's button out of the bar's way
  local z = MinimapCluster.ZoneTextButton
  assert(z._w == 1 and pt(z)[2] == f)
  -- gone (the list folded off, detached): our row back
  SiobiMinimap.SetNameplate(nil)
  assert(not L.plate and L.row._shown and near(L.Extra(), 18) and pt(pc.CoordText)[2] == L.row)
  SiobiMinimap.SetJoinedBelow(false)
  assert(near(L.Extra(), 18.5) and not L.row.fill._shown)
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
  assert(near(pt(E.text)[4], 0, 1e-6) and near(pt(E.text)[5], -edge), "E at the bottom")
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
  assert(near(MinimapCluster._h, 265 + 18.5), "Edit Mode's box: the frame and our row")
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
