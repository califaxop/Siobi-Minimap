-- Siobi Minimap: WoW Forever's own minimap, made square (docs/M1_TECHNICAL_BREAKDOWN.md).
-- Core: saved settings, events, errors kept rather than thrown into Blizzard's code, /sminimap.
local ADDON, ns = ...
ns.name = ADDON

-- Layout in UI units. The map is square; the frame is a border round it, drawn like Hereabouts'.
ns.MAP = 258            -- the map's side
ns.INSET = 3.5          -- the map reaches under the border's inner side by this much
ns.OUTER = 265          -- the frame across (MAP + 2 * INSET): Hereabouts' default width, so they flush
ns.LINE = 4.5          -- the border, across (Media/Border.tga: Hereabouts' bronze border)
ns.PAD = 4              -- the header's buttons, the sun and the zoom buttons: this far clear of the border

-- look (1.2.0): "frame" (the default): the map as the player frame's well, a map window: the zone on an
-- pill (the calendar button's border art) at the top over N, tracking and the moon against it; clock, calendar, count, fold at the bottom left on S's line, one border, compass letters in the lip, the zoom buttons only while hovered (Look.lua);
-- "header": 1.1.0's header across the top, the clock's plate and the coordinates' box
-- (1.3.0) the settings window's: which parts show, the zoom buttons, the border's colour, the text,
-- the map's behaviour; rivals: the answer kept for EllesmereUI's / FlareUI's minimap (Compat.lua)
ns.DEFAULTS = { enabled = true, buttonsInMenu = true, look = "frame",
  show = { zone = true, tracking = true, diel = true, clock = true, calendar = true, count = true, coords = true, compass = true },
  zoomButtons = "hover",            -- hover | always | never
  matchUI = true,                   -- (1.3.0 test 2) the look of EllesmereUI / FlareUI when installed (Style.lua)
  border = "bronze",                -- bronze (its own colour) | class | custom
  borderColor = { 0.8, 0.6, 0.3 },  -- (custom)
  font = "",                        -- "": Blizzard (Default); "ui": EllesmereUI's / FlareUI's; else a font file
  textSize = 0,                     -- the clock, the add-on count and the coordinates; 0: Blizzard (Default)
  zoneSize = 14,
  coordDecimals = -1,               -- -1: as Blizzard writes them (Blizzard (Default)); else 0 to 2
  wheelZoom = true, autoZoom = 0,
  rivals = {} }
local function Fill(t, d)
  for k, v in pairs(d) do
    if t[k] == nil then
      if type(v) == "table" then t[k] = {}; Fill(t[k], v) else t[k] = v end
    elseif type(v) == "table" and type(t[k]) == "table" and k ~= "borderColor" then Fill(t[k], v) end
  end
end
ns.Fill = Fill

-- the look this session runs (chosen at login: a change waits for a /reload)
function ns.LookName()
  if ns.Square and ns.Square.started then return ns.Square.frameLook and "frame" or "header" end
  return (ns.db and ns.db.look == "header") and "header" or "frame"
end

function ns.Print(msg) print("|cff66bbffSiobi Minimap:|r " .. tostring(msg)) end

-- errors in our code are kept and reported (/sminimap errors), never left to break Blizzard's
ns.errors = {}
function ns.Try(where, fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then
    local e = ns.errors[where]
    if e then e.n = e.n + 1 else ns.errors[where] = { n = 1, msg = tostring(err) }; ns.Print(where .. ": " .. tostring(err)) end
  end
  return ok
end

local ev = CreateFrame("Frame")
local handlers = {}
function ns.On(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    ev:RegisterEvent(event)
  end
  table.insert(handlers[event], fn)
end
ev:SetScript("OnEvent", function(_, event, ...)
  for _, fn in ipairs(handlers[event] or {}) do ns.Try(event, fn, ...) end
end)

ns.On("ADDON_LOADED", function(name)
  if name ~= ADDON then return end
  SiobiMinimapDB = SiobiMinimapDB or {}
  Fill(SiobiMinimapDB, ns.DEFAULTS)
  SiobiMinimapDB.opacity = nil   -- (1.3.3) the Opacity setting is gone: the map is always 100%
  ns.db = SiobiMinimapDB
end)

-- (1.2.0) Once per account, a tip when Hereabouts isn't loaded: the two are made to sit together (its
-- quest list attaches under the map as one frame). Never shown again, nor when it's loaded.
ns.PAIR_TIP = "For the best experience, use Siobi Minimap with Hereabouts: its quest list attaches under the map as one frame."
ns.On("PLAYER_LOGIN", function()
  local function Show()
    local db = ns.db
    if not db or db.pairTipShown then return end
    if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Hereabouts") then return end
    db.pairTipShown = true
    ns.Print(ns.PAIR_TIP)
  end
  if C_Timer and C_Timer.After then C_Timer.After(5, Show) else Show() end
end)

SLASH_SIOBIMINIMAP1, SLASH_SIOBIMINIMAP2 = "/sminimap", "/smm"
SlashCmdList.SIOBIMINIMAP = function(msg)
  local cmd, arg = (msg or ""):lower():match("^(%S*)%s*(.-)$")
  if cmd == "probe" then ns.Probe(arg)
  elseif cmd == "on" or cmd == "off" then
    ns.db.enabled = (cmd == "on")
    ns.Print((ns.db.enabled and "on" or "off") .. " after a /reload.")
  elseif cmd == "buttons" and (arg == "menu" or arg == "map") then
    ns.db.buttonsInMenu = (arg == "menu")
    ns.Print("addons' minimap buttons: " .. (ns.db.buttonsInMenu and "in the add-on button" or "on the map") .. " after a /reload.")
  elseif cmd == "look" and (arg == "frame" or arg == "header") then
    ns.db.look = arg
    ns.Print("look: " .. arg .. " after a /reload.")
  elseif cmd == "errors" then
    local any = false
    for where, e in pairs(ns.errors) do any = true; ns.Print(format("%s (x%d): %s", where, e.n, e.msg)) end
    if not any then ns.Print("no errors caught this session.") end
  elseif cmd == "report" then
    if ns.ShowBugReport then ns.ShowBugReport() end
  elseif cmd == "compat" then
    ns.Print(ns.Compat.Status())
    ns.Print(ns.Style.Describe())
  elseif cmd == "" or cmd == "options" or cmd == "config" then
    if ns.OpenOptions then ns.OpenOptions() end
  else
    ns.Print("/smm (settings), /smm probe (what this client does with a square map; /smm probe map: the map's layers), /smm buttons menu | map, /smm look frame | header, /smm on | off, /smm compat, /smm report (Bugs & Feedback), /smm errors")
  end
end
