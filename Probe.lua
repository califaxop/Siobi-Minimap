-- /smm probe: what this client does with a square map (docs §9), read only, in chat.
--   /smm probe        what the client gave us (atlases, masks, the indoor map, other minimap addons)
--   /smm probe rect   for a moment, a wider-than-tall map (235 x 170): does the map stretch?
--   /smm probe square back to square
-- What only your eyes can tell (a rotating map's corners, edge arrows) is asked for at the end.
local _, ns = ...

local function Loaded(name)
  local f = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
  local ok, v = pcall(f, name)
  return ok and v and true or false
end

local function Atlas(name)
  local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name)
  if not info then return name .. ": not found" end
  return format("%s: %d x %d, file %s", name, info.width or 0, info.height or 0, tostring(info.file))
end

-- minimap addons that also set the minimap's shape or frame (they'd fight over it)
local OTHERS = { "SexyMap", "BasicMinimap", "FlareUI", "ElvUI", "Leatrix_Plus", "SquareMinimap", "pMinimap", "Chinchilla" }

function ns.Probe(arg)
  local m = _G.Minimap
  if arg == "rect" or arg == "square" then
    if not (m and ns.Square.applied) then ns.Print("Siobi Minimap isn't on.") return end
    if arg == "rect" then m:SetSize(ns.MAP, 170) else m:SetSize(ns.MAP, ns.MAP) end
    ns.Print(arg == "rect" and "the map is 235 x 170 for now: does the map look squashed? (/smm probe square puts it back)"
      or "back to square.")
    return
  end
  local L = {}
  local function add(s) L[#L + 1] = s end
  add(format("Siobi Minimap %s, build %s", tostring(C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ns.name, "Version")),
    tostring(select(2, GetBuildInfo()))))
  add("on: " .. tostring(ns.db and ns.db.enabled) .. ", square applied: " .. tostring(ns.Square.applied))
  add(Atlas("UI-HUD-Minimap-Frame-Circle"))
  add(Atlas("UI-HUD-Minimap-Frame-Pointer"))
  add("edges from the ring: " .. tostring(ns.Border.ok ~= false) .. ", marks blended (mask): " .. tostring(ns.Border.masked or false))
  if m then add(format("map %d x %d, shape asked by other addons: %s", m:GetWidth(), m:GetHeight(), tostring(GetMinimapShape and GetMinimapShape()))) end
  local ok, rot = pcall(GetCVar, "rotateMinimap")
  add("rotate minimap: " .. tostring(ok and rot))
  add("indoor map: " .. (Loaded("Blizzard_HybridMinimap") and ("loaded, squared " .. tostring(ns.Square.hybrid or false)) or "not loaded yet"))
  local found = {}
  for _, a in ipairs(OTHERS) do if Loaded(a) then found[#found + 1] = a end end
  add("other minimap addons: " .. (#found > 0 and table.concat(found, ", ") or "none"))
  add("Please check by eye: (1) turn on Rotate Minimap (Edit Mode, the minimap) and look at the four corners while")
  add("you turn: filled with map, or empty? (2) a party member or a tracked quest far away: do their arrows sit on the")
  add("square's edge, or on a circle inside it? (3) /smm probe rect: is the map squashed?")
  for _, l in ipairs(L) do ns.Print(l) end
end
