-- (1.3.0) The settings window's choices, applied to the running minimap: which parts show (the frame
-- look's), the zoom buttons, the border's colour, the text (face, sizes, the coordinates' decimals),
-- and the map's behaviour (wheel zoom, zooming back out, opacity). Look.lua asks Show / ZoomK /
-- Face / TextSize while it places things; Border.lua asks BorderBase when it tints.
-- Nothing of Blizzard's is hidden outright: a part switched off is made see-through and unclickable
-- (Conceal), so Blizzard's own showing and hiding of it carries on underneath and switching it back
-- on just undoes that.
local _, ns = ...
local C = {}
ns.Custom = C

local function DB() return ns.db or ns.DEFAULTS end

-- the frame look's parts
C.PARTS = {
  { "zone", "Zone name", "The zone's name on its pill at the top (clicking where it was still opens nothing: the pill and Blizzard's zone button go together)." },
  { "tracking", "Tracking button", "The tracking button (what the map shows: herbs, mines, towns...), in the day / night badge's ring." },
  { "diel", "Day / night badge", "The sun / moon beside the zone's name." },
  { "clock", "Clock", "The clock in the bottom row (Blizzard's: click it for the stopwatch and alarm)." },
  { "calendar", "Calendar (and mail)", "The calendar button in the bottom row, and the mail icon beside it when you have mail." },
  { "count", "Add-on button", "Blizzard's add-on button (the count of addons) in the bottom row. Off, addons' minimap buttons gathered into it can't be reached: put them on the map (Buttons) if you switch it off." },
  { "coords", "Coordinates", "Your coordinates in the bottom right." },
  { "compass", "N, E, S, W", "The compass letters along the frame's inside edge." },
}
function C.Show(key)
  local s = DB().show
  return not (type(s) == "table" and s[key] == false)
end

-- a Blizzard part made see-through and unclickable (and back)
C.concealed = setmetatable({}, { __mode = "k" })
local function Mouse(b, on) if type(b) == "table" and b.EnableMouse then pcall(b.EnableMouse, b, on) end end
function C.Conceal(b, hide, ...)
  if type(b) ~= "table" or not b.SetAlpha then return end
  if hide then
    C.concealed[b] = true
    b:SetAlpha(0)
    Mouse(b, false)
    for i = 1, select("#", ...) do Mouse(select(i, ...), false) end
  elseif C.concealed[b] then
    C.concealed[b] = nil
    b:SetAlpha(1)
    Mouse(b, true)
    for i = 1, select("#", ...) do Mouse(select(i, ...), true) end
  end
end

-- the zoom buttons: on hover (Look.lua's fade), always, or never
function C.ZoomK(k)
  local m = DB().zoomButtons
  if m == "always" then return 1 elseif m == "never" then return 0 end
  return k
end

-- the border's colour under the hover tint: bronze (the art as it is), the class's, or a colour; the
-- art is greyed first for a colour, so it takes it fully
function C.BorderBase()
  local d = DB()
  if d.border == "class" then
    local cls
    if UnitClass then cls = select(2, UnitClass("player")) end   -- (an "and" would keep only the first value)
    local c = cls and ((C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(cls))
      or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]))
    if c and c.r then return c.r, c.g, c.b, true end
  elseif d.border == "custom" and type(d.borderColor) == "table" then
    local c = d.borderColor
    return c[1] or 1, c[2] or 1, c[3] or 1, true
  end
  return 1, 1, 1, false
end

-- the text's face: Blizzard (Default) (what each piece had), your UI's (EllesmereUI's or FlareUI's global
-- font, read from them), or a chosen file
function C.UIFont()
  local eui = rawget(_G, "EllesmereUI")
  if type(eui) == "table" and type(eui.GetFontPath) == "function" then
    local ok, p = pcall(eui.GetFontPath)
    if ok and type(p) == "string" and p ~= "" then return p, "EllesmereUI" end
  end
  local fl = rawget(_G, "FlareUI")
  if type(fl) == "table" and type(fl.GetFontPath) == "function" and type(fl.GlobalFontFace) == "function" then
    local ok, p = pcall(function() return fl.GetFontPath(fl.GlobalFontFace()) end)
    if ok and type(p) == "string" and p ~= "" then return p, "FlareUI" end
  end
end
function C.Face(default)
  local f = DB().font
  if f == "ui" then return C.UIFont() or default end
  if type(f) == "string" and f ~= "" then return f end
  return default
end
-- a font set safely: a file the client can't load falls back to `fallback`
function C.SetFont(fs, path, size, flags, fallback)
  if not (fs and fs.SetFont and size and size > 0) then return false end
  local ok, set = pcall(fs.SetFont, fs, path, size, flags or "")
  if ok and set ~= false then return true end
  if fallback and fallback ~= path then pcall(fs.SetFont, fs, fallback, size, flags or "") end
  return false
end
-- the clock's, the count's and the coordinates' size in the minimap's units; nil: Blizzard (Default)
function C.TextSize()
  local s = tonumber(DB().textSize)
  return (s and s > 0) and s or nil
end
function C.ZoneSize() return tonumber(DB().zoneSize) or 14 end

---------------------------------------------------------------------------
-- The coordinates' decimals: Blizzard writes the text; with a choice, it's written again from the
-- player's position (C_Map), the same two numbers to that many places. No position (in an
-- instance): Blizzard's text stays.
---------------------------------------------------------------------------
local busy = false
local function Rewrite(text)
  if busy then return end
  local n = tonumber(DB().coordDecimals) or -1
  if n < 0 or not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return end
  local cur = text.GetText and text:GetText()
  if type(cur) ~= "string" or cur == "" then return end
  local ok, x, y = pcall(function()
    local id = C_Map.GetBestMapForUnit("player")
    local p = id and C_Map.GetPlayerMapPosition(id, "player")
    if p and p.GetXY then return p:GetXY() end
  end)
  if not (ok and type(x) == "number" and type(y) == "number") then return end
  local f = "%." .. math.min(2, math.floor(n)) .. "f"
  busy = true
  pcall(text.SetText, text, string.format(f .. ", " .. f, x * 100, y * 100))
  busy = false
end
function C.HookCoords()
  local c = MinimapCluster and MinimapCluster.MinimapContainer
  local pc = c and c.PlayerCoords
  local text = pc and type(pc.CoordText) == "table" and pc.CoordText or nil
  if not text or C.coordsHooked then return end
  C.coordsHooked = true
  for _, fn in ipairs({ "SetText", "SetFormattedText" }) do
    if text[fn] then hooksecurefunc(text, fn, function(self) ns.Try("coords", Rewrite, self) end) end
  end
end

---------------------------------------------------------------------------
-- The map: the mouse wheel zooms (Blizzard's own functions), it zooms back out after a while
-- (FlareUI's way, seen working on Forever: SetZoom(0) once the time's up), and its opacity (the map
-- and its icons; our frame keeps its own where the client lets a frame ignore its parent's).
---------------------------------------------------------------------------
local function OnWheel(_, delta)
  if not DB().wheelZoom then return end
  local fn = delta > 0 and _G.Minimap_ZoomIn or _G.Minimap_ZoomOut
  if type(fn) == "function" then pcall(fn) return end
  local m = _G.Minimap
  if m and m.GetZoom and m.SetZoom then
    local z = m:GetZoom() + (delta > 0 and 1 or -1)
    local most = m.GetZoomLevels and m:GetZoomLevels() or 5
    pcall(m.SetZoom, m, math.max(0, math.min(most - 1, z)))
  end
end
function C.Wheel()
  local m = _G.Minimap
  if not (m and m.EnableMouseWheel) then return end
  if not C.wheelSet then
    if m.GetScript and m:GetScript("OnMouseWheel") then return end   -- (the map does something with it already)
    m:SetScript("OnMouseWheel", OnWheel)
    C.wheelSet = true
  end
  m:EnableMouseWheel(DB().wheelZoom and true or false)
end

local timer
local function OnZoom(_, level)
  if timer then timer:Cancel(); timer = nil end
  local delay = tonumber(DB().autoZoom) or 0
  if level and level ~= 0 and delay > 0 and C_Timer and C_Timer.NewTimer then
    timer = C_Timer.NewTimer(delay, function()
      timer = nil
      local m = _G.Minimap
      if m and m.SetZoom then pcall(m.SetZoom, m, 0) end
    end)
  end
end
function C.HookZoom()
  local m = _G.Minimap
  if m and m.SetZoom and not C.zoomHooked then
    C.zoomHooked = true
    hooksecurefunc(m, "SetZoom", function(self, level) ns.Try("autozoom", OnZoom, self, level) end)
  end
end

-- (1.3.2) indoors the map is always fully opaque: below 100% the client draws no indoor map (in
-- Blackrock Mountain the map went black at 90%; /smm probe indoor, opacity back to 100%, brought it
-- back). Outdoors it takes the setting. (test 5) The events alone missed it (after a /reload indoors
-- the client says outdoors for a moment and no event follows): while the setting is below 100%, a
-- check each second too, which only acts when indoors / outdoors has changed.
local function Inside()
  local ok, v = pcall(_G.IsIndoors or function() return false end)
  return ok and v and true or false
end
local ticker
function C.Opacity()
  local m, f = _G.Minimap, ns.Border and ns.Border.frame
  if not m then return end
  local set = math.max(0.1, math.min(1, tonumber(DB().opacity) or 1))
  C.indoors = Inside()
  local a = C.indoors and 1 or set
  if f and f.SetIgnoreParentAlpha then pcall(f.SetIgnoreParentAlpha, f, a < 1) end
  m:SetAlpha(a)
  C.alpha = a
  if set < 1 and not ticker and C_Timer and C_Timer.NewTicker then
    ticker = C_Timer.NewTicker(1, function()
      if Inside() ~= C.indoors then ns.Try("opacity", C.Opacity) end
    end)
  elseif set >= 1 and ticker then
    ticker:Cancel(); ticker = nil
  end
end

for _, e in ipairs({ "ZONE_CHANGED_INDOORS", "ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD", "MINIMAP_UPDATE_ZOOM" }) do
  ns.On(e, function() if ns.Square and ns.Square.started then ns.Try("opacity", C.Opacity) end end)
end

---------------------------------------------------------------------------
-- after a change in the settings window (and once at start): everything placed again
---------------------------------------------------------------------------
function C.Apply()
  if not (ns.Square and ns.Square.started) then return end
  C.Wheel()
  C.HookZoom()
  C.HookCoords()
  C.Opacity()
  local L = ns.Look
  if L and L.on then
    if L.ApplyCustom then L.ApplyCustom() end
    L.PlaceChrome()
    L.dirty = true
  elseif ns.Border and ns.Border.Tint then
    ns.Border.Tint(1, 1, 1)
  end
end
