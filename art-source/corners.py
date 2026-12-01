"""Siobi Minimap's corner pieces (the only artwork the addon ships; everything else is Forever's own
art, drawn live from the game's files).

Forever's minimap ring has no corners, so a square frame with soft rounded corners needs four small
pieces. They're drawn here, not copied: the ring's band is modelled as what it looks like, a
rounded bronze tube lit from above with a golden highlight line along its middle and a soft shadow
on both sides, with measured proportions and tones (docs/M1_TECHNICAL_BREAKDOWN.md §2). Then that
tube is bent round a quarter circle.

    python3 art-source/corners.py [--preview DIR]

Writes Media/Corners.tga: 128 x 128, 2 texels per UI unit, one rounded square ring whose four
corners are cut out in game with texture coordinates. RADIUS is the outer corner radius in texels.
"""
import math
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "Media")
SIZE = 128          # texels (64 UI units)
RADIUS = 40         # outer corner radius: 20 UI units
# the band across, in texels from the frame's outside edge (2x): 6 clear, 7 shadow, 17 band, 7 shadow
CLEAR, SHADOW, BAND = 6, 7, 17
LINE = (8, 10)      # the highlight line's place within the band (texels from the band's outside edge)

# Each side of Forever's ring, measured (docs §2): the band's outer half (its outside end, then its
# end by the line), the highlight line, the inner half (by the line, then its inside end). The ring is
# lit from above, so the top's outer half is light and its inner half dark, the bottom the other way
# round. A corner blends its two sides by angle.
SIDES = {
    "top":    ((114, 89, 63), (180, 157, 127), (226, 172, 108), (51, 25, 16), (64, 35, 19)),
    "bottom": ((39, 18, 4), (50, 33, 18), (180, 156, 114), (159, 129, 83), (82, 53, 32)),
    "left":   ((88, 66, 41), (98, 68, 41), (208, 155, 92), (56, 29, 17), (58, 32, 16)),
    "right":  ((82, 60, 39), (136, 110, 82), (175, 150, 116), (105, 80, 52), (98, 72, 46)),
}
SHADOW_A = [7, 21, 42, 70, 106, 149, 198]   # the shadow's alpha, from the clear side in (measured)
SS = 4                                       # drawn at 4x, then scaled down


def side_colour(name, t):
    """t across the band, 0 (outside) .. 1 (inside), for one side."""
    o0, o1, ln, i0, i1 = (np.array(c, dtype=float) for c in SIDES[name])
    lo, hi = LINE[0] / BAND, LINE[1] / BAND
    t = t[..., None]
    outer = o0 + (o1 - o0) * np.clip(t / lo, 0, 1)
    inner = i0 + (i1 - i0) * np.clip((t - hi) / (1 - hi), 0, 1)
    return np.where(t < lo, outer, np.where(t < hi, ln, inner))


def draw():
    S, R = SIZE * SS, RADIUS * SS
    yy, xx = np.mgrid[0:S, 0:S] + 0.5
    cx = np.clip(xx, R, S - R)
    cy = np.clip(yy, R, S - R)
    dxv, dyv = xx - cx, yy - cy
    rr = np.hypot(dxv, dyv)
    inCorner = (np.abs(dxv) > 0) & (np.abs(dyv) > 0)
    d = np.where(inCorner, R - rr, np.minimum.reduce([xx, S - xx, yy, S - yy])) / SS   # in texels
    # outward direction: in a corner, from its centre; on a side, that side's
    side = np.argmin(np.stack([S - yy, yy, xx, S - xx]), axis=0)   # 0 bottom, 1 top, 2 left, 3 right
    nx = np.where(inCorner, dxv / np.maximum(rr, 1e-6), np.choose(side, [0.0, 0.0, -1.0, 1.0]))
    ny = np.where(inCorner, -dyv / np.maximum(rr, 1e-6), np.choose(side, [-1.0, 1.0, 0.0, 0.0]))
    w = {"top": np.clip(ny, 0, 1) ** 2, "bottom": np.clip(-ny, 0, 1) ** 2,
         "left": np.clip(-nx, 0, 1) ** 2, "right": np.clip(nx, 0, 1) ** 2}
    b0 = CLEAR + SHADOW
    t = (d - b0) / BAND
    col = sum(side_colour(k, t) * w[k][..., None] for k in w)
    # the metal's fine streaks along its length (like the ring's): a soft grain by distance along the band
    along = np.where(inCorner, np.arctan2(dyv, dxv) * R, xx + yy) / SS
    rng = np.random.default_rng(11)
    streak = np.interp(along * 1.7 + (d * 0.35), np.arange(-400, 400), rng.normal(0, 1, 800))
    col = col * (1 + 0.07 * streak)[..., None]
    rgba = np.zeros((S, S, 4))
    inBand = (d >= b0) & (d < b0 + BAND)
    rgba[..., :3] = col
    rgba[inBand, 3] = 255
    # the shadows, smooth, on both sides
    sa = np.array([0] + SHADOW_A + [255], dtype=float)
    k_out = np.clip(d - CLEAR, 0, SHADOW)
    k_in = np.clip(b0 + BAND + SHADOW - d, 0, SHADOW)
    outer = (d >= CLEAR) & (d < b0)
    inner = (d >= b0 + BAND) & (d < b0 + BAND + SHADOW)
    rgba[outer, 3] = np.interp(k_out[outer], np.arange(len(sa)), sa)
    rgba[inner, 3] = np.interp(k_in[inner], np.arange(len(sa)), sa)
    rgba[outer | inner, :3] = 0
    # scaled down (premultiplied, so the shadows don't pick up the band's colour at the edges)
    pre = rgba.copy(); pre[..., :3] *= pre[..., 3:] / 255
    small = pre.reshape(SIZE, SS, SIZE, SS, 4).mean((1, 3))
    a = small[..., 3:]
    small[..., :3] = np.where(a > 0, small[..., :3] / np.maximum(a, 1e-6) * 255, 0)
    return Image.fromarray(small.clip(0, 255).astype(np.uint8), "RGBA")


if __name__ == "__main__":
    img = draw()
    os.makedirs(OUT, exist_ok=True)
    img.save(os.path.join(OUT, "Corners.tga"))
    if "--preview" in sys.argv:
        img.save(os.path.join(sys.argv[sys.argv.index("--preview") + 1], "Corners.png"))
    print("Media/Corners.tga written")
