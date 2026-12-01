"""Siobi Minimap's etched mark (drawn, not copied).

Forever's ring has six small notches cut into its band. The first build cut them out of the round
ring live and turned them to lie along the square's edges, but a cut of a curved band never lines
up with a straight one: in game they looked jagged and pixelated. So the notch itself is drawn here,
straight, and laid over the square's own band (the live slice of Forever's ring) in game: a V cut at
the band's outside edge running into a thin slit across it, carved dark, with a light edge on one
flank, the way the ring's own notches catch the light. Only the cut is drawn; the band under it is
Forever's.

    python3 art-source/marks.py [--preview DIR]

Writes Media/Mark.tga: 32 x 32 texels (16 UI units at 2 texels per unit), drawn for the top edge
(the frame's outside is up); the game turns it for the other edges with texture coordinates.
"""
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "Media")
SIZE = 32
BAND = 17                      # the band across (texels), centred in the tile
SS = 4                         # drawn at 4x, then scaled down

DARK = (46, 24, 10)            # the cut's floor: the ring's darkest bronze (docs §2)
LIGHT = (226, 180, 118)        # its lit flank: the ring's highlight line


def draw():
    S = SIZE * SS
    yy, xx = (np.mgrid[0:S, 0:S] + 0.5) / SS          # texels; y down, outside is up
    cx = SIZE / 2
    top = (SIZE - BAND) / 2                           # the band's outside edge
    bottom = top + BAND
    # the V: 7 texels wide at the band's outside edge, coming to a point 8 texels in
    vw, vd = 3.5, 8.0
    depth = yy - top
    half = vw * np.clip(1 - depth / vd, 0, 1)
    inV = (depth >= 0) & (depth <= vd) & (np.abs(xx - cx) <= half)
    # the slit: on from the V's point to the band's inside edge, a texel and a bit wide
    inSlit = (yy >= top + vd - 1) & (yy <= bottom - 1.5) & (np.abs(xx - cx) <= 0.65)
    cut = inV | inSlit
    # the lit flank: just right of the cut, a texel wide (the light comes from above, as on the ring)
    edgeV = (depth >= 0) & (depth <= vd) & (xx - cx > half) & (xx - cx <= half + 1.0)
    edgeS = (yy >= top + vd) & (yy <= bottom - 2) & (xx - cx > 0.65) & (xx - cx <= 1.5)
    lit = (edgeV | edgeS) & ~cut
    # the shade: just left of the cut, softer
    shade = ((depth >= 0) & (depth <= vd) & (cx - xx > half) & (cx - xx <= half + 1.0)) & ~cut

    rgba = np.zeros((S, S, 4))
    rgba[cut, :3] = DARK
    rgba[cut, 3] = 235
    rgba[lit, :3] = LIGHT
    rgba[lit, 3] = 170
    rgba[shade, :3] = DARK
    rgba[shade, 3] = 90
    pre = rgba.copy(); pre[..., :3] *= pre[..., 3:] / 255
    small = pre.reshape(SIZE, SS, SIZE, SS, 4).mean((1, 3))
    a = small[..., 3:]
    small[..., :3] = np.where(a > 0, small[..., :3] / np.maximum(a, 1e-6) * 255, 0)
    return Image.fromarray(small.clip(0, 255).astype(np.uint8), "RGBA")


if __name__ == "__main__":
    img = draw()
    os.makedirs(OUT, exist_ok=True)
    img.save(os.path.join(OUT, "Mark.tga"))
    if "--preview" in sys.argv:
        img.save(os.path.join(sys.argv[sys.argv.index("--preview") + 1], "Mark.png"))
    print("Media/Mark.tga written")
