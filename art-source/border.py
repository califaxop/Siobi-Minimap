"""Siobi Minimap's border (drawn, not copied): a thicker version of Hereabouts' bronze border (the
game's tooltip border, tinted bronze), drawn at 2 texels per UI unit so it stays smooth at its size
instead of stretching a 16-pixel border.

From the outside in (UI units, 12 across): a thin dark outline, one bronze band (lit a little
brighter toward the outside, deeper toward the inside, like Hereabouts' bronze), a thin dark inner
edge. No inner light line (0.1.7 had one; it read as a picture frame). Its outside corners are
rounded (3); its inside is square, so the map fills it with no gaps.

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
# (at, colour) from the outside in, in UI units: colours between stops blend smoothly
STOPS = [
    (0.0, (20, 12, 5)),           # dark outline
    (1.0, (20, 12, 5)),
    (1.6, (204, 154, 88)),        # bronze, brightest toward the outside
    (4.5, (182, 134, 74)),
    (8.5, (146, 102, 52)),
    (10.6, (122, 84, 40)),        # deeper toward the inside
    (11.2, (30, 19, 9)),          # dark inner edge
    (12.0, (30, 19, 9)),
]
EDGE = 12.0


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
    # colour across: a smooth blend between the stops
    at = np.array([p for p, _ in STOPS]); cols = np.array([c for _, c in STOPS], float)
    dd = np.clip(d, 0, EDGE)
    rgba[..., :3] = np.stack([np.interp(dd, at, cols[:, k]) for k in range(3)], -1)
    # opaque within the border (soft at its outside edge), clear inside it
    rgba[..., 3] = np.clip(d / 0.6, 0, 1) * 255 * (d < EDGE)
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
