-- Siobi Minimap's offline tests for EllesmereUI's and FlareUI's minimaps (1.3.0): lua5.1 tests/compat.lua
-- (from the addon's folder). Stand-ins for their switches as read from their source (EllesmereUI
-- 10.1.3, FlareUI 7.3.8); what the real UIs do is checked in game, never claimed from these.
dofile("tests/mock.lua")
local obj = MOCK.obj
tinsert, tremove = table.insert, table.remove
UISpecialFrames = {}
C_Timer = { After = function(_, fn) fn() end }
MOCK.reloads, MOCK.disabled, MOCK.popups = 0, {}, {}
ReloadUI = function() MOCK.reloads = MOCK.reloads + 1 end
C_AddOns.DisableAddOn = function(n) MOCK.disabled[n] = true end
StaticPopupDialogs = {}
StaticPopup_Show = function(which, a, b, c) table.insert(MOCK.popups, { which = which, a = a, b = b, c = c }) end
-- FlareUI: its global table (its ns) and its AceDB settings, minimap switched on
FlareUI = { db = { profile = { minimap = { enabled = true } } } }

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

local before = function() return "ROUND" end
GetMinimapShape = before
MOCK.Fire("ADDON_LOADED", "SiobiMinimap")
MOCK.Fire("PLAYER_LOGIN")
local C, Q = ns.Compat, ns.Square

test("FlareUI's minimap on: Siobi Minimap stands aside (no square map, GetMinimapShape left alone)", function()
  assert(C.aside and C.rival and C.rival.key == "FlareUI")
  assert(not Q.started, "Square never started")
  assert(GetMinimapShape == before, "theirs kept")
  assert(Minimap._mask == nil, "the mask untouched")
end)

test("it asks once: use Siobi Minimap, or keep FlareUI's", function()
  assert(#MOCK.popups == 1 and MOCK.popups[1].which == "SIOBI_MINIMAP_RIVAL" and MOCK.popups[1].a == "FlareUI")
  local d = StaticPopupDialogs.SIOBI_MINIMAP_RIVAL
  assert(d.button1 == "Use Siobi Minimap" and d.button2 == "Keep FlareUI's")
  assert(not d.text:lower():find("the game", 1, true))
end)

test("Keep FlareUI's: kept, said in chat, and not asked at the next login", function()
  StaticPopupDialogs.SIOBI_MINIMAP_RIVAL.OnCancel(nil, nil, "clicked")
  assert(SiobiMinimapDB.rivals.FlareUI == "theirs")
  assert(PRINTS[#PRINTS]:find("FlareUI's minimap is kept", 1, true))
  assert(C.Status():find("you chose to keep theirs", 1, true))
  MOCK.popups = {}
  C.decided = false
  MOCK.Fire("PLAYER_LOGIN")
  assert(#MOCK.popups == 0 and not Q.started)
end)

test("Use Siobi Minimap: FlareUI's switch turned off (as its own does) and the game reloads", function()
  C.Use(C.rival)
  assert(FlareUI.db.profile.minimap.enabled == false and MOCK.reloads == 1)
  assert(SiobiMinimapDB.rivals.FlareUI == "siobi")
  assert(C.Rival() == nil, "no rival now")
end)

test("EllesmereUI's minimap (its EllesmereUIMinimap addon) on: the rival; Use disables that addon only", function()
  MOCK.loaded.EllesmereUI, MOCK.loaded.EllesmereUIMinimap = true, true
  local u = C.Rival()
  assert(u and u.key == "EllesmereUI")
  C.Use(u)
  assert(MOCK.disabled.EllesmereUIMinimap and not MOCK.disabled.EllesmereUI and MOCK.reloads == 2)
end)

test("EllesmereUI on a client it blocks (EUI_CLIENT_BLOCKED): its minimap does nothing, so no rival", function()
  EUI_CLIENT_BLOCKED = true
  assert(C.Rival() == nil)
  assert(C.Status():find("EllesmereUI and FlareUI installed", 1, true), C.Status())
  EUI_CLIENT_BLOCKED = nil
end)

test("no errors caught", function() assert(next(ns.errors) == nil, next(ns.errors)) end)

io.write(string.format("\n%d passed, %d failed\n", passed, failed))
if failed > 0 then os.exit(1) end
