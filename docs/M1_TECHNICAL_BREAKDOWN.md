# Siobi Minimap — Milestone 1: how WoW Forever's minimap is built

Inspection only. Nothing is implemented yet.

**Sources**

- **UI code:** Forever's own interface code, build 1.60.1.71091. Forever loads the retail
  ("Mainline") minimap files, then its own "Camelot" overrides, chosen per file by
  `Blizzard_Minimap.toc`.
- **Atlas tables:** Forever's game tables `UiTextureAtlas`, `UiTextureAtlasMember` and
  `UiTextureAtlasElement`, build 1.60.1.71139, via wago.tools (product `wowf`).
- **Textures:** files 8026705, 8026708 and 8187590, read from Forever's game files to inspect them.
  None of them, nor anything made from them, goes into this repository or the addon. In game the
  addon only points the client at its own files.

What only the game can confirm is listed in §9. Nothing here is claimed as seen in game.

## 1. Frame hierarchy (Forever)

```
MinimapCluster            Frame, EditModeMinimapSystemTemplate + ResizeLayoutFrame, 256 x 256,
│                         TOPRIGHT of UIParent, strata LOW, toplevel; Edit Mode places and scales it
├─ ZoneTextButton         Button 152 x 23, TOP x+10: the header plate (atlas ui-hud-minimap-header-button)
│   └─ MinimapZoneText    FontString, GameFontHighlightSmall, left-aligned at x 8 (110 x 12)
├─ Tracking               Frame 17 x 17, RIGHT -> ZoneTextButton LEFT
│   └─ Button             MiniMapTrackingButtonTemplate 23 x 23 (atlas ui-hud-minimap-tracking-button)
├─ IndicatorFrame         HorizontalLayoutFrame under the header: MailFrame (mail icon), crafting orders
├─ MinimapContainer       Frame; size = the frame atlas's size (253 x 253); TOP x+10, y-30
│   ├─ Minimap            the map itself (type Minimap), 198 x 198, CENTER; mouse wheel = zoom,
│   │   │                 click = ping (only inside a circle of half its width)
│   │   ├─ ZoomHitArea, ZoomIn, ZoomOut   shown while the mouse is over the map
│   │   └─ MinimapBackdrop     Frame = the frame atlas's size, CENTER on Minimap
│   │       ├─ StaticOverlayTexture             (player housing interiors)
│   │       ├─ MinimapCompassTextureUnderlay    OVERLAY 1: the plain ring (rotating mode only)
│   │       ├─ MinimapCompassTexture            OVERLAY 2: THE BORDER (atlas UI-HUD-Minimap-Frame)
│   │       ├─ ExpansionLandingPageMinimapButton  (hidden on Forever)
│   │       └─ ExternalEventURLButton           TOPLEFT 9,-110 (ring atlas UI-HUD-Minimap-Frame-Cycle)
│   ├─ PlayerCoords       Frame 90 x 10, BOTTOM -> Minimap BOTTOM, y -18 (its own OnUpdate)
│   └─ DielFrame          Forever only (Diel.lua): the day / night badge, 42 x 42 ring + 33 x 33 sun or
│                         moon, CENTER of MinimapContainer +55, +86, frame level 5
├─ InstanceDifficulty     (MinimapInstanceDifficulty.lua)
└─ GamepadButtons, GamepadHudBackground
GameTimeFrame             the calendar button 23 x 23, TOPLEFT -> ZoneTextButton TOPRIGHT -4
AddonCompartmentFrame     the addon menu 23 x 22, under GameTimeFrame (parent MinimapCluster)
TimeManagerClockButton    THE CLOCK (Blizzard_TimeManager, loads on demand), parent MinimapCluster;
                          Forever pins it inside the header plate: RIGHT -> ZoneTextButton RIGHT -3,-1;
                          text TimeManagerClockTicker
HybridMinimap             (Blizzard_HybridMinimap) indoor / special maps: its own MapCanvas with a
                          round CircleMask (Interface\CharacterFrame\TempPortraitAlphaMask)
```

No frame here uses a secure template or is marked protected in the XML. The risk is Edit Mode,
which owns `MinimapCluster`'s position and size (§7).

## 2. The border artwork

`Camelot/Minimap.lua`, `UpdateMinimapConfig` (it runs at load and whenever the "rotate minimap"
setting changes):

| Mode | Border (MinimapCompassTexture) | Underlay | Mask (on Minimap) |
|---|---|---|---|
| Fixed north | `UI-HUD-Minimap-Frame` | none | `ui-hud-minimap-frame-generic-mask` |
| Rotating | `UI-HUD-Minimap-Frame-Pointer` | `UI-HUD-Minimap-Frame-Circle` | same |

The code asks for these plain names. Forever's client resolves them to its own `-c60` art: the
table also lists retail's art under the same plain names, at another size (438 x 460).
`MinimapContainer` is sized from `GetAtlasInfo`, and Forever's minimap is 253 across, so the client
must be returning the `-c60` versions. To be confirmed in game (§9.1).

Forever's minimap art, file **8026705** (512 x 512; at 2x, file **8026708**, 1024 x 1024):

| Atlas (-c60) | Size | 1x: L, R, T, B in 8026705 | What it is |
|---|---|---|---|
| ui-hud-minimap-frame | 253 x 253 | 1, 254, 1, 254 | the ring with the north triangle (fixed mode) |
| ui-hud-minimap-frame-circle | 253 x 253 | 256, 509, 1, 254 | the plain ring (rotating mode's underlay) |
| ui-hud-minimap-frame-pointer | 253 x 253 | 1, 254, 256, 509 | the north triangle alone (rotates) |
| ui-hud-minimap-header-button | 152 x 23 | 256, 408, 256, 279 | the header plate: dark bar, bronze rim, rounded ends |
| ui-hud-minimap-calendar-button | 23 x 23 | 410, 433, 256, 279 | calendar |
| ui-hud-minimap-tracking-button | 23 x 23 | 435, 458, 256, 279 | tracking (magnifier) |
| ui-hud-minimap-addon-indicator | 23 x 22 | 460, 483, 256, 278 | addon menu |
| ui-hud-minimap-frame-cycle | 42 x 42 | 256, 298, 281, 323 | small ring (day / night badge, event button) |
| ui-hud-minimap-daycycle / nightcycle | 33 x 33 | 256, 289, 325, 358 / 360, 393 | sun / moon |
| ui-hud-minimap-mail-icon | 32 x 24 | 256, 288, 395, 419 | mail |
| ui-hud-minimap-frame-generic-mask | 256 x 256 | file **8187590** | the round mask |

Shared with retail, in file 4618651: `ui-hud-minimap-zoom-in/-out` (and their down/mouseover
versions), `ui-hud-minimap-arrow-*` (the player arrow and edge arrows), `ui-hud-minimap-mail-*`, and
the `ui-hud-minimap-button-nineslice-*` set (a retail button style, not Forever's look).

**The ring's cross-section** (the band is the same all the way round; lighting is baked in, so the
top is brightest and the bottom darkest). At 1x, from outside in:

- 4 px soft shadow;
- 8 px bronze band: 5 px of lighter bronze with a bright highlight line, then 3 px of dark inner rim;
- 4 px soft inner shadow.

At 2x, 28 texels. The ring's band sits over the map's edge by about 6 UI units: band inner radius
≈ 93, map radius 99.

## 3. The mask

`Minimap:SetMaskTexture("ui-hud-minimap-frame-generic-mask")` is set by `UpdateMinimapConfig`, so
it is set again at load and on every change of "rotate minimap".

- **Main map.** A square mask on Minimap gives a square map. Siobi UI's earlier build
  (`Minimap:SetMaskTexture("Interface\\Buttons\\WHITE8X8")`) did this in Forever, and it stayed
  square when re-applied after `UpdateMinimapConfig`.
- **Indoor and special maps.** `HybridMinimap.MapCanvas` has its own round `CircleMask`; it needs a
  square texture too.
- **Clicks.** `Minimap:OnClick` only pings inside a circle of half the map's width, so the corners
  of a square map wouldn't ping without help.

## 4. Zoom, rotation, the player arrow, indicators

- **Zoom.** Mouse wheel (`Minimap:OnMouseWheel` → `Minimap_ZoomIn/Out` → `Minimap:SetZoom`). Plus
  buttons that show while the mouse is over the map, anchored at fixed offsets from the map's
  centre for the ring (88,-68 and 72,-84): on a square they'd float inside the map, so they need
  new places at the bottom-right corner.
- **Rotation.** The CVar `rotateMinimap` (also an Edit Mode setting). The client rotates the map
  itself; Forever only swaps the border art and keeps the triangle as `-pointer`.
- **Player arrow, blips, edge arrows.** Drawn by the client inside the Minimap frame (the
  `ui-hud-minimap-arrow-*` atlases); the mask clips them. Whether the client keeps edge arrows on a
  circle or follows a square mask needs checking in game (§9.4).
- **Tracking.** `MinimapCluster.Tracking.Button`. **Mail and crafting orders:**
  `MinimapCluster.IndicatorFrame`.
- **Other addons' buttons** (LibDBIcon and others) are placed by `GetMinimapShape()` when it's
  defined; returning `"SQUARE"` makes them follow a square edge.

## 5. Can the original border be reused on a square map?

**Yes for the edges, with one limit; no for the corners as they are.**

- **The ring can't be stretched into a square.** It's a circle; stretching a circle doesn't make
  straight sides.
- **The edges can be its own pixels.** Each side of the ring is, at its middle, a straight
  cross-section of the band, the same material across its whole length. A texture pointed at
  Forever's own minimap file, with texture coordinates on a 1-texel slice through the middle of
  the ring's top (or bottom, left, right), stretched along a straight edge, draws that side's exact
  bronze, highlight, dark rim and shadows. Each edge takes its slice from the matching side of the
  ring, so the baked lighting stays the same. This is done live with `SetTexture`/`SetAtlas` and
  `SetTexCoord`; no Blizzard file is copied.
- **The ring has no corners.** Forever has no corner piece for this border. The choices:
  - **(a) Mitred corners.** Each edge is cut at 45° where they meet (a mask on each edge), like a
    picture frame. Every pixel is still Forever's; the cut needs a tiny diagonal mask texture we
    make, which is not artwork.
  - **(b) Corner bosses.** Forever's own small ring (`frame-cycle`, the day/night badge's ring) sits
    on each corner over the joint.
  - **(c) Plain overlap.** Simplest, but a visible step at each corner.
- **The north triangle.** `frame-pointer` art, reused as is on the top edge (fixed north), as on
  the round frame.
- **Header and clock tab.** `header-button`, Forever's own plate, in three parts: rounded ends kept,
  the middle stretched to any width. The client's own slice margins for it (88 / 88 texels at 2x,
  confirmed in game) say exactly where to cut.
- **The limit: border size.** The band's thickness is set by the art. "Border size" can only scale
  the whole band (it gets thicker and softer), so it would have a small range, and is only offered
  if it still looks right.

The demonstration images (sent separately, not kept in the repository because they're made of
Blizzard's art) are:

1. the default round minimap rebuilt from Forever's own atlas data and layout code;
2. the four slices marked on the ring;
3. a feasibility square made only from those slices and the header plate (mitred corners, triangle
   and sun reused).

## 6. Proposed approach (Milestone 2 onward)

- **Keep Blizzard's own frames.** The real Minimap stays the map: no copy, no static picture.
  Inside `MinimapCluster` we resize and re-anchor (Minimap, MinimapContainer, MinimapBackdrop),
  never replace.
- **Square mask on both maps.** Set it on Minimap and on HybridMinimap's CircleMask; hook (post-hook
  only) `MinimapCluster:UpdateMinimapConfig` to put it back each time Blizzard sets the round one;
  `GetMinimapShape()` returns `"SQUARE"`.
- **Border.** Hide `MinimapCompassTexture` and its underlay; draw the four edges from the ring's
  slices (live texture coordinates); corners as you choose (§5); keep the north triangle (and, when
  rotating, Forever's own pointer behaviour); keep the day/night badge (re-anchored to a corner).
- **Header.** The existing `ZoneTextButton`, re-anchored and widened (three-part plate), the zone
  centred.
- **Clock tab.** The existing `TimeManagerClockButton`, moved into a plate under the map, joined to
  the frame (after Blizzard_TimeManager loads). No second clock, no new update handlers.
- **Clicks.** Ping in the corners with a hook, so the original click handling still runs.
- **Moving and sizing.** Moving stays Edit Mode's (native, no taint): Edit Mode's minimap
  position. Siobi Minimap's own size, shape and offsets go on top of it. Our own free mover
  instead would mean taking `MinimapCluster` away from Edit Mode, which risks taint and is not
  recommended.
- **Rectangular shapes.** Keep the Minimap square at the larger side and crop it with a
  rectangular mask, so the map never stretches. Whether the client accepts a non-square Minimap
  without stretching is unknown (§9.5).

## 7. Risks and compatibility

- **Edit Mode.** It sets `MinimapCluster`'s position, Size (it scales `MinimapContainer`) and
  "header underneath" (it re-anchors the header, the container and the indicators), and re-applies
  them on every layout load. Our layout re-applies after Edit Mode's (hooks), and we never call
  Edit Mode's own functions. Forever replaces `MinimapCluster.SetEditModeScale` (Diel.lua); we
  leave it alone.
- **Rotating map in a square.** The client may draw the map only inside a circle when rotating,
  leaving empty corners (§9.3).
- **Edge arrows** may still sit on a circle inside the square (§9.4).
- **PlayerCoords** has Blizzard's own OnUpdate; we only re-anchor it.
- **Other minimap addons.** Anything that also sets the minimap's mask or shape (SexyMap,
  FlareUI's minimap, Basic Minimap, ...) conflicts: detect them and stand aside, with a note in the
  report. LibDBIcon buttons follow `GetMinimapShape`. Questie and other map-pin addons draw through
  the minimap API and shouldn't care about the shape.
- **The atlas names** may not resolve to `-c60` everywhere; checked in §9.1.

## 8. What changes in Blizzard's UI (planned)

Only the minimap cluster's own parts:

- the mask (Minimap and HybridMinimap);
- the border textures (hidden, ours drawn instead from the same art);
- sizes and anchors of Minimap, MinimapContainer, MinimapBackdrop, ZoneTextButton, the zoom
  buttons, IndicatorFrame, GameTimeFrame, AddonCompartmentFrame, DielFrame, PlayerCoords and
  TimeManagerClockButton;
- `GetMinimapShape`.

Turning Siobi Minimap off puts them back after a /reload.

## 9. To confirm in game before Milestone 2

1. `/dump C_Texture.GetAtlasInfo("UI-HUD-Minimap-Frame")`: **confirmed in game.** 253 x 253, file
   8026708 (the 2x sheet), coordinates 1-507 / 1024: Forever's `-c60` art.
2. `/dump C_Texture.GetAtlasInfo("ui-hud-minimap-header-button")`: **confirmed in game.** 152 x 23, file
   8026708, coordinates 509-813 x 509-555 / 1024. The client also gives it slice margins (left 88,
   right 88, top 0, in the 2x texels): Blizzard's own rule for stretching it, so its rounded ends
   are 44 UI units each and only the middle stretches.
3. Rotating map with a square mask: are the corners filled?
4. Edge arrows (a quest or a party member far away): on the square's edge, or on a circle inside?
5. A non-square Minimap size: does the map stretch?

Items 3–5 need a test build (Milestone 2's first build includes a probe for them).

## 10. Decisions (after Milestone 1)

- **Corners: soft rounded,** radius 20 UI units. Forever has no corner art for this border, so these
  four pieces are the only artwork the addon ships: `art-source/corners.py` draws them (not copied)
  from the band's measured layout and tones per side, each corner blending its two sides' lighting,
  with a fine grain along the band. Output `Media/Corners.tga` (128 x 128, 2 texels per UI unit).
  Checked against Forever's real edges at the joints: no step in colour, highlight or shadow.
- **The etched marks are kept.** The plain ring has six notches across its band, at 35°, 153.5°,
  183°, 232.5°, 289° and 328° (counter-clockwise from 3 o'clock). In game each is a small cut-out of
  the ring itself (texture coordinates), turned to lie along its straight edge with `SetRotation`,
  placed where a line from the centre through the notch meets the square, and blended in with a
  soft round mask (a technical mask, not artwork).
- **It sits well with Hereabouts.** Default frame width **265 UI units** (map 235): exactly
  Hereabouts' default visible width (235 list + padding + border), so the two line up when
  Hereabouts hangs under the minimap. Both use bronze (Hereabouts' border tint 0.86, 0.66, 0.36), and
  the clock tab's plate (Forever's header plate) matches Hereabouts' XP/h and gold bars in kind.
- **The header plate** is cut by its own slice margins (88 / 88 texels at 2x), as the client reports.

## 11. Milestone 2 (0.1.0): what was built

Files: `SiobiMinimap.toc`, `Core.lua` (settings, events, error catching, `/smm`), `Border.lua` (the
frame), `Square.lua` (the square map), `Probe.lua` (`/smm probe`), `Media/` (Corners, SoftDot, Logo),
`tests/run.lua`.

Blizzard's frames changed (nothing replaced):

- **Minimap.** Square mask (`Interface\Buttons\WHITE8X8`), size 235 x 235, and a post-hook on
  OnMouseUp so clicks in the corners ping.
- **MinimapContainer and MinimapBackdrop.** Size 265 x 265. The container hangs from the cluster's
  right side (top or bottom as Edit Mode's header setting says).
- **MinimapCompassTexture and its underlay.** Alpha 0.
- **MinimapCluster.DielFrame.** Moved to the frame's top-right corner.
- **HybridMinimap.CircleMask.** Square.
- **GetMinimapShape.** Returns "SQUARE".
- **Post-hooks** (no Blizzard code replaced): `MinimapCluster:UpdateMinimapConfig`,
  `MinimapCluster:SetHeaderUnderneath` and `MinimapCluster:SetEditModeScale`. Each re-applies the
  square after Blizzard's own code.

Textures:

- **Forever's own art, live:** `UI-HUD-Minimap-Frame-Circle` (edges, marks) and
  `UI-HUD-Minimap-Frame-Pointer` (north).
- **The addon's own:** `Media/Corners.tga`, plus `Media/SoftDot.tga` (a technical mask).

Not yet (Milestone 3): the header and the clock tab. Blizzard's header still sits above the map as
before; with the wider map it may sit off-centre until then.

## 12. 0.1.1: fixes after the first look in game

What the first in-game screenshot showed, and what changed:

- **Edit Mode's box didn't match the frame.** Blizzard sizes `MinimapCluster` (a ResizeLayoutFrame)
  to all its parts plus `widthPadding` 20, and puts the header and map 10 right of its middle (the
  round ring's art isn't centred). Now a post-hook on `MinimapCluster:Layout` sizes the cluster to
  exactly the header's row (30) and the frame (265, times Edit Mode's size), and the container and
  `ZoneTextButton` are centred (`TOP` x 0, or `BOTTOM` with the header underneath). The tracking
  button, the calendar and the clock hang off `ZoneTextButton`, so the whole row is centred.
- **The etched marks looked jagged.** 0.1.0 cut each notch out of the round ring and turned it; a
  curved cut never lines up with a straight band. Now each mark is `Media/Mark.tga`
  (`art-source/marks.py`, replaced in 0.1.2, see §13): a drawn notch (a V cut running into a slit, dark, with a lit flank) laid
  over the square's own live band, turned in exact quarter turns. Only the cut is the addon's art;
  the band under it is still Forever's. `Media/SoftDot.tga` is gone.
- **Minimap buttons sat inside the map.** LibDBIcon-1.0 places a button by asking
  `GetMinimapShape()`, but only when it's made or moved; ours said "SQUARE" at login, after most
  buttons were made. Now it's said at our ADDON_LOADED, and at login (and the first loading screen)
  LibDBIcon re-places its buttons itself (`lib:SetButtonRadius(lib.radius)`, which keeps the radius).
  Their saved places are kept; the default (225 degrees) is the lower-left corner.
- **Coordinates sat outside the frame.** `MinimapContainer.PlayerCoords` now sits inside, at the
  map's bottom middle (10 up), above the frame's level, over a dark backing (black at 50%, as
  Hereabouts') shown only while Blizzard's text isn't empty (post-hooks on its `SetText` and
  `SetFormattedText`).

## 13. 0.1.2: the second look in game

- **The add-on button (the "13") was under the frame.** `AddonCompartmentFrame` hangs under the
  calendar (`GameTimeFrame`), where the wider frame covers it. It now joins the header's row, right
  of the calendar (re-placed after Blizzard's `SetHeaderUnderneath`, which moves it).
- **Addons' minimap buttons go in the add-on button** (the default; `/smm buttons map` turns it
  off after a /reload). LibDBIcon-1.0's own calls: `AddButtonToCompartment` (which also sets that
  button's `showInCompartment` in its addon's saved settings, LibDBIcon's own setting), then
  `Hide` (frame only, nothing saved). Ones we added are remembered in `SiobiMinimapDB.housed`, so
  turning it off takes only those back out. Buttons made later: LibDBIcon's
  `LibDBIcon_IconCreated` callback. Each call is checked before use; if a LibDBIcon copy lacks one,
  the buttons stay on the map and `/smm probe` says which call was missing. Buttons not made with
  LibDBIcon can't go in; the probe lists them by name.
- **The marks all looked alike.** Each of the six is now drawn after its own original (unrolled
  flat and compared side by side): a crack, a raised chip, a split, a nick, a V cut, a sliver.
  `Media/Marks.tga` holds six 32-texel tiles; `Media/Mark.tga` is gone.
- **Zoom buttons sat inside the map.** `Minimap.ZoomIn`, `ZoomOut` and `ZoomHitArea` (placed for
  the round map's lower right) now sit on the frame's right band, lower down (y -66, -83; the hit
  area between), above the frame's level.
- **The coordinates' backing looked like a plain black box.** It's now a small box drawn like
  Hereabouts' session bars: the game's tooltip border (edge 12), tinted bronze (0.86, 0.66, 0.36),
  over a dark background at 60%.

## 14. 0.1.3

- **The left edge's middle mark (183 degrees) read as a plain line.** Redrawn as a deep dent: a
  wide wedge driven in from the band's outside edge (a shaded face and a lit face, a crease, chips
  off its lip), split on across the band with a branch and scratches, the highlight line stepping
  beside it. The other five are unchanged.
- **Zoom buttons.** Centred on the right border's inner edge line (the map's edge, x = 117.5 from
  its middle), stacked at the middle of that side (+ at y 7, - at y -8, the hit area between).

## 15. 0.1.4: a simpler frame (your call after the fourth look in game)

Forever's ring band, the corner pieces, the etched marks and the north triangle are gone
(`Media/Corners.tga`, `Media/Marks.tga` and `art-source/` removed). Instead:

- **The border is Hereabouts' own:** the game's tooltip border (`Interface\Tooltips\UI-Tooltip-Border`)
  tinted bronze (0.86, 0.66, 0.36), at edge size 18 (Hereabouts' list uses 16), so the two sit
  flush. The frame is still 265 across, Hereabouts' default width.
- **No empty corners.** The map is 255 and reaches 5 under the border's inner side all round; its
  mask (`Media/MapMask.tga`, a white square with 7-texel rounded corners) rounds its corners to the
  border's, and a dark tooltip background on a frame just under the map fills whatever the rounding
  leaves. The indoor map's mask gets the same.
- **The header's buttons are inside the frame, top left,** clear of the border (6 for the
  border's line + 4): `ZoneTextButton` is anchored to the frame's top left, offset right by the
  tracking button's width (it hangs off the plate's left); the calendar, clock and mail follow
  their Blizzard anchors to the plate; the add-on button sits right of the calendar. All are raised
  above the frame's level, again after `UpdateMinimapConfig` (which sets the plate to level 10) and
  when `Blizzard_TimeManager` loads (the clock sets level 11 itself). The row is 228 wide of 265.
  Edit Mode's "header underneath" no longer moves anything; the row stays top left.
- **Edit Mode's box is exactly the frame** (265 x 265, times Edit Mode's size): there's no header
  row above it now.
- **The day / night badge** sits inside the top right corner, under the header's row.
- **Zoom buttons** sit inside the frame at the middle of its right side, clear of the border's
  line, and stay shown (a post-hook on `Minimap:OnLeave`, which hides them, shows them again).
- **Coordinates** sit at the map's bottom middle, their box clear of the border.

## 16. 0.1.5

- **A thicker border:** edge size 22 (was 18; Hereabouts' list uses 16). Its visible line is taken
  as 8 in from the outside, so the map is now 253 and reaches 6 under the border (still 265
  across), and its mask's corners are rounded 9 (was 7) to match the wider corner.
- **The day / night badge** sits flush in the frame's top right corner, over the border's corner
  (as it sat on Forever's ring), sized to fill the room the header's row leaves: 265 less where the
  row ends (227) less 3, so 35 across (Forever's is 42). Its scale and place are re-applied after
  Forever's own `SetEditModeScale`, which resets them.

## 17. 0.1.6

- **The border looked pixelated, with dark gaps.** Stretching the game's 16-pixel tooltip border to
  22 blurred it into blocks, and the map's rounded corners left dark wedges inside the border's
  nearly square inner corners. Now the border is the addon's own (`Media/Border.tga`,
  `art-source/border.py`), in the style of Hereabouts' (a dark outline, a bright bronze line, a dark
  bronze band, a lighter bevel, a dark inner edge), 7 across, drawn at 2 texels per UI unit so it
  stays sharp, as nine pieces (8-unit corners, edges stretched from each side's middle). Its outside
  corners are rounded (3); its inside is square. The map's mask is a plain square again
  (`Media/MapMask.tga` removed) and reaches 6 under the border, so there are no gaps.
- **The sun** sits in line with the header's row (centred on its middle, 22.5 down), right of the
  add-on button, with a 3-unit gap on both sides: to the button and to the border. It's sized to
  that room: 26 across. It never touches the border (its top at 9.5, the border to 7; its right at
  255, the border from 258).

## 18. 0.1.7

- **The border is Hereabouts' own, twice as thick.** Its lines measured from Hereabouts' border in
  game, from the outside in: a dark outline (15, 8, 3), a medium bronze line (142, 98, 52), a dark
  bronze band (93, 60, 29 to 80, 51, 23), a soft light line (180, 137, 80), a mid bronze line
  (112, 85, 49), a dark inner edge (35, 23, 11). Each twice as wide: 12 across, with soft steps
  between lines (no bright line on the outside as 0.1.6 had). Corners 14; the map is 243 and
  reaches 11 under the border (still 265 across).
- **The zone's plate narrows** by just what the sun needs to keep its 26 across, 3 clear of the
  add-on button and the border (10 at this border: 152 to 142, its text 110 to 100, so it stays
  clear of the clock). The plate's art has stretch margins (88 texels each side), so it narrows
  cleanly.

## 19. 0.1.8

- **The border read as a picture frame.** The inner light line and the mid line are gone. It's now
  one bronze band between a thin dark outline (1) and a thin dark inner edge (about 1), blended
  smoothly: brightest toward the outside (204, 154, 88), deeper toward the inside (122, 84, 40),
  like a thicker version of Hereabouts' bronze border. Still 12 across, so nothing inside moved.

## 20. 0.1.9

- **0.1.8's border was too light and too thick.** Now 9 across (was 12; 0.1.6's was 7), in
  Hereabouts' darker bronze tones: a dark outline, bronze from (156, 112, 62) toward the outside to
  (90, 59, 28) toward the inside, a dark inner edge. Corners 12; the map is 249 and reaches 8 under
  the border (still 265 across). The zone's plate narrows by 4 (to 148) to keep the sun's room.

## 21. 0.1.10

- **Half as thick:** 4.5 across (was 9), the same colours, drawn at 4 texels per UI unit so the
  thin lines stay crisp; outside corners rounded 1.5; corners 8. The map is 258 and reaches 3.5
  under the border (still 265 across).
- **The zone's plate** keeps its full 152 (there's room again). **The sun** stays 26 across,
  centred in the room between the add-on button and the border (5.5 each side), in line with the
  header's row.

## 22. 0.1.11

- **A stray line along the right side's inner edge.** The border's thin dark inner edge, drawn from
  a texture at 4 texels per UI unit (about three times the screen's density), caught on one side
  and not the other. The dark inner edge is gone (the bronze runs straight to the map), and the
  border is drawn at 2 texels per unit, close to the screen's own.
- **Curved corners, like Hereabouts':** radius 4 outside, 2 inside. The map's square corners sit
  under the border there, so there's no gap.

## 23. 0.1.12: for Hereabouts' attached list

A small read-only API, `SiobiMinimap` (API 1): `GetFrame()`, `Border` (the border's file, its
corner's texture box, its width) and `SetJoinedBelow(on)`. With a frame joined below (Hereabouts'
list, attached), the bottom corners go square: the sides run straight to the bottom and the bottom
line runs the full width, so the two frames share one line and read as one. Nothing of Blizzard's
changes.

## 24. 0.1.13: the Game Menu's border

The frame is now the game's own Game Menu border: Blizzard's "Dialog" nine-slice layout
(`NineSliceUtil.ApplyLayoutByName`, the pieces `DialogBorderTemplate` uses, `UI-Frame-DiamondMetal-*`),
drawn live from the game's files, so it matches the game's menus exactly. The layout's band sits 12
in from its edge (a soft shadow outside), so its frame reaches 12 past ours; the band is 8.5 across,
the map 250, reaching 7.5 under it (still 265 across). The corners carry the menu's diamond studs.
The zone's plate narrows by 3 (to 149) to keep the sun's room. Without `NineSliceUtil` the addon's
own drawn border is used.

Joined below (Hereabouts' list attached, API 2): the bottom corners hide, the sides run straight to
the layout's bottom (on into the list's), and the bottom line spans between them as a divider.
Hereabouts draws the same layout with no top line or top corners, its sides running up.

## 25. 0.1.14

Joined below, the Game Menu border keeps all its corners (your call: it's the game's own design).
Hereabouts lays its top line exactly over the minimap's bottom line (8.5 up into it), the two
layouts' corner pieces meeting in the game's own joint, one stud each side.

## 26. 0.1.15

Joined below again shows four studs in all (your call, after seeing six): our bottom corners hide,
our sides run straight down into the list's, and our bottom line spans between them as the divider;
Hereabouts draws no top line or top corners. Hereabouts, while attached, moves with the minimap
(it doesn't drag or nudge on its own in Edit Mode).

## 27. 0.1.16

Joined below, no line between the map and the list (your call: it didn't belong): our bottom line
and the dark fill under the map hide too, and Hereabouts starts right at the map's bottom edge
(`GetBorder().inset`, 7.5 above our frame's bottom), the sides running straight through.

## 28. 0.1.17: the Game Menu border's real size

In game the Dialog layout's pieces are 32 across, not the 64 the atlas tables suggested, so the
band sat about 6 further out than computed: gaps inside it on both addons, and Edit Mode's box (our
frame) inside the band. Now the piece's size is read from the game when the border is made
(`TopLeftCorner:GetWidth()`, 32 if the client doesn't say) and the rest follows: the band lies 24 to
41 of the piece's 128 texels across (Forever's -c60 art, measured): at 32, the layout reaches 6 past
our frame, the band is 4.25 across on our edge, and the map (258.5) reaches 1 under it. Hereabouts
reads the same numbers (`GetBorder()`), so it's fixed with this too.

## 29. 0.1.18: the player frame's border

The Game Menu border looked out of place against the rest of the UI. The frame is now the player
frame's own border: the bronze band, clipped corners and soft inner shadow round its name and bars
(`UI-HUD-UnitFrame-Player-PortraitOn`, Forever's -c60 art), drawn live as nine pieces cut from it
(2x texels of the 396 x 142 art): its right corners (x 380..392, y 21..33 and 109..121; mirrored for
the left), and one-texel runs of its top (y 21..33), bottom (y 109..121) and right side (x 380..392,
between the bars' dividers), each 6 UI units deep. Only the border is cut, not the frame's dark
fill. The band is 3.5 across; the map (259) reaches 3 under it. The Dialog nine-slice is gone; the
drawn border stays as the fallback.

API 3: `SiobiMinimap.NewBorder(frame)` makes the same border on another addon's frame, with
`:Layout(openTop, openBottom)`; Hereabouts uses it for the attached list (its top open), so the two
match exactly. Joined below, our bottom corners and line hide and our sides run on.

## 30. 1.0.1

The zoom buttons moved from the middle of the right side (where the map's pins crowd them, hard to
click) to the bottom right corner, clear of the border's line by 4: - in the corner, + 2 above it.
