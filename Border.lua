-- The square frame, in the game's own player-frame border: the bronze band, clipped corners and
-- soft inner shadow round the name and bars of Forever's player frame (the atlas
-- "UI-HUD-UnitFrame-Player-PortraitOn"), drawn live from the game's files as nine pieces cut from
-- it: its top-right and bottom-right corners (mirrored for the left), and a one-texel run of its
-- top, bottom and right sides, stretched. Only the border is cut; the frame's dark fill isn't.
-- The same pieces are offered to Hereabouts (SiobiMinimap.NewBorder), so the two match.
-- If the client lacks the atlas, the addon's own drawn bronze border (Media/Border.tga) is used.
local _, ns = ...
local B = {}
ns.Border = B

local FILE = "Interface\\AddOns\\SiobiMinimap\\Media\\Border"
local TEX, BOX = 64, 16            -- the drawn fallback: the file, texels; a corner's box (8 UI units)
B.CORNER = BOX / 2
B.BRONZE = { 0.86, 0.66, 0.36 }    -- Hereabouts' border tint (the coordinates' box uses it)

-- The player frame's art, at 2x: 396 x 142 texels. Where its border's pieces are (x0, x1, y0, y1):
-- its right corners (the chamfer, the band, the inner shadow), a column of its top and bottom
-- sides, and a row of its right side between the bars' dividers. 12 texels deep: 6 UI units.
B.UNIT = {
  atlas = "UI-HUD-UnitFrame-Player-PortraitOn", w = 396, h = 142,
  TR = { 380, 392, 21, 33 }, BR = { 380, 392, 109, 121 },
  T = { 299.5, 300.5, 21, 33 }, B = { 299.5, 300.5, 109, 121 }, R = { 380, 392, 74.5, 75.5 },
  size = 6,      -- a piece, UI units
  line = 3.5,    -- the band (with its chamfer), in from the outside
  inset = 3,     -- the map reaches this far under it
}

local function AtlasBox(atlas)
  local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
  if not info or not info.file then return nil end
  return info.file, info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
end
B.AtlasBox = AtlasBox

-- the nine pieces laid out on their parent's edges; a side left open (no line, no corners, the
-- sides running on) for a frame joined there
local function Lay(P, C, openTop, openBottom)
  for _, k in ipairs({ "TL", "TR", "BL", "BR" }) do P[k]:ClearAllPoints(); P[k]:SetSize(C, C) end
  P.TL:SetPoint("TOPLEFT"); P.TR:SetPoint("TOPRIGHT"); P.BL:SetPoint("BOTTOMLEFT"); P.BR:SetPoint("BOTTOMRIGHT")
  P.TL:SetShown(not openTop); P.TR:SetShown(not openTop); P.T:SetShown(not openTop)
  P.BL:SetShown(not openBottom); P.BR:SetShown(not openBottom); P.B:SetShown(not openBottom)
  local top, bottom = openTop and 0 or C, openBottom and 0 or C
  P.T:ClearAllPoints(); P.T:SetPoint("TOPLEFT", C, 0); P.T:SetPoint("TOPRIGHT", -C, 0); P.T:SetHeight(C)
  P.B:ClearAllPoints(); P.B:SetPoint("BOTTOMLEFT", C, 0); P.B:SetPoint("BOTTOMRIGHT", -C, 0); P.B:SetHeight(C)
  P.L:ClearAllPoints(); P.L:SetPoint("TOPLEFT", 0, -top); P.L:SetPoint("BOTTOMLEFT", 0, bottom); P.L:SetWidth(C)
  P.R:ClearAllPoints(); P.R:SetPoint("TOPRIGHT", 0, -top); P.R:SetPoint("BOTTOMRIGHT", 0, bottom); P.R:SetWidth(C)
end

-- A border on `parent` (its edges on the parent's): the player frame's pieces. :Layout(openTop,
-- openBottom) leaves a side open for a frame joined there.
function B.NewBorder(parent)
  local U = B.UNIT
  local file, L, R, T, Bt = AtlasBox(U.atlas)
  if not file then return nil end
  local P = {}
  local function piece(key, p, mirror)
    local x0, x1 = L + (R - L) * p[1] / U.w, L + (R - L) * p[2] / U.w
    local y0, y1 = T + (Bt - T) * p[3] / U.h, T + (Bt - T) * p[4] / U.h
    if mirror then x0, x1 = x1, x0 end
    local t = parent:CreateTexture(nil, "BORDER")
    t:SetTexture(file)
    t:SetTexCoord(x0, x1, y0, y1)
    P[key] = t
  end
  piece("TL", U.TR, true); piece("TR", U.TR); piece("BL", U.BR, true); piece("BR", U.BR)
  piece("T", U.T); piece("B", U.B); piece("L", U.R, true); piece("R", U.R)
  local o = { pieces = P, kind = "unitframe" }
  function o:Layout(openTop, openBottom)
    Lay(P, U.size, openTop, openBottom)
    self.openTop, self.openBottom = openTop and true or false, openBottom and true or false
  end
  o:Layout(false, false)
  return o
end

-- (1.2.0 test 7) the bottom side's piece alone (the player frame's band, its chamfer and inner
-- shadow; the drawn fallback's otherwise), for the seam where a frame joins below: the texture and
-- its height in UI units, the band at its bottom
local function UnitSeam(parent)
  local t = parent:CreateTexture(nil, "BORDER", nil, 1)
  local U = B.UNIT
  local file, L, R, T, Bt = AtlasBox(U.atlas)
  if B.kind ~= "drawn" and file then
    local p = U.B
    t:SetTexture(file)
    t:SetTexCoord(L + (R - L) * p[1] / U.w, L + (R - L) * p[2] / U.w, T + (Bt - T) * p[3] / U.h, T + (Bt - T) * p[4] / U.h)
    return t, U.size
  end
  local k, e = BOX / TEX, 0.5 / TEX
  t:SetTexture(FILE); t:SetTexCoord(0.5 - e, 0.5 + e, 1 - k, 1)
  return t, B.CORNER
end

-- the drawn fallback: Media/Border.tga as nine pieces (8-unit corners, edges from each side's middle)
local function DrawnBorder(f)
  local C, k, e = B.CORNER, BOX / TEX, 0.5 / TEX
  local function Piece(l, r, t, b)
    local tex = f:CreateTexture(nil, "BORDER")
    tex:SetTexture(FILE); tex:SetTexCoord(l, r, t, b)
    return tex
  end
  local P = {}
  P.TL = Piece(0, k, 0, k); P.TR = Piece(1 - k, 1, 0, k); P.BL = Piece(0, k, 1 - k, 1); P.BR = Piece(1 - k, 1, 1 - k, 1)
  P.T = Piece(0.5 - e, 0.5 + e, 0, k); P.B = Piece(0.5 - e, 0.5 + e, 1 - k, 1)
  P.L = Piece(0, k, 0.5 - e, 0.5 + e); P.R = Piece(1 - k, 1, 0.5 - e, 0.5 + e)
  local o = { pieces = P, kind = "drawn" }
  function o:Layout(openTop, openBottom)
    Lay(P, C, openTop, openBottom)
    self.openTop, self.openBottom = openTop and true or false, openBottom and true or false
  end
  o:Layout(false, false)
  return o
end
B.DrawnBorder = DrawnBorder

-------------------------------------------------------------------------------
-- (1.3.0 test 2) The other looks (Style.lua picks one): your UI's own border, the same on the
-- minimap and on Hereabouts' list joined below it. Each kind: its line (across, in from the outside),
-- how far the map reaches under it (inset), its own colour (base, under the border colour setting and
-- the hover tint), the background behind the map and Hereabouts' list (bg), and the seam where the
-- list joins.
--   flat     EllesmereUI Style: a 1 unit black line round EllesmereUI's dark fill (its minimap's
--            default border, black)
--   classic  Classic WoW UI: the vanilla chat tab's rim (Interface\ChatFrame\ChatFrameTab, cut as
--            EllesmereUI's Classic windows cut it: 5 units a piece) round the tooltip's tile
--   slim     Blizzard Style: EllesmereUI's slim bronze line (its own EllesmereUI.ForeverBorder)
--   bronze   FlareUI's Heavy Bronze: the atlas "heavybronze-frame-basic" stretched past the box
--            (as FlareUI's minimap and windows draw it), in FlareUI's art tint
--   edge     FlareUI's Thick / Thin (or a Shared Media border): its edge file, FlareUI's bronze
-- The last three are whole frames, not pieces: a side left open is drawn past its edge and cut off
-- there (a frame that clips its children), so the sides run on into the frame joined there.
-------------------------------------------------------------------------------
local WHITE = "Interface\\Buttons\\WHITE8X8"
local DIALOG_BG = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark"
local TIP_BG = "Interface\\Tooltips\\UI-Tooltip-Background"
local FLARE_DIVIDER = "Interface\\Common\\UI-TooltipDivider-Transparent"
local CLASSIC_EDGE = "Interface\\ChatFrame\\ChatFrameTab"
-- (EllesmereUI 10.1.3, EUI_DamageMeters_Style.lua DM_CLASSIC_EDGE_UV) TL, TR, BL, BR, T, B, L, R
local CLASSIC_UV = {
  TL = { 0.03125, 0.109375, 0.28125, 0.4375 }, TR = { 0.890625, 0.96875, 0.28125, 0.4375 },
  BL = { 0.03125, 0.109375, 0.4375, 0.28125 }, BR = { 0.890625, 0.96875, 0.4375, 0.28125 },
  T = { 0.375, 0.5, 0.28125, 0.4375 }, B = { 0.375, 0.5, 0.4375, 0.28125 },
  L = { 0.03125, 0.109375, 0.625, 0.75 }, R = { 0.890625, 0.96875, 0.625, 0.75 },
}
-- (FlareUI 7.3.8) its colours: every frame's border (ns.BORDER_COLOR, #A67D45) and the tint its
-- minimap puts on Blizzard's bronze art (Minimap.lua MM.ART_TINT)
local FLARE_BRONZE, FLARE_ART = { 0.65, 0.49, 0.27 }, { 0.88, 0.80, 0.66 }
-- FlareUI's heavy bronze, past the box's visible outside (its gold line and rim) on each side: the
-- atlas's clear shadow. From FlareUI's Minimap.lua: the art 9 / 11 / 7 / 8 past the map frame (left,
-- top, right, bottom; BRONZE_OUT), its visible outside 1.5 past it on the left, 3.5 at the top, 2.5
-- short of it on the right and 1.5 at the bottom.
local BRONZE_OUT = { l = 7.5, t = 7.5, r = 9.5, b = 6.5 }
-- FlareUI's edges: the file's size and its lit outside in from the edge frame's (Minimap.lua
-- SQUARE_BORDERS: Thick 16 / 1.5, Thin 8 / 2.5; a Shared Media border laid out as Thick)
local EDGES = {
  thick = { lsm = "FlareUI Thick", file = "Interface\\AddOns\\FlareUI\\Media\\Borders\\FlareUI-Thick.tga", size = 16, out = 1.5, line = 4.5 },
  thin  = { lsm = "FlareUI Thin", file = "Interface\\AddOns\\FlareUI\\Media\\Borders\\FlareUI-Thin.tga", size = 8, out = 2.5, line = 3.5 },
}
local OVER = 48   -- an open side's art, drawn this far past it (its corners cut off)

B.KINDS = {
  unitframe = { line = B.UNIT.line, inset = B.UNIT.inset, bg = { file = DIALOG_BG } },
  drawn     = { line = 4.5, inset = 3.5, bg = { file = DIALOG_BG } },
  flat      = { line = 1, inset = 1, base = { 0, 0, 0 }, bg = { color = { 0.103, 0.095, 0.088 } } },
  classic   = { line = 5, inset = 3, bg = { file = TIP_BG, color = { 0.09, 0.09, 0.19 }, tile = true } },
  slim      = { line = 3, inset = 2.75, bg = { file = DIALOG_BG } },
  bronze    = { line = 8, inset = 3, base = FLARE_ART, bg = { file = DIALOG_BG } },
  edge      = { line = 4.5, inset = 2, base = FLARE_BRONZE, bg = { file = DIALOG_BG } },
}

-- pieces laid by Lay: flat's lines, classic's rim
local function PieceBorder(parent, kind)
  local P = {}
  for _, k in ipairs({ "TL", "TR", "BL", "BR", "T", "B", "L", "R" }) do
    local t = parent:CreateTexture(nil, "BORDER")
    if kind == "classic" then
      local uv = CLASSIC_UV[k]
      t:SetTexture(CLASSIC_EDGE); t:SetTexCoord(uv[1], uv[2], uv[3], uv[4])
    else
      t:SetTexture(WHITE)
    end
    P[k] = t
  end
  local C = kind == "classic" and 5 or 1
  local o = { pieces = P, kind = kind, base = B.KINDS[kind].base }
  function o:Layout(openTop, openBottom)
    Lay(P, C, openTop, openBottom)
    self.openTop, self.openBottom = openTop and true or false, openBottom and true or false
  end
  o:Layout(false, false)
  return o
end

-- a whole frame on a clipping holder (slim, bronze, edge): out = how far the art reaches past the
-- box's visible outside, per side
local function ClipBorder(parent, kind, st)
  local holder = CreateFrame("Frame", nil, parent)
  if holder.SetClipsChildren then holder:SetClipsChildren(true) end
  local art = CreateFrame("Frame", nil, holder, kind == "edge" and "BackdropTemplate" or nil)
  local o = { kind = kind, holder = holder, art = art, base = B.KINDS[kind].base, pieces = {} }
  local out
  if kind == "slim" then
    local E = rawget(_G, "EllesmereUI")
    local ring = E.ForeverBorder(art, "BORDER")
    if not ring then return nil end
    E.ForeverBorderSeat(ring, art)          -- (the line's outer edge on the art frame's)
    o.ring = ring
    out = { l = 0, t = 0, r = 0, b = 0 }
    function o:Paint(r, g, b, grey) pcall(E.ForeverBorderPaint, ring, r, g, b, 1, grey) end
  elseif kind == "bronze" then
    local t = art:CreateTexture(nil, "BORDER")
    t:SetAtlas("heavybronze-frame-basic")
    t:SetAllPoints(art)
    o.pieces.A = t
    out = BRONZE_OUT
  else
    local e = EDGES[st and st.edge] or EDGES.thick
    local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
    local file = LSM and LSM:Fetch("border", (st and st.lsm) or e.lsm, true) or e.file
    if not art.SetBackdrop then return nil end
    art:SetBackdrop({ edgeFile = file, edgeSize = (st and st.lsm) and 16 or e.size })
    out = { l = e.out, t = e.out, r = e.out, b = e.out }
    o.line = e.line
    function o:Paint(r, g, b) art:SetBackdropBorderColor(r, g, b, 1) end
  end
  local m = 12
  function o:Layout(openTop, openBottom)
    holder:ClearAllPoints()
    holder:SetPoint("TOPLEFT", parent, "TOPLEFT", -m, openTop and 0 or m)
    holder:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", m, openBottom and 0 or -m)
    art:ClearAllPoints()
    art:SetPoint("TOPLEFT", parent, "TOPLEFT", -out.l, openTop and OVER or out.t)
    art:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", out.r, openBottom and -OVER or -out.b)
    self.openTop, self.openBottom = openTop and true or false, openBottom and true or false
  end
  o:Layout(false, false)
  return o
end

-- the border of the look in use on `parent` (nil: the client lacks its art)
function B.MakeKind(parent, kind)
  if kind == "unitframe" then return B.NewBorder(parent) end
  if kind == "drawn" then return B.DrawnBorder(parent) end
  if kind == "flat" or kind == "classic" then return PieceBorder(parent, kind) end
  local st = ns.Style and ns.Style.Get()
  if kind == "bronze" and not (C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("heavybronze-frame-basic")) then return nil end
  return ClipBorder(parent, kind, st)
end

-- (1.2.0 test 7) the seam where a frame joins below: the bottom side's piece alone, stretched
-- between the side lines, the line at its bottom; the texture and its height in UI units.
-- (1.3.0 test 2) Each look's own: the player frame's band (the drawn fallback's), a line in
-- EllesmereUI Style's black, the chat tab rim's bottom, EllesmereUI's own divider (its slim line's
-- straight middle), FlareUI's divider.
function B.SeamPiece(parent)
  local kind = B.kind
  if kind == "flat" then
    local t = parent:CreateTexture(nil, "BORDER", nil, 1)
    t:SetTexture(WHITE)
    return t, 1
  elseif kind == "classic" then
    local t = parent:CreateTexture(nil, "BORDER", nil, 1)
    local uv = CLASSIC_UV.B
    t:SetTexture(CLASSIC_EDGE); t:SetTexCoord(uv[1], uv[2], uv[3], uv[4])
    return t, 5
  elseif kind == "slim" then
    local E = rawget(_G, "EllesmereUI")
    local ok, t = pcall(E.ForeverBorderDivider, parent, "BORDER", 1)
    if ok and t then return t, 6 end
  elseif kind == "bronze" or kind == "edge" then
    local t = parent:CreateTexture(nil, "BORDER", nil, 1)
    t:SetTexture(FLARE_DIVIDER)
    return t, 8
  end
  return UnitSeam(parent)
end

function B.Create(minimap)
  local f = CreateFrame("Frame", "SiobiMinimapFrame", minimap)
  f:SetFrameLevel(minimap:GetFrameLevel() + 5)   -- over the map and its pins, under the header's buttons
  B.frame = f
  local st = ns.Style and ns.Style.Get() or { name = "siobi", kind = "unitframe" }
  local okK, border = pcall(B.MakeKind, f, st.kind)
  local kind = st.kind
  if not (okK and border) then
    border, kind = B.NewBorder(f), "unitframe"
    if not border then border, kind = DrawnBorder(f), "drawn" end
  end
  B.kind = kind
  local K = B.KINDS[kind]
  ns.LINE, ns.INSET = border.line or K.line, K.inset
  ns.MAP = ns.OUTER - 2 * ns.INSET
  minimap:SetSize(ns.MAP, ns.MAP)
  f:SetPoint("TOPLEFT", minimap, "TOPLEFT", -ns.INSET, ns.INSET)
  f:SetPoint("BOTTOMRIGHT", minimap, "BOTTOMRIGHT", ns.INSET, -ns.INSET)
  B.border, B.ok, B.joined = border, true, false
  B.made[border] = true
  -- the dark background, on a frame under the map, never over it. (1.3.2) In the bottom strata, under
  -- Blizzard's indoor map too: HybridMinimap (Blackrock Mountain and other places the minimap has no
  -- ground of its own) draws its map in BACKGROUND, fixed at level 100, and Minimap stops drawing
  -- ground there; on the cluster's LOW strata this fill covered it and the map showed black.
  local bg = CreateFrame("Frame", "SiobiMinimapBackground", minimap:GetParent())
  if bg.SetFrameStrata then bg:SetFrameStrata("BACKGROUND") end
  if bg.SetFixedFrameStrata then bg:SetFixedFrameStrata(true) end
  bg:SetFrameLevel(1)
  bg:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
  bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
  local fill = bg:CreateTexture(nil, "BACKGROUND")
  fill:SetAllPoints()
  local c = K.bg and K.bg.color
  if kind == "flat" or kind == "classic" then fill:SetColorTexture(c[1], c[2], c[3], 0.9)
  else fill:SetColorTexture(0.03, 0.03, 0.03, 0.85) end
  B.bg = bg
  if SiobiMinimap then SiobiMinimap.Border = SiobiMinimap.GetBorder() end
  return f
end

-- Another frame joined flush below (Hereabouts' list, attached): our bottom corners and line go and
-- our sides run on into its (it draws no top), so the two read as one frame with four corners and
-- nothing between the map and the list; the dark fill under the map goes too.
function B.SetJoinedBelow(on)
  if not (B.frame and B.border) then return end
  on = on and true or false
  B.border:Layout(false, on)
  if B.bg then B.bg:SetShown(not on) end
  B.joined = on
  if ns.Look and ns.Look.on then ns.Try("look", ns.Look.OnJoined) end
end

-- (1.2.0) every border made like ours (ours, and Hereabouts' joined below): the frame look tints
-- them together on hover, so the housing stays one colour
B.made = setmetatable({}, { __mode = "k" })
-- (1.3.0) over the border's own colour (Custom.lua: bronze, the class's or a colour; a colour greys
-- the art first, so it takes it fully)
function B.Tint(r, g, b)
  local br, bg, bb, grey = 1, 1, 1, false
  if ns.Custom then br, bg, bb, grey = ns.Custom.BorderBase() end
  for o in pairs(B.made) do
    -- (1.3.0 test 2) each look's own colour under the hover tint (EllesmereUI Style's black stays
    -- black); a chosen colour over all of them
    local c = o.base
    local fr, fg, fb = br * r, bg * g, bb * b
    if c and not grey then fr, fg, fb = c[1] * r, c[2] * g, c[3] * b end
    if o.Paint then
      o:Paint(fr, fg, fb, grey)
    else
      for _, t in pairs(o.pieces or {}) do
        if t.SetDesaturated then t:SetDesaturated(grey) end
        t:SetVertexColor(fr, fg, fb)
      end
    end
  end
end

-- For our other addons (Hereabouts attaches its list below the minimap): the frame, the border's
-- size, a border like ours for their own frames, the joined-below switch, and the zone switch.
SiobiMinimap = {
  API = 6,
  GetFrame = function() return B.frame end,
  -- (1.3.0) true: Siobi Minimap's map is in use (false: it's off, or standing aside for EllesmereUI's
  -- or FlareUI's minimap)
  IsActive = function() return ns.Square and ns.Square.started and B.frame ~= nil or false end,
  -- (API 4) false: another addon names the zone (Hereabouts' bar, attached below): the header keeps
  -- tracking, the clock, the calendar and the add-on button, without the zone's text
  SetZoneShown = function(on) ns.Try("zone", ns.Square.SetZoneShown, on) end,
  SetJoinedBelow = function(on) ns.Try("joined", B.SetJoinedBelow, on) end,
  -- kind "unitframe" (the player frame's) or "drawn"; (API 6) or your UI's: "flat", "classic",
  -- "slim", "bronze", "edge" (Border.lua B.KINDS); line: the band; inset: how far the map's bottom
  -- edge sits above our frame's bottom (a list joined below starts there); bg: the background for a
  -- frame in this border ({ file, color, tile }: the Game Menu's dark, EllesmereUI's dark fill or the
  -- tooltip's tile)
  GetBorder = function()
    local K = B.KINDS[B.kind or "unitframe"] or B.KINDS.unitframe
    return { kind = B.kind or "unitframe", line = ns.LINE, inset = ns.INSET, size = B.UNIT.size, bg = K.bg }
  end,
  -- (API 6) the look in use: "siobi" (our own), EllesmereUI's "eui" / "forever" / "blizzard" /
  -- "classic", or "flare" (Style.lua)
  GetStyle = function()
    local st = ns.Style and ns.Style.Get()
    return st and st.name or "siobi"
  end,
  -- a border like ours on another addon's frame (its edges on the frame's): :Layout(openTop, openBottom)
  -- (1.3.0 test 2) in the look in use
  NewBorder = function(parent)
    local ok, o = pcall(B.MakeKind, parent, B.kind or "unitframe")
    if not (ok and o) then ok, o = pcall(B.NewBorder, parent) end
    if not (ok and o) then
      local ok2, d = pcall(DrawnBorder, parent)
      o = ok2 and d or nil
    end
    if o then B.made[o] = true end
    return o
  end,
  -- (API 5) "frame" (a map window: the zone on an islet at the top; joined below, the frame's own
  -- bottom band is the seam, the list starts right under it) or "header" (1.1.0's)
  GetLook = function() return ns.LookName() end,
  -- (API 5, frame look) a place for Hereabouts' fold button in the bottom row (the clock, the
  -- calendar, then it): true returns our slot frame (ROW square, in our units) to anchor and scale
  -- the button to; false gives the room back. nil in the header look.
  SetFoldSlot = function(on)
    if not (ns.Look and ns.Look.on) then return nil end
    local ok, slot = pcall(ns.Look.SetFoldSlot, on)
    return ok and slot or nil
  end,
  -- (API 5, frame look) the same for its settings gear: a slot inside our top-right corner
  SetGearSlot = function(on)
    if not (ns.Look and ns.Look.on) then return nil end
    local ok, slot = pcall(ns.Look.SetGearSlot, on)
    return ok and slot or nil
  end,
}
SiobiMinimap.Border = SiobiMinimap.GetBorder()
