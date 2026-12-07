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

ns.DEFAULTS = { enabled = true, buttonsInMenu = true }
-- navigation's settings (docs/NAVIGATION_DATA_SCHEMA.md §8): filled in key by key, never replacing yours
ns.NAV_DEFAULTS = {
  enabled = true, worldMapRoute = true, minimapRoute = true, statusPanel = true,
  showApproximate = true, showBearing = true, mirrorNative = false, tomtom = false,
  clickModifier = "ALT", boardPrompt = true, arriveRadius = 10,
  notify = { arrive = true, step = true, sound = false },
  saved = {}, nextID = 1, learned = {}, verified = {}, recorded = {}, validation = {}, minimapScale = 1,
}
ns.CHAR_NAV_DEFAULTS = { taxiSeen = {} }

-- copies what's missing from defaults into t (tables inside too); never overwrites a value that's there
function ns.Fill(t, defaults)
  for k, v in pairs(defaults) do
    if t[k] == nil then
      if type(v) == "table" then t[k] = {}; ns.Fill(t[k], v) else t[k] = v end
    elseif type(v) == "table" and type(t[k]) == "table" then
      ns.Fill(t[k], v)
    end
  end
  return t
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
function ns.Off(event, fn)
  local list = handlers[event]
  if not list then return end
  for i = #list, 1, -1 do if list[i] == fn then table.remove(list, i) end end
end
ev:SetScript("OnEvent", function(_, event, ...)
  for _, fn in ipairs(handlers[event] or {}) do ns.Try(event, fn, ...) end
end)

ns.On("ADDON_LOADED", function(name)
  if name ~= ADDON then return end
  SiobiMinimapDB = SiobiMinimapDB or {}
  for k, v in pairs(ns.DEFAULTS) do if SiobiMinimapDB[k] == nil then SiobiMinimapDB[k] = v end end
  ns.db = SiobiMinimapDB
  if type(ns.db.nav) ~= "table" then ns.db.nav = {} end
  ns.Fill(ns.db.nav, ns.NAV_DEFAULTS)
  SiobiMinimapCharDB = type(SiobiMinimapCharDB) == "table" and SiobiMinimapCharDB or {}
  if type(SiobiMinimapCharDB.nav) ~= "table" then SiobiMinimapCharDB.nav = {} end
  ns.Fill(SiobiMinimapCharDB.nav, ns.CHAR_NAV_DEFAULTS)
  ns.charDB = SiobiMinimapCharDB
  if ns.NavLoaded then ns.NavLoaded() end
end)

SLASH_SIOBIMINIMAP1, SLASH_SIOBIMINIMAP2 = "/sminimap", "/smm"
SlashCmdList.SIOBIMINIMAP = function(msg)
  local cmd, arg = (msg or ""):match("^(%S*)%s*(.-)$")
  cmd = cmd:lower()
  if cmd == "nav" then
    if ns.NavSlash then ns.NavSlash(arg) else ns.Print("navigation isn't loaded.") end
    return
  end
  arg = arg:lower()
  if cmd == "probe" then ns.Probe(arg)
  elseif cmd == "on" or cmd == "off" then
    ns.db.enabled = (cmd == "on")
    ns.Print((ns.db.enabled and "on" or "off") .. " after a /reload.")
  elseif cmd == "buttons" and (arg == "menu" or arg == "map") then
    ns.db.buttonsInMenu = (arg == "menu")
    ns.Print("addons' minimap buttons: " .. (ns.db.buttonsInMenu and "in the add-on button" or "on the map") .. " after a /reload.")
  elseif cmd == "errors" then
    local any = false
    for where, e in pairs(ns.errors) do any = true; ns.Print(format("%s (x%d): %s", where, e.n, e.msg)) end
    if not any then ns.Print("no errors caught this session.") end
  else
    ns.Print("/smm nav (navigation: /smm nav help), /smm probe (what this client does with a square map), /smm probe nav (what it gives navigation), /smm buttons menu | map, /smm on | off, /smm errors")
  end
end
