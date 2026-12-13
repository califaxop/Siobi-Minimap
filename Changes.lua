-- What's new (the Changelogs tab in the settings window, Suite.lua): the latest versions, newest
-- first, in players' words ("We've fixed...", "We've added..."). Updated with each release.
local _, ns = ...
ns.Suite.Changes("Siobi Minimap", {
  { "1.3.2", {
    "We've fixed the map showing black indoors (in Blackrock Mountain, for one) when Opacity is below 100%: the game draws no indoor map then, so indoors the map now stays at 100% and takes your Opacity again outside.",
  } },
  { "1.3.1", {
    "We've added Bugs & Feedback to the settings window (or /smm report): a bug report line to paste and links to report a bug or suggest a feature, as in our other addons.",
    "We've fixed the addon's description at the top of the settings window running under the search box when several of our addons are installed: it now stops short of it, in a smaller font on two lines when it's long.",
  } },
  { "1.3.0", {
    "We've added a settings window (/smm, or Esc > Options > AddOns): what shows on the frame, the zoom buttons, the border's colour (bronze, your class's or your own), the font and text sizes, the coordinates' decimals, wheel zoom, zooming back out and the map's opacity.",
    "We've made Siobi Minimap work alongside EllesmereUI and FlareUI: while their minimap is on, Siobi Minimap stands aside and asks once whether to use it instead (Compatibility shows where things stand).",
    "We've made the frame match your UI: with EllesmereUI, the look it's on (EllesmereUI Style, WoW Forever, Blizzard Style or Classic WoW UI); with FlareUI, its minimap's border (Heavy Bronze, Thick or Thin). Hereabouts' list joined below follows (Border: Match EllesmereUI / FlareUI).",
  } },
  { "1.2.0", {
    "We've added the frame look: the map in a window of its own, the zone on a pill at the top, the clock, calendar and add-on button along the bottom, compass letters and zoom buttons while hovered.",
  } },
})
