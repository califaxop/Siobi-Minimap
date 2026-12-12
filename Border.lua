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
function B.SeamPiece(parent)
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

function B.Create(minimap)
  local f = CreateFrame("Frame", "SiobiMinimapFrame", minimap)
  f:SetFrameLevel(minimap:GetFrameLevel() + 5)   -- over the map and its pins, under the header's buttons
  B.frame = f
  local border = B.NewBorder(f)
  if border then
    B.kind = "unitframe"
    ns.LINE, ns.INSET = B.UNIT.line, B.UNIT.inset
  else
    border = DrawnBorder(f)
    B.kind = "drawn"
  end
  ns.MAP = ns.OUTER - 2 * ns.INSET
  minimap:SetSize(ns.MAP, ns.MAP)
  f:SetPoint("TOPLEFT", minimap, "TOPLEFT", -ns.INSET, ns.INSET)
  f:SetPoint("BOTTOMRIGHT", minimap, "BOTTOMRIGHT", ns.INSET, -ns.INSET)
  B.border, B.ok, B.joined = border, true, false
  B.made[border] = true
  -- the dark background, on a frame just under the map, never over it
  local bg = CreateFrame("Frame", "SiobiMinimapBackground", minimap:GetParent())
  bg:SetFrameLevel(math.max(0, minimap:GetFrameLevel() - 1))
  bg:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
  bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
  local fill = bg:CreateTexture(nil, "BACKGROUND")
  fill:SetAllPoints()
  fill:SetColorTexture(0.03, 0.03, 0.03, 0.85)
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
    for _, t in pairs(o.pieces or {}) do
      if t.SetDesaturated then t:SetDesaturated(grey) end
      t:SetVertexColor(br * r, bg * g, bb * b)
    end
  end
end

-- For our other addons (Hereabouts attaches its list below the minimap): the frame, the border's
-- size, a border like ours for their own frames, the joined-below switch, and the zone switch.
SiobiMinimap = {
  API = 5,
  GetFrame = function() return B.frame end,
  -- (1.3.0) true: Siobi Minimap's map is in use (false: it's off, or standing aside for EllesmereUI's
  -- or FlareUI's minimap)
  IsActive = function() return ns.Square and ns.Square.started and B.frame ~= nil or false end,
  -- (API 4) false: another addon names the zone (Hereabouts' bar, attached below): the header keeps
  -- tracking, the clock, the calendar and the add-on button, without the zone's text
  SetZoneShown = function(on) ns.Try("zone", ns.Square.SetZoneShown, on) end,
  SetJoinedBelow = function(on) ns.Try("joined", B.SetJoinedBelow, on) end,
  -- kind "unitframe" (the player frame's) or "drawn"; line: the band; inset: how far the map's
  -- bottom edge sits above our frame's bottom (a list joined below starts there)
  GetBorder = function()
    return { kind = B.kind or "unitframe", line = ns.LINE, inset = ns.INSET, size = B.UNIT.size }
  end,
  -- a border like ours on another addon's frame (its edges on the frame's): :Layout(openTop, openBottom)
  NewBorder = function(parent)
    local ok, o = pcall(B.NewBorder, parent)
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
