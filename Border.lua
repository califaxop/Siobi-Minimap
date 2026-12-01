-- The square frame, in Forever's own minimap art (docs/M1_TECHNICAL_BREAKDOWN.md §5, §10).
--   Edges: slices of Forever's plain ring ("UI-HUD-Minimap-Frame-Circle"), one texel across the
--     middle of the matching side, stretched along the edge: that side's exact band, highlight,
--     dark rim, shadows and baked lighting. Drawn live from the game's own file; nothing copied.
--   Corners: Media/Corners.tga, the addon's only artwork (art-source/corners.py), soft and rounded.
--   Etched marks: the ring's six notches, each a small cut of the ring turned to lie along its edge
--     where a line from the centre through the notch meets the square, blended with a soft mask.
--   North: the ring's triangle ("UI-HUD-Minimap-Frame-Pointer"), on the top edge (fixed north).
local _, ns = ...
local B = {}
ns.Border = B

local RING = "UI-HUD-Minimap-Frame-Circle"
local POINTER = "UI-HUD-Minimap-Frame-Pointer"
local MEDIA = "Interface\\AddOns\\SiobiMinimap\\Media\\"
-- The ring's art is 506 texels across at 2x (253 at 1x); positions below are fractions of it, so
-- they hold for either file the client picks.
local N = 506
local S0, S1 = 32, 74            -- the slice across the band: texels in from the ring's outer edge
local MID = 200                  -- the band's middle, from the ring's centre (texels)
local NOTCHES = { 35, 153.5, 183, 232.5, 289, 328 }   -- degrees, counter-clockwise from 3 o'clock
local DECAL = 34                 -- a mark's cut, texels across (17 UI units)
local CORNER_TEX, CORNER_BOX = 128, 42   -- Media/Corners.tga: 128 texels; each corner's box: 42

-- the atlas's place in its file: left, right, top, bottom (from the client, never assumed)
local function AtlasBox(atlas)
  local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
  if not info or not info.file then return nil end
  return info.file, info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
end

-- a texture showing the part of an atlas between fractions fx0..fx1, fy0..fy1
local function Part(tex, atlas, fx0, fx1, fy0, fy1)
  local file, l, r, t, b = AtlasBox(atlas)
  if not file then return false end
  tex:SetTexture(file)
  tex:SetTexCoord(l + (r - l) * fx0, l + (r - l) * fx1, t + (b - t) * fy0, t + (b - t) * fy1)
  return true
end

-- The texture coordinates for a square cut of the ring centred on the band at angle theta,
-- turned by alpha (degrees, counter-clockwise) so its band lies along an edge.
function B.NotchCoords(l, r, t, b, theta, alpha)
  local th, a = math.rad(theta), math.rad(alpha)
  local cx, cy = 0.5 + (MID / N) * math.cos(th), 0.5 - (MID / N) * math.sin(th)
  local h = (DECAL / 2) / N
  local ca, sa = math.cos(-a), math.sin(-a)
  local function at(sx, sy)   -- a corner of the cut, as seen on screen (y up) -> the ring (y down)
    local ux, uy = ca * sx - sa * sy, sa * sx + ca * sy
    local fx, fy = cx + h * ux, cy - h * uy
    return l + (r - l) * fx, t + (b - t) * fy
  end
  local ulx, uly = at(-1, 1)
  local llx, lly = at(-1, -1)
  local urx, ury = at(1, 1)
  local lrx, lry = at(1, -1)
  return ulx, uly, llx, lly, urx, ury, lrx, lry
end

-- Where a mark sits: the outer edge point a line from the centre at theta meets, moved in to the
-- band's middle. Returns x, y from the frame's centre (UI units, y up) and the edge's normal.
function B.NotchPlace(half, theta)
  local th = math.rad(theta)
  local c, s = math.cos(th), math.sin(th)
  local normal
  if math.abs(c) > math.abs(s) then normal = c > 0 and 0 or 180 else normal = s > 0 and 90 or 270 end
  local t = half / math.max(math.abs(c), math.abs(s))
  local inset = (ns.BAND / 2)
  local nr = math.rad(normal)
  return c * t - math.cos(nr) * inset, s * t - math.sin(nr) * inset, normal
end

function B.Create(minimap)
  local f = CreateFrame("Frame", "SiobiMinimapFrame", minimap)
  f:SetFrameLevel(minimap:GetFrameLevel() + 5)   -- over the map and its pins, under the header's buttons
  B.frame = f
  local edge = ns.BAND - ns.OVERLAP
  f:SetPoint("TOPLEFT", minimap, "TOPLEFT", -edge, edge)
  f:SetPoint("BOTTOMRIGHT", minimap, "BOTTOMRIGHT", edge, -edge)
  local T, C = ns.BAND, CORNER_BOX / 2      -- the band's depth; a corner's box (UI units)

  -- the four edges: slices of the ring, one texel across, from the matching side
  local e = 0.25 / N
  local function Edge(fx0, fx1, fy0, fy1)
    local tex = f:CreateTexture(nil, "ARTWORK")
    B.ok = Part(tex, RING, fx0, fx1, fy0, fy1) and B.ok ~= false
    return tex
  end
  local top = Edge(0.5 - e, 0.5 + e, S0 / N, S1 / N)
  top:SetPoint("TOPLEFT", C, 0); top:SetPoint("TOPRIGHT", -C, 0); top:SetHeight(T)
  local bottom = Edge(0.5 - e, 0.5 + e, (N - S1) / N, (N - S0) / N)
  bottom:SetPoint("BOTTOMLEFT", C, 0); bottom:SetPoint("BOTTOMRIGHT", -C, 0); bottom:SetHeight(T)
  local left = Edge(S0 / N, S1 / N, 0.5 - e, 0.5 + e)
  left:SetPoint("TOPLEFT", 0, -C); left:SetPoint("BOTTOMLEFT", 0, C); left:SetWidth(T)
  local right = Edge((N - S1) / N, (N - S0) / N, 0.5 - e, 0.5 + e)
  right:SetPoint("TOPRIGHT", 0, -C); right:SetPoint("BOTTOMRIGHT", 0, C); right:SetWidth(T)
  f.edges = { top = top, bottom = bottom, left = left, right = right }

  -- the corners (the addon's own pieces)
  local k = CORNER_BOX / CORNER_TEX
  local corners = {}
  for _, c in ipairs({ { "TOPLEFT", 0, k, 0, k }, { "TOPRIGHT", 1 - k, 1, 0, k },
    { "BOTTOMLEFT", 0, k, 1 - k, 1 }, { "BOTTOMRIGHT", 1 - k, 1, 1 - k, 1 } }) do
    local tex = f:CreateTexture(nil, "ARTWORK")
    tex:SetTexture(MEDIA .. "Corners")
    tex:SetTexCoord(c[2], c[3], c[4], c[5])
    tex:SetSize(C, C)
    tex:SetPoint(c[1])
    corners[#corners + 1] = tex
  end
  f.corners = corners

  -- the etched marks, cut from the ring and turned to their edge, softened at their ends
  local file, l, r, t, b = AtlasBox(RING)
  f.marks = {}
  if file then
    for _, theta in ipairs(NOTCHES) do
      local tex = f:CreateTexture(nil, "ARTWORK", nil, 2)
      tex:SetTexture(file)
      tex:SetSize(DECAL / 2, DECAL / 2)
      tex.theta = theta
      if f.CreateMaskTexture then
        local ok, mask = pcall(f.CreateMaskTexture, f)
        if ok and mask then
          mask:SetTexture(MEDIA .. "SoftDot", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
          mask:SetAllPoints(tex)
          tex:AddMaskTexture(mask)
          B.masked = true
        end
      end
      f.marks[#f.marks + 1] = tex
    end
  end

  -- north: the ring's own triangle, on the top edge (fixed north only)
  local north = f:CreateTexture(nil, "ARTWORK", nil, 3)
  Part(north, POINTER, 210 / N, 296 / N, 20 / N, 74 / N)
  north:SetSize(43, 27)
  north:SetPoint("TOP", f, "TOP", 0, 6)
  f.north = north

  B.Layout()
  return f
end

-- the marks' places follow the frame's size
function B.Layout()
  local f = B.frame
  if not f then return end
  local half = (ns.MAP / 2) + (ns.BAND - ns.OVERLAP)
  local file, l, r, t, b = AtlasBox(RING)
  for _, tex in ipairs(f.marks) do
    local x, y, normal = B.NotchPlace(half, tex.theta)
    tex:ClearAllPoints()
    tex:SetPoint("CENTER", f, "CENTER", x, y)
    if file then tex:SetTexCoord(B.NotchCoords(l, r, t, b, tex.theta, normal - tex.theta)) end
  end
end

-- the triangle marks north on a fixed map; when the map turns, Blizzard's own pointer is hidden
-- with the round frame, and ours too (on a square it couldn't follow a circle)
function B.SetRotating(rotating)
  if B.frame then B.frame.north:SetShown(not rotating) end
end
