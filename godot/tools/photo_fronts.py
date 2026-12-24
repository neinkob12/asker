"""Hausfronten aus freien 360°-Straßenfotos gerade herausrechnen (Auftrag 66, docs/strassenfotos.md): zum Ablesen, nie als Textur.

Mapillary kennt Lage und Drehung jeder Aufnahme, Geobasis NRW jede Hauswand. Damit lässt sich jede Front entzerren und mit der amtlichen Adresse
beschriften. Die Lage der Aufnahme stimmt auf etwa 5 m; `lage` schiebt sie zurecht, bis die Dachlinie am Himmel zu den amtlichen Dachhöhen passt.

  python3 tools/photo_fronts.py laden            Fotos holen (nur in den Zwischenspeicher außerhalb des Repos)
  python3 tools/photo_fronts.py lage             Lage aller geladenen Fotos ausrichten (rund 0,4 s je Foto auf drei Kernen)
  python3 tools/photo_fronts.py boegen           Bilderbögen: je Haus zwei Ansichten, rot das Haus, blau die Nachbarn mit Nummer
  --rest=1        nur Häuser, die noch niemand abgelesen hat: auch schräge, ferne und gewöhnliche Fotos, je Haus bis zu drei Blicke;
                  Hausteile ohne amtliche Nummer heißen nach ihrer Lage „@x,y“ (so stehen sie auch in der Handdatei)
  --ordner=…  (sonst ~/.cache/koeln-fronten)  --je=3 (so viele Fotos je Front laden)  --von=0 --bis=999 (Bögen)

Fotos sind CC BY-SA 4.0 (Mapillary-Mitwirkende) und bleiben draußen: keine Bilder ins Repo, keine Gesichter, Kennzeichen oder Namen übernehmen.
Abgelesen wird von Hand nach tools/kiez/<name>-gesehen.json. Braucht numpy, scipy, shapely, Pillow.
"""
from __future__ import annotations

import collections
import io
import json
import math
import os
import sys
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from multiprocessing import Pool
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import maximum_filter1d, median_filter
from shapely.geometry import Point
from shapely.strtree import STRtree

sys.path.insert(0, str(Path(__file__).parent))
import geo_sources as geo  # noqa: E402
import photo_index as index  # noqa: E402
from kiez_data import AREA  # noqa: E402

OPTS = dict(a[2:].split("=", 1) for a in sys.argv[1:] if a.startswith("--") and "=" in a)
WORK = Path(OPTS.get("ordner", Path.home() / ".cache" / "koeln-fronten"))
CAM_PANO, CAM_PHONE = 2.4, 1.9      # Höhe der Kamera über der Straße
BINS = 720                          # Dachlinie: ein Wert je halbes Grad
SHIFT = np.arange(-8, 9)            # so viele Meter darf die Lage danebenliegen
TURN = np.arange(-14, 15)           # so viele halbe Grad die Blickrichtung
WINDOW = 20.0                       # Aufnahmen, die so viele Sekunden auseinanderliegen, teilen sich fast denselben GPS-Fehler
FAR = 38.0
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
RED, BLUE = (255, 40, 40), (90, 220, 255)


# ------------------------------------------------------------------------------------------------------------------------ Welt

class Place:
    def __init__(self):
        frame = geo.Frame()
        self.parts = geo.buildings(frame, AREA)
        self.town = index.Town(self.parts, geo.osm(frame, AREA))
        self.photos = {p["id"]: p for p in geo.mapillary(frame, AREA) if p["rot"]}
        self.fronts = [f for f in self.town.fronts() if AREA[0] <= f["x"] <= AREA[2] and AREA[1] <= f["y"] <= AREA[3]]

    def look(self, photos, far):
        """Je Front die Fotos, die sie zeigen: [(Güte, Foto)], das beste zuerst."""
        tree = STRtree([Point(p["x"], p["y"]) for p in photos])
        for f in self.fronts:
            hits = []
            for i in tree.query(Point(f["x"], f["y"]).buffer(far)):
                p = photos[i]
                s = index.sees(p, f["x"], f["y"], f["nx"], f["ny"])
                if s and self.town.free(p["x"], p["y"], f["x"] + f["nx"] * 0.3, f["y"] + f["ny"] * 0.3):
                    sharp = min(1.0, p.get("sharp", 0.4) / 0.5) ** 2 * min(1.0, math.hypot(p["x"] - f["x"], p["y"] - f["y"]) / 8.0)
                    hits.append((s * sharp * (1.0 if p["pano"] else 0.35), p))
            yield f, sorted(hits, key=lambda h: -h[0])

    def roof_points(self):
        out = []
        for b in self.parts:
            for r in b["roofs"]:
                for p, q in zip(r, r[1:] + r[:1]):
                    p, q = np.array(p), np.array(q)
                    n = max(1, int(np.linalg.norm(q - p) / 0.3))
                    out.append(p + (q - p) * (np.arange(n)[:, None] / n))
        pts = np.concatenate(out).astype(np.float32)
        return pts[pts[:, 2] > 3.0]


# ----------------------------------------------------------------------------------------------------------------------- Fotos

def fetch(job):
    pid, pano = job
    path = WORK / "fotos" / f"{pid}.jpg"
    if path.exists():
        return True
    for _ in range(3):
        try:
            head = urllib.request.Request(f"{geo.MAPILLARY}/{pid}?fields=thumb_original_url", headers=geo._headers(geo.MAPILLARY))
            url = json.loads(urllib.request.urlopen(head, timeout=60).read())["thumb_original_url"]
            im = Image.open(io.BytesIO(urllib.request.urlopen(url, timeout=120).read())).convert("RGB")
            if pano:
                im = im.resize((5760, 2880), Image.BILINEAR)
            im.save(path.with_suffix(".teil"), format="JPEG", quality=88)
            path.with_suffix(".teil").replace(path)
            return True
        except (OSError, KeyError, ValueError):
            continue
    return False


def pixels(pid):
    return np.asarray(Image.open(WORK / "fotos" / f"{pid}.jpg").convert("RGB"), dtype=np.float32)


def turn(r):
    """Drehung aus dem Achsenwinkel von Mapillary (Welt: Osten, Norden, oben; Kamera: rechts, unten, vorn)."""
    r = np.array(r, float)
    t = np.linalg.norm(r)
    if t < 1e-9:
        return np.eye(3)
    k = r / t
    m = np.array([[0, -k[2], k[1]], [k[2], 0, -k[0]], [-k[1], k[0], 0]])
    return np.eye(3) + math.sin(t) * m + (1 - math.cos(t)) * m @ m


def on_sphere(v, shape):
    lon, lat = np.arctan2(v[..., 0], v[..., 2]), np.arctan2(-v[..., 1], np.hypot(v[..., 0], v[..., 2]))
    return ((lon / (2 * math.pi) + 0.5) * shape[1]) % shape[1], np.clip((0.5 - lat / math.pi) * shape[0], 0, shape[0] - 1.01)


# ------------------------------------------------------------------------------------------------------------------------ Lage

def skyline(a, p, rows=200, top=80):
    """Höhenwinkel der Dachkante am Himmel, je halbes Grad, und wo sie gilt (nicht hinter Bäumen)."""
    az, el = (np.arange(BINS) + 0.5) / BINS * 2 * math.pi, np.radians(top * (1 - (np.arange(rows) + 0.5) / rows))
    az, el = np.meshgrid(az, el)
    px, py = on_sphere(np.stack([np.sin(az) * np.cos(el), np.cos(az) * np.cos(el), np.sin(el)], -1) @ turn(p["rot"]).T, a.shape)
    u = a[py.astype(int), px.astype(int)]
    r, g, b, light = u[..., 0], u[..., 1], u[..., 2], u.mean(-1)
    sky = ((b > r + 12) & (b > g - 2) & (light > 70)) | ((light > 165) & (np.abs(b - r) < 28) & (b >= r - 6))
    sky &= np.abs(np.diff(light, axis=0, prepend=light[:1])) < 26
    bad = median_filter((~sky).astype(np.uint8), size=(3, 5)) > 0
    run = np.lib.stride_tricks.sliding_window_view(np.pad(bad, ((0, 4), (0, 0))), 5, axis=0).sum(-1) >= 5
    line = median_filter(top * (1 - np.where(run.any(0), run.argmax(0), rows - 1) / rows), size=7, mode="wrap")
    row = ((1 - line / top) * rows).astype(int)
    green = np.zeros(BINS)
    for c in range(BINS):
        s = u[row[c] + 2:row[c] + 16, c]
        if len(s) > 4:
            m = s.mean(0)
            green[c] = m[1] > m[0] + 3 and m[1] > m[2] + 6
    return line, (median_filter(green, 9, mode="wrap") < 0.5) & (line > 3) & (line < 74)


def roofline(x, y, pts):
    d = pts - np.array([x, y, CAM_PANO], np.float32)
    r = np.hypot(d[:, 0], d[:, 1])
    d, r = d[r > 1.5], r[r > 1.5]
    out = np.zeros(BINS)
    np.maximum.at(out, ((np.degrees(np.arctan2(d[:, 0], d[:, 1])) % 360) * BINS / 360).astype(int) % BINS, np.degrees(np.arctan2(d[:, 2], r)))
    return maximum_filter1d(out, 3, mode="wrap")


def cost_map(job):
    """Abweichung der Dachlinie für jede Verschiebung und Drehung."""
    p, pts = job
    a = pixels(p["id"])
    line, ok = skyline(a, p)
    m = np.zeros((len(SHIFT), len(SHIFT), len(TURN)), np.float32)
    rolled = (np.arange(BINS)[None] - TURN[:, None]) % BINS
    for u, dx in enumerate(SHIFT):
        for v, dy in enumerate(SHIFT):
            e = np.minimum(np.abs(roofline(p["x"] + dx, p["y"] + dy, pts)[rolled] - line[None]), 4)
            m[u, v] = (e * ok).sum(1) / max(ok.sum(), 1)
    band = a[int(a.shape[0] * 0.25):int(a.shape[0] * 0.47)].mean(-1)
    sharp = float(np.percentile(np.abs(np.diff(band, axis=1)), 97) / (band.std() + 5))
    np.savez_compressed(WORK / "karten" / f"{p['id']}.npz", m=m, n=int(ok.sum()), sharp=sharp)


def _peak(s, c):
    if not 0 < c < len(s) - 1:
        return float(c)
    bend = s[c - 1] - 2 * s[c] + s[c + 1]
    return float(c) + (float(np.clip(0.5 * (s[c - 1] - s[c + 1]) / bend, -0.5, 0.5)) if bend > 1e-6 else 0.0)


def fuse(photos):
    """Aufnahmen kurz hintereinander gemeinsam ausrichten: {Foto: [dx, dy, halbe Grad, Schärfe]}"""
    maps, by, out = {}, collections.defaultdict(list), {}
    for path in (WORK / "karten").glob("*.npz"):
        if path.stem not in photos:
            continue
        z = np.load(path)
        maps[path.stem] = (z["m"], int(z["n"]), float(z["sharp"]))
        by[photos[path.stem]["seq"]].append(path.stem)
    prior = 0.02 * np.hypot(*np.meshgrid(SHIFT, SHIFT, indexing="ij"))[..., None] + 0.005 * np.abs(TURN)
    for ids in by.values():
        t = np.array([photos[i]["t"] for i in ids])
        for j, i in enumerate(ids):
            w = np.exp(-(((t - t[j]) / WINDOW) ** 2))
            near = [(w[k] * maps[ids[k]][1] / BINS, maps[ids[k]][0]) for k in np.nonzero(w > 0.05)[0]]
            s = sum(a * m for a, m in near) / max(sum(a for a, _ in near), 1e-6) + prior
            u, v, k = np.unravel_index(s.argmin(), s.shape)
            out[i] = [_peak(s[:, v, k], u) + SHIFT[0], _peak(s[u, :, k], v) + SHIFT[0], _peak(s[u, v], k) + TURN[0], maps[i][2]]
    return out


# ----------------------------------------------------------------------------------------------------------------------- Bögen

def unfold(a, p, f, eave, side, ppm, top):
    """Die Wand der Front `f`, gerade von vorn: links und rechts `side` Meter Nachbar, oben `top` Meter Himmel."""
    n = (f["nx"], f["ny"])
    w, h = int((f["len"] + 2 * side) * ppm), int((eave + top) * ppm)
    u, z = np.meshgrid((np.arange(w) + 0.5) / ppm - w / ppm / 2, eave + top - 0.5 - (np.arange(h) + 0.5) / ppm)
    x, y = f["x"] - n[1] * u - p["x"], f["y"] + n[0] * u - p["y"]
    if p["pano"]:
        g = math.radians(p.get("turn", 0.0) * 0.5)
        x, y = x * math.cos(g) + y * math.sin(g), y * math.cos(g) - x * math.sin(g)
    v = np.stack([x, y, z - (CAM_PANO if p["pano"] else CAM_PHONE)], -1) @ turn(p["rot"]).T
    ih, iw = a.shape[:2]
    if p["pano"]:
        px, py = on_sphere(v, a.shape)
        x0, y0 = px.astype(int) % iw, py.astype(int)
        fx, fy, x1 = (px - np.floor(px))[..., None], (py - y0)[..., None], (x0 + 1) % iw
        out = (a[y0, x0] * (1 - fx) + a[y0, x1] * fx) * (1 - fy) + (a[y0 + 1, x0] * (1 - fx) + a[y0 + 1, x1] * fx) * fy
    else:
        foc, k1, k2 = (list(p["cam"]) + [0, 0])[:3]
        depth = np.maximum(v[..., 2], 1e-3)
        x, y = v[..., 0] / depth, v[..., 1] / depth
        q = np.minimum(x * x + y * y, 2)
        d = foc * (1 + q * (k1 + k2 * q)) * max(iw, ih)
        px, py = x * d + iw / 2, y * d + ih / 2
        ok = (v[..., 2] > 0.05) & (px >= 0) & (px < iw - 1) & (py >= 0) & (py < ih - 1)
        out = a[np.clip(py, 0, ih - 1).astype(int), np.clip(px, 0, iw - 1).astype(int)] * ok[..., None]
    return Image.fromarray(out.astype(np.uint8))


def panel(f, p, ppm, side, label, around):
    eave, top = f["eave"], 4.5
    im = unfold(pixels(p["id"]), p, f, eave, side, ppm, top)
    d, r, sky = ImageDraw.Draw(im), (-f["ny"], f["nx"]), eave + top - 0.5
    small, big = ImageFont.truetype(FONT, 12), ImageFont.truetype(FONT, 14)
    for g in [*around, f]:
        u = (g["x"] - f["x"]) * r[0] + (g["y"] - f["y"]) * r[1]
        if abs(u) > f["len"] / 2 + side + g["len"] / 2:
            continue
        c = RED if g is f else BLUE
        x0, x1 = (((u + s * g["len"] / 2) * ppm + im.width / 2) for s in (-1, 1))
        y = (sky - g["eave"]) * ppm
        d.line([(x0, y), (x1, y)], fill=c, width=2)
        for x in (x0, x1):
            d.line([(x, y - 6), (x, y + 14)], fill=c, width=2)
            d.line([(x, im.height - 14), (x, im.height)], fill=c, width=2)
        if g is not f and label:
            d.text((max(2, x0 + 3), im.height - 15), g["name"].split()[-1], fill=c, font=small, stroke_width=2, stroke_fill=(0, 0, 0))
    if label:
        d.text((3, 2), label, fill=(255, 255, 0), font=big, stroke_width=2, stroke_fill=(0, 0, 0))
    return im


def sheet(job):
    n, rows = job
    cells = []
    for f, shots, around in rows:
        ppm = min(23, 560 / (f["eave"] + 4.5), 760 / (f["len"] + 6))
        parts = [panel(f, shots[0], ppm, 3, f["name"], around)]
        for p in shots[1:]:
            if f["len"] < 22 or len(shots) > 2:
                parts.append(panel(f, p, ppm * (0.62 if len(shots) < 3 else 0.8), 2, "", around))
        cell = Image.new("RGB", (sum(p.width + 3 for p in parts), max(p.height for p in parts)))
        x = 0
        for p in parts:
            cell.paste(p, (x, 0))
            x += p.width + 3
        cells.append(cell)
    x = y = high = 0
    spots = []
    for c in cells:
        if x and x + c.width > 1900:
            x, y, high = 0, y + high + 6, 0
        spots.append((c, x, y))
        x, high = x + c.width + 10, max(high, c.height)
    page = Image.new("RGB", (1900, y + high), (30, 30, 30))
    for c, x, y in spots:
        page.paste(c, (x, y))
    page.save(WORK / "boegen" / f"{n:03d}.jpg", quality=88)


def unread():
    """Hausteile an einer Straße, deren Farbe noch von keinem Foto stammt."""
    book = json.loads((Path(__file__).parent / "kiez" / "suedstadt-haeuser.json").read_text(encoding="utf-8"))["haeuser"]
    return [h for h in book if h["strasse"] and "traufe" in h and h["traufe"][0] > 3.2 and h.get("farbe", [0, ""])[1] != "gesehen"]


def rest_fronts(place, photos, far=60.0, flat=0.17):
    """Je ungelesenem Hausteil seine beste Front und die Fotos dazu, großzügiger als `look`: [(Rang, Front, [Foto])]"""
    tree, book = STRtree([Point(p["x"], p["y"]) for p in photos]), unread()
    near, best = STRtree([Point(h["x"], h["y"]) for h in book]), {}
    for f in place.fronts:
        own = [book[i] for i in near.query(place.town.shapes[f["k"]].buffer(0.2), "contains")]
        if not own or f["len"] < 2.5:
            continue
        h = min(own, key=lambda h: math.hypot(h["x"] - f["x"], h["y"] - f["y"]))
        f.update(eave=h["traufe"][0], key=h["adresse"][0] if h["adresse"] else f"@{h['x']},{h['y']}")
        same = [a for a in h["adresse"] if geo.plain_street(a.rsplit(" ", 1)[0]) == geo.plain_street(f["street"])]
        f["name"] = (same or h["adresse"] or [f["street"] + " " + f["key"]])[0]
        hits = []
        for i in tree.query(Point(f["x"], f["y"]).buffer(far)):
            p, score = photos[i], 0.0
            for part in (-0.3, 0.0, 0.3):                      # ein Stück der Front reicht
                x, y = f["x"] - f["ny"] * f["len"] * part, f["y"] + f["nx"] * f["len"] * part
                d = math.hypot(x - p["x"], y - p["y"])
                face = ((p["x"] - x) * f["nx"] + (p["y"] - y) * f["ny"]) / max(d, 0.1)
                if d < 3.0 or face < flat or not place.town.free(p["x"], p["y"], x + f["nx"] * 0.3, y + f["ny"] * 0.3):
                    continue
                off = 0.0 if p["pano"] or p["az"] is None else abs((math.degrees(math.atan2(x - p["x"], y - p["y"])) - p["az"] + 180) % 360 - 180)
                if off < p["fov"] / 2 + 4:
                    score += face * min(1.0, 14.0 / d) ** 0.7 / 3
            if score:
                hits.append((score * (1.0 if p["pano"] else 0.8) * min(1.0, p.get("sharp", 0.4) / 0.5), p))
        shots = []
        for _, p in sorted(hits, key=lambda s: -s[0]):         # drei verschiedene Standorte: Bäume und Autos verdecken nicht überall dasselbe
            if all(math.hypot(p["x"] - o["x"], p["y"] - o["y"]) > 6 or p["seq"] != o["seq"] and p["date"][:7] != o["date"][:7] for o in shots):
                shots.append(p)
        if shots:
            rank = max(s for s, _ in hits) * min(1.0, f["len"] / 8)
            if f["key"] not in best or rank > best[f["key"]][0]:
                best[f["key"]] = (rank, f, shots[:6])
    return list(best.values())


def boegen(place):
    """Je Haus mit Adresse die beste Front, sortiert die Straße entlang, sechs Häuser je Bogen."""
    fix = json.loads((WORK / "lage.json").read_text())
    photos = []
    for i, p in place.photos.items():
        if i in fix:
            dx, dy, k, sharp = fix[i]
            photos.append({**p, "x": p["x"] + dx, "y": p["y"] + dy, "turn": k, "sharp": sharp})
        elif not p["pano"] and p["type"] == "perspective" and p["cam"] and (WORK / "fotos" / f"{i}.jpg").exists():
            photos.append(p)
    rest = "rest" in OPTS
    book = [h for h in json.loads((Path(__file__).parent / "kiez" / "suedstadt-haeuser.json").read_text(encoding="utf-8"))["haeuser"] if h["adresse"] and "traufe" in h]
    tree = STRtree([Point(h["x"], h["y"]) for h in book])
    best = {}
    for f, hits in () if rest else place.look(photos, FAR):
        own = [book[i] for i in tree.query(place.town.shapes[f["k"]].buffer(0.2), "contains")]
        if not own:
            continue
        h = min(own, key=lambda h: math.hypot(h["x"] - f["x"], h["y"] - f["y"]))
        same = [a for a in h["adresse"] if geo.plain_street(a.rsplit(" ", 1)[0]) == geo.plain_street(f["street"])]
        f.update(eave=h["traufe"][0], name=(same or h["adresse"])[0], key=h["adresse"][0])
        shots = []
        for s, p in hits:
            if all(p["seq"] != o["seq"] or math.hypot(p["x"] - o["x"], p["y"] - o["y"]) > 5 for o in shots):
                shots.append(p)
        if shots and f["len"] >= 3.5:
            rank = hits[0][0] * min(1, f["len"] / 8) * (1 if same else 0.7)
            if f["name"] not in best or rank > best[f["name"]][0]:
                best[f["name"]] = (rank, f, shots[:2])
    if rest:
        best = {f["key"]: (rank, f, shots[:3]) for rank, f, shots in rest_fronts(place, photos)}
    named = [f for f in place.fronts if "name" in f]
    rows = []
    for _, f, shots in sorted(best.values(), key=lambda b: (b[1]["name"].rsplit(" ", 1)[0], round(math.atan2(b[1]["ny"], b[1]["nx"]) / (math.pi / 2)) % 4,
                                                            b[1]["nx"] * b[1]["y"] - b[1]["ny"] * b[1]["x"])):
        around = [g for g in named if g is not f and math.hypot(g["x"] - f["x"], g["y"] - f["y"]) < 60 and g["nx"] * f["nx"] + g["ny"] * f["ny"] > 0.95
                  and abs((g["x"] - f["x"]) * f["nx"] + (g["y"] - f["y"]) * f["ny"]) < 2.5]
        rows.append((f, shots, around))
    jobs = [(n, rows[n * 6:n * 6 + 6]) for n in range(math.ceil(len(rows) / 6))]
    (WORK / "liste.json").write_text(json.dumps({n: [(f["name"], f["key"], shots[0]["date"]) for f, shots, _ in r] for n, r in jobs}, ensure_ascii=False, indent=0), encoding="utf-8")
    with Pool(3) as pool:
        pool.map(sheet, jobs[int(OPTS.get("von", 0)):int(OPTS.get("bis", 9999))], 1)
    print(len(rows), "Häuser auf", len(jobs), "Bögen in", WORK / "boegen")


def main():
    step = sys.argv[1] if len(sys.argv) > 1 else ""
    if step not in ("laden", "lage", "boegen"):
        raise SystemExit(__doc__)
    for d in ("fotos", "karten", "boegen"):
        (WORK / d).mkdir(parents=True, exist_ok=True)
    os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")
    place = Place()
    if step == "laden":
        want = {}
        ready = [p for p in place.photos.values() if p["pano"] or p["type"] == "perspective" and p["cam"]]
        if "rest" in OPTS:
            for _, _, shots in rest_fronts(place, ready):
                want.update({p["id"]: p["pano"] for p in shots})
        for f, hits in () if "rest" in OPTS else place.look([p for p in place.photos.values() if p["pano"] or p["type"] == "perspective"], index.SEE_FAR):
            pano = [p for _, p in hits if p["pano"]]
            for p in pano[:int(OPTS.get("je", 3))] or [p for _, p in hits][:2]:
                want[p["id"]] = p["pano"]
        with ThreadPoolExecutor(6) as pool:
            done = list(pool.map(fetch, want.items()))
        print(sum(done), "von", len(done), "Fotos da")
    elif step == "lage":
        pts = place.roof_points()
        todo = [p for p in place.photos.values() if p["pano"] and (WORK / "fotos" / f"{p['id']}.jpg").exists() and not (WORK / "karten" / f"{p['id']}.npz").exists()]
        jobs = ((p, pts[np.hypot(pts[:, 0] - p["x"], pts[:, 1] - p["y"]) < 75]) for p in todo)
        with Pool(3) as pool:
            for k, _ in enumerate(pool.imap_unordered(cost_map, jobs, 2)):
                if k % 100 == 99:
                    print(k + 1, "von", len(todo), flush=True)
        (WORK / "lage.json").write_text(json.dumps(fuse(place.photos)))
    else:
        boegen(place)


if __name__ == "__main__":
    main()
