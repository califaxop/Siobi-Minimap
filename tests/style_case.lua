-- (1.3.0 test 2) One look, in a fresh stand-in: lua5.1 tests/style_case.lua <case> (tests/style.lua
-- runs them all). EllesmereUI's and FlareUI's tables are stand-ins with the functions Style.lua and
-- Border.lua call, as their source (EllesmereUI 10.1.3, FlareUI 7.3.8) defines them. What the real
-- client draws is checked in game, never claimed from these.
dofile("tests/mock.lua")
local obj = MOCK.obj
dofile("tests/frame_env.lua")
MOCK.methods.SetClipsChildren = function(s, v) s._clips = v end
MOCK.methods.SetAtlas = function(s, a) s._atlas = a end
MOCK.methods.SetDesaturated = function(s, v) s._desat = v end
MOCK.methods.SetBackdropColor = function(s, r, g, b, a) s._bd = { r, g, b, a } end

local case = arg[1]
local function EUI(look, extra)
  local E = { IS_FOREVER = true, seats = {} }
  E.RenderedLook = function() return look end
  E.GetActiveProfileData = function() return extra and extra.profile or nil end
  E.ForeverLookMajority = function() return extra and extra.majority or false end
  E.ForeverBorderOK = function() return not (extra and extra.noRing) end
  E.ForeverBorder = function(frame)
    local ring = { box = CreateFrame("Frame", nil, frame) }
    for i = 1, 8 do ring[i] = frame:CreateTexture() end
    E.ring = ring
    return ring
  end
  E.ForeverBorderSeat = function(ring, rel) E.seats[#E.seats + 1] = rel end
  E.ForeverBorderPaint = function(ring, r, g, b, a, desat) ring.painted = { r, g, b, desat } end
  E.ForeverBorderDivider = function(frame) local t = frame:CreateTexture(); t._divider = true; return t end
  EllesmereUI = E
  return E
end
local function Flare(border, header)
  FlareUI = { db = { profile = { minimap = { enabled = false, squareBorder = border, squareHeader = header } } } }
end
local fetched
LibStub = function(name)
  if name == "LibSharedMedia-3.0" then
    return { Fetch = function(_, kind, n) fetched = n; return "LSM\\" .. n end }
  end
end
MOCK.ATLAS["heavybronze-frame-basic"] = { file = 777, width = 64, height = 64, leftTexCoord = 0, rightTexCoord = 1, topTexCoord = 0, bottomTexCoord = 1 }

local want = {}
if case == "eui" then EUI("eui"); want = { style = "eui", kind = "flat" }
elseif case == "forever" then EUI("forever"); want = { style = "forever", kind = "unitframe" }
elseif case == "blizzard" then EUI("blizzard"); want = { style = "blizzard", kind = "slim" }
elseif case == "blizzard-noring" then EUI("blizzard", { noRing = true }); want = { style = "blizzard", kind = "unitframe" }
elseif case == "classic" then EUI("classic"); want = { style = "classic", kind = "classic" }
elseif case == "mixed-profile" then EUI(false, { profile = { windowSkinLook = "classic" } }); want = { style = "classic", kind = "classic" }
elseif case == "majority" then EUI(nil, { majority = true }); want = { style = "forever", kind = "unitframe" }
elseif case == "nothing-said" then EUI(nil); want = { style = "eui", kind = "flat" }
elseif case == "flare" then Flare(nil); want = { style = "flare", kind = "bronze" }
elseif case == "flare-noatlas" then Flare("bronze"); MOCK.ATLAS["heavybronze-frame-basic"] = nil; want = { style = "flare", kind = "unitframe" }
elseif case == "flare-bordered" then Flare("thin", "art"); want = { style = "flare", kind = "bronze" }
elseif case == "flare-thin" then Flare("thin"); want = { style = "flare", kind = "edge", edgeSize = 8, line = 3.5, lsm = "FlareUI Thin" }
elseif case == "flare-thick" then Flare("thick"); want = { style = "flare", kind = "edge", edgeSize = 16, line = 4.5, lsm = "FlareUI Thick" }
elseif case == "flare-none" then Flare("none"); want = { style = "flare", kind = "edge", edgeSize = 8, line = 3.5, lsm = "FlareUI Thin" }
elseif case == "flare-lsm" then Flare("Some Border"); want = { style = "flare", kind = "edge", edgeSize = 16, line = 4.5, lsm = "Some Border" }
elseif case == "matchoff" then EUI("eui"); SiobiMinimapDB = { matchUI = false }; want = { style = "siobi", kind = "unitframe" }
elseif case == "none" then want = { style = "siobi", kind = "unitframe" }
else error("no such case: " .. tostring(case)) end

local ns = {}
for line in io.lines("SiobiMinimap.toc") do
  line = line:gsub("%s+$", "")
  if line ~= "" and not line:match("^#") then assert(loadfile(line))("SiobiMinimap", ns) end
end
MOCK.Fire("ADDON_LOADED", "SiobiMinimap")
MOCK.Fire("PLAYER_LOGIN")
local B, L = ns.Border, ns.Look

local function check(cond, msg) if not cond then error(msg or "check failed", 2) end end
check(next(ns.errors) == nil, "no errors: " .. tostring(next(ns.errors) and select(2, next(ns.errors)).msg))
check(SiobiMinimap.GetStyle() == want.style, "style " .. tostring(SiobiMinimap.GetStyle()))
check(B.kind == want.kind, "kind " .. tostring(B.kind))
local K = B.KINDS[B.kind]
check(ns.LINE == (want.line or K.line) and ns.INSET == K.inset, "line / inset " .. ns.LINE .. " " .. ns.INSET)
check(math.abs(ns.MAP - (ns.OUTER - 2 * ns.INSET)) < 1e-9, "the map fills the frame inside the inset")
local gb = SiobiMinimap.GetBorder()
check(gb.kind == B.kind and gb.line == ns.LINE and gb.inset == ns.INSET and type(gb.bg) == "table", "GetBorder describes it")
check(ns.Style.Describe():find("^Look: "), "described")

-- the border the look draws, open at the bottom while a list is joined below
local o = B.border
B.SetJoinedBelow(true)
check(o.openBottom == true and B.joined, "joined below")
if o.holder then
  -- a whole frame: drawn past the open side, cut off at it by its holder
  check(o.holder._clips == true, "the holder clips its children")
  local hb = o.holder._points[2]
  check(hb[1] == "BOTTOMRIGHT" and hb[5] == 0, "the holder ends at the open bottom")
  local ab = o.art._points[2]
  check(ab[5] < -40, "the art runs on past it (its corners cut off)")
else
  check(o.pieces.B._shown == false and o.pieces.BL._shown == false and o.pieces.L._shown ~= false, "the bottom's pieces go; the sides run on")
end
check(L.seam._shown == true, "the seam is shown")
if B.kind == "flat" then check(L.seamH == 1 and L.seam._tex:find("WHITE8X8"), "a 1 unit line") end
if B.kind == "classic" then check(L.seamH == 5 and L.seam._tex:find("ChatFrameTab"), "the chat tab rim's bottom") end
if B.kind == "slim" then check(L.seam._divider and L.seamH == 6, "EllesmereUI's own divider") end
if B.kind == "bronze" or B.kind == "edge" then check(L.seam._tex:find("TooltipDivider"), "FlareUI's divider") end
B.SetJoinedBelow(false)
check(o.openBottom == false, "closed again")

-- Hereabouts' border (SiobiMinimap.NewBorder) is the same look, open at its top
local holder = CreateFrame("Frame")
local hb = SiobiMinimap.NewBorder(holder)
check(hb and hb.kind == B.kind, "Hereabouts' border is the same kind: " .. tostring(hb and hb.kind))
hb:Layout(true, false)
check(hb.openTop == true and hb.openBottom == false)

-- painted on hover: each look's own colour under the tint
L.Paint(1)
if B.kind == "flat" then
  local vc = o.pieces.T._vc
  check(vc[1] == 0 and vc[2] == 0 and vc[3] == 0, "EllesmereUI Style's line stays black")
elseif B.kind == "slim" then
  check(EllesmereUI.ring.painted and EllesmereUI.ring.painted[3] < 1, "EllesmereUI's ring painted (lit toward gold)")
  check(#EllesmereUI.seats >= 1, "seated")
elseif B.kind == "bronze" then
  local a = o.pieces.A
  check(a._atlas == "heavybronze-frame-basic", "FlareUI's heavy bronze atlas")
  check(math.abs(a._vc[1] - 0.88 * (1 + (1 - 1) * 0)) < 0.2 and a._vc[3] < a._vc[1], "in FlareUI's art tint")
elseif B.kind == "edge" then
  local bd = o.art._backdrop
  check(bd and bd.edgeSize == want.edgeSize, "edge size " .. tostring(bd and bd.edgeSize))
  check(fetched == want.lsm, "FlareUI's border from Shared Media: " .. tostring(fetched))
  check(o.art._border and o.art._border[3] < o.art._border[1], "in FlareUI's bronze")
end
-- a colour of your own wins over the look's
SiobiMinimapDB.border = "custom"; SiobiMinimapDB.borderColor = { 0.2, 0.4, 0.6 }
L.Paint(0)
if o.pieces.T then check(o.pieces.T._vc[3] == 0.6, "your colour") end
SiobiMinimapDB.border = "bronze"

-- the pill and the row's borders
local t = L.islet
if B.kind == "flat" or B.kind == "classic" then
  check(t.box and t.L._shown == false and t.boxFill._shown, "the pill is the look's own box")
  local c = t.text._color
  if B.kind == "flat" then check(c[1] == 1 and c[2] == 1 and c[3] == 1, "white text") else check(c[1] == 1 and c[2] == 0.82, "gold text") end
  check(L.bezels.clock.box and L.bezels.clock.p[1]._shown == false, "the clock's border is a box too")
  check(L.bezels.cal.boxFill._shown == false, "over the calendar: hollow")
else
  check(t.box == nil and t.L._shown ~= false, "the pill is Forever's art")
  if B.kind == "bronze" or B.kind == "edge" then check(t.L._vc and t.L._vc[3] < t.L._vc[1], "tinted as FlareUI tints its minimap art") end
end
check(next(ns.errors) == nil, "no errors after: " .. tostring(next(ns.errors)))
io.write("ok\n")
