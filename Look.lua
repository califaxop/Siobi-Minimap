-- (1.2.0) The frame look (SiobiMinimapDB.look "frame", the default; /smm look header for 1.1.0's).
-- The minimap as a map window in the player frame's bronze: the map fills the frame; joined below, the
-- frame's own bottom band is the seam (Hereabouts' sections start right under it).
-- Inside the border, against its top: one group, the tracking button, the zone's name on a pill cut
-- from the add-on button's own art, the sun / moon (over N, which stays in the lip underneath).
-- Along the bottom, on S's line: the clock, the calendar (mail beside it), the add-on count (each in
-- the count's border, test 5), and
-- Hereabouts' fold button when it asks for the slot (SetFoldSlot) at the left; the coordinates at the
-- right, the zoom buttons over them while the cursor is on the map. Hereabouts' gear can have a slot
-- inside the top-right corner (SetGearSlot). The count, the clock and the coordinates share one font
-- size (the count's). Nothing of Blizzard's is reparented: frames are anchored across, corrected by
-- their effective scales, and placed again from the same hooks as the header (Square.lua). The
-- header look never runs any of this.
local _, ns = ...
local L = {}
ns.Look = L
L.on = false

local B = ns.Border
local WHITE = "Interface\\Buttons\\WHITE8X8"
local BRONZE = B.BRONZE
local HOVER = { 1, 0.86, 0.5 }    -- the border, lit
local TINT = 0.5                  -- how far toward it while hovered (0: no tint)
local ROW = 18                    -- the bottom row: each button this tall (its art)
local GAP = 3                     -- between the row's slots, their visible boxes (test 6: 3, was 4) (the count, the clock, the calendar's, the fold)
local SUB_GAP = 1                 -- mail, beside the calendar in its slot
local S_ROOM = 28                 -- kept clear at the bottom's middle, for S
local ISLET_H = 20                -- the zone's pill, tall (its art's visible box); the icons beside it too
local ISLET_PAD = 8               -- the name in from the pill's ends
local ISLET_GAP = 2               -- the icons against the pill
local ISLET_FILL = 0.92           -- (test 6) the pill's backing, near opaque: the map's icons never show through
local ISLET_INSET = 2             -- the backing in from the art's visible box (under its rim)
local CORNER_ROOM = ROW + 4       -- kept clear in the top corners (Hereabouts' gear) beside the group
local FADE = 0.15                 -- seconds for the zoom buttons to fade in (and out)
local LEAVE = 0.25                -- the cursor gone this long before they fade (map to clock: no flicker)
local LETTER = 9                  -- the compass letters' size
local LETTER_A = 0.9
local LIP = 4                     -- the letters, in from the bronze
local TICK = 3                    -- each letter's tick, on its inward side
local ZONE = { 0.91, 0.77, 0.47 } -- the title's colour (Hereabouts' zone colour)
local GOLD = { 1, 0.82, 0 }       -- the coordinates'
local ZONE_SIZE = 14              -- the zone's font size
local COORD_SIZE = 11             -- the coordinates' font size
local COORD_H = 12                -- their line, tall (the zoom buttons sit above it)
local S_LIFT = 4                  -- S (and the lip's bottom) this much higher: clear of the bottom band
local EDGE = 0.3                  -- (test 5) the row's border: its corners this much of the count's art
local CLOCK_PAD = 4               -- the clock's text in from its border's ends
local RING_INNER = 33 / 42        -- the day / night badge's sun inside its ring (when only the ring is found)
local TRACK_ART = 1.2             -- the tracking button's art, past the ring's hole (its own edge cut off)
local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
-- (1.3.0 test 2) your UI's look (Style.lua, Border.lua B.KINDS): EllesmereUI Style and Classic WoW UI
-- draw the pill and the row's borders as their own boxes (a flat box in a 1 unit black line; the
-- tooltip's tile in its border) instead of Forever's art, and colour the text and letters their way;
-- FlareUI's look tints Forever's art as FlareUI's minimap does (MM.ART_TINT)
local BOXES = {
  flat = { fill = { 0.103, 0.095, 0.088, 0.92 }, edge = { 0, 0, 0 }, inset = 1, text = { 1, 1, 1 }, letter = { 0.8, 0.8, 0.8 } },
  classic = { file = "Interface\\Tooltips\\UI-Tooltip-Background", fill = { 0.09, 0.09, 0.19, 0.92 }, edge = { 1, 1, 1 }, inset = 3,
    text = { 1, 0.82, 0 }, letter = { 1, 0.82, 0 } },
}
local ART_TINT = { bronze = { 0.88, 0.80, 0.66 }, edge = { 0.88, 0.80, 0.66 } }
local function Box() return BOXES[B.kind] end
-- a box of the look's drawn on the frame itself (its own pieces, Border.lua, and a fill under them;
-- the frame's text above both); hollow: no fill
local function PaintBox(z, hollow)
  local bx = Box()
  if not bx then return false end
  if not z.box then
    local ok, o = pcall(B.MakeKind, z, B.kind)
    if not (ok and o) then return false end
    z.box = o
    z.boxFill = z:CreateTexture(nil, "BACKGROUND")
    z.boxFill:SetPoint("TOPLEFT", bx.inset, -bx.inset)
    z.boxFill:SetPoint("BOTTOMRIGHT", -bx.inset, bx.inset)
    if bx.file then z.boxFill:SetTexture(bx.file) else z.boxFill:SetTexture(WHITE) end
    for _, t in pairs(o.pieces) do t:SetVertexColor(bx.edge[1], bx.edge[2], bx.edge[3]) end
  end
  z.boxFill:SetVertexColor(bx.fill[1], bx.fill[2], bx.fill[3], bx.fill[4])
  z.boxFill:SetShown(not hollow)
  for _, t in pairs(z.box.pieces) do t:Show() end
  return true
end
local function TintArt(list)
  local c = ART_TINT[B.kind]
  if not c then return end
  for _, x in ipairs(list) do x:SetVertexColor(c[1], c[2], c[3]) end
end
L.ROW, L.TINT, L.ISLET_H = ROW, TINT, ISLET_H

-- (test 5) the chrome one strata above the map and its icons (pins, party, quest marks are the map's
-- children): the zone, the buttons and the coordinates are never covered
local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4 }
local STRATA_NAMES = { "BACKGROUND", "LOW", "MEDIUM", "HIGH" }
function L.Strata()
  local i = 2
  for _, x in ipairs({ _G.Minimap, B.frame, MinimapCluster }) do
    local st = x and x.GetFrameStrata and x:GetFrameStrata()
    if st and STRATA[st] then i = math.max(i, STRATA[st]) end
  end
  return STRATA_NAMES[math.min(i + 1, 4)]
end
local function Lift(fr, level)
  if fr.SetFrameStrata then fr:SetFrameStrata(L.strata) end
  fr:SetFrameLevel(level)
end

local function Eff(r)
  if not (r and r.GetEffectiveScale) then return 1 end
  local ok, e = pcall(r.GetEffectiveScale, r)
  return (ok and type(e) == "number" and e > 0) and e or 1
end
-- a texture's or a font string's: its own if the client says, else its frame's
local function REff(r)
  if r and r.GetEffectiveScale then
    local ok, e = pcall(r.GetEffectiveScale, r)
    if ok and type(e) == "number" and e > 0 then return e end
  end
  local p = r and r.GetParent and r:GetParent()
  return Eff(p)
end
local function Num(v) return (type(v) == "number" and v > 0) and v or nil end
local function Crisp(t)
  if t.SetSnapToPixelGrid then pcall(t.SetSnapToPixelGrid, t, false) end
  if t.SetTexelSnappingBias then pcall(t.SetTexelSnappingBias, t, 0) end
end
-- Hereabouts' headings' font: the quest tracker's header (the first readable one)
local function HeaderFont()
  for _, n in ipairs({ "ObjectiveTrackerHeaderFont", "GameFontNormalMed2", "GameFontNormal" }) do
    local f = _G[n]
    if f and f.GetFont then
      local ok, path, size = pcall(f.GetFont, f)
      if ok and type(path) == "string" and type(size) == "number" and size >= 8 then return f end
    end
  end
  return _G.GameFontNormal
end
local function Coords()
  local c = MinimapCluster and MinimapCluster.MinimapContainer
  local pc = c and c.PlayerCoords
  return pc, pc and type(pc.CoordText) == "table" and pc.CoordText or nil
end

---------------------------------------------------------------------------
-- The frame: square round the map, always (no row of our own under it)
---------------------------------------------------------------------------
function L.Extra() return 0 end

function L.AnchorFrame()
  local f, m = B.frame, _G.Minimap
  if not (f and m) then return end
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", m, "TOPLEFT", -ns.INSET, ns.INSET)
  f:SetPoint("BOTTOMRIGHT", m, "BOTTOMRIGHT", ns.INSET, -ns.INSET)
end

function L.OnJoined()
  L.AnchorFrame()
  L.PlaceSeam()
  if ns.Square.applied then ns.Square.FitCluster() end
end

---------------------------------------------------------------------------
-- Compass: N, E, S and W in the lip, each with a 1 px tick on its inward side. With "rotate minimap"
-- on, they slide along the lip to where each direction is (the driver, below).
---------------------------------------------------------------------------
local DIRS = { { "N", 0 }, { "E", 90 }, { "S", 180 }, { "W", 270 } }
local function MakeCompass(f)
  local path = "Fonts\\FRIZQT__.TTF"
  local g = _G.GameFontNormal
  if g and g.GetFont then local p = g:GetFont(); if type(p) == "string" then path = p end end
  L.compass = {}
  for _, d in ipairs(DIRS) do
    local t = f:CreateFontString(nil, "OVERLAY")
    t:SetFont(path, LETTER, "")
    t:SetShadowOffset(1, -1); t:SetShadowColor(0, 0, 0, 0.9)
    local lc = Box() and Box().letter or BRONZE
    t:SetTextColor(lc[1], lc[2], lc[3], LETTER_A)
    t:SetText(d[1])
    local tick = f:CreateTexture(nil, "OVERLAY")
    tick:SetTexture(WHITE)
    tick:SetVertexColor(lc[1], lc[2], lc[3], LETTER_A)
    Crisp(tick)
    L.compass[#L.compass + 1] = { text = t, tick = tick, a = math.rad(d[2]), name = d[1] }
  end
end

-- rot: where north is on screen, clockwise from up (radians); nil: fixed, N at the top
function L.PlaceCompass(rot)
  local m = _G.Minimap
  if not (m and L.compass) then return end
  local half = LETTER / 2
  local edge = (ns.LINE - ns.INSET) + LIP + half          -- a letter's middle, in from the map's edge
  local hx, hy = ns.MAP / 2 - edge, ns.MAP / 2 - edge
  local hyB = hy - S_LIFT                                   -- (the bottom: S clear of the bottom band)
  -- (on a map too small to keep them off the player arrow in its middle: none)
  local show = hx > 24 and hyB > 24 and ns.Custom.Show("compass")
  L.compassShown = show
  for _, c in ipairs(L.compass) do
    c.text:SetShown(show)
    local a = c.a + (rot or 0)
    local vx, vy = math.sin(a), math.cos(a)
    if math.abs(vx) < 1e-9 then vx = 0 end
    if math.abs(vy) < 1e-9 then vy = 0 end
    -- where the ray from the middle meets the lip's inner rectangle
    local tx = vx ~= 0 and hx / math.abs(vx) or math.huge
    local ty = vy ~= 0 and (vy > 0 and hy or hyB) / math.abs(vy) or math.huge
    local t = math.min(tx, ty)
    local x, y = vx * t, vy * t
    c.x, c.y = x, y
    c.text:ClearAllPoints()
    c.text:SetPoint("CENTER", m, "CENTER", x, y)
    local d = half + 1 + TICK / 2
    c.tick:ClearAllPoints()
    c.tick:SetPoint("CENTER", m, "CENTER", x - vx * d, y - vy * d)
    local spin = c.tick.SetRotation
    if rot == nil then
      if vx == 0 then c.tick:SetSize(1, TICK) else c.tick:SetSize(TICK, 1) end
      if spin then pcall(spin, c.tick, 0) end
      c.tick:SetShown(show)
    elseif spin then
      c.tick:SetSize(1, TICK)
      pcall(spin, c.tick, -a)
      c.tick:SetShown(show)
    else
      c.tick:SetShown(false)   -- (no way to turn it with the letter)
    end
  end
end

local function Rotating()
  return GetCVar and GetCVar("rotateMinimap") == "1" and type(GetPlayerFacing) == "function"
end

---------------------------------------------------------------------------
-- (test 7) The seam: with a list joined below, our bottom corners go (the sides run on into it) and
-- the map ends on the frame's own bottom band, the player frame's piece (Border.lua), stretched
-- between the side bands, its band at our bottom edge. Not joined: our full border is there already.
local function MakeSeam(f)
  local t, h = B.SeamPiece(f)
  L.seam, L.seamH = t, h
  L.seamObj = { pieces = { S = t }, base = B.border and B.border.base }   -- (tinted with the border on hover)
  B.made[L.seamObj] = true
  t:Hide()
end
function L.PlaceSeam()
  local t, f = L.seam, B.frame
  if not (t and f) then return end
  t:ClearAllPoints()
  t:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", ns.LINE, 0)
  t:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -ns.LINE, 0)
  t:SetHeight(L.seamH)
  t:SetShown(B.joined and true or false)
end

---------------------------------------------------------------------------
-- The pill: the zone's name on the add-on count button's own art widened (its round ends cut from
-- it, its middle stretched), inside the border against its top, over N (which stays in the lip,
-- underneath). Only as wide as the name; a long subzone widens it until it would meet the icons,
-- then the name is cut short. Blizzard's zone button lies over it (invisible): a click opens the
-- map, its tooltip has the whole name. The art is read from the button at run time (no names
-- assumed): its atlas, else its file and coordinates; else the zone plate's (ZoneTextButton).
---------------------------------------------------------------------------
function L.IsletTop() return ns.LINE end
local function ArtOf(tex, fill, from)
  if type(tex) ~= "table" then return nil end
  local aw, ah = Num(tex.GetWidth and tex:GetWidth()), Num(tex.GetHeight and tex:GetHeight())
  local asp = (aw and ah) and aw / ah or 1
  if tex.GetAtlas then
    local ok, a = pcall(tex.GetAtlas, tex)
    if ok and type(a) == "string" and a ~= "" then
      local file, l, r, t, b = B.AtlasBox(a)
      if file then return { file = file, l = l, r = r, t = t, b = b, asp = asp, fill = fill, from = from .. " (" .. a .. ")" } end
    end
  end
  if tex.GetTexture then
    local ok, file = pcall(tex.GetTexture, tex)
    if ok and file and file ~= "" then
      local c = { pcall(tex.GetTexCoord, tex) }
      local l, t, b, r = 0, 0, 1, 1
      if c[1] and type(c[9]) == "number" then l, t, b, r = c[2], c[3], c[5], c[8] end
      return { file = file, l = l, r = r, t = t, b = b, asp = asp, fill = fill, from = from .. " (" .. tostring(file) .. ")" }
    end
  end
  return nil
end
local function IsletArt()
  local ac = _G.AddonCompartmentFrame
  local art = ac and ArtOf(ac.StateTexture, 36 / 44, "AddonCompartmentFrame")
  local zb = MinimapCluster and MinimapCluster.ZoneTextButton
  art = art or (zb and ArtOf(zb.StateTexture, 1, "ZoneTextButton"))
  return art
end
local function MakeIslet(f)
  local t = CreateFrame("Frame", "SiobiMinimapIslet", f)
  t:SetFrameLevel(f:GetFrameLevel() + 3)      -- (over N, our frame's own letter)
  t:SetHeight(ISLET_H)
  t.L, t.M, t.R = t:CreateTexture(nil, "BORDER"), t:CreateTexture(nil, "BORDER"), t:CreateTexture(nil, "BORDER")
  t.fill = t:CreateTexture(nil, "BACKGROUND")
  t.fill:SetPoint("TOPLEFT", ISLET_INSET, -ISLET_INSET); t.fill:SetPoint("BOTTOMRIGHT", -ISLET_INSET, ISLET_INSET)
  t.fill:SetColorTexture(0.02, 0.02, 0.02, ISLET_FILL)
  t.text = t:CreateFontString(nil, "OVERLAY")
  local path, flags = "Fonts\\FRIZQT__.TTF", ""
  local hf = HeaderFont()
  if hf and hf.GetFont then local p, _, fl = hf:GetFont(); if type(p) == "string" then path, flags = p, fl or "" end end
  t.basePath, t.baseFlags = path, flags
  t.text:SetFont(path, ZONE_SIZE, flags)
  t.text:SetShadowOffset(1, -1); t.text:SetShadowColor(0, 0, 0, 0.9)
  t.text:SetJustifyH("CENTER")
  t.text:SetWordWrap(false)
  local zc = Box() and Box().text or ZONE
  t.text:SetTextColor(zc[1], zc[2], zc[3])
  t.text:SetPoint("CENTER", t, "CENTER", 0, 0)
  L.islet = t
end
-- the pill's art laid on its edges; the narrowest it can be (its two ends' boxes)
local function PaintIslet(t)
  if Box() and PaintBox(t) then
    t.L:Hide(); t.M:Hide(); t.R:Hide(); t.fill:Hide()
    L.artFrom = B.kind .. " box"
    L.art = L.art or IsletArt()             -- (not drawn; kept for the probe)
    return 2 * ISLET_PAD
  end
  local art = L.art or IsletArt()
  L.art = art
  L.artFrom = art and art.from or "none: a plain plate"
  if not art then
    t.L:Hide(); t.M:Hide(); t.R:Hide(); t.fill:Show()
    return ISLET_H
  end
  t.fill:Show()                                -- (under the art: its middle lets the map through)
  local H = ISLET_H / art.fill                 -- the whole art, tall (its box ISLET_H)
  local m = (H - ISLET_H) / 2                  -- its see-through margin, each side
  local cw = art.asp * H / 2                   -- an end: half the art
  local mid = art.l + (art.r - art.l) / 2
  local e = (art.r - art.l) * 0.002
  for _, x in ipairs({ t.L, t.M, t.R }) do x:SetTexture(art.file); x:Show(); x:ClearAllPoints() end
  t.L:SetTexCoord(art.l, mid, art.t, art.b); t.L:SetSize(cw, H)
  t.L:SetPoint("TOPLEFT", t, "TOPLEFT", -m, m)
  t.R:SetTexCoord(mid, art.r, art.t, art.b); t.R:SetSize(cw, H)
  t.R:SetPoint("TOPRIGHT", t, "TOPRIGHT", m, m)
  t.M:SetTexCoord(mid - e, mid + e, art.t, art.b)
  t.M:SetPoint("TOPLEFT", t.L, "TOPRIGHT", 0, 0)
  t.M:SetPoint("BOTTOMRIGHT", t.R, "BOTTOMLEFT", 0, 0)
  TintArt({ t.L, t.M, t.R })
  return 2 * (cw - m)
end

-- (test 5) the bottom row's border, the same round each button: the count's art (the pill's), in nine:
-- corners EDGE of the art, the edges and the middle stretched; `hollow` leaves the middle out (laid
-- over the calendar, it covers the calendar's own border). The count is that art already.
local function MakeBezel(f, name)
  local z = CreateFrame("Frame", name, f)
  z.p = {}
  for i = 1, 9 do z.p[i] = z:CreateTexture(nil, "BORDER") end
  z:Hide()
  return z
end
local function PaintBezel(z, w, h, hollow)
  if Box() then
    z:SetSize(w, h)
    if PaintBox(z, hollow) then
      for i = 1, 9 do z.p[i]:Hide() end
      z:Show()
      return true
    end
  end
  local art = L.art
  if not art then z:Hide(); return false end
  local H = h / art.fill
  local W = H * art.asp
  local my, mx = (H - h) / 2, (W - W * art.fill) / 2
  local cy, cx = EDGE * H, EDGE * W
  local du, dv = (art.r - art.l) * EDGE, (art.b - art.t) * EDGE
  local u1, u2, v1, v2 = art.l + du, art.r - du, art.t + dv, art.b - dv
  local p = z.p
  for i = 1, 9 do p[i]:SetTexture(art.file); p[i]:ClearAllPoints(); p[i]:Show() end
  z:SetSize(w, h)
  -- corners: 1 TL, 2 TR, 3 BL, 4 BR
  p[1]:SetSize(cx, cy); p[1]:SetPoint("TOPLEFT", z, "TOPLEFT", -mx, my); p[1]:SetTexCoord(art.l, u1, art.t, v1)
  p[2]:SetSize(cx, cy); p[2]:SetPoint("TOPRIGHT", z, "TOPRIGHT", mx, my); p[2]:SetTexCoord(u2, art.r, art.t, v1)
  p[3]:SetSize(cx, cy); p[3]:SetPoint("BOTTOMLEFT", z, "BOTTOMLEFT", -mx, -my); p[3]:SetTexCoord(art.l, u1, v2, art.b)
  p[4]:SetSize(cx, cy); p[4]:SetPoint("BOTTOMRIGHT", z, "BOTTOMRIGHT", mx, -my); p[4]:SetTexCoord(u2, art.r, v2, art.b)
  -- edges: 5 top, 6 bottom, 7 left, 8 right; 9 the middle
  local function span(t, a, pa, b, pb, l, r, tp, bt)
    t:SetPoint("TOPLEFT", a, pa); t:SetPoint("BOTTOMRIGHT", b, pb); t:SetTexCoord(l, r, tp, bt)
  end
  span(p[5], p[1], "TOPRIGHT", p[2], "BOTTOMLEFT", u1, u2, art.t, v1)
  span(p[6], p[3], "TOPRIGHT", p[4], "BOTTOMLEFT", u1, u2, v2, art.b)
  span(p[7], p[1], "BOTTOMLEFT", p[3], "TOPRIGHT", art.l, u1, v1, v2)
  span(p[8], p[2], "BOTTOMLEFT", p[4], "TOPRIGHT", u2, art.r, v1, v2)
  span(p[9], p[1], "BOTTOMRIGHT", p[4], "TOPLEFT", u1, u2, v1, v2)
  p[9]:SetShown(not hollow)
  TintArt(p)
  z:Show()
  return true
end
-- a bezel round an item placed at (cx, cy) from our bottom left, w x h in our units
local function Bezel(f, key, cx, cy, w, h, hollow, level)
  local z = L.bezels[key]
  if not PaintBezel(z, w, h, hollow) then return end
  z:ClearAllPoints()
  z:SetPoint("CENTER", f, "BOTTOMLEFT", cx, cy)
  Lift(z, level)
end

-- (test 5) the tracking button in the day / night badge's ring: the ring read from the badge at run
-- time (its widest texture; the next widest, the sun, gives the hole), the button's own art cut to a
-- circle inside it. Not found: the button as it is.
local function DielRing()
  local d = MinimapCluster and MinimapCluster.DielFrame
  if not (d and d.GetRegions) then return nil end
  local list = {}
  local function scan(fr) for _, r in ipairs({ fr:GetRegions() }) do list[#list + 1] = r end end
  scan(d)
  if d.GetChildren then
    for _, c in ipairs({ d:GetChildren() }) do if type(c) == "table" and c.GetRegions then scan(c) end end
  end
  local best, second, bw, sw = nil, nil, 0, 0
  for _, r in ipairs(list) do
    if type(r) == "table" and r.GetObjectType and r:GetObjectType() == "Texture" then
      local w = Num(r:GetWidth()) or 0
      if w > bw then second, sw, best, bw = best, bw, r, w
      elseif w > sw then second, sw = r, w end
    end
  end
  local art = best and bw > 0 and ArtOf(best, 1, "DielFrame") or nil
  if not art then return nil end
  art.inner = (second and sw > 0 and sw < bw) and sw / bw or RING_INNER
  art.size = math.min(1, bw / (Num(d:GetWidth()) or bw))
  return art
end
local function RingTracking(f, fe, track, cx, cy, d, level)
  local ring, z = L.ring, L.trackRing
  z.t:SetTexture(ring.file); z.t:SetTexCoord(ring.l, ring.r, ring.t, ring.b)
  z:SetSize(d, d)
  z:ClearAllPoints()
  z:SetPoint("CENTER", f, "TOPLEFT", cx, cy)
  Lift(z, level + 2)
  z:Show()
  local hole = d * ring.inner
  L.trackMasks = L.trackMasks or {}
  for _, fr in ipairs({ track.b, track.art }) do
    if fr and fr.CreateMaskTexture and fr.GetRegions then
      local mk = L.trackMasks[fr]
      if not mk then
        mk = fr:CreateMaskTexture()
        mk:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mk.done = {}
        L.trackMasks[fr] = mk
      end
      local k = fe / Eff(fr)
      mk:SetSize(hole * k, hole * k)
      mk:ClearAllPoints()
      mk:SetPoint("CENTER", track.art, "CENTER", 0, 0)
      for _, r in ipairs({ fr:GetRegions() }) do
        if type(r) == "table" and r ~= mk and r.AddMaskTexture and not mk.done[r]
          and r.GetObjectType and r:GetObjectType() == "Texture" then
          mk.done[r] = true
          r:AddMaskTexture(mk)
        end
      end
    end
  end
end

function L.UpdateZone()
  local t = L.islet
  if not t then return end
  local z = (GetMinimapZoneText and GetMinimapZoneText()) or (GetRealZoneText and GetRealZoneText()) or ""
  t.text:SetText(z)
  t.text:SetWidth(0)
  L.zoneW = Num(t.text:GetStringWidth()) or 80
  if L.on and B.frame then L.PlaceChrome() end
end

---------------------------------------------------------------------------
-- The bottom line: S's middle (in the lip, clear of the bottom band). The row at the left and the
-- coordinates at the right share it.
---------------------------------------------------------------------------
function L.LineY()   -- from our frame's bottom
  return ns.INSET + (ns.LINE - ns.INSET) + LIP + LETTER / 2 + S_LIFT
end

---------------------------------------------------------------------------
-- The coordinates: Blizzard's text (it still writes it), gold, no box, in the bottom right on the
-- bottom line, in the count's font size (the zoom buttons over them, while hovered)
---------------------------------------------------------------------------
function L.PlaceCoords()
  local f, m = B.frame, _G.Minimap
  local pc, text = Coords()
  if not (f and m and pc and text) then return end
  ns.Custom.Conceal(pc, not ns.Custom.Show("coords"))
  local k = Eff(m) / REff(text)
  local lip = ns.LINE - ns.INSET
  text:ClearAllPoints()
  text:SetPoint("RIGHT", m, "BOTTOMRIGHT", -(lip + ns.PAD) * k, (L.LineY() - ns.INSET) * k)
  if text.SetJustifyH then text:SetJustifyH("RIGHT") end
  if text.GetFont and text.SetFont then
    local path, _, flags = text:GetFont()
    L.coordFont = L.coordFont or path
    local size = L.fontScreen and L.fontScreen / REff(text) or COORD_SIZE
    if path then ns.Custom.SetFont(text, ns.Custom.Face(L.coordFont), size, flags or "", L.coordFont) end
  end
  if text.SetShadowOffset then text:SetShadowOffset(1, -1); text:SetShadowColor(0, 0, 0, 1) end
  text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
  if pc.SetFrameStrata then pc:SetFrameStrata(L.strata or f:GetFrameStrata() or "LOW") end
  pc:SetFrameLevel(f:GetFrameLevel() + 3)
end
-- (Square.lua) how far above their corner spot: the zoom buttons over the coordinates; the queue
-- eye over the row
function L.ZoomLift() return (L.LineY() - ns.INSET) + COORD_H / 2 + 2 - ((ns.LINE - ns.INSET) + ns.PAD) end
function L.QueueLift() return (L.LineY() - ns.INSET) + ROW / 2 + 2 - ((ns.LINE - ns.INSET) + ns.PAD) end

---------------------------------------------------------------------------
-- The buttons. Each is scaled so its own art is `tall` on screen (in our frame's units), anchored
-- across by its middle, corrected by the scales.
---------------------------------------------------------------------------
local COMPARTMENT_TEXT_X, COMPARTMENT_TEXT_Y = 0.3, 0.5   -- "14" on its art's box (Square.lua's)
local function Shown(b) return b and (not b.IsShown or b:IsShown()) end
local function Compartment()
  local ac = _G.AddonCompartmentFrame
  if not Shown(ac) then return nil end
  -- its art centred in it (Blizzard's sits off), the count on the art's box
  for _, key in ipairs({ "StateTexture", "AddTexture" }) do
    local tx = ac[key]
    if type(tx) == "table" and tx.ClearAllPoints then tx:ClearAllPoints(); tx:SetPoint("CENTER") end
  end
  local tx = type(ac.Text) == "table" and ac.Text or nil
  if tx and tx.ClearAllPoints then tx:ClearAllPoints(); tx:SetPoint("CENTER", ac, "CENTER", COMPARTMENT_TEXT_X, COMPARTMENT_TEXT_Y) end
  return { b = ac, art = ac, fill = 36 / 44 }
end
local function Mail()
  local ind = type(MinimapCluster.IndicatorFrame) == "table" and MinimapCluster.IndicatorFrame or nil
  local mail = ind and type(ind.MailFrame) == "table" and ind.MailFrame or nil
  return ind, (mail and mail.IsShown and mail:IsShown()) and { b = ind, art = mail, fill = 1 } or nil
end

-- an item's art, in our frame's units, and how much bigger it should be (its art `tall` on screen)
local function Measure(it, fe, tall)
  local b, art = it.b, it.art or it.b
  local aw, ah = Num(art.GetWidth and art:GetWidth()), Num(art.GetHeight and art:GetHeight())
  if not (aw and ah) then art = b; aw, ah = Num(b:GetWidth()), Num(b:GetHeight()) end
  aw, ah = aw or 23, ah or 23
  local be = Eff(b)
  local ae = art == b and be or REff(art)
  local hf = ah * ae / fe
  it.r = (tall / (it.fill or 1)) / hf
  it.w = aw * ae / fe * it.r
  -- the art's middle off the button's, in the button's own units (kept when it's scaled)
  it.dx, it.dy = 0, 0
  if art ~= b and art.GetCenter and b.GetCenter then
    local ax, ay = art:GetCenter()
    local bx, by = b:GetCenter()
    if ax and ay and bx and by then it.dx, it.dy = (ax * ae - bx * be) / be, (ay * ae - by * be) / be end
  end
end

-- the clock: its own text (Blizzard's font), the button sized to it
local function ClockText(t) return ((t or ""):gsub("%d", "0")) end
local function MeasureClock(it, fe)
  local clock, ticker = it.b, _G.TimeManagerClockTicker
  L.clockScale = L.clockScale or Num(clock:GetScale()) or 1
  clock:SetScale(L.clockScale)
  local ce = Eff(clock)
  local tw = 30
  if ticker and ticker.GetFont then
    local path, size, flags = ticker:GetFont()
    local f = B.frame
    if path and size and f then
      L.measure = L.measure or f:CreateFontString(nil, "OVERLAY")
      L.measure:SetAlpha(0)
      L.measure:SetFont(path, size, flags or "")
      L.clockText = ClockText(ticker.GetText and ticker:GetText() or "00:00")
      if L.clockText == "" then L.clockText = "00:00" end
      L.measure:SetText(L.clockText)
      tw = Num(L.measure:GetStringWidth()) or tw
    end
  end
  it.ownW = tw + 2 * CLOCK_PAD * fe / ce
  it.ownH = ROW * fe / ce
  it.w = it.ownW * ce / fe
  it.r, it.dx, it.dy = 1, 0, 0
end

-- placed: its middle at (cx, cy) in our frame's units from `corner` (y up), `s` times its measure
local function Put(f, it, corner, cx, cy, s, level)
  local b = it.b
  if it.clock then
    b:SetScale(L.clockScale * s)
    b:SetSize(it.ownW, it.ownH)
    local ticker = _G.TimeManagerClockTicker
    if ticker and ticker.ClearAllPoints then ticker:ClearAllPoints(); ticker:SetPoint("CENTER", b, "CENTER", 0, 0) end
  elseif it.slot then
    b:SetSize(ROW * s, ROW * s)
  else
    b:SetScale((Num(b:GetScale()) or 1) * it.r * s)
  end
  local k = Eff(b) / Eff(f)
  b:ClearAllPoints()
  b:SetPoint("CENTER", f, corner, cx / k - (it.dx or 0), cy / k - (it.dy or 0))
  Lift(b, level)
  if it.art and it.art ~= b and it.art.SetFrameLevel then it.art:SetFrameLevel(level + 1) end
  L.chrome[#L.chrome + 1] = b
end

-- the top: the tracking button, the pill, the sun / moon, one group centred against the top border
-- (2 apart), clear of the corners
local function PlaceTop(f, fe, level)
  local t = L.islet
  local c = MinimapCluster
  local CU = ns.Custom
  local showTrack, showDiel, showZone = CU.Show("tracking"), CU.Show("diel"), CU.Show("zone")
  if type(c.Tracking) == "table" then CU.Conceal(c.Tracking, not showTrack, c.Tracking.Button) end
  CU.Conceal(c.DielFrame, not showDiel)
  local track = showTrack and type(c.Tracking) == "table" and { b = c.Tracking, art = type(c.Tracking.Button) == "table" and c.Tracking.Button or c.Tracking, fill = 43 / 46 } or nil
  local diel = showDiel and c.DielFrame or nil
  L.ring = L.ring or (diel and DielRing()) or nil
  L.ringFrom = L.ring and L.ring.from or "none: the button's own"
  local ringD = L.ring and ISLET_H * L.ring.size
  if track then Measure(track, fe, ringD and ringD * L.ring.inner * TRACK_ART or ISLET_H) end
  local tw, dw = track and (ringD or track.w) or 0, diel and ISLET_H or 0
  local icons = tw + dw + (track and ISLET_GAP or 0) + (diel and ISLET_GAP or 0)
  local inner = ns.OUTER - 2 * (ns.LINE + ns.PAD + CORNER_ROOM)
  local least = showZone and PaintIslet(t) or 0
  local most = math.max(least, inner - icons)
  local w = showZone and math.max(least, math.min((L.zoneW or 80) + 2 * ISLET_PAD, most)) or 0
  t:SetShown(showZone)
  t.text:SetWidth(math.max(1, w - 2 * ISLET_PAD))
  t:SetWidth(w)
  local top = L.IsletTop()
  local cy = -(top + ISLET_H / 2)
  local total = icons + w
  local x0 = (ns.OUTER - total) / 2
  local x = x0
  if track then
    Put(f, track, "TOPLEFT", x + tw / 2, cy, 1, level)
    if ringD then RingTracking(f, fe, track, x + tw / 2, cy, ringD, level) end
    x = x + tw + (showZone and ISLET_GAP or 0)
  end
  if not (track and ringD) then L.trackRing:Hide() end
  Lift(t, f:GetFrameLevel() + 3)
  t:ClearAllPoints()
  t:SetPoint("TOPLEFT", f, "TOPLEFT", x, -top)
  L.isletX, L.isletW = x, w
  x = x + w
  if diel then
    x = x + ((showZone or track) and ISLET_GAP or 0)
    local dwNow = (Num(diel:GetWidth()) or 42) * Eff(diel) / fe
    diel:SetScale((Num(diel:GetScale()) or 1) * ISLET_H / dwNow)
    local k = Eff(diel) / fe
    diel:ClearAllPoints()
    diel:SetPoint("CENTER", f, "TOPLEFT", (x + dw / 2) / k, cy / k)
    Lift(diel, level)
    L.chrome[#L.chrome + 1] = diel
    L.dielX = x + dw / 2
  end
  L.topGroup = { x0 = x0, w = total, track = track, tw = tw }
  -- Blizzard's zone button over the pill, its size
  local zb = c.ZoneTextButton
  if zb then
    local k = Eff(t) / Eff(zb)
    zb:SetAlpha(0)            -- (its plate and text: the pill names the zone; it stays clickable)
    zb:ClearAllPoints()
    zb:SetPoint("TOPLEFT", t, "TOPLEFT", 0, 0)
    zb:SetSize(math.max(1, w) * k, ISLET_H * k)
    Lift(zb, f:GetFrameLevel() + 4)
    if zb.EnableMouse then pcall(zb.EnableMouse, zb, showZone) end
  end
  -- Hereabouts' gear's slot: inside the top-right corner, inset like the row
  if L.gearSlot then
    local h = ROW
    L.gearSlot:SetSize(h, h)
    L.gearSlot:ClearAllPoints()
    L.gearSlot:SetPoint("CENTER", f, "TOPRIGHT", -(ns.LINE + ns.PAD + h / 2), -(ns.LINE + ns.PAD + h / 2))
    Lift(L.gearSlot, level)
    L.gearSlot:SetShown(L.gearOn and true or false)
  end
end

-- the bottom left, on the bottom line: the clock, the calendar (mail beside it), the add-on count,
-- the fold's slot; the same gap between them; shrunk rather than reach S. (test 5) Each in the
-- same border: the count's own art; round the clock and the fold's slot, over the calendar's own.
local function PlaceBottom(f, fe, level)
  local slots = {}
  local CU = ns.Custom
  local clock = _G.TimeManagerClockButton
  CU.Conceal(clock, not CU.Show("clock"))
  CU.Conceal(_G.GameTimeFrame, not CU.Show("calendar"))
  CU.Conceal(_G.AddonCompartmentFrame, not CU.Show("count"))
  if not CU.Show("clock") then clock = nil end
  if clock then local it = { b = clock, clock = true, bezel = "clock" }; MeasureClock(it, fe); slots[#slots + 1] = { it } end
  local cal = {}
  local gt = CU.Show("calendar") and _G.GameTimeFrame or nil
  if gt then local it = { b = gt, art = type(gt.StateTexture) == "table" and gt.StateTexture or gt, fill = 44 / 46, bezel = "cal", hollow = true }; Measure(it, fe, ROW); cal[#cal + 1] = it end
  local ind, mail = Mail()
  if ind then CU.Conceal(ind, not CU.Show("calendar")) end
  if not CU.Show("calendar") then mail = nil end
  if mail then Measure(mail, fe, ROW); cal[#cal + 1] = mail end
  if #cal > 0 then slots[#slots + 1] = cal end
  local ac = CU.Show("count") and Compartment() or nil
  if ac then Measure(ac, fe, ROW); slots[#slots + 1] = { ac } end
  -- (test 6) spaced by what shows: each art's see-through margin left out of its width
  for _, sl in ipairs(slots) do for _, it in ipairs(sl) do if not it.clock then it.w = it.w * (it.fill or 1) end end end
  if L.foldOn and L.slot then slots[#slots + 1] = { { b = L.slot, slot = true, w = ROW, bezel = "fold" } } end
  for _, z in pairs(L.bezels) do z:Hide() end
  local total = 0
  for _, sl in ipairs(slots) do
    for i, it in ipairs(sl) do total = total + it.w + (i > 1 and SUB_GAP or 0) end
  end
  total = total + GAP * math.max(0, #slots - 1)
  local x0 = ns.LINE + ns.PAD
  local room = ns.OUTER / 2 - S_ROOM / 2 - x0
  local s = (total > room and total > 0) and room / total or 1
  L.shrink, L.rowWidth = s, total * s
  local cy = L.LineY()
  local x = x0
  L.items, L.slots = {}, slots
  for si, sl in ipairs(slots) do
    sl.x = x
    for i, it in ipairs(sl) do
      if i > 1 then x = x + SUB_GAP * s end
      local w = it.w * s
      Put(f, it, "BOTTOMLEFT", x + w / 2, cy, s, level)
      if it.bezel then Bezel(f, it.bezel, x + w / 2, cy, w, ROW * s, it.hollow, it.hollow and level + 2 or level - 1) end
      it.x, it.wPlaced = x, w
      L.items[#L.items + 1] = it
      x = x + w
    end
    sl.w = x - sl.x
    if si < #slots then x = x + GAP * s end
  end
  L.rowEnd, L.rowY = x, cy
  if L.slot then L.slot:SetShown(L.foldOn and true or false) end
  if ind and not mail then L.chrome[#L.chrome + 1] = ind end
end

-- one font size on screen for the count, the clock and the coordinates: the count's (its button
-- untouched); true when the clock's changed (its button is sized to its text)
local function SyncFonts()
  local ac = _G.AddonCompartmentFrame
  local at = Shown(ac) and type(ac.Text) == "table" and ac.Text or nil
  local CU = ns.Custom
  local screen
  if at and at.GetFont then
    local p, size, fl = at:GetFont()
    L.countFont = L.countFont or { p, size, fl }
    local own = CU.TextSize()
    -- (1.3.0) a chosen size (in our frame's units) and face for the count too
    local wantSize = own and own * Eff(B.frame) / REff(at) or L.countFont[2]
    local face = CU.Face(L.countFont[1])
    if p ~= face or math.abs((size or 0) - (wantSize or 0)) > 0.05 then CU.SetFont(at, face, wantSize, L.countFont[3], L.countFont[1]) end
    local _, now = at:GetFont()
    if Num(now) then screen = now * REff(at) end
  elseif CU.TextSize() then
    screen = CU.TextSize() * Eff(B.frame)
  end
  L.fontScreen = screen
  local ticker = _G.TimeManagerClockTicker
  if not (ticker and ticker.GetFont and ticker.SetFont) then return false end
  local path, size, flags = ticker:GetFont()
  if not path then return false end
  L.tickerFont = L.tickerFont or { path, size, flags }
  local want = screen and screen / REff(ticker) or L.tickerFont[2]   -- (no count: Blizzard's own)
  local face = CU.Face(L.tickerFont[1])
  if want and (math.abs((size or 0) - want) > 0.05 or path ~= face) then
    CU.SetFont(ticker, face, want, flags or "", L.tickerFont[1])
    return true
  end
  return false
end

local function PlaceItems(f)
  local fe = Eff(f)
  local level = f:GetFrameLevel() + 4
  L.strata = L.Strata()
  L.chrome = {}
  PlaceTop(f, fe, level)
  local mark = #L.chrome
  PlaceBottom(f, fe, level)
  if SyncFonts() then
    for i = #L.chrome, mark + 1, -1 do L.chrome[i] = nil end
    PlaceBottom(f, fe, level)
    SyncFonts()
  end
  L.PlaceCoords()
end

function L.PlaceChrome()
  local f = B.frame
  if L.placing or not (f and MinimapCluster and L.on and L.islet) then return end
  L.placing = true
  local ok, err = pcall(PlaceItems, f)
  L.placing = false
  L.dirty = true
  if not ok then error(err, 0) end
end

-- (API 5) Hereabouts' fold button's place in the bottom row: on, the row makes room for it and our
-- slot (a frame ROW square, in our units) is returned for it to sit on; off, the row closes up
function L.SetFoldSlot(on)
  if not (L.on and L.slot) then return nil end
  on = on and true or false
  if on ~= (L.foldOn or false) then
    L.foldOn = on
    L.PlaceChrome()
  end
  return on and L.slot or nil
end
-- (API 5) its gear's: a ROW square inside our top-right corner
function L.SetGearSlot(on)
  if not (L.on and L.gearSlot) then return nil end
  on = on and true or false
  if on ~= (L.gearOn or false) then
    L.gearOn = on
    L.gearSlot:SetShown(on)
  end
  return on and L.gearSlot or nil
end

---------------------------------------------------------------------------
-- The zoom buttons only while the cursor is over the map or one of the buttons (fading FADE either
-- way, LEAVE after it goes), the border a touch brighter then; everything else stays at full. The
-- driver also turns the compass with the map.
---------------------------------------------------------------------------
L.k, L.lastIn = 0, -math.huge
local function Hovered()
  local m = _G.Minimap
  if m and m.IsMouseOver and m:IsMouseOver() then return true end
  for _, b in ipairs(L.chrome or {}) do
    if b.IsMouseOver and b:IsVisible() and b:IsMouseOver() then return true end
  end
  return false
end
local function Zoom(k)
  local m = _G.Minimap
  for _, key in ipairs({ "ZoomIn", "ZoomOut" }) do
    local b = m and m[key]
    if b then
      if k > 0 then
        if not b:IsShown() then b:Show() end
        b:SetAlpha(k)
      elseif b:IsShown() then
        b:Hide()
      end
    end
  end
end
function L.Paint(k)
  for _, b in ipairs(L.chrome or {}) do b:SetAlpha(1) end
  Zoom(ns.Custom.ZoomK(k))
  if TINT > 0 then
    local t = TINT * k
    B.Tint(1 + (HOVER[1] - 1) * t, 1 + (HOVER[2] - 1) * t, 1 + (HOVER[3] - 1) * t)
  end
  L.dirty = false
end
function L.Step(_, dt)
  local now = GetTime()
  if Hovered() then L.lastIn = now end
  local want = (now - L.lastIn <= LEAVE) and 1 or 0
  local k = L.k
  if k ~= want then
    local d = (dt or 0) / FADE
    if want > k then k = math.min(want, k + d) else k = math.max(want, k - d) end
    L.k = k
    L.Paint(k)
  elseif L.dirty then
    L.Paint(k)
  elseif ns.Custom.ZoomK(k) > 0 then
    Zoom(ns.Custom.ZoomK(k))   -- (Blizzard hides them when the cursor leaves the map for a corner button)
  end
  if L.rotating then
    local ok, facing = pcall(GetPlayerFacing)
    if ok and type(facing) == "number" then
      if facing ~= L.facing then L.facing = facing; L.PlaceCompass(facing) end
    elseif L.facing ~= false then
      L.facing = false; L.PlaceCompass(nil)       -- (no facing here: fixed, N at the top)
    end
  end
end

---------------------------------------------------------------------------
function L.Apply()
  if not L.on then return end
  L.AnchorFrame()
  L.PlaceSeam()
  L.rotating = Rotating() and true or false
  L.facing = nil
  L.PlaceCompass(nil)
  L.UpdateZone()      -- (and the buttons and the coordinates: the pill's width sets the top's group)
  -- the clock's text: placed again when its shape changes (12 / 24 hours)
  local ticker = _G.TimeManagerClockTicker
  if ticker and ticker.SetText and not L.tickerHooked then
    L.tickerHooked = true
    hooksecurefunc(ticker, "SetText", function(_, t)
      if ClockText(t) ~= L.clockText then ns.Try("look", L.PlaceChrome) end
    end)
  end
  local ind = MinimapCluster and MinimapCluster.IndicatorFrame
  local mail = type(ind) == "table" and type(ind.MailFrame) == "table" and ind.MailFrame or nil
  if mail and mail.HookScript and not L.mailHooked then
    L.mailHooked = true
    mail:HookScript("OnShow", function() ns.Try("look", L.PlaceChrome) end)
    mail:HookScript("OnHide", function() ns.Try("look", L.PlaceChrome) end)
  end
end

-- (1.3.0) the settings window's text choices that only the frame look draws: the zone's face and
-- size (the rest are read while placing: Custom.lua)
function L.ApplyCustom()
  local t = L.islet
  if t and t.text then
    local CU = ns.Custom
    CU.SetFont(t.text, CU.Face(t.basePath), CU.ZoneSize(), t.baseFlags, t.basePath)
    t.text:SetWidth(0)
    L.zoneW = Num(t.text:GetStringWidth()) or L.zoneW
  end
  L.PlaceCompass(L.rotating and L.facing or nil)
end

function L.Start(m)
  L.on = true
  local f = B.frame
  MakeCompass(f)
  MakeSeam(f)
  MakeIslet(f)
  L.slot = CreateFrame("Frame", "SiobiMinimapFoldSlot", f)
  L.slot:SetSize(ROW, ROW)
  L.slot:Hide()
  L.slot.siobiBezel = true     -- (test 5) we draw its border: Hereabouts' +/- goes bare on it
  L.bezels = { clock = MakeBezel(f, "SiobiMinimapClockBorder"), cal = MakeBezel(f, "SiobiMinimapCalendarBorder"),
    fold = MakeBezel(f, "SiobiMinimapFoldBorder") }
  L.trackRing = CreateFrame("Frame", "SiobiMinimapTrackingRing", f)
  L.trackRing.t = L.trackRing:CreateTexture(nil, "OVERLAY")
  L.trackRing.t:SetAllPoints()
  L.trackRing:Hide()
  L.gearSlot = CreateFrame("Frame", "SiobiMinimapGearSlot", f)
  L.gearSlot:SetSize(ROW, ROW)
  L.gearSlot:Hide()
  L.AnchorFrame()
  L.driver = CreateFrame("Frame", nil, f)
  L.driver:SetScript("OnUpdate", function(self, dt) ns.Try("look", L.Step, self, dt) end)
  -- (1.3.0) the mouse wheel's zoom: Custom.lua (both looks, a setting)
  for _, e in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do
    ns.On(e, function() L.UpdateZone() end)
  end
end
