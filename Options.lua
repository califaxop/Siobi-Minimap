-- (1.3.0) Siobi Minimap: settings window (/smm, or Esc > Options > AddOns > Siobi Minimap), in
-- Blizzard's own Settings design (Settings.lua, shared with CalifaxOP's other addons). The choices
-- are applied by Custom.lua; EllesmereUI's / FlareUI's minimaps by Compat.lua.
local _, ns = ...
local UI = ns.UI

-- a { get, set } pair for a setting by path, e.g. "show.zone"
local function S(path)
  local parts = {}
  for p in path:gmatch("[^.]+") do parts[#parts + 1] = p end
  return { function()
    local t = ns.db
    for _, p in ipairs(parts) do t = t[p] end
    return t
  end, function(v)
    local t = ns.db
    for i = 1, #parts - 1 do t = t[parts[i]] end
    t[parts[#parts]] = v
  end }
end
local function Changed() ns.Try("custom", ns.Custom.Apply) end
local window

local RELOAD = "Takes effect after a /reload (the button at the bottom of this page)."
local px = function(v) return v .. " px" end
local pct = function(v) return math.floor(v * 100 + 0.5) .. "%" end

local LOOKS = { { "frame", "Frame (the map window)" }, { "header", "Header (1.1.0's)" } }
local BUTTONS = { { true, "In the add-on button" }, { false, "On the map" } }
local ZOOMS = { { "hover", "While hovered" }, { "always", "Always" }, { "never", "Never (wheel only)" } }
local BORDERS = { { "bronze", "Its own colour" }, { "class", "Your class's colour" }, { "custom", "A colour of your own" } }
local DECIMALS = { { -1, "Blizzard (Default)" }, { 0, "None (45, 62)" }, { 1, "One (45.3, 62.1)" }, { 2, "Two (45.31, 62.07)" } }
local BASE_FONTS = { { "Fonts\\FRIZQT__.TTF", "Friz Quadrata" }, { "Fonts\\ARIALN.TTF", "Arial Narrow" },
  { "Fonts\\MORPHEUS.TTF", "Morpheus" }, { "Fonts\\skurri.ttf", "Skurri" } }

-- the faces: Blizzard (Default), your UI's (when EllesmereUI or FlareUI has one), Blizzard's fonts,
-- SharedMedia's (when another addon brought it), and one chosen before that isn't loaded now
local function Fonts()
  local list, seen = { { "", "Blizzard (Default)" } }, {}
  local _, ui = ns.Custom.UIFont()
  if ui then list[#list + 1] = { "ui", ui .. "'s font" } end
  for _, f in ipairs(BASE_FONTS) do list[#list + 1] = f; seen[f[1]:lower()] = true end
  local ok, LSM = pcall(function() return LibStub and LibStub("LibSharedMedia-3.0", true) end)
  if ok and LSM then
    pcall(function()
      for _, name in ipairs(LSM:List("font")) do
        local path = LSM:Fetch("font", name)
        if type(path) == "string" and not seen[path:lower()] then seen[path:lower()] = true; list[#list + 1] = { path, name } end
      end
    end)
  end
  local cur = ns.db.font
  if type(cur) == "string" and cur ~= "" and not seen[cur:lower()] and not (cur == "ui" and ui) then
    list[#list + 1] = { cur, cur == "ui" and "Your UI's font (not loaded now)" or "(your font: not loaded now)" }
  end
  return list
end

local function ReloadButton(R)
  R:Button("Reload the interface", "Reload", 96, function() if ReloadUI then ReloadUI() end end,
    "Reloads the interface now, so the choices above take effect.")
end

local function FrameOnly(R)
  if ns.LookName() ~= "frame" then
    R:Note("These are for the frame look (General: Look). The header look keeps its own.")
  end
end

local function GeneralPage(_, R)
  R:Section("Siobi Minimap")
  R:Check("Square minimap", S("enabled"), nil, "Siobi Minimap's square map and frame. Off: Blizzard's round minimap. " .. RELOAD)
  R:Selector("Look", 240, LOOKS, S("look"), nil, "Frame: the map in a window of its own, the zone on a pill at the top, the clock, calendar and add-on button along the bottom. Header: 1.1.0's bar across the top. " .. RELOAD)
  R:Toggle("Addons' minimap buttons", 200, BUTTONS, S("buttonsInMenu"), nil, "In the add-on button: gathered into Blizzard's add-on button (the count). On the map: round its edge, as Blizzard does. " .. RELOAD)
  ReloadButton(R)
end

local function PartsPage(_, R)
  R:Section("What shows")
  FrameOnly(R)
  for _, part in ipairs(ns.Custom.PARTS) do
    R:Check(part[2], S("show." .. part[1]), Changed, part[3])
  end
  R:Section("Zoom")
  R:Toggle("Zoom buttons", 200, ZOOMS, S("zoomButtons"), Changed, "The + and - buttons: while the mouse is over the map (as this look came), always, or never (the mouse wheel still zooms when it's on: Map).")
end

local function BorderPage(_, R)
  R:Section("Look")
  R:Check("Match EllesmereUI / FlareUI", S("matchUI"), nil, "With EllesmereUI installed, the frame takes the look it's on (its Appearance page: "
    .. "EllesmereUI Style, WoW Forever, Blizzard Style or Classic WoW UI); with FlareUI, FlareUI's (its minimap's Border: Heavy Bronze, Thick or Thin). "
    .. "Hereabouts' list joined below follows. Off: Siobi Minimap's own bronze. " .. RELOAD)
  local look = R:Note("")
  R:Track({ Refresh = function() look:SetText(ns.Style.Describe()) end })
  ReloadButton(R)
  R:Section("Border")
  local sw
  R:Selector("Colour", 240, BORDERS, S("border"), function() Changed(); if sw then sw.Refresh() end end,
    "Its own colour: the frame as its look draws it (bronze; black in EllesmereUI Style). Your class's colour: the frame in it. A colour of your own: the one below.")
  sw = R:Swatch("Your colour", function() return ns.db.borderColor end, function()
    ns.db.border = "custom"; Changed(); R.Refresh()
  end, "The frame's colour with \"A colour of your own\" (picking one chooses it).")
  R:Note("The frame still brightens a little while the mouse is over the map.")
end

local function TextPage(_, R)
  R:Section("Text")
  FrameOnly(R)
  local fonts = Fonts()
  R:Selector("Font", 300, fonts, S("font"), Changed, "The zone's name, the clock, the add-on count and the coordinates. Blizzard (Default): each keeps Blizzard's own. "
    .. "EllesmereUI's or FlareUI's font shows here when one is installed. Fonts from SharedMedia show when another addon brings it. A font that can't be loaded is skipped.")
  R:Slider("Text size", 0, 20, 1, S("textSize"), function(v) return v == 0 and "Blizzard (Default)" or px(v) end, Changed,
    "The clock, the add-on count and the coordinates, in the map's own units (they grow and shrink with the frame). 0: Blizzard (Default). Up to 20.")
  R:Slider("Zone name size", 8, 24, 1, S("zoneSize"), px, Changed, "The zone's name on its pill at the top. 8 to 24; 14: as it came.", 1)
  R:Section("Coordinates")
  R:Toggle("Decimals", 200, DECIMALS, S("coordDecimals"), Changed, "How many decimal places your coordinates show. Blizzard (Default): as Blizzard writes them. Where Blizzard gives no position (in instances) its own text stays.")
end

local function MapPage(_, R)
  R:Section("Map")
  R:Check("Zoom with the mouse wheel", S("wheelZoom"), Changed, "Scrolling over the map zooms in and out (Blizzard's own zoom).")
  R:Slider("Zoom back out after", 0, 60, 1, S("autoZoom"), function(v) return v == 0 and "Never" or (v .. " s") end, Changed,
    "After you zoom in, the map zooms all the way back out after this long. 0: never, as Blizzard does. Up to 60 seconds.", 1)
  R:Slider("Opacity", 0.1, 1, 0.05, S("opacity"), pct, Changed, "How see-through the map is (its icons too). The frame round it stays solid where the client allows it. Indoors the map stays at 100%: below it, the game draws no indoor map. 10% to 100%.", 100)
end

local function CompatPage(_, R)
  R:Section("EllesmereUI and FlareUI")
  R:Note("EllesmereUI and FlareUI each have a minimap of their own. It reshapes the same minimap as Siobi Minimap, so only one can run: while theirs is on, Siobi Minimap stands aside and touches nothing.")
  local status = R:Note("")
  status:SetTextColor(1, 0.82, 0)
  local use, useRow = R:Button("Use Siobi Minimap", "Use", 96, function()
    local u = ns.Compat.rival or ns.Compat.Rival()
    if u then ns.Compat.Use(u) end
  end, "Switches the other UI's minimap off (the way its own switch does) and reloads, so Siobi Minimap takes over. The rest of that UI stays as it is.")
  local keep, keepRow = R:Button("Keep theirs", "Keep", 96, function()
    local u = ns.Compat.rival or ns.Compat.Rival()
    if u then ns.Compat.Keep(u); R.Refresh() end
  end, "Siobi Minimap keeps standing aside and stops asking at login.")
  R:Note("To use EllesmereUI's or FlareUI's minimap instead of Siobi Minimap, switch it on in their settings: Siobi Minimap then stands aside, and asks once.")
  R:Track({ Refresh = function()
    status:SetText(ns.Compat.Status())
    local u = ns.Compat.rival or ns.Compat.Rival()
    useRow:SetShown(u ~= nil)
    keepRow:SetShown(u ~= nil and ns.Compat.Choice(u) ~= "theirs")
  end })
end

local function BuildWindow()
  window = UI.Settings({ name = "SiobiMinimapOptionsWindow", title = "Siobi Minimap",
    bug = function() ns.ShowBugReport() end,
    pages = {
      { "General", "The square map, its look and where addons' buttons go.", GeneralPage },
      { "Parts", "What shows on the frame, and the zoom buttons.", PartsPage },
      { "Border", "The frame's look and colour.", BorderPage },
      { "Text", "The font, the text sizes and the coordinates' decimals.", TextPage },
      { "Map", "Wheel zoom, zooming back out, opacity.", MapPage },
      { "Compatibility", "EllesmereUI's and FlareUI's minimaps.", CompatPage },
    },
    categories = { { "Minimap", { 1, 2, 3, 4, 5 } }, { "Other UIs", { 6 } } } })
end

local function GetWindow()
  if not window then
    local ok, e = pcall(BuildWindow)
    if not ok then if window then window:Hide() end; window = nil; ns.Print("settings failed: " .. tostring(e)); return end
  end
  return window
end
ns.GetWindow = GetWindow
-- (1.3.1) Bugs & Feedback (the settings window's button, /smm report): the report line to paste and a
-- few counters, as the other addons' (Settings.lua UI.ShowBugReport)
local function BugReport()
  local okB, build, number, _, toc = pcall(GetBuildInfo)
  local class = UnitClass and select(2, UnitClass("player"))
  local level = UnitLevel and UnitLevel("player")
  local db, B = ns.db, ns.Border
  local on = SiobiMinimap and SiobiMinimap.IsActive and SiobiMinimap.IsActive()
  local shown = {}
  for _, p in ipairs(ns.Custom.PARTS) do if not ns.Custom.Show(p[1]) then shown[#shown + 1] = p[1] end end
  local errs, nerr = {}, 0
  for where, e in pairs(ns.errors) do nerr = nerr + 1; errs[#errs + 1] = where .. " x" .. e.n .. ": " .. e.msg end
  local lines = {
    string.format("Siobi Minimap; client %s (%s), interface %s; %s %s", okB and tostring(build) or "?",
      okB and tostring(number) or "?", okB and tostring(toc) or "?", tostring(class), tostring(level)),
    string.format("enabled %s, in use %s, look %s, border %s (%s), map %s inside %s", tostring(db.enabled), tostring(on),
      ns.LookName(), tostring(B.kind), tostring(db.border), tostring(ns.MAP), tostring(ns.INSET)),
    ns.Compat.Status(), ns.Style.Describe(),
    string.format("buttons %s, zoom buttons %s, wheel %s, auto zoom %s, opacity %s, font %s, text %s, zone %s, decimals %s, parts off: %s",
      db.buttonsInMenu and "menu" or "map", tostring(db.zoomButtons), tostring(db.wheelZoom), tostring(db.autoZoom),
      tostring(db.opacity), db.font == "" and "Blizzard (Default)" or tostring(db.font), tostring(db.textSize), tostring(db.zoneSize),
      tostring(db.coordDecimals), #shown > 0 and table.concat(shown, " ") or "none"),
    "Hereabouts joined below: " .. tostring(B.joined and true or false),
    "errors: " .. (nerr > 0 and table.concat(errs, "; ") or "none"),
  }
  local u = ns.Compat.Rival()
  return table.concat(lines, " // "), {
    { "Interface\\Icons\\INV_Misc_Map_01", "Square map", on and "in use" or (db.enabled and "standing aside" or "off") },
    { "Interface\\Icons\\INV_Misc_Spyglass_02", "Look", ns.LookName() },
    { "Interface\\Icons\\INV_Misc_Gem_Pearl_04", "Your UI's look", ns.Style.NAMES[ns.Style.Get().name] or "?" },
    { "Interface\\Icons\\INV_Misc_Note_01", "Other minimap on", u and u.name or "none" },
    { "Interface\\Icons\\INV_Misc_Book_09", "Hereabouts joined", B.joined and "yes" or "no" },
    { "Interface\\Icons\\INV_Misc_QuestionMark", "Errors caught", tostring(nerr) },
  }
end
local BUG = { name = "SiobiMinimapReportWindow", title = "Siobi Minimap Bugs & Feedback",
  repo = "https://github.com/califaxop/siobi-minimap/issues/new",
  included = "Included: Siobi Minimap's version, the game client, your class and level, its settings, which look and other UIs are in use, and errors it caught. Never: your name, realm, guild or other players.",
  build = BugReport }
function ns.ShowBugReport(kind)
  local get = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
  BUG.version = get and get(ns.name, "Version") or nil
  return UI.ShowBugReport(BUG, kind)
end

function ns.OpenOptions()
  local w = GetWindow()
  if w then UI.ToggleWindow(w) end
  return w
end
UI.JoinSuite("Siobi Minimap", "Blizzard's minimap, made square.",
  "Interface\\AddOns\\SiobiMinimap\\Media\\Logo", 7, GetWindow)

-- Esc > Options > AddOns: a short page with a button that opens the window
local function CreateOptions()
  local p = CreateFrame("Frame"); p.name = "Siobi Minimap"
  pcall(function()
    local t = p:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    t:SetPoint("TOPLEFT", 16, -16); t:SetText("Siobi Minimap")
    local b = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    b:SetSize(240, 24); b:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -12); b:SetText("Open Siobi Minimap settings")
    b:SetScript("OnClick", function()
      if SettingsPanel and SettingsPanel.Close then pcall(SettingsPanel.Close, SettingsPanel, true) end
      if not (window and window:IsShown()) then ns.OpenOptions() end
    end)
    if Settings and Settings.RegisterCanvasLayoutCategory then
      Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(p, p.name))
    end
  end)
end
ns.On("PLAYER_LOGIN", CreateOptions)
