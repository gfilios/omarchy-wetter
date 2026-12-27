#!/usr/bin/env python3
"""Makes map/map.json: borders, rivers, lakes and towns of Germany, from the open
data of the Federal Agency for Cartography (BKG). Only needed to redraw the map."""
import json, math, os, urllib.parse, urllib.request
from concurrent.futures import ThreadPoolExecutor

# The part of the world on the map, in Web Mercator metres; same as in Model.js
WEST, SOUTH, EAST, NORTH = 600000, 5950000, 1720000, 7390000
FAR, NEAR = 0.9, 0.2      # detail to keep in the whole map and close up, in kilometres

def fetch(service, layer, where="", fields=""):
    query = {"service": "WFS", "version": "2.0.0", "request": "GetFeature", "typeNames": f"{service}:{layer}",
             "outputFormat": "application/json", "srsName": "EPSG:4326"}
    if where: query["cql_filter"] = where
    if fields: query["propertyName"] = fields
    url = f"https://sgx.geodatenzentrum.de/wfs_{service}?" + urllib.parse.urlencode(query)
    with urllib.request.urlopen(url, timeout=90) as answer:
        return json.load(answer)["features"]

def project(lon, lat):
    r = 6378137
    return ((math.radians(lon) * r - WEST) / 1000,
            (NORTH - r * math.log(math.tan(math.pi / 4 + math.radians(lat) / 2))) / 1000)

def simplify(points, fine):
    """Douglas-Peucker"""
    keep, stack = {0, len(points) - 1}, [(0, len(points) - 1)]
    while stack:
        a, b = stack.pop()
        (ax, ay), (bx, by) = points[a], points[b]
        dx, dy = bx - ax, by - ay
        length = math.hypot(dx, dy)
        far, at = 0, None
        for i in range(a + 1, b):
            x, y = points[i]
            d = abs(dx * (y - ay) - dy * (x - ax)) / length if length else math.hypot(x - ax, y - ay)
            if d > far: far, at = d, i
        if far > fine:
            keep.add(at)
            stack += [(a, at), (at, b)]
    return [points[i] for i in sorted(keep)]

def join(lines):
    """Chains pieces that meet, so they simplify and draw as one line."""
    ends, lines = {}, [list(l) for l in lines if len(l) > 1]
    for i, l in enumerate(lines):
        for p in (l[0], l[-1]): ends.setdefault(p, []).append(i)
    used, out = set(), []
    for i, l in enumerate(lines):
        if i in used: continue
        used.add(i)
        for _ in range(2):
            while len(ends[l[-1]]) == 2:
                j = next((j for j in ends[l[-1]] if j not in used), None)
                if j is None: break
                used.add(j)
                l += lines[j][1:] if lines[j][0] == l[-1] else lines[j][-2::-1]
            l.reverse()
        out.append(l)
    return out

def parts(feature):
    g = feature["geometry"]
    c = g["coordinates"]
    lines = {"LineString": [c], "MultiLineString": c, "Polygon": c, "MultiPolygon": [r for p in c for r in p]}[g["type"]]
    return [[project(*p[:2]) for p in line] for line in lines]

def path(lines, fine, close=False):
    out = []
    for l in lines:
        s = simplify(l, fine)
        if close and len(s) < 4: continue
        out.append("M" + " ".join(f"{x:.1f},{y:.1f}" for x, y in s) + ("Z" if close else ""))
    return "".join(out)

def length(l): return sum(math.dist(a, b) for a, b in zip(l, l[1:]))
def area(l): return abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(l, l[1:] + l[:1]))) / 2

with ThreadPoolExecutor(3) as pool:
    lines = pool.submit(fetch, "vg250", "vg250_li", "agz=2 AND rdg=1 AND gmk=0")
    state = pool.submit(fetch, "vg250", "vg250_sta", "gf=4")
    rivers = pool.submit(fetch, "dlm1000", "objart_44004_l", "brg>=42")
    water = pool.submit(fetch, "dlm1000", "objart_44001_f")
    lakes = pool.submit(fetch, "dlm1000", "objart_44006_f")
    towns = pool.submit(fetch, "vg250", "vg250_pk")
    people = pool.submit(fetch, "vg250-ew", "vg250_gem", "", "ars,ewz")
lines, state, rivers, water, lakes, towns, people = (f.result() for f in (lines, state, rivers, water, lakes, towns, people))

# Between the states and on land only; the outline of the country and the coast
# come with the land itself
borders = join([p for f in lines for p in parts(f)])
big = [f for f in rivers if f["properties"]["brg"] >= 125]
small = [f for f in rivers if f["properties"]["brg"] < 125]
size = {}
for f in people:
    p = f["properties"]
    size[p["ars"]] = max(size.get(p["ars"], 0), p["ewz"] or 0)

# Names along the large rivers, one possible place every 12 kilometres
names = {}
for f in big + water:       # wide rivers are areas, the others lines
    name = f["properties"]["nam"]
    if name: names.setdefault(name, []).extend(parts(f))
labels = []
for name, pieces in sorted(names.items()):
    pieces = join(pieces)
    if sum(map(length, pieces)) < 60: continue
    spots = []
    for l in pieces:
        for p in l:
            if all(math.dist(p, s) > 12 for s in spots): spots.append(p)
    labels.append([name] + [[round(x, 1), round(y, 1)] for x, y in spots])

places = []
for f in towns:
    p = f["properties"]
    people_here = size.get(p["ars"], 0)
    if people_here >= 5000:
        x, y = project(*f["geometry"]["coordinates"][:2])
        places.append([p["gen"].split(",")[0], round(x, 1), round(y, 1), people_here])
places.sort(key=lambda p: -p[3])

land = [p for f in state for p in parts(f)]
rivers = join([p for f in big for p in parts(f)])
streams = join([p for f in small for p in parts(f)])
wide = [p for f in water for p in parts(f)]
lakes = [p for f in lakes for p in parts(f)]
result = {
    "far": {"land": path([l for l in land if area(l) > 6], FAR, True), "borders": path([l for l in borders if length(l) > 8], FAR),
            "rivers": path([l for l in rivers if length(l) > 15], FAR) + path([l for l in wide if area(l) > 4], 0.5, True),
            "lakes": path([l for l in lakes if area(l) > 25], 0.5, True)},
    "near": {"land": path([l for l in land if area(l) > 0.2], NEAR, True), "borders": path(borders, NEAR),
             "rivers": path([l for l in rivers if length(l) > 1], NEAR), "wide": path(wide, 0.1, True),
             "streams": path([l for l in streams if length(l) > 4], NEAR), "lakes": path([l for l in lakes if area(l) > 0.6], NEAR, True)},
    "riverNames": labels, "towns": places,
}
here = os.path.join(os.path.dirname(os.path.abspath(__file__)), "map")
os.makedirs(here, exist_ok=True)
with open(os.path.join(here, "map.json"), "w") as f:
    json.dump(result, f, ensure_ascii=False, separators=(",", ":"))
for level in ("far", "near"): print(level, {k: len(v) for k, v in result[level].items()})
print(len(places), "towns;", ", ".join(l[0] for l in labels))
