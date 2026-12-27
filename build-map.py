#!/usr/bin/env python3
"""Draws map/land.svg and map/borders.svg from DWD's open geodata (borders of
the German states, GeoBasis-DE / BKG). Only needed to redraw the map."""
import json, math, os, urllib.request

# The part of the world on the map, in Web Mercator metres; same as in Model.js
WEST, SOUTH, EAST, NORTH = 600000, 5950000, 1720000, 7390000
URL = ("https://maps.dwd.de/geoserver/dwd/wfs?service=WFS&version=2.0.0&request=GetFeature"
       "&typeNames=dwd:Warngebiete_Bundeslaender&outputFormat=application/json&srsName=EPSG:4326")

def project(lon, lat):
    r = 6378137
    return ((math.radians(lon) * r - WEST) / 1000,
            (NORTH - r * math.log(math.tan(math.pi / 4 + math.radians(lat) / 2))) / 1000)

def path(ring):
    points = [project(*p[:2]) for p in ring]
    kept = [points[0]]
    for p in points[1:]:
        if math.dist(p, kept[-1]) >= 1.2: kept.append(p)
    return "M" + " ".join(f"{x:.1f},{y:.1f}" for x, y in kept) + "Z" if len(kept) > 3 else ""

with urllib.request.urlopen(URL, timeout=30) as answer:
    states = json.load(answer)["features"]
def polygons(shape):
    return [shape["coordinates"]] if shape["type"] == "Polygon" else shape["coordinates"]
d = "".join(path(ring) for s in states for polygon in polygons(s["geometry"]) for ring in polygon)
here = os.path.join(os.path.dirname(os.path.abspath(__file__)), "map")
os.makedirs(here, exist_ok=True)
size = f'viewBox="0 0 {(EAST - WEST) // 1000} {(NORTH - SOUTH) // 1000}" width="{(EAST - WEST) // 1000}" height="{(NORTH - SOUTH) // 1000}"'
for name, look in (("land", 'fill="#fff"'), ("borders", 'fill="none" stroke="#fff" stroke-width="1.8" stroke-linejoin="round"')):
    with open(os.path.join(here, name + ".svg"), "w") as f:
        f.write(f'<svg xmlns="http://www.w3.org/2000/svg" {size}><!-- GeoBasis-DE / BKG 2021 (modified), via DWD --><path {look} d="{d}"/></svg>\n')
