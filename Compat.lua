-- (1.3.0) EllesmereUI's and FlareUI's minimaps. Each reshapes the same Minimap as Siobi Minimap
-- (its mask, size, border and buttons), so only one can run. When one is on, Siobi Minimap stands
-- aside (touches nothing) and asks once: use Siobi Minimap (theirs is switched off the way their own
-- switch does it, then the interface reloads) or keep theirs. The answer is kept; the settings window
-- (Compatibility) shows where things stand and can change it.
-- Read from their source (EllesmereUI 10.1.3, FlareUI 7.3.8):
--   EllesmereUI: its minimap is the EllesmereUIMinimap addon (on by default). EllesmereUI's own
--   Modules page turns it off with C_AddOns.DisableAddOn("EllesmereUIMinimap") and a reload. On a
--   client it doesn't support it loads but does nothing (EUI_CLIENT_BLOCKED).
--   FlareUI: its minimap is a module that starts only when FlareUI2_DB's profile.minimap.enabled is
--   true (off by default); its settings switch writes that and reloads. FlareUI's table is the
--   global FlareUI (its ns), its settings FlareUI.db.profile.
local _, ns = ...
local C = {}
ns.Compat = C

local function Loaded(name)
  local ok, v = pcall(function() return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(name) end)
  return ok and v and true or false
end
local function FlareMinimap()
  local fl = rawget(_G, "FlareUI")
  local p = type(fl) == "table" and type(fl.db) == "table" and fl.db.profile
  return type(p) == "table" and type(p.minimap) == "table" and p.minimap or nil
end

-- each UI: its name, whether it's installed, whether its minimap is on, and how to switch it off
C.UIS = {
  { key = "EllesmereUI", name = "EllesmereUI",
    installed = function() return Loaded("EllesmereUI") end,
    on = function() return Loaded("EllesmereUIMinimap") and not rawget(_G, "EUI_CLIENT_BLOCKED") end,
    off = function() C_AddOns.DisableAddOn("EllesmereUIMinimap") end,
    how = "EllesmereUI's Minimap module is switched off (as its own Modules page does)" },
  { key = "FlareUI", name = "FlareUI",
    installed = function() return type(rawget(_G, "FlareUI")) == "table" or Loaded("FlareUI") end,
    on = function() local m = FlareMinimap(); return m ~= nil and m.enabled == true end,
    off = function() local m = FlareMinimap(); if m then m.enabled = false end end,
    how = "FlareUI's Minimap is switched off (as its own Minimap switch does)" },
}

-- the UI whose minimap is on, if any
function C.Rival()
  for _, u in ipairs(C.UIS) do
    local ok, on = pcall(u.on)
    if ok and on then return u end
  end
end

local function Choices()
  ns.db.rivals = type(ns.db.rivals) == "table" and ns.db.rivals or {}
  return ns.db.rivals
end
function C.Choice(u) return u and Choices()[u.key] end

-- true: Siobi Minimap leaves the minimap alone this session (decided at login)
function C.Aside()
  if C.decided then return C.aside end
  return C.Rival() ~= nil
end
function C.Decide()
  C.decided = true
  C.rival = C.Rival()
  C.aside = C.rival ~= nil
  return C.aside
end

-- the pop-up: theirs on, and no answer yet (or "Siobi's" chosen, but theirs is on again)
function C.Use(u)
  Choices()[u.key] = "siobi"
  local ok, err = pcall(u.off)
  if not ok then ns.Print("couldn't switch " .. u.name .. "'s minimap off: " .. tostring(err)); return false end
  if ReloadUI then ReloadUI() end
  return true
end
function C.Keep(u)
  Choices()[u.key] = "theirs"
  ns.Print(u.name .. "'s minimap is kept: Siobi Minimap stands aside. /smm to change.")
end
function C.Ask(u)
  if not (StaticPopupDialogs and StaticPopup_Show) then return end
  StaticPopupDialogs.SIOBI_MINIMAP_RIVAL = {
    text = "%s's minimap is on. It reshapes the same minimap as Siobi Minimap, so only one can run.\n\n"
      .. "Use Siobi Minimap: %s, and the interface reloads.\n\nKeep %s's: Siobi Minimap stands aside (/smm to change).",
    button1 = "Use Siobi Minimap", button2 = "Keep " .. u.name .. "'s",
    OnAccept = function() ns.Try("compat", C.Use, u) end,
    OnCancel = function(_, _, reason) if reason == "clicked" then ns.Try("compat", C.Keep, u) end end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
  }
  StaticPopup_Show("SIOBI_MINIMAP_RIVAL", u.name, u.how, u.name)
end

-- one line for /smm and the settings window
function C.Status()
  local u = C.Rival()   -- (now: a switch flipped since login shows at once)
  if u then
    local ch = C.Choice(u)
    return string.format("%s's minimap is on: Siobi Minimap is standing aside%s.", u.name,
      ch == "theirs" and " (you chose to keep theirs)" or " (waiting for your answer)")
  end
  local names = {}
  for _, x in ipairs(C.UIS) do
    local ok, inst = pcall(x.installed)
    if ok and inst then names[#names + 1] = x.name end
  end
  if #names > 0 then return table.concat(names, " and ") .. " installed, with " .. (#names > 1 and "their minimaps" or "its minimap") .. " off: Siobi Minimap is in use." end
  return "No other minimap: Siobi Minimap is in use."
end

ns.On("PLAYER_LOGIN", function()
  if not (ns.db and ns.db.enabled) then return end
  if not C.decided then C.Decide() end
  local u = C.rival
  if not u or C.Choice(u) == "theirs" then return end
  if C_Timer and C_Timer.After then C_Timer.After(3, function() ns.Try("compat", C.Ask, u) end) else C.Ask(u) end
end)
