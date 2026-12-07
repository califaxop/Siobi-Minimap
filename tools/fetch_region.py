"""Download (into the cache) the root and obj0 terrain files for a region's tiles."""
import json, sys, adt
region = json.load(open(sys.argv[1]))
wdt = adt.maid(open(region["wdt"], "rb").read())
x0, x1, y0, y1 = region["bbox"]
txs = range(int((adt.ORIGIN - y1) // adt.TILE), int((adt.ORIGIN - y0) // adt.TILE) + 1)
tys = range(int((adt.ORIGIN - x1) // adt.TILE), int((adt.ORIGIN - x0) // adt.TILE) + 1)
n = 0
for ty in tys:
    for tx in txs:
        ids = wdt.get((tx, ty))
        if not ids: continue
        adt.fetch(ids[0]); adt.fetch(ids[1]); n += 1
print("tiles", n)
