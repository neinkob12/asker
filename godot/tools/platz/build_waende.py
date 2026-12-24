#!/usr/bin/env python3
"""Kahle Wände am Vorzeige-Platz gliedern (Auftrag 68, docs/platz/strasse.md): verblasste Wandwerbung, Efeu, Kabel, Fallrohre, Lüfter, Klimageräte.

  PYTHONPATH=<bpy> python3 tools/platz/build_waende.py --cache=/ordner        danach `godot --headless --path godot --import`

Schreibt data/platz_waende.bin (Netze je Wand), data/platz_waende.json (Geräte aus platz_moebel.bin) und assets/platz/strasse/waende.webp. Liest
houses_neu.glb und fassaden.bin und hängt nur etwas dorthin, wo die Wand wirklich frei steht (Strahl nach außen). Nach jedem `build_facades.py`
neu laufen lassen. Alle Namen in der Werbung sind erfunden."""
import json
import math
import random
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_moebel as bm  # noqa: E402
from build_kanten import Glb  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
CENTER, REACH = np.array([-3.0, 18.0]), 82.0
GRID = 0.5
ART = 2048
CELL = 40.0
FLOOR = 0.14


def walls():
    """Alle Hof- und Brandwände am Platz mit Rahmen (Ursprung, Richtung, Normale) und dem Netz aller Dreiecke."""
    g = Glb(ROOT / "assets/world/houses_neu.glb")
    raw = (ROOT / "data/fassaden.bin").read_bytes()
    rows = struct.unpack_from("<I", raw)[0]
    table = np.frombuffer(raw[8:8 + rows * 128], np.float32).reshape(rows, 32)
    tris, found = [], []
    for name, off, prims in g.meshes():
        for p in prims:
            at = p["attributes"]
            pos = g.get(at["POSITION"]) + off
            idx = g.get(p["indices"]).reshape(-1, 3).astype(int) if "indices" in p else np.arange(len(pos)).reshape(-1, 3)
            t = pos[idx]
            near = np.linalg.norm(t.mean(1)[:, [0, 2]] - CENTER, axis=1) < REACH + 45
            tris.append(t[near])
            if g.material(p) != "fassade" or not near.any():
                continue
            nrm, uv, uv2 = g.get(at["NORMAL"]), g.get(at["TEXCOORD_0"]), g.get(at["TEXCOORD_1"])
            nr = (uv2[:, 0] + 0.5).astype(int) + 128 * ((np.abs(uv2[:, 1]) + 0.5).astype(int) - 1)
            for r in np.unique(nr[idx[near]]):
                if r >= len(table) or table[r, 15] < 0.5:
                    continue
                m = nr == r
                q, u = pos[m], uv[m, 0]
                n = nrm[m][0]
                if abs(n[1]) > 0.1 or u.max() - u.min() < 3.0:
                    continue
                along = np.array([n[2], 0, -n[0]])
                if (q[u.argmax()] - q[u.argmin()]) @ along < 0:
                    along = -along
                start = q[u.argmin()].copy()
                start[1] = 0
                found.append({"nr": int(r), "p": start, "a": along / np.linalg.norm(along), "n": n / np.linalg.norm(n), "w": float(u.max() - u.min()),
                              "h": float(q[:, 1].max()), "typ": float(table[r, 15])})
    return found, np.concatenate(tris)


def free(wall, tris):
    """Raster: True, wo man die Wand sieht (nichts steht dicht davor, kein Nachbarhaus schließt an) und wo sie auch wirklich ist."""
    nu, nv = int(wall["w"] / GRID), int(wall["h"] / GRID)
    u, v = np.meshgrid((np.arange(nu) + 0.5) * GRID, (np.arange(nv) + 0.5) * GRID)
    pts = wall["p"] + u[..., None] * wall["a"] + v[..., None] * np.array([0, 1, 0])
    pts = pts.reshape(-1, 3)
    n = wall["n"]
    rel = (tris - wall["p"]).astype(np.float32)               # alle Strahlen laufen gleich: nur Dreiecke im Streifen vor der Wand zählen
    along, up, deep = rel @ wall["a"], rel[:, :, 1], rel @ n
    box = tris[(along.max(1) > 0) & (along.min(1) < wall["w"]) & (up.max(1) > 0) & (deep.max(1) > -0.2) & (deep.min(1) < 61)]

    def cast(origin, d, most):
        e1, e2 = box[:, 1] - box[:, 0], box[:, 2] - box[:, 0]
        pv = np.cross(d, e2)
        det = (e1 * pv).sum(1)
        ok = np.abs(det) > 1e-9
        a, e1, e2, pv, det = box[ok, 0], e1[ok], e2[ok], pv[ok], det[ok]
        best, back = np.full(len(origin), np.inf), np.zeros(len(origin), bool)
        for i, o in enumerate(origin):
            s = o - a
            uu = (s * pv).sum(1) / det
            qv = np.cross(s, e1)
            vv = (qv @ d) / det
            t = (e2 * qv).sum(1) / det
            hit = (uu >= 0) & (vv >= 0) & (uu + vv <= 1) & (t > 1e-3) & (t < most)
            if hit.any():
                k = np.argmin(np.where(hit, t, np.inf))
                best[i], back[i] = t[k], np.cross(e1[k], e2[k]) @ d > 0
        return best, back
    out, back = cast(pts + n * 0.05, n, 60.0)
    on, _ = cast(pts + n * 0.05, -n, 0.12)
    return (np.isfinite(on) & ~(out < 2.6) & ~back).reshape(nv, nu)


EYES = np.array([(-3, 20), (-8, 45), (-3, 0), (-30, 20), (4, 30), (22, 30), (-20, -12), (-27, -40), (-14, 62), (30, 5)], float)


def seen(wall, tris):
    """Raster wie `free`, aber gezählt: von wie vielen Stellen am Platz sieht jemand auf dem Gehweg diese Stelle der Wand (alle 2 m geprüft)?"""
    nv, nu = wall["mask"].shape
    out = np.zeros((nv, nu))
    for v0 in range(0, nv, 4):
        for u0 in range(0, nu, 4):
            v, u = min(v0 + 2, nv - 1), min(u0 + 2, nu - 1)
            p = wall["p"] + wall["a"] * (u + 0.5) * GRID + np.array([0, (v + 0.5) * GRID, 0]) + wall["n"] * 0.1
            for ex, ez in EYES:
                d = np.array([ex, 1.7, ez]) - p
                if d @ wall["n"] < 0.18 * np.linalg.norm(d):
                    continue
                a, e1, e2 = tris[:, 0], tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0]
                pv = np.cross(d, e2)
                det = (e1 * pv).sum(1)
                det = np.where(np.abs(det) < 1e-9, 1e9, det)
                s = p - a
                uu = (s * pv).sum(1) / det
                qv = np.cross(s, e1)
                vv, t = (qv @ d) / det, (e2 * qv).sum(1) / det
                out[v0:v0 + 4, u0:u0 + 4] += not ((uu >= 0) & (vv >= 0) & (uu + vv <= 1) & (t > 1e-3) & (t < 0.99)).any()
    return out


def biggest(mask, low, wmin, hmin, wmax, hmax):
    """Größtes freies Rechteck (in Metern) ab Höhe `low`: (u, v, w, h)."""
    nv, nu = mask.shape
    run = np.zeros(nu, int)
    best, area = None, 0
    for v in range(int(low / GRID), nv):
        run = np.where(mask[v], run + 1, 0)
        for a in range(nu):
            h = 10 ** 6
            for b in range(a, min(nu, a + int(wmax / GRID))):
                h = min(h, run[b])
                hh = min(h, int(hmax / GRID))
                if hh * GRID < hmin:
                    break
                if (b - a + 1) * GRID >= wmin and (b - a + 1) * hh > area:
                    area, best = (b - a + 1) * hh, (a * GRID, (v - hh + 1) * GRID, (b - a + 1) * GRID, hh * GRID)
    return best


# --- Bilder -------------------------------------------------------------------------------------------------------------------------

def advert(kind, rng):
    s = 1024
    im = Image.new("RGB", (s, s))
    d = ImageDraw.Draw(im)
    mid = s // 2
    if kind == 0:
        d.rectangle((0, 0, s, s), (150, 58, 44))
        d.rectangle((28, 28, s - 28, s - 28), outline=(226, 206, 160), width=14)
        d.text((mid, 170), "KAFFEE", (232, 214, 170), bm.font(190, True), "mm")
        d.polygon([(330, 470), (694, 470), (640, 690), (384, 690)], (232, 214, 170))
        d.arc((640, 480, 780, 640), -80, 100, (232, 214, 170), 26)
        d.ellipse((290, 690, 734, 738), (232, 214, 170))
        for k in range(3):
            d.arc((410 + k * 70, 300, 470 + k * 70, 380), 90, 270, (232, 214, 170), 12)
            d.arc((410 + k * 70, 370, 470 + k * 70, 450), -90, 90, (232, 214, 170), 12)
        d.text((mid, 850), "Pfauenauge", (240, 224, 186), bm.font(128, True), "mm")
    elif kind == 1:
        d.rectangle((0, 0, s, s), (42, 70, 92))
        d.text((mid, 150), "EULEN", (226, 222, 206), bm.font(210), "mm")
        d.ellipse((330, 280, 694, 720), (214, 190, 120))
        for x in (420, 604):
            d.ellipse((x - 74, 360, x + 74, 508), (240, 236, 222))
            d.ellipse((x - 30, 404, x + 30, 464), (30, 34, 40))
        d.polygon([(mid - 30, 500), (mid + 30, 500), (mid, 566)], (170, 96, 44))
        d.polygon([(350, 330), (400, 250), (440, 320)], (214, 190, 120))
        d.polygon([(674, 330), (624, 250), (584, 320)], (214, 190, 120))
        d.text((mid, 810), "KERNSEIFE", (226, 222, 206), bm.font(140), "mm")
        d.text((mid, 930), "wäscht wie der Regen", (214, 190, 120), bm.font(64, True), "mm")
    elif kind == 2:
        d.rectangle((0, 0, s, s), (196, 172, 118))
        d.polygon([(mid, 250), (640, 430), (610, 640), (mid, 700), (414, 640), (384, 470), (460, 520)], (168, 58, 34))
        d.polygon([(mid, 420), (570, 540), (mid, 660), (454, 560)], (224, 150, 52))
        d.text((mid, 140), "RHEINGLUT", (52, 40, 34), bm.font(150), "mm")
        d.text((mid, 800), "Kohlen · Koks", (52, 40, 34), bm.font(120, True), "mm")
        d.text((mid, 930), "Briketts frei Keller", (110, 48, 32), bm.font(78, True), "mm")
    else:
        d.rectangle((0, 0, s, s), (70, 104, 72))
        d.ellipse((250, 230, 774, 754), (220, 186, 66))
        d.text((mid, 492), "Zilli", (150, 48, 36), bm.font(230, True), "mm")
        d.text((mid, 120), "Trink", (232, 226, 200), bm.font(140, True), "mm")
        d.text((mid, 880), "ZITRONENBRAUSE", (232, 226, 200), bm.font(86), "mm")
    a = np.asarray(im).astype(np.float32)
    g = a.mean(2, keepdims=True)
    a = (g + (a - g) * 0.62) * 0.8 + 34                      # Jahrzehnte Sonne
    big, mid_, fine = bm.noise(rng, s, 128), bm.noise(rng, s, 32), bm.noise(rng, s, 4)
    x = rng.random((1, s))
    run = np.asarray(Image.fromarray(np.repeat(x, 8, 0).astype(np.float32), "F").resize((s, s), Image.BICUBIC))
    left = big * 0.5 + mid_ * 0.3 + fine * 0.2 + 0.12 * run
    alpha = np.clip((left - 0.36) / 0.3, 0, 1) * 0.72
    edge = np.minimum.reduce([np.arange(s)[None, :].repeat(s, 0), np.arange(s)[::-1][None, :].repeat(s, 0), np.arange(s)[:, None].repeat(s, 1), np.arange(s)[::-1][:, None].repeat(s, 1)])
    alpha *= np.clip((edge - 6 * mid_) / 6, 0, 1)
    a *= (0.86 + 0.2 * mid_)[:, :, None]
    return Image.fromarray(np.dstack([a.clip(0, 255), alpha * 255]).astype(np.uint8), "RGBA")


def picture(plants):
    rng = np.random.default_rng(21)
    im = Image.new("RGBA", (ART, ART), (0, 0, 0, 0))
    for k in range(4):
        im.paste(advert(k, rng), (k % 2 * 1024, k // 2 * 1024))
    small = im.resize((ART, ART))
    ads = {f"bild{k}": (k % 2 * 0.5 + 0.001, k // 2 * 0.5 + 0.001, k % 2 * 0.5 + 0.499, k // 2 * 0.5 + 0.499) for k in range(4)}
    # zweites Bild: Efeu, Lüftungsgitter, Schmutzfahne
    im2 = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    r = random.Random(5)
    leaf = Image.open(plants[6]).convert("RGBA")
    a = np.asarray(leaf).astype(np.float32)
    g = a[:, :, :3].mean(2, keepdims=True)
    a[:, :, :3] = np.clip((g + (a[:, :, :3] - g) * 1.5) * np.array([0.92, 1.04, 0.9]), 0, 255)
    leaf = Image.fromarray(a.astype(np.uint8), "RGBA")
    leaf = leaf.crop(leaf.getchannel("A").point(lambda v: 255 * (v > 90)).getbbox())
    cells = {}
    for k in range(4):
        t = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
        for q in range(16):
            w = r.randrange(170, 270)
            p = leaf.resize((w, int(w * leaf.height / leaf.width)), Image.LANCZOS).rotate(r.uniform(130, 230), expand=True)
            f = 0.55 + 0.45 * q / 15
            p = Image.merge("RGBA", [c.point(lambda v, f=f: int(v * f)) for c in p.split()[:3]] + [p.getchannel("A")])
            x, y = r.uniform(-0.28, 0.28), r.uniform(-0.28, 0.28)
            t.alpha_composite(p, (int(np.clip(256 + x * 512 - p.width / 2, 0, 511 - p.width)) if p.width < 511 else 0, int(np.clip(256 + y * 512 - p.height / 2, 0, max(511 - p.height, 0)))))
        im2.paste(t.resize((256, 256), Image.LANCZOS), (k * 256, 0))
        cells[f"efeu{k}"] = (k / 4 + 0.002, 0.002, (k + 1) / 4 - 0.002, 0.248)
    d = ImageDraw.Draw(im2)
    d.rectangle((8, 264, 248, 504), (132, 134, 132, 255))                       # Gitter mit Lamellen
    d.rectangle((26, 282, 230, 486), (34, 34, 34, 255))
    for y in range(290, 482, 24):
        d.rectangle((26, y, 230, y + 12), (150, 152, 150, 255))
        d.rectangle((26, y + 12, 230, y + 15), (84, 86, 84, 255))
    for x, y in ((16, 272), (240, 272), (16, 496), (240, 496)):
        d.ellipse((x - 5, y - 5, x + 5, y + 5), (90, 70, 52, 255))
    cells["gitter"] = (0.002, 0.252, 0.248, 0.498)
    y = np.linspace(0, 1, 256)[:, None]
    x = np.linspace(-1, 1, 256)[None, :]
    n = bm.noise(rng, 256, 32) * 0.4 + np.asarray(Image.fromarray(np.repeat(rng.random((1, 32)), 4, 0).astype(np.float32), "F").resize((256, 256), Image.BICUBIC)) * 0.6
    al = np.clip((1 - y) ** 1.3 * (1 - np.abs(x) ** 2) * (0.35 + 0.9 * n), 0, 1) * 0.75
    im2.paste(Image.fromarray(np.dstack([np.full((256, 256), 26), np.full((256, 256), 24), np.full((256, 256), 21), al * 255]).astype(np.uint8), "RGBA"), (256, 256))
    cells["fahne"] = (0.252, 0.252, 0.498, 0.498)
    small.save(ROOT / "assets/platz/strasse/waende_bild.webp", quality=84, method=4, exact=True)
    im2 = bleed(im2)
    im2.save(ROOT / "assets/platz/strasse/waende.webp", quality=86, method=4, exact=True)
    return ads, cells


def bleed(im):
    a = np.asarray(im).astype(np.float32)
    al = a[:, :, 3] / 255
    w, fill = al.copy(), a[:, :, :3] * al[:, :, None]
    out = a.copy()
    todo = al < 0.02
    for r in (2, 5, 12, 30):
        bw = bm.blur(w, r)
        use = todo & (bw > 1e-4)
        for k in range(3):
            out[:, :, k][use] = (bm.blur(fill[:, :, k], r) / np.maximum(bw, 1e-6))[use]
        todo &= ~use
    return Image.fromarray(out.clip(0, 255).astype(np.uint8), "RGBA")


# --- Aufhängen ----------------------------------------------------------------------------------------------------------------------

def main():
    plants = bm.plant_pictures(str(Path(bm.CACHE) / "pflanzen"))
    ads, cells = picture(plants)
    found, tris = walls()
    print(len(found), "Hof- und Brandwände,", len(tris), "Dreiecke rundum")
    todo = []
    for w in found:
        c = (w["p"] + w["a"] * w["w"] / 2)[[0, 2]]
        w["d"] = float(np.linalg.norm(c - CENTER))
        if w["d"] > REACH or w["w"] < 3.5 or w["h"] < 5:
            continue
        w["mask"] = free(w, tris)
        w["frei"] = float(w["mask"].sum() * GRID * GRID)
        if w["frei"] > 18:
            todo.append(w)
    # wie gut sieht man sie vom Platz: groß, nah, zugewandt
    for w in todo:
        c = w["p"] + w["a"] * w["w"] / 2
        to = np.array([CENTER[0] - c[0], 0, CENTER[1] - c[2]])
        w["wert"] = w["frei"] / (10 + w["d"]) * max(0.15, float(to @ w["n"]) / max(np.linalg.norm(to), 1))
    todo.sort(key=lambda w: -w["wert"])
    for w in [w for w in todo if w["typ"] > 1.5][:34]:             # Werbung zuerst dorthin, wo sie wirklich jemand sieht
        w["blick"] = seen(w, tris)
        w["wert"] = 10 + float((w["blick"] * w["mask"]).sum()) * GRID * GRID / (15 + w["d"])
    todo.sort(key=lambda w: -w["wert"])
    nets, tiles, spots, painted = {}, {}, [], 0
    for i, w in enumerate(todo):
        rng = random.Random(w["nr"])
        net, art, green = bm.Net(), bm.Net(), bm.Net()
        yaw = math.atan2(w["n"][0], w["n"][2])
        side = 1.0 if w["a"] @ np.array([math.cos(yaw), 0, -math.sin(yaw)]) > 0 else -1.0
        mask = w["mask"].copy()
        nv, nu = mask.shape

        def at(u, v, out=0.0):
            return w["p"] + w["a"] * u + np.array([0, v, 0]) + w["n"] * out

        def ok(u, v, r=0.5):
            a, b = int((v - r) / GRID), int((u - r) / GRID)
            c, d = int((v + r) / GRID), int((u + r) / GRID)
            return a >= 0 and b >= 0 and c < nv and d < nu and mask[a:c + 1, b:d + 1].all()

        def take(u, v, r):
            mask[max(int((v - r) / GRID), 0):int((v + r) / GRID) + 1, max(int((u - r) / GRID), 0):int((u + r) / GRID) + 1] = False

        what = []
        # Wandwerbung an den besten freien Flächen, jede nur einmal
        if painted < 4 and w["typ"] > 1.5:
            box = biggest(mask & (w.get("blick", np.zeros((nv, nu))) > 0), 3.0, 4.0, 4.0, 7.0, 7.0)
            if box:
                s = min(box[2], box[3])
                u, v = box[0] + box[2] / 2, box[1] + box[3] / 2
                art.card(at(u, v, 0.012), s * 0.94, s * 0.94, ads[f"bild{painted}"], yaw, lay=0, cut=0.0)
                take(u, v, s / 2)
                painted += 1
                what.append(f"Werbung {painted} bei {at(u, v).round(1)}, Seite {w['n'].round(2)}, sichtbar von {w['blick'][int(v / GRID), int(u / GRID)]:.0f}")
        # Efeu dort, wo die Wand bis unten frei ist
        low = [u for u in np.arange(0.5, w["w"] - 0.4, GRID) if w["mask"][min(3, nv - 1), min(int(u / GRID), nu - 1)]]
        if not any(x.startswith("Werbung") for x in what) and len(low) * GRID > 2.5 and rng.random() < 0.38:
            root = rng.choice(low)
            top = rng.uniform(0.45, 0.85) * w["h"]
            wide = min(3.2, w["w"] * 0.32)
            count = int(24 * wide * top / 4)
            for _ in range(count * 3):
                v = FLOOR + rng.random() ** 1.15 * top
                k = (v - FLOOR) / top
                span = wide * (0.45 + 0.75 * math.sin(math.pi * min(k * 0.85 + 0.12, 1))) * (0.75 + 0.35 * math.sin(v * 1.7 + root))
                u = root + rng.uniform(-1, 1) * span + 0.5 * math.sin(v * 0.6 + root)
                r, c = int(v / GRID), int(u / GRID)
                if u < 0.1 or not (0 <= r < nv and 0 <= c < nu) or not w["mask"][max(r, 1), c] or (abs(u - root) / span) ** 2 + max(k - 0.55, 0) > rng.uniform(0.35, 1.2):
                    continue
                s = rng.uniform(0.5, 0.85)
                green.card(at(u, v, rng.uniform(0.05, 0.16)), s, s, cells[f"efeu{rng.randrange(4)}"], yaw + rng.uniform(-0.4, 0.4), tilt=rng.uniform(-0.45, 0.1),
                           roll=rng.uniform(-0.6, 0.6), lay=1, cut=1.0, col=tuple(int(255 * f) for f in [rng.uniform(0.72, 1.0)] * 3))
                mask[r, c] = False
            what.append("Efeu")
        # Fallrohr aus Zink, Kabel mit Schellen
        for q in range(1 + int(w["w"] > 9)):
            u = rng.uniform(0.35, 0.8) if q == 0 else w["w"] - rng.uniform(0.35, 0.9)
            col = [v for v in range(nv) if w["mask"][v, min(int(u / GRID), nu - 1)]]
            if len(col) < 6:
                continue
            v0, v1 = col[0] * GRID, w["h"] - 0.12
            v0 = FLOOR if col[0] <= 1 else v0
            zinc = q == 0
            r, tone = (0.05, (140, 146, 148)) if zinc else (0.011, (34, 34, 36))
            pts = [at(u, v0, r + 0.03)]
            for v in np.arange(v0 + 2, v1 - 0.4, 2.0):
                pts.append(at(u + (0 if zinc else rng.uniform(-0.02, 0.02)), v, r + 0.03))
                net.box(at(u, v, r * 0.6 + 0.01), (r * 2 + 0.05, 0.035, r + 0.04), (112, 116, 118), yaw=yaw)
            pts.append(at(u, v1, r + 0.03))
            net.path(pts, r, tone, 12 if zinc else 6)
            what.append("Rohr" if zinc else "Kabel")
        # ein Kabel quer mit Durchhang
        v = rng.uniform(3.0, min(w["h"] - 1, 7.5))
        row = np.nonzero(w["mask"][int(v / GRID)])[0]
        if len(row) > 8:
            a, b = row[0] * GRID + 0.3, row[-1] * GRID + 0.2
            steps = max(int((b - a) / 1.4), 2)
            pts = []
            for k in range(steps * 4 + 1):
                t = k / 4
                pts.append(at(a + (b - a) * k / (steps * 4), v - 0.05 * math.sin(math.pi * (t % 1)), 0.022))
            if all(w["mask"][int(v / GRID), min(int((a + (b - a) * k / 20) / GRID), nu - 1)] for k in range(21)):
                net.path(pts, 0.009, (40, 40, 42), 5)
                net.box(at(b, v, 0.04), (0.16, 0.16, 0.08), (172, 174, 170), bevel=0.01, yaw=yaw)
        # Lüftungsgitter mit Schmutzfahne, oben ein paar Rohrstutzen
        for _ in range(int(3 + w["frei"] / 40)):
            u, v = rng.uniform(0.6, w["w"] - 0.6), rng.uniform(2.2, max(w["h"] - 1.2, 2.4))
            if not ok(u, v, 0.4):
                continue
            s = rng.choice([0.22, 0.26, 0.34])
            art.card(at(u, v - s / 2 - 0.55, 0.008), s * 1.5, 1.2, cells["fahne"], yaw, lay=1, cut=0.0)
            net.box(at(u, v, 0.012), (s, s, 0.03), (150, 152, 150), yaw=yaw)
            green.card(at(u, v, 0.0285), s * 0.98, s * 0.98, cells["gitter"], yaw, lay=0, cut=0.5)
            take(u, v, 0.5)
        # Klimageräte auf Konsolen, darunter Rost
        for _ in range(rng.choice([0, 1, 1, 2]) if w["typ"] > 1.5 else rng.choice([0, 0, 1])):
            u, v = rng.uniform(1.0, w["w"] - 1.0), rng.uniform(3.0, min(w["h"] - 2, 9.0))
            if not ok(u, v, 0.8):
                continue
            o = at(u, v - 0.64, 0.24)
            spots.append([f"klima{rng.randrange(2)}", *[round(float(x), 3) for x in o], round(yaw, 4)])
            for s in (-0.28, 0.28):
                net.box(at(u + s, v - 0.38, 0.22), (0.035, 0.035, 0.44), (96, 98, 100), yaw=yaw)
                net.tube(at(u + s, v - 0.72, 0.01), at(u + s, v - 0.39, 0.4), 0.011, (96, 98, 100), 6)
            net.path([at(u + 0.42, v - 0.1, 0.16), at(u + 0.52, v - 0.12, 0.05), at(u + 0.55, v - 0.5, 0.03), at(u + 0.55, v - 1.9, 0.03)], 0.018, (206, 204, 196), 8)
            art.card(at(u, v - 1.15, 0.009), 0.9, 1.5, cells["fahne"], yaw, lay=1, cut=0.0)
            take(u, v, 1.0)
            what.append("Klima")
        mid = w["p"] + w["a"] * w["w"] / 2
        cell = (int(mid[0] // CELL), int(mid[2] // CELL))
        for kind, x in (("rohr", net), ("bild", art), ("efeu", green)):
            if x.count:
                tiles.setdefault((kind, *cell), []).append(x.parts())
        print(f"{w['nr']:5d} {w['p'].round(1)} {w['w']:.1f} x {w['h']:.1f} m, frei {w['frei']:.0f} m², Wert {w['wert']:.2f}: {', '.join(what)}")
    for (kind, i, j), parts in tiles.items():                    # eine Kachel ist ein Netz: sonst kostet jede Wand drei eigene Aufrufe
        shift = np.cumsum([0] + [len(p[0]) for p in parts[:-1]])
        name, mid = f"{kind}_{i}_{j}", np.array([(i + 0.5) * CELL, 8.0, (j + 0.5) * CELL], np.float32)
        nets[name] = [np.concatenate([p[k] + (shift[q] if k == 5 else 0) for q, p in enumerate(parts)]) for k in range(len(parts[0]))]
        nets[name][0] = nets[name][0] - mid
        nets[name + "@"] = mid
        print(name, len(nets[name][5]), "Dreiecke")
    bm.write(nets, str(ROOT / "data/platz_waende.bin"), side_table=True)
    (ROOT / "data/platz_waende.json").write_text(json.dumps(spots, separators=(",", ":")))
    print(len(spots), "Geräte,", painted, "Werbungen")


if __name__ == "__main__":
    main()
