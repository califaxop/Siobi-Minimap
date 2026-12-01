-- Siobi Minimap: WoW Forever's own minimap, made square (docs/M1_TECHNICAL_BREAKDOWN.md).
-- Core: saved settings, events, errors kept rather than thrown into Blizzard's code, /sminimap.
local ADDON, ns = ...
ns.name = ADDON

-- Layout in UI units. The map is square; the frame is a border round it, drawn like Hereabouts'.
ns.MAP = 255            -- the map's side
ns.INSET = 5            -- the map reaches under the border's inner side by this much
ns.OUTER = 265          -- the frame across (MAP + 2 * INSET): Hereabouts' default width, so they flush
ns.EDGE = 18            -- the border's thickness (the game's tooltip border; Hereabouts' is 16)
ns.PAD = 4              -- the header's buttons and the zoom buttons: this far clear of the border's line
ns.LINE = 6             -- the border's visible line, in from the frame's outside

ns.DEFAULTS = { enabled = true, buttonsInMenu = true }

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
  for k, v in pairs(ns.DEFAULTS) do if SiobiMinimapDB[k] == nil then SiobiMinimapDB[k] = v end end
  ns.db = SiobiMinimapDB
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
  elseif cmd == "errors" then
    local any = false
    for where, e in pairs(ns.errors) do any = true; ns.Print(format("%s (x%d): %s", where, e.n, e.msg)) end
    if not any then ns.Print("no errors caught this session.") end
  else
    ns.Print("/smm probe (what this client does with a square map), /smm buttons menu | map, /smm on | off, /smm errors")
  end
end
