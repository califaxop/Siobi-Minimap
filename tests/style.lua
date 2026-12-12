-- (1.3.0 test 2) Siobi Minimap's looks: lua5.1 tests/style.lua (from the addon's folder). Each case
-- runs in a fresh stand-in (tests/style_case.lua).
local CASES = {
  { "none", "nothing else installed: our own bronze" },
  { "eui", "EllesmereUI Style: the flat box, its pill and row borders boxes too" },
  { "forever", "EllesmereUI's WoW Forever: our own bronze" },
  { "blizzard", "EllesmereUI's Blizzard Style: its slim line (its own ForeverBorder)" },
  { "blizzard-noring", "Blizzard Style without EllesmereUI's ring: the bronze" },
  { "classic", "EllesmereUI's Classic WoW UI: the chat tab rim, tooltip boxes" },
  { "mixed-profile", "EllesmereUI's modules on mixed looks: the profile's whole-UI look" },
  { "majority", "nothing rendered or recorded: most modules on WoW Forever" },
  { "nothing-said", "nothing rendered or recorded: EllesmereUI's own look" },
  { "flare", "FlareUI, Heavy Bronze (its default)" },
  { "flare-noatlas", "FlareUI, Heavy Bronze on a client without the atlas: the bronze" },
  { "flare-bordered", "FlareUI's Bordered header: Heavy Bronze" },
  { "flare-thin", "FlareUI, Thin" },
  { "flare-thick", "FlareUI, Thick" },
  { "flare-none", "FlareUI, None: as Thin" },
  { "flare-lsm", "FlareUI, a Shared Media border: as Thick" },
  { "matchoff", "matching switched off: our own bronze under EllesmereUI" },
}
local passed, failed = 0, 0
for _, c in ipairs(CASES) do
  local h = io.popen("lua5.1 tests/style_case.lua " .. c[1] .. " 2>&1")
  local out = h:read("*a"); h:close()
  if out:match("ok%s*$") then passed = passed + 1; io.write("ok    " .. c[2] .. "\n")
  else failed = failed + 1; io.write("FAIL  " .. c[2] .. "\n      " .. out:gsub("\n", "\n      ") .. "\n") end
end
io.write(string.format("\n%d passed, %d failed\n", passed, failed))
if failed > 0 then os.exit(1) end
