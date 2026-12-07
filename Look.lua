-- (1.2.0) The frame look (SiobiMinimapDB.look "frame", the default; /smm look header for 1.1.0's).
-- The minimap as a map window in the player frame's bronze: the map fills the frame, the zone named
-- as the window's title on the top border's left (like the Zone Map's), a metal divider at the map's
-- bottom edge (Hereabouts' sections start right under it when its list is attached), the
-- coordinates small on the map's glass at the bottom right. N, E, S and W sit in the lip; the corner
-- buttons (tracking, the clock, the calendar, the add-on button, mail; the sun at the right) sit dim
-- under the title until the cursor comes over the map. Nothing of Blizzard's is reparented: frames
-- are anchored across, corrected by their effective scales (as PlaceDiel does), and placed again from
-- the same hooks as the header (Square.lua). The header look never runs any of this.
local _, ns = ...
local L = {}
ns.Look = L
L.on = false

local B = ns.Border
local WHITE = "Interface\\Buttons\\WHITE8X8"
local BRONZE = B.BRONZE
local HOVER = { 1, 0.86, 0.5 }    -- the border, lit
local TINT = 0.5                  -- how far toward it while hovered (0: no tint)
local ROW = 18                    -- the corner buttons' row
local ART = 16                    -- each button's art, tall, in the row
local GAP = 2                     -- between the row's buttons
local N_ROOM = 28                 -- kept clear at the top's middle, for N
local DIEL = 20                   -- the sun / moon, across
local REST = 0.55                 -- the corner buttons' alpha at rest
local FADE = 0.15                 -- seconds from rest to full (and back)
local LEAVE = 0.25                -- the cursor gone this long before they fade (map to clock: no flicker)
local LETTER = 9                  -- the compass letters' size
local LETTER_A = 0.9
local LIP = 4                     -- the letters, in from the bronze
local TICK = 3                    -- each letter's tick, on its inward side
local DIVIDER_A = 0.7
local ZONE = { 0.91, 0.77, 0.47 } -- the title's colour (Hereabouts' zone colour)
local GOLD = { 1, 0.82, 0 }       -- the coordinates'
local TITLE_SIZE = 14             -- the title's font size
local TITLE_H = 20                -- its plate, tall (centred on the top border)
local TITLE_PAD = 6               -- the zone's name in from the plate's ends
local COORD_SIZE = 11             -- the coordinates' font size
local COORD_LIFT = 4              -- above the divider
local COORD_RIGHT = 4 + 17 + 3    -- in from the bronze: clear of the zoom buttons' column (17 across)
local S_LIFT = 4                  -- S (and the lip's bottom) this much higher: clear of the divider
L.ROW, L.REST, L.TINT = ROW, REST, TINT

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
    t:SetTextColor(BRONZE[1], BRONZE[2], BRONZE[3], LETTER_A)
    t:SetText(d[1])
    local tick = f:CreateTexture(nil, "OVERLAY")
    tick:SetTexture(WHITE)
    tick:SetVertexColor(BRONZE[1], BRONZE[2], BRONZE[3], LETTER_A)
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
  local hyB = hy - S_LIFT                                   -- (the bottom: S clear of the divider)
  -- (on a map too small to keep them off the player arrow in its middle: none)
  local show = hx > 24 and hyB > 24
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
-- The divider: the bottom of the map's well, one pixel of bronze between the side borders
---------------------------------------------------------------------------
local function MakeDivider(f)
  local t = f:CreateTexture(nil, "OVERLAY")
  t:SetTexture(WHITE)
  t:SetVertexColor(BRONZE[1], BRONZE[2], BRONZE[3], DIVIDER_A)
  t:SetHeight(1)
  Crisp(t)
  L.divider = t
end
local function PlaceDivider()
  local t, m = L.divider, _G.Minimap
  if not (t and m) then return end
  local side = ns.LINE - ns.INSET           -- the band's inner edge, from the map's
  t:ClearAllPoints()
  t:SetPoint("BOTTOMLEFT", m, "BOTTOMLEFT", side, 0)
  t:SetPoint("BOTTOMRIGHT", m, "BOTTOMRIGHT", -side, 0)
end

---------------------------------------------------------------------------
-- The title: the zone's name on the top border's left, like a map window's (the Zone Map's), on a
-- small plate of our bronze only as wide as the name; a long subzone is cut short before N's room.
-- Blizzard's zone button lies over it (invisible): a click opens the map, its tooltip has the
-- whole name. The corner buttons' row sits under it, inside the map.
---------------------------------------------------------------------------
local function TitleBottom() return ns.LINE / 2 + TITLE_H / 2 end   -- from the frame's top
local function MakeTitle(f)
  local t = CreateFrame("Frame", "SiobiMinimapTitle", f)
  t:SetFrameLevel(f:GetFrameLevel() + 3)
  t:SetHeight(TITLE_H)
  t.fill = t:CreateTexture(nil, "BACKGROUND")
  t.fill:SetPoint("TOPLEFT", 1, -1); t.fill:SetPoint("BOTTOMRIGHT", -1, 1)
  t.fill:SetColorTexture(0.03, 0.03, 0.03, 0.92)
  t.border = SiobiMinimap.NewBorder(t)    -- (ours: tinted with the housing on hover)
  t.text = t:CreateFontString(nil, "OVERLAY")
  local path, _, flags = "Fonts\\FRIZQT__.TTF", nil, ""
  local hf = HeaderFont()
  if hf and hf.GetFont then local p, _, fl = hf:GetFont(); if type(p) == "string" then path, flags = p, fl or "" end end
  t.text:SetFont(path, TITLE_SIZE, flags)
  t.text:SetShadowOffset(1, -1); t.text:SetShadowColor(0, 0, 0, 0.9)
  t.text:SetJustifyH("LEFT")
  t.text:SetWordWrap(false)
  t.text:SetTextColor(ZONE[1], ZONE[2], ZONE[3])
  t.text:SetPoint("LEFT", t, "LEFT", TITLE_PAD, 0)
  L.title = t
end

function L.UpdateZone()
  local t, f = L.title, B.frame
  if not (t and f) then return end
  local z = (GetMinimapZoneText and GetMinimapZoneText()) or (GetRealZoneText and GetRealZoneText()) or ""
  t.text:SetText(z)
  t.text:SetWidth(0)
  local most = ns.OUTER / 2 - N_ROOM / 2 - 2 * TITLE_PAD        -- (the name stops before N's room)
  local w = math.min(Num(t.text:GetStringWidth()) or 0, most)
  if w <= 0 then w = math.min(80, most) end
  t.text:SetWidth(w)
  t:SetWidth(w + 2 * TITLE_PAD)
  t:ClearAllPoints()
  t:SetPoint("LEFT", f, "TOPLEFT", 0, -ns.LINE / 2)             -- flush left, centred on the top border
  L.titleW = w + 2 * TITLE_PAD
  -- Blizzard's zone button over it, the plate's size
  local zb = MinimapCluster and MinimapCluster.ZoneTextButton
  if zb then
    local k = Eff(t) / Eff(zb)
    zb:SetAlpha(0)            -- (its plate and text: our title names the zone; it stays clickable)
    zb:ClearAllPoints()
    zb:SetPoint("TOPLEFT", t, "TOPLEFT", 0, 0)
    zb:SetSize(L.titleW * k, TITLE_H * k)
    zb:SetFrameLevel(f:GetFrameLevel() + 4)
  end
end

---------------------------------------------------------------------------
-- The coordinates: Blizzard's text (it still writes it), small and gold on the map's glass at its
-- bottom right, just above the divider, left of the zoom buttons' column; no box
---------------------------------------------------------------------------
function L.PlaceCoords()
  local f, m = B.frame, _G.Minimap
  local pc, text = Coords()
  if not (f and m and pc and text) then return end
  local k = Eff(m) / REff(text)
  text:ClearAllPoints()
  text:SetPoint("BOTTOMRIGHT", m, "BOTTOMRIGHT", -((ns.LINE - ns.INSET) + COORD_RIGHT) * k, (1 + COORD_LIFT) * k)
  if text.SetJustifyH then text:SetJustifyH("RIGHT") end
  if text.GetFont and text.SetFont then
    local path, _, flags = text:GetFont()
    if path then text:SetFont(path, COORD_SIZE, flags or "") end
  end
  if text.SetShadowOffset then text:SetShadowOffset(1, -1); text:SetShadowColor(0, 0, 0, 1) end
  text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
  if pc.SetFrameStrata then pc:SetFrameStrata(f:GetFrameStrata() or "LOW") end
  pc:SetFrameLevel(f:GetFrameLevel() + 3)
end

---------------------------------------------------------------------------
-- The corner buttons: one row at the top left (tracking, the clock, the calendar, the add-on button,
-- mail when there's some), each the same height on screen by its own art; the sun at the top right.
-- A clear gap for N at the top's middle: the row shrinks rather than reach it.
---------------------------------------------------------------------------
local COMPARTMENT_TEXT_X, COMPARTMENT_TEXT_Y = 0.3, 0.5   -- "14" on its art's box (Square.lua's)
local function Items()
  local c = MinimapCluster
  local list = {}
  local t = type(c.Tracking) == "table" and c.Tracking or nil
  if t then list[#list + 1] = { b = t, art = type(t.Button) == "table" and t.Button or t, fill = 43 / 46 } end
  local clock = _G.TimeManagerClockButton
  if clock then list[#list + 1] = { b = clock, clock = true } end
  local cal = _G.GameTimeFrame
  if cal then list[#list + 1] = { b = cal, art = type(cal.StateTexture) == "table" and cal.StateTexture or cal, fill = 44 / 46 } end
  local ac = _G.AddonCompartmentFrame
  if ac then
    -- its art centred in it (Blizzard's sits off), "14" on the art's box
    for _, key in ipairs({ "StateTexture", "AddTexture" }) do
      local tx = ac[key]
      if type(tx) == "table" and tx.ClearAllPoints then tx:ClearAllPoints(); tx:SetPoint("CENTER") end
    end
    local tx = type(ac.Text) == "table" and ac.Text or nil
    if tx and tx.ClearAllPoints then tx:ClearAllPoints(); tx:SetPoint("CENTER", ac, "CENTER", COMPARTMENT_TEXT_X, COMPARTMENT_TEXT_Y) end
    list[#list + 1] = { b = ac, art = ac, fill = 36 / 44 }
  end
  local ind = type(c.IndicatorFrame) == "table" and c.IndicatorFrame or nil
  local mail = ind and type(ind.MailFrame) == "table" and ind.MailFrame or nil
  if mail and mail.IsShown and mail:IsShown() then list[#list + 1] = { b = ind, art = mail, fill = 1 } end
  return list, ind, mail
end

-- an item's art, in our frame's units, and how much bigger it should be (its art ART tall on screen)
local function Measure(it, fe)
  local b, art = it.b, it.art or it.b
  local aw, ah = Num(art.GetWidth and art:GetWidth()), Num(art.GetHeight and art:GetHeight())
  if not (aw and ah) then art = b; aw, ah = Num(b:GetWidth()), Num(b:GetHeight()) end
  aw, ah = aw or 23, ah or 23
  local be = Eff(b)
  local ae = art == b and be or REff(art)
  local hf = ah * ae / fe
  it.r = (ART / (it.fill or 1)) / hf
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
  it.ownW = tw + 4 * fe / ce
  it.ownH = ROW * fe / ce
  it.w = it.ownW * ce / fe
  it.r, it.dx, it.dy = 1, 0, 0
end

local function PlaceItems(f)
  local fe = Eff(f)
  local items, ind = Items()
  local x0 = ns.LINE + ns.PAD
  -- (under the title on the top border: moved down to clear it, never the title up)
  local yc = math.max(ns.LINE + ns.PAD, TitleBottom() + 2) + ROW / 2
  local room = ns.OUTER / 2 - N_ROOM / 2 - x0
  local total = 0
  for _, it in ipairs(items) do
    if it.clock then MeasureClock(it, fe) else Measure(it, fe) end
    total = total + it.w
  end
  total = total + GAP * math.max(0, #items - 1)
  local s = (total > room and total > 0) and room / total or 1
  L.shrink, L.rowWidth = s, total * s
  local level = f:GetFrameLevel() + 4
  local x = x0
  L.chrome = {}
  for _, it in ipairs(items) do
    local b = it.b
    if it.clock then
      b:SetScale(L.clockScale * s)
      b:SetSize(it.ownW, it.ownH)
      local ticker = _G.TimeManagerClockTicker
      if ticker and ticker.ClearAllPoints then ticker:ClearAllPoints(); ticker:SetPoint("CENTER", b, "CENTER", 0, 0) end
    else
      b:SetScale((Num(b:GetScale()) or 1) * it.r * s)
    end
    local k = Eff(b) / fe
    local w = it.w * s
    b:ClearAllPoints()
    b:SetPoint("CENTER", f, "TOPLEFT", (x + w / 2) / k - it.dx, -yc / k - it.dy)
    b:SetFrameLevel(level)
    if it.art and it.art ~= b and it.art.SetFrameLevel then it.art:SetFrameLevel(level + 1) end
    it.x, it.wPlaced = x, w
    x = x + w + GAP * s
    L.chrome[#L.chrome + 1] = b
  end
  L.rowEnd, L.items = x - GAP * s, items
  if ind then
    local seen = false
    for _, b in ipairs(L.chrome) do if b == ind then seen = true end end
    if not seen then L.chrome[#L.chrome + 1] = ind end
  end
  -- the sun / moon: DIEL across, at the right, on the row's middle
  local diel = MinimapCluster.DielFrame
  if diel then
    local w = Num(diel:GetWidth()) or 42
    local cur = w * Eff(diel) / fe
    diel:SetScale((Num(diel:GetScale()) or 1) * DIEL / cur)
    local k = Eff(diel) / fe
    local cx = ns.OUTER - ns.LINE - ns.PAD - DIEL / 2
    diel:ClearAllPoints()
    diel:SetPoint("CENTER", f, "TOPLEFT", cx / k, -yc / k)
    diel:SetFrameLevel(level)
    L.dielX = cx
    L.chrome[#L.chrome + 1] = diel
  end
end

function L.PlaceChrome()
  local f = B.frame
  if L.placing or not (f and MinimapCluster and L.on) then return end
  L.placing = true
  local ok, err = pcall(PlaceItems, f)
  L.placing = false
  L.dirty = true
  if not ok then error(err, 0) end
end

---------------------------------------------------------------------------
-- Quiet until used: the corner buttons at REST, full while the cursor is over the map or one of
-- them (fading FADE either way, LEAVE after it goes); the zoom buttons only then; the border a
-- touch brighter then. The driver also turns the compass with the map.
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
  local a = REST + (1 - REST) * k
  for _, b in ipairs(L.chrome or {}) do b:SetAlpha(a) end
  Zoom(k)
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
  elseif k > 0 then
    Zoom(k)   -- (Blizzard hides them when the cursor leaves the map for a corner button)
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
  PlaceDivider()
  L.rotating = Rotating() and true or false
  L.facing = nil
  L.PlaceCompass(nil)
  L.UpdateZone()
  L.PlaceCoords()
  L.PlaceChrome()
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

function L.Start(m)
  L.on = true
  local f = B.frame
  MakeCompass(f)
  MakeDivider(f)
  MakeTitle(f)
  L.AnchorFrame()
  L.driver = CreateFrame("Frame", nil, f)
  L.driver:SetScript("OnUpdate", function(self, dt) ns.Try("look", L.Step, self, dt) end)
  -- the mouse wheel zooms (Blizzard's own functions), unless the map already does something with it
  local zin, zout = _G.Minimap_ZoomIn, _G.Minimap_ZoomOut
  if (type(zin) == "function" or type(zout) == "function") and m.EnableMouseWheel
    and not (m.GetScript and m:GetScript("OnMouseWheel")) then
    m:EnableMouseWheel(true)
    m:SetScript("OnMouseWheel", function(_, delta)
      local fn = delta > 0 and _G.Minimap_ZoomIn or _G.Minimap_ZoomOut
      if type(fn) == "function" then pcall(fn) end
    end)
    L.wheel = true
  end
  for _, e in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do
    ns.On(e, function() L.UpdateZone() end)
  end
end
