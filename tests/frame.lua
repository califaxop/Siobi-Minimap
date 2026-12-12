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
-- the add-on count's art (an atlas, 44 square) and its text; the clock's ticker
MOCK.ATLAS["test-addon-box"] = { file = 4242, width = 22, height = 22, leftTexCoord = 0.25, rightTexCoord = 0.5, topTexCoord = 0.5, bottomTexCoord = 0.75 }
AddonCompartmentFrame.StateTexture._w, AddonCompartmentFrame.StateTexture._h = 44, 44
AddonCompartmentFrame.StateTexture.GetAtlas = function() return "test-addon-box" end
AddonCompartmentFrame.StateTexture._parent = AddonCompartmentFrame
AddonCompartmentFrame.Text._parent = AddonCompartmentFrame
AddonCompartmentFrame.Text._font = { "Fonts\\ARIALN.TTF", 10, "OUTLINE" }
TimeManagerClockTicker = obj("TimeManagerClockTicker"); TimeManagerClockTicker._parent = TimeManagerClockButton
TimeManagerClockTicker._font = { "Fonts\\FRIZQT__.TTF", 14, "" }; TimeManagerClockTicker._text = "12:34"
MinimapCluster.IndicatorFrame.MailFrame._parent = MinimapCluster.IndicatorFrame
Minimap._parent = MinimapCluster.MinimapContainer
MinimapCluster.DielFrame._parent = MinimapCluster.MinimapContainer
MinimapCluster.MinimapContainer.PlayerCoords._parent = MinimapCluster.MinimapContainer
MinimapCluster.MinimapContainer.PlayerCoords.CoordText._parent = MinimapCluster.MinimapContainer.PlayerCoords
-- (test 5) the day / night badge's ring (42) and sun (33), as textures; the tracking button's own art
MOCK.ATLAS["test-diel-ring"] = { file = 4343, width = 42, height = 42, leftTexCoord = 0, rightTexCoord = 0.5, topTexCoord = 0, bottomTexCoord = 0.5 }
MOCK.methods.GetObjectType = function(s) return rawget(s, "_type") end
MOCK.methods.AddMaskTexture = function(s, m) s._masks = s._masks or {}; table.insert(s._masks, m) end
local function tex(w, atlas) local t = obj(); t._type = "Texture"; t._w, t._h = w, w; if atlas then t.GetAtlas = function() return atlas end end; return t end
DIEL_RING, DIEL_SUN = tex(42, "test-diel-ring"), tex(33)
MinimapCluster.DielFrame.GetRegions = function() return DIEL_SUN, DIEL_RING end
TRACK_BG, TRACK_ART = tex(17), tex(23)
MinimapCluster.Tracking.GetRegions = function() return TRACK_BG end
MinimapCluster.Tracking.Button.GetRegions = function() return TRACK_ART end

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

test("the seam (test 7): joined below, the frame's own bottom band between the side bands; no 1px divider", function()
  assert(L.divider == nil, "the 1px divider is gone")
  local t = L.seam
  local a, b = pt(t, 1), pt(t, 2)
  assert(a[1] == "BOTTOMLEFT" and a[2] == f and near(a[4], 3.5) and a[5] == 0 and b[1] == "BOTTOMRIGHT" and near(b[4], -3.5), "inner left to inner right")
  assert(near(t._h, 6) and t._tex == 8036209, "the player frame's piece, 6 deep")
  local c = t._coords
  assert(near(c[1], (1203 + (1599 - 1203) * 299.5 / 396) / 2048) and near(c[3], (1 + 142 * 109 / 142) / 1024) and near(c[4], (1 + 142 * 121 / 142) / 1024), "its bottom side")
  assert(not t._shown, "not joined: our own bottom border")
  SiobiMinimap.SetJoinedBelow(true)
  assert(t._shown and not B.border.pieces.B._shown and B.border.pieces.L._shown and B.border.pieces.R._shown, "joined: the seam, the sides run on")
  assert(L.LineY() - 4.5 > 6 and L.LineY() - 9 > 6 and L.LineY() - 6 > 6, "S, the row and the coordinates above the band")
  B.Tint(1, 0.5, 0.5); assert(near(t._vc[2], 0.5), "tinted with the border"); B.Tint(1, 1, 1)
  SiobiMinimap.SetJoinedBelow(false)
  assert(not t._shown)
end)

test("the frame square round the map: no row under it, no caption bar; Edit Mode's box the frame", function()
  assert(L.Extra() == 0 and L.row == nil)
  local p = pt(f, 2)
  assert(p[1] == "BOTTOMRIGHT" and p[2] == Minimap and near(p[5], -3))
  assert(near(MinimapCluster._h, 265) and MinimapCluster._w == 265, MinimapCluster._h)
end)

local function K(b) return b:GetEffectiveScale() / f:GetEffectiveScale() end

test("the top: tracking, the zone's pill, the moon, one group against the top border, 2 apart, over N", function()
  local t = L.islet
  assert(L.title == nil, "no plaque hanging off the top-left corner")
  local p = pt(t)
  assert(p[1] == "TOPLEFT" and p[2] == f and p[3] == "TOPLEFT" and near(p[5], -3.5), "against the inner top border: " .. tostring(p[5]))
  assert(t._h == 20 and t._level == (f._level or 2) + 3, "over our frame's own letters")
  assert(t.text._text == "Durotar" and t.text._font[2] == 14 and near(t.text._color[1], 0.91) and near(t.text._color[2], 0.77))
  assert(t.text._justifyH == "CENTER" and pt(t.text)[1] == "CENTER")
  -- the pill: the add-on count's art, its ends cut from it, its middle stretched
  assert(L.artFrom:find("AddonCompartmentFrame") and L.artFrom:find("test%-addon%-box"), L.artFrom)
  assert(near(pt(t.fill)[2], 2) and near(pt(t.fill)[3], -2), "under the rim")
  assert(t.fill._shown and t.L._tex == 4242 and t.M._tex == 4242 and t.R._tex == 4242, "the art over a near-opaque backing")
  local H = 20 / (36 / 44)
  local m = (H - 20) / 2
  assert(near(t.L._w, H / 2) and near(t.L._h, H) and near(pt(t.L)[4], -m) and near(pt(t.L)[5], m), "its round end")
  assert(near(t.L._coords[1], 0.25) and near(t.L._coords[2], 0.375) and near(t.R._coords[1], 0.375) and near(t.R._coords[2], 0.5))
  local m1, m2 = pt(t.M, 1), pt(t.M, 2)   -- the middle between the two ends, a sliver of the art's middle
  assert(m1[1] == "TOPLEFT" and m1[2] == t.L and m1[3] == "TOPRIGHT" and m2[1] == "BOTTOMRIGHT" and m2[2] == t.R and m2[3] == "BOTTOMLEFT")
  assert(near(t.M._coords[1], 0.375 - 0.25 * 0.002) and near(t.M._coords[2], 0.375 + 0.25 * 0.002))
  local w = t._w
  assert(near(w, L.zoneW + 16), "the name plus 8 each side: " .. w)
  -- the group: tracking | 2 | pill | 2 | moon, centred
  local g = L.topGroup
  local tw = g.tw
  assert(near(g.x0 * 2 + g.w, 265), "centred")
  assert(near(L.isletX, g.x0 + tw + 2) and near(L.dielX - 10, L.isletX + w + 2), "2 each side")
  local cy = -(3.5 + 10)
  local tb = MinimapCluster.Tracking
  local tp = pt(tb)
  assert(tp[1] == "CENTER" and tp[2] == f and near(tp[5] * K(tb), cy) and near(tp[4] * K(tb), g.x0 + tw / 2), "tracking on the pill's middle")
  -- (test 5) in the badge's ring: the ring 20 across on the button's middle, its art cut to the sun's hole
  assert(near(tw, 20) and L.ringFrom:find("DielFrame"), tostring(L.ringFrom))
  assert(near(23 * K(tb.Button), 20 * (33 / 42) * 1.2 / (43 / 46)), "inside the ring")
  local ring = L.trackRing
  assert(ring._shown and near(ring._w, 20) and ring.t._tex == 4343 and pt(ring)[2] == f and near(pt(ring)[4], g.x0 + 10) and near(pt(ring)[5], cy))
  assert(TRACK_BG._masks and TRACK_ART._masks and #TRACK_ART._masks == 1, "cut to a circle (once)")
  L.PlaceChrome()
  assert(#TRACK_ART._masks == 1 and #TRACK_BG._masks == 1, "not masked twice")
  local mk = TRACK_ART._masks[1]
  assert(mk._tex:find("TempPortraitAlphaMask") and near(mk._w * tb.Button:GetEffectiveScale(), 20 * 33 / 42))
  -- (test 5) above the map's icons: the chrome a strata over the map's
  for _, x in ipairs({ t, tb, MinimapCluster.DielFrame, ring, MinimapCluster.ZoneTextButton }) do
    assert(x._strata == "MEDIUM", "over the map's icons")
  end
  local d = MinimapCluster.DielFrame
  assert(near(42 * K(d), 20) and near(pt(d)[5] * K(d), cy) and near(pt(d)[4] * K(d), L.dielX))
  -- N left where it is, under the pill
  local N = L.compass[1]
  assert(pt(N.text)[4] == 0 and near(pt(N.text)[5], 120.5), "N unmoved")
  local nTop = 3 + (129.5 - 120.5)
  assert(nTop > 3.5 and nTop < 23.5 and L.isletX < 132.5 and L.isletX + w > 132.5, "the pill covers N")
  Run(0.5)
  assert(tb._alpha == 1 and d._alpha == 1 and (t._alpha or 1) == 1)
  local z = MinimapCluster.ZoneTextButton
  assert(pt(z)[2] == t and z._alpha == 0 and z._level == (f._level or 2) + 4 and near(z._w, w))
  -- a long subzone: the pill widens until the group meets the corners' room, then the name is cut
  t.text.GetStringWidth = function() return 400 end
  MOCK.zone = "The Very Long Name Of A Subzone In Durotar"; MOCK.Fire("ZONE_CHANGED")
  assert(near(L.topGroup.x0, 3.5 + 4 + 22) and near(L.topGroup.w, 265 - 2 * 29.5), "clear of the corners: " .. L.topGroup.x0)
  assert(near(t.text._w, t._w - 16))
  t.text.GetStringWidth = nil
  MOCK.zone = "Durotar"; MOCK.Fire("ZONE_CHANGED")
  assert(near(t._w, w))
  -- no art on the add-on button: the zone plate's
  local ga = AddonCompartmentFrame.StateTexture.GetAtlas
  AddonCompartmentFrame.StateTexture.GetAtlas = nil
  MinimapCluster.ZoneTextButton.StateTexture.GetAtlas = function() return "test-addon-box" end
  L.art = nil; L.PlaceChrome()
  assert(L.artFrom:find("ZoneTextButton") and t.L._shown, L.artFrom)
  AddonCompartmentFrame.StateTexture.GetAtlas = ga; MinimapCluster.ZoneTextButton.StateTexture.GetAtlas = nil
  L.art = nil; L.PlaceChrome()
  assert(L.artFrom:find("AddonCompartmentFrame"))
end)

test("Hereabouts' gear: a slot inside our top-right corner, inset like the row, clear of the moon", function()
  local g = SiobiMinimap.SetGearSlot(true)
  assert(g == L.gearSlot and g._shown and near(g._w, 18))
  local p = pt(g)
  assert(p[1] == "CENTER" and p[2] == f and p[3] == "TOPRIGHT" and near(p[4], -(7.5 + 9)) and near(p[5], -(7.5 + 9)))
  assert(L.dielX + 10 < 265 - 7.5 - 18, "clear of the moon")
  assert(SiobiMinimap.SetGearSlot(false) == nil and not g._shown)
end)

test("the coordinates: gold, no box, bottom right on the bottom line (S's middle), in the count's size", function()
  local pc = MinimapCluster.MinimapContainer.PlayerCoords
  local text = pc.CoordText
  local c = pt(text)
  assert(c[1] == "RIGHT" and c[2] == Minimap and c[3] == "BOTTOMRIGHT")
  assert(near(c[4], -(0.5 + 4)) and near(c[5], 16 - 3), c[4] .. ", " .. c[5])
  assert(text._justifyH == "RIGHT" and text._color[1] == 1 and near(text._color[2], 0.82))
  assert(L.fontScreen and near(text._font[2] * text:GetEffectiveScale(), L.fontScreen), "the count's size on screen")
  assert(pc._level == (f._level or 2) + 3)
end)

test("the bottom left: the clock, the calendar, the add-on count, 3 apart (their visible boxes), 18 tall, on S's line, one border; one font size", function()
  local sl = L.slots
  assert(#sl == 3 and sl[1][1].b == TimeManagerClockButton and sl[2][1].b == GameTimeFrame and sl[3][1].b == AddonCompartmentFrame, "clock, calendar, count")
  for _, x in ipairs({ TimeManagerClockButton, GameTimeFrame, AddonCompartmentFrame }) do assert(x._strata == "MEDIUM") end
  -- one border: the count's art round the clock (filled), over the calendar (hollow: its own covered)
  local bc, bk = L.bezels.clock, L.bezels.cal
  assert(bc._shown and bc.p[9]._shown and bc.p[1]._tex == 4242 and near(bc._w, sl[1].w) and near(bc._h, 18), "round the clock")
  assert(pt(bc)[2] == f and near(pt(bc)[4], sl[1].x + sl[1].w / 2) and near(pt(bc)[5], 16) and bc._level == (f._level or 2) + 3)
  local H = 18 / (36 / 44)
  assert(near(bc.p[1]._w, 0.3 * H) and near(pt(bc.p[1])[4], -(H - 18) / 2) and near(bc.p[1]._coords[2], 0.25 + 0.25 * 0.3), "its corner")
  assert(bk._shown and not bk.p[9]._shown and near(bk._w, 18) and bk._level == (f._level or 2) + 6, "over the calendar, hollow: " .. tostring(bk._shown) .. " " .. tostring(bk._w) .. " " .. tostring(bk._level))
  assert(not L.bezels.fold._shown)
  assert(near(TimeManagerClockButton._w * K(TimeManagerClockButton), sl[1].w) and sl[1].w > 8 + 1, "the clock's text 4 in from its ends")
  assert(near(sl[1].x, 3.5 + 4))
  assert(near(sl[2].x, sl[1].x + sl[1].w + 3) and near(sl[3].x, sl[2].x + sl[2].w + 3), "3 apart")
  assert(near(sl[2].w, 18) and near(sl[3].w, 18), "the visible boxes, 18 each: " .. sl[2].w .. " " .. sl[3].w)
  local S = L.compass[3]
  assert(S.name == "S" and near(pt(S.text)[5], -(129.5 - 16 + 3)) and near(L.LineY(), 16), "S's middle: " .. L.LineY())
  for _, it in ipairs(L.items) do
    local p = pt(it.b)
    assert(p[1] == "CENTER" and p[2] == f and p[3] == "BOTTOMLEFT" and near(p[5] * K(it.b) + (it.dy or 0) * K(it.b), 16), "on the line")
  end
  assert(near(23 * K(GameTimeFrame), 18 / (44 / 46)), "calendar art 18")
  assert(near(TimeManagerClockButton._h * K(TimeManagerClockButton), 18), "clock 18")
  assert(L.rowEnd <= 265 / 2 - 14 + 1e-9, "S's room kept: " .. L.rowEnd)
  -- one size on screen: the count's (its button's own font left as it was)
  local acT = AddonCompartmentFrame.Text
  assert(acT._font[2] == 10 and near(L.fontScreen, 10 * acT:GetEffectiveScale()), "the count's, untouched")
  assert(near(TimeManagerClockTicker._font[2] * TimeManagerClockTicker:GetEffectiveScale(), L.fontScreen), "the clock's")
  local ct = MinimapCluster.MinimapContainer.PlayerCoords.CoordText
  assert(near(ct._font[2] * ct:GetEffectiveScale(), L.fontScreen), "the coordinates'")
  Run(0.5)
  assert(GameTimeFrame._alpha == 1 and TimeManagerClockButton._alpha == 1 and AddonCompartmentFrame._alpha == 1, "full alpha at rest")
  -- the queue eye (when queued) above the row, not on it
  QueueStatusButton = obj("QueueStatusButton"); QueueStatusButton.IsInDefaultPosition = function() return true end
  ns.Square.PlaceQueue()
  assert(near(pt(QueueStatusButton)[5], 16 - 3 + 9 + 2), tostring(pt(QueueStatusButton)[5]))
  QueueStatusButton = nil
  -- placed again: the same (scales measured, not compounded)
  local s1, f1 = GameTimeFrame._scale, TimeManagerClockTicker._font[2]
  MinimapCluster:UpdateMinimapConfig(); L.PlaceChrome(); L.PlaceChrome()
  assert(near(GameTimeFrame._scale, s1) and near(TimeManagerClockTicker._font[2], f1))
end)

test("Hereabouts' fold: a slot after the calendar's, 3 apart, 18 square; given back, the row closes up", function()
  local slot = SiobiMinimap.SetFoldSlot(true)
  assert(slot == L.slot and slot._shown and #L.slots == 4 and slot.siobiBezel and slot._strata == "MEDIUM")
  local bf = L.bezels.fold
  local k = L.shrink
  assert(bf._shown and bf.p[9]._shown and near(bf._w, 18 * k) and near(pt(bf)[4], L.slots[4].x + 9 * k) and bf._level == (f._level or 2) + 3, "the fold's border, under it")
  local s4 = L.slots[4]
  assert(near(s4.x, L.slots[3].x + L.slots[3].w + 3 * k) and near(slot._w, 18 * k) and near(slot._h, 18 * k))
  local p = pt(slot)
  assert(p[1] == "CENTER" and p[2] == f and p[3] == "BOTTOMLEFT" and near(p[4], s4.x + 9 * k) and near(p[5], 16))
  assert(SiobiMinimap.SetFoldSlot(true) == slot, "asked again: the same")
  assert(SiobiMinimap.SetFoldSlot(false) == nil and not slot._shown and #L.slots == 3 and not bf._shown)
end)

test("mail: beside the calendar in its slot while there's mail; too wide, the row shrinks before S", function()
  local mail = MinimapCluster.IndicatorFrame.MailFrame
  mail._shown = true
  L.PlaceChrome()
  assert(#L.slots == 3 and #L.slots[2] == 2 and L.slots[2][2].b == MinimapCluster.IndicatorFrame, #L.slots .. " " .. #L.slots[2])
  SiobiMinimap.SetFoldSlot(true)
  GameTimeFrame.StateTexture._w = 120
  L.PlaceChrome()
  assert(L.shrink < 1 and near(L.rowEnd, 265 / 2 - 14), L.shrink .. " " .. L.rowEnd)
  GameTimeFrame.StateTexture._w = 23
  mail._shown = false
  SiobiMinimap.SetFoldSlot(false)
  assert(#L.slots[2] == 1 and L.shrink == 1)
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
  local coordTop = -259 / 2 + (16 - 3) + 12 / 2
  assert(near(bottom, coordTop + 2), "just above the coordinates: " .. bottom)
  assert(ns.Custom.wheelSet and Minimap._scripts.OnMouseWheel)
  Minimap._scripts.OnMouseWheel(Minimap, 1); Minimap._scripts.OnMouseWheel(Minimap, 1); Minimap._scripts.OnMouseWheel(Minimap, -1)
  assert(MOCK.zoomed == 1)
end)

test("for Hereabouts (API 5): joined below, the frame stays square; no SetNameplate", function()
  assert(SiobiMinimap.SetNameplate == nil)
  SiobiMinimap.SetJoinedBelow(true)
  assert(L.Extra() == 0 and near(pt(f, 2)[5], -3) and near(MinimapCluster._h, 265))
  assert(pt(L.islet)[2] == f, "the pill stays inside our frame")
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

---------------------------------------------------------------------------
-- 1.3.0: the settings window and its choices
---------------------------------------------------------------------------
tinsert, tremove = table.insert, table.remove
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
UISpecialFrames = UISpecialFrames or {}
Settings = Settings or { RegisterCanvasLayoutCategory = function() return {} end, RegisterAddOnCategory = function() end }
UIParent = UIParent or obj("UIParent"); GameTooltip = GameTooltip or obj("GameTooltip")
MinimalSliderWithSteppersMixin = { Label = { Right = 2 }, Event = { OnValueChanged = "OnValueChanged" } }
MOCK.timers = {}
C_Timer = { After = function(t, fn) fn() end,
  NewTimer = function(t, fn) local h = { t = t, fn = fn }; h.Cancel = function() h.cancelled = true end; table.insert(MOCK.timers, h); return h end }
local noTip, labels, tips = {}, {}, {}
do
  local Rows = ns.UI.Rows
  ns.UI.Rows = function(...)
    local R = Rows(...)
    local Row = R.Row
    R.Row = function(self, label, tip, ...)
      if label ~= "" then labels[label] = (labels[label] or 0) + 1; tips[label] = tip end
      if label ~= "" and (tip == nil or tip == "") then noTip[#noTip + 1] = label end
      return Row(self, label, tip, ...)
    end
    return R
  end
end

test("1.3.0: /smm opens the settings window; every page builds, every row has a tooltip", function()
  PRINTS = {}
  SlashCmdList.SIOBIMINIMAP("")
  local w = SiobiMinimapOptionsWindow
  assert(w, "built")
  w.Refresh()
  for i = 1, 6 do w.Select(i) end
  assert(next(ns.errors) == nil, next(ns.errors))
  for _, line in ipairs(PRINTS) do assert(not line:find("failed"), line) end
  assert(#noTip == 0, "no tooltip: " .. table.concat(noTip, ", "))
  for _, l in ipairs({ "Square minimap", "Look", "Zone name", "Clock", "N, E, S, W", "Zoom buttons", "Colour", "Your colour",
    "Font", "Text size", "Decimals", "Zoom with the mouse wheel", "Zoom back out after", "Opacity", "Use Siobi Minimap" }) do
    assert(labels[l], l)
  end
end)

test("1.3.0: no \"the game's\" in the window: Blizzard (Default)", function()
  for l, t in pairs(tips) do
    assert(not (l .. (t or "")):lower():find("the game's", 1, true), l)
  end
  assert(tips["Font"]:find("Blizzard (Default)", 1, true) and tips["Decimals"]:find("Blizzard (Default)", 1, true))
end)

test("1.3.0: a part switched off is see-through and unclickable; back on, as it was", function()
  SiobiMinimapDB.show.clock = false; SiobiMinimapDB.show.count = false
  ns.Custom.Apply()
  assert(TimeManagerClockButton._alpha == 0 and AddonCompartmentFrame._alpha == 0)
  assert(ns.Custom.concealed[TimeManagerClockButton])
  SiobiMinimapDB.show.clock = true; SiobiMinimapDB.show.count = true
  ns.Custom.Apply(); Run(1)
  assert(TimeManagerClockButton._alpha == 1 and AddonCompartmentFrame._alpha == 1)
  assert(not ns.Custom.concealed[TimeManagerClockButton])
  assert(next(ns.errors) == nil, next(ns.errors))
end)

test("1.3.0: zoom buttons always / never / while hovered", function()
  assert(ns.Custom.ZoomK(0.4) == 0.4)
  SiobiMinimapDB.zoomButtons = "always"; assert(ns.Custom.ZoomK(0) == 1)
  SiobiMinimapDB.zoomButtons = "never"; assert(ns.Custom.ZoomK(1) == 0)
  SiobiMinimapDB.zoomButtons = "hover"
end)

test("1.3.0: the border: bronze as drawn, a colour of your own, your class's", function()
  assert(select(4, ns.Custom.BorderBase()) == false)
  SiobiMinimapDB.border = "custom"; SiobiMinimapDB.borderColor = { 0.2, 0.4, 0.6 }
  local r, g, b, grey = ns.Custom.BorderBase()
  assert(r == 0.2 and g == 0.4 and b == 0.6 and grey)
  UnitClass = function() return "Mage", "MAGE" end
  RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
  SiobiMinimapDB.border = "class"
  r = ns.Custom.BorderBase()
  assert(r == 0.25)
  B.Tint(1, 1, 1)
  assert(near(B.border.pieces.T._vc[1], 0.25), "the frame takes it: " .. tostring(B.border.pieces.T._vc[1]) .. " " .. tostring(B.made[B.border]))
  SiobiMinimapDB.border = "bronze"; B.Tint(1, 1, 1)
  assert(near(B.border.pieces.T._vc[1], 1))
end)

test("1.3.0: text: a face and a size; a font that can't be loaded falls back", function()
  SiobiMinimapDB.font = "Fonts\\ARIALN.TTF"; SiobiMinimapDB.zoneSize = 18
  ns.Custom.Apply()
  assert(L.islet.text._font[1] == "Fonts\\ARIALN.TTF" and L.islet.text._font[2] == 18, tostring(L.islet.text._font[1]))
  local fs = obj(); fs.SetFont = function(s, p, z) if p == "bad" then error("no") end; s._font = { p, z } end
  assert(ns.Custom.SetFont(fs, "bad", 12, "", "Fonts\\FRIZQT__.TTF") == false and fs._font[1] == "Fonts\\FRIZQT__.TTF")
  SiobiMinimapDB.font = ""; SiobiMinimapDB.zoneSize = 14
  ns.Custom.Apply()
end)

test("1.3.0: the coordinates' decimals: written again from the player's position; Blizzard (Default) leaves them", function()
  local pos = { GetXY = function() return 0.45312, 0.62071 end }
  C_Map = { GetBestMapForUnit = function() return 1411 end, GetPlayerMapPosition = function() return pos end }
  local text = MinimapCluster.MinimapContainer.PlayerCoords.CoordText
  ns.Custom.HookCoords()
  SiobiMinimapDB.coordDecimals = 1
  text:SetText("45.31, 62.07")
  assert(text._text == "45.3, 62.1", tostring(text._text))
  SiobiMinimapDB.coordDecimals = -1
  text:SetText("45.31, 62.07")
  assert(text._text == "45.31, 62.07")
end)

test("1.3.0: the wheel switch, zooming back out after a while, opacity", function()
  SiobiMinimapDB.wheelZoom = false; ns.Custom.Apply()
  local z = MOCK.zoomed
  Minimap._scripts.OnMouseWheel(Minimap, 1)
  assert(MOCK.zoomed == z, "off: the wheel does nothing")
  SiobiMinimapDB.wheelZoom = true; ns.Custom.Apply()
  SiobiMinimapDB.autoZoom = 10
  MOCK.timers = {}
  Minimap:SetZoom(3)
  local t = MOCK.timers[#MOCK.timers]
  assert(t and t.t == 10, "a timer")
  local seen
  hooksecurefunc(Minimap, "SetZoom", function(_, l) seen = l end)
  t.fn()
  assert(seen == 0, "zoomed back out")
  SiobiMinimapDB.autoZoom = 0
  SiobiMinimapDB.opacity = 0.5; ns.Custom.Apply()
  assert(Minimap._alpha == 0.5)
  SiobiMinimapDB.opacity = 1; ns.Custom.Apply()
  assert(Minimap._alpha == 1)
  assert(next(ns.errors) == nil, next(ns.errors))
end)

test("1.3.0: compatibility: nothing else on, Siobi Minimap in use; /smm compat says so", function()
  PRINTS = {}
  SlashCmdList.SIOBIMINIMAP("compat")
  assert(PRINTS[#PRINTS]:find("Siobi Minimap is in use", 1, true), PRINTS[#PRINTS])
end)

io.write(format("\n%d passed, %d failed\n", passed, failed))
if failed > 0 then os.exit(1) end
