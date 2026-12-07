-- /smm probe nav: what this client gives a navigation system (docs/NAVIGATION_TECHNICAL_AUDIT.md §B.10).
-- Read only: it calls "Get"/"Is"/"Has"/"Can" functions and changes nothing (no waypoint, no zoom, no map).
--   /smm probe nav        the report, in a window ready to copy (Ctrl+C)
--   /smm probe nav chat   the same report in chat
-- Run it twice with a short straight walk in between: the second report shows how far and which way you
-- moved in each coordinate system, which settles their axes and the facing convention from the game itself.
local _, ns = ...

local last          -- the previous run's position sample (this session only)

-- a value the client marks secret can't be printed or compared
local function Secret(v) return type(issecretvalue) == "function" and issecretvalue(v) end
local function S(v)
  if Secret(v) then return "secret" end
  if type(v) == "number" then
    if v == math.floor(v) and math.abs(v) < 1e9 then return tostring(v) end
    return format("%.4f", v)
  end
  return tostring(v)
end
local function Num(v) return type(v) == "number" and not Secret(v) end

local function XY(vec)
  if type(vec) ~= "table" then return nil end
  local x, y = vec.x, vec.y
  if (x == nil or y == nil) and vec.GetXY then x, y = vec:GetXY() end
  if Num(x) and Num(y) then return x, y end
end

local function Has(path)
  local t = _G
  for part in path:gmatch("[^%.:]+") do
    if type(t) ~= "table" then return false end
    local ok, v = pcall(function() return t[part] end)
    if not ok then return false end
    t = v
  end
  return type(t) == "function"
end

local FUNCS = {
  "C_Map.GetBestMapForUnit", "C_Map.GetPlayerMapPosition", "C_Map.GetWorldPosFromMapPos", "C_Map.GetMapPosFromWorldPos",
  "C_Map.GetMapInfo", "C_Map.GetMapChildrenInfo", "C_Map.GetMapInfoAtPosition", "C_Map.GetMapRectOnMap", "C_Map.GetMapWorldSize",
  "C_Map.GetMapLinksForMap", "C_Map.CanSetUserWaypointOnMap", "C_Map.SetUserWaypoint", "C_Map.ClearUserWaypoint",
  "C_Map.GetUserWaypoint", "C_Map.HasUserWaypoint", "C_Map.GetUserWaypointPositionForMap",
  "C_TaxiMap.GetTaxiNodesForMap", "C_TaxiMap.GetAllTaxiNodes", "C_TaxiMap.ShouldMapShowTaxiNodes",
  "C_Minimap.GetViewRadius", "C_Minimap.GetUiMapID", "C_Minimap.IsRotateMinimapIgnored",
  "C_SuperTrack.IsSuperTrackingUserWaypoint", "C_SuperTrack.SetSuperTrackedUserWaypoint",
  "C_Navigation.GetDistance", "C_Navigation.GetTargetState", "C_Navigation.GetFrame",
  "C_QuestLog.GetNextWaypoint", "C_QuestLog.GetNextWaypointForMap", "C_QuestLog.GetQuestsOnMap",
  "C_QuestLog.GetNumQuestLogEntries", "C_QuestLog.GetInfo",
  "C_EncounterJournal.GetDungeonEntrancesForMap", "C_AreaPoiInfo.GetAreaPOIForMap", "C_AreaPoiInfo.GetAreaPOIInfo",
  "C_XMLUtil.GetTemplateInfo",
  "UnitPosition", "GetPlayerFacing", "GetUnitSpeed", "UnitOnTaxi", "IsIndoors", "IsMounted", "IsFlying", "IsInInstance",
  "NumTaxiNodes", "TaxiNodeName", "TaxiNodeGetType", "TaxiNodePosition", "GetNumRoutes", "TaxiGetNodeSlot",
  "CreateFromMixins", "CreateVector2D",
}

-- the fields a record has, so field names (isUndiscovered, state, ...) are read from the game, not assumed
local function Keys(t)
  if type(t) ~= "table" then return S(t) end
  local k = {}
  for key in pairs(t) do k[#k + 1] = tostring(key) end
  table.sort(k)
  return table.concat(k, ",")
end

local function Continent(mapID)
  local id = mapID
  for _ = 1, 8 do
    local info = id and C_Map.GetMapInfo(id)
    if not info then return nil end
    if info.mapType == 2 then return id, info.name end   -- Enum.UIMapType.Continent
    id = info.parentMapID
    if not id or id == 0 then return nil end
  end
end

local function Report()
  local L = {}
  local function add(s) L[#L + 1] = s end
  local function try(label, fn)
    local ok, err = pcall(fn)
    if not ok then add(label .. ": error " .. tostring(err)) end
  end

  add(format("Siobi Minimap navigation probe, build %s, %s", S(select(2, GetBuildInfo())), date and date("%Y-%m-%d %H:%M") or ""))

  local missing, n = {}, 0
  for _, f in ipairs(FUNCS) do n = n + 1; if not Has(f) then missing[#missing + 1] = f end end
  add(format("functions: %d of %d present%s", n - #missing, n, #missing > 0 and ("; missing: " .. table.concat(missing, ", ")) or ""))

  local map, mx, my, cont, wx, wy, ux, uy, uz, uinst, facing
  try("map", function()
    map = C_Map.GetBestMapForUnit("player")
    local info = map and C_Map.GetMapInfo(map)
    add(format("map: %s %s (type %s, parent %s)", S(map), info and S(info.name) or "?", info and S(info.mapType) or "?", info and S(info.parentMapID) or "?"))
    local cid, cname = Continent(map)
    add(format("continent map: %s %s", S(cid), S(cname)))
    if C_Map.GetMapWorldSize and map then
      local w, h = C_Map.GetMapWorldSize(map)
      add(format("map world size: %s x %s yd", S(w), S(h)))
    end
  end)
  try("position", function()
    local pos = map and C_Map.GetPlayerMapPosition(map, "player")
    mx, my = XY(pos)
    add(format("map position: %s, %s", S(mx), S(my)))
    if pos then
      local c, wpos = C_Map.GetWorldPosFromMapPos(map, pos)
      cont = c; wx, wy = XY(wpos)
      add(format("map -> world: continent %s, x %s, y %s", S(c), S(wx), S(wy)))
      if wpos and C_Map.GetMapPosFromWorldPos then
        local back, bpos = C_Map.GetMapPosFromWorldPos(c, wpos, map)
        local bx, by = XY(bpos)
        add(format("world -> map (round trip): map %s, %s, %s", S(back), S(bx), S(by)))
      end
    end
  end)
  try("UnitPosition", function()
    ux, uy, uz, uinst = UnitPosition("player")
    add(format("UnitPosition: %s, %s, %s, instance %s", S(ux), S(uy), S(uz), S(uinst)))
    if Num(ux) and Num(uy) and Num(wx) and Num(wy) then
      local same = math.sqrt((ux - wx) ^ 2 + (uy - wy) ^ 2)
      local swap = math.sqrt((ux - wy) ^ 2 + (uy - wx) ^ 2)
      add(format("UnitPosition vs map->world: as given %.1f yd apart, swapped %.1f yd apart", same, swap))
    end
  end)
  try("facing", function()
    facing = GetPlayerFacing()
    local rot = GetCVar("rotateMinimap")
    add(format("facing: %s rad%s, rotate minimap %s", S(facing), Num(facing) and format(" (%.0f deg)", math.deg(facing)) or "", S(rot)))
  end)
  try("movement", function()
    local cur, run = GetUnitSpeed("player")
    add(format("speed: now %s, run %s; on taxi %s, mounted %s, flying %s, indoors %s, in instance %s",
      S(cur), S(run), S(UnitOnTaxi("player")), S(IsMounted()), S(IsFlying()), S(IsIndoors()), S((IsInInstance())) ))
  end)

  -- since the last run: which way each system moved
  if last and Num(mx) and Num(my) and last.map == map then
    try("moved", function()
      local d = {}
      d[#d + 1] = format("map dx %+.5f dy %+.5f", mx - last.mx, my - last.my)
      if Num(wx) and Num(last.wx) then d[#d + 1] = format("world dx %+.1f dy %+.1f", wx - last.wx, wy - last.wy) end
      if Num(ux) and Num(last.ux) then d[#d + 1] = format("UnitPosition d1 %+.1f d2 %+.1f", ux - last.ux, uy - last.uy) end
      if Num(facing) then d[#d + 1] = format("facing now %.2f rad", facing) end
      add("since the last probe: " .. table.concat(d, "; "))
    end)
  elseif last then
    add("since the last probe: different map, no comparison")
  end
  last = { map = map, mx = mx, my = my, wx = wx, wy = wy, ux = ux, uy = uy }

  try("minimap", function()
    local m = _G.Minimap
    local r = C_Minimap.GetViewRadius()
    add(format("minimap: view radius %s yd, zoom %s of %s levels, width %s, rotation ignored here %s",
      S(r), S(m and m:GetZoom()), S(m and m:GetZoomLevels()), S(m and m:GetWidth()),
      S(C_Minimap.IsRotateMinimapIgnored and C_Minimap.IsRotateMinimapIgnored())))
  end)
  try("flights", function()
    local function Count(id)
      local nodes = id and C_TaxiMap.GetTaxiNodesForMap(id)
      if type(nodes) ~= "table" then return S(nodes), 0, nil end
      local undisc = 0
      for _, nd in ipairs(nodes) do if nd.isUndiscovered then undisc = undisc + 1 end end
      return #nodes, undisc, nodes[1]
    end
    local a, ua, first = Count(map)
    local cid = Continent(map)
    local b, ub, cfirst = Count(cid)
    add(format("flight masters (GetTaxiNodesForMap): this map %s (%s undiscovered), continent %s (%s undiscovered)", S(a), S(ua), S(b), S(ub)))
    local f = first or cfirst
    if f then add(format("  first: %s %s, fields %s", S(f.nodeID), S(f.name), Keys(f))) end
  end)
  try("quests", function()
    local onMap = map and C_QuestLog.GetQuestsOnMap and C_QuestLog.GetQuestsOnMap(map)
    add(format("quests on this map (GetQuestsOnMap): %s", type(onMap) == "table" and #onMap or S(onMap)))
    if type(onMap) == "table" and onMap[1] then add("  fields " .. Keys(onMap[1])) end
    local quests, withWay, sample = 0, 0, nil
    local num = C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetNumQuestLogEntries() or 0
    for i = 1, math.min(num or 0, 40) do
      local info = C_QuestLog.GetInfo and C_QuestLog.GetInfo(i)
      local qid = info and not info.isHeader and info.questID
      if qid and qid ~= 0 then
        quests = quests + 1
        local wm, wxx, wyy
        if C_QuestLog.GetNextWaypoint then wm, wxx, wyy = C_QuestLog.GetNextWaypoint(qid) end
        if wm then withWay = withWay + 1; sample = sample or format("quest %s -> map %s %s, %s", S(qid), S(wm), S(wxx), S(wyy)) end
      end
    end
    add(format("quest log: %s quests, %s give a next waypoint (GetNextWaypoint)%s", S(quests), S(withWay), sample and ("; " .. sample) or ""))
  end)
  try("dungeons", function()
    local function D(id)
      local e = id and C_EncounterJournal.GetDungeonEntrancesForMap(id)
      return type(e) == "table" and #e or S(e), type(e) == "table" and e[1]
    end
    local a, first = D(map)
    local b, cfirst = D(Continent(map))
    add(format("dungeon entrances: this map %s, continent %s", S(a), S(b)))
    local f = first or cfirst
    if f then add(format("  first: %s, fields %s", S(f.name), Keys(f))) end
  end)
  try("places", function()
    local p = map and C_AreaPoiInfo.GetAreaPOIForMap(map)
    add(format("area points of interest on this map: %s", type(p) == "table" and #p or S(p)))
  end)
  try("waypoint", function()
    local has = C_Map.HasUserWaypoint()
    local w = has and C_Map.GetUserWaypoint()
    local px, py
    if w then px, py = XY(w.position) end
    add(format("Blizzard's map pin: %s%s; super-tracked %s; can place on this map %s", S(has),
      w and format(" (map %s, %s, %s)", S(w.uiMapID), S(px), S(py)) or "",
      S(C_SuperTrack.IsSuperTrackingUserWaypoint and C_SuperTrack.IsSuperTrackingUserWaypoint()),
      S(map and C_Map.CanSetUserWaypointOnMap(map))))
    if C_Navigation and C_Navigation.GetDistance then
      add(format("game's navigation: distance %s, state %s", S(C_Navigation.GetDistance()), S(C_Navigation.GetTargetState and C_Navigation.GetTargetState())))
    end
  end)
  try("world map", function()
    local w = _G.WorldMapFrame
    local parts = {}
    for _, k in ipairs({ "AddDataProvider", "RemoveDataProvider", "AcquirePin", "RemoveAllPinsByTemplate", "AddCanvasClickHandler",
      "GetCanvas", "GetMapID", "GetNormalizedCursorPosition" }) do
      if not (w and type(w[k]) == "function") then parts[#parts + 1] = k end
    end
    local tmpl = C_XMLUtil and C_XMLUtil.GetTemplateInfo and C_XMLUtil.GetTemplateInfo("MapCanvasPinTemplate")
    add(format("world map: %s; missing methods: %s; MapCanvasPinTemplate %s; pin/provider mixins %s/%s; lines %s",
      w and "present" or "not loaded", #parts > 0 and table.concat(parts, ",") or "none",
      tmpl and S(tmpl.type) or "not found", S(type(MapCanvasPinMixin) == "table"), S(type(MapCanvasDataProviderMixin) == "table"),
      S(_G.Minimap and type(_G.Minimap.CreateLine) == "function")))
  end)
  add("Next: turn until the minimap's arrow points straight up (Rotate Minimap off), walk forward about 20 steps")
  add("in a straight line, and run /smm probe nav again. Then copy both reports.")
  return L
end

-- a window with the report, selected and ready to copy
local win
local function Show(text)
  if not win then
    win = CreateFrame("Frame", "SiobiMinimapProbeWindow", UIParent)
    win:SetSize(640, 400); win:SetPoint("CENTER"); win:SetFrameStrata("DIALOG")
    win:EnableMouse(true); win:SetMovable(true); win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving); win:SetScript("OnDragStop", win.StopMovingOrSizing)
    local bg = win:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.04, 0.04, 0.05, 0.94)
    pcall(ns.Border.NewBorder, win)
    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 16, -12); title:SetText("Siobi Minimap: navigation probe (Ctrl+C to copy)")
    local ok, scroll = pcall(CreateFrame, "ScrollFrame", nil, win, "ScrollFrameTemplate")
    if not ok then scroll = CreateFrame("ScrollFrame", nil, win) end
    scroll:SetPoint("TOPLEFT", 16, -34); scroll:SetPoint("BOTTOMRIGHT", -32, 44)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true); edit:SetAutoFocus(false); edit:SetFontObject(ChatFontNormal); edit:SetWidth(580)
    scroll:SetScrollChild(edit)
    edit:SetScript("OnEscapePressed", function() win:Hide() end)
    edit:SetScript("OnTextChanged", function(self, user) if user and self:GetText() ~= win.text then self:SetText(win.text); self:HighlightText() end end)
    edit:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    win.edit = edit
    local close = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    close:SetSize(96, 22); close:SetPoint("BOTTOMRIGHT", -16, 12); close:SetText(CLOSE or "Close")
    close:SetScript("OnClick", function() win:Hide() end)
    if type(UISpecialFrames) == "table" then tinsert(UISpecialFrames, "SiobiMinimapProbeWindow") end
  end
  win.text = text
  win.edit:SetText(text)
  win:Show()
  win.edit:SetFocus()
  win.edit:HighlightText()
end

function ns.ProbeNav(arg)
  local L = Report()
  if arg == "chat" then
    for _, l in ipairs(L) do ns.Print(l) end
    return
  end
  local ok = pcall(Show, table.concat(L, "\n"))
  if not ok then for _, l in ipairs(L) do ns.Print(l) end; return end
  ns.Print("navigation probe: in the window (Ctrl+C to copy), or /smm probe nav chat.")
end
