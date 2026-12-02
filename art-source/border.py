"""Siobi Minimap's border (drawn, not copied): a slightly thicker version of Hereabouts' bronze border
(the game's tooltip border, tinted bronze), in its tones, its corners curved like Hereabouts'.

From the outside in (UI units, 4.5 across): a thin dark outline, then one bronze band, a little
lighter toward the outside and deeper toward the inside, running straight to the map (no dark inner
edge: 0.1.10 had a thin one, and at this size it showed as a stray line along one side). Corners:
curved outside (radius 4) and inside (radius 2), like Hereabouts'; the map's square corners sit
under the border there, so there's no gap.

Drawn at 2 texels per UI unit (close to the screen's own density, so thin lines don't shimmer).

    python3 art-source/border.py [--preview DIR]

Writes Media/Border.tga: 64 x 64 (32 UI units), one framed square; the game draws it as nine pieces
(16-texel corners, the edges stretched from the middle of each side).
"""
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "Media")
SIZE, K, SS = 64, 2, 8            # texels; texels per UI unit; supersampling
EDGE = 4.5                        # the border, across (UI)
R_OUT, R_IN = 4.0, 2.0            # corner radii: outside, inside (UI)
# (at, colour) from the outside in, in UI units: colours between stops blend smoothly
STOPS = [
    (0.0, (18, 11, 5)),           # dark outline
    (0.5, (18, 11, 5)),
    (0.95, (156, 112, 62)),       # bronze (Hereabouts' tones), a little lighter toward the outside
    (2.0, (138, 96, 50)),
    (3.6, (108, 73, 36)),
    (4.5, (92, 60, 29)),          # deeper toward the inside, straight to the map
]


def rounded_depth(x, y, inset, W, R):
    """how far inside a rounded rectangle (inset from the square's edges, corner radius R) a point
    is: positive inside, negative outside"""
    lo, hi = inset + R, W - inset - R
    cx = np.clip(x, lo, hi); cy = np.clip(y, lo, hi)
    corner = (x != cx) & (y != cy)
    side = np.minimum.reduce([x - inset, W - inset - x, y - inset, W - inset - y])
    return np.where(corner, R - np.hypot(x - cx, y - cy), side)


def draw():
    S = SIZE * SS
    y, x = (np.mgrid[0:S, 0:S] + 0.5) / (SS * K)          # UI units
    W = SIZE / K
    d_out = rounded_depth(x, y, 0.0, W, R_OUT)              # depth in from the outside
    d_in = rounded_depth(x, y, EDGE, W, R_IN)               # inside the map's opening
    border = (d_out >= 0) & (d_in < 0)
    at = np.array([p for p, _ in STOPS]); cols = np.array([c for _, c in STOPS], float)
    dd = np.clip(d_out, 0, EDGE)
    rgba = np.zeros((S, S, 4))
    rgba[..., :3] = np.stack([np.interp(dd, at, cols[:, k]) for k in range(3)], -1)
    rgba[..., 3] = border * 255.0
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
