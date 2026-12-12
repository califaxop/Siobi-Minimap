-- (1.3.0 test 2) Which look the frame is drawn in: the rest of your UI's. With EllesmereUI installed,
-- the look it renders (its Appearance page: EllesmereUI Style, WoW Forever, Blizzard Style, Classic
-- WoW UI); with FlareUI, FlareUI's (its minimap's Border choice: Heavy Bronze, Thick or Thin); with
-- neither, Siobi Minimap's own (the player frame's bronze). Read once, when the frame is made: a
-- change shows after a /reload (EllesmereUI's own look switch reloads). Settings > Border can turn the
-- matching off (matchUI).
-- Read from their source (EllesmereUI 10.1.3, FlareUI 7.3.8):
--   EllesmereUI.RenderedLook(): "eui", "blizzard", "classic" or "forever" (every loaded module on
--   one look), false (mixed), nil (none loaded). Then the profile's whole-UI look
--   (EllesmereUI.ProfileWindowSkinLook, else GetActiveProfileData().windowSkinLook), then
--   ForeverLookMajority(); else its own look ("eui").
--   FlareUI: FlareUI.db.profile.minimap.squareBorder ("bronze" | "thick" | "thin" | "none" | a
--   Shared Media border's name), squareHeader ("headerless" | "art").
local _, ns = ...
local S = {}
ns.Style = S

-- what each look is called (the settings window, /smm compat)
S.NAMES = {
  siobi = "Siobi Minimap's own",
  eui = "EllesmereUI Style", forever = "WoW Forever", blizzard = "Blizzard Style", classic = "Classic WoW UI",
  flare = "FlareUI",
}
-- each look's border (Border.lua B.KINDS)
local KIND = { siobi = "unitframe", forever = "unitframe", eui = "flat", blizzard = "slim", classic = "classic" }

local LOOKS = { eui = true, blizzard = true, classic = true, forever = true }
local function Call(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, v = pcall(fn, ...)
  if ok then return v end
  return nil
end

-- EllesmereUI's look, or nil when it isn't loaded
function S.EUILook()
  local E = rawget(_G, "EllesmereUI")
  if type(E) ~= "table" then return nil end
  local look = Call(E.RenderedLook)
  if LOOKS[look] then return look end
  local prof = Call(E.GetActiveProfileData)
  if type(prof) == "table" then
    look = Call(E.ProfileWindowSkinLook, prof)
    if LOOKS[look] then return look end
    look = prof.windowSkinLook
    if LOOKS[look] then return look end
  end
  if Call(E.ForeverLookMajority) then return "forever" end
  return "eui"
end

-- FlareUI's minimap border choice, or nil when FlareUI isn't loaded
function S.FlareBorder()
  local fl = rawget(_G, "FlareUI")
  if type(fl) ~= "table" then return nil end
  local p = type(fl.db) == "table" and fl.db.profile
  local m = type(p) == "table" and type(p.minimap) == "table" and p.minimap or {}
  local b = m.squareBorder
  if m.squareHeader == "art" then return "bronze" end      -- (its Bordered header: the same box, in bronze here)
  if b == nil or b == "bronze" then return "bronze" end
  if b == "thin" or b == "none" then return "thin" end      -- (None: no frame at all; Thin, the nearest with one)
  return "thick", (b ~= "thick" and type(b) == "string") and b or nil   -- (a Shared Media border: as Thick, as FlareUI lays it out)
end

-- { name, kind, ... }: the look in use (latched the first time it's asked once the frame is made)
function S.Get()
  if S.latched then return S.latched end
  local st
  local match = not (ns.db and ns.db.matchUI == false)
  local eui = match and S.EUILook()
  if eui then
    st = { name = eui, kind = KIND[eui], ui = "EllesmereUI" }
    -- Blizzard Style's slim line is EllesmereUI's own (its ForeverBorder); without it, the bronze
    local E = rawget(_G, "EllesmereUI")
    if eui == "blizzard" and not (type(E) == "table" and Call(E.ForeverBorderOK) and type(E.ForeverBorder) == "function") then
      st.kind = "unitframe"
    end
  else
    local fb, lsm = nil, nil
    if match then fb, lsm = S.FlareBorder() end
    if fb then
      st = { name = "flare", kind = fb == "bronze" and "bronze" or "edge", edge = fb, lsm = lsm, ui = "FlareUI" }
    else
      st = { name = "siobi", kind = "unitframe" }
    end
  end
  if ns.Border and ns.Border.frame then S.latched = st end
  return st
end

-- one line for the settings window and /smm compat
function S.Describe()
  local st = S.Get()
  if st.name == "siobi" then
    if ns.db and ns.db.matchUI == false and (S.EUILook() or S.FlareBorder()) then return "Look: Siobi Minimap's own (matching your UI is off)." end
    return "Look: Siobi Minimap's own."
  end
  local what = st.ui == "FlareUI" and ("FlareUI's (" .. ({ bronze = "Heavy Bronze", thick = "Thick", thin = "Thin" })[st.edge] .. " border)")
    or ("EllesmereUI's " .. S.NAMES[st.name])
  return "Look: " .. what .. "."
end
