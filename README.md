# Siobi Minimap

A square minimap for World of Warcraft: Forever, framed in your player frame's own bronze border,
and made to sit flush with Hereabouts' quest list: the same width, attached as one frame.

> For the best experience, use Siobi Minimap with **Hereabouts**: its quest list attaches under the map as one frame.

It isn't a new map: it's Forever's own minimap, made square. The zone, clock, calendar, tracking and
add-on buttons sit inside the frame at its top left, and the map, tracking, zoom, rotation, mail and
other addons' minimap buttons keep working as normal (other addons' buttons are gathered into
Blizzard's add-on button by default).

With Hereabouts installed, its list attaches under the minimap as one frame (Hereabouts: Settings,
Tracker, "Attach under Siobi Minimap"), with a Hereabouts button that folds the list into a slim bar.

## Settings

`/smm` (or Esc > Options > AddOns > Siobi Minimap) opens the settings window:

- **General:** the square map on or off, the look (frame or header), and where addons' minimap buttons go.
- **Parts:** which parts of the frame show (zone name, tracking, day / night badge, clock, calendar, add-on button, coordinates, N E S W) and the zoom buttons (while hovered, always or never).
- **Border:** whether the frame matches EllesmereUI or FlareUI (below), and its colour: its own, your class's, or a colour of your own.
- **Text:** the font (Blizzard (Default), EllesmereUI's or FlareUI's when installed, Blizzard's other fonts, SharedMedia's), the text sizes, and the coordinates' decimals.
- **Map:** zoom with the mouse wheel, and zoom back out after a while.
- **Compatibility:** EllesmereUI's and FlareUI's minimaps.

## EllesmereUI and FlareUI

EllesmereUI and FlareUI each bring a minimap of their own, which reshapes the same minimap, so only one
can run. While theirs is on, Siobi Minimap stands aside and touches nothing, and asks once: **Use Siobi
Minimap** switches theirs off the way their own switch does (EllesmereUI's Minimap module, FlareUI's
Minimap setting) and reloads; **Keep theirs** keeps it. The rest of their UI is untouched, and
Hereabouts attaches under Siobi Minimap with either installed.

The frame matches the rest of your UI (Border: Match EllesmereUI / FlareUI, on by default), and
Hereabouts' list joined below follows:

- **EllesmereUI**, by the look on its Appearance page: EllesmereUI Style, a flat dark box in a thin
  black line (the zone and the bottom row's buttons in boxes like it); WoW Forever, Siobi Minimap's
  own bronze; Blizzard Style, EllesmereUI's own slim bronze line; Classic WoW UI, the vanilla chat
  tab's rim (the zone and buttons in tooltip boxes).
- **FlareUI**, by its minimap's Border setting: Heavy Bronze (its default), Thick or Thin, in
  FlareUI's bronze.

A change of look shows after a /reload.

## Recent changes
- **1.3.3:** We've removed the map's Opacity setting: the map is now always fully solid, for everyone, indoors and out (this also ends the map turning black indoors).
- **1.3.2:** We've fixed the map showing black indoors (in Blackrock Mountain, for one) when Opacity is below 100%: the game draws no indoor map then, so indoors the map now stays at 100% and takes your Opacity again outside.
- **1.3.1:** We've added Bugs & Feedback to the settings window (or /smm report): a bug report line to paste and links to report a bug or suggest a feature, as in our other addons. We've fixed the addon's description at the top of the settings window running under the search box when several of our addons are installed: it now stops short of it, in a smaller font on two lines when it's long.
- **1.3.0:** A settings window (/smm): which parts show, the zoom buttons, the border's colour, the font and text sizes, the coordinates' decimals, wheel zoom, zooming back out and opacity. Works alongside EllesmereUI and FlareUI: while their minimap is on, Siobi Minimap stands aside and asks once which to use; otherwise the frame takes their look (EllesmereUI's Appearance, FlareUI's minimap border).
- **1.2.0:** A new look, the player frame's: the map fills the frame like a map window. At the top, the zone's name sits on a pill built from the calendar button's border, over the N, with the tracking button and the day / night badge right against it, the tracking button in the badge's round frame; at the bottom left, inside the border, the clock, calendar (and mail) and add-on count, each in the add-on count's border, with Hereabouts' fold button after them when its list is attached, level with your coordinates in the bottom right. The clock, the coordinates and the add-on count share one font size. The zone, the buttons and the coordinates stay on top of the map's icons, and the zone's pill is solid, so nothing on the map shows through it. Hereabouts' settings button sits inside the top-right corner, and with Hereabouts' list attached, the map ends on the frame's own bronze band (the list's sections start right under it). N, E, S and W mark the edges (they turn with the map when it rotates). The zoom buttons show while the cursor is over the map; the mouse wheel zooms. `/smm look header` brings back 1.1.0's header. If Hereabouts isn't installed, Siobi Minimap suggests it once in chat.
- **1.1.0:** With Hereabouts attached below, its bar names the zone, so the minimap's header drops the zone's name: the tracking button, clock, calendar and add-on button stay, the plate shrinks to a small box round the clock, and the day / night badge is a little larger. The add-on button is now the same size as the tracking button, and the header's buttons are evenly spaced. The header's plate no longer springs back to full width when you hover it.
- **1.0.3:** The group finder's eye (shown while you're queued or your group is listed) now sits in the minimap's bottom left corner instead of inside the map. Moved in Edit Mode, it stays where you put it.
- **1.0.2:** Fixed a faint circle showing round you inside quest areas on the minimap (the ring the game draws where a quest area meets the edge of a round minimap). The quest areas' own outline and fill still show.
- **1.0.1:** The zoom buttons (+ and -) now sit in the minimap's bottom right corner, away from the map's pins, so they're easy to click.
- **1.0.0:** First release. Forever's own minimap, made square, in the player frame's bronze border. The zone, clock, calendar, tracking and add-on buttons sit inside the frame at its top left, with the day / night badge beside them; the coordinates and zoom buttons sit inside too. Other addons' minimap buttons are gathered into Blizzard's add-on button. Hereabouts attaches under it as one frame.

## Commands

- `/smm`: the settings window
- `/smm compat`: whether EllesmereUI's or FlareUI's minimap is on, what Siobi Minimap is doing about it, and which look the frame is in
- `/smm report`: Bugs & Feedback (a report line to paste, links to report a bug or suggest a feature)
- `/smm probe`: what your client does with a square map (for testing)
- `/smm buttons menu` / `/smm buttons map`: addons' minimap buttons in Blizzard's add-on button (the default) or on the map (after a /reload)
- `/smm look frame` / `/smm look header`: the player frame's look (the default) or 1.1.0's header (after a /reload)
- `/smm on` / `/smm off`: turn it on or off (after a /reload)
- `/smm errors`: anything Siobi Minimap caught going wrong

- CurseForge project: 1845404
- How Forever's minimap is built, and how Siobi Minimap reuses its border:
  `docs/M1_TECHNICAL_BREAKDOWN.md`

## Feedback

Bug reports and ideas: open an issue on this repository.
