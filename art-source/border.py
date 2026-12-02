"""Siobi Minimap's border (drawn, not copied): a thicker version of Hereabouts' bronze border (the
game's tooltip border, tinted bronze), drawn at 4 texels per UI unit so it stays smooth at its size
instead of stretching a 16-pixel border.

From the outside in (UI units, 4.5 across): a thin dark outline, one bronze band (lit a little
brighter toward the outside, deeper toward the inside, like Hereabouts' bronze), a thin dark inner
edge. No inner light line (0.1.7 had one; it read as a picture frame). 0.1.8's band was 12 across
and lighter; 0.1.9's 9; this is half that, in Hereabouts' darker bronze tones. Its outside corners are
rounded (1.5); its inside is square, so the map fills it with no gaps.

    python3 art-source/border.py [--preview DIR]

Writes Media/Border.tga: 64 x 64, one framed square; the game draws it as nine pieces (32-texel
corners, the edges stretched from the middle of each side).
"""
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "Media")
SIZE, K, SS = 64, 4, 8            # texels; texels per UI unit; supersampling
RADIUS = 1.5                      # outside corner radius (UI)
# (at, colour) from the outside in, in UI units: colours between stops blend smoothly
STOPS = [
    (0.0, (18, 11, 5)),           # dark outline
    (0.4, (18, 11, 5)),
    (0.65, (156, 112, 62)),       # bronze (Hereabouts' tones), a little lighter toward the outside
    (1.75, (138, 96, 50)),
    (3.25, (108, 73, 36)),
    (3.9, (90, 59, 28)),          # deeper toward the inside
    (4.15, (28, 18, 8)),          # dark inner edge
    (4.5, (28, 18, 8)),
]
EDGE = 4.5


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
    rgba[..., 3] = np.clip(d / 0.3, 0, 1) * 255 * (d < EDGE)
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
