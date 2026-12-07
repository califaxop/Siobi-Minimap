"""Overview pictures for review (never published): hillshade from Forever's terrain heights, cell
classes, the computed network and, optionally, routes. Derived from heights only, no map art."""
import json, sys, math
import numpy as np
from PIL import Image, ImageDraw

COL = {0: (40, 40, 44), 1: None, 2: (214, 170, 90), 3: (70, 120, 200), 4: (170, 110, 190), 5: (120, 80, 60),
       6: (200, 60, 60), 7: (20, 20, 20), 8: (30, 50, 120), 9: (200, 130, 150), 10: (235, 225, 120), 11: (240, 200, 90)}


def base(npz, scale=2):
    d = np.load(npz)
    V, cls = d["V"], d["cls"]
    nr, nc = cls.shape
    H = V[:nr * 2:2, :nc * 2:2]
    H = np.nan_to_num(H, nan=np.nanmin(V))
    gy, gx = np.gradient(H)
    shade = np.clip(0.55 + (gx - gy) * 0.08, 0, 1)
    img = np.zeros((nr, nc, 3), dtype=np.uint8)
    g = (shade * 200 + 30).astype(np.uint8)
    for k in range(3):
        img[:, :, k] = g
    c = cls % 16
    for k, col in COL.items():
        if col:
            m = c == k
            img[m] = (img[m] * 0.35 + np.array(col) * 0.65).astype(np.uint8)
    im = Image.fromarray(img).resize((nc * scale, nr * scale), Image.NEAREST)
    return im, d


def to_px(side, x, y, scale):
    return ((side["Y0"] - y) / side["cell"] * scale, (side["X0"] - x) / side["cell"] * scale)


if __name__ == "__main__":
    side = json.load(open(sys.argv[1])); im, d = base(sys.argv[2]); im.save(sys.argv[3])


def load_ground_lua(path):
    """Nodes and edges from Data/Ground_<ID>.lua (parsed text; the validator uses the Lua itself)."""
    import re
    txt = open(path).read()
    nodes = {}
    for m in re.finditer(r'\{n=(\d+),x=([-\d.]+),y=([-\d.]+),kind="(\w+)"(?:,id="([^"]*)",name="([^"]*)")?', txt):
        nodes[int(m.group(1))] = dict(x=float(m.group(2)), y=float(m.group(3)), kind=m.group(4), id=m.group(5), name=m.group(6))
    edges = []
    for m in re.finditer(r'\{(\d+),(\d+),([\d.]+),\{([-\d,]*)\}\}', txt):
        v = [int(t) for t in m.group(4).split(",") if t]
        edges.append(dict(a=int(m.group(1)), b=int(m.group(2)), len=float(m.group(3)), pts=list(zip(v[0::2], v[1::2]))))
    return nodes, edges


def network_picture(side_path, npz, ground_lua, out, scale=2, labels=True):
    side = json.load(open(side_path))
    im, d = base(npz, scale)
    dr = ImageDraw.Draw(im)
    zone = d["zone"]
    # zone borders
    zb = (zone[:, 1:] != zone[:, :-1])
    for r, c in zip(*np.where(zb)):
        dr.point((c * scale + scale, r * scale), fill=(255, 255, 255))
    nodes, edges = load_ground_lua(ground_lua)
    for e in edges:
        p = [to_px(side, x, y, scale) for x, y in e["pts"]]
        dr.line(p, fill=(255, 215, 120), width=2)
    for n in nodes.values():
        if n["id"]:
            x, y = to_px(side, n["x"], n["y"], scale)
            col = {"flightmaster": (90, 255, 90), "zonecrossing": (255, 255, 255), "settlement": (255, 120, 255)}.get(n["kind"], (255, 255, 0))
            dr.ellipse((x - 4, y - 4, x + 4, y + 4), fill=col, outline=(0, 0, 0))
            if labels:
                dr.text((x + 5, y - 6), n["name"], fill=(255, 255, 255), stroke_width=2, stroke_fill=(0, 0, 0))
    im.save(out)
