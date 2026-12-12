-- Making Blizzard's own minimap square (docs/M1_TECHNICAL_BREAKDOWN.md §3, §4, §6). Nothing is
-- replaced: the real Minimap keeps drawing the map, the player arrow, pins and tracking; it only
-- gets a square mask and a square size, and Forever's round frame is hidden for ours (Border.lua).
-- Blizzard puts the round mask and frame back in MinimapCluster:UpdateMinimapConfig (at load and
-- whenever "rotate minimap" changes), so a hook (it runs after Blizzard's code, changing none of
-- it) puts ours back each time.
local _, ns = ...
local Q = {}
ns.Square = Q

local SQUARE = "Interface\\Buttons\\WHITE8X8"
Q.applied = false

-- Forever's round frame: hidden (alpha 0, so Blizzard's own Show / SetAtlas calls change nothing)
local function HideRound()
  for _, name in ipairs({ "MinimapCompassTexture", "MinimapCompassTextureUnderlay" }) do
    local t = _G[name]
    if t and t.SetAlpha then t:SetAlpha(0) end
  end
end

-- Quest (and task, archaeology) areas: the game rings them where they meet the edge of a round
-- minimap (its "blob ring"). On a square map that ring is drawn inside, as a faint circle round
-- you; its size goes to 0 and it's hidden. The areas' own outline and fill stay. (Minimap API:
-- Set<Quest|Task|Arch>BlobRingScalar / RingAlpha, each used only if this client has it.)
Q.blobRings = 0
local function HideBlobRings(m)
  local n = 0
  for _, kind in ipairs({ "Quest", "Task", "Arch" }) do
    local scalar, alpha = m["Set" .. kind .. "BlobRingScalar"], m["Set" .. kind .. "BlobRingAlpha"]
    if type(scalar) == "function" and pcall(scalar, m, 0) then n = n + 1 end
    if type(alpha) == "function" then pcall(alpha, m, 0) end
  end
  Q.blobRings = n
end

-- the day / night badge (Forever's DielFrame, 42 across): in line with the header's row, right of
-- the add-on button, centred on the row's middle and in the room between the button and the
-- border (the same gap each side; it never touches the border), 26 across (less if the room is
-- smaller). Forever sets its scale and place
-- when Edit Mode's size changes; ours goes back on after (the SetEditModeScale hook).
Q.dielSize = 0
local DIEL_SIZE, DIEL_GAP = 26, 3  -- the sun, across, and its gap to the add-on button and the border
-- (1.1.0) with the zone named by Hereabouts (Q.zoneShown false) the row is shorter: the sun 30
-- across (its top 0.5 clear of the border's band at the row's middle)
local DIEL_BIG = 30
-- the sun's frame's right edge to the border, at most (1.1.0 test 5: 2.5, so its art, about 2 in
-- from its frame's edge at 30, sits 4.5 from the band like the tracking button on the left: 6.5
-- left dead space on its right)
local DIEL_EDGE = 2.5
local function PlaceDiel()
  local diel = MinimapCluster and MinimapCluster.DielFrame
  local f = ns.Border.frame
  if not (diel and f) then return end
  local w = diel:GetWidth()
  if not w or w <= 0 then w = 42 end
  local room = (ns.OUTER - ns.LINE) - Q.rowEnd                    -- the row's end to the border
  local d = math.max(16, math.min(w, Q.zoneShown and DIEL_SIZE or DIEL_BIG, room - 2 * DIEL_GAP))
  local k = d / w                          -- its scale in the map's own units (its parent is the map's container)
  -- its middle, from the frame's left: centred in the room, at most 6.5 in from the border (1.1.0: a
  -- shorter row leaves the sun at the row's right end, not floating in the middle)
  local x = (ns.OUTER - ns.LINE) - math.min((room - d) / 2, DIEL_EDGE) - d / 2
  local y = ns.LINE + ns.PAD + Q.rowHeight / 2                    -- the row's middle, from the top
  diel:SetScale(k)
  diel:ClearAllPoints()
  diel:SetPoint("CENTER", f, "TOPLEFT", x / k, -y / k)            -- (offsets in its own units)
  diel:SetFrameLevel(f:GetFrameLevel() + 4)
  Q.dielSize = d
end

-- the indoor / special map (Blizzard_HybridMinimap) has its own round mask
local function SquareHybrid()
  local h = _G.HybridMinimap
  if h and h.CircleMask and h.CircleMask.SetTexture then
    h.CircleMask:SetTexture(SQUARE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    Q.hybrid = true
  end
end

-- The cluster (Edit Mode's minimap box) is sized by Blizzard to all its parts plus 20 of padding,
-- with a header row above the map. Ours is exactly the frame: the header's buttons (tracking, the
-- zone, the clock, the calendar, the add-on button, the mail) sit inside it, at its top left, clear
-- of the border. (Blizzard re-sizes the cluster in its Layout and re-places the header in
-- SetHeaderUnderneath and UpdateMinimapConfig; hooks put ours back after each, changing none of
-- Blizzard's code. Edit Mode's "header underneath" has nothing to move: the row stays top left.)
Q.headerUnderneath = false
Q.rowHeight = 23                 -- the zone's plate (152 x 23): the row's height
Q.rowEnd = 0                     -- where the row ends, from the frame's left
-- the add-on button's box fills 36 of its art's 44 rows; the tracking button's 43 of 46 (Forever's
-- 2x art, file 8026708: ui-hud-minimap-addon-indicator, ui-hud-minimap-tracking-button)
local COMPARTMENT_ART = (43 / 46) / (36 / 44)
-- (test 4) placed by its art, centred in it: its box 18.5 across (37 of 46 columns of 23), 1 clear
-- of the calendar's box (whose art ends 0.5 inside its frame)
-- (test 6) placed against the calendar's art, not its frame (Forever's calendar frame is wider than
-- its art: test 5's "14" sat about 6 to the right), touching it like the other buttons; and 0.6 down
-- (its box sits half a unit high in its art: rows 3..39 of 44; the calendar's 2..45 of 46)
local COMPARTMENT_HALF, COMPARTMENT_GAP, CAL_MARGIN, COMPARTMENT_Y = 37 / 46 * 23 / 2, 0, 0.5, -0.6
local COMPARTMENT_TEXT_X, COMPARTMENT_TEXT_Y = 0.3, 0.5
local CAL_OVERLAP = 4            -- the calendar overlaps the plate's right by 4 (Forever's anchor)
-- (1.1.0 test 7) the row's buttons spaced alike: in game the tracking button and the calendar sat
-- 0.6 from the plate (they looked to clip into it), the add-on button 3.6 from the calendar; the
-- tracking button and the calendar each go 3 further out
local ROW_SPACE = 3
local PLATE, ZONE_TEXT = 152, 110  -- the zone's plate and its text, as Blizzard makes them
-- (1.1.0) Hereabouts attached below, its bar naming the zone (SiobiMinimap.SetZoneShown): the zone's
-- text goes and the plate shrinks to a snug box round the clock (Q.ClockPlate), its text on the
-- plate's middle. Tracking, the clock, the calendar and the add-on button all stay.
Q.zoneShown = true
local PLATE_CLOCK = 34           -- (if the clock's font can't be measured)
local CLOCK_PAD = 5              -- (test 4) the plate: the widest time ("00:00") plus this each side
local TICKER_X, TICKER_Y = 3, 1  -- Blizzard's spot for the clock's text in its button (put back)
local function Outer() return ns.OUTER end

-- (1.1.0 test 8) a frame's own anchors, kept before we move it and put back exactly (in game the
-- clock came back off its spot when the zone showed again: TICKER_X/Y and -4 are only a fallback)
local function SavePoints(fr)
  if not (fr and fr.GetNumPoints and fr.GetPoint) then return nil end
  local ok, n = pcall(fr.GetNumPoints, fr)
  if not (ok and type(n) == "number" and n > 0) then return nil end
  local pts = {}
  for i = 1, n do pts[i] = { fr:GetPoint(i) } end
  return pts
end
local function RestorePoints(fr, pts)
  if not (fr and pts and pts[1]) then return false end
  fr:ClearAllPoints()
  for _, p in ipairs(pts) do fr:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
  return true
end

local function PlaceContainer(container)
  container:ClearAllPoints()
  container:SetPoint("TOP", MinimapCluster, "TOP", 0, 0)
end

local function Raise(frame, level) if type(frame) == "table" and frame.SetFrameLevel then frame:SetFrameLevel(level) end end

-- the plate's art to the plate's width (Blizzard's OnButtonStateChanged sets it back to the atlas's
-- 152 on every hover and click: a hook puts ours back after it)
function Q.SizePlate()
  local z = MinimapCluster and MinimapCluster.ZoneTextButton
  if not (z and Q.plate) then return end
  for _, key in ipairs({ "StateTexture", "AddTexture" }) do
    local t = z[key]
    if type(t) == "table" and t.SetWidth then t:SetWidth(Q.plate) end
  end
end

-- (1.1.0) For Hereabouts: false while its bar under the map names the zone
function Q.SetZoneShown(on)
  on = on ~= false
  if on == Q.zoneShown then return end
  Q.zoneShown = on
  if Q.frameLook then return end   -- (1.2.0: the frame look names the zone on its islet)
  if Q.applied then Q.PlaceHeader(); PlaceDiel() end
end

-- (test 4) the clock-only plate: snug round the clock's widest time, measured in its own font
-- (test 5) the clock-only plate: the clock's text in the add-on button's font, at its size on
-- screen, centred on the plate the way "14" is on its button; Blizzard's font and spot put back when
-- the zone shows again
function Q.ClockFont(own)
  local ticker = _G.TimeManagerClockTicker
  local ac, z = _G.AddonCompartmentFrame, MinimapCluster and MinimapCluster.ZoneTextButton
  if not (ticker and ticker.SetFont and z) then return end
  if own then
    if not Q.tickerFont then Q.tickerFont = { ticker:GetFont() }; Q.tickerPoints = SavePoints(ticker) end
    local t = ac and type(ac.Text) == "table" and ac.Text or nil
    local path, size, flags
    if t and t.GetFont then path, size, flags = t:GetFont() end
    if path and size then
      local k
      local ok1, te = pcall(t.GetEffectiveScale, t)
      local ok2, ce = pcall(ticker.GetEffectiveScale, ticker)
      if ok1 and ok2 and type(te) == "number" and type(ce) == "number" and ce > 0 then k = te / ce
      else k = 0.9 * ((ac.GetScale and ac:GetScale()) or 1) end   -- (Blizzard's 0.9 on its text, and its scale)
      ticker:SetFont(path, size * k, flags or "")
      Q.clockFont = size * k
    end
    ticker:ClearAllPoints()
    ticker:SetPoint("CENTER", z, "CENTER", 0, 0)
  elseif Q.tickerFont then
    local f = Q.tickerFont
    if f[1] and f[2] then ticker:SetFont(f[1], f[2], f[3] or "") end
    if not RestorePoints(ticker, Q.tickerPoints) then
      ticker:ClearAllPoints()
      local clock = _G.TimeManagerClockButton
      if clock then ticker:SetPoint("CENTER", clock, "CENTER", TICKER_X, TICKER_Y) end
    end
    Q.tickerFont, Q.clockFont, Q.tickerPoints = nil, nil, nil
  end
end

function Q.ClockPlate()
  local ticker, f = _G.TimeManagerClockTicker, ns.Border.frame
  if not (ticker and ticker.GetFont and f) then return PLATE_CLOCK end
  local path, size, flags = ticker:GetFont()
  if not (path and size) then return PLATE_CLOCK end
  Q.measure = Q.measure or f:CreateFontString(nil, "OVERLAY")
  Q.measure:SetAlpha(0)
  Q.measure:SetFont(path, size, flags or "")
  Q.measure:SetText("00:00")
  local w = Q.measure:GetStringWidth()
  if not (w and w > 0) then return PLATE_CLOCK end
  return math.ceil(w) + 2 * CLOCK_PAD
end

function Q.PlaceHeader()
  local c, f = MinimapCluster, ns.Border.frame
  local z = c and c.ZoneTextButton
  if not (z and f) then return end
  local level = f:GetFrameLevel() + 4
  -- the tracking button hangs off the plate's left (Blizzard's anchor): the plate goes right by its
  -- width so the button's own left edge lands clear of the border
  local t = type(c.Tracking) == "table" and c.Tracking or nil
  local tb = t and type(t.Button) == "table" and t.Button or nil
  local tw = t and t:GetWidth() or 0
  local bw = tb and tb:GetWidth() or tw
  local left = ns.LINE + ns.PAD + tw / 2 + math.max(tw, bw) / 2 + (t and ROW_SPACE or 0)
  local h = z:GetHeight()
  if h and h > 0 then Q.rowHeight = h end
  -- the plate narrows just enough to leave the sun its room at the row's end (its art has stretch
  -- margins, so it narrows cleanly); its text narrows with it, clear of the clock
  local function W(fr, def) local x = type(fr) == "table" and fr.GetWidth and fr:GetWidth(); return (x and x > 0) and x or def end
  local cal, ac = _G.GameTimeFrame, _G.AddonCompartmentFrame
  -- (1.1.0) the add-on button's box as big on screen as the tracking button's: its frame measured
  -- live against the tracking button's, times ART (its art fills less of its frame)
  Q.compartmentScale = nil
  if ac and tb and ac.SetScale then
    local want = (tb:GetHeight() or 0) * (tb:GetEffectiveScale() or 1)
    local have = (ac:GetHeight() or 0) * (ac:GetEffectiveScale() or 1)
    if want > 0 and have > 0 then
      ac:SetScale((ac:GetScale() or 1) * want / have * COMPARTMENT_ART)
      Q.compartmentScale = ac:GetScale()
    end
  end
  -- the add-on button's middle right of the calendar (in its own units), and its right end
  local r = 1
  if ac and cal and ac.GetEffectiveScale and cal.GetEffectiveScale then
    local ae, ce = ac:GetEffectiveScale(), cal:GetEffectiveScale()
    if ae and ce and ce > 0 then r = ae / ce end
  end
  local acX = (COMPARTMENT_GAP - CAL_MARGIN) / r + COMPARTMENT_HALF
  local acRight = ac and (acX + W(ac, 23) / 2) * r or 0
  local tail = -CAL_OVERLAP + ROW_SPACE + W(cal, 23) + acRight
  local plate
  if Q.zoneShown then
    local over = (left + PLATE + tail + 2 * DIEL_GAP + DIEL_SIZE) - (ns.OUTER - ns.LINE)
    plate = PLATE - math.max(0, math.min(30, over))
  else
    Q.ClockFont(true)
    plate = Q.ClockPlate()
  end
  if Q.zoneShown then Q.ClockFont(false) end
  Q.plate = plate
  z:SetWidth(plate)
  Q.SizePlate()
  local zt = _G.MinimapZoneText
  if zt and zt.SetWidth then zt:SetWidth(math.max(1, ZONE_TEXT - (PLATE - plate))) end
  if zt and zt.SetAlpha then zt:SetAlpha(Q.zoneShown and 1 or 0) end   -- (alpha: Blizzard keeps writing it)
  -- the clock: Blizzard's spot (the plate's right end), or centred on the clock-only plate
  local clock = _G.TimeManagerClockButton
  if clock and (not Q.zoneShown or Q.clockMoved) then
    if Q.zoneShown then
      if not RestorePoints(clock, Q.clockPoints) then
        clock:ClearAllPoints()
        clock:SetPoint("TOPRIGHT", z, "TOPRIGHT", -4, 0)   -- (fallback: nothing kept)
      end
      Q.clockMoved, Q.clockPoints = nil, nil
    else
      if not Q.clockMoved then Q.clockPoints = SavePoints(clock) end
      clock:ClearAllPoints()
      clock:SetPoint("CENTER", z, "CENTER", 0, 0)   -- (its text is anchored on the plate: Q.ClockFont)
      Q.clockMoved = true
    end
  end
  z:ClearAllPoints()
  z:SetPoint("TOPLEFT", f, "TOPLEFT", left, -(ns.LINE + ns.PAD))
  -- (test 7) Blizzard's anchors for the tracking button and the calendar, each ROW_SPACE further out
  if t then t:ClearAllPoints(); t:SetPoint("RIGHT", z, "LEFT", -ROW_SPACE, 0) end
  if cal then cal:ClearAllPoints(); cal:SetPoint("TOPLEFT", z, "TOPRIGHT", -CAL_OVERLAP + ROW_SPACE, 0) end
  Raise(z, level); Raise(t, level); Raise(tb, level + 1)
  Raise(_G.GameTimeFrame, level)
  Raise(c.IndicatorFrame, level)
  Raise(_G.TimeManagerClockButton, level + 1)
  -- the add-on button: Blizzard hangs it under the calendar; it joins the row, right of the calendar
  if ac and cal then
    -- (test 4) its art centred in it, the button placed by its art's box: 1 clear of the calendar
    for _, key in ipairs({ "StateTexture", "AddTexture" }) do
      local tx = ac[key]
      if type(tx) == "table" and tx.ClearAllPoints then tx:ClearAllPoints(); tx:SetPoint("CENTER") end
    end
    -- (test 7) "14" on its art's box, not its frame's middle (the box sits 0.5 high and 0.3 right in
    -- its art: rows 3..39 of 44, columns 5..42 of 46); its own units
    local tx = type(ac.Text) == "table" and ac.Text or nil
    if tx and tx.ClearAllPoints then tx:ClearAllPoints(); tx:SetPoint("CENTER", ac, "CENTER", COMPARTMENT_TEXT_X, COMPARTMENT_TEXT_Y) end
    ac:ClearAllPoints()
    local calArt = type(cal.StateTexture) == "table" and cal.StateTexture.GetRight and cal.StateTexture or cal
    ac:SetPoint("CENTER", calArt, "RIGHT", acX, COMPARTMENT_Y / r)
    Q.compartmentTo = calArt == cal and "calendar frame" or "calendar art"
    Raise(ac, level)
    Q.compartment = true
  end
  Q.rowEnd = left + plate + tail
  Q.header = true
end

local fitting = false
function Q.FitCluster()
  local c = MinimapCluster
  local container = c and c.MinimapContainer
  if not container or fitting then return end
  fitting = true
  local s = container:GetScale()
  if not s or s <= 0 then s = 1 end
  local side = Outer() * s
  local extra = (Q.frameLook and ns.Look and ns.Look.Extra() or 0) * s   -- (1.2.0: none since test 2; kept for the API)
  c:SetSize(side, side + extra)
  fitting = false
end

-- The player's coordinates (Blizzard's own MinimapCluster.MinimapContainer.PlayerCoords, shown by
-- the "minimap coordinates" setting): inside the frame, at the map's bottom middle (clear of the
-- border), in a small box
-- drawn like Hereabouts' session bars (the game's tooltip border, tinted bronze, over a dark
-- background) so they read on any ground. Blizzard still writes the text.
local BRONZE = ns.Border.BRONZE
local function PlaceCoords()
  local container = MinimapCluster and MinimapCluster.MinimapContainer
  local pc = container and container.PlayerCoords
  local f = ns.Border.frame
  if not (pc and f) then return end
  pc:ClearAllPoints()
  pc:SetPoint("BOTTOM", Minimap, "BOTTOM", 0, (ns.LINE - ns.INSET) + ns.PAD + 5)   -- the box reaches 5 below the text
  pc:SetFrameLevel(f:GetFrameLevel() + 3)
  if not Q.coordsBack then
    local back = CreateFrame("Frame", "SiobiMinimapCoords", container, BackdropTemplateMixin and "BackdropTemplate" or nil)
    back:SetPoint("CENTER", pc, "CENTER", 0, 0)
    back:SetSize(84, 20)
    if back.SetBackdrop then
      back:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
      back:SetBackdropColor(0.03, 0.03, 0.03, 0.6)
      back:SetBackdropBorderColor(BRONZE[1], BRONZE[2], BRONZE[3], 1)
    end
    Q.coordsBack = back
    local text = pc.CoordText
    if text then
      -- Blizzard empties the text when there's no position (or the setting is off): no box then
      local function Sync() back:SetShown((text:GetText() or "") ~= "") end
      hooksecurefunc(text, "SetText", Sync)
      hooksecurefunc(text, "SetFormattedText", Sync)
      Sync()
    end
  end
  Q.coordsBack:SetFrameLevel(f:GetFrameLevel() + 2)
  Q.coords = true
end

-- Blizzard's zoom buttons (+ and -) are placed for the round map's lower right, and shown only
-- while the mouse is over the map. They go inside the frame in its bottom right corner (clear of the
-- border, away from the map's pins, which crowd its middle), + over -, and stay shown (Blizzard hides
-- them when the mouse leaves the map; a post-hook on that shows them again).
local ZOOM_W, IN_H, OUT_H, ZOOM_GAP = 17, 17, 9, 2
local function ShowZoom()
  local m = _G.Minimap
  if m and m.ZoomIn then m.ZoomIn:Show() end
  if m and m.ZoomOut then m.ZoomOut:Show() end
end
local function PlaceZoom()
  local m, f = _G.Minimap, ns.Border.frame
  if not (m and f) then return end
  local edge = ns.MAP / 2 - (ns.LINE - ns.INSET) - ns.PAD              -- the corner, clear of the border's line
  local x = edge - ZOOM_W / 2
  -- (1.2.0, the frame look: over the coordinates, which sit in that corner)
  local outY = -edge + OUT_H / 2 + (Q.frameLook and ns.Look and ns.Look.ZoomLift() or 0)
  local inY = outY + OUT_H / 2 + ZOOM_GAP + IN_H / 2
  local level = f:GetFrameLevel() + 3
  for key, y in pairs({ ZoomIn = inY, ZoomOut = outY, ZoomHitArea = (inY + outY) / 2 }) do
    local b = m[key]
    if b then
      b:ClearAllPoints()
      b:SetPoint("CENTER", m, "CENTER", x, y)
      if key ~= "ZoomHitArea" then b:SetFrameLevel(level) end
    end
  end
  if not Q.frameLook then ShowZoom() end   -- (1.2.0, the frame look: shown while the cursor is over the map)
  Q.zoom = true
end

-- The group finder's eye (QueueStatusButton, shown while you're queued or listed): Forever puts it
-- by the minimap's centre (-68, -68 in Edit Mode's default layout, Camelot's
-- EditModePresetLayoutConstants), on the round map's rim, which on the square map is well inside it.
-- In its default spot it goes in the map's bottom left corner, clear of the border's line like the
-- zoom buttons in the other corner. Moved in Edit Mode, it stays where you put it. Placed again after
-- Blizzard places it (its UpdateDefaultAnchor: Edit Mode layouts, the minimap's scale) (1.0.3).
Q.queue = "not seen"
local function PlaceQueue()
  local b, m = _G.QueueStatusButton, _G.Minimap
  if not (b and m and b.SetPoint) then Q.queue = "no QueueStatusButton" return end
  if type(b.IsInDefaultPosition) == "function" and not b:IsInDefaultPosition() then
    Q.queue = "moved in Edit Mode: left there"
    return
  end
  local inset = (ns.LINE - ns.INSET) + ns.PAD                  -- map units, from the map's edge
  local k = m:GetEffectiveScale() / b:GetEffectiveScale()      -- (the eye's parent is UIParent, with its own scale)
  -- (1.2.0, the frame look: above the clock's row in that corner)
  local lift = (Q.frameLook and ns.Look) and ns.Look.QueueLift() or 0
  b:ClearAllPoints()
  b:SetPoint("BOTTOMLEFT", m, "BOTTOMLEFT", inset * k, (inset + lift) * k)
  Q.queue = "bottom left corner"
end
Q.PlaceQueue = PlaceQueue

-- Minimap buttons from other addons (LibDBIcon-1.0, used by most): it places each one round the
-- map's edge by asking GetMinimapShape(), but only when the button is made or moved. Buttons made
-- before we said "SQUARE" sat on a circle inside the map; they're placed again, by LibDBIcon itself.
local function DBIcon() return LibStub and LibStub("LibDBIcon-1.0", true) end
function Q.RefreshButtons()
  local lib = DBIcon()
  if not lib then Q.buttons = "no LibDBIcon" return end
  if type(lib.SetButtonRadius) == "function" and type(lib.radius) == "number" then
    lib:SetButtonRadius(lib.radius)        -- its own call: re-places every button, keeps its radius
    local n = 0
    if type(lib.GetButtonList) == "function" then n = #lib:GetButtonList() end
    Q.buttons = n .. " placed again"
  else
    Q.buttons = "LibDBIcon without SetButtonRadius"
  end
end

-- ...and, by default, gathered into Blizzard's add-on button (AddonCompartmentFrame, the one that
-- shows a count) instead of sitting on the map: each is added to its list with LibDBIcon's own
-- AddButtonToCompartment and its map button hidden (LibDBIcon:Hide, which saves nothing). /smm
-- buttons map puts them back on the map (after a /reload); ones we added to the list come off it.
function Q.HouseButtons()
  local lib = DBIcon()
  if not lib then Q.housed = "no LibDBIcon" return end
  for _, k in ipairs({ "GetButtonList", "AddButtonToCompartment", "IsButtonInCompartment", "Hide" }) do
    if type(lib[k]) ~= "function" then Q.housed = "LibDBIcon without " .. k .. " (left on the map)" return end
  end
  if not _G.AddonCompartmentFrame then Q.housed = "no add-on button (left on the map)" return end
  ns.db.housed = ns.db.housed or {}
  local n = 0
  for _, name in ipairs(lib:GetButtonList()) do
    if ns.db.buttonsInMenu then
      if not lib:IsButtonInCompartment(name) then
        lib:AddButtonToCompartment(name)
        ns.db.housed[name] = true
      end
      lib:Hide(name)
      n = n + 1
    elseif ns.db.housed[name] then
      if type(lib.RemoveButtonFromCompartment) == "function" then lib:RemoveButtonFromCompartment(name) end
      ns.db.housed[name] = nil
    end
  end
  Q.housed = ns.db.buttonsInMenu and (n .. " in the add-on button") or "on the map"
  if not Q.watching and type(lib.RegisterCallback) == "function" then
    Q.watching = true          -- buttons made later (LibDBIcon tells its listeners)
    pcall(lib.RegisterCallback, ns, "LibDBIcon_IconCreated", function() ns.Try("buttons", Q.HouseButtons) end)
  end
end

function Q.Apply()
  local m = _G.Minimap
  if not m then return end
  m:SetMaskTexture(SQUARE)
  m:SetSize(ns.MAP, ns.MAP)
  local outer = Outer()
  local container = MinimapCluster and MinimapCluster.MinimapContainer
  if container then container:SetSize(outer, outer); PlaceContainer(container) end
  if MinimapBackdrop then MinimapBackdrop:SetSize(outer, outer) end
  if Q.frameLook then ns.Try("look", ns.Look.Apply) else Q.PlaceHeader() end
  Q.FitCluster()
  HideRound()
  HideBlobRings(m)
  if not Q.frameLook then PlaceDiel(); PlaceCoords() end   -- (the frame look: Look.lua)
  PlaceZoom()
  ns.Try("queue", PlaceQueue)
  SquareHybrid()
  Q.applied = true
end

-- other addons (and LibDBIcon's buttons) ask the minimap's shape
local function Shape() return "SQUARE" end

-- a click in the square's corners pings too (Blizzard's own click handler only pings inside a
-- circle of half the map's width; it still runs as before for everywhere else)
local function CornerPing(self)
  local x, y = GetCursorPosition()
  local s = self:GetEffectiveScale()
  local cx, cy = self:GetCenter()
  x, y = x / s - cx, y / s - cy
  local half = self:GetWidth() / 2
  if math.sqrt(x * x + y * y) >= half and math.abs(x) <= half and math.abs(y) <= half then
    self:PingLocation(x, y)
  end
end

function Q.Start()
  local m = _G.Minimap
  if not (m and MinimapCluster) then ns.Print("this client has no minimap frame to make square.") return end
  Q.frameLook = ns.db.look ~= "header"   -- (1.2.0; a change waits for a /reload)
  Q.started = true
  ns.Border.Create(m)
  if Q.frameLook then ns.Look.Start(m) end
  GetMinimapShape = Shape
  if MinimapCluster.Layout then
    hooksecurefunc(MinimapCluster, "Layout", function()
      ns.Try("cluster", Q.FitCluster)
      if Q.frameLook and Q.applied then ns.Try("look", ns.Look.PlaceChrome) end
    end)
  end
  if MinimapCluster.UpdateMinimapConfig then
    hooksecurefunc(MinimapCluster, "UpdateMinimapConfig", function() ns.Try("square", Q.Apply) end)
  end
  if MinimapCluster.SetHeaderUnderneath then
    hooksecurefunc(MinimapCluster, "SetHeaderUnderneath", function(_, under)
      Q.headerUnderneath = under and true or false
      ns.Try("square", Q.Apply)
    end)
  end
  if MinimapCluster.SetEditModeScale then
    hooksecurefunc(MinimapCluster, "SetEditModeScale", function() ns.Try("square", Q.Apply) end)
  end
  local qb = _G.QueueStatusButton
  if qb and type(qb.UpdateDefaultAnchor) == "function" then
    hooksecurefunc(qb, "UpdateDefaultAnchor", function() ns.Try("queue", PlaceQueue) end)
  end
  local z = MinimapCluster.ZoneTextButton
  if z and type(z.OnButtonStateChanged) == "function" and not Q.frameLook then
    hooksecurefunc(z, "OnButtonStateChanged", function() ns.Try("header", Q.SizePlate) end)
  end
  m:HookScript("OnMouseUp", function(self) ns.Try("ping", CornerPing, self) end)
  -- (1.2.0) the frame look shows them only while the cursor is over the map (Look.lua)
  if m.OnLeave and not Q.frameLook then hooksecurefunc(m, "OnLeave", function() ns.Try("zoom", ShowZoom) end) end
  Q.Apply()
  ns.Try("buttons", Q.RefreshButtons)
  ns.Try("buttons", Q.HouseButtons)
  ns.Try("custom", ns.Custom.Apply)   -- (1.3.0) the settings window's choices
end

-- say "SQUARE" as early as we can (our own saved settings are read), so buttons made after us are
-- placed on the square from the start
-- (1.3.0) not while EllesmereUI's or FlareUI's minimap is on (Compat.lua): it's theirs then
ns.On("ADDON_LOADED", function(name)
  if name == ns.name and ns.db and ns.db.enabled and not ns.Compat.Aside() then
    Q.prevShape = GetMinimapShape
    GetMinimapShape = Shape
  end
end)
ns.On("PLAYER_LOGIN", function()
  if not (ns.db and ns.db.enabled) then return end
  if ns.Compat.Decide() then
    if GetMinimapShape == Shape then GetMinimapShape = Q.prevShape end
    return
  end
  Q.Start()
end)
-- the indoor map loads on demand; square it when it does. And again on each loading screen, after
-- Blizzard's own setup (it can switch the indoor map on and off there).
ns.On("ADDON_LOADED", function(name)
  if name == "Blizzard_HybridMinimap" and Q.applied then SquareHybrid() end
  -- the clock (Blizzard_TimeManager, loaded on demand) sets its own level when it loads
  if name == "Blizzard_TimeManager" and Q.applied then
    if Q.frameLook then ns.Try("look", ns.Look.Apply) else Q.PlaceHeader() end
  end
end)
local firstWorld = true
ns.On("PLAYER_ENTERING_WORLD", function()
  if not Q.applied then return end
  Q.Apply()
  if firstWorld then   -- buttons some addons make late
    firstWorld = false
    Q.RefreshButtons()
    Q.HouseButtons()
  end
end)
