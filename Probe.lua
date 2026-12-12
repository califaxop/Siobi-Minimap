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
  local LK = ns.Look
  if LK and LK.on then   -- (1.2.0)
    add("look: pill art: " .. tostring(LK.artFrom) .. "; one font size: " .. (LK.fontScreen and format("%.1f", LK.fontScreen) or "the count not shown"))
    add("look: tracking ring: " .. tostring(LK.ringFrom) .. "; chrome strata: " .. tostring(LK.strata) .. " (the map: " .. tostring(_G.Minimap and _G.Minimap:GetFrameStrata()) .. ")")
    add(format("look: frame; islet %.1f wide at %.1f; bottom row to %.1f (S kept clear from %.1f), scale %.2f, fold slot %s; compass %s%s; wheel zoom %s; hover %.2f",
      LK.isletW or 0, LK.isletX or 0, LK.rowEnd or 0, ns.OUTER / 2 - 14, LK.shrink or 1, tostring(LK.foldOn or false),
      LK.compassShown and "shown" or "hidden", LK.rotating and " (turning with the map)" or "", tostring(ns.Custom.wheelSet and ns.db.wheelZoom or false), LK.k or 0))
  else
    add("look: header (1.1.0's)")
  end
  add("group finder's eye: " .. tostring(ns.Square.queue))
  add("quest area rings at the round edge hidden: " .. tostring(ns.Square.blobRings or 0) .. " of 3 kinds (quest, task, archaeology)")
  add("border: " .. (ns.Border.kind == "unitframe" and "the player frame's (UI-HUD-UnitFrame-Player-PortraitOn)" or "the addon's drawn one (the player frame's art wasn't found)")
    .. ", joined below: " .. tostring(ns.Border.joined or false) .. ", header inside top left: " .. tostring(ns.Square.header or false))
  local c = MinimapCluster
  if c then
    local cs = c.MinimapContainer and c.MinimapContainer:GetScale() or 1
    add(format("Edit Mode box (the cluster): %d x %d, frame %d x %d (size %d%%)", c:GetWidth() + 0.5, c:GetHeight() + 0.5,
      (ns.Border.frame and ns.Border.frame:GetWidth() or 0) * cs + 0.5, (ns.Border.frame and ns.Border.frame:GetHeight() or 0) * cs + 0.5, cs * 100 + 0.5))
  end
  add("coordinates inside the frame: " .. tostring(ns.Square.coords or false) .. ", zoom buttons on the right edge: " .. tostring(ns.Square.zoom or false)
    .. ", add-on button in the header: " .. tostring(ns.Square.compartment or false))
  add(format("header: zone %s, plate %s, sun %s, add-on button scale %s", ns.Square.zoneShown and "shown" or "named by Hereabouts' bar",
    tostring(ns.Square.plate), tostring(ns.Square.dielSize), ns.Square.compartmentScale and format("%.2f", ns.Square.compartmentScale) or "not set")
    .. (ns.Square.clockFont and format(", clock font %.1f", ns.Square.clockFont) or ""))
  do -- the add-on button against the calendar, on screen: its art's left from the calendar's art's right
    local cal, ac = _G.GameTimeFrame, _G.AddonCompartmentFrame
    local ca = cal and type(cal.StateTexture) == "table" and cal.StateTexture
    local aa = ac and type(ac.StateTexture) == "table" and ac.StateTexture
    if ca and aa and ca.GetRight and aa.GetLeft and ca:GetRight() and aa:GetLeft() then
      local cs, as = ca:GetEffectiveScale(), aa:GetEffectiveScale()
      add(format("add-on button (to the %s): art %.1f px right of the calendar's art, art tops %.1f / %.1f; calendar frame %.1f wide, art %.1f",
        tostring(ns.Square.compartmentTo), aa:GetLeft() * as - ca:GetRight() * cs, aa:GetTop() * as, ca:GetTop() * cs,
        cal:GetWidth(), ca:GetWidth()))
    end
  end
  add("addons' minimap buttons (LibDBIcon): " .. tostring(ns.Square.buttons or "not checked") .. "; " .. tostring(ns.Square.housed or "not checked"))
  -- other buttons on the map that aren't LibDBIcon's or Blizzard's (they can't go in the add-on button)
  local other = {}
  if m and m.GetChildren then
    for _, child in ipairs({ m:GetChildren() }) do
      local name = child.GetName and child:GetName()
      if name and child.IsShown and child:IsShown() and child.GetObjectType and child:GetObjectType() == "Button"
        and not name:find("^LibDBIcon10_") and not name:find("^Minimap") then
        other[#other + 1] = name
      end
    end
  end
  add("other buttons on the map: " .. (#other > 0 and table.concat(other, ", ") or "none"))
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
