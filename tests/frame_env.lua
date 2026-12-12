-- (1.3.0 test 2) the frame look's stand-in, shared by tests/frame.lua and tests/style_case.lua
local obj = MOCK.obj
-- effective scales: a frame's scale times its parents'
MOCK.methods.GetEffectiveScale = function(s)
  local e, f, n = 1, s, 0
  while f and n < 20 do e = e * (rawget(f, "_scale") or 1); f = rawget(f, "_parent"); n = n + 1 end
  return e
end
MOCK.methods.IsMouseOver = function(s) return rawget(s, "_over") or false end
MOCK.methods.IsVisible = function(s) return s._shown end
MOCK.methods.SetVertexColor = function(s, r, g, b, a) s._vc = { r, g, b, a } end
MOCK.methods.SetTextColor = function(s, r, g, b) s._color = { r, g, b } end
MOCK.methods.SetFrameStrata = function(s, v) s._strata = v end
MOCK.methods.GetFrameStrata = function(s) return s._strata or "LOW" end
MOCK.methods.SetRotation = function(s, r) s._rot = r end
MOCK.methods.SetFont = function(s, p, z, fl) s._font = { p, z, fl } end
MOCK.methods.GetFont = function(s) local v = rawget(s, "_font"); if v then return v[1], v[2], v[3] end return "Fonts\\FRIZQT__.TTF", 12, "" end
MOCK.methods.SetJustifyH = function(s, v) s._justifyH = v end
MOCK.methods.SetScript = function(s, n, f) s._scripts[n] = f end
MOCK.methods.GetScript = function(s, n) return s._scripts[n] end
MOCK.now = 100
GetTime = function() return MOCK.now end
MOCK.zone = "Durotar"
GetMinimapZoneText = function() return MOCK.zone end
MOCK.zoomed = 0
Minimap_ZoomIn = function() MOCK.zoomed = MOCK.zoomed + 1 end
Minimap_ZoomOut = function() MOCK.zoomed = MOCK.zoomed - 1 end
-- sizes Blizzard gives the row's buttons (test values)
MinimapCluster.Tracking._w, MinimapCluster.Tracking._h = 17, 17
MinimapCluster.Tracking.Button._w, MinimapCluster.Tracking.Button._h = 23, 23
GameTimeFrame._w, GameTimeFrame._h = 34, 23
GameTimeFrame.StateTexture._w, GameTimeFrame.StateTexture._h = 23, 23
AddonCompartmentFrame._w, AddonCompartmentFrame._h = 22, 22
TimeManagerClockButton._w, TimeManagerClockButton._h = 40, 16
MinimapCluster.DielFrame._w, MinimapCluster.DielFrame._h = 42, 42
MinimapCluster.IndicatorFrame.MailFrame = obj("MailFrame"); MinimapCluster.IndicatorFrame.MailFrame._shown = false
MinimapCluster.IndicatorFrame.MailFrame._w, MinimapCluster.IndicatorFrame.MailFrame._h = 20, 20
-- parents, as Forever has them (the cluster's children; the map in its container)
for _, b in ipairs({ MinimapCluster.Tracking, GameTimeFrame, AddonCompartmentFrame, TimeManagerClockButton,
  MinimapCluster.IndicatorFrame, MinimapCluster.ZoneTextButton, MinimapCluster.MinimapContainer }) do b._parent = MinimapCluster end
MinimapCluster.Tracking.Button._parent = MinimapCluster.Tracking
GameTimeFrame.StateTexture._parent = GameTimeFrame
-- the add-on count's art (an atlas, 44 square) and its text; the clock's ticker
MOCK.ATLAS["test-addon-box"] = { file = 4242, width = 22, height = 22, leftTexCoord = 0.25, rightTexCoord = 0.5, topTexCoord = 0.5, bottomTexCoord = 0.75 }
AddonCompartmentFrame.StateTexture._w, AddonCompartmentFrame.StateTexture._h = 44, 44
AddonCompartmentFrame.StateTexture.GetAtlas = function() return "test-addon-box" end
AddonCompartmentFrame.StateTexture._parent = AddonCompartmentFrame
AddonCompartmentFrame.Text._parent = AddonCompartmentFrame
AddonCompartmentFrame.Text._font = { "Fonts\\ARIALN.TTF", 10, "OUTLINE" }
TimeManagerClockTicker = obj("TimeManagerClockTicker"); TimeManagerClockTicker._parent = TimeManagerClockButton
TimeManagerClockTicker._font = { "Fonts\\FRIZQT__.TTF", 14, "" }; TimeManagerClockTicker._text = "12:34"
MinimapCluster.IndicatorFrame.MailFrame._parent = MinimapCluster.IndicatorFrame
Minimap._parent = MinimapCluster.MinimapContainer
MinimapCluster.DielFrame._parent = MinimapCluster.MinimapContainer
MinimapCluster.MinimapContainer.PlayerCoords._parent = MinimapCluster.MinimapContainer
MinimapCluster.MinimapContainer.PlayerCoords.CoordText._parent = MinimapCluster.MinimapContainer.PlayerCoords
-- (test 5) the day / night badge's ring (42) and sun (33), as textures; the tracking button's own art
MOCK.ATLAS["test-diel-ring"] = { file = 4343, width = 42, height = 42, leftTexCoord = 0, rightTexCoord = 0.5, topTexCoord = 0, bottomTexCoord = 0.5 }
MOCK.methods.GetObjectType = function(s) return rawget(s, "_type") end
MOCK.methods.AddMaskTexture = function(s, m) s._masks = s._masks or {}; table.insert(s._masks, m) end
local function tex(w, atlas) local t = obj(); t._type = "Texture"; t._w, t._h = w, w; if atlas then t.GetAtlas = function() return atlas end end; return t end
DIEL_RING, DIEL_SUN = tex(42, "test-diel-ring"), tex(33)
MinimapCluster.DielFrame.GetRegions = function() return DIEL_SUN, DIEL_RING end
TRACK_BG, TRACK_ART = tex(17), tex(23)
MinimapCluster.Tracking.GetRegions = function() return TRACK_BG end
MinimapCluster.Tracking.Button.GetRegions = function() return TRACK_ART end

