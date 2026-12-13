-- /smm probe: what this client does with a square map (docs §9), read only, in chat.
--   /smm probe        what the client gave us (atlases, masks, the indoor map, other minimap addons)
--   /smm probe rect   for a moment, a wider-than-tall map (235 x 170): does the map stretch?
--   /smm probe square back to square
--   /smm probe map    (1.3.2) the map's layers: the minimap's ground, Blizzard's indoor map, what's over them
--   /smm probe indoor (1.3.2) undoes one more of our changes to the minimap each time (/reload: back)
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

-- (1.3.2) /smm probe map: why the map can be black (Blackrock Mountain): the minimap's ground, Blizzard's
-- indoor map (HybridMinimap) and the frames over the map, with their strata and levels
local function Call(f, ...) if type(f) ~= "function" then return "n/a" end local ok, a, b = pcall(f, ...) if not ok then return "error" end return tostring(a) .. (b ~= nil and (" " .. tostring(b)) or "") end
local function Describe(fr)
  if type(fr) ~= "table" or not fr.IsShown then return "none" end
  local w, h = Call(fr.GetWidth, fr), Call(fr.GetHeight, fr)
  return format("shown %s, visible %s, %s %s, alpha %s, %s x %s", Call(fr.IsShown, fr), Call(fr.IsVisible, fr),
    Call(fr.GetFrameStrata, fr), Call(fr.GetFrameLevel, fr), Call(fr.GetEffectiveAlpha or fr.GetAlpha, fr),
    w:match("^%-?%d+") or w, h:match("^%-?%d+") or h)
end
local function ProbeMap()
  local L = {}
  local function add(s) L[#L + 1] = s end
  local m, C, M = _G.Minimap, _G.C_Minimap or {}, _G.C_Map or {}
  add("map probe (Siobi Minimap " .. tostring(C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ns.name, "Version")) .. ")")
  local id = M.GetBestMapForUnit and select(2, pcall(M.GetBestMapForUnit, "player"))
  local info = id and M.GetMapInfo and select(2, pcall(M.GetMapInfo, id))
  local layers = id and M.GetMapArtLayers and select(2, pcall(M.GetMapArtLayers, id))
  add(format("where: map %s (%s), indoors %s, art layers %s", tostring(id), type(info) == "table" and tostring(info.name) or "?",
    Call(_G.IsIndoors), type(layers) == "table" and tostring(#layers) or "none"))
  add(format("minimap: should use the indoor map %s, draws ground %s, its map id %s, zoom %s of %s, view %s yd",
    Call(C.ShouldUseHybridMinimap), Call(C.GetDrawGroundTextures), Call(C.GetUiMapID),
    m and Call(m.GetZoom, m) or "?", m and Call(m.GetZoomLevels, m) or "?", Call(C.GetViewRadius)))
  add("Minimap: " .. Describe(m) .. format("; Opacity setting %s, indoors seen %s, alpha set %s",
    tostring(ns.db and ns.db.opacity), tostring(ns.Custom.indoors), tostring(ns.Custom.alpha)))
  local h = _G.HybridMinimap
  add("indoor map (HybridMinimap): " .. (h and (Describe(h) .. ", its map " .. tostring(h.mapID)) or "not made"))
  if h then
    add("  its canvas: " .. Describe(h.MapCanvas))
    add("  its black: " .. Describe(h.Background) .. ", mask " .. (h.CircleMask and Call(h.CircleMask.GetTexture, h.CircleMask) or "none"))
  end
  add("our fill: " .. Describe(_G.SiobiMinimapBackground) .. "; our frame: " .. Describe(ns.Border.frame))
  add("MinimapBackdrop: " .. Describe(_G.MinimapBackdrop))
  -- whatever else is shown on the map's middle, with a texture of its own (a frame that could cover it)
  local cx, cy
  if m and m.GetCenter then cx, cy = m:GetCenter() end
  local ms = m and m.GetEffectiveScale and m:GetEffectiveScale() or 1
  if cx and cy then cx, cy = cx * ms, cy * ms else cx = nil end
  local seen, over = {}, {}
  local function Walk(fr, depth)
    if depth > 3 or type(fr) ~= "table" or seen[fr] or not fr.GetChildren then return end
    seen[fr] = true
    for _, ch in ipairs({ fr:GetChildren() }) do
      if ch.IsVisible and ch:IsVisible() and ch.GetLeft and ch:GetLeft() and cx then
        local k = ch.GetEffectiveScale and ch:GetEffectiveScale() or 1
        local l, r, b, t = ch:GetLeft() * k, ch:GetRight() * k, ch:GetBottom() * k, ch:GetTop() * k
        if l <= cx and r >= cx and b <= cy and t >= cy and ch ~= m and ch ~= h then
          over[#over + 1] = format("%s (%s %s)", ch.GetName and ch:GetName() or ch.GetDebugName and ch:GetDebugName() or "?",
            Call(ch.GetFrameStrata, ch), Call(ch.GetFrameLevel, ch))
        end
      end
      Walk(ch, depth + 1)
    end
  end
  if MinimapCluster then Walk(MinimapCluster, 0) end
  add("over the map's middle: " .. (#over > 0 and table.concat(over, ", ") or "nothing"))
  for _, l in ipairs(L) do ns.Print(l) end
end

-- (1.3.2 test 3) /smm probe indoor: Blizzard's own minimap shows Blackrock Mountain's indoor map; ours
-- is black there. Each call undoes one more of our changes to the minimap, as Blizzard has it, and
-- says which; the step that brings the map back is the one at fault. /reload puts ours back.
local INDOOR = {
  { "opacity back to 100%", function(m) m:SetAlpha(1) end },
  { "Blizzard's round mask back (ui-hud-minimap-frame-generic-mask)", function(m) m:SetMaskTexture("ui-hud-minimap-frame-generic-mask") end },
  { "quest, task and archaeology rings back to size 1, alpha 1", function(m)
    for _, kind in ipairs({ "Quest", "Task", "Arch" }) do
      local scalar, alpha = m["Set" .. kind .. "BlobRingScalar"], m["Set" .. kind .. "BlobRingAlpha"]
      if type(scalar) == "function" then pcall(scalar, m, 1) end
      if type(alpha) == "function" then pcall(alpha, m, 1) end
    end
  end },
  { "Blizzard's size back (198 x 198)", function(m) m:SetSize(198, 198) end },
}
local indoorStep = 0
local function ProbeIndoor()
  local m = _G.Minimap
  if not m then return end
  if indoorStep >= #INDOOR then ns.Print("that was every step: /reload puts Siobi Minimap's map back.") return end
  indoorStep = indoorStep + 1
  local step = INDOOR[indoorStep]
  local ok, err = pcall(step[2], m)
  ns.Print(format("indoor step %d of %d: %s%s. Indoors %s. Is the map back? If not, /smm probe indoor again.",
    indoorStep, #INDOOR, step[1], ok and "" or (" (failed: " .. tostring(err) .. ")"), Call(_G.IsIndoors)))
end

function ns.Probe(arg)
  if arg == "map" then return ProbeMap() end
  if arg == "indoor" then return ProbeIndoor() end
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
