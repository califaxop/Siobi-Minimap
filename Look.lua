-- (1.2.0) The frame look (SiobiMinimapDB.look "frame", the default; /smm look header for 1.1.0's).
-- The minimap as the player frame: one bronze housing, the map its well, a metal divider at the
-- map's bottom edge, and under it a nameplate row (the zone left, the coordinates right). With
-- Hereabouts attached below, its bar is that row (SiobiMinimap.SetNameplate); alone, we draw the row
-- inside the bottom of our own frame. N, E, S and W sit in the lip; the corner buttons (tracking, the
-- clock, the calendar, the add-on button, mail; the sun at the right) sit dim in the top corners
-- until the cursor comes over the map. Nothing of Blizzard's is reparented: frames are anchored
-- across, corrected by their effective scales (as PlaceDiel does), and placed again from the same
-- hooks as the header (Square.lua). The header look never runs any of this.
local _, ns = ...
local L = {}
ns.Look = L
L.on = false

local B = ns.Border
local WHITE = "Interface\\Buttons\\WHITE8X8"
local BRONZE = B.BRONZE
local HOVER = { 1, 0.86, 0.5 }    -- the border, lit
local TINT = 0.5                  -- how far toward it while hovered (0: no tint)
local ROW = 18                    -- the corner buttons' row, and our own nameplate row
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
local ZONE = { 0.91, 0.77, 0.47 } -- the zone's colour (Hereabouts' bar's)
local GOLD = { 1, 0.82, 0 }       -- the coordinates'
local ROW_PAD = 6                 -- our own row: the zone and the coordinates, in from the bronze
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
-- The frame's bottom: square while Hereabouts' bar is the nameplate; else room for our own row
-- (and our bronze bottom under it, unless a list is joined below)
---------------------------------------------------------------------------
function L.Extra()
  if not L.on or L.plate then return 0 end
  return ROW + (B.joined and 0 or (ns.LINE - ns.INSET))
end

function L.AnchorFrame()
  local f, m = B.frame, _G.Minimap
  if not (f and m) then return end
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", m, "TOPLEFT", -ns.INSET, ns.INSET)
  f:SetPoint("BOTTOMRIGHT", m, "BOTTOMRIGHT", ns.INSET, -(ns.INSET + L.Extra()))
end

function L.OnJoined()
  L.AnchorFrame()
  L.PlaceRow()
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
  -- (on a map too small to keep them off the player arrow in its middle: none)
  local show = hx > 24 and hy > 24
  L.compassShown = show
  for _, c in ipairs(L.compass) do
    c.text:SetShown(show)
    local a = c.a + (rot or 0)
    local vx, vy = math.sin(a), math.cos(a)
    if math.abs(vx) < 1e-9 then vx = 0 end
    if math.abs(vy) < 1e-9 then vy = 0 end
    -- where the ray from the middle meets the lip's inner rectangle
    local tx = vx ~= 0 and hx / math.abs(vx) or math.huge
    local ty = vy ~= 0 and hy / math.abs(vy) or math.huge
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
-- The nameplate row. Ours (nothing else names the zone): inside our frame's bottom, under the
-- divider. Hereabouts' (attached, API 5): its bar; we put the coordinates on it.
---------------------------------------------------------------------------
local function MakeRow(f)
  local row = CreateFrame("Frame", "SiobiMinimapNameplate", f)
  row:SetFrameLevel(f:GetFrameLevel() + 1)
  row:SetHeight(ROW)
  -- (its own dark fill only while a list is joined below: our background goes then)
  row.fill = row:CreateTexture(nil, "BACKGROUND")
  row.fill:SetAllPoints()
  row.fill:SetColorTexture(0.03, 0.03, 0.03, 0.85)
  row.zone = row:CreateFontString(nil, "OVERLAY")
  row.zone:SetFontObject(HeaderFont())
  row.zone:SetJustifyH("LEFT")
  row.zone:SetWordWrap(false)
  row.zone:SetTextColor(ZONE[1], ZONE[2], ZONE[3])
  L.row = row
end

function L.UpdateZone()
  if not L.row then return end
  local z = (GetMinimapZoneText and GetMinimapZoneText()) or (GetRealZoneText and GetRealZoneText()) or ""
  L.row.zone:SetText(z)
  L.FitZone()
end

-- the zone's text gets what's left of its row: the row, less its insets and the coordinates (as wide
-- as they've been: they never make the zone jitter while you walk)
function L.FitZone()
  local p, row = L.plate, L.row
  local host = p and p.bar or row
  local zone = p and p.zone or (row and row.zone)
  if not (host and zone and zone.SetWidth and host.GetWidth) then return end
  local _, text = Coords()
  local ze, he = REff(zone), Eff(host)
  if text and text.GetStringWidth and (text:GetText() or "") ~= "" then
    local w = Num(text:GetStringWidth())
    if w then L.coordW = math.max(L.coordW or 0, w * REff(text) / ze) end
  end
  local width = (Num(host:GetWidth()) or 0) * he / ze
  local left = p and 4 or ROW_PAD
  local right = (p and p.reserve or ROW_PAD) * he / ze
  local cw = L.coordW or 0
  zone:SetWidth(math.max(20, width - left - right - cw - (cw > 0 and 6 or 0)))
  -- our row: the zone's button (a click opens the map; its tooltip names the zone) over the text
  local z = MinimapCluster and MinimapCluster.ZoneTextButton
  if z and not p and row then
    local zz = Eff(z)
    local w = math.min(Num(zone:GetWidth()) or 0, Num(zone:GetStringWidth()) or 0)
    z:SetSize(math.max(20, w) * ze / zz, ROW * Eff(row) / zz)
  end
end

function L.PlaceRow()
  local f, row, m = B.frame, L.row, _G.Minimap
  if not (f and row and m) then return end
  local p = L.plate
  local side = ns.LINE - ns.INSET
  row:ClearAllPoints()
  row:SetPoint("TOPLEFT", m, "BOTTOMLEFT", side, 0)
  row:SetPoint("TOPRIGHT", m, "BOTTOMRIGHT", -side, 0)
  row:SetShown(not p)
  row.fill:SetShown(B.joined and true or false)
  row.zone:ClearAllPoints()
  row.zone:SetPoint("LEFT", row, "LEFT", ROW_PAD, 0)
  -- Blizzard's coordinates (it still writes them): right on the row, gold, no box; over the bar's
  -- background when the bar is Hereabouts' (its strata, a level above)
  local pc, text = Coords()
  if pc and text then
    local host = p and p.bar or row
    local right = p and p.reserve or ROW_PAD
    text:ClearAllPoints()
    text:SetPoint("RIGHT", host, "RIGHT", -right * Eff(host) / REff(text), 0)
    if text.SetJustifyH then text:SetJustifyH("RIGHT") end
    text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    if pc.SetFrameStrata and host.GetFrameStrata then
      local s = host:GetFrameStrata()
      if s then pc:SetFrameStrata(s) end
    end
    pc:SetFrameLevel((host:GetFrameLevel() or 0) + 3)
    if not L.coordsHooked and text.SetText then
      L.coordsHooked = true
      -- (wider coordinates than so far: the zone's text gives them room)
      local function Grew()
        local w = Num(text:GetStringWidth())
        local zone = L.plate and L.plate.zone or row.zone
        if w and zone and w * REff(text) / REff(zone) > (L.coordW or 0) + 0.5 then ns.Try("nameplate", L.FitZone) end
      end
      hooksecurefunc(text, "SetText", Grew)
      if text.SetFormattedText then hooksecurefunc(text, "SetFormattedText", Grew) end
    end
  end
  -- the zone's button: over our zone's text; parked (out of the way) while Hereabouts' bar names it
  local z = MinimapCluster and MinimapCluster.ZoneTextButton
  if z then
    z:SetAlpha(0)          -- (its plate, its text: ours names the zone; it stays clickable)
    z:ClearAllPoints()
    if p then
      z:SetSize(1, 1)
      z:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    else
      z:SetPoint("LEFT", row.zone, "LEFT", 0, 0)
      z:SetFrameLevel(f:GetFrameLevel() + 4)
    end
  end
  if not p then L.UpdateZone() else L.FitZone() end
end

function L.SetNameplate(bar, zoneText, reserve)
  if not (type(bar) == "table" and bar.GetEffectiveScale and bar.GetWidth) then bar = nil end
  local had = L.plate ~= nil
  if bar then
    L.plate = { bar = bar, zone = type(zoneText) == "table" and zoneText or nil, reserve = tonumber(reserve) or 0 }
  else
    L.plate = nil
  end
  if had ~= (bar ~= nil) then
    L.coordW = nil
    L.AnchorFrame()
    if ns.Square.applied then ns.Square.FitCluster() end
  end
  L.PlaceRow()
  L.PlaceChrome()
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
  local yc = ns.LINE + ns.PAD + ROW / 2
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
  L.PlaceRow()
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
  MakeRow(f)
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
    ns.On(e, function() if not L.plate then L.UpdateZone() end end)
  end
end
