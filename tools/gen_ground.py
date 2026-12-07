"""Siobi Navigation: computed ground network for one validation region (docs/NAVIGATION_VALIDATION.md).

Usage: python3 tools/gen_ground.py tools/validation/regions/EWD.json <csv dir> Data/

Refuses regions that aren't in tools/validation/approved.json (the gate). From Forever's own terrain
(root and obj0 ADTs of the region's tiles) it builds:

- a walkability grid of 8.33 yd cells, one byte each: class (walk, steep, swim, large structure,
  blocked by slope / structure / terrain opening / sea or lava, outside the region) + zone;
- anchors: named places, flight masters, sub-zones (AreaTable, at a walkable cell near their middle)
  and zone-border crossings (walkable on both sides);
- least-cost paths between neighbouring anchors on the grid, merged into one network, split at
  junctions and every ~150 yd, simplified without crossing a blocked cell.

Written: Data/Ground_<ID>.lua (the grid, run-length encoded, plus nodes and edge polylines) and a
JSON side file for the validator. Warnings are NOT stored: the addon's Lua derives them from the
grid (GroundRouting.lua), and the validator checks them independently against the raw terrain.

Assumptions (stated in the report, tuned only by traversal results): slope limit 50 deg, steep
from 40 deg, swimming where water is deeper than 1 yd, structures larger than 250 yd treated as
"large structure areas" (cities, big caves) rather than blocked footprints.
"""
import csv, json, math, os, sys
from collections import defaultdict
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra
import adt

VERSION = "gen_ground 4"
U = adt.UNIT
CELL = 2 * U
SLOPE_BLOCK, SLOPE_STEEP = 50.0, 40.0
SWIM_DEPTH = 1.0
BIG_STRUCT = 250.0
K_NEIGHBOURS, MAX_LINK = 5, 1500.0
SPLIT_LEN = 150.0
SIMPLIFY = 6.0

# cell classes (byte = class + 16 * zone index)
OUT, WALK, STEEP, SWIM, BIG, B_SLOPE, B_STRUCT, B_HOLE, B_SEA, BIG_STEEP, ROAD, ROAD_STEEP = range(12)
WALKABLE = (WALK, STEEP, SWIM, BIG, BIG_STEEP, ROAD, ROAD_STEEP)
COST = {WALK: 1.0, STEEP: 1.3, SWIM: 1.7, BIG: 1.0, BIG_STEEP: 1.3, ROAD: 0.6, ROAD_STEEP: 0.8}
# roads: where the terrain is painted with a road texture (tools/validation/textures.json names the
# client's texture files; a name with "road" or "cobblestone" is a road)
ROAD_SHARE = 0.4          # a cell is road when at least this share of its ground shows a road texture
ROAD_ANCHOR_BLOCK = 20    # one road anchor per 20x20 cells (167 yd) that holds road
import re
_TEX = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "validation", "textures.json")))
ROAD_TEX = {int(k) for k, v in _TEX.items() if v and re.search(r"road|cobblestone", v, re.I)}
ALPHA = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+/"


def rows_of(d, name):
    with open(os.path.join(d, name + ".csv"), newline="") as f:
        return list(csv.DictReader(f))


class Terrain:
    def __init__(self, region):
        self.region = region
        wdt = adt.maid(open(region["wdt"], "rb").read())
        x0, x1, y0, y1 = region["bbox"]
        self.tx0, self.tx1 = int((adt.ORIGIN - y1) // adt.TILE), int((adt.ORIGIN - y0) // adt.TILE)
        self.ty0, self.ty1 = int((adt.ORIGIN - x1) // adt.TILE), int((adt.ORIGIN - x0) // adt.TILE)
        nty, ntx = self.ty1 - self.ty0 + 1, self.tx1 - self.tx0 + 1
        self.X0 = adt.ORIGIN - self.ty0 * adt.TILE        # north edge (world x)
        self.Y0 = adt.ORIGIN - self.tx0 * adt.TILE        # west edge (world y)
        nv_r, nv_c = nty * 128 + 1, ntx * 128 + 1
        self.V = np.full((nv_r, nv_c), np.nan, dtype=np.float32)      # vertex heights (4.17 yd)
        nu_r, nu_c = nty * 128, ntx * 128
        self.M = np.full((nu_r, nu_c), np.nan, dtype=np.float32)      # inner vertex heights (unit centres)
        self.road = np.zeros((nu_r, nu_c), dtype=np.float32)          # share of road texture per unit
        self.area = np.zeros((nu_r, nu_c), dtype=np.int32)            # per unit square
        self.hole = np.zeros((nu_r, nu_c), dtype=bool)
        self.wlevel = np.full((nu_r, nu_c), np.nan, dtype=np.float32)
        self.wkind = np.zeros((nu_r, nu_c), dtype=np.int8)            # 0 none, 1 water, 2 ocean, 3 magma/slime
        self.structs = {}
        self.files = []
        liquid = {}
        for r in rows_of(region["csv"], "LiquidType"):
            # by the client's own liquid names (Forever's PBR liquids all share one sound bank)
            nm = r["Name"].lower()
            liquid[int(r["ID"])] = 2 if "ocean" in nm else (3 if ("magma" in nm or "lava" in nm or "slime" in nm) else 1)
        for ty in range(self.ty0, self.ty1 + 1):
            for tx in range(self.tx0, self.tx1 + 1):
                ids = wdt.get((tx, ty))
                if not ids:
                    continue
                self.files.append((tx, ty, ids[0], ids[1]))
                br, bc = (ty - self.ty0) * 128, (tx - self.tx0) * 128
                for c in adt.read_root(adt.fetch(ids[0])):
                    r0, c0 = br + c.iy * 8, bc + c.ix * 8
                    if c.heights:
                        h = c.heights
                        for i in range(9):
                            self.V[r0 + i, c0:c0 + 9] = [c.z + h[i * 17 + j] for j in range(9)]
                        for i in range(8):
                            self.M[r0 + i, c0:c0 + 8] = [c.z + h[i * 17 + 9 + j] for j in range(8)]
                    self.area[r0:r0 + 8, c0:c0 + 8] = c.area
                    if c.hires is not None:
                        for i in range(8):
                            byte = (c.hires >> (8 * i)) & 0xFF
                            for j in range(8):
                                if byte >> j & 1:
                                    self.hole[r0 + i, c0 + j] = True
                    elif c.holes:
                        for b in range(16):
                            if c.holes >> b & 1:
                                i, j = (b // 4) * 2, (b % 4) * 2
                                self.hole[r0 + i:r0 + i + 2, c0 + j:c0 + j + 2] = True
                    if c.water:
                        for ltype, lvf, minh, maxh, levels, mask in c.water:
                            kind = liquid.get(ltype, 1)
                            for i in range(8):
                                for j in range(8):
                                    if mask[i][j]:
                                        cur = self.wlevel[r0 + i, c0 + j]
                                        if np.isnan(cur) or maxh > cur:
                                            self.wlevel[r0 + i, c0 + j] = maxh
                                            self.wkind[r0 + i, c0 + j] = kind
                for k, layers in enumerate(adt.read_tex0(adt.fetch(ids[3]))):
                    rw = sum((w for fid, w in layers if fid in ROAD_TEX), np.zeros((64, 64), np.float32))
                    if rw.any():
                        iy, ix = divmod(k, 16)
                        self.road[br + iy * 8:br + iy * 8 + 8, bc + ix * 8:bc + ix * 8 + 8] = rw.reshape(8, 8, 8, 8).mean(axis=(1, 3))
                for name, uid, flags, box in adt.read_obj0(adt.fetch(ids[1])):
                    self.structs[uid] = (name, box)

    # unit (r, c) <-> world
    def unit_center(self, r, c):
        return self.X0 - (r + 0.5) * U, self.Y0 - (c + 0.5) * U

    def cell_center(self, r, c):
        return self.X0 - (r + 0.5) * CELL, self.Y0 - (c + 0.5) * CELL

    def cell_of(self, x, y):
        return int((self.X0 - x) // CELL), int((self.Y0 - y) // CELL)


def zone_map(csv_dir, region):
    parent = {int(r["ID"]): int(r["ParentAreaID"]) for r in rows_of(csv_dir, "AreaTable")}
    names = {int(r["ID"]): r["AreaName_lang"] for r in rows_of(csv_dir, "AreaTable")}
    zones = [int(z) for z in region["zones"]]
    def top(a):
        seen = 0
        while parent.get(a, 0) and seen < 10:
            a = parent[a]; seen += 1
        return a
    return zones, top, names, parent


def tri_slopes(V, M):
    """Slopes (deg) of the four triangles of each unit square (N, E, S, W), from its corners and centre."""
    a, b, d, e = V[:-1, :-1], V[:-1, 1:], V[1:, :-1], V[1:, 1:]
    def tri(p, q, pp, qq):
        (r1, c1), (r2, c2) = pp, qq
        v1 = np.stack([np.full_like(M, (r1 - .5) * U), np.full_like(M, (c1 - .5) * U), p - M])
        v2 = np.stack([np.full_like(M, (r2 - .5) * U), np.full_like(M, (c2 - .5) * U), q - M])
        n = np.cross(v1, v2, axis=0)
        with np.errstate(invalid="ignore"):
            return np.degrees(np.arccos(np.abs(n[2]) / np.linalg.norm(n, axis=0)))
    return tri(a, b, (0, 0), (0, 1)), tri(b, e, (0, 1), (1, 1)), tri(e, d, (1, 1), (1, 0)), tri(d, a, (1, 0), (0, 0))


def quarter_slopes(V, M):
    """A 2.08-yd grid: each unit's quarter takes the steeper of the two triangles it overlaps."""
    N, E, S, W = tri_slopes(V, M)
    Q = np.full((2 * M.shape[0], 2 * M.shape[1]), np.nan, dtype=np.float32)
    Q[0::2, 0::2] = np.fmax(N, W); Q[0::2, 1::2] = np.fmax(N, E)
    Q[1::2, 0::2] = np.fmax(S, W); Q[1::2, 1::2] = np.fmax(S, E)
    return Q


def crossable(Q, nr, nc):
    """Cells (4x4 quarters) with a walkable way across: a connected patch of quarters at most
    SLOPE_BLOCK steep that touches two sides of the cell and is at least 4 quarters (8 yd) long."""
    from scipy import ndimage
    ok = np.nan_to_num(Q[:nr * 4, :nc * 4], nan=90.0) <= SLOPE_BLOCK
    blk = ok.reshape(nr, 4, nc, 4).transpose(0, 2, 1, 3)              # (nr, nc, 4, 4)
    st = np.zeros((3, 3, 3, 3), dtype=bool)
    st[1, 1, 1, :] = st[1, 1, :, 1] = True                             # 4-connected, inside a cell only
    lab, n = ndimage.label(blk, structure=st)
    if n == 0:
        return np.zeros((nr, nc), dtype=bool)
    size = np.bincount(lab.ravel(), minlength=n + 1)
    sides = np.zeros(n + 1, dtype=np.int8)
    for edge in (lab[:, :, 0, :], lab[:, :, 3, :], lab[:, :, :, 0], lab[:, :, :, 3]):
        hit = np.zeros(n + 1, dtype=bool)
        hit[np.unique(edge)] = True
        sides += hit
    good = (sides >= 2) & (size >= 4)
    good[0] = False
    return good[lab].any(axis=(2, 3))


def build_grid(T, zones, top):
    nr, nc = T.area.shape[0] // 2, T.area.shape[1] // 2
    V = T.V
    # quad slopes (deg) per unit square
    a, b, d, e = V[:-1, :-1], V[:-1, 1:], V[1:, :-1], V[1:, 1:]
    gx = ((b - a) + (e - d)) / (2 * U)
    gy = ((d - a) + (e - b)) / (2 * U)
    slope = np.degrees(np.arctan(np.hypot(gx, gy)))
    unit_h = (a + b + d + e) / 4
    depth = T.wlevel - unit_h
    cls = np.zeros((nr, nc), dtype=np.int16)
    zone = np.zeros((nr, nc), dtype=np.int16)
    zidx = {z: i + 1 for i, z in enumerate(zones)}
    toparea = {}
    def blk(arr):            # (nr*2, nc*2) -> (nr, nc, 4)
        return arr[:nr * 2, :nc * 2].reshape(nr, 2, nc, 2).transpose(0, 2, 1, 3).reshape(nr, nc, 4)
    S, Hh, D, W, A = blk(slope), blk(T.hole), blk(depth), blk(T.wkind), blk(T.area)
    nan = np.isnan(S).any(axis=2)
    steep_n = (S > SLOPE_BLOCK).sum(axis=2)
    any_steep = (S > SLOPE_STEEP).any(axis=2)
    holes = Hh.sum(axis=2) >= 2
    wet = np.nan_to_num(D, nan=-1) > SWIM_DEPTH
    wet_n = wet.sum(axis=2)
    sea = ((W >= 2) & wet).sum(axis=2) >= 2
    area = A[:, :, 0]
    for a_id in np.unique(area):
        toparea[int(a_id)] = top(int(a_id))
    ztop = np.vectorize(lambda v: zidx.get(toparea.get(int(v), 0), 0))(area)
    # steepness from the triangles (2-yd detail): two quarters over 40 deg, or one over 50
    Qc = np.nan_to_num(quarter_slopes(V, T.M)[:nr * 4, :nc * 4], nan=0.0).reshape(nr, 4, nc, 4)
    tri_steep = ((Qc > SLOPE_STEEP).sum(axis=(1, 3)) >= 2) | (Qc > SLOPE_BLOCK).any(axis=(1, 3))
    cls[:] = WALK
    cls[any_steep | tri_steep] = STEEP
    cls[wet_n >= 1] = SWIM          # one wet unit is enough: narrow streams are crossings too (validation, EWD-11)
    cls[steep_n >= 2] = B_SLOPE
    # the 4-yd squares smooth narrow ramps and canyon roads into cliffs: a cell the coarse rule blocks
    # stays open (as steep ground, warned) when its triangles show a walkable way across it
    rescued = (cls == B_SLOPE) & crossable(quarter_slopes(V, T.M), nr, nc)
    cls[rescued] = STEEP
    T.rescued = int(rescued.sum())
    cls[holes] = B_HOLE
    cls[sea] = B_SEA
    roadc = blk(T.road).mean(axis=2) >= ROAD_SHARE
    cls[roadc & (cls == WALK)] = ROAD
    cls[roadc & (cls == STEEP)] = ROAD_STEEP
    cls[nan] = OUT
    cls[ztop == 0] = OUT
    zone[:] = ztop
    # structures: cell centres inside the footprint, at the terrain's height
    cell_h = np.nanmean(blk(unit_h), axis=2)
    xs = T.X0 - (np.arange(nr) + 0.5) * CELL
    ys = T.Y0 - (np.arange(nc) + 0.5) * CELL
    big_boxes, small_boxes = [], []
    for uid, (name, (x0, x1, y0, y1, z0, z1)) in T.structs.items():
        size = max(x1 - x0, y1 - y0)
        rr = np.where((xs >= x0 - 1) & (xs <= x1 + 1))[0]
        cc = np.where((ys >= y0 - 1) & (ys <= y1 + 1))[0]
        if len(rr) == 0 or len(cc) == 0:
            continue
        sub = cell_h[np.ix_(rr, cc)]
        at = (sub >= z0 - 2) & (sub <= z1 + 2)
        R, C = np.meshgrid(rr, cc, indexing="ij")
        R, C = R[at], C[at]
        if size > BIG_STRUCT:
            big_boxes.append((uid, name, (x0, x1, y0, y1, z0, z1)))
            m = cls[R, C] == WALK
            cls[R[m], C[m]] = BIG
            m = cls[R, C] == STEEP         # steep ground inside stays steep: warned for both
            cls[R[m], C[m]] = BIG_STEEP
        else:
            small_boxes.append((uid, name, (x0, x1, y0, y1, z0, z1)))
            m = cls[R, C] != OUT
            cls[R[m], C[m]] = B_STRUCT
    return cls, zone, cell_h, area, big_boxes, small_boxes


def rle(row):
    out, i, n = [], 0, len(row)
    while i < n:
        v, j = row[i], i
        while j < n and row[j] == v and j - i < 4095:
            j += 1
        L = j - i
        out.append(ALPHA[v] + ALPHA[L // 64] + ALPHA[L % 64])
        i = j
    return "".join(out)


def neighbours(cls):
    """Sparse graph over walkable cells: 8 neighbours, no corner cutting past a blocked cell."""
    nr, nc = cls.shape
    ok = np.isin(cls % 16, WALKABLE)
    cost = np.zeros(cls.shape)
    for k, v in COST.items():
        cost[cls % 16 == k] = v
    idx = np.arange(nr * nc).reshape(nr, nc)
    rows, cols, vals = [], [], []
    for dr, dc in ((0, 1), (1, 0), (1, 1), (1, -1)):
        r0, r1 = max(0, -dr), nr - max(0, dr)
        c0, c1 = max(0, -dc), nc - max(0, dc)
        a = (slice(r0, r1), slice(c0, c1))
        b = (slice(r0 + dr, r1 + dr), slice(c0 + dc, c1 + dc))
        m = ok[a] & ok[b]
        if dr and dc:
            m &= ok[r0 + dr:r1 + dr, c0:c1] & ok[r0:r1, c0 + dc:c1 + dc]
        L = CELL * (math.sqrt(2) if dr and dc else 1.0)
        w = L * (cost[a] + cost[b]) / 2
        ia, ib = idx[a][m], idx[b][m]
        rows += [ia, ib]; cols += [ib, ia]; vals += [w[m], w[m]]
    g = coo_matrix((np.concatenate(vals), (np.concatenate(rows), np.concatenate(cols))), shape=(nr * nc, nr * nc)).tocsr()
    return g, ok


def nearest_walkable(ok, r, c, max_cells=12):     # 100 yd: a large building's doorway (GroundRouting.lua Locate uses the same)
    best = None
    for rad in range(0, max_cells + 1):
        for dr in range(-rad, rad + 1):
            for dc in range(-rad, rad + 1):
                if max(abs(dr), abs(dc)) != rad:
                    continue
                rr, cc = r + dr, c + dc
                if 0 <= rr < ok.shape[0] and 0 <= cc < ok.shape[1] and ok[rr, cc]:
                    d = dr * dr + dc * dc
                    if best is None or d < best[0]:
                        best = (d, rr, cc)
        if best:
            return best[1], best[2]
    return None


def anchors(T, cls, zone, area, ok, region, csv_dir, names, top):
    out = []
    zones = [int(z) for z in region["zones"]]
    def add(kind, name, src, x, y, snap=True, extra=None):
        r, c = T.cell_of(x, y)
        if not (0 <= r < cls.shape[0] and 0 <= c < cls.shape[1]):
            return
        inside = ok[r, c]
        rc = (r, c) if inside else (nearest_walkable(ok, r, c) if snap else None)
        a = dict(kind=kind, name=name, src=src, x=x, y=y, cell=rc, exact=bool(inside))
        if extra: a.update(extra)
        out.append(a)
    x0, x1, y0, y1 = region["bbox"]
    for r in rows_of(csv_dir, "AreaPOI"):
        if r["PlayerConditionID"] != "0" or r["WorldStateID"] != "0" or int(r["ContinentID"]) != region["continent"]:
            continue
        x, y = float(r["Pos_0"]), float(r["Pos_1"])
        if x0 <= x <= x1 and y0 <= y <= y1:
            rr, cc = T.cell_of(x, y)
            if 0 <= rr < cls.shape[0] and 0 <= cc < cls.shape[1] and zone[rr, cc]:
                add("settlement" if r["Icon"] in ("4", "5", "6") else "landmark", r["Name_lang"], "db2:AreaPOI@%d#%s" % (region["build"], r["ID"]), x, y,
                    extra={"id": "poi:" + r["ID"]})
    # flight masters: as tools/gen_nav_data.py, only client flight nodes some flight path touches
    on_path = set()
    for p in rows_of(csv_dir, "TaxiPath"):
        on_path.add(p["FromTaxiNode"]); on_path.add(p["ToTaxiNode"])
    for r in rows_of(csv_dir, "TaxiNodes"):
        f = int(r["Flags"])
        if not f & 1024 or r["ID"] not in on_path or int(r["ContinentID"]) != region["continent"] or r["Name_lang"].startswith(("Transport,", "Generic,", "Quest Path", "zzOLD")):
            continue
        x, y = float(r["Pos_0"]), float(r["Pos_1"])
        if x0 <= x <= x1 and y0 <= y <= y1:
            add("flightmaster", r["Name_lang"], "db2:TaxiNodes@%d#%s" % (region["build"], r["ID"]), x, y, extra={"id": "taxi:" + r["ID"]})
    # sub-zones: the walkable cell of that sub-zone nearest its middle
    sub_area = area
    for a_id in np.unique(sub_area):
        a_id = int(a_id)
        if a_id in zones or top(a_id) not in zones:
            continue
        rr, cc = np.where((sub_area == a_id) & ok)
        if len(rr) < 4:
            continue
        mr, mc = rr.mean(), cc.mean()
        k = int(np.argmin((rr - mr) ** 2 + (cc - mc) ** 2))
        x, y = T.cell_center(rr[k], cc[k])
        add("subzone", names.get(a_id, str(a_id)), "db2:AreaTable@%d#%d+terrain" % (region["build"], a_id), x, y,
            extra={"id": "area:%d" % a_id, "areaID": a_id})
    # zone-border crossings: walkable on both sides, grouped per stretch
    walkable_land = ok & (cls % 16 != SWIM)
    border = np.zeros(cls.shape, dtype=bool)
    for dr, dc in ((0, 1), (1, 0)):
        a = walkable_land[:cls.shape[0] - dr, :cls.shape[1] - dc] & walkable_land[dr:, dc:]
        diff = zone[:cls.shape[0] - dr, :cls.shape[1] - dc] != zone[dr:, dc:]
        both = a & diff & (zone[:cls.shape[0] - dr, :cls.shape[1] - dc] > 0) & (zone[dr:, dc:] > 0)
        border[:cls.shape[0] - dr, :cls.shape[1] - dc] |= both
    from scipy.ndimage import label
    lab, n = label(border, structure=np.ones((3, 3)))
    zn = {i + 1: z for i, z in enumerate(zones)}
    for k in range(1, n + 1):
        rr, cc = np.where(lab == k)
        if len(rr) < 2:
            continue
        mr, mc = rr.mean(), cc.mean()
        j = int(np.argmin((rr - mr) ** 2 + (cc - mc) ** 2))
        x, y = T.cell_center(rr[j], cc[j])
        za = zone[rr[j], cc[j]]
        nb = [zone[rr[j] + dr, cc[j] + dc] for dr, dc in ((0, 1), (1, 0), (0, -1), (-1, 0))
              if 0 <= rr[j] + dr < cls.shape[0] and 0 <= cc[j] + dc < cls.shape[1]]
        zb = next((z for z in nb if z and z != za), za)
        za_n, zb_n = names.get(zn.get(int(za), 0), "?"), names.get(zn.get(int(zb), 0), "?")
        add("zonecrossing", "%s – %s border" % tuple(sorted((za_n, zb_n))), "terrain@%d" % region["build"], x, y,
            extra={"id": "xing:%d" % k, "width": round(len(rr) * CELL)})
    # roads: one anchor per block that holds road, so every road is in the network
    road = np.isin(cls % 16, (ROAD, ROAD_STEEP))
    B = ROAD_ANCHOR_BLOCK
    for br in range(0, cls.shape[0], B):
        for bc in range(0, cls.shape[1], B):
            rr, cc = np.where(road[br:br + B, bc:bc + B])
            if len(rr) < 3:
                continue
            j = int(np.argmin((rr - B / 2) ** 2 + (cc - B / 2) ** 2))
            x, y = T.cell_center(br + rr[j], bc + cc[j])
            add("road", "road", "texture@%d" % region["build"], x, y, extra={"id": "road:%d_%d" % (br + rr[j], bc + cc[j])})
    for a in out:
        if not a["cell"]:
            print("anchor dropped (no walkable cell within 100 yd): %s %s at %.0f, %.0f" % (a["kind"], a["name"], a["x"], a["y"]))
    return [a for a in out if a["cell"]]


def network(T, cls, ok, anc):
    g, _ = neighbours(cls)
    nc = cls.shape[1]
    cells = [a["cell"][0] * nc + a["cell"][1] for a in anc]
    pts = np.array([T.cell_center(*a["cell"]) for a in anc])
    pairs = set()
    for i in range(len(anc)):
        d = np.hypot(pts[:, 0] - pts[i, 0], pts[:, 1] - pts[i, 1])
        order = [j for j in np.argsort(d) if j != i and d[j] <= MAX_LINK][:K_NEIGHBOURS]
        for j in order:
            pairs.add((min(i, j), max(i, j)))
    used = defaultdict(int)     # undirected cell-pair edges used by any path
    linked = 0
    srcs = sorted({i for p in pairs for i in p})
    for b0 in range(0, len(srcs), 8):
        batch = srcs[b0:b0 + 8]
        dist, pred = dijkstra(g, directed=False, indices=[cells[i] for i in batch], return_predecessors=True,
                              limit=MAX_LINK * 3.0)
        for bi, i in enumerate(batch):
            for (a, b) in pairs:
                if a != i:
                    continue
                t = cells[b]
                straight = math.dist(pts[a], pts[b])
                if not np.isfinite(dist[bi, t]) or dist[bi, t] > max(3.0 * straight, 200):
                    continue
                path = [t]
                while path[-1] != cells[a]:
                    path.append(pred[bi, path[-1]])
                for u, v in zip(path, path[1:]):
                    used[(min(u, v), max(u, v))] += 1
                linked += 1
    # the union graph -> nodes (anchors, junctions, ends) and chains between them
    adj = defaultdict(set)
    for u, v in used:
        adj[u].add(v); adj[v].add(u)
    anchor_cells = {c: k for k, c in enumerate(cells)}
    is_node = {c for c in adj if len(adj[c]) != 2 or c in anchor_cells}
    chains, seen = [], set()
    for s in is_node:
        for nb in adj[s]:
            if (s, nb) in seen:
                continue
            chain = [s, nb]
            seen.add((s, nb)); seen.add((nb, s))
            while chain[-1] not in is_node:
                cur, prev = chain[-1], chain[-2]
                nxt = next(iter(adj[cur] - {prev}))
                seen.add((cur, nxt)); seen.add((nxt, cur))
                chain.append(nxt)
            chains.append(chain)
    return chains, anchor_cells, linked, len(pairs)


def supercover(T, x0, y0, x1, y1):
    """Cells a straight segment passes through (sampled every quarter cell)."""
    n = max(1, int(math.dist((x0, y0), (x1, y1)) / (CELL / 4)))
    out = []
    for k in range(n + 1):
        t = k / n
        rc = T.cell_of(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t)
        if not out or out[-1] != rc:
            out.append(rc)
    return out


def simplify(T, cls, pts, eps):
    """RDP that never lets a simplified segment cross a cell the original path didn't allow."""
    keep = [False] * len(pts)
    keep[0] = keep[-1] = True
    stack = [(0, len(pts) - 1)]
    while stack:
        a, b = stack.pop()
        if b - a < 2:
            continue
        ax, ay = pts[a]; bx, by = pts[b]
        L = math.hypot(bx - ax, by - ay) or 1e-9
        best, bi = -1, -1
        for i in range(a + 1, b):
            px, py = pts[i]
            d = abs((by - ay) * (px - ax) - (bx - ax) * (py - ay)) / L
            if d > best:
                best, bi = d, i
        crosses = any(not (0 <= r < cls.shape[0] and 0 <= c < cls.shape[1]) or (cls[r, c] % 16) not in WALKABLE
                      for r, c in supercover(T, ax, ay, bx, by))
        if best > eps or crosses:
            keep[bi] = True
            stack += [(a, bi), (bi, b)]
    return [p for p, k in zip(pts, keep) if k]


def main(region_path, csv_dir, out_dir):
    region = json.load(open(region_path))
    region["csv"] = csv_dir
    approved = json.load(open(os.path.join(os.path.dirname(os.path.dirname(region_path)), "approved.json")))
    status = approved.get(region["id"])
    if status not in ("approved", "testing"):
        sys.exit("region %s is not approved for ground data (tools/validation/approved.json): %s" % (region["id"], status))
    T = Terrain(region)
    zones, top, names, parent = zone_map(csv_dir, region)
    cls, zone, cell_h, area, big, small = build_grid(T, zones, top)
    nr, nc = cls.shape
    ok = np.isin(cls, WALKABLE)
    anc = anchors(T, cls, zone, area, ok, region, csv_dir, names, top)
    chains, anchor_cells, linked, npairs = network(T, cls, ok, anc)
    # nodes: anchors keep their identity; other chain ends become junctions; long chains are split
    node_id, nodes = {}, []
    def node_for(cell, kind="junction", name=None, a=None):
        if cell in node_id:
            return node_id[cell]
        r, c = divmod(cell, nc)
        x, y = T.cell_center(r, c)
        nid = len(nodes) + 1
        rec = dict(n=nid, x=round(x, 1), y=round(y, 1), kind=kind)
        if a is not None:
            rec.update(id=a["id"], kind=a["kind"], name=a["name"], src=a["src"], ax=round(a["x"], 1), ay=round(a["y"], 1), exact=a["exact"])
        nodes.append(rec)
        node_id[cell] = nid
        return nid
    for k, a in enumerate(anc):
        node_for(a["cell"][0] * nc + a["cell"][1], a=a)
    edges = []
    total = 0.0
    for chain in chains:
        xy = [T.cell_center(*divmod(c, nc)) for c in chain]
        # split every ~SPLIT_LEN yd so a point anywhere is near a node
        acc, start = 0.0, 0
        cuts = [0]
        for i in range(1, len(xy)):
            acc += math.dist(xy[i - 1], xy[i])
            if acc >= SPLIT_LEN and i < len(xy) - 1:
                cuts.append(i); acc = 0.0
        cuts.append(len(xy) - 1)
        for s, e in zip(cuts, cuts[1:]):
            seg = xy[s:e + 1]
            if len(seg) < 2:
                continue
            a, b = node_for(chain[s]), node_for(chain[e])
            if a == b:
                continue
            simple = simplify(T, cls, seg, SIMPLIFY)
            L = sum(math.dist(seg[i], seg[i + 1]) for i in range(len(seg) - 1))
            cc_ = [COST[int(cls[divmod(c, nc)]) % 16] for c in chain[s:e + 1]]
            W = sum(math.dist(seg[i], seg[i + 1]) * (cc_[i] + cc_[i + 1]) / 2 for i in range(len(seg) - 1))
            total += L
            edges.append(dict(a=a, b=b, len=round(L, 1), cost=round(W, 1), pts=[(round(p[0]), round(p[1])) for p in simple]))
    # write the Lua data file
    rows = [rle([int(cls[r, c] + 16 * zone[r, c]) for c in range(nc)]) for r in range(nr)]
    zl = ",".join("[%d]=%d" % (i + 1, region["zones"][str(z)]) for i, z in enumerate(zones))
    path = os.path.join(out_dir, "Ground_%s.lua" % region["id"])
    with open(path, "w") as f:
        f.write("-- Siobi Navigation ground data, region %s (%s). GENERATED by tools/gen_ground.py (%s)\n"
                "-- from WoW Forever's terrain, build %d. Computed, never surveyed: every segment is APPROXIMATE\n"
                "-- until a traversal is approved at the validation gate. Do not edit.\n"
                "local _, ns = ...\nns.NavData = ns.NavData or {}\nlocal D = ns.NavData\nD.ground = D.ground or {}\n" % (
                    region["id"], region["name"], VERSION, region["build"]))
        f.write("D.ground.%s = {\n  region = %s, name = %s, cont = %d, build = %d, src = \"terrain@%d\",\n" % (
            region["id"], json.dumps(region["id"]), json.dumps(region["name"]), region["continent"], region["build"], region["build"]))
        f.write("  cell = %.6f, x0 = %.4f, y0 = %.4f, rows = %d, cols = %d,\n  zones = {%s},\n" % (CELL, T.X0, T.Y0, nr, nc, zl))
        f.write("  assumptions = { slopeBlock = %g, slopeSteep = %g, swimDepth = %g, bigStructure = %g },\n" % (SLOPE_BLOCK, SLOPE_STEEP, SWIM_DEPTH, BIG_STRUCT))
        f.write("  grid = {\n" + "\n".join('    "%s",' % r for r in rows) + "\n  },\n")
        f.write("  nodes = {\n")
        for n in nodes:
            parts = ["n=%d" % n["n"], "x=%s" % n["x"], "y=%s" % n["y"], 'kind="%s"' % n["kind"]]
            if n.get("id"):
                parts += ['id=%s' % json.dumps(n["id"]), 'name=%s' % json.dumps(n["name"], ensure_ascii=False), 'src=%s' % json.dumps(n["src"]),
                          'ax=%s' % n["ax"], 'ay=%s' % n["ay"]]
            f.write("    {" + ",".join(parts) + "},\n")
        f.write("  },\n  edges = {\n")
        for e in edges:
            f.write("    {%d,%d,%s,{%s},%s},\n" % (e["a"], e["b"], e["len"], ",".join("%d,%d" % p for p in e["pts"]), e["cost"]))
        f.write("  },\n}\n")
    side = dict(region=region["id"], X0=T.X0, Y0=T.Y0, cell=CELL, rows=nr, cols=nc, zones=zones,
                files=T.files, big=[(u, n, b) for u, n, b in big], small=[(u, n, b) for u, n, b in small])
    os.makedirs(os.path.join(os.path.dirname(region_path), "..", "out"), exist_ok=True)
    np.savez_compressed(os.path.join(os.path.dirname(region_path), "..", "out", "%s_terrain.npz" % region["id"]),
                        V=T.V, M=T.M, hole=T.hole, wlevel=T.wlevel, wkind=T.wkind, area=T.area, cls=cls, zone=zone)
    json.dump(side, open(os.path.join(os.path.dirname(region_path), "..", "out", "%s_side.json" % region["id"]), "w"))
    counts = {k: int((cls == v).sum()) for k, v in dict(walk=WALK, road=ROAD, roadsteep=ROAD_STEEP, steep=STEEP, swim=SWIM, big=BIG, bigsteep=BIG_STEEP, slope=B_SLOPE,
              structure=B_STRUCT, hole=B_HOLE, sea=B_SEA, out=OUT).items()}
    print("grid %dx%d cells; %s; %d cliff cells reopened by their triangles" % (nr, nc, counts, T.rescued))
    print("anchors %d (%s); pairs %d, linked %d; nodes %d, edges %d, %.1f km of path; structures %d small, %d large; file %d KB" % (
        len(anc), dict((k, sum(1 for a in anc if a["kind"] == k)) for k in sorted({a["kind"] for a in anc})),
        npairs, linked, len(nodes), len(edges), total / 1000 * 0.9144, len(small), len(big), os.path.getsize(path) // 1024))


if __name__ == "__main__":
    main(*sys.argv[1:4])
