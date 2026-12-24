"""Dächer aus den senkrechten Luftbildern der Stadt Köln (True Orthophotos 2022, 7,5 cm): Farbe und Deckung je Hausteil (docs/strassenfotos.md).

  python3 tools/aerial.py laden       35 Kacheln in den Zwischenspeicher außerhalb des Repos (der Server bricht oft ab, es wird wiederholt)
  python3 tools/aerial.py daecher     schreibt tools/kiez/<name>-daecher.json: je Hausteil Farbe und Deckung (ziegel, schiefer, metall, kies, dunkel, gruen)
  --ordner=…  (sonst ~/.cache/koeln-luftbild)

Nur Messwerte kommen ins Repo, nie die Bilder. Quelle: Stadt Köln, Luftbilder 2022.
"""
from __future__ import annotations

import json
import math
import sys
import time
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).parent))
import geo_sources as geo  # noqa: E402

OPTS = dict(a[2:].split("=", 1) for a in sys.argv[1:] if a.startswith("--") and "=" in a)
WORK = Path(OPTS.get("ordner", Path.home() / ".cache" / "koeln-luftbild"))
KIEZ = Path(__file__).resolve().parent / "kiez"
SERVICE = "https://geoportal.stadt-koeln.de/arcgis/rest/services/luftbilder/luftbild_2022/ImageServer/exportImage?"
SIDE, PPM = 200, 10                 # Kachel in Metern, Pixel je Meter
EDGE = 0.7                          # so weit bleibt die Messung vom Rand weg (Rinne, Nachbar, Schatten der Brandwand)


def utm(lon, lat):
    """ETRS89 / UTM 32N (EPSG:25832), auf Zentimeter genau."""
    a, f, k0 = 6378137.0, 1 / 298.257222101, 0.9996
    e2 = f * (2 - f)
    ep = e2 / (1 - e2)
    p, q = math.radians(lat), math.radians(lon - 9)
    n, t, c, b = a / math.sqrt(1 - e2 * math.sin(p) ** 2), math.tan(p) ** 2, ep * math.cos(p) ** 2, q * math.cos(p)
    m = a * ((1 - e2 / 4 - 3 * e2 ** 2 / 64 - 5 * e2 ** 3 / 256) * p - (3 * e2 / 8 + 3 * e2 ** 2 / 32 + 45 * e2 ** 3 / 1024) * math.sin(2 * p)
             + (15 * e2 ** 2 / 256 + 45 * e2 ** 3 / 1024) * math.sin(4 * p) - (35 * e2 ** 3 / 3072) * math.sin(6 * p))
    east = 500000 + k0 * n * (b + (1 - t + c) * b ** 3 / 6 + (5 - 18 * t + t * t + 72 * c - 58 * ep) * b ** 5 / 120)
    return east, k0 * (m + n * math.tan(p) * (b * b / 2 + (5 - t + 9 * c + 4 * c * c) * b ** 4 / 24 + (61 - 58 * t + t * t + 600 * c - 330 * ep) * b ** 6 / 720))


class Picture:
    """Das Luftbild im Ortsrahmen des Spiels (x nach Osten, y nach Norden, Meter)."""

    def __init__(self, area):
        self.frame = geo.Frame()
        c = [utm(*self.frame.to_deg(x, y)) for x in (area[0] - 20, area[2] + 20) for y in (area[1] - 20, area[3] + 20)]
        self.e0, self.n0 = (math.floor(min(p[k] for p in c)) for k in (0, 1))
        self.ni, self.nj = (math.ceil((max(p[k] for p in c) - o) / SIDE) for k, o in ((0, self.e0), (1, self.n0)))
        self.tiles = {}

    def fetch(self, job):
        path = WORK / f"{self.e0 + job[0] * SIDE}_{self.n0 + job[1] * SIDE}.jpg"
        if path.exists():
            return True
        e, n = self.e0 + job[0] * SIDE, self.n0 + job[1] * SIDE
        query = dict(bbox=f"{e},{n},{e + SIDE},{n + SIDE}", bboxSR=25832, imageSR=25832, size=f"{SIDE * PPM},{SIDE * PPM}", format="jpg", compressionQuality=88, f="image")
        url = SERVICE + urllib.parse.urlencode(query)
        for _ in range(25):
            try:
                data = urllib.request.urlopen(urllib.request.Request(url, headers=geo._headers(url)), timeout=40).read()
                if data[:2] == b"\xff\xd8":
                    path.write_bytes(data)
                    return True
            except OSError:
                pass
            time.sleep(1)
        return False

    def pixel(self, x, y):
        e, n = utm(*self.frame.to_deg(x, y))
        return (e - self.e0) * PPM, (self.nj * SIDE - (n - self.n0)) * PPM

    def crop(self, x0, y0, x1, y1):
        """Ausschnitt in Bildpunkten."""
        x0, y0, x1, y1 = (int(v) for v in (x0, y0, x1, y1))
        out, s = Image.new("RGB", (x1 - x0, y1 - y0)), SIDE * PPM
        for i in range(x0 // s, x1 // s + 1):
            for j in range(y0 // s, y1 // s + 1):
                key = (i, self.nj - 1 - j)
                if key not in self.tiles:
                    path = WORK / f"{self.e0 + key[0] * SIDE}_{self.n0 + key[1] * SIDE}.jpg"
                    self.tiles[key] = Image.open(path).convert("RGB") if path.exists() else None
                if self.tiles[key] is not None:
                    out.paste(self.tiles[key], (i * s - x0, j * s - y0))
        return out

    def inside(self, poly):
        """Farben aller Bildpunkte in der Fläche (n, 3)."""
        ring = [self.pixel(x, y) for x, y in poly.exterior.coords]
        x0, y0 = min(p[0] for p in ring) - 1, min(p[1] for p in ring) - 1
        im = self.crop(x0, y0, max(p[0] for p in ring) + 2, max(p[1] for p in ring) + 2)
        mask = Image.new("L", im.size)
        d = ImageDraw.Draw(mask)
        d.polygon([(px - int(x0), py - int(y0)) for px, py in ring], fill=255)
        for hole in poly.interiors:
            d.polygon([(px - int(x0), py - int(y0)) for px, py in (self.pixel(*c) for c in hole.coords)], fill=0)
        return np.asarray(im, np.float32)[np.asarray(mask) > 0]


def cover_of(px, sloped):
    """(Farbe, Deckung, Anteil Grün) aus den Bildpunkten eines Dachs. Schatten und Lichter zählen nicht."""
    light = px.mean(1)
    green = float(((px[:, 1] > px[:, 0] + 6) & (px[:, 1] > px[:, 2] + 12)).mean())
    leaf = (px[:, 1] > px[:, 0] + 6) & (px[:, 1] > px[:, 2] + 12)
    if 0.1 < green < 0.9 and sloped:
        px = px[~leaf]                                   # Baumkronen über dem Dach
        light = px.mean(1)
    lo, hi = np.percentile(light, (35, 90))
    c = np.median(px[(light >= lo) & (light <= hi)], axis=0)
    if c.mean() < 78:                                    # ganz im Schatten: Himmelsblau herausrechnen und aufhellen
        c = np.array([c[0] * 2.6, c[1] * 2.05, c[2] * 1.35])
        c = c.mean() + (c - c.mean()) * 0.4
    red, warm = c[0] - c[2], c[0] / max(c[2], 1.0)
    if green > 0.45:
        kind = "gruen"
    elif sloped:
        kind = "ziegel" if red > 22 and warm > 1.22 else "metall" if c.mean() > 172 else "schiefer"
    else:
        kind = "ziegel" if red > 40 else "kies" if c.mean() > 128 else "dunkel"
    return c, kind, green


def hexed(c):
    return "#%02x%02x%02x" % tuple(int(v) for v in c)


def daecher(name="suedstadt"):
    import build_world as bw
    from kiez_data import AREA
    from shapely.geometry import Point, Polygon
    from shapely.strtree import STRtree
    book = json.loads((KIEZ / f"{name}-haeuser.json").read_text(encoding="utf-8"))["haeuser"]
    data = bw.load_kiez(name)
    data["buildings"] = [b for b in data["buildings"] if not bw.to_poly(b).contains(Point(-4.5, -62.5))]
    bw.build_buildings(data, {"Severinstorburg"}, plan_only=True)
    import house_known
    plans, pic = bw.BUILD_EXTRAS["houses"][1], Picture(AREA)
    tree, out = STRtree([Point(b["x"], b["y"]) for b in book]), []
    for h in plans:
        c = h.part.representative_point()
        near = [book[i] for i in tree.query(c, "dwithin", 0.3)]
        inner = h.part.buffer(-EDGE)
        if inner.is_empty or inner.area < 3:
            inner = h.part
        px = np.concatenate([pic.inside(p) for p in bw.polygons(inner)])
        px = px[px.sum(1) > 0]
        if len(px) < 200:
            continue
        shape = house_known.adapt(h, near[0], {})[0] if near and not h.kiosk else h
        row = {"x": round(c.x, 1), "y": round(c.y, 1)}
        flat = None
        if shape.use_gable:                              # die Schräge und den flachen Anbau dahinter getrennt messen
            a, o = shape.d * 400.0, shape.nrm * shape.half_w
            band = Polygon([tuple(shape.centre + s * a + t * o) for s, t in ((1, 1), (-1, 1), (-1, -1), (1, -1))])
            steep, flat = inner.intersection(band), inner.difference(band)
            if steep.area > 3:
                px = np.concatenate([pic.inside(p) for p in bw.polygons(steep)])
            flat = np.concatenate([pic.inside(p) for p in bw.polygons(flat)]) if flat.area > 6 else None
        rgb, kind, green = cover_of(px, shape.use_gable or shape.mansard is not None)
        row |= {"farbe": hexed(rgb), "deckung": kind}
        if flat is not None and len(flat) > 200:
            row["flach"] = hexed(cover_of(flat, False)[0])
        out.append(row)
    head = {"source": "Gemessen in den Luftbildern 2022 der Stadt Köln (True Orthophoto), Bilder nicht im Repo (docs/strassenfotos.md)"}
    (KIEZ / f"{name}-daecher.json").write_text(json.dumps(head, ensure_ascii=False)[:-1] + ',\n"daecher":[\n' + ",\n".join(json.dumps(r, separators=(",", ":")) for r in out) + "\n]}\n", encoding="utf-8")
    import collections
    print(len(out), "von", len(plans), "Dächern:", dict(collections.Counter(r["deckung"] for r in out)))


def main():
    step = sys.argv[1] if len(sys.argv) > 1 else ""
    if step == "laden":
        from kiez_data import AREA
        WORK.mkdir(parents=True, exist_ok=True)
        pic = Picture(AREA)
        jobs = [(i, j) for i in range(pic.ni) for j in range(pic.nj)]
        with ThreadPoolExecutor(3) as pool:
            print(sum(pool.map(pic.fetch, jobs)), "von", len(jobs), "Kacheln")
    elif step == "daecher":
        daecher(OPTS.get("name", "suedstadt"))
    else:
        raise SystemExit(__doc__)


if __name__ == "__main__":
    main()
