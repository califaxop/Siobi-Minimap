"""Offline validation of a ground-routing region (docs/NAVIGATION_VALIDATION.md §6A and §7).

    python3 tools/validate_region.py tools/validation/regions/EWD.json /home/user/data/nav [--pictures]

1. Resolves every catalogue route's stops from client data: a named place (AreaPOI), a flight master
   (TaxiNodes), else the terrain unit of that sub-zone (AreaTable) nearest the middle of its units.
2. Plans each leg with the addon's own Lua (Data/*.lua, GroundRouting.lua, RouteEngine.lua,
   WorldData.lua) under lua5.1, exactly as the game would.
3. Checks every planned path INDEPENDENTLY of the grid the router uses: samples each path every yard
   against the raw terrain (heights, water levels, holes, area IDs) and the structure boxes, and
   lists every obstacle it meets and whether the plan named it nearby.
4. Writes tools/validation/out/<ID>_results.json, docs/validation/<ID>_REPORT.md (with the
   hand-written annotations from tools/validation/regions/<ID>_notes.md) and, with --pictures,
   overlays in tools/validation/out/<ID>_overlays/ (hillshade from heights, never map art).
"""
import json, math, os, re, subprocess, sys, time
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import gen_ground as GG      # noqa: E402  (CSV reading and the physical thresholds only)

U = GG.U
NEAR = 25.0          # yd: a warning this close to an obstacle names it
MIN_RUN = {"water": 3, "sea": 3, "cliff": 4, "steep": 8, "structure": 2, "large": 2, "hole": 2, "outside": 2}
EXPECT = {
    "water": ("CROSSING_UNVERIFIED",),
    "sea": ("CROSSING_UNVERIFIED",),
    "cliff": ("STEEP",),
    "steep": ("STEEP",),
    "structure": ("INSIDE_STRUCTURE", "STRUCTURE_AT_CROSSING"),
    "large": ("LARGE_STRUCTURE",),
    "hole": ("CAVE_ENTRANCE_UNKNOWN",),
    "zone": ("ZONE_TRANSITION_UNVERIFIED",),
    "outside": (),
}
DESCRIBE = {
    "water": "water deeper than %g yd" % GG.SWIM_DEPTH,
    "sea": "sea or lava",
    "cliff": "slope over %g°" % GG.SLOPE_BLOCK,
    "steep": "slope %g–%g°" % (GG.SLOPE_STEEP, GG.SLOPE_BLOCK),
    "structure": "inside a building's box, at its height",
    "large": "inside a large structure's box",
    "hole": "a hole in the terrain",
    "zone": "zone border",
    "outside": "outside the region's zones",
}


def lua_str_re():
    return r'"((?:[^"\\]|\\.)*)"'


def load_places(region):
    """Named places and flight masters from the generated tables (they hold the client's values)."""
    out = {}
    text = open(os.path.join(REPO, "Data", "Places.lua"), encoding="utf-8").read()
    pat = re.compile(r'\{id="((?:poi|taxi):\d+)",name=' + lua_str_re() + r',kind="(\w+)",cont=(\d+),wx=([-\d.]+),wy=([-\d.]+)[^\n]*?src="([^"]+)"')
    x0, x1, y0, y1 = region["bbox"]
    for m in pat.finditer(text):
        pid, name, kind, cont, wx, wy, src = m.groups()
        name = name.replace('\\"', '"').replace("\\'", "'")
        wx, wy = float(wx), float(wy)
        if int(cont) != region["continent"] or not (x0 <= wx <= x1 and y0 <= wy <= y1):
            continue
        out.setdefault(name, dict(name=name, x=wx, y=wy, how=kind, src=src, id=pid))
    return out


class Raw:
    """The raw terrain (from gen_ground's npz) and structure boxes, with point lookups."""

    def __init__(self, region, csv_dir):
        out = os.path.join(HERE, "validation", "out")
        self.side = json.load(open(os.path.join(out, "%s_side.json" % region["id"])))
        d = np.load(os.path.join(out, "%s_terrain.npz" % region["id"]))
        self.V, self.hole, self.wlevel, self.wkind, self.area = d["V"], d["hole"], d["wlevel"], d["wkind"], d["area"]
        self.X0, self.Y0 = self.side["X0"], self.side["Y0"]
        zones, top, names, parent = GG.zone_map(csv_dir, region)
        self.zones, self.top, self.names = zones, top, names
        self.small = [b for _, _, b in self.side["small"]]
        self.big = [b for _, _, b in self.side["big"]]
        # slope per 2.08-yd quarter from the terrain's triangles (corners and centre of each square)
        self.slope = GG.quarter_slopes(self.V, d["M"])
        self.toparea = {int(v): top(int(v)) for v in np.unique(self.area)}
        self.ui = {int(k): v for k, v in region["zones"].items()}

    def units(self, xs, ys):
        fr, fc = (self.X0 - xs) / U, (self.Y0 - ys) / U
        return fr, fc

    def sample(self, xs, ys):
        fr, fc = self.units(xs, ys)
        nr, nc = self.area.shape
        r = np.clip(np.floor(fr).astype(int), 0, nr - 1)
        c = np.clip(np.floor(fc).astype(int), 0, nc - 1)
        inside = (fr >= 0) & (fc >= 0) & (fr < nr) & (fc < nc)
        tr, tc = fr - r, fc - c
        V = self.V
        h = (V[r, c] * (1 - tr) * (1 - tc) + V[r, c + 1] * (1 - tr) * tc + V[r + 1, c] * tr * (1 - tc) + V[r + 1, c + 1] * tr * tc)
        depth = self.wlevel[r, c] - h
        kind = self.wkind[r, c]
        wet = np.nan_to_num(depth, nan=-1) > GG.SWIM_DEPTH
        qr = np.clip(np.floor(fr * 2).astype(int), 0, self.slope.shape[0] - 1)
        qc = np.clip(np.floor(fc * 2).astype(int), 0, self.slope.shape[1] - 1)
        slope = self.slope[qr, qc]
        area = self.area[r, c]
        zone = np.array([self.toparea.get(int(a), 0) for a in area])
        zone = np.where(np.isin(zone, self.zones), zone, 0)
        small = np.zeros(len(xs), bool)
        for (x0, x1, y0, y1, z0, z1) in self.small:
            small |= (xs >= x0) & (xs <= x1) & (ys >= y0) & (ys <= y1) & (h >= z0 - 2) & (h <= z1 + 2)
        big = np.zeros(len(xs), bool)
        for (x0, x1, y0, y1, z0, z1) in self.big:
            big |= (xs >= x0) & (xs <= x1) & (ys >= y0) & (ys <= y1) & (h >= z0 - 2) & (h <= z1 + 2)
        types = {
            "water": wet & (kind == 1),
            "sea": wet & (kind >= 2),
            # slopes under water deep enough to swim don't stop a swimmer (the banks above it do)
            "cliff": (np.nan_to_num(slope) > GG.SLOPE_BLOCK) & ~wet,
            "steep": (np.nan_to_num(slope) > GG.SLOPE_STEEP) & (np.nan_to_num(slope) <= GG.SLOPE_BLOCK) & ~wet,
            "structure": small,
            "large": big,
            "hole": self.hole[r, c],
            "outside": (zone == 0) | ~inside,
        }
        return types, zone, area

    def subzone(self, name):
        """The unit of the named sub-zone nearest the middle of its units (in the region's zones)."""
        ids = [a for a, n in self.names.items() if n == name and self.toparea.get(a, self.top(a)) in self.zones and a not in self.zones]
        best = None
        for a in ids:
            rr, cc = np.where(self.area == a)
            if len(rr) == 0:
                continue
            mr, mc = rr.mean(), cc.mean()
            k = int(np.argmin((rr - mr) ** 2 + (cc - mc) ** 2))
            if best is None or len(rr) > best[3]:
                best = (a, rr[k], cc[k], len(rr))
        if not best:
            return None
        a, r, c, n = best
        return dict(name=name, x=self.X0 - (r + 0.5) * U, y=self.Y0 - (c + 0.5) * U, how="subzone",
                    src="db2:AreaTable@%d#%d (the middle of its terrain)" % (self.side.get("build", 0) or 0, a), id="area:%d" % a)


def map_coords(region, zones_lua, x, y, zone_area):
    """Zone map coordinates (the UiMap's full-map UiMapAssignment, UiMin 0,0 to UiMax 1,1)."""
    m = zones_lua.get(region["zones"].get(str(zone_area)))
    if not m:
        return None
    return (m["name"], 100 * (m["y1"] - y) / (m["y1"] - m["y0"]), 100 * (m["x1"] - x) / (m["x1"] - m["x0"]))


def load_zones_lua():
    text = open(os.path.join(REPO, "Data", "Zones.lua"), encoding="utf-8").read()
    out = {}
    for m in re.finditer(r'\[(\d+)\]=\{name=' + lua_str_re() + r',type=\d+,parent=\d+,cont=\d+,area=\d+,x0=([-\d.]+),x1=([-\d.]+),y0=([-\d.]+),y1=([-\d.]+)\}', text):
        i, name, x0, x1, y0, y1 = m.groups()
        out[int(i)] = dict(name=name, x0=float(x0), x1=float(x1), y0=float(y0), y1=float(y1))
    return out


LUA_DRIVER = r'''
local ns = {}
for _, f in ipairs(FILES) do assert(loadfile(f))("SiobiMinimap", ns) end
ns.WorldData.Load()
local function enc(v)
  local t = type(v)
  if t == "number" then
    if v ~= v or v == math.huge or v == -math.huge then return "null" end
    return string.format("%.3f", v)
  elseif t == "string" then return string.format("%q", v):gsub("\\\n", "\\n")
  elseif t == "boolean" then return tostring(v)
  elseif t == "table" then
    if #v > 0 or next(v) == nil then
      local o = {}
      for i = 1, #v do o[i] = enc(v[i]) end
      return "[" .. table.concat(o, ",") .. "]"
    end
    local o = {}
    for k, x in pairs(v) do if type(x) ~= "function" then o[#o + 1] = string.format("%q", tostring(k)) .. ":" .. enc(x) end end
    return "{" .. table.concat(o, ",") .. "}"
  end
  return "null"
end
local out = {}
for i, L in ipairs(LEGS) do
  local t0 = os.clock()
  local ok, p = pcall(ns.Route.Plan, CONT, L[1], L[2], L[3], L[4])
  local ms = (os.clock() - t0) * 1000
  if not ok then
    out[i] = { error = tostring(p) }
  else
    local prog = p.points and ns.Route.Progress(p, L[1], L[2])
    local g = ns.Route.Guidance(p, L[1], L[2], prog)
    local legs = {}
    for k, lg in ipairs(p.legs or {}) do
      legs[k] = { mode = lg.mode, conf = lg.conf, reason = lg.reason or false, length = lg.length, tx = lg.to.x, ty = lg.to.y, fx = lg.from.x, fy = lg.from.y }
    end
    local ws = {}
    for k, w in ipairs(p.warnings or {}) do ws[k] = { code = w.code, x = w.x or L[1], y = w.y or L[2], x2 = w.x2 or w.x or L[1], y2 = w.y2 or w.y or L[2], severity = w.severity or "caution", text = w.text or w.code } end
    out[i] = { conf = p.conf, reason = p.reason or false, partial = p.partial or false, points = p.points or {}, length = p.length or false,
      straight = p.straight, compass = p.compass, guidance = g.text, legs = legs, warnings = ws, ms = ms }
  end
end
io.write(enc(out))
'''


def run_lua(region, legs):
    toc = open(os.path.join(REPO, "SiobiMinimap.toc"), encoding="utf-8").read().splitlines()
    files = [l.strip().replace("\\", "/") for l in toc if l.strip().endswith(".lua") and
             (l.startswith("Data\\") or l.strip() in ("GroundRouting.lua", "RouteEngine.lua", "WorldData.lua"))]
    src = "FILES = {%s}\nCONT = %d\nLEGS = {%s}\n" % (
        ",".join('"%s"' % f for f in files), region["continent"],
        ",".join("{%.4f,%.4f,%.4f,%.4f}" % tuple(float(v) for v in l) for l in legs)) + LUA_DRIVER
    path = os.path.join(HERE, "validation", "out", "%s_driver.lua" % region["id"])
    open(path, "w").write(src)
    res = subprocess.run(["lua5.1", path], cwd=REPO, capture_output=True, text=True)
    if res.returncode:
        sys.exit("lua failed:\n" + res.stderr)
    return json.loads(res.stdout), files


def check_path(raw, plan):
    """Every obstacle a path meets, by the raw terrain; and whether a warning names it within NEAR yd."""
    pts = plan["points"]
    if len(pts) < 4:
        return []
    xs, ys = [], []
    for i in range(0, len(pts) - 2, 2):
        x0, y0, x1, y1 = pts[i], pts[i + 1], pts[i + 2], pts[i + 3]
        n = max(1, int(math.hypot(x1 - x0, y1 - y0)))
        t = np.arange(n) / n
        xs.append(x0 + (x1 - x0) * t); ys.append(y0 + (y1 - y0) * t)
    xs.append(np.array([pts[-2]])); ys.append(np.array([pts[-1]]))
    xs, ys = np.concatenate(xs), np.concatenate(ys)
    types, zone, _ = raw.sample(xs, ys)
    W = plan["warnings"]
    hits = []

    # distance along the path at each sample; a warning covers the stretch from its start (x, y) to
    # its end (x2, y2), placed on the path where they are nearest
    arc = np.concatenate([[0.0], np.cumsum(np.hypot(np.diff(xs), np.diff(ys)))])

    def at(x, y):
        d = np.hypot(xs - x, ys - y)
        k = int(np.argmin(d))
        return arc[k], d[k]

    spans = []
    for w in W:
        a, da = at(w["x"], w["y"])
        b, db = at(w.get("x2", w["x"]), w.get("y2", w["y"]))
        spans.append((w["code"], min(a, b), max(a, b), min(da, db)))

    def named(kind, i0, i1):
        codes = EXPECT[kind]
        lo, hi = arc[i0], arc[i1]
        for code, a, b, off in spans:
            if code in codes and off <= NEAR and a - NEAR <= hi and b + NEAR >= lo:
                return code
        return None

    for kind, mask in types.items():
        i, n = 0, len(mask)
        while i < n:
            if mask[i]:
                j = i
                while j + 1 < n and mask[j + 1]:
                    j += 1
                if j - i + 1 >= MIN_RUN[kind]:
                    hits.append(dict(kind=kind, x=float(xs[i]), y=float(ys[i]), length=j - i + 1, named=named(kind, i, j), zone=int(zone[i])))
                i = j + 1
            else:
                i += 1
    # zone borders
    last = None
    for i in range(len(zone)):
        z = int(zone[i])
        if z:
            if last and z != last:
                hits.append(dict(kind="zone", x=float(xs[i]), y=float(ys[i]), length=1, named=named("zone", max(0, i - 2), min(len(zone) - 1, i + 2)), zone=z))
            last = z
    hits.sort(key=lambda h: (h["kind"], h["x"]))
    return hits


def main(region_path, csv_dir, pictures=False):
    region = json.load(open(region_path))
    rid = region["id"]
    raw = Raw(region, csv_dir)
    raw.side["build"] = region["build"]
    places = load_places(region)
    zones_lua = load_zones_lua()

    def resolve(name):
        if name in places:
            p = dict(places[name])
            p["how"] = "flight master" if p["id"].startswith("taxi:") else "place"
            return p
        return raw.subzone(name)

    routes, legs, leg_of = [], [], []
    for r in region["routes"]:
        rec = dict(r, stops_at=[], legs=[])
        if r.get("ingame"):
            rec["status"] = "in game only"
            routes.append(rec)
            continue
        stops = [resolve(s) for s in r["stops"]]
        rec["stops_at"] = stops
        if not all(stops):
            rec["status"] = "unresolved: " + ", ".join(s for s, p in zip(r["stops"], stops) if not p)
            routes.append(rec)
            continue
        rec["status"] = "planned"
        for a, b in zip(stops, stops[1:]):
            leg_of.append((len(routes), len(legs)))
            legs.append((a["x"], a["y"], b["x"], b["y"]))
        routes.append(rec)
    t0 = time.time()
    plans, files = run_lua(region, legs)
    lua_s = time.time() - t0
    for (ri, li), plan in zip(leg_of, plans):
        if "error" not in plan:
            plan["hits"] = check_path(raw, plan)
            # the check's own sensitivity: the same path with every warning removed
            plan["bare"] = sum(1 for h in check_path(raw, dict(plan, warnings=[])) if EXPECT[h["kind"]])
        routes[ri]["legs"].append(plan)

    # route class: the weakest leg
    order = {"VERIFIED": 0, "APPROXIMATE": 1, "DIRECTION_ONLY": 2}
    for r in routes:
        if r["legs"]:
            r["conf"] = max((l.get("conf", "DIRECTION_ONLY") for l in r["legs"]), key=lambda c: order.get(c, 2))
    os.makedirs(os.path.join(HERE, "validation", "out"), exist_ok=True)
    json.dump(dict(region=rid, build=region["build"], routes=routes, files=files, lua_seconds=lua_s),
              open(os.path.join(HERE, "validation", "out", "%s_results.json" % rid), "w"), indent=1)
    write_catalogue(region, routes)
    if pictures:
        overlays(region, raw, routes)
    write_report(region, raw, routes, zones_lua, files, csv_dir)


def lua_s(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def write_catalogue(region, routes):
    """Data/Validation_<ID>.lua: the catalogue's stops for the in-game test tools (test builds only)."""
    rid = region["id"]
    out = ["-- Siobi Navigation: region %s's test routes for /smm nav test (test builds only). GENERATED by" % rid,
           "-- tools/validate_region.py from build %d client data (docs/NAVIGATION_VALIDATION.md §5). Do not edit." % region["build"],
           "local _, ns = ...", "ns.NavData = ns.NavData or {}", "local D = ns.NavData", "D.validation = D.validation or {}",
           "D.validation.%s = {" % rid,
           "  region = %s, name = %s, cont = %d, build = %d," % (lua_s(rid), lua_s(region["name"]), region["continent"], region["build"]),
           "  sample = {%s}," % ", ".join(lua_s(s) for s in region.get("sample", [])),
           "  routes = {"]
    for r in routes:
        f = ["id = %s" % lua_s(r["id"]), "category = %s" % lua_s(r["category"])]
        if r.get("ingame"):
            f.append("ingame = true")
        if r["status"].startswith("unresolved"):
            f.append("unresolved = %s" % lua_s(r["status"]))
        stops = []
        for name, s in zip(r["stops"], r.get("stops_at") or [None] * len(r["stops"])):
            if s:
                stops.append("{ name = %s, x = %.1f, y = %.1f, how = %s, src = %s }" % (lua_s(name), s["x"], s["y"], lua_s(s["how"]), lua_s(s["src"])))
            else:
                stops.append("{ name = %s }" % lua_s(name))
        f.append("stops = { %s }" % ", ".join(stops))
        out.append("    { %s }," % ", ".join(f))
    out += ["  },", "}", ""]
    open(os.path.join(REPO, "Data", "Validation_%s.lua" % rid), "w", encoding="utf-8").write("\n".join(out))


# pictures -----------------------------------------------------------------------------------------
CONF_COL = {"VERIFIED": (60, 200, 90), "APPROXIMATE": (240, 190, 40), "DIRECTION_ONLY": (230, 230, 230)}


def overlays(region, raw, routes):
    from PIL import Image, ImageDraw
    import render
    out = os.path.join(HERE, "validation", "out", "%s_overlays" % region["id"])
    os.makedirs(out, exist_ok=True)
    scale = 2
    base, _ = render.base(os.path.join(HERE, "validation", "out", "%s_terrain.npz" % region["id"]), scale=scale)
    side = raw.side
    over = base.copy()
    dov = ImageDraw.Draw(over)
    for r in routes:
        img = base.copy()
        d = ImageDraw.Draw(img)
        xs, ys = [], []
        for leg in r["legs"]:
            if "error" in leg:
                continue
            walk = [lg for lg in leg["legs"] if lg["mode"] == "walk"]
            col = CONF_COL.get(walk[0]["conf"] if walk else leg["conf"], (255, 255, 255))
            pts = leg["points"]
            px = [render.to_px(side, pts[i], pts[i + 1], scale) for i in range(0, len(pts), 2)]
            if len(px) > 1:
                d.line(px, fill=col, width=3); dov.line(px, fill=col, width=2)
            for lg in leg["legs"]:
                if lg["mode"] == "direction":
                    a = render.to_px(side, lg["fx"], lg["fy"], scale); b = render.to_px(side, lg["tx"], lg["ty"], scale)
                    # direction only: a marker at each end, never a line
                    for p in (a, b):
                        d.ellipse([p[0] - 5, p[1] - 5, p[0] + 5, p[1] + 5], outline=(255, 255, 255), width=2)
            for w in leg["warnings"]:
                p = render.to_px(side, w["x"], w["y"], scale)
                d.ellipse([p[0] - 6, p[1] - 6, p[0] + 6, p[1] + 6], outline=(255, 230, 0), width=2)
            for h in leg.get("hits", []):
                p = render.to_px(side, h["x"], h["y"], scale)
                c = (60, 220, 90) if h["named"] or h["kind"] == "zone" and h["named"] else (255, 40, 40)
                if not h["named"]:
                    d.line([p[0] - 6, p[1] - 6, p[0] + 6, p[1] + 6], fill=c, width=3)
                    d.line([p[0] - 6, p[1] + 6, p[0] + 6, p[1] - 6], fill=c, width=3)
            xs += [leg["legs"][0]["fx"]] + pts[0::2] + [lg["tx"] for lg in leg["legs"]]
            ys += [leg["legs"][0]["fy"]] + pts[1::2] + [lg["ty"] for lg in leg["legs"]]
        for s in r.get("stops_at") or []:
            if s:
                p = render.to_px(side, s["x"], s["y"], scale)
                d.rectangle([p[0] - 4, p[1] - 4, p[0] + 4, p[1] + 4], fill=(255, 255, 255), outline=(0, 0, 0))
        if not xs:
            continue
        P = [render.to_px(side, x, y, scale) for x, y in zip(xs, ys)]
        m = 160 / side["cell"] * scale
        x0, x1 = min(p[0] for p in P) - m, max(p[0] for p in P) + m
        y0, y1 = min(p[1] for p in P) - m, max(p[1] for p in P) + m
        crop = img.crop((int(max(0, x0)), int(max(0, y0)), int(min(img.width, x1)), int(min(img.height, y1))))
        k = max(1.0, 700.0 / max(crop.width, crop.height))
        crop = crop.resize((int(crop.width * k), int(crop.height * k)), Image.NEAREST)
        ImageDraw.Draw(crop).text((6, 6), "%s %s (%s)" % (r["id"], " > ".join(r["stops"]), r.get("conf", r["status"])), fill=(255, 255, 255))
        crop.save(os.path.join(out, "%s.png" % r["id"]))
    over.save(os.path.join(out, "all_routes.png"))


# the report ---------------------------------------------------------------------------------------
def write_report(region, raw, routes, zones_lua, files, csv_dir):
    rid = region["id"]
    nodes_named = 0
    text = open(os.path.join(REPO, "Data", "Ground_%s.lua" % rid), encoding="utf-8").read()
    nodes = re.findall(r'\{n=\d+,x=[-\d.]+,y=[-\d.]+,kind="(\w+)"', text)
    nodes_named = sum(1 for k in nodes if k not in ("junction",))
    gen = re.search(r"\(gen_ground \d+\)", text).group(0)[1:-1]
    cls = np.load(os.path.join(HERE, "validation", "out", "%s_terrain.npz" % rid))["cls"] % 16
    inzone = cls != GG.OUT
    walk = np.isin(cls, GG.WALKABLE)

    def mc(x, y, zone_area):
        m = map_coords(region, zones_lua, x, y, zone_area)
        return "%s %.1f, %.1f" % m if m else "world %.0f, %.0f" % (x, y)

    planned = [r for r in routes if r["status"] == "planned"]
    counts = {"VERIFIED": 0, "APPROXIMATE": 0, "DIRECTION_ONLY": 0}
    seg = {"VERIFIED": 0, "APPROXIMATE": 0, "DIRECTION_ONLY": 0}
    full, partial, unwarned, warned, drawn_direction, errors = 0, 0, [], 0, 0, 0
    for r in planned:
        counts[r["conf"]] += 1
        if all(l.get("conf") == "APPROXIMATE" for l in r["legs"]):
            full += 1
        for l in r["legs"]:
            if "error" in l:
                errors += 1
                continue
            for lg in l["legs"]:
                seg[lg["conf"]] += 1
            if l["partial"]:
                partial += 1
            if l["conf"] == "DIRECTION_ONLY" and not l["partial"] and l["points"]:
                drawn_direction += 1
            for h in l["hits"]:
                if h["named"]:
                    warned += 1
                elif EXPECT[h["kind"]] or h["kind"] == "outside":
                    unwarned.append((r["id"], h))
    L = []
    w = L.append
    w("# Region %s validation report — %s" % (rid, region["name"]))
    w("")
    w("GENERATED by `tools/validate_region.py` from build %d data, then annotated (the annotations come from "
      "`tools/validation/regions/%s_notes.md`). Status in `tools/validation/approved.json`: **%s**." % (
          region["build"], rid, json.load(open(os.path.join(HERE, "validation", "approved.json"))).get(rid)))
    w("")
    w("Every computed route is `APPROXIMATE` at best: nothing here has been walked yet. Traversal results "
      "come from the in-game test tools (milestone 4) and are added to this report then.")
    w("")
    w("## 1. Counts")
    w("")
    w("| Measure | Count |")
    w("|---|---|")
    w("| Test routes in the catalogue | %d (%d planned offline, %d in game only, %d unresolved) |" % (
        len(routes), len(planned), sum(1 for r in routes if r["status"] == "in game only"),
        sum(1 for r in routes if r["status"].startswith("unresolved"))))
    w("| Routes classed VERIFIED / APPROXIMATE / DIRECTION_ONLY | %d / %d / %d |" % (counts["VERIFIED"], counts["APPROXIMATE"], counts["DIRECTION_ONLY"]))
    w("| Segments (legs) VERIFIED / APPROXIMATE / DIRECTION_ONLY | %d / %d / %d |" % (seg["VERIFIED"], seg["APPROXIMATE"], seg["DIRECTION_ONLY"]))
    w("| Routes with a full computed path | %d |" % full)
    w("| Legs walked to near the destination, then direction only | %d |" % partial)
    w("| Routing errors (the engine raised an error) | %d |" % errors)
    w("| Traversed / reached / false confidence / hard failures | not yet (milestone 4) |")
    w("| Obstacles met and named by a warning within %d yd | %d |" % (NEAR, warned))
    w("| **Unwarned obstacle hits (independent check)** | **%d** |" % len(unwarned))
    w("| DIRECTION_ONLY legs that carry a path | %d |" % drawn_direction)
    w("| The check's sensitivity: obstacles it finds on the same paths with every warning removed | %d |" % sum(
        l.get("bare", 0) for r in planned for l in r["legs"]))
    w("")
    w("## 2. Three separate measures")
    w("")
    w("- **Geographic coverage:** %d of the region's %d terrain cells (in Elwynn, Westfall and Duskwood) are "
      "walkable in the grid (%.0f%%); the rest are blocked slopes, buildings, holes or sea. %d named places "
      "and sub-zones are attached to the network (%d nodes in all)." % (
          walk.sum(), inzone.sum(), 100.0 * walk.sum() / max(1, inzone.sum()), nodes_named, len(nodes)))
    w("- **Route-data coverage:** %d of %d planned catalogue routes have a full computed path; %d end in "
      "direction-only guidance (honestly, with the reason)." % (full, len(planned), len(planned) - full))
    w("- **Traversal validation:** none yet.")
    w("")
    w("## 3. Per route")
    w("")
    w("Lengths in yards. *Ratio* is the path length over the straight line. Coordinates are zone-map "
      "coordinates, as `/smm nav` shows them. *Unwarned* lists obstacles the independent check found "
      "with no matching warning within %d yd." % NEAR)
    w("")
    w("| Route | Stops (how each was found) | Class | Length (ratio) | First guidance | Warnings | Unwarned |")
    w("|---|---|---|---|---|---|---|")
    for r in routes:
        if r["status"] != "planned":
            w("| %s | %s | — | — | — | %s | — |" % (r["id"], " → ".join(r["stops"]), r["status"]))
            continue
        stops = " → ".join("%s (%s)" % (s["name"], s["how"]) for s in r["stops_at"])
        lens, wr, un, gd = [], {}, [], []
        for l in r["legs"]:
            if "error" in l:
                lens.append("error"); continue
            if l["length"]:
                lens.append("%d (%.2f)" % (l["length"], l["length"] / max(1, l["straight"])))
            else:
                lens.append("— (straight %d)" % l["straight"])
            gd.append(l["guidance"])
            for x in l["warnings"]:
                wr[x["code"]] = wr.get(x["code"], 0) + 1
            for h in l["hits"]:
                if not h["named"] and (EXPECT[h["kind"]] or h["kind"] == "outside"):
                    un.append("%s at %s" % (DESCRIBE[h["kind"]], mc(h["x"], h["y"], h["zone"])))
        conf = r["conf"]
        reasons = [lg["reason"] for l in r["legs"] if "error" not in l for lg in l["legs"] if lg["mode"] == "direction" and lg["reason"]]
        if reasons:
            conf += " (" + ", ".join(sorted(set(reasons))) + ")"
        w("| %s | %s | %s | %s | %s | %s | %s |" % (
            r["id"], stops, conf, "; ".join(lens), "; ".join(gd),
            ", ".join("%s×%d" % (k, v) if v > 1 else k for k, v in sorted(wr.items())) or "none",
            "; ".join(un) or "none"))
    w("")
    w("## 4. Known problem locations")
    w("")
    w("From the independent check (each is an obstacle on a computed path with no warning near it):")
    w("")
    if unwarned:
        w("| Route | What | Where | Run (yd) |")
        w("|---|---|---|---|")
        for rid_, h in unwarned:
            w("| %s | %s | %s | %d |" % (rid_, DESCRIBE[h["kind"]], mc(h["x"], h["y"], h["zone"]), h["length"]))
    else:
        w("None.")
    w("")
    w("## 5. Data sources")
    w("")
    w("- Build %d (`wowf` branch), %s. Terrain: %d ADT tiles (root and obj0 files, by fileDataID, listed in "
      "`tools/validation/out/%s_side.json`). Client tables: AreaPOI, AreaTable, TaxiNodes, TaxiPath, "
      "TaxiPathNode, LiquidType, UiMap, UiMapAssignment." % (region["build"], gen, len(raw.side["files"]), rid))
    w("- Assumptions: slope over %g° blocks, over %g° is steep; water deeper than %g yd is swum; a "
      "building box over %g yd is a large structure (walkable, warned), smaller ones block at their "
      "height. Thresholds for this check: runs of at least %s yd." % (
          GG.SLOPE_BLOCK, GG.SLOPE_STEEP, GG.SWIM_DEPTH, GG.BIG_STRUCT,
          ", ".join("%s %d" % (k, v) for k, v in MIN_RUN.items())))
    w("- The router ran from the addon's own files under lua5.1: %s." % ", ".join("`%s`" % f for f in files))
    w("")
    notes = os.path.join(HERE, "validation", "regions", "%s_notes.md" % rid)
    if os.path.exists(notes):
        w(open(notes, encoding="utf-8").read().rstrip())
        w("")
    os.makedirs(os.path.join(REPO, "docs", "validation"), exist_ok=True)
    open(os.path.join(REPO, "docs", "validation", "%s_REPORT.md" % rid), "w", encoding="utf-8").write("\n".join(L) + "\n")
    print("routes %d planned; classes %s; full paths %d; obstacles named %d; unwarned %d; direction legs with a path %d; errors %d" % (
        len(planned), counts, full, warned, len(unwarned), drawn_direction, errors))


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    main(args[0], args[1], pictures="--pictures" in sys.argv)
