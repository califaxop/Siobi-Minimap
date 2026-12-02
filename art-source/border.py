"""Siobi Minimap's border (drawn, not copied): Hereabouts' list border (the game's tooltip border,
tinted bronze) at twice its thickness, in its colours (measured from it in game), drawn at 2 texels
per UI unit with soft steps between its lines, so it stays smooth at that size instead of stretching
a 16-pixel border.

From the outside in (UI units, 12 across): a dark outline, a medium bronze line, a dark bronze band,
a soft light line, a mid bronze line, a dark inner edge. Its outside corners are rounded (3); its
inside is square, so the map fills it with no gaps.

    python3 art-source/border.py [--preview DIR]

Writes Media/Border.tga: 64 x 64, one framed square; the game draws it as nine pieces (28-texel
corners, the edges stretched from the middle of each side).
"""
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "Media")
SIZE, K, SS = 64, 2, 8            # texels; texels per UI unit; supersampling
RADIUS = 3.0                      # outside corner radius (UI)
SOFT = 0.35                       # each step between lines blends over this much (UI)
# (to, colour) from the outside in, in UI units: Hereabouts' border, each of its lines twice as wide
BANDS = [
    (1.6, (15, 8, 3)),            # dark outline
    (3.3, (142, 98, 52)),         # medium bronze
    (5.0, (93, 60, 29)),          # dark bronze band...
    (6.7, (80, 51, 23)),          # ...darkening
    (8.4, (180, 137, 80)),        # the soft light line
    (10.1, (112, 85, 49)),        # mid bronze
    (12.0, (35, 23, 11)),         # dark inner edge
]


def draw():
    S = SIZE * SS
    y, x = (np.mgrid[0:S, 0:S] + 0.5) / (SS * K)          # UI units
    W = SIZE / K
    R = RADIUS
    cx = np.clip(x, R, W - R); cy = np.clip(y, R, W - R)
    corner = (np.abs(x - cx) > 0) & (np.abs(y - cy) > 0)
    # depth in from the outside: round at the outside corners, square inside
    side = np.minimum.reduce([x, W - x, y, W - y])
    d = np.where(corner, R - np.hypot(x - cx, y - cy), side)
    rgba = np.zeros((S, S, 4))
    # colour across: each line's colour, blended into the next over SOFT at their boundary
    col = np.zeros((S, S, 3)); col[:] = BANDS[0][1]
    for (hi, _), (_, nxt) in zip(BANDS[:-1], BANDS[1:]):
        t = np.clip((d - (hi - SOFT / 2)) / SOFT, 0, 1)[..., None]
        col = col * (1 - t) + np.array(nxt, float) * t
    rgba[..., :3] = col
    # opaque within the border (soft at its outside edge), clear inside it
    rgba[..., 3] = np.clip(d / 0.6, 0, 1) * 255 * (d < BANDS[-1][0])
    pre = rgba.copy(); pre[..., :3] *= pre[..., 3:] / 255
    small = pre.reshape(SIZE, SS, SIZE, SS, 4).mean((1, 3))
    al = small[..., 3:]
    small[..., :3] = np.where(al > 0, small[..., :3] / np.maximum(al, 1e-6) * 255, 0)
    return Image.fromarray(small.clip(0, 255).astype(np.uint8), "RGBA")


if __name__ == "__main__":
    img = draw()
    os.makedirs(OUT, exist_ok=True)
    img.save(os.path.join(OUT, "Border.tga"))
    if "--preview" in sys.argv:
        img.save(os.path.join(sys.argv[sys.argv.index("--preview") + 1], "Border.png"))
    print("Media/Border.tga written")
