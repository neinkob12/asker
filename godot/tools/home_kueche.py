"""Einrichtung der Küche in der eigenen Wohnung (Auftrag 67, docs/wohnung.md). Bauen: `build_home_models.py kueche`, aufgestellt von
scripts/home/home_kueche.gd. Maße der Zeile wie dort: x längs der Wand, z = 0 Mitte der Platte, Wand bei z = -0.298, Boden y = 0.
Die Werkzeuge oben (Haut über Gitter, Ringe, Stoffbahn, Griff, Teller, Pflanze) nutzt auch home_bad.py.
"""
from __future__ import annotations

import math
from functools import partial

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from shapely.geometry import box as sbox

import shopkit
from shopkit import Shop, disc, fit_text, mix, rot, rrect, seed, srgb

WEISS, SCHWARZ, CHROM, STAHL = "#eae7df", "#1c1c1e", "#d3d6d9", "#b9bdc1"
WAND = -0.298                       # Fliesen hinter der Zeile
PLATTE = 0.900                      # Oberkante der Arbeitsplatte


# --------------------------------------------------------------------------------------------------- Werkzeuge
def S(name, ground=True, wear=0.12, fett=0.0, **kw):
    p = Shop(name, ground=ground, **kw)
    p.wear, p.fett = wear, fett
    return p


def smooth(pts, n):
    """Weiche Kurve durch die Punkte (Catmull-Rom), n Stücke je Abschnitt."""
    q = [np.array(p, float) for p in pts]
    q = [2 * q[0] - q[1]] + q + [2 * q[-1] - q[-2]]
    out = []
    for i in range(1, len(q) - 2):
        a, b, c, d = q[i - 1:i + 3]
        for k in range(n):
            t = k / n
            out.append(tuple(0.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)))
    return out + [tuple(q[-2])]


def bend(pts, r, n=3):
    """Eckiger Weg mit runden Biegungen (Radius r), für Rohre, Griffe und Drähte."""
    q = [np.array(p, float) for p in pts]
    out = [q[0]]
    for a, b, c in zip(q, q[1:], q[2:]):
        u, v = a - b, c - b
        lu, lv = np.linalg.norm(u), np.linalg.norm(v)
        k = min(r, lu * 0.49, lv * 0.49)
        s, e = b + u / lu * k, b + v / lv * k
        for i in range(n + 1):
            t = i / n
            out.append(s * (1 - t) ** 2 + 2 * b * t * (1 - t) + e * t * t)
    return [tuple(v) for v in out + [q[-1]]]


def normals(g, close=False):
    n, m, _ = g.shape
    idx = np.arange(n * m).reshape(n, m)
    a, b, c, d = idx[:-1, :-1], idx[1:, :-1], idx[1:, 1:], idx[:-1, 1:]
    tri = np.concatenate([np.stack([a, b, c], -1).reshape(-1, 3), np.stack([a, c, d], -1).reshape(-1, 3)])
    pos = g.reshape(-1, 3)
    f = np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]])
    nn = np.zeros_like(pos)
    for k in range(3):
        np.add.at(nn, tri[:, k], f)
    if close:
        nn[idx[:, 0]] = nn[idx[:, -1]] = nn[idx[:, 0]] + nn[idx[:, -1]]
    for row in (0, n - 1):
        if np.ptp(g[row], axis=0).max() < 1e-6:
            nn[idx[row]] = nn[idx[row]].sum(axis=0)
    nn /= np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-12)
    return nn.reshape(n, m, 3), tri


def skin(p, mat, g, color="#ffffff", close=False, flip=False, cell=None, size=None, uv=None):
    """Haut über ein Gitter [Reihe][Spalte]. `close`: Spalten schließen sich, `flip`: schaut zur anderen Seite, `cell`: Bild über die ganze
    Fläche, `size`: Meter je Kachel, sonst Lage nach der Richtung der Fläche."""
    g = np.asarray(g, float)
    if close:
        g = np.concatenate([g, g[:, :1]], axis=1)
    n, m, _ = g.shape
    nn, tri = normals(g, close)
    if flip:
        nn = -nn
    lay = None
    if cell:
        lay, u0, v0, uw, vh = shopkit.SHEET.rect(cell)
        v, u = np.meshgrid(np.linspace(0, 1, n), np.linspace(0, 1, m), indexing="ij")
        if uv is not None:
            u, v = uv
        uv = np.stack([u0 + uw * u, v0 + vh * v], -1)
    elif size:
        du = np.r_[0, np.cumsum(np.linalg.norm(np.diff(g, axis=1), axis=2).max(axis=0))]
        dv = np.r_[0, np.cumsum(np.linalg.norm(np.diff(g, axis=0), axis=2).max(axis=1))]
        v, u = np.meshgrid(dv / size, du / size, indexing="ij")
        uv = np.stack([u, v], -1)
    col = color if isinstance(color, str) or np.ndim(color) == 1 else np.asarray(color, float).reshape(-1, 3)
    p.add(mat, g.reshape(-1, 3), nn.reshape(-1, 3), tri, col, uv=None if uv is None else uv.reshape(-1, 2), layer=lay)


def oval(w, d, y, e=2.0, n=28, c=(0, 0), back=None):
    """Ring in der Waagerechten: Superellipse mit Breite w, Tiefe d. `back`: hintere Hälfte (−z) mit eigenem Exponenten (Eiform, D-Form)."""
    out = []
    for k in range(n):
        a = 2 * math.pi * k / n
        s, co = math.sin(a), math.cos(a)
        ex = 2 / (back if back and co < 0 else e)
        out.append((c[0] + w / 2 * math.copysign(abs(s) ** ex, s), y, c[1] + d / 2 * math.copysign(abs(co) ** ex, co)))
    return out


def ringbox(w, d, y, r, q=4, c=(0, 0)):
    """Ring in der Waagerechten: Rechteck mit runden Ecken."""
    out = []
    for cx, cz, a0 in ((1, 1, 90), (1, -1, 0), (-1, -1, -90), (-1, 1, -180)):
        for k in range(q + 1):
            a = math.radians(a0 - 90 * k / q)
            out.append((c[0] + cx * (w / 2 - r) + r * math.cos(a), y, c[1] + cz * (d / 2 - r) + r * math.sin(a)))
    return out


def turned(p, turn, at=(0, 0, 0)):
    """Lage relativ zur jetzigen; gibt die alte zurück (p.at, p.turn = alt)."""
    old = (p.at, p.turn)
    p.at, p.turn = p.turn @ np.asarray(at, float) + p.at, p.turn @ turn
    return old


def back(p, old):
    p.at, p.turn = old


def cloth(p, g, t, mat="stoff", color="#ffffff", cell=None, size=0.3, uv=None):
    """Stoffbahn mit Dicke: Vorderseite, Rückseite und runder Rand. `g` ist die Mittelfläche."""
    g = np.asarray(g, float)
    nn, _ = normals(g)
    a, b = g + nn * t / 2, g - nn * t / 2
    skin(p, mat, a, color, cell=cell, size=size, uv=uv)
    skin(p, mat, b, color, cell=cell, size=size, uv=uv, flip=True)

    def ring(v):
        return np.concatenate([v[0, :], v[1:, -1], v[-1, -2::-1], v[-2:0:-1, 0]])
    ra, rb, rm = ring(a), ring(b), ring(g)
    inn = ring(np.broadcast_to(g.mean(axis=(0, 1)), g.shape))
    out = rm - inn
    out /= np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-9)
    col = color if isinstance(color, str) or np.ndim(color) == 1 else ring(np.asarray(color, float))
    rim = np.stack([ra, rm + out * t * 0.35, rb])
    if cell:
        n, m, _ = g.shape
        v, u = np.meshgrid(np.linspace(0, 1, n), np.linspace(0, 1, m), indexing="ij") if uv is None else (uv[1], uv[0])
        ru, rv = ring(u[..., None])[:, 0], ring(v[..., None])[:, 0]
        ru, rv = np.r_[ru, ru[:1]], np.r_[rv, rv[:1]]
        _edge(p, mat, rim, "#ffffff", cell, (np.stack([ru] * 3), np.stack([rv] * 3)))
    else:
        _edge(p, mat, rim, col if isinstance(col, str) or np.ndim(col) == 1 else np.stack([np.r_[col, col[:1]]] * 3), None, None, size)


def _edge(p, mat, rim, color, cell, uv, size=None):
    rim = np.concatenate([rim, rim[:, :1]], axis=1)
    nn, _ = normals(rim, True)
    c = rim[1] - (rim[0] + rim[2]) / 2
    skin(p, mat, rim, color, cell=cell, uv=uv, size=size, flip=float((nn[1] * c).sum()) < 0)


def hang(L, w0, w1, folds, amp, n=22, m=25, droop=0.06, name="tuch", lean=0.0, hem=0.012):
    """Tuch an einem Haken: oben gerafft (w0), unten breit (w1) mit `folds` Falten der Tiefe `amp`. Mitte oben im Ursprung, Wand bei z = 0."""
    r = seed(name)
    ph = r.uniform(0, 6.28, 6)
    g = np.zeros((n, m, 3))
    for i in range(n):
        v = i / (n - 1)
        open_ = 1 - (1 - v) ** 2.2
        w = w0 + (w1 - w0) * open_
        a = amp * (0.35 + 0.65 * min(1, v * 3)) * (1 - 0.25 * v)
        for j in range(m):
            u = j / (m - 1) * 2 - 1
            q = u + 0.05 * math.sin(3 * math.pi * u + ph[0])
            f = math.cos(math.pi * folds * q + ph[1] + 0.5 * v) * 0.75 + 0.25 * math.cos(math.pi * folds * 1.7 * q + ph[2])
            x = q * w / 2 + 0.010 * v * math.sin(ph[3] + 4 * v) + lean * v
            z = 0.004 + a * (1 + f) * (1 - 0.35 * abs(u) ** 3)
            y = -L * v - droop * abs(u) ** 1.4 * (1 - v) * min(1, v * 6) - hem * v * (abs(u) + 0.6 * math.sin(2 * u + ph[4]))
            g[i, j] = (x, y, z)
    return g


def pull(p, c, l, out=0.030, r=0.005, vert=False, color=CHROM, mat="chrom"):
    """Bügelgriff mit runden Biegungen, sitzt mit den Füßen auf c."""
    c = np.asarray(c, float)
    ax = np.array([0, 1.0, 0]) if vert else np.array([1.0, 0, 0])
    z = np.array([0, 0, 1.0])
    p.tube(mat, bend([c - ax * l / 2 - z * 0.001, c - ax * l / 2 + z * out, c + ax * l / 2 + z * out, c + ax * l / 2 - z * 0.001], 0.010, 3), r, color, sides=8, cap=False)


def plate(p, r, at=(0, 0, 0), color=WEISS, turn=None, rand=None, seg=28):
    """Teller mit Fuß, Spiegel und Fahne."""
    old = turned(p, np.eye(3) if turn is None else turn, at)
    p.lathe("keramik", [(0, 0.003), (r * 0.54, 0.003), (r * 0.56, 0), (r * 0.62, 0), (r * 0.66, 0.004), (r * 0.985, 0.0175), (r, 0.0195), (r * 0.985, 0.0208)], color, seg=seg, crease=60)
    p.lathe("keramik", [(r * 0.985, 0.0208), (r * 0.72, 0.0105), (r * 0.62, 0.0068), (0, 0.0062)], rand or color, seg=seg, crease=60)
    back(p, old)


def blade(p, base, tip, width, color, bend_=0.0, fold=0.14, rows=4, wide=0.4):
    """Blatt mit Mittelrippe, beidseitig, unten dunkler; `wide` = Stelle der größten Breite."""
    base, tip = np.asarray(base, float), np.asarray(tip, float)
    d = tip - base
    s = np.cross(d, (0, 1.0, 0))
    s = s / np.linalg.norm(s) if np.linalg.norm(s) > 1e-6 else np.array([1.0, 0, 0])
    up = np.cross(s, d)
    up /= max(np.linalg.norm(up), 1e-9)
    c = np.array(srgb(color))
    pos, col = [], []
    for i in range(rows):
        t = i / (rows - 1)
        w = max(math.sin(math.pi * t ** (math.log(0.5) / math.log(wide))) if 0 < t < 1 else 0.0, 0.12 if i == 0 else 0.0)
        m = base + d * t + np.array([0, -bend_ * t * t, 0])
        for k in (-1, 0, 1):
            pos.append(m + s * width * 0.5 * w * k + up * (fold * width * abs(k) * w))
            col.append(np.clip(c * (0.62 + 0.45 * t) * (0.84 if k == 0 else 1.0), 0, 1))
    tri = []
    for r in range(rows - 1):
        for k in range(2):
            a = r * 3 + k
            tri += [(a, a + 1, a + 4), (a, a + 4, a + 3)]
    for sg in (1, -1):
        p.add("blatt", np.array(pos) + up * sg * 0.0005, [up * sg + (0, 0.35, 0)] * len(pos), tri, np.array(col) * (1 if sg > 0 else 0.85))


def pot(p, r, h, color, mat="keramik", at=(0, 0, 0), saucer=False):
    old = turned(p, np.eye(3), at)
    y0 = 0.006 if saucer else 0.0
    p.lathe(mat, [(0, y0), (r * 0.72, y0), (r * 0.76, y0 + 0.004), (r * 0.95, h * 0.80), (r, h * 0.82), (r, h - 0.002), (r * 0.985, h), (r * 0.90, h), (r * 0.87, h * 0.86)], color, seg=20)
    p.lathe("matt", [(r * 0.89, h * 0.88), (r * 0.5, h * 0.92), (0, h * 0.93)], "#3b2b20", seg=14, crease=80)
    if saucer:
        p.lathe(mat, [(0, 0), (r * 0.92, 0), (r * 1.06, 0.014), (r * 1.02, 0.014), (r * 0.9, 0.006), (0, 0.006)], mix(color, "#000000", 0.1), seg=20)
    back(p, old)


def cushion(p, mat, c, size, color, e=3.6, dome=0.012, turn=None, n=32, tile=0.12, piping=None):
    """Polster: weich gerundet, oben gewölbt, auf Wunsch mit Keder."""
    w, h, d = size
    rows = [(0.0, -0.5), (0.80, -0.5), (0.93, -0.42), (0.985, -0.22), (1.0, 0.0), (0.985, 0.24), (0.93, 0.42), (0.80, 0.5), (0.5, 0.5 + dome / h * 0.75), (0.0, 0.5 + dome / h)]
    old = turned(p, np.eye(3) if turn is None else turn, c)
    skin(p, mat, [oval(w * k, d * k, h * y, e, n) for k, y in rows], color, close=True, flip=True, size=None)
    if piping:
        ring = oval(w * 0.99, d * 0.99, h * 0.27, e, n)
        p.tube(mat, ring + ring[:1], 0.0028, piping, sides=5, cap=False)
    back(p, old)


def pic(p, cell, c, size, turn=None, mat="bild", flip=False):
    """Bild, das die Verdeckung nicht als Ganzes abdunkelt (kaum merkliches Eigenleuchten nimmt es heraus)."""
    old, p.glow = p.glow, max(p.glow, 0.05)
    p.label(cell, c, size, turn=turn, mat=mat, flip=flip)
    p.glow = old


def bag(p, cell, w, h, t, at=(0, 0, 0), turn=None, nx=8, ny=10, seam=0.010):
    """Gefüllte Tüte mit flacher Naht oben und unten, steht auf y = 0."""
    ph = seed(p.name + cell).uniform(0, 6.28, 4)
    old = turned(p, np.eye(3) if turn is None else turn, at)
    ys = [h, h - seam] + list(np.linspace(h - seam, seam, ny)[1:-1]) + [seam, 0.0]
    for side in (1, -1):
        g, uu, vv = [], [], []
        for y in ys:
            v = min(max((y - seam) / (h - 2 * seam), 0.0), 1.0)
            e = max(0.0, math.sin(math.pi * v)) ** 0.5
            row = []
            for i in range(nx + 1):
                u = (i / nx * 2 - 1) * side
                b = e * (1 - abs(u) ** 2.6)
                wr = 0.0035 * (math.sin(u * 8 + v * 6 + ph[0]) + math.sin(u * 3 - v * 13 + ph[1])) * (1 - abs(u) ** 6) * (1 if 0 < v < 1 else 0.2)
                row.append((u * w / 2 * (1 - 0.08 * e), y, side * (b * t / 2 + 0.0008) + wr))
            g.append(row)
            uu.append([i / nx for i in range(nx + 1)])
            vv.append([1 - y / h] * (nx + 1))
        skin(p, "lack", g, cell=cell, uv=(np.array(uu), np.array(vv)))
    back(p, old)


def bottle(p, at, prof, color, cell=None, y0=0.0, y1=0.0, cap=None, seg=16, mat="keramik", capmat="plastik", turn=None):
    """Flasche oder Dose aus einem Profil (Radius, Höhe), Etikett rundum, Deckel (Radius, Höhe, Farbe)."""
    old = turned(p, np.eye(3) if turn is None else turn, at)
    p.lathe(mat, [(0, 0)] + prof, color, seg=seg, crease=50)
    if cell:
        r = max(q[0] for q in prof)
        p.wrap(cell, r + 0.0005, y0, y1, seg=seg)
    y = prof[-1][1]
    if cap:
        r, h, c = cap
        p.lathe(capmat, [(0, y - 0.004), (r, y - 0.004), (r, y + h - 0.0015), (r - 0.0015, y + h), (0, y + h)], c, seg=seg)
    back(p, old)


# --------------------------------------------------------------------------------------------------- Bilder
def noise(w, h, fx, fy, name, octaves=4):
    r = seed(name)
    out, amp = np.zeros((h, w)), 1.0
    for _ in range(octaves):
        g = Image.fromarray((r.random((max(int(fy), 2), max(int(fx), 2))) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
        out += amp * (np.asarray(g, float) / 255 - 0.5)
        amp *= 0.5
        fx, fy = fx * 2, fy * 2
    return out


def image(a):
    return Image.fromarray(np.clip(a * 255, 0, 255).astype(np.uint8))


def ramp(stops, t):
    ts = [s[0] for s in stops]
    cs = np.array([srgb(s[1]) for s in stops])
    return np.stack([np.interp(t, ts, cs[:, k]) for k in range(3)], -1)


def sunset(n=460):
    """Gemälde: Sonne kurz über dem Meer, Wolkenbänder, Lichtbahn auf dem Wasser, dunkle Felsen vorn."""
    y, x = np.mgrid[0:n, 0:n] / (n - 1)
    hor, sx, sy = 0.55, 0.62, 0.475
    w = noise(n, n, 5, 14, "wolken", 5)
    sky = ramp([(0, "#4a3a5e"), (0.18, "#7d4a62"), (0.34, "#c4644c"), (0.46, "#ea9a48"), (0.55, "#f8cf7a")], y + w * 0.05)
    d = np.hypot((x - sx) * 1.0, y - sy)
    sky += np.array([0.42, 0.27, 0.08]) * np.exp(-d * 5.5)[..., None]
    band = np.clip((noise(n, n, 3, 16, "band", 4) - 0.06) * 5, 0, 1) * np.clip((y - 0.08) * 6, 0, 1) * np.clip((0.52 - y) * 9, 0, 1)
    lit = np.clip(np.roll(band, -5, 0) - band, 0, 1)
    sky = sky * (1 - 0.62 * band[..., None]) + np.array(srgb("#6b3d58")) * 0.62 * band[..., None] + lit[..., None] * np.array([1.0, 0.62, 0.35]) * 0.9
    sky = np.where((d < 0.040)[..., None], np.array([1.0, 0.95, 0.76]), sky)
    dep = np.clip((y - hor) / (1 - hor), 0, 1)
    wave = np.sin((dep ** 0.55) * 130 + noise(n, n, 9, 30, "welle", 3) * 9) * 0.5 + 0.5
    sea = ramp([(0, "#d98a55"), (0.12, "#a5604f"), (0.45, "#6a4152"), (1, "#38283f")], dep) * (0.86 + 0.24 * wave)[..., None]
    lane = np.exp(-((x - sx) / (0.030 + 0.13 * dep)) ** 2) * (wave > 0.42 + 0.25 * dep) * (1 - 0.45 * dep)
    sea = sea * (1 - 0.85 * lane[..., None]) + np.array([1.0, 0.80, 0.46]) * 0.85 * lane[..., None]
    a = np.where((y > hor)[..., None], sea, sky)
    ridge = 0.545 - 0.040 * np.exp(-((x - 0.05) / 0.16) ** 2) - 0.018 * np.exp(-((x - 0.25) / 0.08) ** 2) + 0.006 * noise(n, n, 40, 2, "berg", 3)
    a = np.where(((y > ridge) & (y < hor) & (x < 0.42))[..., None], np.array(srgb("#5b3a50")), a)
    rock = 0.93 - 0.16 * np.clip(0.42 - x, 0, 1) ** 0.6 + 0.075 * noise(n, n, 9, 3, "fels", 5)
    rk = np.array(srgb("#241b27")) * (1 + 0.9 * noise(n, n, 40, 40, "stein", 3))[..., None] + np.clip(1 - (y - rock) * 90, 0, 1)[..., None] * np.array([0.42, 0.22, 0.14])
    a = np.where((y > rock)[..., None], rk, a)
    stroke = noise(n, n, 60, 220, "pinsel", 2) * 0.10 + noise(n, n, 200, 200, "lein", 1) * 0.05
    return image(np.clip(a, 0, 1) * (1 + stroke[..., None])).filter(ImageFilter.SMOOTH)


def landscape(k, w=84, h=64):
    """Kleine Landschaft für Postkarten am Kühlschrank (Meer, Berge, Wald, Stadt bei Nacht …), ohne Personen."""
    r = seed("karte%d" % k)
    y, x = np.mgrid[0:h, 0:w] / np.array([h - 1, w - 1])[:, None, None]
    tops = [("#6fa8cf", "#dfeaf0"), ("#e8a15a", "#f7dca0"), ("#8fb6d6", "#f1e6d4"), ("#28365e", "#8a6a86"), ("#a9c9dd", "#eef2ee"), ("#d98a7a", "#f3d3b2")]
    a = ramp([(0, tops[k % 6][0]), (0.6, tops[k % 6][1]), (1, tops[k % 6][1])], y)
    for i in range(3):
        base = 0.42 + 0.17 * i
        f = base + 0.13 * noise(w, 2, 4 + i * 2, 2, "k%d%d" % (k, i), 3)[0]
        col = np.array(srgb([["#7a90a0", "#5a7a5e", "#38583c"], ["#a06a5a", "#7a4a4a", "#3e2c36"], ["#c9b48a", "#5f93a8", "#d9c59a"], ["#3a3f66", "#262a48", "#15172c"], ["#9ab0ba", "#5d8a94", "#3d6b74"], ["#a87a86", "#7d5a6e", "#4f3f55"]][k % 6][i]))
        a = np.where((y > f)[..., None], col * (1 + 0.25 * noise(w, h, 14, 14, "t%d%d" % (k, i), 2))[..., None], a)
    if k % 6 == 3:
        for _ in range(26):
            a[int(h * r.uniform(0.55, 0.9)), int(w * r.uniform(0, 0.99))] = (1, 0.85, 0.5)
    return image(a)


def stripes(w, h, base, bands, name, twill=True):
    """Gewebter Streifenstoff: `bands` = [(von, bis, Farbe)] über die Breite 0 bis 1."""
    a = np.ones((h, w, 3)) * np.array(srgb(base))
    x = np.arange(w) / w
    for s, e, c in bands:
        a[:, (x >= s) & (x < e)] = srgb(c)
    yy, xx = np.mgrid[0:h, 0:w]
    weave = 0.93 + 0.10 * (((xx + yy) % 4) < 2) if twill else 0.92 + 0.12 * ((xx % 2) ^ (yy % 2))
    return image(np.clip(a * weave[..., None] * (1 + 0.10 * noise(w, h, w // 3, h // 3, name, 1))[..., None], 0, 1))


def cells(s):
    s.put("k_meer", sunset())
    for k in range(6):
        im = Image.new("RGB", (92, 76), "#f1eee6")
        im.paste(landscape(k), (4, 4))
        s.put("k_karte%d" % k, im)
    # Zettel: Einkaufsliste (nur Striche und Häkchen), Skizze einer Pflanze, Kalenderblatt
    im, d = s.cell("k_zettel0", 72, 100, "#f6efc9")
    r = seed("zettel")
    for i in range(7):
        y = 14 + i * 12
        d.rectangle((8, y - 3, 14, y + 3), outline="#6d6a62")
        if i % 3 != 1:
            d.line([(9, y), (11, y + 3), (16, y - 5)], fill="#2f5a8a", width=2)
        x = 20
        while x < 20 + 40 * r.uniform(0.5, 1):
            q = x + r.uniform(4, 9)
            d.line([(x, y + r.uniform(-2, 2)), ((x + q) / 2, y + r.uniform(-3, 3)), (q, y + r.uniform(-2, 2))], fill="#38455e", width=1)
            x = q + 1
    im, d = s.cell("k_zettel1", 72, 84, "#f3f1ea")
    d.line([(36, 74), (35, 40), (38, 16)], fill="#4d6b44", width=2)
    for i in range(5):
        y, sg = 60 - i * 9, 1 if i % 2 else -1
        d.ellipse((36 + sg * 12 - 11, y - 5, 36 + sg * 12 + 11, y + 4), fill="#7da36b", outline="#4d6b44")
    im, d = s.cell("k_zettel2", 80, 80, "#f7f5ef")
    d.rectangle((0, 0, 80, 16), fill="#b8433a")
    for i in range(5):
        for j in range(7):
            d.rectangle((6 + j * 10, 24 + i * 10, 11 + j * 10, 28 + i * 10), fill="#b8433a" if j == 6 else "#8a8780")
    d.ellipse((33, 41, 47, 55), outline="#2f5a8a", width=2)
    # Kochfeld: drei Zonen und die hintere linke unter der Fritteuse
    im, d = s.cell("k_ceran", 396, 340, "#151517")
    for cx, cy, rr in ((98, 252, 62), (298, 252, 74), (298, 96, 58), (98, 96, 74)):
        for q, c in ((rr, "#5a5a5c"), (rr - 3, "#1a1a1c"), (rr - 14, "#38383a"), (rr - 16, "#1a1a1c")):
            d.ellipse((cx - q, cy - q, cx + q, cy + q), fill=c)
        for a in range(0, 360, 90):
            d.line([(cx + math.cos(math.radians(a)) * (rr - 8), cy + math.sin(math.radians(a)) * (rr - 8)), (cx + math.cos(math.radians(a)) * (rr + 5), cy + math.sin(math.radians(a)) * (rr + 5))], fill="#5a5a5c", width=2)
    d.rounded_rectangle((176, 318, 220, 326), 4, outline="#6a3a34", width=2)
    # Backofen: dunkle Scheibe, dahinter schwach Rost und Rückwand
    y, x = np.mgrid[0:220, 0:360] / np.array([219, 359])[:, None, None]
    inside = np.exp(-(((x - 0.5) / 0.36) ** 6 + ((y - 0.52) / 0.36) ** 6))
    a = np.array(srgb("#131315")) + inside[..., None] * np.array([0.085, 0.075, 0.065]) * (1.1 - 0.5 * y)[..., None]
    for k in range(3):
        a[(np.abs(y - 0.34 - k * 0.19) < 0.006) & (inside > 0.5)] = (0.27, 0.25, 0.23)
    a[(np.abs(((x * 30) % 1) - 0.5) < 0.07) & (np.abs(y - 0.545) < 0.022) & (inside > 0.5)] = (0.30, 0.28, 0.26)
    s.put("k_ofen", image(a))
    im, d = s.cell("k_skala", 64, 64, "#ece6d6")
    for k in range(9):
        t = math.radians(-220 + k * 32.5)
        d.line([(32 + 23 * math.cos(t), 32 + 23 * math.sin(t)), (32 + (29 if k % 2 == 0 else 26) * math.cos(t), 32 + (29 if k % 2 == 0 else 26) * math.sin(t))], fill="#5b564b", width=2)
    # Fliesenbilder
    for name in ("k_fliese0", "k_fliese1"):               # weiß, darauf ein dunkles Schachmuster aus fünf Feldern
        im, d = s.cell(name, 112, 112, "#ebe9e2")
        for q in range(0, 9, 2):
            x, y = 21 + (q % 3) * 35, 21 + (q // 3) * 35
            d.rectangle((x - 14, y - 14, x + 14, y + 14), fill="#1f2229")
    # Tüten
    for k, (c, c2, t, u, f) in enumerate((("#e58a1f", "#f7d27a", "Kringel", "Käse", "brush"), ("#3a2560", "#c9a0e0", "Linsen", "Chips", "round"), ("#c33f24", "#f4c04e", "Paprika", "Ecken", "condensed"),
                                          ("#e0a326", "#7a3c16", "Mais", "Knusper", "brush"), ("#3a2417", "#d9b98a", "Bohne 7", "Kaffee", "serif"))):
        im, d = s.cell("k_tuete%d" % k, 132, 180, c)
        d.rectangle((0, 0, 132, 10), fill=mix255(c, "#ffffff", 0.35))
        d.rectangle((0, 170, 132, 180), fill=mix255(c, "#ffffff", 0.25))
        d.ellipse((14, 78, 118, 160), fill=mix255(c, "#000000", 0.18))
        r = seed("tuete%d" % k)
        for _ in range(16):
            x, y, q = r.uniform(28, 104), r.uniform(92, 146), r.uniform(6, 11)
            d.ellipse((x - q, y - q * 0.7, x + q, y + q * 0.7), fill=mix255(c2, "#000000", r.uniform(0, 0.25)))
        fit_text(d, (10, 18, 122, 56), t, f, "#fff6e0")
        fit_text(d, (32, 56, 100, 74), u, "sans", c2)
    s.put("k_tuch", stripes(150, 260, "#ece4d2", [(0.04, 0.10, "#c9604f"), (0.13, 0.155, "#c9604f"), (0.24, 0.32, "#6f9a86"), (0.35, 0.37, "#6f9a86"), (0.46, 0.54, "#c9604f"), (0.63, 0.65, "#6f9a86"), (0.68, 0.76, "#6f9a86"), (0.845, 0.87, "#c9604f"), (0.90, 0.96, "#c9604f")], "tuch", False))
    # Mikrowelle, Fritteuse
    im, d = s.cell("k_mikro", 76, 190, "#26272a")
    d.rounded_rectangle((8, 10, 68, 36), 3, fill="#0c1512")
    fit_text(d, (14, 13, 62, 33), "12:40", "sans", "#74d9a4")
    for i in range(4):
        for j in range(3):
            d.rounded_rectangle((10 + j * 20, 50 + i * 20, 26 + j * 20, 64 + i * 20), 3, fill="#3a3c40")
    d.rounded_rectangle((10, 140, 66, 156), 3, fill="#3a3c40")
    d.rounded_rectangle((10, 164, 66, 180), 3, fill="#5a3a36")
    im, d = s.cell("k_scheibe", 200, 130, "#17181a")
    for yy in range(6, 130, 6):
        for xx in range(6 + (yy // 6 % 2) * 3, 200, 6):
            d.point((xx, yy), fill="#3a3c40")
    d.rounded_rectangle((3, 3, 196, 126), 6, outline="#0d0d0e", width=4)
    im, d = s.cell("k_fritt", 160, 50, "#141416")
    fit_text(d, (52, 10, 108, 40), "180°", "sans", "#e8e4da")
    for x in (18, 36, 124, 142):
        d.ellipse((x - 6, 19, x + 6, 31), outline="#9a9a98", width=2)
    # Etiketten
    for k, (c, c2, t, f) in enumerate((("#e9e2cf", "#5c6b2e", "Olivenöl", "serif"), ("#f2ede2", "#8a2f22", "Essig", "script"), ("#d9a62e", "#5b2a12", "Senf", "round"), ("#355a86", "#f0ece0", "Salz", "condensed"),
                                       ("#4f8f3a", "#f4f0da", "Erbsen", "round"), ("#f4f1ea", "#2f8a4a", "Spüli", "brush"), ("#a8331f", "#f6e8c6", "Pulpo", "brush"), ("#2f6b5c", "#f0e6c8", "Tee", "serif"))):
        im, d = s.cell("k_etikett%d" % k, 200, 90, c)
        d.rectangle((0, 5, 200, 7), fill=c2)
        d.rectangle((0, 82, 200, 84), fill=c2)
        fit_text(d, (62, 16, 138, 52), t, f, c2)
        d.ellipse((90, 56, 110, 76), outline=c2, width=2)
        for q in (22, 178):
            d.ellipse((q - 11, 34, q + 11, 56), outline=c2, width=2)
    im, d = s.cell("k_eier", 170, 60, "#b8ad8c")
    d.rounded_rectangle((6, 6, 164, 54), 5, outline="#f2ecd8", width=2)
    fit_text(d, (16, 10, 154, 38), "10 Eier", "round", "#5d5540")
    d.line((40, 44, 130, 44), fill="#5d5540", width=2)
    im, d = s.cell("k_filter", 120, 100, "#b9713f")
    d.polygon([(36, 26), (84, 26), (70, 66), (50, 66)], fill="#f0e2c6")
    fit_text(d, (12, 72, 108, 92), "Filter 4", "sans", "#f0e2c6")
    im, d = s.cell("k_karton_gelb", 180, 100, "#dcae2c")
    fit_text(d, (20, 22, 160, 62), "Spiele", "round", "#4a2a14")
    for k in range(5):
        d.rounded_rectangle((34 + k * 24, 70, 50 + k * 24, 86), 3, fill=["#b5402c", "#2f6b8a", "#f2ecd8", "#3f7a4a", "#7a3f6a"][k])
    im, d = s.cell("k_karton_gruen", 200, 60, "#4f7a48")
    fit_text(d, (20, 10, 180, 42), "Puzzle 1000", "condensed", "#f0e8cf")
    d.rectangle((0, 50, 200, 54), fill="#e0b84a")
    im, d = s.cell("k_keks", 200, 72, "#7c7434")
    for k in range(10):
        d.ellipse((6 + k * 20, 6, 20 + k * 20, 20), outline="#d9c978", width=2)
        d.ellipse((6 + k * 20, 52, 20 + k * 20, 66), outline="#d9c978", width=2)
    fit_text(d, (40, 22, 160, 50), "Gebäck", "jugend", "#f0e4b0")
    im, d = s.cell("k_riegel", 170, 64, "#c2431c")
    fit_text(d, (12, 12, 160, 52), "KNACK", "condensed", "#fdf2d6")
    s.put("k_holzkram", stripes(8, 8, "#c9a06c", [], "x"))


def mix255(a, b, t):
    return tuple(int(v * 255 + 0.5) for v in mix(a, b, t))


# --------------------------------------------------------------------------------------------------- Zeile
SCHRANK = [(-1.29, -0.892), (-0.288, 0.374), (0.374, 1.036), (1.036, 1.948)]      # Unterschränke, dazwischen der Herd


def door(p, x0, x1, y0, y1, z, color=WEISS, t=0.018):
    p.box("lack", ((x0 + x1) / 2, (y0 + y1) / 2, z + t / 2), (x1 - x0, y1 - y0, t), color, bevel=0.002)


def unterschraenke():
    p = S("wk_unterschraenke", wear=0.2, split=0.22, ao=0.14)
    g, zf = 0.0018, 0.250
    kor = "#d9d6cd"
    for k, (a, b) in enumerate(SCHRANK):
        for x in (a + 0.009, b - 0.009):
            p.box("lack", (x, 0.476, -0.020), (0.018, 0.772, 0.538), kor, bevel=0.0008)
        p.box("lack", ((a + b) / 2, 0.099, -0.020), (b - a - 0.036, 0.018, 0.538), kor, n=0)
        p.box("lack", ((a + b) / 2, 0.476, -0.284), (b - a - 0.036, 0.74, 0.008), kor, n=0)
        p.box("lack", ((a + b) / 2, 0.853, 0.200), (b - a - 0.036, 0.016, 0.090), kor, n=0)
        door(p, a + g, b - g, 0.094 + g, 0.857 - g, zf)
        pull(p, ((a + b) / 2, 0.800, zf + 0.018), 0.16)
    # Sockel, zurückgesetzt, mit Lippe; Stellfüße dahinter
    for a, b in ((-1.29, -0.894), (-0.286, 1.948)):
        p.box("matt", ((a + b) / 2, 0.047, 0.190), (b - a, 0.086, 0.016), "#2b2b2c", bevel=0.001)
        p.box("gummi", ((a + b) / 2, 0.003, 0.200), (b - a, 0.006, 0.010), "#1f1f20", n=0)
        for x in (a + 0.05, b - 0.05):
            p.lathe("plastik", [(0.026, 0), (0.026, 0.008), (0.015, 0.014), (0.015, 0.09)], "#1f1f20", seg=8, center=(x, 0, -0.2))
    return p


def arbeitsplatte():
    """Schwarze Platte mit runder Vorderkante, Ausschnitt fürs Becken, Wandabschluss."""
    p = S("wk_arbeitsplatte", ground=False, wear=0.25, split=0.16, ao=0.25)
    a, b, z0, z1, h = -1.300, 1.960, WAND + 0.001, 0.310, 0.038
    hole = rrect(0.352, 0.332, 0.05, (1.56, -0.030))
    p.place((0, PLATTE - h, 0), rot(0, -90))
    p.plate("matt", sbox(a, -(z1 - 0.008), b, -z0).difference(hole), 0, h, "#121214")
    p.place()
    # Vorderkante mit Rundung
    y1, y0 = PLATTE, PLATTE - h
    prof = [(y1, z1 - 0.008)] + [(y1 - 0.006 + 0.006 * math.sin(t), z1 - 0.006 + 0.006 * math.cos(t)) for t in np.radians([75, 45, 15])] + [(y0 + 0.004, z1), (y0, z1 - 0.004), (y0, z1 - 0.008)]
    skin(p, "matt", [[(x, y, z) for x in np.linspace(a, b, 12)] for y, z in prof], "#121214", flip=False)

    # Fugenleiste an den Fliesen
    p.box("gummi", ((a + b) / 2, PLATTE + 0.003, WAND + 0.0035), (b - a, 0.006, 0.006), "#cfcac0", bevel=0.002)
    return p


def herd():
    """Einbauherd: Blende mit sechs Knebeln, Backofentür mit Scheibe und Griffstange, unten ein Fach. x = 0 Mitte."""
    p = S("wk_herd", wear=0.2, split=0.15, ao=0.10)
    creme = "#e9e2d1"
    p.box("blech", (0, 0.476, -0.02), (0.592, 0.77, 0.53), "#55565a", n=0)
    p.box("matt", (0, 0.047, 0.190), (0.600, 0.086, 0.016), "#2b2b2c", bevel=0.001)
    p.box("emaille", (0, 0.781, 0.257), (0.594, 0.150, 0.024), creme, bevel=0.004, n=2)
    for i in range(6):
        x = -0.225 + i * 0.090
        pic(p, "k_skala", (x, 0.785, 0.2694), (0.058, 0.058))
        old = turned(p, rot(0, 0, [0, -40, 0, 25, 0, 0][i]), (x, 0.785, 0.2692))
        p.lathe("plastik", [(0.0185, 0), (0.0185, 0.004), (0.0150, 0.006), (0.0140, 0.022), (0.0125, 0.024), (0, 0.024)], "#efeadd", seg=20, axis="z")
        p.box("plastik", (0, 0, 0.0245), (0.007, 0.0285, 0.009), "#f3eee2", bevel=0.002)
        p.box("matt", (0, 0.0095, 0.0292), (0.0016, 0.008, 0.0006), "#b8402c", n=0)
        back(p, old)
    for x, c in ((-0.272, "#d98a2a"), (0.272, "#c23a2a")):
        p.lathe("plastik", [(0.005, 0), (0.005, 0.0015), (0.003, 0.003), (0, 0.003)], c, seg=10, axis="z", center=(x, 0.832, 0.2688))
    # Tür: Rahmen in Creme, davor schwarzes Glas mit Fase
    p.box("emaille", (0, 0.457, 0.250), (0.594, 0.486, 0.020), creme, bevel=0.003)
    p.box("keramik", (0, 0.440, 0.262), (0.530, 0.440, 0.010), "#121214", bevel=0.003, n=2)
    pic(p, "k_ofen", (0, 0.425, 0.2674), (0.470, 0.330), mat="keramik")
    for s in (-1, 1):
        p.lathe("chrom", [(0.009, 0), (0.009, 0.003), (0.006, 0.006), (0.006, 0.040)], CHROM, seg=12, axis="z", center=(s * 0.215, 0.652, 0.2665))
    p.lathe("chrom", [(0, -0.245), (0.0075, -0.245), (0.0085, -0.243), (0.0085, 0.243), (0.0075, 0.245), (0, 0.245)], CHROM, seg=14, axis="x", center=(0, 0.652, 0.3065))
    p.box("emaille", (0, 0.152, 0.250), (0.594, 0.112, 0.020), creme, bevel=0.003)
    p.box("matt", (0, 0.2105, 0.247), (0.560, 0.0045, 0.012), "#1b1b1c", n=0)
    return p


def kochfeld():
    p = S("wk_kochfeld", ground=False, wear=0.2, ao=0.05)
    p.place((0, 0, 0), rot(0, -90))
    p.plate("emaille", rrect(0.600, 0.520, 0.022, q=5), 0, 0.0055, "#ece7da", bevel=0.002)
    p.place()
    old, p.glow = p.glow, 0.05
    lay, u0, v0, uw, vh = shopkit.SHEET.rect("k_ceran")
    p.box("keramik", (0, 0.0055, 0), (0.552, 0.003, 0.472), "#161618", bevel=0.001)
    p.label("k_ceran", (0, 0.0072, 0), (0.546, 0.466), turn=rot(0, -90), mat="keramik")
    p.glow = old
    return p


def spuele():
    """Edelstahlspüle mit Abtropffläche links, Becken rechts, Einhebelmischer. Ursprung: Mitte auf der Arbeitsplatte, x −0,40 bis 0,40."""
    p = S("wk_spuele", ground=False, wear=0.25, ao=0.12)
    st = "#c3c7ca"
    bx, bz = 0.08, 0.055
    p.place((0, 0, 0), rot(0, -90))
    p.plate("stahl", rrect(0.80, 0.46, 0.028, q=5).difference(rrect(0.340, 0.320, 0.045, (bx, -bz), q=4)), -0.0005, 0.004, st, bevel=0.0015)
    p.place()
    ring = [(0.340, 0.320, 0.0040, 0.045), (0.334, 0.314, 0.0025, 0.043), (0.330, 0.310, -0.004, 0.042), (0.322, 0.302, -0.10, 0.045), (0.312, 0.292, -0.140, 0.050), (0.290, 0.270, -0.158, 0.055),
            (0.230, 0.210, -0.166, 0.060), (0.100, 0.100, -0.169, 0.049)]
    g = [ringbox(w, d, y, r, 4, (bx, bz)) for w, d, y, r in ring]
    skin(p, "stahl", g, "#aeb3b7", close=True, flip=False)
    p.lathe("chrom", [(0.050, 0.0), (0.043, 0.002), (0.040, -0.002), (0.016, -0.004), (0, -0.004)], "#d5d8da", seg=24, center=(bx, -0.1685, bz), crease=60)
    for k in range(8):
        a = k * math.pi / 4
        p.box("matt", (bx + 0.027 * math.cos(a), -0.1705, bz + 0.027 * math.sin(a)), (0.006, 0.0012, 0.006), "#222324", n=0)
    for i in range(7):                                    # Rillen der Abtropffläche
        x = -0.355 + i * 0.036
        p.tube("stahl", [(x, 0.0030, -0.150), (x, 0.0040, -0.135), (x, 0.0040, 0.135), (x, 0.0030, 0.150)], 0.0045, st, sides=8, flat=0.45)
    # Armatur
    x, z = bx, -0.180
    p.lathe("chrom", [(0.027, 0.004), (0.027, 0.008), (0.022, 0.012), (0.0205, 0.030), (0.0205, 0.085), (0.0190, 0.092), (0, 0.094)], CHROM, seg=22, center=(x, 0, z), crease=50)
    p.tube("chrom", smooth([(x, 0.060, z + 0.010), (x, 0.130, z + 0.018), (x, 0.205, z + 0.045), (x, 0.232, z + 0.100), (x, 0.212, z + 0.160), (x, 0.178, z + 0.178)], 4), 0.0105, CHROM, sides=14, cap=False)
    p.lathe("chrom", [(0.0125, -0.014), (0.0132, -0.010), (0.0132, 0.012), (0.0105, 0.016)], CHROM, seg=16, center=(x, 0.172, z + 0.180))
    p.lathe("matt", [(0.0118, 0), (0, 0)], "#3a3c3e", seg=16, center=(x, 0.1585, z + 0.180))
    p.tube("chrom", [(x, 0.089, z), (x + 0.022, 0.104, z - 0.002), (x + 0.075, 0.132, z - 0.006)], [0.0095, 0.0075, 0.0055], CHROM, sides=12, flat=0.7)
    p.lathe("plastik", [(0.0035, 0), (0.0025, 0.001), (0, 0.001)], "#b8402c", seg=8, axis="z", center=(x, 0.072, z + 0.0203))
    return p


def pfanne():
    """Beschichtete Pfanne mit Stielgriff nach −x; Boden im Ursprung."""
    p = S("wk_pfanne", ground=False, wear=0.25, ao=0.04)
    p.lathe("blech", [(0, 0), (0.085, 0), (0.089, 0.002), (0.112, 0.036), (0.1135, 0.0395)], "#2a2a2d", seg=30, crease=60)
    p.lathe("plastik_alt", [(0.1135, 0.0395), (0.110, 0.0385), (0.087, 0.0055), (0.083, 0.004), (0, 0.004)], "#232325", seg=30, crease=60)
    p.box("alu", (-0.113, 0.029, 0), (0.014, 0.016, 0.034), "#9a9da0", bevel=0.003)
    p.tube("plastik", smooth([(-0.112, 0.030, 0), (-0.150, 0.041, 0), (-0.22, 0.055, 0), (-0.285, 0.056, 0)], 3), [0.0075, 0.008, 0.0085, 0.009, 0.0095, 0.010, 0.0105, 0.0105, 0.0105, 0.0085], "#1c1c1e", sides=10, flat=1.5)
    return p


def abtropf():
    """Abtropfgitter aus Draht mit Tellern, Tasse und Besteckköcher. Steht auf y = 0, 0,25 × 0,32."""
    p = S("wk_abtropf", wear=0.1, ao=0.06)
    W, D, H = 0.125, 0.160, 0.085
    dr = "#d5d8db"
    loop = lambda w, d, y: bend([(-w, y, 0), (-w, y, -d), (w, y, -d), (w, y, d), (-w, y, d), (-w, y, 0)], 0.022, 3)
    p.tube("chrom", loop(W, D, H), 0.0030, dr, sides=6, cap=False)
    p.tube("chrom", loop(W - 0.008, D - 0.008, 0.016), 0.0026, dr, sides=6, cap=False)
    for i in range(9):
        z = -0.128 + i * 0.032
        p.tube("chrom", bend([(-W, H, z), (-W + 0.008, 0.014, z), (W - 0.008, 0.014, z), (W, H, z)], 0.01, 2), 0.0016, dr, sides=5, cap=False)
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.lathe("gummi", [(0.006, 0), (0.007, 0.004), (0.006, 0.014), (0, 0.016)], "#2a2a2c", seg=8, center=(sx * (W - 0.012), 0, sz * (D - 0.025)))
    for i, (r, c) in enumerate(((0.100, WEISS), (0.100, WEISS), (0.092, "#6f9ea2"), (0.092, "#6f9ea2"))):
        plate(p, r, (-0.075 + i * 0.030, 0.0155 + r * 0.985, -0.045), c, turn=rot(0, 0, 90 - 9) @ rot(0, 0), seg=26)
    for i in range(5):                                  # Bügel zwischen den Tellern
        x = -0.094 + i * 0.030
        p.tube("chrom", bend([(x, 0.014, -0.100), (x - 0.003, 0.070, -0.095), (x - 0.003, 0.070, 0.005), (x, 0.014, 0.010)], 0.02, 3), 0.0016, dr, sides=5, cap=False)
    # Besteckköcher vorn rechts mit Löffeln, Gabel, Messer
    cx, cz = 0.068, 0.110
    p.lathe("plastik", [(0, 0.017), (0.030, 0.017), (0.034, 0.105), (0.036, 0.107), (0.0325, 0.107), (0.0285, 0.024), (0, 0.024)], "#dad5c9", seg=18, center=(cx, -0.0022, cz))
    r = seed("besteck")
    for k in range(6):
        a = k * 1.05
        b, t = np.array([cx + 0.012 * math.cos(a), 0.022, cz + 0.012 * math.sin(a)]), np.array([cx + 0.026 * math.cos(a), 0.165 + 0.014 * r.random(), cz + 0.026 * math.sin(a)])
        p.tube("stahl", [b, t], [0.0022, 0.0030], "#cfd2d5", sides=5, flat=0.6)
        if k % 3 == 0:
            p.blob("chrom", t + (0, 0.016, 0), (0.013, 0.022, 0.004), "#cfd2d5", seg=10, rings=6, turn=rot(math.degrees(-a) + 90))
        elif k % 3 == 1:
            for q in (-1, 0, 1):
                p.tube("chrom", [t + (0, -0.002, 0), t + (q * 0.0065, 0.012, 0), t + (q * 0.0065, 0.040, 0)], 0.0013, "#cfd2d5", sides=4)
        else:
            p.box("chrom", t + (0, 0.022, 0), (0.015, 0.055, 0.0014), "#cfd2d5", bevel=0.0006)
    # Tasse, kopfüber
    p.place((0.060, 0.0150, 0.028), None)
    p.lathe("keramik", [(0, 0.072), (0.026, 0.074), (0.031, 0.068), (0.036, 0.004), (0.0372, 0), (0.0340, 0.002), (0.029, 0.066), (0, 0.068)], "#c9604f", seg=20, crease=50)
    p.tube("keramik", smooth([(0.033, 0.055, 0), (0.054, 0.050, 0), (0.056, 0.030, 0), (0.0345, 0.018, 0)], 3), 0.0042, "#c9604f", sides=8, cap=False)
    p.place()
    return p


def spuelzeug():
    """Spülmittel, Schwamm, Bürste."""
    p = S("wk_spuelzeug", wear=0.1, ao=0.04)
    prof = [(0.027, 0), (0.0295, 0.004), (0.0295, 0.085), (0.026, 0.115), (0.0245, 0.130), (0.020, 0.150), (0.012, 0.158), (0.012, 0.164)]
    bottle(p, (0, 0, 0), prof, "#5fae52", "k_etikett5", 0.024, 0.078, (0.0135, 0.016, "#f0ede4"), seg=18, mat="plastik")
    p.lathe("plastik", [(0.0055, 0.175), (0.0045, 0.192), (0, 0.193)], "#f0ede4", seg=10)
    return p


def oberschrank():
    """Viertüriger Hängeschrank ohne Griffe: 2,0 × 0,74 × 0,34, Türen stehen unten 12 mm über. Ursprung hinten unten Mitte."""
    p = S("wk_oberschrank", ground=False, wear=0.12, split=0.22, ao=0.14)
    W, H, D = 2.0, 0.74, 0.318
    kor = "#dedbd2"
    for x in (-W / 2 + 0.009, 0, W / 2 - 0.009):
        p.box("lack", (x, H / 2, D / 2), (0.018 if x else 0.036, H, D), kor, bevel=0.0008)
    for y in (0.021, H - 0.009):
        for s in (-1, 1):
            p.box("lack", (s * (W / 4 + 0.0045), y, D / 2), (W / 2 - 0.045, 0.018, D), kor, n=0)
    p.box("lack", (0, H / 2, 0.004), (W - 0.04, H - 0.03, 0.006), kor, n=0)
    for k in range(4):
        x0 = -W / 2 + k * W / 4
        door(p, x0 + 0.0018, x0 + W / 4 - 0.0018, -0.010, H - 0.002, D + 0.0015, "#edeae3")
    return p


def haube():
    """Flache Unterbauhaube mit Schrägblende, Fettfiltern, Schiebeschaltern. Ursprung hinten unten Mitte."""
    p = S("wk_haube", ground=False, wear=0.15, fett=0.0, split=0.2, ao=0.08)
    w = "#e6e3da"
    side = [(0.0, 0.165), (0.0, 0.0), (0.478, 0.0), (0.482, 0.004), (0.482, 0.048), (0.476, 0.054), (0.30, 0.165)]
    from shapely.geometry import Polygon
    # Körper als Profil längs x: Seitenwange (z, y) ausgezogen
    p.place((0.299, 0, 0), rot(-90))                     # x' läuft nach +z, z' nach −x
    p.plate("lack", Polygon(side).difference(sbox(0.02, -0.01, 0.46, 0.014)), 0, 0.598, w, bevel=0.0015)
    p.place()
    # Unterseite: vertieft, zwei Filter aus Streckmetall
    for s in (-1, 1):
        p.box("alu", (s * 0.139, 0.010, 0.185), (0.262, 0.006, 0.290), "#a9adb0", bevel=0.002)
        for k in range(9):
            p.box("eisen", (s * 0.139, 0.0066, 0.065 + k * 0.030), (0.240, 0.0012, 0.017), "#7d8083", n=0)
        p.box("chrom", (s * 0.139, 0.005, 0.317), (0.040, 0.004, 0.010), CHROM, bevel=0.001)
    # Schalterleiste vorn
    p.box("matt", (0.170, 0.026, 0.4825), (0.150, 0.018, 0.002), "#2a2a2c", bevel=0.0006)
    for x, q in ((0.135, 0.012), (0.205, -0.008)):
        p.box("plastik", (x + q, 0.026, 0.4845), (0.018, 0.011, 0.005), "#efece4", bevel=0.0015)
    return p


def haubenlicht(on):
    p = S("wk_haubenlicht_" + ("an" if on else "aus"), ground=False, ao=0.0 if on else 0.03)
    p.box("plastik", (0, 0.004, 0), (0.262, 0.012, 0.078), "#d9d6cc", bevel=0.002)
    p.glow = 2.6 if on else 0.0
    p.box("licht", (0, -0.002, 0), (0.250, 0.008, 0.066), "#fff0cc" if on else "#e2ddcf", bevel=0.003)
    p.glow = 0.0
    return p


def mikrowelle():
    """Mikrowelle auf schwarzem Wandbrett mit zwei Konsolen. Ursprung an der Wand, Oberkante Brett y = 0,0125."""
    p = S("wk_mikrowelle", ground=False, wear=0.12, split=0.15, ao=0.08)
    p.box("matt", (0, 0, 0.180), (0.396, 0.025, 0.360), "#1f1f21", bevel=0.002)
    for s in (-1, 1):
        p.tube("eisen", bend([(s * 0.14, -0.170, 0.006), (s * 0.14, -0.0145, 0.006), (s * 0.14, -0.0145, 0.250)], 0.012), 0.005, "#1c1c1e", sides=6)
        p.tube("eisen", [(s * 0.14, -0.150, 0.007), (s * 0.14, -0.015, 0.180)], 0.004, "#1c1c1e", sides=6)
    y0, w, h, d = 0.022, 0.386, 0.268, 0.330
    for x in (-0.16, 0.16):
        for z in (0.05, 0.31):
            p.lathe("gummi", [(0.012, -0.011), (0.012, 0.002)], "#1c1c1e", seg=10, center=(x, y0, z))
    p.box("blech", (0, y0 + h / 2, 0.012 + d / 2 - 0.012), (w, h, d - 0.024), "#dedbd3", bevel=0.005, n=2)
    zf = 0.012 + d - 0.026
    p.box("plastik", (-0.046, y0 + h / 2, zf), (0.290, h - 0.006, 0.026), "#e6e3db", bevel=0.005, n=2)           # Tür
    p.box("plastik", (0.1465, y0 + h / 2, zf), (0.089, h - 0.006, 0.026), "#e6e3db", bevel=0.005, n=2)          # Bedienteil
    p.box("keramik", (-0.054, y0 + h / 2, zf + 0.0125), (0.236, 0.192, 0.003), "#17181a", bevel=0.001)
    pic(p, "k_scheibe", (-0.054, y0 + h / 2, zf + 0.0145), (0.224, 0.180), mat="keramik")
    pic(p, "k_mikro", (0.1465, y0 + h / 2 + 0.004, zf + 0.0135), (0.066, 0.190))
    pull(p, (0.080, y0 + h / 2, zf + 0.0125), 0.17, out=0.024, r=0.005, vert=True, color="#d5d2ca", mat="plastik")
    for k in range(7):                                   # Lüftungsschlitze an der Seite
        for s in (-1, 1):
            p.box("matt", (s * (w / 2 + 0.0002), y0 + 0.19 - k * 0.012, 0.10), (0.001, 0.005, 0.09), "#55534e", n=0)
    return p


def fritteuse():
    """Heißluftfritteuse: runder Kasten, Schublade mit Griff und Sichtfenster, Bedienfeld oben vorn."""
    p = S("wk_fritteuse", wear=0.12, ao=0.08)
    b = "#222225"
    ring = [(0.0, 0.004), (0.80, 0.004), (0.90, 0.006), (0.955, 0.020), (0.985, 0.07), (1.0, 0.15), (0.985, 0.235), (0.95, 0.272), (0.90, 0.290), (0.80, 0.302), (0.55, 0.309), (0.0, 0.311)]
    skin(p, "plastik", [oval(0.268 * k, 0.290 * k, y, 3.6, 40) for k, y in ring], b, close=True, flip=True)
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.lathe("gummi", [(0.012, 0), (0.012, 0.010)], "#111112", seg=8, center=(sx * 0.075, 0, sz * 0.085))
    skin(p, "plastik", [oval(0.268 * k, 0.290 * k, y + 0.0012, 3.6, 40) for k, y in ring[7:]], "#6d6f73", close=True, flip=True)
    r2 = [(0.915, 0.2875), (0.925, 0.2885), (0.87, 0.299), (0.80, 0.3045), (0.79, 0.304)]     # Zierring
    skin(p, "chrom", [oval(0.268 * k, 0.290 * k, y, 3.6, 40) for k, y in r2], "#9a9da1", close=True, flip=True)
    # Schublade: gebogene Front, 3 mm vor dem Korpus
    def front(w, y0, y1, t, off, n=14, q=2):
        g = []
        for y in (y0, y0 + 0.006, y0 + 0.02, (y0 + y1) / 2, y1 - 0.02, y1 - 0.006, y1):
            k = float(np.interp(y, [a[1] for a in ring[1:]], [a[0] for a in ring[1:]]))
            edge = -0.003 if y in (y0, y1) else 0
            row = []
            for i in range(n + 1):
                u = (i / n * 2 - 1) * w / 2
                z = 0.145 * k * (1 - (abs(u) / (0.134 * k)) ** 3.6) ** (1 / 3.6)
                row.append((u, y, z + off + edge + (-0.004 if i in (0, n) else 0)))
            g.append(row)
        return g
    skin(p, "plastik", front(0.216, 0.030, 0.196, 0, 0.005), "#2b2b2f", flip=True)
    skin(p, "keramik", front(0.150, 0.115, 0.180, 0, 0.0068), "#101012", flip=True)
    p.tube("plastik", bend([(0, 0.105, 0.147), (0, 0.108, 0.200), (0, 0.052, 0.206)], 0.020, 4), [0.013] * 6 + [0.0125], "#1b1b1d", sides=12, flat=1.5)
    p.box("nussbaum", (0, 0.078, 0.2165), (0.030, 0.050, 0.005), "#a07a4a", bevel=0.002)
    pic(p, "k_fritt", (0, 0.240, 0.1432), (0.120, 0.038), turn=rot(0, -9), mat="keramik")
    return p


def wasserkocher():
    p = S("wk_wasserkocher", wear=0.12, ao=0.07)
    b = "#202023"
    p.lathe("plastik", [(0, 0), (0.080, 0), (0.084, 0.003), (0.084, 0.014), (0.078, 0.019), (0, 0.019)], "#18181a", seg=28)
    p.lathe("plastik", [(0.074, 0.0195), (0.078, 0.022), (0.080, 0.040), (0.078, 0.10), (0.071, 0.165), (0.066, 0.188)], b, seg=28, crease=50)
    p.lathe("chrom", [(0.0806, 0.036), (0.0812, 0.038), (0.0810, 0.046), (0.0804, 0.048)], "#a9acb0", seg=28)
    p.lathe("plastik", [(0.066, 0.188), (0.063, 0.197), (0.050, 0.203), (0.020, 0.206), (0, 0.206)], "#2a2a2e", seg=28, crease=40)
    p.lathe("plastik", [(0.011, 0.205), (0.010, 0.213), (0.013, 0.218), (0.012, 0.223), (0, 0.224)], b, seg=14)
    # Tülle nach rechts, Griff nach links
    p.tube("plastik", [(0.058, 0.158, 0), (0.074, 0.176, 0), (0.090, 0.193, 0)], [0.024, 0.018, 0.012], b, sides=14, flat=0.8)
    p.tube("plastik", smooth([(-0.062, 0.182, 0), (-0.092, 0.188, 0), (-0.112, 0.165, 0), (-0.110, 0.100, 0), (-0.094, 0.060, 0), (-0.074, 0.054, 0)], 4), [0.010] * 4 + [0.0112] * 13 + [0.010] * 4, b, sides=12, flat=1.35)
    p.box("plastik", (-0.086, 0.202, 0), (0.024, 0.008, 0.020), "#2a2a2e", bevel=0.003, turn=rot(0, 0, 10))
    # Wasserstand
    p.box("keramik", (0.012, 0.115, 0.0755), (0.012, 0.085, 0.004), "#7f93a0", bevel=0.0018, turn=rot(9, 3))
    return p


def steckdosen():
    """Dreifache Steckdose auf den Fliesen mit Steckern und den Kabeln von Wasserkocher, Fritteuse und Mikrowelle. Maße der Zeile."""
    p = S("wk_steckdosen", ground=False, wear=0.08, ao=0.04)
    x0, y0, z0 = -0.930, 1.120, WAND
    p.box("plastik", (x0, y0, z0 + 0.0055), (0.224, 0.082, 0.011), "#eeebe3", bevel=0.003, n=2)
    for i in range(3):
        x = x0 + (i - 1) * 0.071
        p.lathe("plastik", [(0.0300, 0.0108), (0.0300, 0.0125), (0.0270, 0.0135), (0.0215, 0.0128), (0.0205, 0.0060), (0, 0.0060)], "#f1eee7", seg=22, axis="z", center=(x, y0, z0), crease=30)
        for s in (-1, 1):
            p.lathe("matt", [(0.0026, 0.0062), (0, 0.0062)], "#1a1a1b", seg=8, axis="z", center=(x + s * 0.0095, y0, z0))
        c = ["#232325", "#232325", "#e8e5dd"][i]
        p.lathe("gummi", [(0.0195, 0.006), (0.0195, 0.018), (0.0170, 0.030), (0.011, 0.036), (0, 0.037)], c, seg=18, axis="z", center=(x, y0, z0), crease=40)
        p.tube("gummi", smooth([(x, y0, z0 + 0.030), (x, y0 - 0.022, z0 + 0.040), (x, y0 - 0.045, z0 + 0.034)], 3), 0.0058, c, sides=8)
    k = lambda pts, c: p.tube("gummi", smooth(pts, 5), 0.0032, c, sides=6)
    y, z = y0 - 0.043, z0 + 0.034
    yt = PLATTE + 0.0034
    k([(x0 - 0.071, y, z), (x0 - 0.074, 1.00, z0 + 0.026), (x0 - 0.080, yt + 0.004, z0 + 0.040), (x0 - 0.090, yt, z0 + 0.090), (x0 - 0.120, yt, z0 + 0.165), (-1.112, yt + 0.004, -0.112)], "#232325")
    k([(x0, y, z), (x0 + 0.010, 0.99, z0 + 0.028), (x0 + 0.055, 0.925, z0 + 0.026), (x0 + 0.140, 0.912, z0 + 0.034), (-0.700, 0.935, -0.228)], "#232325")
    k([(x0 + 0.071, y, z), (x0 + 0.080, 1.030, z0 + 0.026), (x0 + 0.105, 1.040, z0 + 0.016), (x0 + 0.112, 1.110, z0 + 0.008), (x0 + 0.090, 1.180, z0 + 0.006), (x0 - 0.020, 1.205, z0 + 0.006), (-1.055, 1.26, z0 + 0.006), (-1.060, 1.50, z0 + 0.005), (-1.060, 1.655, z0 + 0.004)], "#e8e5dd")
    return p


WUERZ = ["#8c4020", "#4d5929", "#bf9940", "#29211f", "#99241a"]


def gewuerzleiste(k):
    """Schwarze Leiste mit neun Gläsern, Ursprung an der Wand auf der Ablage."""
    p = S("wk_gewuerze%d" % k, ground=False, wear=0.1, ao=0.05)
    p.box("blech", (0, -0.006, 0.030), (0.440, 0.003, 0.056), "#202022", bevel=0.001)
    p.box("blech", (0, 0.008, 0.0015), (0.440, 0.030, 0.003), "#202022", bevel=0.001)
    p.tube("eisen", bend([(-0.218, 0.0, 0.004), (-0.218, 0.020, 0.056), (0.218, 0.020, 0.056), (0.218, 0.0, 0.004)], 0.012), 0.0022, "#202022", sides=6)
    p.box("blech", (0, 0.0, 0.0575), (0.440, 0.012, 0.0015), "#202022", bevel=0.0005)
    r = seed("wuerz%d" % k)
    for i in range(9):
        x = -0.190 + i * 0.0475
        c = WUERZ[int(r.integers(5))]
        h = 0.052 + 0.006 * r.random()
        p.lathe("keramik", [(0, -0.0045), (0.0188, -0.0045), (0.0192, -0.002), (0.0192, h), (0.0190, h + 0.0004)], c, seg=12, center=(x, 0, 0.031))
        p.lathe("keramik", [(0.0190, h + 0.0004), (0.0188, 0.060), (0.0165, 0.064)], "#c9cfcd", seg=12, center=(x, 0, 0.031))
        p.lathe("lack", [(0.0182, 0.0635), (0.0182, 0.0745), (0.017, 0.076), (0, 0.076)], "#1f1f21", seg=12, center=(x, 0, 0.031))
        p.lathe("lack", [(0.0168, 0.0), (0.0182, 0.0)], "#1f1f21", seg=12, center=(x, 0.0635, 0.031))
    return p


def kuechenrolle():
    """Küchenrolle, Anfang etwas gelöst."""
    p = S("wk_kuechenrolle", wear=0.0, ao=0.06)
    c, H = "#efece4", 0.110
    r = seed("rolle")
    g = []
    for y in (0, 0.003, H * 0.33, H * 0.66, H - 0.003, H):
        k = 0.0 if y in (0, H) else 0.0015
        g.append([((0.050 + k + 0.0008 * math.sin(5 * a)) * math.sin(a), y, (0.050 + k) * math.cos(a)) for a in np.linspace(0, 2 * math.pi, 28, endpoint=False)])
    skin(p, "stoff", g, c, close=True, flip=True, size=0.12)
    for y, s in ((H, 1), (0, -1)):
        p.lathe("papier", [(0.0205, y), (0.050, y)][::-s], mix(c, "#000000", 0.05), seg=28)
    p.lathe("karton", [(0.0205, H - 0.0005), (0.0205, 0.0)], "#b89a72", seg=16)
    p.lathe("karton", [(0.0207, 0.004), (0, 0.004)], "#8a7252", seg=16)
    cloth(p, [[(0.0522 * math.sin(a) + 0.0015, y, 0.0522 * math.cos(a) + b) for y in np.linspace(H - 0.001, 0.001, 4)] for a, b in ((0.2, 0.0), (0.5, 0.001), (0.8, 0.003), (1.05, 0.010), (1.2, 0.022))], 0.0008, mat="papier", color=c)
    return p


def tueten():
    """Knabberzeug und Kaffee, dicht zusammengestellt."""
    p = S("wk_tueten", wear=0.0, ao=0.08)
    bag(p, "k_tuete0", 0.150, 0.205, 0.062, (-0.085, 0, -0.045), rot(10, -5))
    bag(p, "k_tuete1", 0.140, 0.190, 0.060, (0.060, 0, -0.060), rot(-12, -4))
    bag(p, "k_tuete2", 0.125, 0.165, 0.050, (0.010, 0, 0.018), rot(4, -9))
    bag(p, "k_tuete3", 0.115, 0.150, 0.046, (0.118, 0, 0.028), rot(-26, -7))
    # Kaffeepäckchen, quadratisch gefaltet
    p.place((-0.120, 0.001, 0.050), rot(24))
    p.pack_box("k_tuete4", (0, 0.062, 0), (0.078, 0.122, 0.050))
    p.box("papier", (0, 0.1255, 0), (0.070, 0.006, 0.014), "#4a3020", bevel=0.002)
    p.place()
    return p


def broetchen(p, at, s=1.0):
    p.blob("essen", at, (0.044 * s, 0.026 * s, 0.034 * s), "#c98f4c", rough=0.10, seg=16, rings=9, flat=0.55, shade=0.22)


def teller_broetchen():
    p = S("wk_teller_broetchen", wear=0.05, ao=0.04)
    plate(p, 0.120, rand="#e4e0d4", seg=36)
    broetchen(p, (0, 0.0205, 0), 1.1)
    return p


def teller_klein(k):
    p = S("wk_teller_klein%d" % k, wear=0.05, ao=0.04)
    plate(p, 0.095 if k == 0 else 0.080, color="#e9e5da", rand="#dfe3df" if k else "#e9e5da", seg=32)
    if k == 0:
        broetchen(p, (0.006, 0.0195, 0), 0.95)
        r = seed("kruemel")
        for i in range(7):
            a, q = r.uniform(0, 6.28), r.uniform(0.045, 0.060)
            p.blob("essen", (q * math.sin(a), 0.0082, q * math.cos(a)), (0.0022, 0.0015, 0.002), "#b98a50", seg=5, rings=3)
    return p


def eckflaschen():
    """Fünf Flaschen und Dosen hinten links an der Wand: Öl, Essig, Salz, Senf, Tee."""
    p = S("wk_eckflaschen", wear=0.08, ao=0.06)
    oil = [(0.030, 0), (0.032, 0.004), (0.032, 0.115), (0.027, 0.140), (0.0145, 0.165), (0.0125, 0.200), (0.0140, 0.201), (0.0140, 0.207)]
    vin = [(0.027, 0), (0.0285, 0.004), (0.0285, 0.100), (0.0245, 0.122), (0.0130, 0.142), (0.0115, 0.172)]
    tin = [(0.028, 0), (0.0285, 0.001), (0.0285, 0.108), (0.0280, 0.110)]
    jar = [(0.026, 0), (0.028, 0.003), (0.028, 0.062), (0.0245, 0.070), (0.0245, 0.074)]
    bottle(p, (-0.130, 0, 0.0), oil, "#d3dbe2", "k_etikett0", 0.030, 0.095, (0.0150, 0.022, "#25251f"))
    bottle(p, (-0.064, 0, 0.010), vin, "#4a6fae", "k_etikett1", 0.026, 0.078, (0.0135, 0.016, "#8a2f22"))
    bottle(p, (0.000, 0, -0.002), tin, "#e6e3da", "k_etikett1", 0.030, 0.080, (0.0270, 0.007, "#e4dfd2"), mat="lack")
    bottle(p, (0.066, 0, 0.004), jar, "#8a5230", "k_etikett2", 0.012, 0.054, (0.0265, 0.013, "#e4dfd2"))
    bottle(p, (0.130, 0, 0.0), [(0.030, 0), (0.0305, 0.001), (0.0305, 0.092), (0.030, 0.094)], "#4c7a48", "k_etikett7", 0.020, 0.074, (0.0290, 0.010, "#c9b06a"), mat="lack", capmat="lack")
    return p


def eierkarton():
    p = S("wk_eierkarton", wear=0.0, ao=0.05)
    c = "#b8ad8c"
    rings = [(0.250, 0.092, 0.0, 0.012), (0.262, 0.104, 0.010, 0.014), (0.272, 0.114, 0.032, 0.016)]
    skin(p, "karton", [ringbox(w, d, y, r, 2) for w, d, y, r in rings], c, close=True, flip=True)
    skin(p, "karton", [ringbox(w, d, y, r, 2) for w, d, y, r in ((0.276, 0.118, 0.031, 0.016), (0.276, 0.118, 0.036, 0.016), (0.266, 0.108, 0.058, 0.018), (0.254, 0.096, 0.064, 0.020), (0.02, 0.01, 0.0645, 0.004))], mix(c, "#ffffff", 0.08), close=True, flip=True)
    pic(p, "k_eier", (0, 0.0656, 0), (0.175, 0.062), turn=rot(0, -90))
    for x in (-0.07, 0.07):
        p.box("karton", (x, 0.034, 0.0585), (0.030, 0.016, 0.004), c, bevel=0.0015)
    return p


def filterschachtel():
    p = S("wk_filterschachtel", wear=0.0, ao=0.05)
    p.pack_box("k_filter", (0, 0.050, 0), (0.120, 0.100, 0.055))
    return p


def dose():
    p = S("wk_dose", wear=0.05, ao=0.04)
    p.lathe("chrom", [(0, 0), (0.0310, 0), (0.0330, 0.0015), (0.0330, 0.004), (0.0318, 0.005), (0.0318, 0.109), (0.0330, 0.110), (0.0330, 0.1125), (0.0315, 0.114), (0.0300, 0.111), (0, 0.111)], "#c4c8cb", seg=22)
    p.wrap("k_etikett4", 0.0322, 0.006, 0.108, seg=22)
    return p


def stieltopf():
    """Kleiner Stieltopf aus Stahl, Stiel nach +x."""
    p = S("wk_stieltopf", wear=0.2, ao=0.05)
    p.lathe("stahl", [(0, 0), (0.046, 0), (0.050, 0.003), (0.052, 0.020), (0.052, 0.085), (0.0555, 0.089)], "#c6cacd", seg=28, crease=50)
    p.lathe("stahl", [(0.0555, 0.089), (0.0540, 0.0895), (0.0508, 0.085), (0.0505, 0.020), (0.046, 0.004), (0, 0.004)], "#a9adb1", seg=28, crease=50)
    p.box("stahl", (0.056, 0.074, 0), (0.012, 0.018, 0.022), "#c6cacd", bevel=0.002)
    p.tube("plastik", smooth([(0.058, 0.074, 0), (0.085, 0.082, 0), (0.125, 0.090, 0), (0.168, 0.088, 0)], 3), [0.0055, 0.0062, 0.007, 0.0078, 0.0085, 0.009, 0.0092, 0.0092, 0.009, 0.0075], "#1c1c1e", sides=10, flat=1.4)
    return p


def fliesenbild(k):
    p = S("wk_fliesenbild%d" % k, ground=False, wear=0.05, ao=0.02)
    p.box("keramik", (0, 0, 0.004), (0.130, 0.130, 0.008), "#e9e4d9", bevel=0.002, n=2)
    pic(p, "k_fliese%d" % k, (0, 0, 0.0083), (0.124, 0.124), mat="keramik")
    return p


def wandbrett():
    """Weißes Brett über der Haube auf zwei Blechwinkeln. Ursprung an der Wand, Oberkante y = 0."""
    p = S("wk_wandbrett", ground=False, wear=0.1, ao=0.08)
    p.box("lack", (0, -0.013, 0.135), (0.64, 0.026, 0.270), WEISS, bevel=0.002)
    for s in (-1, 1):
        p.box("blech", (s * 0.24, 0.045, 0.0018), (0.028, 0.140, 0.003), "#d9d6cd", bevel=0.001)
        p.box("blech", (s * 0.24, -0.0275, 0.105), (0.028, 0.003, 0.200), "#d9d6cd", bevel=0.001)
        p.box("blech", (s * 0.24, -0.013, 0.0018), (0.028, 0.032, 0.003), "#d9d6cd", bevel=0.001)
        for y in (0.030, 0.090):
            p.screw((s * 0.24, y, 0.0032), 0.004)
    return p


def keksdose():
    p = S("wk_keksdose", wear=0.15, ao=0.06)
    c = "#7c7434"
    skin(p, "lack", [ringbox(w, d, y, 0.022, 4) for w, d, y in ((0.02, 0.01, 0.0005), (0.236, 0.156, 0), (0.240, 0.160, 0.003), (0.240, 0.160, 0.072))], c, close=True, flip=True)
    skin(p, "lack", [ringbox(w, d, y, 0.024, 4) for w, d, y in ((0.240, 0.160, 0.066), (0.246, 0.166, 0.066), (0.246, 0.166, 0.084), (0.242, 0.162, 0.087), (0.215, 0.135, 0.088), (0.210, 0.130, 0.092), (0.02, 0.01, 0.093))], mix(c, "#c9b04a", 0.35), close=True, flip=True)
    pic(p, "k_keks", (0, 0.034, 0.0806), (0.190, 0.056), mat="lack")
    return p


# --------------------------------------------------------------------------------------------------- Haken, Tücher
def wandhaken(p, x=0.0):
    p.lathe("plastik", [(0, 0), (0.017, 0), (0.017, 0.004), (0.014, 0.006), (0, 0.006)], "#1f1f21", seg=18, axis="z", center=(x, 0.006, 0))
    p.tube("eisen", smooth([(x, 0.008, 0.004), (x, 0.002, 0.018), (x, -0.008, 0.028), (x, -0.004, 0.038), (x, 0.010, 0.041)], 3), 0.0033, "#1f1f21", sides=8)


def topflappen():
    """Schwarzer Topflappen, an der Ecke am Haken. Ursprung an der Wand auf Hakenhöhe."""
    p = S("wk_topflappen", ground=False, wear=0.05, ao=0.05)
    wandhaken(p)
    # Topflappen: gesteppte Raute 0,16 × 0,16 mit Schlaufe
    n, q = 25, 0.160 / 2
    g, col = np.zeros((n, n, 3)), np.zeros((n, n, 3))
    e = math.sqrt(0.5)
    for i in range(n):
        for j in range(n):
            u, v = i / (n - 1) * 2 - 1, j / (n - 1) * 2 - 1
            st = abs(math.sin(2 * math.pi * u)) * abs(math.sin(2 * math.pi * v))
            rim = max(abs(u), abs(v))
            a, b = u * q, v * q
            g[i, j] = ((a - b) * e, -0.147 + (a + b) * e, 0.012 + 0.006 * st + 0.014 * (0.15 * (u + v)) ** 2 + 0.004 * math.sin(2 * u + 1))
            col[i, j] = srgb("#232326" if rim > 0.88 else "#2c2d31")
    cloth(p, g, 0.007, mat="stoff_fein", color=col, size=0.12)
    p.tube("stoff_fein", smooth([(-0.005, -0.036, 0.014), (-0.008, -0.018, 0.024), (0.000, -0.0045, 0.029), (0.008, -0.018, 0.024), (0.005, -0.036, 0.014)], 3), 0.0024, "#232326", sides=6)
    return p


def geschirrtuch():
    """Gestreiftes Geschirrtuch, mit der Schlaufe am Haken. Ursprung an der Wand auf Hakenhöhe."""
    p = S("wk_geschirrtuch", ground=False, wear=0.05, ao=0.05)
    wandhaken(p)
    # Geschirrtuch
    g = hang(0.52, 0.030, 0.205, 5.0, 0.013, n=26, m=36, droop=0.07, name="geschirr")
    g = g + np.array([0.0, -0.018, 0.012])
    cloth(p, g, 0.0022, mat="stoff", cell="k_tuch")
    p.tube("stoff_fein", smooth([(-0.006, -0.022, 0.026), (-0.006, -0.010, 0.029), (0.000, -0.0045, 0.030), (0.006, -0.010, 0.029), (0.006, -0.022, 0.026)], 3), 0.0022, "#c9604f", sides=6)
    return p


def hakenpfanne(k):
    """Pfanne am Wandhaken, Boden zur Wand, Stiel nach oben mit Öse. Ursprung an der Wand auf Hakenhöhe."""
    p = S("wk_hakenpfanne%d" % k, ground=False, wear=0.2, ao=0.05)
    wandhaken(p)
    r, st, z = (0.112, 0.175, 0.010) if k == 0 else (0.090, 0.150, 0.010)
    cy = -st - r
    c = "#262628"
    p.lathe("blech", [(0, 0), (r * 0.75, 0), (r * 0.79, 0.002), (r * 0.985, 0.036), (r, 0.0395)], c, seg=28, axis="z", center=(0, cy, z - 0.006), crease=60)
    p.lathe("plastik_alt", [(r, 0.0395), (r * 0.965, 0.0385), (r * 0.77, 0.0055), (r * 0.73, 0.004), (0, 0.004)], "#1f1f21", seg=28, axis="z", center=(0, cy, z - 0.006), crease=60)
    p.box("alu", (0, -st - 0.002, z + 0.022), (0.030, 0.014, 0.014), "#9a9da0", bevel=0.003)
    p.tube("plastik", [(0, -st + 0.002, z + 0.022), (0, -st * 0.6, z + 0.023), (0, -0.030, z + 0.021)], [0.0075, 0.0095, 0.0080], "#1c1c1e", sides=10, flat=1.4)
    p.tube("chrom", [(0.011 * math.sin(a), -0.019 + 0.0145 * math.cos(a), z + 0.0195) for a in np.linspace(0, 2 * math.pi, 15)], 0.0024, "#a9acb0", sides=6, cap=False)
    return p


def deckenlampe(on):
    """Schale mit gewelltem Rand aus gelbem Glas unter der Decke. Ursprung an der Decke, hängt nach −y."""
    p = S("wk_deckenlampe_" + ("an" if on else "aus"), ground=False, wear=0.0, ao=0.0 if on else 0.05)
    p.lathe("messing", [(0, -0.026), (0.040, -0.026), (0.052, -0.018), (0.055, 0.0), (0, 0.0)], "#b59a5a", seg=24)
    p.rod("messing", (0, -0.150, 0), (0, -0.020, 0), 0.006, "#b59a5a", sides=10)
    p.lathe("messing", [(0, -0.166), (0.010, -0.162), (0.014, -0.150), (0.010, -0.142), (0, -0.142)], "#b59a5a", seg=14)
    p.glow = 0.9 if on else 0.0
    rows = [(0.012, -0.146, 0.0), (0.060, -0.143, 0.0), (0.115, -0.128, 0.002), (0.155, -0.104, 0.006), (0.180, -0.080, 0.013), (0.192, -0.066, 0.018)]
    for off, fl in ((0.0, False), (0.003, True)):
        g = [[((r + 0.4 * w * math.cos(9 * a)) * math.sin(a), y + off + w * math.cos(9 * a), (r + 0.4 * w * math.cos(9 * a)) * math.cos(a)) for a in np.linspace(0, 2 * math.pi, 72, endpoint=False)] for r, y, w in rows]
        skin(p, "keramik", g, "#e8b03c" if not fl else "#f4d489", close=True, flip=not fl)
    p.glow = 0.0
    return p


def lappen_rosa():
    """Rosa Schwammtuch, zweimal gefaltet und etwas zerknüllt."""
    p = S("wk_lappen_rosa", wear=0.0, ao=0.04)
    r = seed("lappen")
    ph = r.uniform(0, 6.28, 6)
    for k in range(2):
        n = 14
        g = np.zeros((n, n, 3))
        for i in range(n):
            for j in range(n):
                u, v = i / (n - 1) * 2 - 1, j / (n - 1) * 2 - 1
                f = (1 - u ** 4) * (1 - v ** 4)
                h = 0.004 + 0.008 * k + f * (0.006 + 0.005 * math.sin(3 * u + 2 * v + ph[k]) + 0.004 * math.sin(6 * v - 3 * u + ph[k + 2])) * (0.5 + 0.5 * k)
                g[i, j] = (u * 0.058 + 0.006 * k + 0.004 * math.sin(4 * v + ph[4]), h, -v * 0.044 + 0.005 * math.sin(3 * u + ph[5]) - 0.004 * k)
        cloth(p, g, 0.004, mat="stoff_fein", color=["#c9487e", "#dd5f94"][k], size=0.12)
    return p


# --------------------------------------------------------------------------------------------------- Tisch, Stühle
def tisch():
    """Schwarzbrauner Tisch 1,14 × 0,75, Platte 35 mm, Oberkante 0,7575, Zargen, Beine 50 mm."""
    p = S("wk_tisch", wear=0.33, split=0.2, ao=0.2)
    c = "#2b2523"
    p.box("lackholz", (0, 0.740, 0), (1.14, 0.035, 0.75), c, bevel=0.003, n=2)
    for x in (-0.53, 0.53):
        for z in (-0.335, 0.335):
            p.box("lackholz", (x, 0.3625, z), (0.050, 0.721, 0.050), c, bevel=0.003)
            p.lathe("gummi", [(0.018, 0), (0.018, 0.004)], "#1a1a1b", seg=10, center=(x, 0, z))
    for z in (-0.333, 0.333):
        p.box("lackholz", (0, 0.687, z), (1.012, 0.072, 0.020), c, bevel=0.002)
    for x in (-0.528, 0.528):
        p.box("lackholz", (x, 0.687, 0), (0.020, 0.072, 0.622), c, bevel=0.002)
    return p


def holzkiste():
    """Flache Holzkiste mit Teebeuteln, Streuern und Servietten; zwischen den Dingen steht eine Flasche aus dem Kleinzeug (vorn Mitte frei)."""
    p = S("wk_holzkiste", wear=0.2, ao=0.06)
    c, W, D = "#c39a66", 0.120, 0.180
    p.box("kiefer", (0, 0.0022, 0), (2 * W - 0.004, 0.0044, 2 * D - 0.004), c, bevel=0.001)
    for s in (-1, 1):
        p.box("kiefer", (s * (W - 0.005), 0.046, 0), (0.010, 0.092, 2 * D), c, bevel=0.0015)
        p.place((0, 0, s * (D - 0.005)), None)
        slot = sbox(-W + 0.010, 0.0, W - 0.010, 0.092).difference(rrect(0.080, 0.022, 0.0105, (0, 0.066), q=4))
        p.plate("kiefer", slot, -0.005, 0.005, mix(c, "#ffffff", 0.05), bevel=0.001)
        p.place()
    for k, (x, z, yaw) in enumerate(((-0.068, -0.130, 4), (0.004, -0.128, -5), (0.072, -0.070, 8), (-0.070, -0.040, -6), (-0.074, 0.060, 5))):
        h = 0.120 + 0.012 * (k % 3)
        p.place((x, 0.0045, z), rot(yaw))
        p.box("lack", (0, h / 2, 0), (0.060, h, 0.060), ["#e6e3da", "#33669f", "#e0b03a"][k % 3], bevel=0.003)
        p.box("papier", (0, h * 0.55, 0), (0.0606, h * 0.3, 0.0606), ["#cfd8df", "#e6e3da", "#f0dc9a"][k % 3], n=0)
    p.place()
    return p


def riegel():
    p = S("wk_riegel", wear=0.0, ao=0.03)
    p.place((0, 0.0, 0.0), rot(90, 0))
    bag(p, "k_riegel", 0.064, 0.165, 0.020, (0, 0.011, -0.0825), rot(0, 90))
    p.place()
    return p


def buerostuhl():
    """Bürostuhl mit Netzlehne, Kopfstütze und Armlehnen; man schaut nach +z."""
    p = S("wk_buerostuhl", wear=0.2, ao=0.18)
    b = "#222225"
    for i in range(5):                                  # Fußkreuz und Doppelrollen
        old = turned(p, rot(72 * i))
        p.tube("plastik", smooth([(0, 0.105, 0.020), (0, 0.100, 0.10), (0, 0.082, 0.20), (0, 0.070, 0.285)], 2), [0.026, 0.025, 0.023, 0.021, 0.019, 0.017, 0.015], b, sides=10, flat=0.75)
        p.rod("chrom", (0, 0.045, 0.283), (0, 0.075, 0.283), 0.0055, "#8a8d90", sides=8)
        p.box("plastik", (0, 0.046, 0.283), (0.016, 0.026, 0.040), "#18181a", bevel=0.005)
        for s in (-1, 1):
            p.lathe("gummi", [(0, 0.008), (0.022, 0.008), (0.026, 0.011), (0.026, 0.022), (0.022, 0.026), (0, 0.027)] if s > 0 else [(0, -0.027), (0.022, -0.026), (0.026, -0.022), (0.026, -0.011), (0.022, -0.008), (0, -0.008)], "#151517", seg=16, axis="x", center=(0, 0.026, 0.290))
        back(p, old)
    p.lathe("plastik", [(0.045, 0.085), (0.048, 0.092), (0.042, 0.128), (0.030, 0.134)], b, seg=20)
    p.lathe("plastik", [(0.029, 0.130), (0.029, 0.255), (0.026, 0.260), (0.014, 0.260)], "#2c2c30", seg=16)
    p.lathe("chrom", [(0.0135, 0.255), (0.0135, 0.395)], "#b0b4b8", seg=14)
    p.box("eisen", (0, 0.402, -0.010), (0.150, 0.040, 0.210), "#1b1b1d", bevel=0.008, n=2)
    p.tube("eisen", bend([(0.05, 0.398, 0.02), (0.19, 0.394, 0.03), (0.215, 0.388, 0.03)], 0.02), 0.0045, "#1b1b1d", sides=6)
    p.box("plastik", (0.225, 0.388, 0.03), (0.045, 0.012, 0.022), "#1b1b1d", bevel=0.004)
    # Sitz: Schale und Polster, vorn abfallend
    p.box("plastik", (0, 0.432, 0.0), (0.400, 0.022, 0.400), "#1b1b1d", bevel=0.010, n=2)
    n, m = 14, 32
    rows = [(0.0, -0.034), (0.86, -0.034), (0.955, -0.026), (0.99, -0.010), (1.0, 0.004), (0.985, 0.020), (0.94, 0.031), (0.86, 0.037), (0.60, 0.034), (0.3, 0.030), (0.0, 0.029)]
    g = np.array([oval(0.480 * k, 0.470 * k, 0.470 + y, 3.4, m) for k, y in rows])
    g[..., 1] -= 0.030 * np.clip((g[..., 2] - 0.10) / 0.135, 0, 1) ** 2
    skin(p, "stoff_fein", g, "#28282c", close=True, flip=True)
    ring = [(x * 0.996, y, z * 0.996) for x, y, z in g[5]]
    p.tube("stoff_fein", ring + ring[:1], 0.0030, "#1a1a1c", sides=5, cap=False)
    # Lehne: gebogener Rahmen mit Netz
    def spine(y):                                        # Seitenlinie: Lende vor, Schultern zurück
        t = (y - 0.560) / 0.56
        return -0.235 - 0.045 * t - 0.030 * math.sin(math.pi * (t * 1.25 + 0.10)) * -1 * 0.6 - 0.055 * t * t
    ys = np.linspace(0.560, 1.120, 16)
    hw = lambda t: 0.222 * (1 - 0.16 * abs(2 * t - 0.95) ** 3)
    net = np.array([[(u * hw((y - 0.56) / 0.56), y, spine(y) + 0.045 * u * u) for u in np.linspace(-1, 1, 11)] for y in ys])
    cloth(p, net, 0.005, mat="geflecht", color="#3a3a40", size=0.075)
    left, right = net[:, 0], net[:, -1]
    loop = smooth(np.concatenate([left[::3], net[-1, 2:-2:3], right[::-3], net[0, -3:1:-3], left[:1]]), 3)
    p.tube("plastik", loop, 0.0115, b, sides=10, cap=False)
    p.tube("plastik", smooth([(0, 0.402, -0.10), (0, 0.400, -0.215), (0, 0.455, -0.290), (0, 0.60, -0.300), (0, 0.78, -0.315), (0, 1.00, -0.360), (0, 1.115, -0.350)], 4), [0.024] * 8 + [0.021] * 9 + [0.018] * 8, b, sides=10, flat=0.7)
    cushion(p, "stoff_fein", (0, 0.700, spine(0.70) + 0.012), (0.330, 0.035, 0.130), "#26262a", turn=rot(0, 90 - 2), dome=0.006, n=24)   # Lendenpolster
    for y in (0.70, 0.98):
        p.box("plastik", (0, y, spine(y) - 0.030), (0.300, 0.034, 0.022), b, bevel=0.009, n=2)
    # Kopfstütze
    for s in (-1, 1):
        p.tube("chrom", smooth([(s * 0.045, 1.09, spine(1.09) - 0.010), (s * 0.045, 1.17, spine(1.12) - 0.020), (s * 0.045, 1.240, spine(1.12) + 0.016)], 3), 0.0055, "#6a6d70", sides=8)
    h = np.array([oval(0.280 * k, 0.130 * k, y * 0.050, 3.2, 28) for k, y in ((0, -0.5), (0.8, -0.5), (0.95, -0.36), (1, 0), (0.95, 0.36), (0.8, 0.5), (0.4, 0.54), (0, 0.55))])
    h[..., 1] += 0.35 * h[..., 0] ** 2 * 3
    old = turned(p, rot(0, 82), (0, 1.245, spine(1.12) + 0.030))
    skin(p, "stoff_fein", h, "#28282c", close=True, flip=True)
    back(p, old)
    # Armlehnen
    for s in (-1, 1):
        p.tube("plastik", smooth([(s * 0.150, 0.420, -0.020), (s * 0.245, 0.425, -0.025), (s * 0.272, 0.470, -0.022), (s * 0.270, 0.560, -0.005), (s * 0.268, 0.672, 0.0)], 3), [0.016] * 7 + [0.018] * 6, b, sides=10, flat=0.7)
        cushion(p, "gummi", (s * 0.266, 0.684, 0.020), (0.074, 0.030, 0.250), "#141416", dome=0.003, n=24, e=3.0)
    p.solid((0, 0.475, 0), (0.46, 0.95, 0.46))
    return p


def bugholzstuhl():
    """Bugholzstuhl mit gekreuzter Lehne, schwarz, Sitz in hellem Holz; man schaut nach +z."""
    p = S("wk_bugholzstuhl", wear=0.1, ao=0.15)
    c = "#232021"
    # Sitz: runde Platte mit Mulde, darunter der Reif
    p.lathe("eiche", [(0, 0.440), (0.196, 0.440), (0.203, 0.444), (0.205, 0.452), (0.202, 0.459), (0.193, 0.462), (0.16, 0.4595), (0.09, 0.456), (0, 0.455)], "#c79a66", seg=36, crease=50)
    p.lathe("lackholz", [(0.180, 0.410), (0.206, 0.410), (0.211, 0.415), (0.211, 0.436), (0.206, 0.440), (0.180, 0.440)], c, seg=36)
    leg = lambda pts, r: p.tube("lackholz", smooth(pts, 4), r, c, sides=10)
    for s in (-1, 1):
        leg([(s * 0.150, 0.425, 0.140), (s * 0.166, 0.30, 0.155), (s * 0.180, 0.14, 0.176), (s * 0.196, 0.0, 0.200)], [0.0165] * 5 + [0.0155] * 4 + [0.0140] * 4)
    # Hinterbeine und Lehnenbogen aus einem Stück
    r = [(-0.196, 0.0, -0.235), (-0.184, 0.20, -0.180), (-0.178, 0.42, -0.146), (-0.192, 0.60, -0.180), (-0.200, 0.74, -0.222), (-0.170, 0.855, -0.258), (-0.092, 0.905, -0.274), (0, 0.916, -0.278)]
    leg(r + [(-x, y, z) for x, y, z in r[-2::-1]], 0.0150)
    # Kreuz in der Lehne
    for s in (-1, 1):
        zz = 0.007 * s
        leg([(s * 0.160, 0.440, -0.150), (s * 0.120, 0.54, -0.172 + zz), (0, 0.675, -0.212 + zz), (-s * 0.125, 0.80, -0.244 + zz), (-s * 0.176, 0.845, -0.254)], 0.0088)
    # Stützring zwischen den Beinen
    v, h = (0.172, 0.166), (0.182, -0.175)
    ring = bend([(0, 0.225, v[1]), (v[0], 0.225, v[1]), (h[0], 0.225, h[1]), (-h[0], 0.225, h[1]), (-v[0], 0.225, v[1]), (0, 0.225, v[1])], 0.018, 3)
    p.tube("lackholz", ring, 0.0090, c, sides=8, cap=False)
    for s in (-1, 1):                                    # Schrauben, wo der Ring an den Beinen sitzt
        p.lathe("messing", [(0.005, 0), (0.004, 0.003), (0, 0.003)], "#a08a50", seg=8, axis="z", center=(s * 0.170, 0.225, 0.181))
    for x, z in ((-0.196, 0.200), (0.196, 0.200), (-0.196, -0.235), (0.196, -0.235)):
        p.lathe("gummi", [(0.0145, 0), (0.0150, 0.004), (0.0135, 0.009)], "#151515", seg=10, center=(x, -0.0005, z))
    p.solid((0, 0.44, -0.02), (0.40, 0.88, 0.42))
    return p


# --------------------------------------------------------------------------------------------------- Fenster, Bild, Kühlschrank
def fensterbank():
    """Sieben Dinge auf der Fensterbank, längs x (0 bis 1,02): Kräutertopf, Pfeffermühle, Öl, Honig, Topf mit Basilikum, Flasche, Teedose."""
    p = S("wk_fensterbank", wear=0.08, ao=0.06)
    rng = seed("fenster")
    greens = ["#4f8a3a", "#5f9a44", "#3f7a38"]
    for x, r, h, c, n, l in ((0.0, 0.042, 0.075, "#b8663f", 22, 0.11), (0.68, 0.045, 0.080, "#d9d3c4", 26, 0.13)):
        pot(p, r, h, c, mat="terrakotta" if x == 0 else "keramik", at=(x, 0, 0), saucer=True)
        for i in range(n):
            a, q = i * 2.4, 0.030 * math.sqrt(i / n)
            y = h * 0.9 + l * rng.uniform(0.35, 1.0)
            b = np.array([x + q * math.sin(a), h * 0.88, q * math.cos(a)])
            t = np.array([x + (q + 0.030) * math.sin(a), y, (q + 0.026) * math.cos(a)])
            p.tube("matt", [b, t], 0.0011, "#6a8a44", sides=3, cap=False)
            for s in (-1, 1):
                aa = a + s * 1.3
                blade(p, t, t + (0.030 * math.sin(aa), 0.008, 0.028 * math.cos(aa)), 0.021, greens[(i + s) % 3], 0.006, rows=3)
    p.lathe("nussbaum", [(0, 0), (0.024, 0), (0.026, 0.004), (0.024, 0.018), (0.016, 0.050), (0.019, 0.085), (0.020, 0.100), (0.017, 0.106), (0.019, 0.112), (0.020, 0.130), (0.012, 0.142), (0, 0.144)], "#2c2320", seg=20, center=(0.170, 0, 0.004), crease=50)
    p.lathe("chrom", [(0.0045, 0.143), (0.0055, 0.148), (0.003, 0.153), (0, 0.154)], CHROM, seg=10, center=(0.170, 0, 0.004))
    bottle(p, (0.340, 0, -0.002), [(0.029, 0), (0.031, 0.004), (0.031, 0.100), (0.026, 0.122), (0.013, 0.142), (0.0115, 0.180)], "#d9b83a", "k_etikett0", 0.026, 0.084, (0.0135, 0.014, "#25251f"))
    bottle(p, (0.510, 0, 0.004), [(0.030, 0), (0.033, 0.004), (0.033, 0.066), (0.029, 0.074), (0.029, 0.078)], "#a86420", "k_etikett2", 0.014, 0.056, (0.031, 0.014, "#c9a23a"), capmat="lack")
    bottle(p, (0.850, 0, 0.0), [(0.028, 0), (0.030, 0.004), (0.030, 0.120), (0.025, 0.142), (0.0125, 0.160), (0.0115, 0.196)], "#232528", "k_etikett6", 0.034, 0.100, (0.013, 0.016, "#8a2f22"))
    bottle(p, (1.020, 0, 0.0), [(0.036, 0), (0.0365, 0.001), (0.0365, 0.120), (0.036, 0.122)], "#d9b02e", "k_etikett3", 0.010, 0.110, (0.0345, 0.012, "#e4dfd2"), mat="lack", capmat="lack")
    return p


def bild_meer():
    """Sonnenuntergang am Meer, 0,62 × 0,62, in schmalem dunklem Holzrahmen. Ursprung an der Wand, Mitte."""
    p = S("wk_bild_meer", ground=False, wear=0.12, ao=0.04)
    fr, W = 0.026, 0.62
    prof = [(0.0, 0.0), (0.0, 0.024), (0.003, 0.028), (0.012, 0.030), (0.020, 0.026), (fr, 0.018), (fr, 0.010)]        # (nach innen, nach vorn)
    for k in range(4):
        old = turned(p, rot(0, 0, 90 * k))
        for (a, za), (b, zb) in zip(prof, prof[1:]):
            h = W / 2
            q = [(-(h - a), h - a, za), (h - a, h - a, za), (h - b, h - b, zb), (-(h - b), h - b, zb)]
            nn = np.cross(np.array(q[1]) - q[0], np.array(q[3]) - q[0])
            nn = -nn if (nn[2] < 0 if abs(nn[2]) > 1e-9 else (nn[1] < 0) == (a < fr / 2)) else nn
            p.add("nussbaum", q, [nn] * 4, [(0, 1, 2), (0, 2, 3)], "#4a2f22")
        back(p, old)
    p.sheet("karton", sbox(-W / 2, -W / 2, W / 2, W / 2), 0.0, "#6a5038", back=True)
    pic(p, "k_meer", (0, 0, 0.0125), (W - 2 * fr + 0.002, W - 2 * fr + 0.002))
    return p


def kuehlschrank():
    """Schwarze Kühl-Gefrier-Kombination 0,60 × 1,84 × 0,58, unten das Gefrierfach, oben voller Postkarten, Zettel und Magnete."""
    p = S("wk_kuehlschrank", wear=0.15, split=0.25, ao=0.12)
    c, W = "#1b1b1e", 0.600
    p.box("blech", (0, 0.935, -0.033), (W, 1.770, 0.514), "#1f1f22", bevel=0.006, n=2)
    p.box("matt", (0, 0.028, -0.035), (W - 0.05, 0.050, 0.44), "#141415", n=0)
    for x in (-0.25, 0.25):
        for z in (-0.24, 0.17):
            p.lathe("plastik", [(0.020, 0), (0.020, 0.010), (0.010, 0.014), (0.010, 0.05)], "#141415", seg=10, center=(x, 0, z))
    p.box("lack", (0, 1.8305, -0.004), (W, 0.019, 0.572), c, bevel=0.005, n=2)
    zf = 0.238
    for y0, y1 in ((0.052, 0.716), (0.724, 1.818)):
        p.box("gummi", (0, (y0 + y1) / 2, 0.231), (W - 0.030, y1 - y0 - 0.030, 0.016), "#3a3a3d", n=0)
        p.box("lack", (0, (y0 + y1) / 2, zf + 0.0235), (W - 0.002, y1 - y0, 0.047), c, bevel=0.009, n=3)
    f = zf + 0.047
    for y in (0.500, 1.120):                              # Griffstangen mit Haltern
        for s in (-1, 1):
            p.box("alu", (-0.250, y + s * 0.150, f + 0.014), (0.014, 0.024, 0.032), "#8d9094", bevel=0.003)
        p.lathe("alu", [(0, -0.190), (0.0085, -0.190), (0.0095, -0.188), (0.0095, 0.188), (0.0085, 0.190), (0, 0.190)], "#a4a8ac", seg=14, center=(-0.250, y, f + 0.036))
    for y in (0.720, 1.822):                              # Scharnierkappen
        p.box("plastik", (0.270, y, 0.262), (0.036, 0.006, 0.030), "#141415", bevel=0.002)
    # Postkarten und Zettel, je mit Magnet
    r = seed("magnete")
    items = [("k_karte0", -0.105, 1.665, 0.130, 0.105, -3), ("k_karte3", 0.055, 1.690, 0.112, 0.092, 4), ("k_zettel0", 0.205, 1.640, 0.090, 0.125, -2), ("k_karte1", -0.135, 1.520, 0.118, 0.098, 5),
             ("k_karte4", 0.030, 1.560, 0.105, 0.086, -4), ("k_zettel1", 0.150, 1.480, 0.080, 0.094, 6), ("k_karte2", -0.045, 1.430, 0.112, 0.092, -6), ("k_karte5", -0.140, 1.330, 0.100, 0.082, 2),
             ("k_zettel2", 0.090, 1.345, 0.090, 0.090, -3), ("k_karte0", 0.215, 1.300, 0.088, 0.072, 5), ("k_karte3", -0.030, 1.235, 0.095, 0.078, 3), ("k_zettel1", -0.140, 1.150, 0.070, 0.082, -8),
             ("k_karte1", 0.120, 1.180, 0.108, 0.089, -2), ("k_karte4", 0.010, 1.080, 0.100, 0.082, 5), ("k_zettel0", 0.205, 1.030, 0.076, 0.104, 3), ("k_karte2", -0.110, 0.980, 0.108, 0.089, -4), ("k_karte5", 0.075, 0.930, 0.096, 0.079, 2)]
    col = ["#c23a2c", "#e0b030", "#2f6fa8", "#3f8a4a", "#e8e4da", "#8a4a8a"]
    for k, (cell, x, y, w, h, a) in enumerate(items):
        z = f + 0.0006 + 0.0005 * (k % 3)
        t = rot(0, 0, a)
        p.box("papier", (x, y, z), (w, h, 0.0006), "#f1eee6", n=0, turn=t)
        pic(p, cell, (x, y, z + 0.0005), (w, h), turn=t)
        q = np.array([x, y, z]) + t @ np.array([r.uniform(-0.2, 0.2) * w, h * 0.40, 0])
        if k % 4 == 3:
            p.box("plastik", q + (0, 0, 0.003), (0.020, 0.020, 0.006), col[k % 6], bevel=0.002, turn=t)
        else:
            p.lathe("plastik", [(0.0095, 0), (0.0095, 0.003), (0.0075, 0.006), (0, 0.007)], col[k % 6], seg=14, axis="z", center=tuple(q), crease=50)
    for k, (x, y) in enumerate(((0.255, 1.480), (-0.195, 1.440), (0.250, 1.170), (-0.060, 1.330), (0.262, 1.750))):    # freie Magnete
        p.lathe("plastik", [(0.012, 0), (0.012, 0.003), (0.009, 0.007), (0, 0.008)], col[(k * 2 + 1) % 6], seg=14, axis="z", center=(x, y, f - 0.0003), crease=50)
    p.solid((0, 0.92, 0), (0.60, 1.84, 0.58))
    return p


def kuehlpflanzen():
    """Drei helle Töpfe nebeneinander mit buschigen Grünpflanzen."""
    p = S("wk_kuehlpflanzen", wear=0.05, ao=0.08)
    r = seed("kuehl")
    for j, x in enumerate((0.14, 0.0, -0.14)):
        pot(p, 0.060, 0.090, "#dbd6cc", at=(x, 0, 0))
        for i in range(17):
            a, l = i * 2.4 + j, r.uniform(0.07, 0.15)
            b = np.array([x + 0.014 * math.sin(a), 0.082, 0.014 * math.cos(a)])
            t = b + (l * math.sin(a) * 0.8, r.uniform(0.06, 0.16), l * math.cos(a) * 0.8)
            blade(p, b, t, 0.030, ["#3f7038", "#4f8242", "#5f9148"][(i + j) % 3], r.uniform(0.01, 0.05), rows=5, wide=0.55)
    return p


def brettflaschen():
    """Reihe auf dem Brett: Flaschen in Dunkelgrün, Gelb, Pink, Braun, dazwischen eine blaue und eine gelbe Schachtel."""
    p = S("wk_brettflaschen", wear=0.08, ao=0.07)
    r = seed("brett")
    cols = ["#29332e", "#d3ae4c", "#c7387f", "#2b4c97", "#4a4032", "#73361d", "#29332e", "#d3ae4c"]
    for i, c in enumerate(cols):
        x, z = (i - 3.5) * 0.075, 0.008 * (i % 2)
        if i % 4 == 3:
            h = 0.235 + 0.045 * (i > 4)
            p.box("papier", (x, h / 2, z), (0.066, h, 0.110), c, bevel=0.0015)
            p.box("papier", (x, h * 0.6, z), (0.0666, h * 0.28, 0.1106), "#e4ddca", n=0)
            continue
        h = r.uniform(0.17, 0.29)
        prof = [(0.029, 0), (0.0315, 0.004), (0.0315, h * 0.60), (0.027, h * 0.70), (0.0135, h * 0.80), (0.0120, h * 0.97)]
        bottle(p, (x, 0, z), prof, c, ["k_etikett0", "k_etikett1"][i % 2], h * 0.18, h * 0.50, (0.0135, 0.014, mix(c, "#000000", 0.35)))
    return p


def blaue_packung():
    p = S("wk_blaue_packung", wear=0.0, ao=0.05)
    p.box("papier", (0, 0.130, 0), (0.120, 0.260, 0.060), "#526b9e", bevel=0.0015)
    p.box("papier", (0, 0.130, 0.0302), (0.090, 0.090, 0.0006), "#d9ccb2", n=0)
    return p


def kartons():
    """Spielesammlung und Puzzle übereinander."""
    p = S("wk_kartons", wear=0.0, ao=0.08)
    p.pack_box("k_karton_gelb", (0, 0.070, 0), (0.240, 0.138, 0.200))
    p.box("papier", (0, 0.108, 0), (0.2425, 0.062, 0.2025), "#e4b83a", bevel=0.001)
    p.place((0.020, 0.1395, 0), rot(7))
    p.pack_box("k_karton_gruen", (0, 0.030, 0), (0.300, 0.058, 0.220))
    p.box("papier", (0, 0.044, 0), (0.3025, 0.030, 0.2225), "#567f4e", bevel=0.001)
    p.place()
    return p


def klappkiste():
    """Grüne Klappkiste 0,36 × 0,26 × 0,30 mit durchbrochenen Wänden."""
    p = S("wk_klappkiste", wear=0.25, ao=0.12)
    W, H, D, c = 0.36, 0.26, 0.30, "#2f7a3c"
    from shapely.ops import unary_union

    def wall(w):
        slots = [rrect(w / n - 0.012, 0.040, 0.006, (-w / 2 + 0.018 + (i + 0.5) * (w - 0.036) / n, y), q=2) for n, ys in ((5, (0.060, 0.112, 0.164)),) for i in range(n) for y in ys]
        grip = rrect(0.090, 0.026, 0.012, (0, 0.222), q=3)
        return sbox(-w / 2, 0.012, w / 2, H - 0.004).difference(unary_union(slots + [grip]))
    for k, (w, off) in enumerate(((W, D / 2), (D, W / 2), (W, D / 2), (D, W / 2))):
        p.place((0, 0, 0), rot(90 * k))
        p.place(p.turn @ np.array([0, 0, off - 0.006]), rot(90 * k))
        p.plate("plastik", wall(w - 0.004), 0, 0.0045, c)
        p.box("plastik", (0, H - 0.006, 0.0035), (w, 0.012, 0.014), mix(c, "#ffffff", 0.06), bevel=0.003)
        p.box("plastik", (0, 0.020, 0.0035), (w, 0.016, 0.009), c, bevel=0.002)
        p.box("plastik", (0, 0.137, 0.0030), (w - 0.02, 0.010, 0.007), mix(c, "#000000", 0.08), bevel=0.002)
        p.box("plastik", (w / 2 - 0.006, H / 2, 0.0025), (0.010, H - 0.02, 0.008), c, bevel=0.002)
        p.box("plastik", (-w / 2 + 0.006, H / 2, 0.0025), (0.010, H - 0.02, 0.008), c, bevel=0.002)
    p.place()
    p.box("plastik", (0, 0.0085, 0), (W - 0.006, 0.010, D - 0.006), mix(c, "#000000", 0.12), bevel=0.002)
    for x in (-0.13, 0.13):
        p.box("plastik", (x, 0.002, 0), (0.030, 0.006, D - 0.04), c, n=0)
    p.solid((0, 0.14, 0), (W, 0.28, D))
    return p


def wandleuchte():
    """Wandarm mit gelbem Schirm, der nach oben offen ist. Ursprung an der Wand, vorn +z; Schirm bei z = 0,28."""
    p = S("wk_wandleuchte", ground=False, wear=0.12, ao=0.05)
    p.lathe("chrom", [(0, 0), (0.038, 0), (0.038, 0.012), (0.034, 0.017), (0, 0.018)], CHROM, seg=24, axis="z")
    p.tube("chrom", smooth([(0, 0, 0.014), (0, -0.030, 0.090), (0, -0.045, 0.190), (0, -0.034, 0.270), (0, -0.018, 0.280), (0, 0.0, 0.280)], 4), 0.0065, CHROM, sides=10)
    p.lathe("chrom", [(0.012, -0.018), (0.018, -0.012), (0.018, 0.004)], CHROM, seg=16, center=(0, 0, 0.28))
    sh = [(0.016, -0.016), (0.034, -0.012), (0.066, 0.016), (0.092, 0.058), (0.110, 0.108), (0.119, 0.140)]
    p.lathe("lack", sh + [(0.1205, 0.1415)], "#d79f22", seg=32, center=(0, 0, 0.28), crease=60)
    p.lathe("lack", [(0.1205, 0.1415), (0.1170, 0.1405)] + [(r - 0.002, y + 0.002) for r, y in sh[::-1][1:]] + [(0, -0.013)], "#f1dfae", seg=32, center=(0, 0, 0.28), crease=60)
    p.lathe("plastik", [(0.014, -0.0145), (0.014, 0.030), (0.0135, 0.032), (0, 0.032)], "#e6e2d6", seg=14, center=(0, 0, 0.28))
    return p


def leuchtmittel(on):
    """Glühbirne im Schirm der Wandleuchte (gleicher Ursprung) und bei Licht der helle Boden des Schirms."""
    p = S("wk_wandlicht_" + ("an" if on else "aus"), ground=False, ao=0.0 if on else 0.02)
    p.glow = 2.2 if on else 0.0
    p.lathe("licht" if on else "keramik", [(0.0142, -0.0105), (0.0142, 0.029), (0.013, 0.030), (0.016, 0.044), (0.027, 0.064), (0.030, 0.082), (0.026, 0.100), (0.014, 0.111), (0, 0.114)], "#ffe2a0" if on else "#ece8dc", seg=20, center=(0, 0, 0.28), crease=60)
    if on:
        p.glow = 0.75
        p.lathe("licht", [(0.1165, 0.1395), (0.107, 0.1105), (0.0895, 0.0605), (0.0635, 0.0185), (0.032, -0.0095), (0.015, -0.0100)], "#f4c860", seg=32, center=(0, 0, 0.28), crease=60)
    p.glow = 0.0
    return p


def schalter():
    p = S("wk_schalter", ground=False, wear=0.08, ao=0.02)
    p.box("plastik", (0, 0, 0.0045), (0.082, 0.082, 0.009), "#ece9e0", bevel=0.003, n=2)
    p.box("matt", (0, 0, 0.0085), (0.058, 0.058, 0.002), "#a9a69c", n=0)
    p.box("plastik", (0, 0, 0.0110), (0.0555, 0.0555, 0.009), "#f0ede5", bevel=0.003, n=2, turn=rot(0, 4))
    return p


BUILD = [unterschraenke, arbeitsplatte, herd, kochfeld, spuele, pfanne, abtropf, spuelzeug, oberschrank, haube, partial(haubenlicht, True), partial(haubenlicht, False),
         mikrowelle, fritteuse, wasserkocher, steckdosen, partial(gewuerzleiste, 0), partial(gewuerzleiste, 1), kuechenrolle, tueten, teller_broetchen, partial(teller_klein, 0), partial(teller_klein, 1),
         eckflaschen, eierkarton, filterschachtel, dose, stieltopf, partial(fliesenbild, 0), partial(fliesenbild, 1), wandbrett, keksdose, topflappen, geschirrtuch, partial(hakenpfanne, 0), partial(hakenpfanne, 1), partial(deckenlampe, True), partial(deckenlampe, False), lappen_rosa, tisch, holzkiste, riegel,
         buerostuhl, bugholzstuhl, fensterbank, bild_meer, kuehlschrank, kuehlpflanzen, brettflaschen, blaue_packung, kartons, klappkiste, wandleuchte, partial(leuchtmittel, True), partial(leuchtmittel, False), schalter]
