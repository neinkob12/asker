"""Bögen und Spurlinien mit weicher Krümmung (Auftrag 63, Thema 9), benutzt von build_lanes.py.

Ein Bogen ist hier die Lösung einer Ausgleichsrechnung: Die Krümmung soll sich so wenig wie möglich ändern (das ergibt fast einen Kreis
mit weichem Ein- und Auslauf), Anfang und Ende liegen mit ihrer Richtung fest, und die Standfläche eines Autos, dessen Hinterräder dem Bogen
nachlaufen, bleibt von den echten Bordsteinen (assets/world/ground.glb) und den parkenden Autos weg. Koordinaten der Daten (y Norden).
"""
import json
import math
import struct
from pathlib import Path

import numpy as np

STEP = 0.75                 # Abstand der Punkte eines Bogens
FLAT = 0.10                 # wie stark die Krümmung selbst zählt (gegen ihre Änderung): mehr = eher ein Kreis, weniger Spitze
KERB_GAP = 0.18             # so weit bleibt die Karosserie vom Bordstein weg
CAR_GAP = 0.45              # ... und von einem parkenden Auto
HL, HW = 2.37, 0.99         # halbe Länge und Breite des größten häufigen Pkw
VAN = (2.74, 1.1)           # der längste Pkw-artige (Lieferwagen); eng wird es mit ihm zuerst
AXLE = 0.58                 # Hinterachse: so weit hinter der Mitte, als Anteil der halben Länge (auch in traffic_balance.gd)


def kerb_segments(path: Path):
    """Bordsteinkanten der Fahrbahn aus dem Bodenmodell: Feld (n, 6) mit x0, y0, x1, y1 und der Normalen zur Fahrbahn hin."""
    raw = path.read_bytes()
    n = struct.unpack("<I", raw[12:16])[0]
    doc = json.loads(raw[20:20 + n])
    blob = raw[28 + n:]
    curb = next(i for i, m in enumerate(doc["materials"]) if m["name"] == "curb")

    def read(index):
        a = doc["accessors"][index]
        v = doc["bufferViews"][a["bufferView"]]
        kind = {5126: "<f4", 5125: "<u4", 5123: "<u2"}[a["componentType"]]
        width = {"VEC3": 3, "SCALAR": 1}[a["type"]]
        at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(blob, kind, a["count"] * width, at).reshape(-1, width)

    out = []
    for mesh in doc["meshes"]:
        for prim in mesh["primitives"]:
            if prim.get("material") != curb:
                continue
            pos, nor = read(prim["attributes"]["POSITION"]), read(prim["attributes"]["NORMAL"])
            tri = read(prim["indices"]).reshape(-1, 3)
            low = pos[tri][:, :, 1] < 0.01
            for t in tri[(low.sum(1) == 2) & (np.abs(nor[tri[:, 0], 1]) < 0.3)]:
                a, b = [k for k in t if pos[k][1] < 0.01]
                nx, ny = nor[t[0]][0], -nor[t[0]][2]
                ln = math.hypot(nx, ny) or 1.0
                out.append((pos[a][0], -pos[a][2], pos[b][0], -pos[b][2], nx / ln, ny / ln))
    return np.array(out)


def car_segments(cars, sizes):
    """Die vier Kanten jedes parkenden Autos, Normalen nach außen."""
    out = []
    for c in cars:
        hl, hw = sizes[c["model"]]
        ux, uy = math.cos(c["yaw"]), math.sin(c["yaw"])
        p = [(c["x"] + ux * a - uy * b, c["y"] + uy * a + ux * b) for a, b in ((hl, hw), (-hl, hw), (-hl, -hw), (hl, -hw))]
        for k, (nx, ny) in enumerate(((-uy, ux), (-ux, -uy), (uy, -ux), (ux, uy))):
            q = p[(k + 1) % 4]
            out.append((*p[k], *q, nx, ny))
    return np.array(out)


class Walls:
    """Kanten, von denen die Karosserie wegbleibt, im Raster gesucht."""
    CELL = 12.0

    def __init__(self, kerbs, cars, kerb_gap=KERB_GAP, car_gap=CAR_GAP):
        self.seg = np.vstack([kerbs, cars])
        self.car_gap = car_gap
        self.gap = np.concatenate([np.full(len(kerbs), kerb_gap), np.full(len(cars), car_gap)])
        self.cells = {}
        for i, s in enumerate(self.seg):
            for cx in range(math.floor((min(s[0], s[2]) - 1) / self.CELL), math.floor((max(s[0], s[2]) + 1) / self.CELL) + 1):
                for cy in range(math.floor((min(s[1], s[3]) - 1) / self.CELL), math.floor((max(s[1], s[3]) + 1) / self.CELL) + 1):
                    self.cells.setdefault((cx, cy), []).append(i)

    def near(self, pts, pad=4.0):
        lo, hi = pts.min(0) - pad, pts.max(0) + pad
        found = set()
        for cx in range(math.floor(lo[0] / self.CELL), math.floor(hi[0] / self.CELL) + 1):
            for cy in range(math.floor(lo[1] / self.CELL), math.floor(hi[1] / self.CELL) + 1):
                found.update(self.cells.get((cx, cy), ()))
        idx = np.array(sorted(found), int)
        return self.seg[idx], self.gap[idx]

    @staticmethod
    def clearance(pts, seg, gap):
        """Je Punkt: Luft bis zur nächsten Kante minus Sollabstand (negativ = zu nah oder dahinter) und die Richtung davon weg."""
        if len(seg) == 0:
            return np.full(len(pts), 9.0), np.zeros((len(pts), 2))
        a, d = seg[:, :2], seg[:, 2:4] - seg[:, :2]
        rel = pts[:, None] - a[None]
        t = np.clip((rel * d).sum(2) / np.maximum((d * d).sum(1), 1e-9), 0.0, 1.0)
        off = rel - t[..., None] * d
        dist = np.hypot(off[..., 0], off[..., 1])
        side = (rel * seg[None, :, 4:6]).sum(2)
        best = dist.min(1)
        # an einer Ecke sind zwei Kanten gleich nah: draußen ist, wer vor einer von beiden liegt
        tie = dist < best[:, None] + 1e-3
        outside = (tie & (side > -1e-4)).any(1)
        k = np.where(tie, np.where(outside[:, None], side, -np.abs(side)), -1e9).argmax(1)
        i = np.arange(len(pts))
        sign = np.where(outside, 1.0, -1.0)
        away = off[i, k] * sign[:, None]
        ln = np.hypot(away[:, 0], away[:, 1])
        away = np.where(ln[:, None] > 0.02, away / np.maximum(ln, 1e-9)[:, None], seg[k, 4:6])
        return np.where(outside, best, -np.minimum(best, 3.0)) - gap[k], away


def headings(pts, start, arm=HL * AXLE):
    """Fahrtrichtung eines Autos, dessen Mitte den Punkten folgt und dessen Hinterachse nachläuft (wie `TrafficSim._heading`)."""
    d = np.array(start, float)
    out = [d]
    for i in range(1, len(pts)):
        rear = pts[i - 1] - d * arm
        d = pts[i] - rear
        d = d / (np.hypot(*d) or 1.0)
        out.append(d)
    return np.array(out)


BODY = np.array([(a, b) for a in (-1.0, -0.6, -0.2, 0.2, 0.6, 1.0) for b in (-1.0, 1.0)])


def body_clearance(pts, dirs, walls, hl=HL, hw=HW):
    seg, gap = walls.near(pts)
    right = np.stack([dirs[:, 1], -dirs[:, 0]], 1)
    probe = pts[:, None] + dirs[:, None] * (BODY[None, :, 0:1] * hl) + right[:, None] * (BODY[None, :, 1:2] * hw)
    room, away = Walls.clearance(probe.reshape(-1, 2), seg, gap)
    return room.reshape(len(pts), -1), away.reshape(len(pts), -1, 2)


def best_bend(a, da, b, db, walls, seed, size=(HL, HW)):
    """Der weiteste Bogen: Wo eine Hausecke eng steht, ist ein später Beginn besser als ein früher (sonst legt sich die Linie wie eine Schnur
    um den Bordstein und knickt dort). Probiert deshalb mehrere Längen der geraden Stücke und nimmt den mit dem größten Radius."""
    a, da, b, db = (np.array(v, float) for v in (a, da, b, db))
    cross = da[0] * db[1] - da[1] * db[0]
    tries = [(0.0, 0.0)]
    if abs(cross) > 0.3:
        rel = b - a
        la = (rel[0] * db[1] - rel[1] * db[0]) / cross                # Weg bis zum Schnittpunkt der beiden Geraden
        lb = (rel[0] * da[1] - rel[1] * da[0]) / cross
        if la > 2.5 and lb > 2.5:
            long = max(la, lb)
            tries += [(max(0.0, la - t), max(0.0, lb - t)) for t in np.arange(3.5, long - 0.5, 1.25)]
    best, best_key = None, None
    for ca, cb in tries:
        a2, b2 = a + da * ca, b - db * cb
        if ca + cb == 0.0:
            start = np.array(seed, float).reshape(-1, 2)
        else:
            p = a + da * la
            t = np.linspace(0, 1, 13)[:, None]
            start = (1 - t) ** 2 * a2 + 2 * t * (1 - t) * p + t ** 2 * b2
        pts, key = soft_bend(a2, da, b2, db, walls, start, size)
        key += 0.0015 * abs(ca - cb)
        if best_key is None or key < best_key:
            lead = [a[None]] if ca > 0.0 else []
            tail = [b[None]] if cb > 0.0 else []
            best, best_key = np.vstack(lead + [pts] + tail), key
    return best


def rounded(line, rounds=1):
    """Dieselbe Linie mit doppelt so vielen Punkten, die neuen auf einer Kurve durch die Nachbarn: Der Knick je Punkt halbiert sich."""
    p = np.asarray(line, float).reshape(-1, 2)
    for _ in range(rounds):
        if len(p) < 4:
            break
        q = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
        ln = np.hypot(*np.diff(q, axis=0).T)
        mid = (p[:-1] + p[1:]) / 2
        even = np.minimum(np.minimum(ln[:-2], ln[2:]) / np.maximum(ln[1:-1], 1e-6), 1.0)[:, None]      # neben langen Geraden vorsichtiger
        flat = (9 * (q[1:-2] + q[2:-1]) - q[:-3] - q[3:]) / 16
        mid = np.where((even > 0.5) & (ln[1:-1, None] < 2.0) & (np.maximum(ln[:-2], ln[2:])[:, None] < 2.5), flat, mid)
        p = np.insert(p, np.arange(1, len(p)), mid, axis=0)
    return p


def soft_bend(a, da, b, db, walls, seed, size=(HL, HW)):
    """Weicher Bogen von `a` (Richtung `da`) nach `b` (Richtung `db`) und seine Note (kleiner ist besser: 1/Radius und Strafe für zu
    wenig Abstand). `seed`: grober Bogen, von dem aus gerechnet wird."""
    a, da, b, db = (np.array(v, float) for v in (a, da, b, db))
    pts = np.array(seed, float).reshape(-1, 2)
    best, best_key = pts, 9.0
    rules = []                                                    # [Punkt, Richtung, Mindestwert von p·n]
    for turn in range(26):
        ln = np.hypot(*np.diff(pts, axis=0).T).sum()
        n = max(5, round(ln / STEP))
        h = ln / n
        if len(pts) != n + 1:                                     # gleichmäßig neu verteilen (die Länge ändert sich beim Glätten)
            c = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(pts, axis=0).T))])
            s = np.linspace(0, c[-1], n + 1)
            pts = np.stack([np.interp(s, c, pts[:, k]) for k in (0, 1)], 1)
            rules = []
        # Unbekannte: Punkte 2 … n-2; je ein Punkt vor `a` und hinter `b` auf der Geraden, damit die Krümmung bei null beginnt
        fixed = {-1: a - da * h, 0: a, 1: a + da * h, n - 1: b - db * h, n: b, n + 1: b + db * h}
        free = [i for i in range(2, n - 1)]
        at = {p: k for k, p in enumerate(free)}
        m = len(free)
        rows, rhs = [], []

        def term(points, factors, w):
            row, r = np.zeros(2 * m), np.zeros(2)
            for p, f in zip(points, factors):
                if p in at:
                    row[at[p]] += f * w
                else:
                    r -= np.array(fixed[p]) * f * w
            for k in (0, 1):
                full = np.zeros(2 * m)
                full[k * m:(k + 1) * m] = row[:m]
                rows.append(full)
                rhs.append(r[k])
        for i in range(-1, n - 1):
            edge = min(i + 1, n - 2 - i)
            term((i, i + 1, i + 2, i + 3), (-1, 3, -3, 1), 0.3 if edge < 3 else 1.0)     # Ein- und Auslauf dürfen kürzer sein
        for i in range(0, n + 1):
            term((i - 1, i, i + 1), (1, -2, 1), FLAT)
        for p, d, c, w in rules:
            if p in at:
                full = np.zeros(2 * m)
                full[at[p]], full[m + at[p]] = d[0] * w, d[1] * w
                rows.append(full)
                rhs.append(c * w)
        x = np.linalg.lstsq(np.array(rows), np.array(rhs), rcond=None)[0]
        pts = pts.copy()
        pts[0], pts[1], pts[n - 1], pts[n] = fixed[0], fixed[1], fixed[n - 1], fixed[n]
        pts[2:n - 1, 0], pts[2:n - 1, 1] = x[:m], x[m:]
        dirs = headings(pts, da, size[0] * AXLE)
        room, away = body_clearance(pts, dirs, walls, *size)
        worst = room.min()
        tight = 1.0 / min_radius(pts)
        key = max(0.0, -worst - 0.02) * 3.0 + tight
        if turn > 2 and key < best_key:
            best, best_key = pts, key
        if turn > 3 and worst > -0.02:
            break
        new = []
        for i in range(2, n - 1):
            k = room[i].argmin()
            if room[i, k] < 0.0:
                d = away[i, k]
                new.append((i, d, float(pts[i] @ d) - room[i, k] + 0.03, 0.35))
        # alte Regeln verblassen, damit sich der Bogen von einer Kante wieder lösen kann
        rules = [(p, d, c, w * 0.8) for p, d, c, w in rules if w > 0.05 and float(pts[p] @ d) < c + 0.06] + new
    return best, best_key


def parked_room(before, line, after, walls):
    """Luft (m) des Lieferwagens zu den parkenden Autos auf dem Bogen `line` samt den ersten Metern danach; negativ = er streift eines."""
    q = np.vstack([np.asarray(before, float), np.asarray(line, float)[1:], np.asarray(after, float)[1:]])
    c = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(q, axis=0).T))])
    keep = np.concatenate([[True], np.diff(c) > 1e-6])
    q, c = q[keep], c[keep]
    s = np.arange(0.0, c[-1], 0.2)
    q = np.stack([np.interp(s, c, q[:, k]) for k in (0, 1)], 1)
    d = q[1] - q[0]
    seg, gap = walls.near(q)
    cars = Walls.__new__(Walls)
    cars.near = lambda _pts: (seg[gap == walls.car_gap], np.zeros(int((gap == walls.car_gap).sum())))
    return float(body_clearance(q, headings(q, d / np.hypot(*d), VAN[0] * AXLE), cars, *VAN)[0].min())


def min_radius(pts):
    """Kleinster Radius über etwa 2 m Weg."""
    v = np.diff(np.asarray(pts, float).reshape(-1, 2), axis=0)
    ln = np.hypot(v[:, 0], v[:, 1])
    ang = np.unwrap(np.arctan2(v[:, 1], v[:, 0]))
    best = 1e9
    for i in range(len(v)):
        j = i
        run = 0.0
        while j + 1 < len(v) and run < 2.0:
            run += (ln[j] + ln[j + 1]) / 2
            j += 1
        if run > 1.2:
            best = min(best, run / max(abs(ang[j] - ang[i]), 1e-9))
    return best
