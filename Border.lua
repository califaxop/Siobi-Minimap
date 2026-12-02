-- The square frame, in the game's own Game Menu border: Blizzard's "Dialog" nine-slice layout
-- (NineSliceUtil, the same DialogBorderTemplate pieces the Game Menu uses), drawn live from the
-- game's files, so it matches the game's menus exactly. Its metal band sits in from the layout's
-- edge (a soft shadow outside it): 24 to 41 of the art's 128 texels across a corner piece. The
-- piece's size is read from the game when the border is made (Forever draws them 32 across: the
-- band 6 to 10.25 in), so the layout's frame reaches just far enough past ours that the band lies
-- on our edge, and the map reaches 1 under the band's inner side.
-- If the client has no NineSliceUtil, the addon's own drawn bronze border (Media/Border.tga) is used.
local _, ns = ...
local B = {}
ns.Border = B

local FILE = "Interface\\AddOns\\SiobiMinimap\\Media\\Border"
local TEX, BOX = 64, 16            -- the file, texels; a corner's box, texels (8 UI units at 2 per unit)
B.CORNER = BOX / 2                 -- UI units
B.BRONZE = { 0.86, 0.66, 0.36 }    -- Hereabouts' border tint (the coordinates' box uses it)

local function Piece(f, l, r, t, b)
  local tex = f:CreateTexture(nil, "BORDER")
  tex:SetTexture(FILE)
  tex:SetTexCoord(l, r, t, b)
  return tex
end

-- the Game Menu's border: where its band lies across a corner piece (texels of 128), and so, from
-- the piece's size in game, how far out the layout's frame reaches (outset), the band's width
-- (line) and how far the map reaches under it (inset)
B.DIALOG = { layout = "Dialog", piece = 32, outset = 6, line = 4.25, inset = 3.25 }
local BAND_OUT, BAND_IN = 24 / 128, 41 / 128

function B.DialogSizes(piece)
  if not piece or piece <= 0 then piece = 32 end
  local d = B.DIALOG
  d.piece = piece
  d.outset = piece * BAND_OUT
  d.line = piece * (BAND_IN - BAND_OUT)
  d.inset = d.line - 1
  return d
end

local function Dialog(f)
  if not (NineSliceUtil and NineSliceUtil.ApplyLayoutByName) then return nil end
  local n = CreateFrame("Frame", "SiobiMinimapBorder", f)
  local ok = pcall(NineSliceUtil.ApplyLayoutByName, n, B.DIALOG.layout)
  if not ok or not (n.TopLeftCorner and n.BottomEdge) then n:Hide(); return nil end
  local d = B.DialogSizes(n.TopLeftCorner.GetWidth and n.TopLeftCorner:GetWidth())
  n:SetPoint("TOPLEFT", f, "TOPLEFT", -d.outset, d.outset)
  n:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", d.outset, -d.outset)
  return n
end

function B.Create(minimap)
  local f = CreateFrame("Frame", "SiobiMinimapFrame", minimap)
  f:SetFrameLevel(minimap:GetFrameLevel() + 5)   -- over the map and its pins, under the header's buttons
  B.frame = f
  -- the Game Menu's border when the client has it: its sizes set the map's
  local nine = Dialog(f)
  if nine then
    ns.LINE, ns.INSET = B.DIALOG.line, B.DIALOG.inset
    ns.MAP = ns.OUTER - 2 * ns.INSET
    minimap:SetSize(ns.MAP, ns.MAP)
  end
  f:SetPoint("TOPLEFT", minimap, "TOPLEFT", -ns.INSET, ns.INSET)
  f:SetPoint("BOTTOMRIGHT", minimap, "BOTTOMRIGHT", ns.INSET, -ns.INSET)
  if nine then
    B.nine, B.ok, B.kind = nine, true, "dialog"
    B.joined = false
    local bg = CreateFrame("Frame", "SiobiMinimapBackground", minimap:GetParent())
    bg:SetFrameLevel(math.max(0, minimap:GetFrameLevel() - 1))
    bg:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -2)
    bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
    local fill = bg:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(0.03, 0.03, 0.03, 0.85)
    B.bg = bg
    if SiobiMinimap then SiobiMinimap.Border = SiobiMinimap.GetBorder() end
    return f
  end
  B.kind = "drawn"
  local C, k, e = B.CORNER, BOX / TEX, 0.5 / TEX
  local pieces = {}
  -- corners (top left, top right, bottom left, bottom right)
  for _, c in ipairs({ { "TOPLEFT", 0, k, 0, k }, { "TOPRIGHT", 1 - k, 1, 0, k },
    { "BOTTOMLEFT", 0, k, 1 - k, 1 }, { "BOTTOMRIGHT", 1 - k, 1, 1 - k, 1 } }) do
    local t = Piece(f, c[2], c[3], c[4], c[5])
    t:SetSize(C, C); t:SetPoint(c[1])
    pieces[#pieces + 1] = t
  end
  -- edges: the middle column / row of each side, stretched
  local top = Piece(f, 0.5 - e, 0.5 + e, 0, k)
  top:SetPoint("TOPLEFT", C, 0); top:SetPoint("TOPRIGHT", -C, 0); top:SetHeight(C)
  local bottom = Piece(f, 0.5 - e, 0.5 + e, 1 - k, 1)
  bottom:SetPoint("BOTTOMLEFT", C, 0); bottom:SetPoint("BOTTOMRIGHT", -C, 0); bottom:SetHeight(C)
  local left = Piece(f, 0, k, 0.5 - e, 0.5 + e)
  left:SetPoint("TOPLEFT", 0, -C); left:SetPoint("BOTTOMLEFT", 0, C); left:SetWidth(C)
  local right = Piece(f, 1 - k, 1, 0.5 - e, 0.5 + e)
  right:SetPoint("TOPRIGHT", 0, -C); right:SetPoint("BOTTOMRIGHT", 0, C); right:SetWidth(C)
  f.edges = { top = top, bottom = bottom, left = left, right = right }
  f.corners = pieces
  B.ok = true
  B.joined = false
  -- the dark background, on a frame just under the map, never over it
  local bg = CreateFrame("Frame", "SiobiMinimapBackground", minimap:GetParent())
  bg:SetFrameLevel(math.max(0, minimap:GetFrameLevel() - 1))
  bg:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -2)
  bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
  local fill = bg:CreateTexture(nil, "BACKGROUND")
  fill:SetAllPoints()
  fill:SetColorTexture(0.03, 0.03, 0.03, 0.85)
  B.bg = bg
  if SiobiMinimap then SiobiMinimap.Border = SiobiMinimap.GetBorder() end
  return f
end

-- Another frame joined flush below (Hereabouts' list, attached): the bottom corners go square, the
-- sides running straight down and the bottom line across the full width, so the two read as one.
local function JoinNine(n, on)
  local o = B.DIALOG.outset
  n.BottomLeftCorner:SetShown(not on); n.BottomRightCorner:SetShown(not on)
  n.BottomEdge:SetShown(not on)
  if B.bg then B.bg:SetShown(not on) end   -- (the list's background takes over below the map)
  n.LeftEdge:ClearAllPoints(); n.RightEdge:ClearAllPoints(); n.BottomEdge:ClearAllPoints()
  n.LeftEdge:SetPoint("TOPLEFT", n.TopLeftCorner, "BOTTOMLEFT")
  n.RightEdge:SetPoint("TOPRIGHT", n.TopRightCorner, "BOTTOMRIGHT")
  if on then
    -- the sides run straight down (on into the list's); no bottom line: the map runs flush into the
    -- list below (which starts right at the map's bottom edge)
    n.LeftEdge:SetPoint("BOTTOMLEFT", n, "BOTTOMLEFT")
    n.RightEdge:SetPoint("BOTTOMRIGHT", n, "BOTTOMRIGHT")
    n.BottomEdge:SetPoint("BOTTOMLEFT", n, "BOTTOMLEFT", o, 0)
    n.BottomEdge:SetPoint("BOTTOMRIGHT", n, "BOTTOMRIGHT", -o, 0)
  else
    n.LeftEdge:SetPoint("BOTTOMLEFT", n.BottomLeftCorner, "TOPLEFT")
    n.RightEdge:SetPoint("BOTTOMRIGHT", n.BottomRightCorner, "TOPRIGHT")
    n.BottomEdge:SetPoint("BOTTOMLEFT", n.BottomLeftCorner, "BOTTOMRIGHT")
    n.BottomEdge:SetPoint("BOTTOMRIGHT", n.BottomRightCorner, "BOTTOMLEFT")
  end
end

function B.SetJoinedBelow(on)
  local f = B.frame
  if not f then return end
  on = on and true or false
  -- joined: four studs in all (our top two, the list's bottom two): our bottom corners and bottom
  -- line go, our sides run straight down into the list's, and the map runs flush into the list
  if B.nine then JoinNine(B.nine, on); B.joined = on; return end
  local C = B.CORNER
  local c, e = f.corners, f.edges
  c[3]:SetShown(not on); c[4]:SetShown(not on)
  local inset = on and 0 or C
  e.left:ClearAllPoints(); e.left:SetPoint("TOPLEFT", 0, -C); e.left:SetPoint("BOTTOMLEFT", 0, inset)
  e.right:ClearAllPoints(); e.right:SetPoint("TOPRIGHT", 0, -C); e.right:SetPoint("BOTTOMRIGHT", 0, inset)
  e.bottom:ClearAllPoints(); e.bottom:SetPoint("BOTTOMLEFT", inset, 0); e.bottom:SetPoint("BOTTOMRIGHT", -inset, 0)
  B.joined = on
end

-- For our other addons (Hereabouts attaches its list below the minimap): the frame, the border's
-- art and size, and the joined-below switch. Read only; nothing here changes Blizzard's frames.
SiobiMinimap = {
  API = 2,
  GetFrame = function() return B.frame end,
  SetJoinedBelow = function(on) ns.Try("joined", B.SetJoinedBelow, on) end,
  -- the border: kind "dialog" (the Game Menu's: layout, outset, line) or "drawn" (file, k, e, corner, line)
  GetBorder = function()
    if B.kind == "dialog" then
      -- inset: how far the map's bottom edge sits above our frame's bottom (the list starts there)
      return { kind = "dialog", layout = B.DIALOG.layout, outset = B.DIALOG.outset, line = B.DIALOG.line, inset = B.DIALOG.inset, piece = B.DIALOG.piece }
    end
    return { kind = "drawn", file = FILE, k = BOX / TEX, e = 0.5 / TEX, corner = B.CORNER, line = ns.LINE }
  end,
}
SiobiMinimap.Border = SiobiMinimap.GetBorder()   -- (API 1 readers; refreshed once the frame is made)
