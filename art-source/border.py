"""Siobi Minimap's border (drawn, not copied): the style of Hereabouts' list border (the game's
tooltip border, tinted bronze), a little thicker, drawn at 2 texels per UI unit so it stays sharp at
its size instead of stretching a 16-pixel border.

From the outside in (UI units): a dark outline, a bright bronze line, a dark bronze band, a thin
lighter bevel, a dark inner edge; 7 across, its outside corners rounded (3), its inside square, so
the map fills it with no gaps.

    python3 art-source/border.py [--preview DIR]

Writes Media/Border.tga: 64 x 64, one framed square; the game draws it as nine pieces (16-texel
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
# (to, colour, alpha) from the outside in, in UI units
BANDS = [
    (1.0, (38, 24, 11), 235),     # dark outline
    (2.5, (214, 172, 112), 255),  # bright bronze line
    (5.0, (92, 64, 34), 255),     # dark bronze band
    (6.0, (150, 112, 68), 255),   # lighter bevel
    (7.0, (24, 15, 7), 255),      # dark inner edge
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
    lo = 0.0
    for hi, col, a in BANDS:
        m = (d >= lo) & (d < hi)
        rgba[m, :3] = col; rgba[m, 3] = a
        lo = hi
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
