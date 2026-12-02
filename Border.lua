-- The square frame: a thicker version of Hereabouts' bronze list border (so the two sit flush
-- together): Media/Border.tga (art-source/border.py), drawn at 2 texels per UI unit so it
-- stays smooth (0.1.4 / 0.1.5 stretched the game's 16-pixel tooltip border, which blurred). Drawn as
-- nine pieces: four 8-unit corners and the four edges stretched from the middle of each side. Its
-- inside corners are square, so the map (square, reaching under the border's inner edge) fills it
-- with no gaps; a dark background just under the map shows only if something's off.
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

function B.Create(minimap)
  local f = CreateFrame("Frame", "SiobiMinimapFrame", minimap)
  f:SetFrameLevel(minimap:GetFrameLevel() + 5)   -- over the map and its pins, under the header's buttons
  B.frame = f
  f:SetPoint("TOPLEFT", minimap, "TOPLEFT", -ns.INSET, ns.INSET)
  f:SetPoint("BOTTOMRIGHT", minimap, "BOTTOMRIGHT", ns.INSET, -ns.INSET)
  local C, k, e = B.CORNER, BOX / TEX, 0.5 / TEX
  local pieces = {}
  -- corners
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
  -- the dark background, on a frame just under the map, never over it
  local bg = CreateFrame("Frame", "SiobiMinimapBackground", minimap:GetParent())
  bg:SetFrameLevel(math.max(0, minimap:GetFrameLevel() - 1))
  bg:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -2)
  bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
  local fill = bg:CreateTexture(nil, "BACKGROUND")
  fill:SetAllPoints()
  fill:SetColorTexture(0.03, 0.03, 0.03, 0.85)
  B.bg = bg
  return f
end
