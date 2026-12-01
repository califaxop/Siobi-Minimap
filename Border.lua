-- The square frame, drawn like Hereabouts' list (so the two sit flush together): the game's own
-- tooltip border (Interface\Tooltips\UI-Tooltip-Border), tinted bronze, a little thicker than
-- Hereabouts' (edge 18 to its 16), over the game's tooltip background, dark. The map fills the
-- frame up to under the border's inner side, its corners rounded to the border's (Media/MapMask),
-- so there's no empty space in the corners.
-- (0.1.0 to 0.1.3 drew Forever's ring band, corners, etched marks and north triangle; replaced at
-- your request in 0.1.4 by this simpler border.)
local _, ns = ...
local B = {}
ns.Border = B

B.EDGE_FILE = "Interface\\Tooltips\\UI-Tooltip-Border"
B.BG_FILE = "Interface\\Tooltips\\UI-Tooltip-Background"
B.BRONZE = { 0.86, 0.66, 0.36 }       -- Hereabouts' border tint

function B.Create(minimap)
  local f = CreateFrame("Frame", "SiobiMinimapFrame", minimap, BackdropTemplateMixin and "BackdropTemplate" or nil)
  -- the background sits under the map (the map's own frame level is above it); the border over it
  f:SetFrameLevel(minimap:GetFrameLevel() + 5)   -- over the map and its pins, under the header's buttons
  B.frame = f
  f:SetPoint("TOPLEFT", minimap, "TOPLEFT", -ns.INSET, ns.INSET)
  f:SetPoint("BOTTOMRIGHT", minimap, "BOTTOMRIGHT", ns.INSET, -ns.INSET)
  if f.SetBackdrop then
    f:SetBackdrop({ edgeFile = B.EDGE_FILE, edgeSize = ns.EDGE })
    f:SetBackdropBorderColor(B.BRONZE[1], B.BRONZE[2], B.BRONZE[3], 1)
    B.ok = true
  end
  -- the dark background behind the map (shows only past the map's rounded corners), on a frame
  -- below the map so it never covers it
  local bg = CreateFrame("Frame", "SiobiMinimapBackground", minimap:GetParent(), BackdropTemplateMixin and "BackdropTemplate" or nil)
  bg:SetFrameLevel(math.max(0, minimap:GetFrameLevel() - 1))
  bg:SetAllPoints(f)
  if bg.SetBackdrop then
    bg:SetBackdrop({ bgFile = B.BG_FILE, tile = true, tileSize = 16, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    bg:SetBackdropColor(0.03, 0.03, 0.03, 0.85)
  end
  B.bg = bg
  return f
end
