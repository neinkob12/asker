"""Vorzeige-Platz, Leute: Haare und Bärte als Strähnen-Karten (dünne Bänder mit einem Bild vieler Haare), im Code gewachsen.

Jede Karte startet an einem Punkt der Kopfhaut, folgt einem Kämm-Feld (weg vom Wirbel oder vom Scheitel), fällt mit der Schwerkraft und
rutscht am Kopf (bei langem Haar auch an Schultern und Kleidung) ab. Alles fest aus einem Seed. Bild dazu: `strand_atlas`.
"""
import math

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

FEWER, WIDER = 0.62, 1.32          # weniger, dafür breitere Karten (Auftrag 68, Runde 2: Dreiecke)
COLS = 8                 # Spalten im Bild: je eine andere Strähne (0..4 dicht, 5..7 licht für den Rand)


def strand_atlas(size=1024, seed=5):
    """RGBA: R Helligkeit je Haar, G Tiefe (dunkel zwischen den Haaren), B 0 Wurzel .. 1 Spitze, A Deckung."""
    from PIL import Image, ImageDraw
    rng = np.random.default_rng(seed)
    W, H, SS = size, size * 2, 2
    out = np.zeros((H, W, 4), np.float32)
    cw = W // COLS
    for c in range(COLS):
        lum = Image.new("L", (cw * SS, H * SS), 0)
        alp = Image.new("L", (cw * SS, H * SS), 0)
        dl, da = ImageDraw.Draw(lum), ImageDraw.Draw(alp)
        n = [120, 105, 92, 80, 66, 40, 22, 7][c]
        for k in range(n):
            u = k / n                                  # hinten zuerst (dunkler), vorn heller
            x0 = rng.normal(0.5, 0.20)
            x0 = min(max(x0, 0.07), 0.93)
            sp = (x0 - 0.5) * rng.uniform(0.6, 1.0) + rng.normal(0, 0.05)
            x1 = min(max(0.5 + sp * rng.uniform(0.35, 1.1), 0.05), 0.95)
            ln = 1.0 - abs(rng.normal(0, 0.24 + 0.10 * (c > 4))) - 0.45 * abs(x0 - 0.5)
            ln = min(max(ln, 0.28), 0.995)
            amp, fr, ph = rng.uniform(0.0, 0.022), rng.uniform(1.0, 3.0), rng.uniform(0, 6.28)
            pts = []
            t0 = abs(rng.normal(0, 0.035)) + (0.05 * rng.random() if c > 4 else 0)
            for i in range(41):
                t = t0 + (1 - t0) * i / 40
                x = x0 + (x1 - x0) * (t ** 1.4) + amp * math.sin(ph + fr * 6.28 * t) * t
                pts.append((x * cw * SS, t * ln * H * SS))
            b = int(np.clip(60 + 150 * u + rng.normal(0, 26), 25, 255))
            w = rng.uniform(0.9, 1.7) * SS * size / 1024
            for i in range(40):
                t = i / 40
                ww = max(1, int(round(w * (1.0 if t < 0.7 else 1.0 - 0.75 * (t - 0.7) / 0.3))))
                dl.line([pts[i], pts[i + 1]], fill=b, width=ww)
                da.line([pts[i], pts[i + 1]], fill=255, width=ww)
        L = np.asarray(lum.resize((cw, H), Image.BOX), np.float32) / 255
        A = np.asarray(alp.resize((cw, H), Image.BOX), np.float32) / 255
        L = L / np.maximum(A, 1e-3)
        # Farbe unter die durchsichtigen Stellen ziehen (sonst dunkle Ränder in den kleinen Stufen)
        for _ in range(6):
            k = A < 0.02
            q = (np.roll(L, 1, 1) + np.roll(L, -1, 1) + np.roll(L, 1, 0) + np.roll(L, -1, 0)) / 4
            L[k] = q[k]
        L = np.where(A < 0.02, 0.5, L)
        row = np.linspace(0, 1, H)[:, None]
        A = A * np.clip(row / 0.03, 0, 1)
        out[:, c * cw:(c + 1) * cw] = np.stack([np.clip(L, 0, 1), np.clip(0.35 + 0.75 * L, 0, 1), np.broadcast_to(row, L.shape), A], -1)
    return (np.clip(out, 0, 1) * 255).astype(np.uint8)


STYLES = {
    # len: Länge in m (oben, Seite, hinten), thick: Fülle in m, lift: Wurzel steht ab, part: Scheitel x in m (None = Wirbel), grav: Schwerkraft,
    # wave: Wellen (Stärke, Länge), n: Karten, w: Breite, back: nach hinten gekämmt, rand: Unordnung
    "kurz": dict(len=(0.045, 0.017, 0.015), thick=0.014, lift=0.45, part=None, grav=0.35, wave=(0.002, 0.05), n=2900, w=0.0105, back=-0.35, rand=0.28),
    "seite": dict(len=(0.064, 0.022, 0.018), thick=0.015, lift=0.42, part=0.040, grav=0.45, wave=(0.0025, 0.06), n=3000, w=0.0085, back=0.42, rand=0.20),
    "zurueck": dict(len=(0.095, 0.032, 0.035), thick=0.018, lift=0.16, part=None, grav=0.55, wave=(0.003, 0.08), n=2200, w=0.012, back=1.6, rand=0.22),
    "kurz2": dict(len=(0.040, 0.015, 0.013), thick=0.013, lift=0.42, part=None, grav=0.35, wave=(0.002, 0.05), n=3100, w=0.0080, back=-0.10, rand=0.24),
    "duenn": dict(len=(0.040, 0.018, 0.016), thick=0.009, lift=0.22, part=0.042, grav=0.50, wave=(0.002, 0.06), n=2300, w=0.0085, back=0.60, rand=0.18),
    "wuschel": dict(len=(0.085, 0.030, 0.026), thick=0.020, lift=0.16, part=-0.030, grav=0.75, wave=(0.0050, 0.045), n=2900, w=0.011, back=0.45, rand=0.24),
    "kinn": dict(len=(0.170, 0.135, 0.110), thick=0.019, lift=0.5, part=-0.032, grav=0.85, wave=(0.008, 0.070), n=2100, w=0.013, back=0.28, rand=0.20),
    "stoppel": dict(len=(0.009, 0.005, 0.005), thick=0.004, lift=1.1, part=None, grav=0.0, wave=(0.001, 0.01), n=5200, w=0.0045, back=0.0, rand=0.5),
    "locken": dict(len=(0.070, 0.045, 0.045), thick=0.040, lift=1.1, part=None, grav=0.10, wave=(0.012, 0.028), n=2400, w=0.012, back=0.0, rand=0.8),
    "kurzwellig": dict(len=(0.095, 0.075, 0.055), thick=0.030, lift=0.40, part=-0.03, grav=0.95, wave=(0.007, 0.05), n=2300, w=0.013, back=0.35, rand=0.35),
    "afro": dict(len=(0.075, 0.065, 0.060), thick=0.070, lift=2.6, part=None, grav=0.0, wave=(0.010, 0.022), n=3000, w=0.013, back=0.0, rand=0.9),
    "bob": dict(len=(0.205, 0.165, 0.135), thick=0.014, lift=0.36, part=0.026, grav=1.0, wave=(0.003, 0.10), n=2100, w=0.014, back=0.20, rand=0.12),
    "lang": dict(len=(0.36, 0.33, 0.33), thick=0.014, lift=0.36, part=0.020, grav=1.0, wave=(0.009, 0.13), n=2100, w=0.014, back=0.30, rand=0.16),
    "wellen": dict(len=(0.38, 0.36, 0.34), thick=0.032, lift=0.45, part=-0.03, grav=0.95, wave=(0.016, 0.085), n=1600, w=0.019, back=0.15, rand=0.25),
    "zopf": dict(len=(0.26, 0.20, 0.16), thick=0.010, lift=0.15, part=None, grav=0.0, wave=(0.001, 0.1), n=2300, w=0.010, back=0.0, rand=0.05, tie=(0.0, 0.055, -0.108), tail=0.30),
    "dutt": dict(len=(0.26, 0.20, 0.16), thick=0.010, lift=0.15, part=None, grav=0.0, wave=(0.001, 0.1), n=2300, w=0.010, back=0.0, rand=0.05, tie=(0.0, 0.085, -0.098), bun=0.036),
}


class Head:
    """Kopfhaut in der hängenden Haltung: Dreiecke mit Haarmaske 0..1, dazu alles, woran Haar abrutscht."""

    def __init__(self, v, tris, dens, eye_y, solid_v=None, solid_t=None):
        self.v, self.t, self.d = v, tris, dens
        self.bvh = BVHTree.FromPolygons([Vector(p) for p in v], [tuple(t) for t in tris])
        self.solid = BVHTree.FromPolygons([Vector(p) for p in solid_v], [tuple(t) for t in solid_t]) if solid_v is not None else None
        top = v[dens > 0.5]
        self.c = np.array([0, eye_y + 0.035, (top[:, 2].min() + v[:, 2].max()) / 2 - 0.012])
        self.top = top[:, 1].max()
        self.eye_y = eye_y

    def sample(self, n, rng, lo=0.45, power=1.0):
        a, b, c = (self.v[self.t[:, k]] for k in range(3))
        cr = np.cross(b - a, c - a)
        ar = np.linalg.norm(cr, axis=1) / 2
        m = self.d[self.t].mean(1)
        p = ar * np.clip((m - lo) / (1 - lo), 0, 1) ** power
        ix = rng.choice(len(p), n, p=p / p.sum())
        r1, r2 = np.sqrt(rng.random(n)), rng.random(n)
        w = np.stack([1 - r1, r1 * (1 - r2), r1 * r2], 1)
        pos = (self.v[self.t[ix]] * w[..., None]).sum(1)
        nor = cr[ix] / np.maximum(np.linalg.norm(cr[ix], axis=1, keepdims=True), 1e-9)
        return pos, nor, (self.d[self.t[ix]] * w).sum(1)


def _norm(a):
    return a / max(float(np.linalg.norm(a)), 1e-9)


def _push(bvh, p, dist, reach=0.09):
    """Hält einen Punkt `dist` über der Fläche; gibt (Ort, Flächennormale oder None)."""
    hit = bvh.find_nearest(Vector(p), reach)
    if hit[0] is None:
        return p, None
    q, n = np.array(hit[0]), np.array(hit[1])
    s = float((p - q) @ n)
    if s < dist:
        p = p + n * (dist - s)
    return p, n


def card(cards, pts, nors, w0, w1, col, tone, flip, twist=0.0):
    cards.append((np.array(pts), np.array(nors), w0, w1, col, tone, flip, twist))


def lt0(st):
    return st["len"][0]


def grow(head, style, seed, share=1.0):
    st = dict(STYLES[style]) if isinstance(style, str) else dict(style)
    rng = np.random.default_rng(seed)
    short = st["len"][0] < 0.066
    n = int(st["n"] * share * (FEWER * 1.75 if short else FEWER))          # kurzes Haar: viele schmale Strähnen, breite sehen wie Federn aus
    pos, nor, den = head.sample(n, rng, power=0.7)
    if st["part"] is not None and style != "seite":                  # am Scheitel dichter, sonst liegt dort ein Streifen Kopfhaut frei
        a, b, c = head.sample(9000, rng, power=0.7)
        k = np.nonzero((np.abs(a[:, 0] - st["part"]) < 0.007) & (a[:, 1] > head.eye_y + 0.055))[0][:260 if lt0(st) > 0.12 else 150]
        pos, nor, den = np.concatenate([a[k], pos]), np.concatenate([b[k], nor]), np.concatenate([c[k], den])
        n += len(k)
    cards = []
    whorl = np.array([0.012, head.top, head.c[2] - 0.045])
    lt, ls, lb = st["len"]
    tie = np.array(st["tie"]) + np.array([0, head.eye_y, head.c[2]]) if "tie" in st else None
    for i in range(n):
        p, nn = pos[i], nor[i]
        side = min(1.0, abs(p[0]) / 0.072)
        low = np.clip((head.eye_y + 0.075 - p[1]) / 0.06, 0, 1)
        back = np.clip((head.c[2] - 0.02 - p[2]) / 0.05, 0, 1)
        ln = lt * (1 - low) + low * (lb * back + ls * (1 - back))
        ln *= rng.uniform(0.72, 1.08) if lt < 0.12 or rng.random() < 0.65 else rng.uniform(0.45, 0.85)      # Stufen und unruhige Spitzen
        under = i % 4 == 0 and i > (260 if short else 150) and st["lift"] < 0.9 and lt < 0.12                 # Unterhaar: kurz und eng am Kopf, damit nirgends Haut durchscheint
        if under:
            ln = min(ln, 0.030)
        edge = np.clip((den[i] - 0.45) / 0.4, 0, 1)            # am Haaransatz kürzer und lichter
        if lt < 0.12:
            ln *= 0.55 + 0.45 * edge
        # Kämm-Richtung in der Tangentialebene
        if tie is not None:
            d = tie - p
        elif st["part"] is not None and (p[1] > head.eye_y + 0.045 or lt > 0.12):
            k = np.tanh((p[0] - st["part"]) / 0.010)
            d = np.array([k, -0.55 * side - 0.1, -0.35 * back + (0.28 if p[2] > head.c[2] + 0.05 else 0.0)])
            d[2] -= st["back"]
            if lt > 0.12:
                d[0] = (1.0 if p[0] + rng.normal(0, 0.002) > st["part"] else -1.0)
                d = d * (1 - low) + low * np.array([0.12 * d[0], -1.0, -0.15])
        else:
            d = p - whorl
            if low > 0:
                d = d * (1 - low) + low * np.array([0.0, -0.09, -0.025])
            d[2] -= st["back"] * np.linalg.norm(d)
            d[1] -= 0.6 * low * 0.1
        d = _norm(d)
        d = _norm(d + rng.normal(0, st["rand"], 3) * 0.6)
        d = _norm(d - nn * (d @ nn) + 1e-6)
        layer = st["thick"] * (rng.random() ** 1.3) * (0.35 + 0.65 * edge) + 0.0015
        if low > 0.5 and lt < 0.12:
            layer *= 0.5
        if under:
            layer = 0.0012
        segs = 2 if ln < 0.035 else (3 if ln < 0.06 else (4 if ln < 0.12 else 8))
        step = ln / segs
        q = p - nn * 0.002
        if st["part"] is not None and tie is None and p[1] > head.eye_y + 0.055 and abs(p[0] - st["part"]) < 0.010:
            q = q - d * rng.uniform(0.0015, 0.0045)              # Wurzeln greifen über den Scheitel: nur eine feine Linie bleibt frei
        v = _norm(nn * st["lift"] * (0.4 + rng.random()) + d)
        pts, ns = [q.copy()], [nn.copy()]
        ph, ax = rng.uniform(0, 6.28), _norm(np.cross(d, nn))
        nlast = nn
        done = False
        for k in range(segs):
            t = (k + 1) / segs
            hang = st["grav"]
            if tie is not None:
                to = tie - q
                dist = np.linalg.norm(to)
                if dist < step * 1.2:
                    pts.append(tie + rng.normal(0, 0.004, 3))
                    ns.append(nlast)
                    done = True
                    break
                v = _norm(v * 0.4 + to / dist)
            else:
                v = _norm(v + d * (0.22 if lt < 0.12 else 0.22 * max(0.0, 1 - 4 * t)) + np.array([0, -1.0, 0]) * hang * (0.30 if lt < 0.12 else 0.25 + 1.3 * t))
            if tie is None and lt > 0.12 and q[1] < head.eye_y + 0.062 and q[2] > head.c[2] + 0.030 and abs(q[0]) < 0.072:
                v = _norm(v + np.array([1.6 if d[0] > 0 else -1.6, 0.0, -0.8]))      # Gesicht frei halten
            wv = st["wave"][0] * math.sin(ph + 6.283 * t * ln / st["wave"][1]) * min(1, t * 2)
            q = q + v * step + ax * wv * (0.6 if lt < 0.12 else 0.35)
            q, hn = _push(head.bvh, q, layer * (min(1.0, 0.4 + t) if lt < 0.12 else min(1.0, 0.10 + 0.9 * t * ln / 0.045)))
            if head.solid is not None and q[1] < head.eye_y - 0.06:
                q, sn = _push(head.solid, q, 0.006 + layer * 0.6, 0.06)
                if sn is not None and hn is None:
                    hn = sn
                    if sn[1] > 0.25 and lt > 0.12:              # auf der Schulter gleitet Haar nach vorn oder hinten, nicht nach außen
                        v = _norm(v * np.array([0.25, 1, 1]) + np.array([0, 0, 0.7 if q[2] > head.c[2] - 0.02 else -0.7]))
            if lt > 0.12 and tie is None and abs(q[0]) > (0.086 if q[1] < head.eye_y - 0.03 else 0.098) and q[1] < head.eye_y + 0.06:
                # ab dem Kiefer fällt Haar gerade am Hals herunter und legt sich vor oder hinter die Schulter, statt als Glocke abzustehen
                lim = 0.086 if q[1] < head.eye_y - 0.03 else 0.098
                x = lim + (abs(q[0]) - lim) * 0.45
                q = np.array([math.copysign(x, q[0]), q[1], q[2]])
                if head.solid is not None:
                    vor = 1.0 if q[2] > head.c[2] - 0.015 else -1.0
                    for _ in range(6):
                        o, on, _f, _d = head.solid.find_nearest(Vector(q), 0.06)
                        if o is None or float((q - np.array(o)) @ np.array(on)) > 0.005 + layer * 0.5:
                            break
                        q = q + np.array([0, 0.002, 0.006 * vor])
            if hn is not None:
                nlast = _norm(nlast * 0.35 + hn)
                v = _norm(v - hn * min(0.0, float(v @ hn)))
            else:
                nlast = _norm(nlast * 0.8 + np.array([q[0], 0, q[2] - head.c[2]]) * 4.0)
            pts.append(q.copy())
            ns.append(nlast.copy())
        if lt > 0.12 and tie is None:
            # Knicke ausbügeln, danach wieder über die Haut heben
            a = np.array(pts)
            for _ in range(3):
                a[1:-1] = a[1:-1] * 0.4 + (a[:-2] + a[2:]) * 0.3
            for k in range(1, len(a)):
                a[k], _ = _push(head.bvh, a[k], (layer * 0.8) * min(1.0, 0.10 + 0.9 * k / segs * ln / 0.045) + 0.001, 0.05)
            pts = list(a)
        col = int(rng.integers(0, 5)) if edge > 0.85 else int(rng.integers(3, COLS))
        w = st["w"] * (WIDER * 0.5 if short else WIDER) * rng.uniform(0.5, 1.2) * (0.5 + 0.5 * edge)
        card(cards, pts, ns, w * 0.8, w * (0.75 if lt < 0.12 else 0.9), col, rng.random(), rng.random() < 0.5, rng.normal(0, 0.35))
    cards += fluff(head, st, seed + 5, share, tie, whorl)
    if tie is not None and "tail" in st:
        for i in range(int(150 * share)):
            r = 0.013 * math.sqrt(rng.random())
            a = rng.uniform(0, 6.283)
            q = tie + np.array([math.cos(a) * r, math.sin(a) * r, 0])
            v = _norm(np.array([rng.normal(0, 0.16), 0.15 + rng.normal(0, 0.1), -1.0]))
            pts, ns = [q.copy()], [np.array([0, 0.4, -0.9])]
            ph = rng.uniform(0, 6.28)
            L = st["tail"] * rng.uniform(0.7, 1.05)
            for k in range(12):
                v = _norm(v + np.array([0, -0.42, 0]) + rng.normal(0, 0.03, 3))
                q = q + v * L / 12 + np.array([math.sin(ph + k * 0.5) * 0.0016, 0, 0])
                q, hn = _push(head.bvh, q, 0.012 + 0.02 * rng.random())
                if head.solid is not None:
                    q, _ = _push(head.solid, q, 0.010, 0.05)
                pts.append(q.copy())
                ns.append(_norm(np.array([math.cos(a), 0.0, -1.0 + 0.6 * math.sin(a)])))
            card(cards, pts, ns, 0.013, 0.012, int(rng.integers(0, 6)), rng.random(), rng.random() < 0.5, rng.normal(0, 0.8))
    if tie is not None and "bun" in st:
        R = st["bun"]
        c = tie + np.array([0, 0.006, -R * 0.55])
        for i in range(int(230 * share)):
            ax = _norm(np.array([0, 0.35, -1.0]) + rng.normal(0, 0.55, 3))
            u = _norm(np.cross(ax, [1.0, 0.2, 0]))
            w = np.cross(ax, u)
            a0, sweep, r = rng.uniform(0, 6.283), rng.uniform(1.6, 3.2), R * rng.uniform(0.78, 1.04)
            lat = rng.uniform(-0.75, 0.75)
            pts, ns = [], []
            for k in range(9):
                a = a0 + sweep * k / 8
                nn = _norm((u * math.cos(a) + w * math.sin(a)) * math.cos(lat) + ax * math.sin(lat))
                pts.append(c + nn * r * np.array([1.0, 0.95, 0.85]))
                ns.append(nn)
            card(cards, pts, ns, 0.012, 0.010, int(rng.integers(0, 6)), rng.random(), rng.random() < 0.5, 0.1)
    return cards


def fluff(head, st, seed, share, tie, whorl):
    """Feine kurze Härchen am Ansatz (weicher Übergang zur Stirn) und einzelne Haare, die vom Kopf abstehen (kein glatter Helm)."""
    rng = np.random.default_rng(seed)
    cards = []
    lt = st["len"][0]
    pos, nor, den = head.sample(int(16000 * share), rng, lo=0.12, power=0.0)
    rand = np.nonzero((den > 0.14) & (den < 0.80) & (pos[:, 1] > head.eye_y - 0.01) & (pos[:, 2] > head.c[2] - 0.045))[0][:int(800 * share)]
    for i in rand:
        p, nn = pos[i], nor[i]
        if tie is not None:
            d = tie - p
        elif st["part"] is not None:
            d = np.array([np.sign(p[0] - st["part"]) * 1.0, -0.25, -0.5 - st["back"]])
        else:
            d = np.array([p[0] * 6, 0.25, 0.35 - st["back"]])
        d = _norm(_norm(d) + rng.normal(0, 0.30, 3))
        d = _norm(d - nn * (d @ nn) + 1e-6)
        ln = rng.uniform(0.009, 0.022) * (0.5 + 0.7 * den[i])
        q, pts, ns = p - nn * 0.0008, [], []
        v = _norm(d + nn * rng.uniform(0.08, 0.30))
        for k in range(3):
            pts.append(q.copy())
            ns.append(nn)
            q = q + v * ln / 2
            q, _ = _push(head.bvh, q, 0.0006)
        card(cards, pts, ns, 0.0027, 0.0020, 7, 0.25 * rng.random(), rng.random() < 0.5, rng.normal(0, 0.2))
    frei = np.nonzero(den > 0.8)[0][:int((110 if lt > 0.12 else 70) * share)]
    for i in frei:
        p, nn = pos[i], nor[i]
        if tie is not None:
            d = _norm(tie - p)
        else:
            d = p - whorl
        d = _norm(d - nn * (d @ nn) + rng.normal(0, 0.25, 3))
        h = st["thick"] * 0.55
        q, v = p + nn * h * 0.4, _norm(d + nn * rng.uniform(0.02, 0.22))
        ln = rng.uniform(0.014, 0.028) if lt < 0.12 else rng.uniform(0.04, 0.09)
        pts, ns = [], []
        for k in range(5):
            pts.append(q.copy())
            ns.append(nn)
            v = _norm(v + np.array([0, -0.16, 0]) + rng.normal(0, 0.07, 3))
            q = q + v * ln / 4
        card(cards, pts, ns, 0.006, 0.005, 7, rng.random(), rng.random() < 0.5, rng.normal(0, 0.8))
    return cards


def beard(v, tris, dens, seed, length=0.016, n=900, share=1.0):
    """Kurzer Vollbart: viele schmale Karten, die eng an der Haut nach unten laufen; am Rand kürzer und lichter."""
    rng = np.random.default_rng(seed)
    h = Head.__new__(Head)
    h.v, h.t, h.d = v, tris, dens
    pos, nor, den = Head.sample(h, int(n * share), rng, lo=0.12, power=0.55)
    cards = []
    for i in range(len(pos)):
        nn = nor[i]
        k0 = np.clip((den[i] - 0.12) / 0.6, 0.12, 1)
        d = np.array([rng.normal(0, 0.22) + 1.5 * pos[i][0], -1.0, 0.10 + rng.normal(0, 0.18)])
        d = _norm(d - nn * (d @ nn))
        L = length * rng.uniform(0.6, 1.1) * (0.35 + 0.65 * k0)
        out = rng.uniform(0.15, 0.55)
        q, pts, ns = pos[i] - nn * 0.0006, [], []
        for k in range(2):
            pts.append(q.copy())
            ns.append(nn)
            q = q + _norm(d + nn * out) * L
        w = rng.uniform(0.0009, 0.0015)
        card(cards, pts, ns, w, w * 0.8, int(rng.integers(5, 7)), rng.random(), rng.random() < 0.5, rng.normal(0, 0.25))
    return cards


def mesh(cards, center, thin=1.0, seed=1, min_segs=2):
    """Bänder als Netz. `thin` < 1 lässt Karten weg und macht die übrigen breiter (ferne Stufen). Liefert dict mit Punkten, Normalen, Tangenten
    (Richtung der Strähne), UV, Ton je Karte und Dreiecken."""
    rng = np.random.default_rng(seed)
    P, N, T, UV, C, F = [], [], [], [], [], []
    wide = min(3.2, thin ** -0.62)
    base = 0
    for pts, nors, w0, w1, col, tone, flip, twist in cards:
        if rng.random() > thin:
            continue
        m = len(pts)
        if thin < 0.9 and m > 5:
            keep = list(range(0, m, 2 if thin > 0.2 else 4))
            if keep[-1] != m - 1:
                keep.append(m - 1)
            pts, nors = pts[keep], nors[keep]
            m = len(pts)
        d = np.gradient(pts, axis=0)
        d /= np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9)
        s = np.cross(d, nors)
        s /= np.maximum(np.linalg.norm(s, axis=1, keepdims=True), 1e-9)
        up = np.cross(s, d)
        s = s * math.cos(twist) + up * math.sin(twist)
        t = np.linspace(0, 1, m)[:, None]
        w = (w0 + (w1 - w0) * t) * wide / 2
        a, b = pts - s * w, pts + s * w
        u0, u1 = col / COLS + 0.004, (col + 1) / COLS - 0.004
        if flip:
            u0, u1 = u1, u0
        # weiche Normale: vom Kopf weg, leicht zu den Rändern gedreht (die Karte wirkt rund)
        out = pts - center
        out /= np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-9)
        nb = nors * 0.6 + out * 0.5
        for q, u, e in ((a, u0, -1), (b, u1, 1)):
            P.append(q)
            nn = nb + s * 0.35 * e
            N.append(nn / np.linalg.norm(nn, axis=1, keepdims=True))
            T.append(d)
            UV.append(np.concatenate([np.full((m, 1), u), t * 0.98 + 0.01], 1))
            C.append(np.full(m, tone))
        k = np.arange(m - 1)
        i0, i1, j0, j1 = base + k, base + k + 1, base + m + k, base + m + k + 1
        F.append(np.stack([i0, j0, i1], 1))
        F.append(np.stack([i1, j0, j1], 1))
        base += 2 * m
    return dict(v=np.concatenate(P), n=np.concatenate(N), t=np.concatenate(T), uv=np.concatenate(UV), c=np.concatenate(C), f=np.concatenate(F))
