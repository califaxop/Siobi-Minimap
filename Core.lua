-- Siobi Minimap: WoW Forever's own minimap, made square (docs/M1_TECHNICAL_BREAKDOWN.md).
-- Core: saved settings, events, errors kept rather than thrown into Blizzard's code, /sminimap.
local ADDON, ns = ...
ns.name = ADDON

-- Layout in UI units (docs §10). The map is square; the frame is Forever's band round it.
ns.MAP = 235            -- the map's side: with the frame, 265 across, Hereabouts' default width
ns.BAND = 21            -- the band and its soft shadows, across (42 texels of Forever's 2x ring)
ns.OVERLAP = 6          -- the band covers the map's edge by this much, as Forever's ring does
ns.RADIUS = 20          -- the frame's outer corner radius (Media/Corners.tga)
ns.BAND_MID = 10.75     -- the band's middle, in from the frame's outside (6 clear + 7 shadow + 17 / 2 texels)
ns.HEADER = 30          -- the header's row over the frame (Blizzard's own offset for the map)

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
