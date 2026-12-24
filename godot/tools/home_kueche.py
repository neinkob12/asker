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
from shopkit import Shop, disc, mix, rot, rrect, seed, srgb

WEISS, SCHWARZ, CHROM, STAHL = "#eae7df", "#1c1c1e", "#d3d6d9", "#b9bdc1"
WAND = -0.298                       # Fliesen hinter der Zeile
PLATTE = 0.900                      # Oberkante der Arbeitsplatte


# --------------------------------------------------------------------------------------------------- Werkzeuge
class Kleinzeug(Shop):
    """Baukasten mit Rundungen nach Größe: Was nur Millimeter dick ist, braucht keine 24 Ecken."""

    def lathe(self, mat, prof, color="#ffffff", seg=24, **kw):
        r = max(abs(q[0]) for q in prof)
        super().lathe(mat, prof, color, seg=min(seg, 8 if r < 0.007 else 12 if r < 0.016 else 16 if r < 0.028 else 20 if r < 0.05 else 40), **kw)

    def tube(self, mat, path, r, color="#ffffff", sides=8, **kw):
        q = max(r) if np.ndim(r) else r
        super().tube(mat, path, r, color, sides=min(sides, 5 if q < 0.004 else 6 if q < 0.0065 else 8 if q < 0.0095 else 12), **kw)


def S(name, ground=True, wear=0.12, fett=0.0, **kw):
    p = Kleinzeug(name, ground=ground, **kw)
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
def fit_text(d, box, _t, _f, c):
    """Unlesbarer Schriftzug: nur kurze Balken in der Farbe der Schrift."""
    x0, y0, x1, y1 = box
    r = seed(str(box))
    m, h, x = (y0 + y1) / 2, max((y1 - y0) * 0.20, 1), x0 + (x1 - x0) * 0.08
    while x < x1 - (x1 - x0) * 0.12:
        w = (x1 - x0) * r.uniform(0.08, 0.2)
        d.rounded_rectangle((x, m - h, min(x + w, x1 - 2), m + h), max(int(h * 0.5), 1), fill=c)
        x += w + (x1 - x0) * 0.05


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


def sunset(w=330, h=462):
    """Strand am Abend: oben graublauer Himmel, am Horizont ein glühendes Band, darunter dunkle Wellen und nasser Sand, der spiegelt."""
    y, x = np.mgrid[0:h, 0:w] / np.array([h - 1, w - 1])[:, None, None]
    n = noise(w, h, 3, 16, "wolken", 5)
    a = ramp([(0, "#7f7b86"), (0.20, "#958a90"), (0.34, "#b39488"), (0.43, "#d99a62"), (0.475, "#eeb066")], y + n * 0.05)
    a += np.array([0.20, 0.09, 0.01]) * (np.exp(-((y - 0.455) / 0.05) ** 2) * np.exp(-((x - 0.45) / 0.45) ** 2))[..., None]
    a *= (1 - 0.28 * np.clip(noise(w, h, 2, 26, "band", 4) * 3, 0, 1) * (y < 0.44))[..., None]
    dep = np.clip((y - 0.48) / 0.52, 0, 1)
    low = ramp([(0, "#4e4242"), (0.05, "#6a5650"), (0.30, "#937a70"), (0.65, "#a58e84"), (1, "#8a7870")], dep)
    foam = np.clip((noise(w, h, 3, 30, "gischt", 4) + 0.05) * 5, 0, 1) * np.clip(1 - dep * 1.7, 0, 1)
    dark = np.clip((noise(w, h, 2, 22, "welle", 4) - 0.03) * 6, 0, 1) * np.clip(1.1 - dep * 1.4, 0, 1)
    low = low * (1 - 0.55 * dark[..., None]) + foam[..., None] * np.array([0.22, 0.16, 0.10])
    low += np.array([0.32, 0.18, 0.05]) * (np.exp(-((x - 0.45) / 0.22) ** 2) * np.clip(1 - dep, 0, 1) * 0.6)[..., None]
    a = np.where((y > 0.48)[..., None], low, a)
    return image(np.clip(a, 0, 1)).filter(ImageFilter.SMOOTH)


def kerzen(w=190, h=270):
    """Dunkles Bild: Kerzen mit Flammen auf hellem Tropfstein."""
    y, x = np.mgrid[0:h, 0:w].astype(float)
    a = np.ones((h, w, 3)) * np.array(srgb("#1c2023")) * (1 + 0.5 * noise(w, h, 5, 6, "grund", 4))[..., None]
    st = 150 + 18 * noise(w, 2, 7, 2, "stein", 4)[0] + ((np.arange(w) - w / 2) / 62.0) ** 4 * 26
    m = (y > st) & (y < h - 30 - np.abs(x - w / 2) * 0.35)
    a = np.where(m[..., None], np.array(srgb("#b9ae9a")) * (0.62 + 1.1 * noise(w, h, 14, 9, "sinter", 4) + 0.25)[..., None], a)
    for k in range(7):
        cx, top = 42 + k * 17.5, [96, 74, 60, 50, 62, 78, 98][k]
        m = (np.abs(x - cx) < 5.5) & (y > top) & (y < 166)
        a = np.where(m[..., None], np.array(srgb("#cbb692")) * (1.08 - 0.05 * np.abs(x - cx))[..., None], a)
        d = np.hypot((x - cx) / 4.2, (y - top + 14) / 13)
        a += np.array([1.0, 0.55, 0.14]) * np.clip(1.25 - d, 0, 1)[..., None] + np.array([0.30, 0.13, 0.03]) * np.exp(-np.hypot(x - cx, y - top + 14) / 15)[..., None]
    return image(a)


def pixeltafel(k, n=9, px=12):
    """Zufälliges Muster aus dunklen Feldern auf heller Kachel (nichts Lesbares)."""
    r = seed("tafel%d" % k)
    im = Image.new("RGB", (n * px + 28, n * px + 28), "#e6e2d6")
    d = ImageDraw.Draw(im)
    g = r.random((n, n)) < 0.52
    g[:3, 4] = g[4, :2] = False
    for i in range(n):
        for j in range(n):
            if g[i, j]:
                d.rectangle((14 + j * px, 14 + i * px, 13 + (j + 1) * px, 13 + (i + 1) * px), fill="#33343a")
    return im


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
    s.put("k_kerzen", kerzen())
    for k in range(6):
        im = Image.new("RGB", (92, 76), "#f1eee6")
        im.paste(landscape(k), (4, 4))
        s.put("k_karte%d" % k, im)
    # weitere Stücke am Kühlschrank: getönte Landschaften mit Rand
    for name, k, dark, light, rand in (("k_mag_grau", 1, "#2b2b2c", "#cfcac0", "#d8d4ca"), ("k_mag_pink", 4, "#8a2348", "#f0a0b8", "#d86a90"), ("k_mag_blau", 3, "#141a3a", "#4a4f86", "#161b38"),
                                       ("k_mag_braun", 2, "#4a3a2c", "#d8c4a0", "#e4dccb"), ("k_mag_gelb", 0, "#5a4a28", "#d9be78", "#b89a58"), ("k_mag_gruen", 5, "#39423a", "#a3ab98", "#b6baa8")):
        g = np.asarray(landscape(k).convert("L"), float)[..., None] / 255
        im = Image.new("RGB", (92, 72), rand)
        im.paste(image(np.array(srgb(dark)) * (1 - g) + np.array(srgb(light)) * g), (4, 4))
        s.put(name, im)
    # großer Beutel: grün, darauf blasse Blätter
    im, d = s.cell("k_beutel", 420, 200, "#2f7a3e")
    r = seed("beutel")
    d.rectangle((0, 26, 420, 150), fill="#a9b58c")
    for _ in range(170):
        x, y, a, q = r.uniform(0, 420), r.uniform(30, 146), r.uniform(0, 6.28), r.uniform(9, 17)
        u, v = np.array([math.cos(a), math.sin(a)]) * q, np.array([-math.sin(a), math.cos(a)]) * q * 0.38
        d.polygon([tuple(np.array([x, y]) + t) for t in (-u, v, u, -v)], fill=["#c3c9a6", "#8b9c70", "#d3d4b8", "#7a9162"][int(r.integers(4))])
    for x in range(0, 420, 105):
        d.rectangle((x - 5, 0, x + 5, 200), fill="#2f7a3e")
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
    for k in range(2):
        s.put("k_tafel%d" % k, pixeltafel(k))
    # Tüten
    for k, (c, c2, t, u, f) in enumerate((("#e8892c", "#5a2f7a", "", "", ""), ("#3c2150", "#e8892c", "", "", ""), ("#e2702a", "#4a2768", "", "", ""), ("#d9622a", "#f2b25a", "", "", ""), ("#4a2a62", "#e8892c", "", "", ""))):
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
    s.put("k_tuch", stripes(150, 260, "#e6d8bc", [(0.05, 0.17, "#d9946f"), (0.22, 0.25, "#8fa59c"), (0.30, 0.42, "#8fa59c"), (0.47, 0.50, "#d9946f"), (0.55, 0.68, "#d98a72"), (0.73, 0.76, "#8fa59c"), (0.82, 0.94, "#8fa59c")], "tuch", False))
    # Mikrowelle, Fritteuse
    im, d = s.cell("k_mikro", 76, 190, "#dcd6c6")
    d.rectangle((14, 6, 50, 32), fill="#3f7a4c")
    for i in range(6):
        for j in range(3):
            d.rounded_rectangle((12 + j * 19, 50 + i * 17, 26 + j * 19, 61 + i * 17), 3, fill="#cbc4b2", outline="#aaa392")
    d.rounded_rectangle((12, 160, 64, 178), 3, fill="#cbc4b2", outline="#aaa392")
    im, d = s.cell("k_scheibe", 200, 130, "#17181a")
    for yy in range(6, 130, 6):
        for xx in range(6 + (yy // 6 % 2) * 3, 200, 6):
            d.point((xx, yy), fill="#3a3c40")
    d.rounded_rectangle((3, 3, 196, 126), 6, outline="#0d0d0e", width=4)
    im, d = s.cell("k_fritt", 160, 50, "#141416")
    d.rounded_rectangle((52, 12, 108, 38), 4, fill="#1f2023")
    for x in (18, 36, 124, 142):
        d.ellipse((x - 6, 19, x + 6, 31), outline="#4c4d50", width=2)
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
    im, d = s.cell("k_eier", 170, 60, "#c9cba2")
    d.rectangle((112, 0, 170, 60), fill="#b9483c")
    d.rectangle((104, 0, 111, 60), fill="#5f8a4c")
    fit_text(d, (10, 14, 98, 40), "", "", "#6f7a50")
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
    """Einbauherd: helle Blende mit sechs Knebeln, beiger Griff, Tür mit dunklem Sichtfenster in der oberen Hälfte. x = 0 Mitte."""
    p = S("wk_herd", wear=0.2, split=0.15, ao=0.10)
    creme, holz = "#e6ded0", "#cbb08a"
    p.box("blech", (0, 0.476, -0.02), (0.592, 0.77, 0.53), "#55565a", n=0)
    p.box("matt", (0, 0.047, 0.190), (0.600, 0.086, 0.016), "#2b2b2c", bevel=0.001)
    p.box("emaille", (0, 0.796, 0.257), (0.594, 0.120, 0.024), creme, bevel=0.004, n=2)
    for i in range(6):
        x = -0.225 + i * 0.090
        pic(p, "k_skala", (x, 0.800, 0.2694), (0.058, 0.058))
        old = turned(p, rot(0, 0, [0, -40, 0, 25, 0, 0][i]), (x, 0.800, 0.2692))
        p.lathe("plastik", [(0.0185, 0), (0.0185, 0.004), (0.0150, 0.006), (0.0140, 0.022), (0.0125, 0.024), (0, 0.024)], "#dccdb0", seg=20, axis="z")
        p.box("plastik", (0, 0, 0.0245), (0.007, 0.0285, 0.009), "#e4d8be", bevel=0.002)
        back(p, old)
    # Tür: weiß lackiert, Fenster oben, Griffleiste über die ganze Breite
    p.box("emaille", (0, 0.4705, 0.250), (0.594, 0.523, 0.020), "#e4e1da", bevel=0.004, n=2)
    p.box("keramik", (0, 0.530, 0.2595), (0.484, 0.236, 0.006), "#121214", bevel=0.002, n=2)
    pic(p, "k_ofen", (0, 0.530, 0.2628), (0.462, 0.216), mat="keramik")
    for s in (-1, 1):
        p.box("plastik", (s * 0.255, 0.695, 0.275), (0.030, 0.028, 0.034), holz, bevel=0.005, n=2)
    p.box("plastik", (0, 0.695, 0.299), (0.550, 0.030, 0.018), holz, bevel=0.007, n=2)
    p.box("emaille", (0, 0.150, 0.250), (0.594, 0.110, 0.020), "#e4e1da", bevel=0.003)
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
    """Flache Haube zwischen Mikrowelle und Hängeschrank: weiße Blende bündig mit dem Schrank, unten zurückgesetzt der Dunstschirm mit zwei
    Filtern, rechts eine Passblende bis zum Schrank. Obenauf das Brett mit heller Holzkante. Ursprung hinten unten, x = 0 Mitte der Haube."""
    p = S("wk_haube", ground=False, wear=0.12, split=0.2, ao=0.10)
    w, f = "#e4e1d9", 0.334
    p.box("lack", (0, 0.092, f / 2), (0.598, 0.116, f), w, bevel=0.003, n=2)
    p.box("lack", (0.413, 0.092, f / 2), (0.223, 0.116, f - 0.004), w, bevel=0.002)
    for s in (-1, 1):
        p.box("lack", (s * 0.278, 0.018, 0.175), (0.030, 0.036, 0.330), w, bevel=0.005, n=2)
        p.box("alu", (s * 0.132, 0.0255, 0.165), (0.256, 0.016, 0.290), "#a9adb0", bevel=0.002)
        for k in range(9):
            p.box("eisen", (s * 0.132, 0.0172, 0.045 + k * 0.030), (0.234, 0.0012, 0.017), "#7d8083", n=0)
    p.box("keramik", (0, 0.020, f - 0.006), (0.526, 0.030, 0.006), "#d9d3bf", bevel=0.002)
    for x in (-0.075, -0.045, 0.030, 0.055, 0.080):       # Taster in der Blende
        p.box("plastik", (x, 0.094, f + 0.0005), (0.018, 0.006, 0.003), "#c9c5ba", bevel=0.001)
    p.box("lack", (0.1125, 0.1595, 0.1625), (0.820, 0.019, 0.325), w, bevel=0.001)
    p.box("eiche", (0.1125, 0.1595, 0.3290), (0.820, 0.019, 0.010), "#c8a87c", bevel=0.001)
    return p


def haubenlicht(on):
    p = S("wk_haubenlicht_" + ("an" if on else "aus"), ground=False, ao=0.0 if on else 0.03)
    p.lathe("plastik", [(0.034, 0.004), (0.034, 0.014), (0, 0.014)], "#d9d6cc", seg=20)
    p.glow = 3.0 if on else 0.0
    p.lathe("licht" if on else "keramik", [(0, -0.030), (0.016, -0.026), (0.026, -0.014), (0.030, 0.003), (0.034, 0.0045)], "#fff0cc" if on else "#e2ddcf", seg=20, crease=80)
    p.glow = 0.0
    return p


def mikrowelle():
    """Cremeweiße Mikrowelle mit dunklem Türfenster und Tastenfeld rechts, auf weißem Brett. Ursprung an der Wand, Oberkante Brett y = 0,0125."""
    p = S("wk_mikrowelle", ground=False, wear=0.12, split=0.15, ao=0.08)
    c = "#ddd8ca"
    p.box("lack", (0, -0.0025, 0.170), (0.404, 0.030, 0.340), "#e4e1d9", bevel=0.002)
    y0, w, h, d = 0.024, 0.390, 0.268, 0.330
    p.box("matt", (0, 0.0165, 0.165), (0.380, 0.013, 0.310), "#18181a", bevel=0.002)
    p.box("blech", (0, y0 + h / 2, d / 2 - 0.010), (w, h, d - 0.024), c, bevel=0.005, n=2)
    zf = d - 0.026
    p.box("plastik", (-0.046, y0 + h / 2, zf), (0.294, h - 0.004, 0.026), c, bevel=0.005, n=2)
    p.box("plastik", (0.1475, y0 + h / 2, zf), (0.091, h - 0.004, 0.026), c, bevel=0.005, n=2)
    p.box("keramik", (-0.054, y0 + h / 2 + 0.004, zf + 0.0122), (0.246, 0.206, 0.003), "#141416", bevel=0.001)
    pic(p, "k_scheibe", (-0.054, y0 + h / 2 + 0.004, zf + 0.0142), (0.236, 0.196), mat="keramik")
    pic(p, "k_mikro", (0.1475, y0 + h / 2 + 0.004, zf + 0.0135), (0.074, 0.212))
    for k in range(7):
        for s in (-1, 1):
            p.box("matt", (s * (w / 2 + 0.0002), y0 + 0.19 - k * 0.012, 0.10), (0.001, 0.005, 0.09), "#55534e", n=0)
    return p


def zweige():
    """Obenauf: flacher brauner Korb und ein Topf, aus dem lange dünne Zweige mit einzelnen Blättern ragen."""
    p = S("wk_zweige", wear=0.0, ao=0.02)
    skin(p, "geflecht", [ringbox(w, d, y, 0.02, 3, (-0.03, 0.02)) for w, d, y in ((0.02, 0.02, 0.001), (0.30, 0.20, 0.0), (0.32, 0.22, 0.012), (0.33, 0.23, 0.040))], "#8a6238", close=True, flip=True, size=0.1)
    skin(p, "geflecht", [ringbox(w, d, y, 0.02, 3, (-0.03, 0.02)) for w, d, y in ((0.33, 0.23, 0.040), (0.315, 0.215, 0.042), (0.30, 0.20, 0.010), (0.02, 0.02, 0.008))], "#7a5430", close=True, flip=True, size=0.1)
    pot(p, 0.045, 0.080, "#cfc8b8", at=(-0.10, 0.008, 0.0))
    r = seed("zweig")
    for i, (dx, h) in enumerate(((0.26, 0.40), (0.17, 0.33), (0.05, 0.30))):
        q = smooth([(-0.10, 0.075, 0), (-0.09 + dx * 0.15, 0.075 + h * 0.45, 0.01 * i), (-0.08 + dx * 0.5, 0.075 + h * 0.8, 0.03 * i), (-0.08 + dx, 0.075 + h, 0.04 * i)], 5)
        p.tube("matt", q, [0.0030 - 0.0018 * k / (len(q) - 1) for k in range(len(q))], "#6b5a36", sides=5)
        for k in range(4, len(q), 1):
            sg = 1 if k % 2 else -1
            t = np.array([0.055, 0.018 * sg + 0.012, 0.030 * sg + r.uniform(-0.01, 0.01)])
            blade(p, q[k], np.array(q[k]) + t, 0.024, ["#4a6b34", "#5f7f3f"][k % 2], 0.008, rows=4, wide=0.45)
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
    skin(p, "plastik", [oval(0.268 * k, 0.290 * k, y + 0.0012, 3.6, 40) for k, y in ring[7:]], "#8f9296", close=True, flip=True)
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
    p.box("plastik", (0, 0.118, 0.168), (0.030, 0.128, 0.040), "#18181a", bevel=0.008, n=2)
    p.box("messing", (0, 0.118, 0.1885), (0.026, 0.118, 0.004), "#a5774c", bevel=0.0015)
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
    """Dreifache Steckdose auf den Fliesen mit Steckern, den Kabeln von Wasserkocher und Fritteuse und einem weißen Ladekabel. Maße der Zeile."""
    p = S("wk_steckdosen", ground=False, wear=0.08, ao=0.04)
    x0, y0, z0 = -0.270, 1.045, WAND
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
    k([(x0 - 0.071, y, z), (x0 - 0.078, 0.96, z0 + 0.030), (x0 - 0.110, yt, z0 + 0.016), (x0 - 0.30, yt, z0 + 0.012), (-0.86, yt, z0 + 0.012), (-1.04, yt, z0 + 0.014), (-1.225, yt, z0 + 0.030), (-1.245, yt, z0 + 0.10), (-1.215, yt + 0.004, -0.135)], "#232325")
    k([(x0, y, z), (x0 - 0.004, 0.960, z0 + 0.040), (x0 - 0.06, yt + 0.007, z0 + 0.045), (x0 - 0.20, yt + 0.008, z0 + 0.040), (-0.600, yt + 0.030, -0.228)], "#232325")
    k([(x0 + 0.071, y, z), (x0 + 0.076, 0.95, z0 + 0.050), (x0 + 0.060, yt, z0 + 0.120), (x0 + 0.010, yt, z0 + 0.170), (x0 + 0.050, yt, z0 + 0.220), (x0 + 0.110, yt, z0 + 0.180), (x0 + 0.090, yt, z0 + 0.130)], "#e8e5dd")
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
        p.lathe("keramik", [(0.0188, -0.0045), (0.0192, h), (0.0190, h + 0.0004)], c, seg=12, center=(x, 0, 0.031))
        p.lathe("keramik", [(0.0190, h + 0.0004), (0.0188, 0.060), (0.0165, 0.064)], "#c9cfcd", seg=12, center=(x, 0, 0.031))
        p.lathe("lack", [(0.0165, 0.0635), (0.0182, 0.0635), (0.0182, 0.0755), (0, 0.076)], "#1f1f21", seg=12, center=(x, 0, 0.031))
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
    cloth(p, g[::2, ::2], 0.007, mat="stoff_fein", color=col[::2, ::2], size=0.12)
    p.tube("stoff_fein", smooth([(-0.005, -0.036, 0.014), (-0.008, -0.018, 0.024), (0.000, -0.0045, 0.029), (0.008, -0.018, 0.024), (0.005, -0.036, 0.014)], 3), 0.0024, "#232326", sides=6)
    return p


def geschirrtuch():
    """Gestreiftes Geschirrtuch, mit der Schlaufe am Haken. Ursprung an der Wand auf Hakenhöhe."""
    p = S("wk_geschirrtuch", ground=False, wear=0.05, ao=0.05)
    wandhaken(p)
    # Geschirrtuch
    g = hang(0.52, 0.030, 0.205, 5.0, 0.013, n=20, m=30, droop=0.07, name="geschirr")
    g = g + np.array([0.0, -0.018, 0.012])
    cloth(p, g, 0.0022, mat="stoff", cell="k_tuch")
    p.tube("stoff_fein", smooth([(-0.006, -0.022, 0.026), (-0.006, -0.010, 0.029), (0.000, -0.0045, 0.030), (0.006, -0.010, 0.029), (0.006, -0.022, 0.026)], 3), 0.0022, "#c9604f", sides=6)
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


def buerostuhl():
    """Bürostuhl mit hoher Lederlehne, Kopfstütze und Armlehnen; man schaut nach +z."""
    p = S("wk_buerostuhl", wear=0.02, ao=0.18)
    b = "#222225"
    for i in range(5):                                  # Fußkreuz und Doppelrollen
        old = turned(p, rot(72 * i))
        p.tube("plastik", smooth([(0, 0.105, 0.020), (0, 0.100, 0.10), (0, 0.082, 0.20), (0, 0.070, 0.285)], 2), [0.026, 0.025, 0.023, 0.021, 0.019, 0.017, 0.015], b, sides=8, flat=0.75)
        p.rod("chrom", (0, 0.045, 0.283), (0, 0.075, 0.283), 0.0055, "#8a8d90", sides=8)
        p.box("plastik", (0, 0.046, 0.283), (0.016, 0.026, 0.040), "#18181a", bevel=0.005)
        for s in (-1, 1):
            p.lathe("gummi", [(0, 0.008), (0.022, 0.008), (0.026, 0.011), (0.026, 0.022), (0.022, 0.026), (0, 0.027)] if s > 0 else [(0, -0.027), (0.022, -0.026), (0.026, -0.022), (0.026, -0.011), (0.022, -0.008), (0, -0.008)], "#151517", seg=12, axis="x", center=(0, 0.026, 0.290))
        back(p, old)
    p.lathe("plastik", [(0.045, 0.085), (0.048, 0.092), (0.042, 0.128), (0.030, 0.134)], b, seg=20)
    p.lathe("plastik", [(0.029, 0.130), (0.029, 0.255), (0.026, 0.260), (0.014, 0.260)], "#2c2c30", seg=16)
    p.lathe("chrom", [(0.0135, 0.255), (0.0135, 0.395)], "#b0b4b8", seg=14)
    p.box("eisen", (0, 0.402, -0.010), (0.150, 0.040, 0.210), "#1b1b1d", bevel=0.008, n=2)
    p.tube("eisen", bend([(0.05, 0.398, 0.02), (0.19, 0.394, 0.03), (0.215, 0.388, 0.03)], 0.02), 0.0045, "#1b1b1d", sides=6)
    p.box("plastik", (0.225, 0.388, 0.03), (0.045, 0.012, 0.022), "#1b1b1d", bevel=0.004)
    # Sitz: Schale und Lederpolster, vorn abfallend, in der Mitte leichte Falten
    p.box("plastik", (0, 0.432, 0.0), (0.400, 0.022, 0.400), "#1b1b1d", bevel=0.010, n=2)
    rows = [(0.0, -0.034), (0.86, -0.034), (0.955, -0.026), (0.99, -0.010), (1.0, 0.004), (0.985, 0.020), (0.94, 0.031), (0.86, 0.037), (0.72, 0.037), (0.55, 0.034), (0.38, 0.031), (0.2, 0.030), (0.0, 0.029)]
    g = np.array([oval(0.500 * k, 0.480 * k, 0.470 + y, 3.4, 32) for k, y in rows])
    g[..., 1] -= 0.034 * np.clip((g[..., 2] - 0.10) / 0.135, 0, 1) ** 2
    soft = np.clip(1.2 - np.hypot(g[..., 0], g[..., 2]) / 0.2, 0, 1) * (np.arange(len(rows)) > 5)[:, None]
    g[..., 1] += soft * 0.0035 * (np.sin(g[..., 2] * 70 + np.sin(g[..., 0] * 22) * 1.6) + 0.6 * np.sin(g[..., 0] * 48 + g[..., 2] * 30))
    skin(p, "leder", g, "#1e1e21", close=True, flip=True)
    ring = [(x * 0.997, y, z * 0.997) for x, y, z in g[5]]
    p.tube("leder", ring + ring[:1], 0.0030, "#151517", sides=5, cap=False)

    # Lehne: hohes Lederpolster, unten schmaler, oben runde Ecken, seitlich nach vorn gezogen; Querfalte auf Lendenhöhe
    def spine(y):
        t = (y - 0.560) / 0.62
        return -0.228 - 0.050 * t + 0.020 * math.sin(math.pi * min(t * 1.5, 1.0)) - 0.050 * t * t
    g, m = [], 32
    for t in (0.0, 0.0, 0.012, 0.035, 0.08, 0.15, 0.225, 0.25, 0.275, 0.36, 0.50, 0.65, 0.80, 0.90, 0.955, 0.985, 1.0, 1.0):
        end = min(t, 1 - t)
        r0 = 0.055 if t > 0.5 else 0.035
        inset = r0 - math.sqrt(max(r0 ** 2 - (r0 - min(end * 0.62, r0)) ** 2, 0))
        w = 2 * (0.196 + 0.034 * math.sin(math.pi * min(t * 0.75 + 0.02, 0.5)) - inset)
        d = 0.066 * (0.35 + 0.65 * min(1, end / 0.05) ** 0.5) - (0.010 if abs(t - 0.25) < 0.001 else 0)
        y = 0.560 + 0.62 * t
        q = np.array(oval(w, d, y, 3.0, m, (0, spine(y))))
        q[:, 2] += 0.75 * q[:, 0] ** 2
        g.append(q)
    g[0] = np.repeat(g[0].mean(axis=0)[None], m, 0)
    g[-1] = np.repeat(g[-1].mean(axis=0)[None], m, 0)
    skin(p, "leder", g, "#1e1e21", close=True, flip=True)
    for s in (-1, 1):                                     # Ziernähte seitlich
        p.tube("leder", smooth([(s * 0.150, 0.60, spine(0.60) + 0.048), (s * 0.160, 0.80, spine(0.80) + 0.051), (s * 0.160, 1.00, spine(1.00) + 0.051), (s * 0.150, 1.13, spine(1.13) + 0.047)], 3), 0.0022, "#141416", sides=5)
    p.tube("plastik", smooth([(0, 0.402, -0.10), (0, 0.400, -0.215), (0, 0.455, -0.285), (0, 0.60, -0.290), (0, 0.78, -0.296), (0, 0.95, -0.322)], 4), [0.024] * 8 + [0.022] * 13, b, sides=10, flat=0.7)
    # Kopfstütze: breites, vorgewölbtes Kissen auf zwei kurzen Bügeln
    top = spine(1.18)
    for s in (-1, 1):
        p.tube("plastik", [(s * 0.050, 1.150, top - 0.004), (s * 0.050, 1.245, top + 0.006)], 0.007, "#151517", sides=8)
    h = np.array([oval(0.300 * k, 0.105 * k, y * 0.056, 2.8, 32) for k, y in ((0, -0.5), (0.8, -0.5), (0.95, -0.36), (1, 0), (0.95, 0.36), (0.8, 0.5), (0.4, 0.54), (0, 0.55))])
    h[..., 1] += 1.1 * h[..., 0] ** 2
    old = turned(p, rot(0, 76), (0, 1.256, top + 0.008))
    skin(p, "leder", h, "#1e1e21", close=True, flip=True)
    back(p, old)
    # Armlehnen
    for s in (-1, 1):
        p.tube("plastik", smooth([(s * 0.150, 0.420, -0.020), (s * 0.245, 0.425, -0.025), (s * 0.272, 0.470, -0.022), (s * 0.270, 0.560, -0.005), (s * 0.268, 0.672, 0.0)], 3), [0.016] * 7 + [0.018] * 6, b, sides=10, flat=0.7)
        cushion(p, "gummi", (s * 0.266, 0.684, 0.020), (0.074, 0.030, 0.250), "#141416", dome=0.003, n=24, e=3.0)
    p.solid((0, 0.475, 0), (0.46, 0.95, 0.46))
    return p


# --------------------------------------------------------------------------------------------------- Fenster, Bild, Kühlschrank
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


def eckkram():
    """Hinten links in der Ecke: weiße und blaue Flasche, brauner Karton, rot-weiße Schale, weißer Korb mit kleinen Flaschen. Maße der Zeile, y = 0 auf der Platte."""
    p = S("wk_eckkram", wear=0.05, ao=0.06)
    bottle(p, (-1.205, 0, -0.235), [(0.034, 0), (0.037, 0.004), (0.037, 0.130), (0.030, 0.155), (0.015, 0.172), (0.0145, 0.186)], "#e9e8e4", "k_etikett4", 0.030, 0.115, (0.017, 0.020, "#e4e2da"), seg=18, mat="plastik")
    bottle(p, (-1.110, 0, -0.245), [(0.030, 0), (0.033, 0.004), (0.033, 0.115), (0.027, 0.140), (0.013, 0.158), (0.0125, 0.172)], "#4a9ed0", "k_etikett3", 0.028, 0.100, (0.015, 0.018, "#e4e2da"), seg=18, mat="plastik")
    p.place((-1.065, 0.0, -0.070), rot(-18))
    p.box("karton", (0, 0.048, 0), (0.088, 0.096, 0.088), "#b98a5a", bevel=0.0015)
    p.box("karton", (0, 0.0965, 0), (0.088, 0.0012, 0.020), "#a87a4c", n=0)
    p.place((-0.957, 0, 0.055))
    p.lathe("keramik", [(0, 0), (0.030, 0), (0.034, 0.005), (0.055, 0.036), (0.058, 0.044)], "#c0443a", seg=24, crease=50)
    p.lathe("keramik", [(0.058, 0.044), (0.056, 0.0455), (0.052, 0.036), (0.028, 0.006), (0, 0.005)], "#ece8de", seg=24, crease=50)
    p.blob("essen", (0, 0.022, 0), (0.040, 0.012, 0.040), "#a85a3a", rough=0.15, seg=14, rings=7)
    # weißer Korb, offen, mit Soja und Öl
    p.place((-0.968, 0, -0.165), rot(4))
    skin(p, "plastik", [ringbox(w, d, y, 0.018, 3) for w, d, y in ((0.02, 0.02, 0.0005), (0.130, 0.190, 0.0), (0.134, 0.194, 0.004), (0.146, 0.206, 0.075), (0.152, 0.212, 0.078))], "#e6e3da", close=True, flip=True)
    skin(p, "plastik", [ringbox(w, d, y, 0.018, 3) for w, d, y in ((0.152, 0.212, 0.078), (0.148, 0.208, 0.080), (0.141, 0.201, 0.075), (0.128, 0.188, 0.005), (0.02, 0.02, 0.0045))], "#dedbd1", close=True, flip=True)
    for x, z, h, c, k in ((-0.032, -0.055, 0.120, "#2a1a14", 6), (0.034, -0.050, 0.105, "#4f7a3a", 0), (-0.030, 0.020, 0.095, "#d8d2c0", 1), (0.036, 0.022, 0.110, "#2a1a14", 2)):
        bottle(p, (x, 0.0045, z), [(0.022, 0), (0.0235, 0.003), (0.0235, h * 0.6), (0.018, h * 0.74), (0.0095, h * 0.84), (0.009, h)], c, "k_etikett%d" % k, h * 0.14, h * 0.52, (0.011, 0.013, ["#b8402c", "#e4e2da"][k % 2]), seg=14)
    p.place()
    return p


def lappen_weiss():
    """Weißes Tuch, hinter dem Wasserkocher an die Wand gelehnt."""
    p = S("wk_lappen_weiss", wear=0.0, ao=0.05)
    g = [[(u * 0.075, 0.003 + v * 0.150 - 0.02 * abs(u) * v, -0.040 * v + 0.010 * math.sin(5 * u + 2 * v) * (1 - v * 0.5) + 0.006 * math.sin(9 * v)) for u in np.linspace(-1, 1, 13)] for v in np.linspace(1, 0, 10)]
    cloth(p, g, 0.006, mat="stoff", color="#e6e2d8", size=0.15)
    return p


def dose_gruen():
    """Schlanke hohe Getränkedose, leuchtend grün, oben ein dunkler Ring."""
    p = S("wk_dose_gruen", wear=0.05, ao=0.04)
    p.lathe("chrom", [(0, 0.003), (0.024, 0.003), (0.0262, 0), (0.0315, 0.009)], "#c4c8cb", seg=22)
    p.lathe("lack", [(0.0315, 0.009), (0.0330, 0.014), (0.0330, 0.128)], "#6fae3c", seg=22)
    p.lathe("lack", [(0.0331, 0.098), (0.0331, 0.122)], "#2c3a56", seg=22)
    p.lathe("chrom", [(0.0330, 0.128), (0.0322, 0.146), (0.0270, 0.156), (0.0278, 0.1595), (0.0262, 0.160), (0.0250, 0.156), (0, 0.156)], "#c4c8cb", seg=22)
    p.box("chrom", (0, 0.1572, 0.006), (0.013, 0.0016, 0.022), "#b4b8bb", bevel=0.0007)
    return p


def packung_hoch():
    """Hohe violettblaue Packung mit heller Fläche, oben offen, darauf eine kleine braune Schachtel."""
    p = S("wk_packung_hoch", wear=0.0, ao=0.05)
    p.box("papier", (0, 0.112, 0), (0.118, 0.224, 0.062), "#5a5c96", bevel=0.0015)
    p.box("papier", (0.022, 0.118, 0), (0.0600, 0.150, 0.0626), "#a9b4d0", n=0)
    p.box("papier", (-0.032, 0.150, 0), (0.030, 0.060, 0.0628), "#8a4a86", n=0)
    p.box("karton", (-0.010, 0.2395, -0.002), (0.112, 0.030, 0.056), "#8a5a38", bevel=0.002, turn=rot(6))
    p.box("papier", (0.030, 0.2395, 0.0), (0.030, 0.0304, 0.060), "#9aa86a", n=0, turn=rot(6))
    return p


def becher():
    """Kugeliger Stahlbecher mit Henkel und daneben ein kleines Glas."""
    p = S("wk_becher", wear=0.15, ao=0.05)
    p.lathe("chrom", [(0, 0), (0.026, 0), (0.030, 0.003), (0.043, 0.022), (0.046, 0.036), (0.042, 0.054), (0.036, 0.064), (0.038, 0.070)], "#c4c2bc", seg=28, crease=50)
    p.lathe("stahl", [(0.038, 0.070), (0.0365, 0.0705), (0.0345, 0.064), (0.040, 0.052), (0.043, 0.036), (0.040, 0.022), (0.026, 0.005), (0, 0.004)], "#6a665e", seg=28, crease=50)
    p.tube("chrom", smooth([(0.038, 0.060, 0), (0.062, 0.062, 0), (0.068, 0.042, 0), (0.060, 0.024, 0), (0.042, 0.022, 0)], 3), 0.0032, "#c4c2bc", sides=8)
    p.alpha = 0.22
    p.place((-0.066, 0, 0.012))
    p.lathe("glas", [(0, 0), (0.021, 0), (0.0225, 0.003), (0.0265, 0.058), (0.0268, 0.060), (0.0258, 0.060), (0.0215, 0.008), (0, 0.007)], "#e4eef0", seg=20, crease=50)
    p.place()
    return p


def topfstapel():
    """Schwarze Pfanne, darin eine kleinere tiefe Pfanne; Stiele nach rechts hinten."""
    p = S("wk_topfstapel", wear=0.2, ao=0.06)
    for r, h, y, a in ((0.135, 0.050, 0.0, -20), (0.108, 0.062, 0.0065, 24)):
        p.place((0, y, 0), rot(a))
        p.lathe("blech", [(0, 0), (r * 0.76, 0), (r * 0.80, 0.002), (r * 0.985, h * 0.9), (r, h)], "#242426", seg=32, crease=60)
        p.lathe("plastik_alt", [(r, h), (r * 0.97, h - 0.001), (r * 0.78, 0.0055), (r * 0.74, 0.004), (0, 0.004)], "#1e1e20", seg=32, crease=60)
        p.box("alu", (r + 0.001, h * 0.76, 0), (0.014, 0.014, 0.030), "#9a9da0", bevel=0.003)
        p.tube("plastik", smooth([(r, h * 0.78, 0), (r + 0.04, h * 0.98, 0), (r + 0.105, h * 1.16, 0), (r + 0.165, h * 1.14, 0)], 3), [0.0075, 0.008, 0.0085, 0.009, 0.0095, 0.010, 0.0105, 0.0105, 0.0105, 0.0085], "#18181a", sides=10, flat=1.5)
    p.place()
    return p


def spuelkram():
    """Ecke hinter der Spüle: hohes Glas, schwarzer Becher mit Bürsten, gelb-schwarzer Schwamm. Steht auf dem Spülenrand."""
    p = S("wk_spuelkram", wear=0.05, ao=0.05)
    p.lathe("plastik", [(0, 0), (0.036, 0), (0.038, 0.004), (0.041, 0.085), (0.040, 0.087), (0.037, 0.085), (0.034, 0.006), (0, 0.006)], "#1d1d1f", seg=20, center=(0, 0, 0))
    for x, z, dx, dz, c, h in ((0.010, 0.0, 0.035, 0.010, "#1d1d1f", 0.200), (-0.012, 0.008, -0.030, 0.030, "#d9b32e", 0.175), (-0.004, -0.012, 0.005, -0.028, "#1d1d1f", 0.190)):
        p.tube("plastik", [(x, 0.008, z), (x + dx, h, z + dz)], [0.0042, 0.0058], c, sides=8)
    p.blob("strick", (0.047, 0.212, 0.010), (0.022, 0.018, 0.022), "#2a2a2c", rough=0.2, seg=12, rings=7)
    p.box("gummi", (-0.046, 0.180, 0.043), (0.050, 0.036, 0.010), "#2a2a2c", bevel=0.003, turn=rot(12, 10))
    p.place((0.085, 0.0, 0.025), rot(-20))
    p.box("essen", (0, 0.016, 0), (0.070, 0.032, 0.045), "#dcb52c", bevel=0.004, n=2)
    p.box("strick", (0, 0.036, 0), (0.069, 0.010, 0.044), "#242426", bevel=0.003)
    p.place()
    p.alpha = 0.22
    p.lathe("glas", [(0, 0), (0.029, 0), (0.031, 0.004), (0.034, 0.118), (0.0342, 0.120), (0.0330, 0.120), (0.0298, 0.010), (0, 0.009)], "#d4e4ea", seg=22, crease=50, center=(-0.086, 0, 0.020))
    return p


def spuelteller():
    """Zwei Teller im Becken, schräg an die Beckenwand gelehnt."""
    p = S("wk_spuelteller", ground=False, wear=0.05, ao=0.04)
    plate(p, 0.115, (0, 0, 0), "#ece8df", seg=32)
    plate(p, 0.105, (0.002, 0.0062, 0.002), "#ece8df", seg=32)
    return p


def tafel(k):
    p = S("wk_tafel%d" % k, ground=False, wear=0.05, ao=0.02)
    p.box("keramik", (0, 0, 0.003), (0.150, 0.150, 0.006), "#e6e2d6", bevel=0.0015, n=1)
    pic(p, "k_tafel%d" % k, (0, 0, 0.0063), (0.146, 0.146), mat="keramik")
    return p


def brettkram():
    """Auf dem Brett über der Haube von links: Glas mit Grünzeug, schwarze Figur mit Armen, gelber und rosa Ball, weiße und schwarze
    Schachtel, orange Flasche, großes blaues Buch mit heller Form."""
    p = S("wk_brettkram", wear=0.05, ao=0.08)
    p.lathe("keramik", [(0, 0), (0.034, 0), (0.038, 0.004), (0.043, 0.060), (0.034, 0.095), (0.036, 0.100), (0.033, 0.100), (0.030, 0.094), (0, 0.090)], "#8f9c86", seg=22, crease=50, center=(-0.345, 0, 0))
    r = seed("vase")
    for i in range(12):
        a = i * 2.4
        b = np.array([-0.345 + 0.012 * math.sin(a), 0.090, 0.012 * math.cos(a)])
        blade(p, b, b + (0.055 * math.sin(a), r.uniform(0.03, 0.08), 0.045 * math.cos(a)), 0.020, ["#4a6b3a", "#5a7a44"][i % 2], 0.01, rows=4)
    # Figur: gedrehter Stamm, Arme nach rechts mit rosa Spitzen
    x = -0.225
    p.lathe("plastik", [(0, 0), (0.036, 0), (0.038, 0.006), (0.024, 0.014), (0.013, 0.040), (0.017, 0.070), (0.012, 0.100), (0.020, 0.122), (0.021, 0.138), (0.012, 0.154), (0, 0.158)], "#1a1a1c", seg=18, crease=60, center=(x, 0, 0))
    for y, l, z in ((0.062, 0.070, 0.012), (0.088, 0.092, -0.008), (0.112, 0.060, 0.010)):
        p.tube("plastik", smooth([(x, y, 0), (x + l * 0.5, y + 0.002, z), (x + l, y + 0.010, z * 1.4)], 3), [0.0055, 0.005, 0.0045, 0.004, 0.0038, 0.0035, 0.0035], "#1a1a1c", sides=7)
        p.blob("plastik", (x + l + 0.003, y + 0.011, z * 1.4), (0.0075, 0.0065, 0.0065), "#c9507a", seg=10, rings=6)
    p.tube("plastik", smooth([(x, 0.095, 0), (x - 0.028, 0.104, 0.008), (x - 0.034, 0.130, 0.010)], 3), 0.0042, "#1a1a1c", sides=7)
    p.blob("plastik", (-0.128, 0.030, 0.030), (0.027, 0.030, 0.026), "#e0b84a", seg=18, rings=11)
    p.blob("plastik", (-0.128, 0.022, 0.054), (0.010, 0.006, 0.006), "#c9702a", seg=8, rings=5)
    p.blob("strick", (-0.045, 0.036, 0.020), (0.046, 0.036, 0.040), "#cc3f92", rough=0.10, seg=20, rings=12)
    p.box("papier", (0.052, 0.080, -0.010), (0.056, 0.160, 0.080), "#dedbd4", bevel=0.002, turn=rot(4))
    p.box("lack", (0.132, 0.074, 0.0), (0.062, 0.148, 0.075), "#202126", bevel=0.004, turn=rot(-5))
    bottle(p, (0.200, 0, 0.040), [(0.021, 0), (0.023, 0.003), (0.023, 0.050), (0.017, 0.066), (0.012, 0.078), (0.017, 0.092), (0.017, 0.108)], "#d9653a", None, cap=(0.0172, 0.012, "#e0a03a"), seg=16, mat="plastik")
    p.lathe("plastik", [(0.0236, 0.006), (0.0236, 0.034)], "#6a4a8a", seg=16, center=(0.200, 0, 0.040))
    p.place((0.300, 0, 0.0), rot(-6, 4))
    p.box("papier", (0, 0.105, 0), (0.140, 0.208, 0.030), "#2f58a6", bevel=0.002)
    from shapely.geometry import Point
    from shapely.ops import unary_union
    form = unary_union([Point(a, b).buffer(q, 8) for a, b, q in ((-0.012, 0.070, 0.028), (0.010, 0.100, 0.030), (-0.004, 0.135, 0.026), (0.020, 0.150, 0.016))])
    p.sheet("papier", form, 0.0155, "#d9d6c6")
    p.place()
    return p


def helm():
    """Schwarze, glatte Schale mit gelbem Streifen, liegt auf dem Hängeschrank."""
    p = S("wk_helm", wear=0.15, ao=0.06)
    n, m = 14, 32
    g, col = np.zeros((n, m, 3)), np.zeros((n, m, 3))
    for i in range(n):
        v = i / (n - 1)
        rr, y = math.sin(v * math.pi * 0.5 + 0.0) if i else 0.0, math.cos(v * math.pi * 0.5) ** 0.8 if i < n - 1 else 0.0
        for j in range(m):
            a = 2 * math.pi * j / m
            g[i, j] = (0.165 * rr * math.sin(a), 0.004 + 0.140 * y, 0.105 * rr * math.cos(a))
            col[i, j] = srgb("#d9b92c" if abs(g[i, j][0]) < 0.022 else "#1b1b20")
    col = np.concatenate([col, col[:, :1]], axis=1)
    skin(p, "lack", g[::-1], col[::-1], close=True, flip=True)
    p.tube("gummi", [(0.166 * math.sin(a), 0.004, 0.106 * math.cos(a)) for a in np.linspace(0, 2 * math.pi, 33)], 0.004, "#151517", sides=6, cap=False)
    return p


# --------------------------------------------------------------------------------------------------- Stuhl, Dinge auf dem Tisch
def bistrostuhl():
    """Schwarzer Bistrostuhl: breite gebogene Kopfleiste über zwei Holmen, gekreuzte Streben, Sitz rund-eckig mit hellem Polster."""
    p = S("wk_bistrostuhl", wear=0.02, ao=0.15)
    c = "#1e1d1f"
    rows = [(0, 0.0), (0.94, 0.0), (0.985, 0.005), (1, 0.014), (1, 0.026), (0.985, 0.034), (0.93, 0.037), (0.90, 0.035)]
    skin(p, "lackholz", [oval(0.420 * k, 0.410 * k, 0.420 + y, 2.9, 40, (0, 0.0), 2.5) for k, y in rows], c, close=True, flip=True)
    rows = [(0.905, 0.034), (0.90, 0.042), (0.86, 0.049), (0.70, 0.053), (0.35, 0.050), (0, 0.049)]
    skin(p, "stoff_fein", [oval(0.420 * k, 0.410 * k, 0.420 + y, 2.9, 40, (0, 0.0), 2.5) for k, y in rows], "#b5977c", close=True, flip=True)
    leg = lambda pts, r: p.tube("lackholz", smooth(pts, 4), r, c, sides=10)
    for s in (-1, 1):
        leg([(s * 0.158, 0.428, 0.148), (s * 0.168, 0.30, 0.160), (s * 0.182, 0.14, 0.180), (s * 0.196, 0.0, 0.200)], [0.0165] * 5 + [0.0155] * 4 + [0.0140] * 4)
        leg([(s * 0.196, 0.0, -0.235), (s * 0.184, 0.20, -0.186), (s * 0.176, 0.42, -0.156), (s * 0.182, 0.60, -0.188), (s * 0.190, 0.74, -0.226), (s * 0.194, 0.862, -0.254)], 0.0150)
        zz = 0.007 * s
        leg([(s * 0.172, 0.462, -0.166), (s * 0.110, 0.575, -0.190 + zz), (0, 0.690, -0.222 + zz), (-s * 0.110, 0.795, -0.248 + zz), (-s * 0.178, 0.852, -0.256)], 0.0088)
    # Kopfleiste: breites, flaches Holz im Bogen, steht über die Holme hinaus
    path = smooth([(-0.226, 0.862, -0.226), (-0.180, 0.874, -0.262), (-0.095, 0.884, -0.292), (0, 0.888, -0.302), (0.095, 0.884, -0.292), (0.180, 0.874, -0.262), (0.226, 0.862, -0.226)], 3)
    g = []
    for i, q in enumerate(path):
        a, b = np.array(path[max(i - 1, 0)]), np.array(path[min(i + 1, len(path) - 1)])
        t = (b - a) / np.linalg.norm(b - a)
        out = np.cross(t, (0, 1.0, 0))
        k = 0.62 if i in (0, len(path) - 1) else 1.0
        g.append([np.array(q) + out * 0.0105 * k * math.copysign(abs(math.cos(w)) ** 0.7, math.cos(w)) + np.array([0, 1.0, 0]) * 0.0245 * k * math.copysign(abs(math.sin(w)) ** 0.7, math.sin(w)) for w in np.linspace(0, 2 * math.pi, 14, endpoint=False)])
    g = [[np.mean(g[0], axis=0)] * 14] + g + [[np.mean(g[-1], axis=0)] * 14]
    nn, _ = normals(np.asarray(g)[:, list(range(14)) + [0]], True)
    skin(p, "lackholz", g, c, close=True, flip=float((nn[8, 3] * (np.asarray(g)[8, 3] - np.asarray(g)[8].mean(axis=0))).sum()) < 0)
    v, h = (0.176, 0.170), (0.186, -0.190)
    ring = bend([(0, 0.225, v[1]), (v[0], 0.225, v[1]), (h[0], 0.225, h[1]), (-h[0], 0.225, h[1]), (-v[0], 0.225, v[1]), (0, 0.225, v[1])], 0.018, 3)
    p.tube("lackholz", ring, 0.0090, c, sides=8, cap=False)
    for x, z in ((-0.196, 0.200), (0.196, 0.200), (-0.196, -0.235), (0.196, -0.235)):
        p.lathe("gummi", [(0.0145, 0), (0.0150, 0.004), (0.0135, 0.009)], "#151515", seg=10, center=(x, -0.0005, z))
    p.solid((0, 0.44, -0.02), (0.40, 0.88, 0.42))
    return p


def schale(p, at, r, h, color, inner=None, seg=24, e=2.0, mat="keramik"):
    rows = [(0.0, 0.0), (0.62, 0.0), (0.68, 0.10), (0.90, 0.60), (1.0, 0.98)]
    old = turned(p, np.eye(3), at)
    skin(p, mat, [oval(2 * r * k, 2 * r * k, h * y, e, seg) for k, y in rows], color, close=True, flip=True)
    skin(p, mat, [oval(2 * r * k, 2 * r * k, h * y, e, seg) for k, y in ((1.0, 0.98), (0.98, 1.0), (0.94, 0.97), (0.84, 0.60), (0.62, 0.14), (0.0, 0.11))], inner or color, close=True, flip=True)
    back(p, old)


def tischkram():
    """Kleinkram zwischen Flaschen, Dosen und Gläsern (HomeRooms.KITCHEN_LITTER): Maße des Tischs, y = 0 auf der Platte."""
    p = S("wk_tischkram", wear=0.05, ao=0.05)
    r = seed("tischkram")

    def flach(at, w, d, h, color, yaw, mat="lack", amp=0.003, streif=None):
        """flacher, weicher Beutel"""
        ph = r.uniform(0, 6.28, 3)
        old = turned(p, rot(yaw), at)
        n, m = 9, 11
        top = np.array([[(u * w / 2, h * (1 - u ** 4) * (1 - v ** 4) + 0.0015 + amp * math.sin(4 * u + 3 * v + ph[0]) * (1 - u * u) * (1 - v * v), v * d / 2) for u in np.linspace(-1, 1, m)] for v in np.linspace(-1, 1, n)])
        col = np.array([[srgb(streif if streif and abs(v) < 0.45 and abs(u) < 0.6 else color) for u in np.linspace(-1, 1, m)] for v in np.linspace(-1, 1, n)])
        skin(p, mat, top, col, flip=False)
        low = top.copy()
        low[..., 1] = 0.0003
        skin(p, mat, low, color, flip=True)
        rim = np.stack([np.concatenate([q[0, :], q[1:, -1], q[-1, -2::-1], q[-2:0:-1, 0]]) for q in (top, low)])
        nn, _ = normals(np.concatenate([rim, rim[:, :1]], axis=1), True)
        skin(p, mat, rim, color, close=True, flip=float((nn[0] * np.concatenate([rim, rim[:, :1]], axis=1)[0]).sum()) < 0)
        back(p, old)
    flach((0.030, 0, -0.160), 0.125, 0.080, 0.013, "#d8488e", 14, streif="#e67ab0")
    for k, c in enumerate(("#c9a080", "#d9b59a", "#c98a80")):            # Stapel heller Päckchen
        flach((0.258 + 0.004 * k, 0.010 * k, -0.158 - 0.004 * k), 0.105, 0.075, 0.009, c, -8 + 9 * k, mat="papier", amp=0.0015)
    flach((-0.055, 0, 0.115), 0.165, 0.115, 0.007, "#1f2126", 24, mat="gummi", amp=0.003)
    p.blob("plastik", (-0.060, 0.013, 0.100), (0.013, 0.006, 0.010), "#7a5a9a", seg=12, rings=7)
    # hellblaue Folie, auseinandergefaltet, darauf ein Rest Gebäck
    n = 13
    g = [[(0.128 + 0.068 * (u * 0.96 + v * 0.28), 0.0035 + 0.016 * max(abs(u), abs(v)) ** 3 + 0.0025 * math.sin(7 * u + 3) * math.sin(6 * v), 0.045 + 0.060 * (v * 0.96 - u * 0.28)) for u in np.linspace(-1, 1, n)] for v in np.linspace(-1, 1, n)]
    cloth(p, g, 0.0012, mat="lack", color="#9fcbe0", size=0.1)
    broetchen(p, (0.126, 0.0135, 0.044), 0.55)
    p.blob("plastik", (0.206, 0.0140, -0.075), (0.017, 0.014, 0.017), "#2f6fc0", seg=14, rings=8)
    # eckiger weißer Napf, runde Schale mit Asche, rot-weißer Becher, schwarze Mühle
    schale(p, (0.478, 0, -0.085), 0.058, 0.042, "#e8e4da", e=4.0, seg=32)
    for k in range(5):
        p.tube("papier", [(0.462 + 0.008 * k, 0.0076 + 0.003 * (k % 2), -0.100 + 0.006 * k), (0.480 + 0.006 * k, 0.0078, -0.075 - 0.004 * k)], 0.0033, "#d9b080" if k % 2 else "#e4e0d6", sides=6)
    p.alpha = 0.30
    p.lathe("glas", [(0, 0), (0.040, 0), (0.046, 0.004), (0.054, 0.034), (0.055, 0.040), (0.050, 0.040), (0.042, 0.010), (0, 0.009)], "#b9b4a4", seg=26, crease=50, center=(0.350, 0, 0.292))
    p.lathe("matt", [(0.036, 0.0095), (0.020, 0.013), (0, 0.014)], "#5a5650", seg=16, center=(0.350, 0, 0.292))
    p.lathe("papier", [(0, 0), (0.025, 0), (0.027, 0.002), (0.033, 0.066)], "#b83a2e", seg=22, center=(0.262, 0, 0.180))
    p.lathe("papier", [(0.033, 0.066), (0.0348, 0.070), (0.0335, 0.072), (0.0315, 0.068), (0.026, 0.006), (0, 0.005)], "#ece8de", seg=22, center=(0.262, 0, 0.180))
    p.lathe("lack", [(0, 0), (0.0195, 0), (0.0205, 0.003), (0.0205, 0.075), (0.017, 0.084), (0.018, 0.088), (0.018, 0.116), (0.016, 0.119), (0, 0.119)], "#1c1c1f", seg=18, center=(0.515, 0, 0.045))
    p.lathe("papier", [(0.0208, 0.022), (0.0208, 0.058)], "#b9ac92", seg=18, center=(0.515, 0, 0.045))
    # weißes, geknicktes Kunststoffteil; Papierstreifen; rotes Feuerzeug vorn
    p.place((0.345, 0, 0.110), rot(-38))
    p.box("plastik", (-0.030, 0.014, 0), (0.075, 0.026, 0.040), "#e4e1da", bevel=0.008, n=2, turn=rot(24))
    p.box("plastik", (0.030, 0.014, 0.004), (0.080, 0.026, 0.036), "#e4e1da", bevel=0.008, n=2, turn=rot(-24))
    p.box("plastik", (0.0, 0.0275, 0.004), (0.060, 0.004, 0.018), "#2a2a2c", bevel=0.0015)
    p.place((-0.190, 0.0, 0.190), rot(62))
    p.box("papier", (0, 0.0012, 0), (0.100, 0.0022, 0.014), "#e6e0d2", bevel=0.0006)
    p.box("papier", (0.018, 0.0026, 0), (0.040, 0.0010, 0.0142), "#c98a60", n=0)
    p.place((-0.120, 0.0, 0.295), rot(-22))
    p.box("plastik", (-0.006, 0.0065, 0), (0.060, 0.0128, 0.024), "#d2452e", bevel=0.004, n=2)
    p.box("chrom", (0.0305, 0.0065, 0), (0.014, 0.0120, 0.021), "#b4b6b8", bevel=0.002)
    p.place()
    return p


# --------------------------------------------------------------------------------------------------- Fenster, Bild, Kühlschrank
def fensterbank():
    """Schwarze Platte auf der Fensterbank mit allem darauf. x = 0 bis 1,34 längs (links die Seite mit dem Bürostuhl), vorn +z."""
    p = S("wk_fensterbank", wear=0.12, ao=0.07)
    p.box("lack", (0.67, 0.0065, -0.010), (1.34, 0.013, 0.180), "#19191b", bevel=0.003, n=2)
    y = 0.013
    # grüne Deckel und Schalen, gestapelt
    for k, (c, rr) in enumerate((("#23443a", 0.074), ("#d8d8d0", 0.066), ("#2f8a68", 0.058))):
        schale(p, (0.100 + 0.004 * k, y + 0.0021 * k, 0.0 + 0.002 * k), rr, 0.020 + 0.004 * k, c, seg=22)
    bottle(p, (0.235, y, 0.012), [(0.031, 0), (0.0335, 0.004), (0.0335, 0.125), (0.027, 0.150), (0.0145, 0.185), (0.0130, 0.232)], "#3a1d12", "k_etikett6", 0.040, 0.105, (0.0145, 0.007, "#8a2a24"), seg=20)
    bottle(p, (0.352, y, -0.005), [(0.036, 0), (0.0385, 0.005), (0.0385, 0.055), (0.0365, 0.062), (0.0385, 0.070), (0.0385, 0.155), (0.028, 0.190), (0.0140, 0.212), (0.0135, 0.226)], "#d3b43a", "k_etikett0", 0.080, 0.145, (0.0165, 0.018, "#4a90c4"), seg=22)
    # schwarzer flacher Kasten, darauf das weiße Gerät mit Rolle, schwarzem Kasten und Glas
    p.box("lack", (0.950, y + 0.030, 0.000), (0.520, 0.060, 0.190), "#1b1b1e", bevel=0.010, n=3)
    p.box("chrom", (0.950, y + 0.030, 0.0952), (0.480, 0.004, 0.002), "#5a5c60", n=0)
    yb = y + 0.060
    for x in (0.80, 1.12):
        for z in (-0.06, 0.06):
            p.lathe("gummi", [(0.010, -0.001), (0.010, 0.006)], "#2a2a2c", seg=10, center=(x, yb, z))
    p.box("plastik", (0.960, yb + 0.025, 0.004), (0.400, 0.040, 0.178), "#e2ddd0", bevel=0.010, n=3)
    p.box("papier", (0.985, yb + 0.0457, 0.006), (0.300, 0.0014, 0.150), "#efece4", n=0, turn=rot(5))
    yt = yb + 0.0464
    p.lathe("plastik", [(0, 0), (0.042, 0), (0.044, 0.003), (0.042, 0.005), (0, 0.004)], "#8fb4d0", seg=24, center=(0.850, yt - 0.0014, 0.030))
    p.lathe("stoff", [(0.0205, 0.0), (0.050, 0.0), (0.0515, 0.003), (0.0515, 0.092), (0.050, 0.095), (0.0205, 0.095)], "#efece4", seg=28, center=(0.935, yt, 0.020), crease=50)
    p.lathe("karton", [(0.0205, 0.095), (0.0205, 0.002), (0, 0.002)], "#b89a72", seg=16, center=(0.935, yt, 0.020))
    p.box("plastik", (0.905, yt + 0.066, -0.052), (0.170, 0.132, 0.055), "#1d1d20", bevel=0.018, n=3)
    p.alpha = 0.24
    p.lathe("glas", [(0, 0), (0.026, 0), (0.028, 0.003), (0.034, 0.088), (0.0342, 0.090), (0.0330, 0.090), (0.0268, 0.008), (0, 0.007)], "#e0eaec", seg=20, crease=50, center=(1.065, yt, 0.000))
    p.lathe("keramik", [(0.0268, 0.008), (0.0300, 0.046), (0, 0.046)], "#d9d6cc", seg=20, center=(1.065, yt, 0.000))
    # Kabel vom schwarzen Kasten nach links und rechts über den Rand
    k = lambda pts: p.tube("gummi", smooth(pts, 5), 0.0026, "#1a1a1c", sides=6)
    k([(0.822, yt + 0.080, -0.055), (0.760, yt + 0.092, -0.050), (0.660, yt + 0.030, -0.040), (0.610, y + 0.002, -0.030), (0.520, y + 0.002, -0.050), (0.440, y + 0.002, -0.070)])
    k([(1.205, y + 0.030, -0.040), (1.260, y + 0.020, 0.010), (1.300, y + 0.003, 0.050), (1.325, y + 0.003, 0.074)])
    return p


def fensterheizung():
    """Flachheizkörper unter der Fensterbank, 1,20 × 0,50, oben Gitter, rechts Ventil und Rohre in den Boden. Ursprung an der Wand am Boden."""
    p = S("wk_fensterheizung", wear=0.12, ao=0.10)
    c = "#e4ddcb"
    for x in (-0.45, 0.45):
        p.box("blech", (x, 0.58, 0.009), (0.040, 0.300, 0.018), "#cfc8b6", bevel=0.002)
    p.box("blech", (0, 0.580, 0.0635), (1.200, 0.500, 0.012), c, bevel=0.003, n=2)
    p.box("blech", (0, 0.580, 0.0235), (1.190, 0.490, 0.012), c, bevel=0.003)
    for i in range(30):
        p.box("blech", (-0.580 + i * 0.040, 0.580, 0.0705), (0.020, 0.450, 0.006), c, n=0)
    for s in (-1, 1):
        p.box("blech", (s * 0.598, 0.580, 0.0435), (0.004, 0.500, 0.050), c, bevel=0.001)
    for z in (0.0215, 0.0655):
        p.box("blech", (0, 0.8315, z), (1.200, 0.007, 0.010), c, bevel=0.0015)
    for i in range(61):
        p.box("blech", (-0.594 + i * 0.0198, 0.831, 0.0435), (0.0075, 0.006, 0.040), c, n=0)
    for x in (0.560, 0.510):
        p.tube("lack", bend([(x, 0.340, 0.0435), (x, 0.0, 0.0435)], 0.01), 0.0075, "#dcd5c4", sides=10)
        p.lathe("chrom", [(0.0074, 0.300), (0.012, 0.300), (0.012, 0.332), (0.0074, 0.332)], CHROM, seg=12, center=(x, 0, 0.0435))
        p.lathe("plastik", [(0.017, 0.0), (0.016, 0.006), (0.0075, 0.008)], "#dcd5c4", seg=16, center=(x, 0, 0.0435))
    return p


def wandkabel():
    """Schlaffes Kabel von der Fensterbank an der runden braunen Dose vorbei. Ursprung: Wand,
    Dose bei x = 0, y = 0,70."""
    p = S("wk_wandkabel", ground=False, wear=0.05, ao=0.03)
    p.lathe("plastik", [(0.038, 0), (0.038, 0.004), (0.034, 0.008), (0, 0.010)], "#5a4032", seg=26, axis="z", center=(0, 0.70, 0), crease=50)
    p.lathe("plastik", [(0.006, 0.009), (0.005, 0.012), (0, 0.012)], "#4a3428", seg=10, axis="z", center=(0, 0.70, 0))
    p.tube("gummi", smooth([(-0.475, 0.895, 0.004), (-0.380, 0.820, 0.0045), (-0.240, 0.765, 0.0045), (-0.036, 0.729, 0.0050), (0.030, 0.737, 0.0050), (0.120, 0.800, 0.0045), (0.300, 0.780, 0.0045)], 5), 0.0028, "#2a2826", sides=6)
    return p


def wandstecker():
    """Steckdose unter dem Fenster mit Stecker, Kabel zum Boden. Ursprung wie `wandkabel`."""
    p = S("wk_wandstecker", ground=False, wear=0.05, ao=0.03)
    p.box("plastik", (-0.330, 0.475, 0.005), (0.078, 0.078, 0.010), "#e4ded0", bevel=0.003, n=2)
    p.lathe("gummi", [(0.019, 0.008), (0.019, 0.026), (0.012, 0.038), (0, 0.039)], "#1e1e20", seg=16, axis="z", center=(-0.330, 0.475, 0), crease=40)
    p.tube("gummi", smooth([(-0.330, 0.470, 0.034), (-0.325, 0.430, 0.045), (-0.350, 0.300, 0.030), (-0.400, 0.150, 0.024), (-0.390, 0.020, 0.030), (-0.440, 0.0035, 0.060), (-0.560, 0.0035, 0.070)], 5), 0.0035, "#1e1e20", sides=6)
    return p


def bild_strand():
    """Druck vom Abend am Strand, hochkant 0,50 × 0,70, ohne Rahmen, oben und unten eine schmale Leiste. Ursprung an der Wand, Mitte."""
    p = S("wk_bild_strand", ground=False, wear=0.05, ao=0.02)
    p.box("papier", (0, 0, 0.004), (0.500, 0.700, 0.004), "#cdbfae", bevel=0.0008)
    pic(p, "k_meer", (0, 0, 0.0063), (0.496, 0.694))
    for y in (-0.350, 0.350):
        p.box("kiefer", (0, y, 0.006), (0.508, 0.014, 0.012), "#b08a62", bevel=0.002)
    p.tube("eisen", [(0, 0.355, 0.006), (0, 0.372, 0.003)], 0.0014, "#6a6a6a", sides=5)
    return p


def kuehlschrank():
    """Schwarzer Kühlschrank 0,60 × 1,84 × 0,58, Gefrierfach oben, Griffmulden zwischen den Türen; oben Bilder und Magnete, unten ein Zettel."""
    p = S("wk_kuehlschrank", wear=0.15, split=0.25, ao=0.12)
    c, W = "#1b1b1e", 0.600
    p.box("blech", (0, 0.935, -0.033), (W, 1.770, 0.514), "#1f1f22", bevel=0.006, n=2)
    p.box("matt", (0, 0.028, -0.035), (W - 0.05, 0.050, 0.44), "#141415", n=0)
    for x in (-0.25, 0.25):
        for z in (-0.24, 0.17):
            p.lathe("plastik", [(0.020, 0), (0.020, 0.010), (0.010, 0.014), (0.010, 0.05)], "#141415", seg=10, center=(x, 0, z))
    p.box("lack", (0, 1.8305, -0.004), (W, 0.019, 0.572), c, bevel=0.005, n=2)
    zf, f = 0.238, 0.285
    for y0, y1 in ((0.052, 1.166), (1.186, 1.818)):
        p.box("gummi", (0, (y0 + y1) / 2, 0.231), (W - 0.030, y1 - y0 - 0.030, 0.016), "#3a3a3d", n=0)
        p.box("lack", (0, (y0 + y1) / 2, zf + 0.0235), (W - 0.002, y1 - y0, 0.047), c, bevel=0.009, n=3)
    p.box("matt", (0, 1.176, 0.250), (W - 0.02, 0.024, 0.030), "#0f0f10", n=0)
    for s, y in ((1, 1.1885), (-1, 1.1635)):              # Griffleisten links am Türspalt
        p.box("plastik", (-0.150, y, f - 0.004), (0.240, 0.007, 0.014), "#3c3d42", bevel=0.003, n=2)
    p.box("plastik", (0.270, 1.822, 0.262), (0.036, 0.006, 0.030), "#141415", bevel=0.002)
    r = seed("magnete")
    items = [("k_mag_gelb", -0.252, 1.735, 0.052, 0.078, 0), ("k_kerzen", -0.125, 1.600, 0.164, 0.236, 0), ("k_mag_grau", -0.250, 1.572, 0.070, 0.118, 2), ("k_mag_pink", -0.238, 1.385, 0.074, 0.120, -2),
             ("k_mag_blau", -0.146, 1.372, 0.094, 0.104, 1), ("k_mag_braun", -0.074, 1.375, 0.050, 0.070, 3), ("k_mag_braun", 0.045, 1.320, 0.088, 0.066, -5), ("k_mag_blau", 0.162, 1.345, 0.068, 0.092, 0),
             ("k_karte5", 0.044, 1.580, 0.098, 0.136, -26), ("k_mag_gruen", 0.246, 1.725, 0.082, 0.112, 3), ("k_mag_gelb", 0.118, 1.532, 0.060, 0.050, 8)]
    col = ["#c23a2c", "#e0b030", "#2f6fa8", "#3f8a4a", "#e8e4da", "#8a4a8a"]
    for k, (cell, x, y, w, h, a) in enumerate(items):
        z = f + 0.0006 + 0.0005 * (k % 3)
        t = rot(0, 0, a)
        p.box("papier", (x, y, z), (w, h, 0.0006), "#d9d4c8", n=0, turn=t)
        pic(p, cell, (x, y, z + 0.0005), (w, h), turn=t)
        if k in (1, 2, 5, 8, 9):
            q = np.array([x, y, z]) + t @ np.array([r.uniform(-0.2, 0.2) * w, h * 0.42, 0])
            p.lathe("plastik", [(0.0085, 0), (0.0085, 0.003), (0.0065, 0.006), (0, 0.007)], col[k % 6], seg=14, axis="z", center=tuple(q), crease=50)
    # runder Messingmagnet, heller sechseckiger Aufkleber
    p.lathe("messing", [(0.034, 0), (0.036, 0.003), (0.034, 0.007), (0.026, 0.008), (0.022, 0.006), (0, 0.006)], "#a89a5c", seg=26, axis="z", center=(0.112, 1.690, f - 0.0003), crease=50)
    p.lathe("papier", [(0.046, 0), (0.045, 0.0022), (0, 0.0022)], "#dcd3bd", seg=6, axis="z", center=(0.190, 1.500, f - 0.0003))
    # Zettel auf der unteren Tür: leer, mit Magnet
    t = rot(0, 0, 4)
    p.box("papier", (-0.160, 1.075, f + 0.0006), (0.092, 0.080, 0.0010), "#ece8dc", n=0, turn=t)
    p.lathe("plastik", [(0.0075, 0), (0.0075, 0.003), (0.0055, 0.006), (0, 0.007)], "#e8e4da", seg=14, axis="z", center=(-0.162, 1.104, f + 0.001), crease=50)
    p.solid((0, 0.92, 0), (0.60, 1.84, 0.58))
    return p


def kuehlpflanzen():
    """Drei kleine weiße Töpfe mit dichtem Kraut."""
    p = S("wk_kuehlpflanzen", wear=0.0, ao=0.012)
    r = seed("kuehl")
    for j, x in enumerate((-0.085, 0.0, 0.085)):
        pot(p, 0.040, 0.066, "#e2dfd6", at=(x, 0, 0.012 * (j - 1)))
        for i in range(26):
            a, q = i * 2.4 + j, 0.058 * math.sqrt((i + 0.5) / 26)
            b = np.array([x + q * 0.4 * math.sin(a), 0.058, 0.012 * (j - 1) + q * 0.4 * math.cos(a)])
            t = np.array([x + q * 1.05 * math.sin(a), 0.165 - q * 0.85 + r.uniform(-0.012, 0.014), 0.012 * (j - 1) + q * 1.05 * math.cos(a)])
            p.tube("matt", [b, t], 0.0011, "#5f7a3e", sides=3, cap=False)
            for s in (-1, 1):
                aa = a + s * 1.1 + r.uniform(-0.5, 0.5)
                blade(p, t, t + (0.036 * math.sin(aa), r.uniform(-0.006, 0.014), 0.036 * math.cos(aa)), 0.026, ["#79ad52", "#93c064", "#639a42"][(i + s) % 3], 0.004, rows=3)
    return p


def kuehldose():
    """Hohe hellgraue Dose mit hellgrünem Deckel."""
    p = S("wk_kuehldose", wear=0.08, ao=0.05)
    p.lathe("plastik", [(0, 0), (0.054, 0), (0.057, 0.003), (0.057, 0.168)], "#c4c8c4", seg=30)
    p.lathe("plastik", [(0.0595, 0.166), (0.0600, 0.169), (0.0600, 0.194), (0.0575, 0.198), (0, 0.198)], "#8fbf5a", seg=30, crease=45)
    p.lathe("plastik", [(0.0595, 0.166), (0.0565, 0.166)], "#7aa84a", seg=30)
    return p


def kuehlkartons():
    """Flacher heller Karton mit rötlichem Aufdruck, darauf eine gelbgrüne Blechschale und ein flacher Deckel."""
    p = S("wk_kuehlkartons", wear=0.05, ao=0.08)
    p.box("karton", (0, 0.042, 0), (0.270, 0.084, 0.240), "#ddd3c2", bevel=0.002)
    r = seed("aufdruck")
    for _ in range(7):
        x, y, q = r.uniform(-0.10, 0.10), r.uniform(0.025, 0.062), r.uniform(0.010, 0.018)
        p.lathe("papier", [(q, 0), (0, 0.0002)], ["#b06a5a", "#c48a70", "#9a5a52"][int(r.integers(3))], seg=12, axis="z", center=(x, y, 0.1203))
    p.box("lack", (-0.010, 0.0925, 0.0), (0.250, 0.017, 0.220), "#b9b23a", bevel=0.004, n=2, turn=rot(5))
    old = turned(p, rot(-6), (0.004, 0.1005, 0.0))
    skin(p, "blech", [oval(w, d, y, 3.0, 32) for w, d, y in ((0.02, 0.02, 0.0), (0.19, 0.15, 0.0), (0.20, 0.16, 0.003), (0.262, 0.200, 0.030), (0.270, 0.208, 0.031))], "#c9b83a", close=True, flip=True)
    skin(p, "blech", [oval(w, d, y, 3.0, 32) for w, d, y in ((0.270, 0.208, 0.031), (0.268, 0.206, 0.0325), (0.255, 0.194, 0.030), (0.195, 0.155, 0.006), (0.02, 0.02, 0.005))], "#a89a34", close=True, flip=True)
    back(p, old)
    return p


def beutel():
    """Großer grüner Einkaufsbeutel mit blassem Blattmuster, voll, oben zusammengefallen, zwei Henkel."""
    p = S("wk_beutel", wear=0.0, ao=0.10)
    ph = seed("sack").uniform(0, 6.28, 8)
    n, m = 14, 40
    g = np.zeros((n, m, 3))
    for i in range(n):
        v = i / (n - 1)
        w = 0.350 + 0.030 * math.sin(v * 2.6) - 0.20 * max(v - 0.72, 0) * 1.6
        d = 0.250 + 0.036 * math.sin(v * 2.8) - 0.62 * max(v - 0.60, 0)
        ring = ringbox(w, d, 0, min(0.055, d * 0.45), 9)
        for j, (x, _, z) in enumerate(ring):
            a = 2 * math.pi * j / m
            wr = 0.007 * math.sin(3 * a + 5 * v + ph[0]) + 0.005 * math.sin(7 * a - 8 * v + ph[1]) + 0.0035 * math.sin(11 * a + 11 * v + ph[2])
            k = 1 + wr / 0.15 * min(1, v * 5)
            y = 0.285 * v + (0.026 * math.sin(2 * a + ph[3]) + 0.014 * math.sin(5 * a + ph[4])) * v ** 3
            g[i, j] = (x * k, y, z * k)
    uu, vv = np.meshgrid(np.linspace(0, 1, m + 1), np.linspace(1, 0, n))
    skin(p, "lack", g, "#ffffff", close=True, flip=True, cell="k_beutel", uv=(uu, vv))
    nn, _ = normals(np.concatenate([g, g[:, :1]], axis=1), True)
    inn = g - nn[:, :-1] * (-0.002 if (nn[5, 3] * (g[5, 3] - g[5].mean(axis=0))).sum() < 0 else 0.002)
    skin(p, "lack", inn, "#e4ecd8", close=True, flip=False, cell="k_beutel", uv=(uu, vv))
    skin(p, "lack", [[tuple(q) for q in g[0]], [tuple(q * (0.02, 1, 0.02) + (0, 0.0005, 0)) for q in g[0]]], "#2f7a3e", close=True, flip=False)
    # Inhalt: helle Papiertüte und Grünes, knapp unter dem Rand
    p.box("papier", (-0.050, 0.120, 0.0), (0.170, 0.230, 0.110), "#cbb48c", bevel=0.010, n=2, turn=rot(8, 0, 5))
    p.blob("blatt", (0.085, 0.185, 0.0), (0.070, 0.055, 0.050), "#7a9a5a", rough=0.18, seg=18, rings=11)
    p.blob("blatt", (0.085, 0.090, 0.0), (0.075, 0.088, 0.055), "#8aa562", rough=0.10, seg=16, rings=10)
    for s in (-1, 1):
        z = s * 0.050
        pts = smooth([(-0.075, 0.262, z * 0.9), (-0.070, 0.300, z), (-0.020, 0.330, z * 1.2), (0.045, 0.318, z * 1.5), (0.078, 0.285, z * 1.2), (0.080, 0.255, z * 0.9)], 4)
        cloth(p, [[(x, y, zz - 0.012) for x, y, zz in pts], [(x, y + 0.002, zz) for x, y, zz in pts], [(x, y, zz + 0.012) for x, y, zz in pts]], 0.002, mat="stoff_fein", color="#2f7a3e", size=0.1)
    p.solid((0, 0.15, 0), (0.40, 0.30, 0.30))
    return p


def pendel():
    """Klare Glühbirne an schwarzem Kabel unter der Decke. Ursprung an der Decke."""
    p = S("wk_pendel", ground=False, wear=0.05, ao=0.02)
    p.lathe("plastik", [(0, -0.030), (0.020, -0.030), (0.040, -0.012), (0.042, 0.0), (0, 0.0)], "#1d1d1f", seg=22)
    p.tube("gummi", [(0, -0.028, 0), (0, -0.560, 0)], 0.0032, "#1d1d1f", sides=8)
    p.lathe("plastik", [(0, -0.630), (0.019, -0.630), (0.021, -0.626), (0.021, -0.580), (0.012, -0.562), (0.004, -0.555), (0, -0.555)], "#1d1d1f", seg=18)
    p.lathe("messing", [(0.0135, -0.645), (0.0135, -0.628)], "#a08a50", seg=16)
    p.alpha = 0.22
    p.lathe("glas", [(0, -0.800), (0.020, -0.797), (0.040, -0.783), (0.047, -0.760), (0.044, -0.735), (0.030, -0.700), (0.018, -0.668), (0.0145, -0.640)], "#efe6d2", seg=24, crease=80)
    p.alpha = 0.18
    p.lathe("keramik", [(0, -0.690), (0.004, -0.688), (0.006, -0.640)], "#d9d4c4", seg=8)
    for k in range(6):
        a, b = k * math.pi / 3, (k + 1) * math.pi / 3
        p.tube("messing", [(0.012 * math.sin(a), -0.700 - 0.055 * (k % 2), 0.012 * math.cos(a)), (0.012 * math.sin(b), -0.755 + 0.055 * (k % 2), 0.012 * math.cos(b))], 0.0008, "#b08a4a", sides=4)
    p.tube("messing", [(0, -0.688, 0), (0.0, -0.700, 0.012)], 0.0008, "#b08a4a", sides=4)
    return p


def lichtkante():
    """Der wellige Rand des gelben Lichts über dem Kühlschrank: hauchdünner heller Schein an der Wand, zwei Bögen. Ursprung an der Wand, an der Decke."""
    p = S("wk_lichtkante_an", ground=False, wear=0.0, ao=0.0)
    n = 49
    x = np.linspace(-1, 1, n)
    low = -0.30 - 0.42 * np.abs(np.sin(np.pi * (x * 1.0))) ** 0.7 * (1 - 0.35 * np.abs(x))
    p.glow = 1.2
    for a0, a1, al in ((0.0, 0.62, 0.05), (0.62, 0.84, 0.09), (0.84, 0.95, 0.15), (0.95, 1.0, 0.09)):
        p.alpha = al
        skin(p, "glas", [[(q * 0.62, l * t, 0.004) for q, l in zip(x, low)] for t in (a0, a1)], "#ffc81e")
    p.glow, p.alpha = 0.0, 0.18
    return p


BUILD = [unterschraenke, arbeitsplatte, herd, kochfeld, spuele, spuelteller, spuelkram, topfstapel, oberschrank, helm, haube, partial(haubenlicht, True), partial(haubenlicht, False),
         mikrowelle, zweige, fritteuse, wasserkocher, steckdosen, partial(gewuerzleiste, 0), partial(gewuerzleiste, 1), kuechenrolle, tueten, teller_broetchen, eckkram, lappen_weiss, eierkarton,
         dose_gruen, packung_hoch, becher, partial(tafel, 0), partial(tafel, 1), brettkram, topflappen, geschirrtuch, tisch, tischkram, buerostuhl, bistrostuhl, fensterbank, fensterheizung,
         wandkabel, wandstecker, bild_strand, kuehlschrank, kuehlpflanzen, kuehldose, kuehlkartons, beutel, wandleuchte, partial(leuchtmittel, True), partial(leuchtmittel, False), schalter, pendel, lichtkante]
