"""Siobi Minimap's etched marks (drawn, not copied).

Forever's ring has six small notches cut into its band, each a different shape (unrolled flat and
looked at closely, outside up):

  1 (35 deg)    a crack slanting across the band, a small chip at its outside end
  2 (153.5)     a raised chip: a light peak lifting out of the band, a hollow beside it
  3 (183)       a deep dent at the outside edge, split on across the band, a branch, scratches
  4 (232.5)     a small nick at the band's middle
  5 (289)       a V cut into the band, a short tick below its point
  6 (328)       a light sliver standing in the band, split down its middle

Cut out of the round ring live (0.1.0) they never lined up with a straight edge; one drawn notch
for all six (0.1.1) looked repetitive. So each is drawn here after its own original, straight, and
laid over the square's own band (the live slice of Forever's ring) in game. Only the cut is drawn:
dark strokes for the cut, light strokes for its lit flanks, transparent elsewhere. The band under it
is Forever's.

    python3 art-source/marks.py [--preview DIR]

Writes Media/Marks.tga: 256 x 32, six 32 x 32 tiles (16 UI units each at 2 texels per unit), in
the order above, drawn for the top edge (outside up); the game turns them for the other edges.
"""
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "Media")
T = 32                         # a tile, texels
W = 256                        # the file's width (6 tiles, room for 8)
SS = 4                         # drawn at 4x, then scaled down
O, I = 7.5, 24.5               # the band's outside and inside edges in a tile (17 texels)
LINE = 16.5                    # the band's highlight line

DARK = (40, 21, 9)             # a cut's floor: the ring's darkest bronze (docs §2)
LIGHT = (232, 186, 122)        # a lit flank: the ring's highlight line


class Tile:
    def __init__(self):
        S = T * SS
        self.y, self.x = (np.mgrid[0:S, 0:S] + 0.5) / SS
        self.rgba = np.zeros((S, S, 4))

    def paint(self, mask, colour, alpha):
        a = mask.astype(float) * alpha if mask.dtype == bool else mask * alpha
        cur = self.rgba[..., 3] / 255
        new = a / 255
        out = new + cur * (1 - new)
        for k in range(3):
            self.rgba[..., k] = np.where(out > 0, (colour[k] * new + self.rgba[..., k] * cur * (1 - new)) / np.maximum(out, 1e-6), 0)
        self.rgba[..., 3] = out * 255

    def line(self, x0, y0, x1, y1, width):
        """a stroke from (x0, y0) to (x1, y1), soft at its sides"""
        px, py = self.x - x0, self.y - y0
        dx, dy = x1 - x0, y1 - y0
        t = np.clip((px * dx + py * dy) / (dx * dx + dy * dy), 0, 1)
        d = np.hypot(px - t * dx, py - t * dy)
        return np.clip(width / 2 + 0.5 - d, 0, 1)

    def tri(self, a, b, c):
        def side(p, q):
            return (q[0] - p[0]) * (self.y - p[1]) - (q[1] - p[1]) * (self.x - p[0])
        s1, s2, s3 = side(a, b), side(b, c), side(c, a)
        return ((s1 >= 0) & (s2 >= 0) & (s3 >= 0)) | ((s1 <= 0) & (s2 <= 0) & (s3 <= 0))

    def image(self):
        pre = self.rgba.copy(); pre[..., :3] *= pre[..., 3:] / 255
        small = pre.reshape(T, SS, T, SS, 4).mean((1, 3))
        a = small[..., 3:]
        small[..., :3] = np.where(a > 0, small[..., :3] / np.maximum(a, 1e-6) * 255, 0)
        return small


def crack():          # 1: slanting across, a chip at its outside end
    t = Tile()
    t.paint(t.line(19.0, O + 1.5, 15.0, I - 1, 2.0), DARK, 230)
    t.paint(t.line(20.5, O + 2.5, 16.6, I - 1.5, 1.0), LIGHT, 150)
    t.paint(t.tri((16.5, O + 0.5), (22.5, O + 0.5), (19.0, O + 5.0)), DARK, 205)
    t.paint(t.line(7.0, LINE + 1.2, 16.0, LINE + 1.2, 1.3), DARK, 140)   # the line steps at the crack   # the line breaks at the crack
    return t


def chip():           # 2: a light peak lifting out of the band, a hollow beside it
    t = Tile()
    t.paint(t.tri((17.5, O + 2.0), (12.0, LINE + 3.0), (21.5, LINE + 3.0)), LIGHT, 215)
    t.paint(t.line(17.5, O + 2.0, 21.5, LINE + 3.0, 1.4), DARK, 210)
    t.paint(t.line(17.5, O + 2.0, 12.0, LINE + 3.0, 0.8), LIGHT, 160)
    for k in range(12):                                                      # the hollow, a soft arc
        x = 3.0 + k * 0.85
        y = LINE + 2.5 + 2.4 * np.sin(np.pi * k / 11)
        t.paint(t.line(x, y, x + 1.0, y, 1.8), DARK, 140)
    return t


def split():          # 3: a deep dent at the band's outside edge, split on across the band
    t = Tile()
    # the dent: a wide wedge driven in from the outside edge, two faces (shaded left, lit right)
    t.paint(t.tri((10.0, O), (23.0, O), (16.0, LINE + 2.5)), DARK, 235)
    t.paint(t.tri((16.6, O + 1.0), (22.0, O), (16.6, LINE + 1.5)), (150, 108, 62), 215)  # the lit face
    t.paint(t.line(16.0, O + 1.0, 16.0, LINE + 2.5, 1.0), DARK, 230)                      # its crease
    t.paint(t.line(23.0, O, 16.6, LINE + 2.5, 1.0), LIGHT, 170)                           # the lit lip
    t.paint(t.line(10.0, O, 16.0, LINE + 2.5, 0.9), DARK, 200)                            # the shaded lip
    # chips knocked off the lip
    t.paint(t.tri((7.5, O), (10.5, O), (9.0, O + 1.8)), DARK, 170)
    t.paint(t.tri((23.0, O), (25.5, O), (24.0, O + 1.4)), DARK, 150)
    t.paint(t.line(8.0, O + 2.2, 9.5, O + 2.2, 0.7), LIGHT, 120)
    # the split on from its point to the inside edge, a branch off it, scratches
    t.paint(t.line(16.0, LINE + 2.0, 16.6, I - 0.6, 1.5), DARK, 230)
    t.paint(t.line(17.4, LINE + 3.0, 17.9, I - 1.2, 0.8), LIGHT, 130)
    t.paint(t.line(16.1, LINE + 4.0, 11.0, I - 0.5, 1.2), DARK, 200)
    t.paint(t.line(17.0, LINE + 5.0, 24.0, LINE + 5.5, 1.0), DARK, 140)
    t.paint(t.line(5.0, LINE + 6.0, 9.5, LINE + 5.2, 0.8), DARK, 110)
    # the highlight line steps down beside the dent
    t.paint(t.line(4.0, LINE + 1.1, 11.5, LINE + 1.1, 1.0), DARK, 120)
    return t


def nick():           # 4: a small nick at the band's middle
    t = Tile()
    t.paint(t.tri((13.8, LINE - 1.5), (19.2, LINE - 1.5), (16.5, LINE + 3.5)), DARK, 225)
    t.paint(t.line(19.6, LINE - 1.3, 17.1, LINE + 3.5, 0.9), LIGHT, 140)
    return t


def vcut():           # 5: a V cut into the band, a short tick below its point
    t = Tile()
    t.paint(t.tri((11.5, LINE - 4.0), (20.5, LINE - 4.0), (16.0, LINE + 5.0)), DARK, 230)
    t.paint(t.line(21.0, LINE - 3.8, 16.6, LINE + 5.0, 1.1), LIGHT, 160)
    t.paint(t.line(16.0, LINE + 4.5, 15.6, I - 0.8, 1.2), DARK, 185)
    return t


def sliver():         # 6: a light sliver standing in the band, split down its middle
    t = Tile()
    t.paint(t.tri((16.5, O + 2.5), (13.2, I - 1.0), (19.8, I - 1.0)), LIGHT, 200)
    t.paint(t.line(16.5, O + 3.5, 16.3, I - 0.8, 1.3), DARK, 225)
    t.paint(t.line(12.5, I - 0.8, 20.5, I - 0.8, 1.0), DARK, 120)
    return t


MARKS = [crack, chip, split, nick, vcut, sliver]


def draw():
    sheet = np.zeros((T, W, 4))
    for i, fn in enumerate(MARKS):
        sheet[:, i * T:(i + 1) * T] = fn().image()
    return Image.fromarray(sheet.clip(0, 255).astype(np.uint8), "RGBA")


if __name__ == "__main__":
    img = draw()
    os.makedirs(OUT, exist_ok=True)
    img.save(os.path.join(OUT, "Marks.tga"))
    if "--preview" in sys.argv:
        img.save(os.path.join(sys.argv[sys.argv.index("--preview") + 1], "Marks.png"))
    print("Media/Marks.tga written")
