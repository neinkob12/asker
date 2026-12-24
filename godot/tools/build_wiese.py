#!/usr/bin/env python3
"""Wiesen (Auftrag 67, docs/wiesen.md): lädt die Karten (Poly Haven und ambientCG, alles CC0) und rechnet aus der fertigen Welt, wo Gras wächst.

  python3 godot/tools/build_wiese.py [--cache=/tmp/wiese] [--nur=daten|bilder]     (danach `godot --headless --path godot --import`)

Läuft nach build_world.py (liest assets/world/ground.glb und data/placement.json, ändert sie nicht).

  assets/wiese/farbe.jpg, flaeche.jpg   Sammelbilder 3 x 2: Gras, Klee, magerer Rasen, Erde, Weg, Laub. Farbe; Normale (RG) und Höhe (B), beim Laub Deckung (B)
  assets/wiese/halme.png                acht Halme nebeneinander, blatt.png drei Blätter für Büsche und Hecken (Faktor um 0,5)
  assets/wiese/karte.png                Karte der Welt, 0,5 m je Punkt: R Abstand zum Rand (0 bis 2 m), G Laub, B zertreten, A Weg
  data/wiese.bin                        gzip: "WIE1", Zahl der Kacheln, je Kachel i16 x, i16 z, 512 Byte Bitmaske (64 x 64 zu 0,125 m: hier darf ein
                                        Halm stehen), 3 x 256 Byte (16 x 16 zu 0,5 m: zertreten, Laub, Höhe in halben Zentimetern)
"""
import gzip
import io
import json
import math
import os
import struct
import sys
import urllib.request
import zipfile

import numpy as np
import shapely
from PIL import Image
from scipy import ndimage
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
ROOT = os.path.join(HERE, "..")
OUT = os.path.join(ROOT, "assets", "wiese")
SIZE = 1024
TILE = 8.0
FINE = 64                                   # Punkte je Kachel in der Bitmaske
COARSE = 16
STEP = 0.5
AREA = (-660.0, -330.0, 660.0, 440.0)       # x0, y0, x1, y1 der Kartendaten; z = -y
SOIL_H = 0.165                              # Erde in der Baumscheibe (scripts/greenery.gd)
# (Quelle, Name, Helligkeit im Mittel (linear) oder None = wie im Foto, Buntheit)
LAYERS = [("acg", "Grass004", 0.085, 0.95), ("acg", "Grass007", 0.092, 0.8), ("acg", "Ground003", 0.125, 0.8), ("ph", "forest_ground_05", 0.062, 0.85),
          ("ph", "grass_path_3", 0.19, 0.9), ("acg", "ScatteredLeaves007", 0.12, 0.85)]
# So viel Platz lassen die Halme um Dinge, die auf der Wiese stehen (Halbmesser in m)
CLEAR = {"bollard": 0.14, "bikestand": 0.12, "lantern": 0.16, "litter": 0.3, "litter_park": 0.42, "bench": 0.0, "planterbox": 0.95, "ticket": 0.5, "mailbox": 0.35, "hydrant": 0.2,
         "bin240": 0.45, "column": 0.85, "planter2": 0.7, "planter": 0.7, "glasscont": 1.2, "cabinet": 0.7}
PATH_HALF = 0.95                            # Parkweg (Fußwege aus den Straßendaten), halbe Breite


def to_linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def to_srgb(c):
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(np.maximum(c, 1e-8), 1 / 2.4) - 0.055)


def get(cache, url, name):
    path = os.path.join(cache, name)
    if not os.path.exists(path):
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "asset-fetch/1.0"})) as r, open(path, "wb") as f:
            f.write(r.read())
    return path


def picture(cache, source, name, kind):
    """Ein Bild als Feld 0..1. kind: color, normal, height, opacity."""
    if source == "ph":
        k = {"color": "diff", "normal": "nor_gl", "height": "disp"}[kind]
        im = Image.open(get(cache, f"https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/{name}/{name}_{k}_1k.jpg", f"{name}_{k}.jpg"))
    else:
        k = {"color": "Color", "normal": "NormalGL", "height": "Displacement", "opacity": "Opacity"}[kind]
        with zipfile.ZipFile(get(cache, f"https://ambientcg.com/get?file={name}_1K-JPG.zip", name + ".zip")) as z:
            im = Image.open(io.BytesIO(z.read(f"{name}_1K-JPG_{k}.jpg")))
    a = np.asarray(im.convert("RGB"), np.float32) / 255.0
    return a[:, :, 0] if kind in ("height", "opacity") else a


def pictures(cache):
    farbe = np.zeros((SIZE * 2, SIZE * 3, 3), np.float32)
    flaeche = np.zeros_like(farbe)
    for i, (source, name, mean, chroma) in enumerate(LAYERS):
        lin = to_linear(picture(cache, source, name, "color"))
        grey = lin @ np.array([0.2126, 0.7152, 0.0722], np.float32)
        # Beleuchtung aus dem Foto nehmen: große helle und dunkle Flecken verraten sonst die Wiederholung
        low = ndimage.gaussian_filter(grey, SIZE / 9.0, mode="wrap")
        lin = lin * (0.25 + 0.75 * low.mean() / low)[:, :, None]
        grey = lin @ np.array([0.2126, 0.7152, 0.0722], np.float32)
        lin = grey[:, :, None] + (lin - grey[:, :, None]) * chroma
        if name == "ScatteredLeaves007":
            op = picture(cache, source, name, "opacity")
            m = op > 0.5
            lin *= mean / grey[m].mean()
            lin[~m] = lin[m].mean(axis=0)
            h = op
        else:
            lin *= mean / grey.mean()
            h = picture(cache, source, name, "height")
            lo, hi = np.percentile(h, (2, 98))
            h = np.clip((h - lo) / max(hi - lo, 1e-3), 0, 1)
        nor = picture(cache, source, name, "normal")
        y, x = i // 3 * SIZE, i % 3 * SIZE
        farbe[y:y + SIZE, x:x + SIZE] = np.clip(to_srgb(np.clip(lin, 0, 1)), 0, 1)
        flaeche[y:y + SIZE, x:x + SIZE] = np.dstack([nor[:, :, 0], nor[:, :, 1], h])
        print(f"  {i} {name:20s} Farbe {np.round(lin.mean(axis=(0, 1)), 3)}")
    os.makedirs(OUT, exist_ok=True)
    for name, a in (("farbe", farbe), ("flaeche", flaeche)):
        p = os.path.join(OUT, name + ".jpg")
        Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)).save(p, quality=88, subsampling=0, optimize=True)
        print(" ", os.path.relpath(p, ROOT), os.path.getsize(p) // 1024, "KB")
    strips(cache, "Foliage001", 8, 32, 128, "halme.png")
    strips(cache, "LeafSet024", 3, 64, 128, "blatt.png")


def strips(cache, name, count, w, h, out):
    """Schneidet einzelne Halme oder Blätter aus und zieht sie auf ein Rechteck: Das Netz trägt die Form, das Bild nur Adern und Flecken."""
    col = to_linear(picture(cache, "acg", name, "color"))
    op = picture(cache, "acg", name, "opacity")
    lab, n = ndimage.label(op > 0.5)
    parts = sorted(ndimage.find_objects(lab), key=lambda s: -(s[0].stop - s[0].start) * (s[1].stop - s[1].start))
    parts = [(k, s) for k, s in ((lab[s][lab[s] > 0], s) for s in parts) if s[0].stop - s[0].start > 100][:count]
    sheet = np.zeros((h, w * count, 3), np.float32)
    for i, (_, s) in enumerate(parts):
        rows = np.linspace(s[0].start + 4, s[0].stop - 6, h)
        for j, r in enumerate(rows):
            on = np.nonzero(op[int(r), s[1]] > 0.6)[0]
            if len(on) < 3:
                sheet[j, i * w:(i + 1) * w] = sheet[max(j - 1, 0), i * w:(i + 1) * w]
                continue
            a, b = on[0] + s[1].start, on[-1] + s[1].start
            xs = np.linspace(a + (b - a) * 0.08, b - (b - a) * 0.08, w)
            sheet[j, i * w:(i + 1) * w] = col[int(r), xs.astype(int)]
        cell = sheet[:, i * w:(i + 1) * w]
        cell *= 0.2 / max(float((cell @ np.array([0.2126, 0.7152, 0.0722], np.float32)).mean()), 1e-4)
    grey = (sheet @ np.array([0.2126, 0.7152, 0.0722], np.float32))[:, :, None]
    tint = sheet / sheet.mean(axis=(0, 1)) * 0.5                       # Faktor: Mittel je Kanal 0,5
    tint = 0.5 * tint + 0.5 * (grey / grey.mean() * 0.5)
    Image.fromarray((np.clip(tint, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, out))
    print(" ", out, len(parts), "Teile")


def ground():
    """Oberseiten aus ground.glb: Belag -> Dreiecke (n, 3, 3)."""
    d = open(os.path.join(ROOT, "assets", "world", "ground.glb"), "rb").read()
    n = struct.unpack("<I", d[12:16])[0]
    g, b = json.loads(d[20:20 + n]), d[20 + n + 8:]

    def acc(i):
        a = g["accessors"][i]
        v = g["bufferViews"][a["bufferView"]]
        k = {"VEC3": 3, "SCALAR": 1}[a["type"]]
        return np.frombuffer(b, {5126: "<f4", 5125: "<u4", 5123: "<u2"}[a["componentType"]], a["count"] * k, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, k)
    out = {}
    for m in g["meshes"]:
        for p in m["primitives"]:
            v = acc(p["attributes"]["POSITION"])
            i = acc(p["indices"]).ravel() if "indices" in p else np.arange(len(v))
            t = v[i].reshape(-1, 3, 3)
            q = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
            out.setdefault(g["materials"][p["material"]]["name"], []).append(t[np.abs(q[:, 1]) > 0.9 * np.linalg.norm(q, axis=1)])
    return {k: np.concatenate(v) for k, v in out.items()}


def area_of(tris):
    return unary_union(shapely.make_valid(shapely.polygons(tris[:, :, [0, 2]]))) if len(tris) else Polygon()


def ring(flat):
    pts = [(flat[i], -flat[i + 1]) for i in range(0, len(flat) - 1, 2)]
    return Polygon(pts).buffer(0) if len(pts) > 2 else Polygon()


def data():
    from kiez_data import load_kiez
    tops = ground()
    p = json.load(open(os.path.join(ROOT, "data", "placement.json")))
    benches = os.path.join(ROOT, "data", "park_benches.json")                    # Auftrag 67, tools/park_benches.py
    if os.path.exists(benches):
        p["props"] += json.load(open(benches))["props"]
    bins = os.path.join(ROOT, "data", "litter_bins.json")                        # tools/litter_bins.py
    if os.path.exists(bins):
        b = json.load(open(bins))
        away = {tuple(e) for e in b["weg"]}
        p["props"] = [q for q in p["props"] if q["model"] != "litter" or (q["x"], q["y"]) not in away] + b["props"]
    lawn = area_of(tops["lawn"]).buffer(0.01).buffer(-0.01)
    low = area_of(tops["lawn"][tops["lawn"][:, 0, 1] < 0.1]).buffer(0.02)        # Rasen im Gleis
    # Was auf oder über dem Rasen liegt: Einfassung, Schienen, Pflaster
    cover = unary_union([area_of(t[t[:, 0, 1] > 0.005]) for k, t in tops.items() if k not in ("lawn", "asphalt")])
    grass = lawn.difference(cover.intersection(lawn.buffer(0.5)).buffer(0.001))
    solid = [ring(r) for r in p["footprints"] if r and isinstance(r[0], (int, float))]
    solid += [ring(e[0]) for e in p["solids"] if e[1] < 0.6] + [ring(r) for r in p["gate"].get("fill", [])]
    solid = shapely.STRtree([s for s in solid if not s.is_empty])
    things = [Point(q["x"], -q["y"]).buffer(CLEAR[q["model"]]) for q in p["props"] if CLEAR.get(q["model"], 0.0) > 0.0]
    things += [Point(t["x"], -t["y"]).buffer(0.42) for t in p["trees"]]
    things = shapely.STRtree(things)
    walls = unary_union([solid.geometries[i] for i in solid.query(grass, predicate="intersects")])
    grass = grass.difference(walls.buffer(0.02))
    open_ground = grass
    lines = []
    for r in load_kiez()["roads"]:
        if r["class"] in ("footway", "path", "steps", "cycleway", "pedestrian"):
            q = LineString([(x, -y) for x, y in zip(r["line"][0::2], r["line"][1::2])]).intersection(grass.buffer(1.0))
            if q.length > 4.0:
                lines += [g for g in getattr(q, "geoms", [q]) if g.length > 4.0]
    ways = unary_union(lines)
    path = ways.buffer(PATH_HALF, cap_style="flat").buffer(1.2).buffer(-1.2).intersection(grass)
    grass = grass.difference(path)
    grass = grass.difference(unary_union([things.geometries[i] for i in things.query(grass, predicate="intersects")]))
    # Baumscheiben an der Straße: nackte Erde mit ein paar Halmen
    pits = [Point(t["x"], -t["y"]) for t in p["trees"] if not lawn.contains(Point(t["x"], -t["y"]))]
    pit = unary_union([q.buffer(0.8).difference(q.buffer(0.42)) for q in pits])
    print(f"  Wiese {lawn.area:.0f} m2, davon Gras {grass.area:.0f} m2, Parkwege {path.area:.0f} m2 ({ways.length:.0f} m), {len(pits)} Baumscheiben")

    # Karte der Welt
    x0, z0 = AREA[0], -AREA[3]
    w, h = int((AREA[2] - AREA[0]) / STEP), int((AREA[3] - AREA[1]) / STEP)
    xs, zs = np.meshgrid(x0 + (np.arange(w) + 0.5) * STEP, z0 + (np.arange(h) + 0.5) * STEP)
    px, pz = xs.ravel(), zs.ravel()
    near = shapely.buffer(open_ground, 1.5)
    shapely.prepare(near)
    on = shapely.contains_xy(near, px, pz)
    pts = shapely.points(px[on], pz[on])
    img = np.zeros((h * w, 4), np.float32)
    edge = open_ground.boundary
    shapely.prepare(edge)
    shapely.prepare(open_ground)
    inside = shapely.contains_xy(open_ground, px[on], pz[on])
    tree = shapely.STRtree(list(shapely.get_parts(shapely.segmentize(edge, 4.0))))
    d = shapely.distance(pts, tree.geometries[tree.nearest(pts)])
    img[on, 0] = np.where(inside, np.clip(d / 2.0, 0, 1), 0.0)
    leaves = np.zeros(w * h, np.float32)
    worn = np.zeros(w * h, np.float32)

    def splat(field, x, z, r, val, power=1.0):
        i0, i1 = max(int((x - r - x0) / STEP), 0), min(int((x + r - x0) / STEP) + 2, w)
        j0, j1 = max(int((z - r - z0) / STEP), 0), min(int((z + r - z0) / STEP) + 2, h)
        if i0 >= i1 or j0 >= j1:
            return
        q = np.hypot(xs[j0:j1, i0:i1] - x, zs[j0:j1, i0:i1] - z)
        f = field.reshape(h, w)[j0:j1, i0:i1]
        np.maximum(f, val * np.clip(1.0 - q / r, 0, 1) ** power, out=f)
    for t in p["trees"]:
        splat(leaves, t["x"], -t["y"], 1.2 + t["height"] * 0.42, 1.0, 0.8)
        splat(worn, t["x"], -t["y"], 1.5, 0.75)
    for q in p["props"]:
        if q["model"].startswith("bench_grid"):                        # die Mulde vor der Bank, wo die Füße stehen
            for v in (-0.5, 0.0, 0.5):
                fx, fy = math.cos(q["yaw"]), math.sin(q["yaw"])
                splat(worn, q["x"] + fx * 0.6 - fy * v, -(q["y"] + fy * 0.6 + fx * v), 1.1, 1.0, 0.6)
        elif q["model"] in ("bench", "litter", "litter_park", "ticket", "bikestand"):
            splat(worn, q["x"], -q["y"], 1.9 if q["model"] == "bench" else 1.2, 1.0 if q["model"] == "bench" else 0.7)
    if lines:
        wt = shapely.STRtree(lines)
        dw = shapely.distance(pts, wt.geometries[wt.nearest(pts)])
        img[on, 3] = np.clip((PATH_HALF + 0.35 - dw) / 0.7, 0, 1)
        worn[on] = np.maximum(worn[on], np.clip(1.0 - (dw - PATH_HALF) / 1.3, 0, 1) * 0.7)
    img[:, 1], img[:, 2] = leaves, worn
    img = img.reshape(h, w, 4)
    img[~on.reshape(h, w)] = 0.0
    byte = (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(byte, "RGBA").save(os.path.join(OUT, "karte.png"), optimize=True)
    print("  karte.png", w, "x", h, os.path.getsize(os.path.join(OUT, "karte.png")) // 1024, "KB")

    # Kacheln
    half = TILE / FINE / 2 * math.sqrt(2) + 0.004                    # der ganze Punkt liegt im Gras, nicht nur seine Mitte
    may = unary_union([grass.buffer(-half), pit.buffer(-half)])
    parts = shapely.STRtree(list(getattr(may, "geoms", [may])))
    keys = set()
    for g in parts.geometries:
        a, b, c, e = g.bounds
        for i in range(math.floor(a / TILE), math.floor(c / TILE) + 1):
            for j in range(math.floor(b / TILE), math.floor(e / TILE) + 1):
                keys.add((i, j))
    f = (np.arange(FINE) + 0.5) * TILE / FINE
    c = (np.arange(COARSE) + 0.5) * TILE / COARSE
    body, count, cells = bytearray(), 0, 0
    for i, j in sorted(keys):
        tile = shapely.box(i * TILE, j * TILE, (i + 1) * TILE, (j + 1) * TILE)
        here = shapely.intersection(unary_union([parts.geometries[k] for k in parts.query(tile)]), tile)
        if here.is_empty:
            continue
        gx, gz = np.meshgrid(i * TILE + f, j * TILE + f)
        m = shapely.contains_xy(here, gx.ravel(), gz.ravel())
        if not m.any():
            continue
        cx, cz = np.meshgrid(i * TILE + c, j * TILE + c)
        ii, jj = np.clip(((cx - x0) / STEP).astype(int), 0, w - 1), np.clip(((cz - z0) / STEP).astype(int), 0, h - 1)
        wo, le = np.zeros((COARSE, COARSE), np.uint8), np.zeros((COARSE, COARSE), np.uint8)
        wo[:], le[:] = byte[jj, ii, 2], byte[jj, ii, 1]
        ht = np.full(COARSE * COARSE, 0.16)
        if low.intersects(tile):
            q = shapely.contains_xy(low.buffer(0.3), cx.ravel(), cz.ravel())
            ht[q] = 0.015
        for q in pits:
            if tile.distance(q) < 1.5:
                k = np.hypot(cx.ravel() - q.x, cz.ravel() - q.y) < 1.35
                ht[k] = SOIL_H
                wo.ravel()[k], le.ravel()[k] = 200, 200
        body += struct.pack("<hh", i, j) + np.packbits(m, bitorder="little").tobytes() + wo.tobytes() + le.tobytes() + (ht * 200 + 0.5).astype(np.uint8).tobytes()
        count += 1
        cells += int(m.sum())
    raw = b"WIE1" + struct.pack("<I", count) + bytes(body)
    path_out = os.path.join(ROOT, "data", "wiese.bin")
    with open(path_out, "wb") as fh:
        fh.write(struct.pack("<I", len(raw)) + gzip.compress(raw, 9, mtime=0))
    print(f"  wiese.bin: {count} Kacheln, {cells * (TILE / FINE) ** 2:.0f} m2 für Halme, {os.path.getsize(path_out) // 1024} KB")


def main():
    cache = next((a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("--cache=")), "/tmp/wiese")
    only = next((a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("--nur=")), "")
    os.makedirs(cache, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    if only != "daten":
        pictures(cache)
    if only != "bilder":
        data()


if __name__ == "__main__":
    main()
