"""Forever client terrain (ADT) reader for Siobi Navigation's offline ground pipeline.

Reads only what the ground network needs: heights (MCVT), area IDs and holes (MCNK header),
water (MH2O) from the root tile, and structure placements (MODF, with bounding boxes) from the
obj0 tile. Files come from wago.tools' CASC mirror of the wowf branch (fileDataIDs from the WDT's
MAID chunk). Nothing here is bundled with the addon; only derived data is.
"""
import os, struct, urllib.request

TILE = 1600.0 / 3.0          # yards per tile (533.333)
CHUNK = TILE / 16.0          # yards per chunk (33.333)
UNIT = CHUNK / 8.0           # yards between outer height vertices (4.1667)
ORIGIN = 32 * TILE           # 17066.666

CACHE = os.environ.get("SIOBI_TERRAIN_CACHE", "/home/user/data/nav/terrain/cache")
URL = "https://wago.tools/api/casc/{}?download&branch=wowf"


def fetch(fdid):
    os.makedirs(CACHE, exist_ok=True)
    path = os.path.join(CACHE, "%d.bin" % fdid)
    if not os.path.exists(path):
        req = urllib.request.Request(URL.format(fdid), headers={"User-Agent": "curl/8"})
        with urllib.request.urlopen(req, timeout=120) as r:
            data = r.read()
        with open(path + ".part", "wb") as f:
            f.write(data)
        os.replace(path + ".part", path)
    with open(path, "rb") as f:
        return f.read()


def chunks(data, start=0, end=None):
    """Yield (tag, offset_of_body, size) for the chunks in data[start:end]."""
    i, end = start, len(data) if end is None else end
    while i + 8 <= end:
        tag = data[i:i + 4][::-1].decode("latin1")
        size = struct.unpack_from("<I", data, i + 4)[0]
        yield tag, i + 8, size
        i += 8 + size


def maid(wdt):
    """{(tx, ty): (root, obj0, obj1, tex0, lod, mapTex, mapTexN, minimapTex)} from a WDT."""
    out = {}
    for tag, off, size in chunks(wdt):
        if tag == "MAID":
            for idx in range(size // 32):
                ids = struct.unpack_from("<8I", wdt, off + idx * 32)
                if ids[0]:
                    out[(idx % 64, idx // 64)] = ids
    return out


def tile_of(wx, wy):
    """The tile (tx, ty) holding world point (x north, y west)."""
    return int((ORIGIN - wy) // TILE), int((ORIGIN - wx) // TILE)


class Chunk:
    __slots__ = ("ix", "iy", "flags", "area", "holes", "hires", "x", "y", "z", "heights", "water")


def read_root(data):
    """The 256 chunks of a root ADT: header fields, 145 heights, and water (filled from MH2O)."""
    out = []
    mh2o = None
    for tag, off, size in chunks(data):
        if tag == "MH2O":
            mh2o = (off, size)
        elif tag == "MCNK":
            c = Chunk()
            flags, ix, iy = struct.unpack_from("<3I", data, off)
            c.flags, c.ix, c.iy = flags, ix, iy
            c.area = struct.unpack_from("<I", data, off + 0x34)[0]
            if flags & 0x10000:
                c.hires = struct.unpack_from("<Q", data, off + 0x14)[0]
                c.holes = None
            else:
                c.hires = None
                c.holes = struct.unpack_from("<H", data, off + 0x3C)[0]
            px, py, pz = struct.unpack_from("<3f", data, off + 0x68)
            c.x, c.y, c.z = px, py, pz
            c.heights = None
            c.water = None
            for stag, soff, ssize in chunks(data, off + 128, off + size):
                if stag == "MCVT":
                    c.heights = struct.unpack_from("<145f", data, soff)
            out.append(c)
    if mh2o:
        read_mh2o(data, mh2o[0], out)
    return out


def read_mh2o(data, base, chunk_list):
    """Water per chunk: a list of (liquid_type, 9x9 vertex levels or None, 8x8 exists mask) layers."""
    for n, c in enumerate(chunk_list):
        ofs_inst, layers, ofs_attr = struct.unpack_from("<3I", data, base + n * 12)
        if not layers or not ofs_inst:
            continue
        c.water = []
        for k in range(layers):
            p = base + ofs_inst + k * 24
            ltype, lvf, minh, maxh, xo, yo, w, h, ofs_exist, ofs_vert = struct.unpack_from("<HHffBBBBII", data, p)
            mask = [[False] * 8 for _ in range(8)]
            if ofs_exist:
                nbits = w * h
                raw = data[base + ofs_exist: base + ofs_exist + (nbits + 7) // 8]
                for b in range(nbits):
                    if raw[b // 8] >> (b % 8) & 1:
                        mask[yo + b // w][xo + b % w] = True
            else:
                for yy in range(yo, yo + h):
                    for xx in range(xo, xo + w):
                        mask[yy][xx] = True
            levels = None
            if ofs_vert and lvf in (0, 1, 3):   # these vertex formats start with a height per vertex
                cnt = (w + 1) * (h + 1)
                hs = struct.unpack_from("<%df" % cnt, data, base + ofs_vert)
                levels = {}
                for vy in range(h + 1):
                    for vx in range(w + 1):
                        levels[(yo + vy, xo + vx)] = hs[vy * (w + 1) + vx]
            c.water.append((ltype, lvf, minh, maxh, levels, mask))


def read_obj0(data):
    """Structure placements: list of (fileDataID or nameId, flags, world box (x0, x1, y0, y1, z0, z1))."""
    out = []
    for tag, off, size in chunks(data):
        if tag == "MODF":
            for k in range(size // 64):
                p = off + k * 64
                name, uid = struct.unpack_from("<2I", data, p)
                lo = struct.unpack_from("<3f", data, p + 32)
                hi = struct.unpack_from("<3f", data, p + 44)
                flags = struct.unpack_from("<H", data, p + 56)[0]
                # placement space -> world: x = ORIGIN - z, y = ORIGIN - x, z = y
                x0, x1 = ORIGIN - hi[2], ORIGIN - lo[2]
                y0, y1 = ORIGIN - hi[0], ORIGIN - lo[0]
                out.append((name, uid, flags, (x0, x1, y0, y1, lo[1], hi[1])))
    return out


def _alpha(data, off, flags, big=True):
    """One layer's 64x64 alpha map (0..1) from MCAL at off."""
    import numpy as np
    if flags & 0x200:                       # compressed: runs of fill or copy
        out, i = bytearray(), off
        while len(out) < 4096:
            b = data[i]; i += 1
            n = b & 0x7F
            if b & 0x80:
                out += bytes([data[i]]) * n; i += 1
            else:
                out += data[i:i + n]; i += n
        a = np.frombuffer(bytes(out[:4096]), dtype=np.uint8)
    elif big:
        a = np.frombuffer(data[off:off + 4096], dtype=np.uint8)
    else:
        raw = np.frombuffer(data[off:off + 2048], dtype=np.uint8)
        a = np.empty(4096, dtype=np.uint8)
        a[0::2] = (raw & 0x0F) * 17
        a[1::2] = (raw >> 4) * 17
    return a.reshape(64, 64).astype(np.float32) / 255.0


def read_tex0(data, big=True):
    """Texture layers of the 256 chunks of a tex0 tile: list (chunk order) of [(fileDataID, weight 64x64)].
    A layer's weight is how much of it shows: its alpha times what the layers above leave visible."""
    import numpy as np
    mdid = []
    chunks_out = []
    for tag, off, size in chunks(data):
        if tag == "MDID":
            mdid = list(struct.unpack_from("<%dI" % (size // 4), data, off))
        elif tag == "MCNK":
            layers, mcal = [], None
            for t2, o2, s2 in chunks(data, off, off + size):
                if t2 == "MCLY":
                    layers = [struct.unpack_from("<4I", data, o2 + 16 * k) for k in range(s2 // 16)]
                elif t2 == "MCAL":
                    mcal = o2
            alphas = []
            for k, (tex, flags, aoff, _) in enumerate(layers):
                if k == 0 or not (flags & 0x100) or mcal is None:
                    alphas.append(np.ones((64, 64), np.float32) if k == 0 else np.zeros((64, 64), np.float32))
                else:
                    alphas.append(_alpha(data, mcal + aoff, flags, big))
            out, above = [], np.ones((64, 64), np.float32)
            for k in range(len(layers) - 1, -1, -1):
                w = alphas[k] * above
                above = above * (1 - alphas[k])
                fid = mdid[layers[k][0]] if layers[k][0] < len(mdid) else 0
                out.append((fid, w))
            chunks_out.append(out)
    return chunks_out
