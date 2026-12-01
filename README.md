# Siobi Minimap

A square, resizable minimap for World of Warcraft: Forever that keeps Forever's own minimap look,
with your zone on top and the clock in a tab underneath.

It isn't a new interface: it's Forever's own minimap, made square, as if Blizzard had offered a
square option. The border is drawn from Forever's own minimap art at runtime (nothing of Blizzard's
is copied into the addon), and the map, tracking, zoom, rotation, mail and other addons' minimap
buttons keep working as normal.

**Status:** in development. Not released yet. 0.1.2 is the current test build (Milestone 2: the square map
and its frame).

## Commands

- `/smm probe`: what your client does with a square map (for testing)
- `/smm buttons menu` / `/smm buttons map`: addons' minimap buttons in Blizzard's add-on button (the default) or on the map (after a /reload)
- `/smm on` / `/smm off`: turn it on or off (after a /reload)
- `/smm errors`: anything Siobi Minimap caught going wrong

- CurseForge project: 1845404
- How Forever's minimap is built, and how Siobi Minimap reuses its border:
  `docs/M1_TECHNICAL_BREAKDOWN.md`

## Feedback

Bug reports and ideas: open an issue on this repository.
