-- Siobi Minimap's offline tests: lua5.1 tests/run.lua (from the addon's folder). The addon's files,
-- in the toc's order, on a stand-in for the game; then the checks. What the real client draws is
-- checked in game (/smm probe), never claimed from these.
local events, hooks = {}, {}
MOCK = { cvars = { rotateMinimap = "0" }, loaded = {}, cursor = { 0, 0 }, pings = {} }
local function obj(name)
  local o = { _scripts = {}, _shown = true, _alpha = 1, _points = {}, _name = name, _w = 0, _h = 0, _scale = 1 }
  return setmetatable(o, { __index = function(t, k)
    local m = MOCK.methods[k]
    if m then return m end
    if type(k) ~= "string" or not k:match("^%u") then return nil end
    if k:find("^Create") then return function() return obj() end end
    if k:find("^Get") or k:find("^Is") then return function() return nil end end
    return function() end
  end })
end
MOCK.methods = {
  SetScript = function(s, n, f) s._scripts[n] = f end,
  HookScript = function(s, n, f) local p = s._scripts[n]; s._scripts[n] = p and function(...) p(...); f(...) end or f end,
  RegisterEvent = function(s, e) events[e] = events[e] or {}; table.insert(events[e], s) end,
  Show = function(s) s._shown = true end, Hide = function(s) s._shown = false end,
  SetShown = function(s, v) s._shown = v and true or false end, IsShown = function(s) return s._shown end,
  SetAlpha = function(s, a) s._alpha = a end, GetAlpha = function(s) return s._alpha end,
  SetSize = function(s, w, h) s._w, s._h = w, h end, GetWidth = function(s) return s._w end, GetHeight = function(s) return s._h end,
  SetWidth = function(s, w) s._w = w end, SetHeight = function(s, h) s._h = h end,
  SetPoint = function(s, ...) table.insert(s._points, { ... }) end, ClearAllPoints = function(s) s._points = {} end,
  SetTexture = function(s, t, ...) s._tex = t end, SetTexCoord = function(s, ...) s._coords = { ... } end,
  SetMaskTexture = function(s, t) s._mask = t end,
  GetScale = function(s) return s._scale end, GetEffectiveScale = function() return 1 end,
  GetCenter = function() return 500, 500 end,
  PingLocation = function(s, x, y) table.insert(MOCK.pings, { x, y }) end,
  GetFrameLevel = function() return 2 end,
  CreateTexture = function(s) local t = obj(); s._textures = s._textures or {}; table.insert(s._textures, t); return t end,
  CreateMaskTexture = function() return obj() end,
}
CreateFrame = function(_, name, parent) local f = obj(name); f._parent = parent; if name then _G[name] = f end; return f end
hooksecurefunc = function(t, name, fn) local orig = t[name]; rawset(t, name, function(...) local r = orig(...); fn(...); return r end) end
GetCVar = function(n) return MOCK.cvars[n] end
GetCursorPosition = function() return MOCK.cursor[1], MOCK.cursor[2] end
GetBuildInfo = function() return "1.60.1", "71139", "", 16001 end
C_AddOns = { IsAddOnLoaded = function(n) return MOCK.loaded[n] or false end, GetAddOnMetadata = function() return "0.1.0" end }
SlashCmdList = {}
format = string.format
PRINTS = {}
print = function(...) local t = {}; for i = 1, select("#", ...) do t[i] = tostring(select(i, ...)) end; PRINTS[#PRINTS + 1] = table.concat(t, " ") end
-- Forever's atlases, as the client reported them in game (2x file 8026708)
local ATLAS = {
  ["UI-HUD-Minimap-Frame-Circle"] = { file = 8026708, width = 253, height = 253, leftTexCoord = 509 / 1024, rightTexCoord = 1015 / 1024, topTexCoord = 1 / 1024, bottomTexCoord = 507 / 1024 },
  ["UI-HUD-Minimap-Frame-Pointer"] = { file = 8026708, width = 253, height = 253, leftTexCoord = 1 / 1024, rightTexCoord = 507 / 1024, topTexCoord = 509 / 1024, bottomTexCoord = 1015 / 1024 },
}
C_Texture = { GetAtlasInfo = function(n) return ATLAS[n] end }
-- Forever's minimap, as far as the addon touches it
Minimap = obj("Minimap"); Minimap._w, Minimap._h = 198, 198
MinimapBackdrop = obj("MinimapBackdrop")
MinimapCompassTexture = obj("MinimapCompassTexture"); MinimapCompassTextureUnderlay = obj("MinimapCompassTextureUnderlay")
MinimapCluster = obj("MinimapCluster")
MinimapCluster.MinimapContainer = obj("MinimapContainer")
MinimapCluster.DielFrame = obj("DielFrame")
-- Blizzard's own UpdateMinimapConfig: the round mask and frame, back at the atlas's size
MinimapCluster.UpdateMinimapConfig = function(self)
  Minimap:SetMaskTexture("ui-hud-minimap-frame-generic-mask")
  self.MinimapContainer:SetSize(253, 253)
  MinimapBackdrop:SetSize(253, 253)
  MinimapCompassTexture:SetAlpha(1)   -- (a real SetAtlas doesn't change alpha; this checks we'd survive if it did)
end
MinimapCluster.SetEditModeScale = function() end
-- Edit Mode's "header underneath": Blizzard resets the container's points
MinimapCluster.SetHeaderUnderneath = function(self, under) self.MinimapContainer:ClearAllPoints(); self.MinimapContainer:SetPoint("TOP", self, "TOP", 10, -30) end
function MOCK.Fire(e, ...) for _, f in ipairs(events[e] or {}) do if f._scripts.OnEvent then f._scripts.OnEvent(f, e, ...) end end end

local ns = {}
for line in io.lines("SiobiMinimap.toc") do
  line = line:gsub("%s+$", "")
  if line ~= "" and not line:match("^#") then assert(loadfile(line))("SiobiMinimap", ns) end
end

local passed, failed = 0, 0
local function test(name, fn)
  local ok, err = pcall(fn)
  if ok then passed = passed + 1; io.write("ok    " .. name .. "\n")
  else failed = failed + 1; io.write("FAIL  " .. name .. "\n      " .. tostring(err) .. "\n") end
end
local function near(a, b, eps) return math.abs(a - b) < (eps or 1e-6) end

MOCK.Fire("ADDON_LOADED", "SiobiMinimap")
MOCK.Fire("PLAYER_LOGIN")

test("login: the real Minimap gets a square mask and a square size; Forever's round frame is hidden", function()
  assert(Minimap._mask == "Interface\\Buttons\\WHITE8X8", tostring(Minimap._mask))
  assert(Minimap._w == 235 and Minimap._h == 235)
  assert(MinimapCluster.MinimapContainer._w == 265, "the container fits the frame: " .. MinimapCluster.MinimapContainer._w)
  assert(MinimapCompassTexture._alpha == 0 and MinimapCompassTextureUnderlay._alpha == 0)
  assert(GetMinimapShape() == "SQUARE")
end)

test("Blizzard's UpdateMinimapConfig (load, rotate) puts the round mask back: ours goes back on after it", function()
  MinimapCluster:UpdateMinimapConfig()
  assert(Minimap._mask == "Interface\\Buttons\\WHITE8X8" and MinimapCompassTexture._alpha == 0)
  assert(MinimapCluster.MinimapContainer._w == 265 and MinimapBackdrop._w == 265)
end)

test("edges: slices of Forever's own ring, one texel across the middle of the matching side", function()
  local f = SiobiMinimapFrame
  local L, R, T = 509 / 1024, 1015 / 1024, 1 / 1024
  local top = f.edges.top._coords
  assert(f.edges.top._tex == 8026708, "drawn from the game's own file")
  assert(near(top[1], L + (R - L) * (0.5 - 0.25 / 506)) and near(top[2], L + (R - L) * (0.5 + 0.25 / 506)), "the middle column")
  assert(near(top[3], T + (507 / 1024 - T) * 32 / 506) and near(top[4], T + (507 / 1024 - T) * 74 / 506), "across the band")
  local left = f.edges.left._coords
  assert(near(left[1], L + (R - L) * 32 / 506) and near(left[3], T + (507 / 1024 - T) * (0.5 - 0.25 / 506)), "left: the middle row")
  assert(f.edges.top._h == 21 and f.edges.left._w == 21)
end)

test("corners: the addon's own pieces, one 42-texel box from each corner of Media/Corners", function()
  local c = SiobiMinimapFrame.corners
  assert(#c == 4 and c[1]._tex:find("Media\\Corners$"))
  assert(near(c[1]._coords[2], 42 / 128) and near(c[4]._coords[1], 1 - 42 / 128) and c[1]._w == 21)
end)

test("etched marks: six, each on the edge a line through it meets, its cut turned to lie along that edge", function()
  local B = ns.Border
  -- 35 degrees meets the right edge, 92.8 up from the middle, moved in to the band's middle
  local x, y, normal = B.NotchPlace(132.5, 35)
  assert(normal == 0 and near(x, 122, 1e-9) and near(y, 132.5 / math.cos(math.rad(35)) * math.sin(math.rad(35)), 1e-6), x .. " " .. y)
  local _, _, n2 = B.NotchPlace(132.5, 289); assert(n2 == 270, "289 degrees: the bottom edge")
  -- the cut: screen up runs along the band (the ring's tangent), screen right points out (its radius)
  local ulx, uly, llx, lly, urx, ury = B.NotchCoords(0, 1, 0, 1, 35, -35)
  local upx, upy = ulx - llx, -(uly - lly)        -- screen up, in the ring's own (y up) terms
  local rx, ry = urx - ulx, -(ury - uly)           -- screen right
  local t = math.rad(35)
  assert(near(upx / math.sqrt(upx ^ 2 + upy ^ 2), -math.sin(t), 1e-6) and near(upy / math.sqrt(upx ^ 2 + upy ^ 2), math.cos(t), 1e-6), "up = along the band")
  assert(near(rx / math.sqrt(rx ^ 2 + ry ^ 2), math.cos(t), 1e-6) and near(ry / math.sqrt(rx ^ 2 + ry ^ 2), math.sin(t), 1e-6), "right = outward")
  assert(#SiobiMinimapFrame.marks == 6 and ns.Border.masked, "six, blended")
end)

test("north triangle on a fixed map; hidden when the map turns (Blizzard's update re-checks)", function()
  assert(SiobiMinimapFrame.north._shown)
  MOCK.cvars.rotateMinimap = "1"; MinimapCluster:UpdateMinimapConfig()
  assert(not SiobiMinimapFrame.north._shown)
  MOCK.cvars.rotateMinimap = "0"; MinimapCluster:UpdateMinimapConfig()
  assert(SiobiMinimapFrame.north._shown)
end)

test("the day / night badge sits on the frame's top right corner, and stays there when Edit Mode rescales", function()
  local d = MinimapCluster.DielFrame
  local p = d._points[1]
  assert(p[1] == "CENTER" and p[2] == SiobiMinimapFrame and p[3] == "TOPRIGHT" and p[4] == -22)
  d._scale = 0.5; MinimapCluster:SetEditModeScale(2)
  p = d._points[1]
  assert(p[4] == -44, "offset follows the badge's own scale: " .. tostring(p[4]))
end)

test("clicks in the square's corners ping; inside the circle Blizzard's own click does it (we don't double it)", function()
  Minimap._w = 235
  MOCK.pings = {}
  MOCK.cursor = { 500 + 110, 500 + 110 }   -- a corner: outside the circle, inside the square
  Minimap._scripts.OnMouseUp(Minimap, "LeftButton")
  assert(#MOCK.pings == 1 and MOCK.pings[1][1] == 110)
  MOCK.cursor = { 500 + 20, 500 + 20 }
  Minimap._scripts.OnMouseUp(Minimap, "LeftButton")
  assert(#MOCK.pings == 1, "inside: left to Blizzard")
end)

test("the indoor map's own round mask goes square when it loads", function()
  HybridMinimap = obj("HybridMinimap"); HybridMinimap.CircleMask = obj()
  MOCK.Fire("ADDON_LOADED", "Blizzard_HybridMinimap")
  assert(HybridMinimap.CircleMask._tex == "Interface\\Buttons\\WHITE8X8" and ns.Square.hybrid)
end)

test("/smm probe reports without an error; rect and square switch the map's height", function()
  PRINTS = {}
  SlashCmdList.SIOBIMINIMAP("probe")
  local text = table.concat(PRINTS, "\n")
  assert(text:find("UI-HUD-Minimap-Frame-Circle: 253 x 253, file 8026708", 1, true) and text:find("SQUARE", 1, true), text)
  SlashCmdList.SIOBIMINIMAP("probe rect"); assert(Minimap._h == 170)
  SlashCmdList.SIOBIMINIMAP("probe square"); assert(Minimap._h == 235)
  assert(next(ns.errors) == nil, "no errors caught")
end)

test("the map's container hangs from the cluster's right side (all on screen), top or bottom as Edit Mode's header setting says", function()
  local c = MinimapCluster.MinimapContainer
  local p = c._points[1]
  assert(p[1] == "TOPRIGHT" and p[2] == MinimapCluster and p[3] == "TOPRIGHT" and p[5] == -30, p[1])
  MinimapCluster:SetHeaderUnderneath(true)
  p = c._points[1]
  assert(#c._points == 1 and p[1] == "BOTTOMRIGHT" and p[5] == 30, "after Blizzard's reset: " .. p[1])
  MinimapCluster:SetHeaderUnderneath(false)
  assert(c._points[1][1] == "TOPRIGHT")
end)

test("off: saved for the next /reload", function()
  SlashCmdList.SIOBIMINIMAP("off"); assert(SiobiMinimapDB.enabled == false)
  SlashCmdList.SIOBIMINIMAP("on"); assert(SiobiMinimapDB.enabled == true)
end)

io.write(string.format("\n%d passed, %d failed\n", passed, failed))
os.exit(failed == 0 and 0 or 1)
