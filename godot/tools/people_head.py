"""Köpfe der Leute: sechs Gesichter als Abstandsfunktion in Millimetern (Kinn bei y = 0, Scheitel bei 230, Augen bei 115, +z vorn,
+x linke Seite der Person). `to_world` rechnet in Meter der Ruhelage um. Haare, Bärte und Brillen nehmen dieselben Funktionen."""
import numpy as np

from people_sculpt import cap, chain, decimate, ell, gradient, nearest, rot, sculpt, spline_through, ss, su

SCALE = np.array([1.075, 1.059, 1.04]) / 1000.0
ORIGIN = np.array([0.0, 1.575, 0.012])

EYE_R = 12.4

# jaw Breite am Kieferwinkel, chin Breite/Höhe/Vorsprung des Kinns, cheek Jochbein, full Wangenfülle, brow Brauenwulst,
# nose: w Breite der Flügel, l Länge nach unten, p Vorsprung, b Höhe des Rückens (Höcker), eye: x Abstand, w halbe Breite, h Öffnung, tilt außen höher,
# lip: w halbe Breite, u/d Fülle oben/unten; ear Größe, abst Abstehen; brow_y/brow_t Braue Höhe und Dicke, arch Bogen; asym Schiefe
FACES = {
    "m": dict(jaw=49, chin=(16, 14, 3), cheek=0.0, full=0.0, brow=2.4, nose=dict(w=1.0, l=0, p=0, b=0.6), eye=dict(x=32.0, w=14.0, h=1.0, tilt=0.6, deep=1.0),
              lip=dict(w=25, u=0.9, d=1.0), ear=1.0, out=0, brow_y=0, brow_t=1.0, arch=0.9, asym=0.8),
    "m2": dict(jaw=53, chin=(18.5, 15, 5), cheek=2.0, full=1.8, brow=3.4, nose=dict(w=1.24, l=-2, p=-1, b=-1.2), eye=dict(x=33.0, w=13.4, h=0.86, tilt=-0.5, deep=1.8),
               lip=dict(w=27, u=1.1, d=1.25), ear=1.06, out=1, brow_y=-1.5, brow_t=1.35, arch=0.4, asym=-1.0),
    "m3": dict(jaw=47, chin=(13, 17, 1), cheek=3.0, full=-3.0, brow=2.0, nose=dict(w=0.88, l=3, p=3.5, b=2.6), eye=dict(x=30.5, w=13.6, h=0.96, tilt=0.0, deep=2.0),
               lip=dict(w=23, u=0.65, d=0.8), ear=1.12, out=4, brow_y=1, brow_t=0.85, arch=1.3, asym=1.3),
    "f": dict(jaw=43, chin=(11, 12, 0), cheek=1.0, full=1.0, brow=0.0, nose=dict(w=0.84, l=-2, p=-2, b=-1.0), eye=dict(x=31.5, w=14.4, h=1.14, tilt=1.4, deep=0.0),
              lip=dict(w=23, u=1.25, d=1.35), ear=0.88, out=0, brow_y=1.5, brow_t=0.66, arch=1.7, asym=0.7),
    "f2": dict(jaw=46, chin=(12, 10, 0), cheek=0.0, full=4.0, brow=-0.4, nose=dict(w=0.92, l=-5, p=-3.5, b=-2.4), eye=dict(x=33.0, w=14.8, h=1.22, tilt=1.0, deep=-0.6),
               lip=dict(w=24, u=1.5, d=1.6), ear=0.85, out=1, brow_y=0.5, brow_t=0.74, arch=1.2, asym=-0.8),
    "f3": dict(jaw=41, chin=(9, 14, 2), cheek=3.0, full=-2.0, brow=0.6, nose=dict(w=0.80, l=2, p=1.5, b=1.4), eye=dict(x=30.8, w=14.0, h=1.0, tilt=2.2, deep=0.8),
               lip=dict(w=22, u=0.95, d=1.1), ear=0.92, out=0, brow_y=2.5, brow_t=0.55, arch=2.2, asym=1.0),
}


def to_world(p):
    return np.asarray(p, float) * SCALE + ORIGIN


def to_face(p):
    return (np.asarray(p, float) - ORIGIN) / SCALE


def n_world(n):
    q = n / SCALE
    return q / np.maximum(np.linalg.norm(q, axis=1, keepdims=True), 1e-12)


def eye_center(F):
    E = F["eye"]
    return np.array([E["x"], 114.0, 72.5 - E["deep"]])


def lid_curves(F, u):
    """Höhe von Ober- und Unterlid über der Augenmitte an der Stelle u (mm, + = außen)."""
    E = F["eye"]
    t = u / E["w"]
    base = E["tilt"] * 0.5 * t
    a = np.clip(np.abs(t), 0, 1.6)
    up = 6.1 * E["h"] * (1 - a ** 2.0) - 0.4 * np.clip(-t, 0, 1) * (1 - a)
    lo = -4.2 * (0.75 + 0.25 * E["h"]) * (1 - a ** 2.4)
    return base + up, base + lo


def mouth_y(F, x):
    return 48.0 + 0.0016 * x * x - 1.0 * np.exp(-(x / 5.0) ** 2)


def lip_mask(F, p):
    """1 auf den Lippen, 0 daneben (weicher Rand)."""
    L = F["lip"]
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    a = np.clip(np.abs(x) / L["w"], 0, 1.3)
    m = mouth_y(F, x)
    up = (6.0 * L["u"] + 1.2) * (1 - a ** 2.2) - 1.5 * np.exp(-(x / 3.6) ** 2)
    lo = (6.6 * L["d"] + 1.2) * (1 - a ** 2.6)
    d = np.where(y > m, up - (y - m), lo - (m - y))
    return np.clip(d / 1.6 + 0.45, 0, 1) * (z > 60) * (a < 1.02)


def head_sdf(F, detail=True):
    f_ = F["brow"] < 1.0            # weiblich: weicher
    N, E, L = F["nose"], F["eye"], F["lip"]
    ce = eye_center(F)

    def fn(p):
        # leichte Schiefe: untere Gesichtshälfte wandert, eine Braue steht höher
        q = p.copy()
        q[:, 0] += F["asym"] * np.clip((110 - q[:, 1]) / 110, 0, 1) * np.clip(q[:, 2] / 60, 0, 1)
        q[:, 1] -= F["asym"] * 0.5 * np.clip(q[:, 0] / 40, -1, 1) * np.clip(q[:, 2] / 60, 0, 1)
        ax = q.copy()
        ax[:, 0] = np.abs(q[:, 0])
        x, y, z = ax[:, 0], ax[:, 1], ax[:, 2]
        # Schädel: Hinterkopf, Stirn, Scheitel
        d = ell(ax, (0, 158, -14), (75, 71, 84))
        d = su(d, ell(ax, (0, 146, 14), (67, 74, 77)), 40)                                    # Stirnbein
        d = su(d, ell(ax, (0, 104, -44), (56, 50, 44)), 40)                                   # Hinterhaupt zum Nacken
        # Gesichtsschädel und Kiefer
        J = F["jaw"]
        d = su(d, ell(ax, (0, 90, 28), (61 + F["full"] * 0.6, 66, 60)), 34)
        d = su(d, ell(ax, (0, 48, 26), (J + 3, 40, 48)), 34)                                  # Unterkiefer als Schale
        d = su(d, chain(ax, [(J + 7, 88, -6), (J, 46, 2), (J * 0.66, 22, 40), (7, 13, 64)], [8, 9, 10, 11], 16), 36)
        cw, ch, cp = F["chin"]
        d = su(d, ell(ax, (0, 14 + ch * 0.2, 69 + cp), (cw + 5, ch + 1, 14)), 24)
        # Jochbein und Wange
        d = su(d, ell(ax, (43 + F["cheek"] * 0.6, 91, 50), (20, 15 + F["cheek"] * 0.4, 21), rot(0, 38, -12)), 30)
        d = su(d, ell(ax, (0, 96, 10), (65, 40, 40)), 30)                                     # Schläfe und Jochbogen
        d = su(d, ell(ax, (0, 62, 12), (J + 6 + F["full"] * 0.5, 40, 44)), 30)                   # Kaumuskel
        d = su(d, ell(ax, (33, 66, 56), (20 + F["full"], 24, 22 + F["full"])), 28)
        if F["full"] < 0:
            d = ss(d, ell(ax, (62, 58, 52), (12 - F["full"], 24, 18)), 40)
        # Mundpartie
        d = su(d, ell(ax, (0, 49, 64), (28, 25, 24)), 24)
        # Brauenwulst, Augenhöhlen
        d = su(d, chain(ax, [(0, 129, 82.5), (30, 133, 77), (47, 129, 60)], [7, 7, 6], 6), 28)
        if F["brow"] > 1:
            d = su(d, chain(ax, [(0, 128, 83.0 + F["brow"]), (30, 132, 79 + F["brow"]), (48, 128, 60 + F["brow"])], [6, 6, 5], 6), 18)
        d = ss(d, ell(ax, (ce[0] + 1, 116, 93), (20, 11.5, 14.0)), 16)
        d = ss(d, ell(ax, (16.5, 116, 92), (6, 9, 8)), 12)                                     # innerer Augenwinkel an der Nase
        # Nase
        l, pr, b, w = N["l"], N["p"], N["b"], N["w"]
        tip = (0, 78 - l, 102 + pr)
        nose = chain(ax, [(0, 130, 82 + b * 0.3), (0, 110, 87.5 + b * 0.8), (0, 94 - l * 0.5, 95 + b + pr * 0.5), tip], [5.4, 5.6 + w * 0.8, 6.4 + w, 8.2 * (0.72 + 0.28 * w)], 8)
        d = su(d, nose, 19)
        wing = ell(ax, (10.4 * w, 73.0 - l, 90 + pr * 0.5), (7.0 * w, 7.4, 10.5), rot(0, 24, 0))
        d = su(d, wing, 9)
        d = su(d, cap(ax, (0, 71 - l, 100 + pr), (0, 68 - l, 86 + pr * 0.4), 3.6, 4.2), 8)    # Steg
        d = ss(d, ell(ax, (16.5 * w + 1.0, 79 - l, 98 + pr * 0.5), (3, 7, 6)), 9)              # Furche über dem Flügel
        d = ss(d, ell(ax, (6.6 * w, 65.8 - l, 94.5 + pr * 0.7), (3.2 * w, 4.6, 5.6), rot(0, 20, 0)), 3.0)     # Nasenlöcher
        # Philtrum, Falte zur Wange, Kinnfurche
        d = ss(d, cap(ax, (0, 66 - l * 0.5, 93.0), (0, 57, 93.5), 2.0, 2.6), 6)
        fold = 1.5 if not f_ else 0.4
        d = ss(d, chain(ax, [(18 * w + 1, 74 - l, 88), (26, 61, 83), (30, 51, 78)], [fold, fold * 0.8, 0.1]), 18)
        d = ss(d, ell(ax, (0, 30, 92), (16, 4, 6)), 14)
        # Lippen
        lw = L["w"]
        up = chain(ax, [(0, 51.6, 88.5), (6.5, 53.0, 87.8), (15, 51.2, 84.0), (lw - 1.5, 48.6, 75.5)], [3.4 * L["u"], 3.7 * L["u"], 3.0 * L["u"], 1.6])
        dn = chain(ax, [(0, 43.2, 87.2), (8, 43.6, 86.2), (16, 45.0, 81.8), (lw - 2, 47.8, 75.5)], [4.4 * L["d"], 4.4 * L["d"], 3.4 * L["d"], 1.5])
        d = su(d, up, 6.0)
        d = su(d, dn, 6.0)
        my = mouth_y(F, x)
        gap = np.maximum(np.abs(y - my) - 0.55, np.maximum(x - lw + 1.0, 79.0 - z - x * 0.35))
        d = ss(d, gap, 2.2)
        # Lider: Kugelschale über dem Augapfel, darin der Schlitz
        lid = ell(ax, ce, (EYE_R + 2.2,) * 3)
        lid = np.maximum(lid, ce[2] - z - 1.0)
        d = su(d, lid, 9)
        u = x - ce[0]
        yu, yl = lid_curves(F, u)
        crease = np.maximum(np.abs(y - ce[1] - yu - 3.4 - 0.02 * u * u * -1) - 0.7, np.maximum(np.abs(u) - 13, ce[2] - z))
        d = ss(d, crease + 0.5, 3.0)
        slit = np.maximum(np.maximum(y - ce[1] - yu, yl - (y - ce[1])) * 0.78, ce[2] - 6 - z)
        d = ss(d, slit, 1.1)
        # Ohren: Muschel mit Rand, Gegenleiste, Knorpelmulde, Läppchen
        e = F["ear"] * 0.94
        o = np.array([70.0, 103.0, -6.0])
        R = rot(8, -24 - F["out"] * 3, 0) @ rot(0, 0, -6)
        r = (ax - o) @ R / e
        dish = ell(r, (4.5, 2, -4), (4.2, 30, 17.5))
        dish = ss(dish, ell(r, (9.5, 3, -3), (5.6, 23, 11.8)), 3)
        rim = chain(r, *spline_through([(3, 8, 10), (6.5, 24, 8), (9.0, 31, -4), (9.5, 24, -16), (8.5, 6, -19), (6.5, -12, -13), (4, -24, -4)], [2.4, 2.7, 2.9, 2.9, 2.7, 2.5, 3.6]))
        anti = chain(r, *spline_through([(7.0, 20, -4), (7.8, 10, -11), (7, -6, -9), (6, -14, -2)], [1.8, 2.2, 2.2, 2.0]))
        trag = ell(r, (4.5, -5, 6.5), (3.4, 5.5, 3.6))
        ear = su(su(dish, rim, 3), su(anti, trag, 2), 2.5)
        ear = su(ear, ell(r, (3.4, -25, -3), (3.6, 7, 6.5)), 4)
        ear = ss(ear, ell(r, (7, -2, -1.5), (5, 8, 5.5)), 2.5)
        d = su(d, ear * e, 5)
        return d
    return fn


def warmth(F, p):
    """Rötung der Haut 0..1: Wangen, Nasenspitze, Ohren, Kinn, Augenlider."""
    x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]

    def g(c, r):
        return np.exp(-(((x - c[0]) / r[0]) ** 2 + ((y - c[1]) / r[1]) ** 2 + ((z - c[2]) / r[2]) ** 2))
    w = 0.75 * g((38, 78, 72), (17, 15, 25)) + 0.9 * g((0, 76, 105), (13, 10, 16)) + 0.5 * g((0, 14, 84), (18, 10, 20))
    w += 0.55 * g((32, 106, 88), (15, 5, 12)) + 0.9 * np.clip((x - 73) / 8, 0, 1) * (np.abs(y - 103) < 45)
    return np.clip(w, 0, 1)


# --- Teile fürs Spiel ------------------------------------------------------------------------------------------------------

_FINE = {}


def fine_head(face):
    """Feines Netz einmal je Gesicht: Punkte (mm), Dreiecke, Normalen."""
    if face not in _FINE:
        _FINE[face] = sculpt(head_sdf(FACES[face]), (-92, -14, -114), (92, 236, 126), 1.35)
    return _FINE[face]


def bake_head(face, level):
    """Kopf ohne Haare als fertige Felder. Stufe 0 nah, 1 mittel, 2 fern."""
    F = FACES[face]
    p, t, n = fine_head(face)
    ce = eye_center(F)

    def weight(q):
        x, y, z = np.abs(q[:, 0]), q[:, 1], q[:, 2]

        def zone(cx, cy, rx, ry):
            return np.exp(-(((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2)) * (z > 45)
        if level == 0:
            w = 1.0 + 14 * zone(ce[0], ce[1], 17, 9) + 8 * zone(0, 48, 27, 11) + 4 * zone(0, 72, 18, 14) + 1.0 * (z > 30)
            return np.where((y > 150) | (z < -35), 0.55, w) * np.where((x > 71) & (np.abs(y - 100) < 40), 0.7, 1.0)
        return np.where((y < 145) & (z > 30), 3.0, 1.0) + 4 * zone(ce[0], ce[1], 17, 9) + 14 * zone(0, 48, 27, 11)
    q, tr = decimate(p, t, (1950, 370, 124)[level], weight, (5, 10, 20)[level])
    k = nearest(p, q)
    nq = n[k]
    shade = 0.93 + 0.07 * smoothstep(20, 80, q[:, 1])
    shade = shade * (1 - 0.30 * np.clip(-nq[:, 1], 0, 1) * (q[:, 1] < 30))                       # unter dem Kinn
    crease = zone_of(q, ce, 16, 9)
    shade = shade * (1 - 0.10 * crease)
    shade = np.where((np.hypot((np.abs(q[:, 0]) - 6.6 * F["nose"]["w"]) / 4.0, (q[:, 1] - 66 + F["nose"]["l"]) / 4.0) < 1) & (q[:, 2] > 84), 0.45, shade)
    d = dict(pos=to_world(q), nrm=n_world(nq), shade=shade, slot=np.zeros(len(q), int), au=lip_mask(F, q), av=1.0 - warmth(F, q), idx=tr)
    out = [d]
    if level == 2:
        out += [box_eye(F, sg) for sg in (1, -1)]
        return join(out)
    for sg in (1, -1):
        out += eye(F, sg, level) + brow(F, sg, level)
        if level == 0:
            out.append(lashes(F, sg))
    return join(out)


def smoothstep(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def zone_of(q, c, rx, ry):
    return np.exp(-(((np.abs(q[:, 0]) - c[0]) / rx) ** 2 + ((q[:, 1] - c[1]) / ry) ** 2)) * (q[:, 2] > 60)


def join(parts):
    out = {k: [] for k in ("pos", "nrm", "shade", "slot", "au", "av", "det", "idx")}
    b = 0
    for d in parts:
        for k in out:
            v = d[k] if k in d else np.zeros(len(d["pos"]))
            out[k].append(np.asarray(v) + (b if k == "idx" else 0))
        b += len(d["pos"])
    return {k: np.concatenate(v) for k, v in out.items()}


def grid(P, N, slot, shade=1.0, au=None, av=None, det=None):
    """Gitter aus Punkten (Zeilen x Spalten x 3) mit Normalen; Vorderseite dort, wohin die Normalen zeigen."""
    r, c = P.shape[:2]
    i = np.arange(r * c).reshape(r, c)
    a, b, d, e = i[:-1, :-1].ravel(), i[:-1, 1:].ravel(), i[1:, 1:].ravel(), i[1:, :-1].ravel()
    t = np.concatenate([np.stack([a, b, d], 1), np.stack([a, d, e], 1)])
    p, n = P.reshape(-1, 3), N.reshape(-1, 3)
    fn = np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]])
    if (fn * n[t[:, 0]]).sum() < 0:
        t = t[:, ::-1]
    m = r * c
    f = lambda v, s: np.full(m, s, float) if v is None else np.broadcast_to(np.asarray(v, float), (r, c)).ravel()
    return dict(pos=p, nrm=n, shade=f(shade, 1.0), slot=np.full(m, slot), au=f(au, 0.0), av=f(av, 1.0), det=f(det, 0.0), idx=t)


def eye(F, sg, level):
    """Augapfel als Kugelausschnitt und die Iris als flache Kuppe davor."""
    c = eye_center(F) * [sg, 1, 1]
    ce = eye_center(F)
    m = (9, 6) if level == 0 else (5, 3)
    a, b = np.meshgrid(np.radians(np.linspace(-68, 68, m[0])), np.radians(np.linspace(-36, 40, m[1])))
    N = np.stack([np.sin(a) * np.cos(b), np.sin(b), np.cos(a) * np.cos(b)], -1)
    P = c + N * EYE_R
    # örtliche Koordinate: waagerecht über die Lidspalte, senkrecht 0 am Unterlid bis 1 am Oberlid
    u = (P[..., 0] - c[0]) * sg
    yu, yl = lid_curves(F, np.clip(u, -F["eye"]["w"] * 0.8, F["eye"]["w"] * 0.8))
    au = np.clip(0.5 + 0.5 * u / F["eye"]["w"], 0, 1)
    av = np.clip((P[..., 1] - ce[1] - yl) / np.maximum(yu - yl, 1.0), 0, 1)
    ball = grid(to_world(P), n_world(N.reshape(-1, 3)).reshape(N.shape), 7, au=au, av=av)
    s = 12 if level == 0 else 6
    r = 6.2
    ang = np.linspace(0, 2 * np.pi, s, endpoint=False)
    # ein Hauch nach innen und nach oben versetzt: der Blick wirkt wach statt starr
    ic = np.array([-sg * 0.5, 0.7 * F["eye"]["h"], 0])
    pts = [c + ic + [0, 0, EYE_R + 0.75]]
    k = r / np.cos(np.pi / s)
    zr = np.sqrt(EYE_R ** 2 - r * r)
    pts += [c + ic + [k * np.cos(q), k * np.sin(q), zr + 0.35] for q in ang]
    pts = np.array(pts)
    nn = pts - c
    nn /= np.linalg.norm(nn, axis=1, keepdims=True)
    g = 0.5 / np.cos(np.pi / s)
    iris = dict(pos=to_world(pts), nrm=n_world(nn), shade=np.ones(s + 1), slot=np.full(s + 1, 8), au=np.concatenate([[0.5], 0.5 + g * np.cos(ang)]),
                av=np.concatenate([[0.5], 0.5 + g * np.sin(ang)]), idx=np.array([[0, 1 + i, 1 + (i + 1) % s] for i in range(s)]))
    return [ball, iris]


def on_skin(F, x, y, z0=60.0, off=0.0):
    """Punkte der Gesichtshaut vor (x, y), dazu die Normalen (Strahl von vorn)."""
    f = head_sdf(F)
    p = np.stack([np.asarray(x, float).ravel(), np.asarray(y, float).ravel(), np.full(np.size(x), 130.0)], 1)
    for _ in range(40):
        p[:, 2] -= np.clip(f(p), -4, 6) * 0.8
    n = gradient(f, p, 0.8)
    return (p + n * off).reshape(np.shape(x) + (3,)), n.reshape(np.shape(x) + (3,))


def brow(F, sg, level):
    """Augenbraue: ein Band auf der Haut, blau = quer (0 unten .. 1 oben), alpha = längs; der Shader zeichnet die Haare."""
    ce = eye_center(F)
    m = 8 if level == 0 else 4
    t = np.linspace(0, 1, m)
    x = 10.5 + (F["eye"]["w"] + ce[0] - 6.5) * t
    arch = F["arch"]
    mid = 129.5 + F["brow_y"] + 3.2 * np.sin(np.clip(t / 0.62, 0, 1) * np.pi / 2) * (0.5 + 0.5 * arch) - 6.5 * np.clip((t - 0.62) / 0.38, 0, 1) ** 1.5 * (0.7 + 0.3 * arch)
    h = 4.6 * F["brow_t"] * (0.75 + 0.35 * np.sin(np.pi * np.clip(t * 1.3, 0, 1))) * (1 - 0.62 * t ** 2)
    rows = []
    for v in (-1, 0, 1):
        rows.append(np.stack([x, mid + v * h], -1))
    q = np.array(rows)
    P, N = on_skin(F, q[..., 0] * sg, q[..., 1], off=0.0)
    P = P + N * np.array([0.35, 1.5, 0.35])[:, None, None]
    return [grid(to_world(P), n_world(N.reshape(-1, 3)).reshape(N.shape), 13, au=np.array([[0.0], [0.5], [1.0]]), av=t[None, :])]


def lashes(F, sg):
    """Wimpernkranz und Lidstrich am Oberlid: schmales Band, das nach vorn ausläuft."""
    ce = eye_center(F)
    f_ = F["brow"] < 1.0
    t = np.linspace(-1, 1, 9)
    u = t * F["eye"]["w"] * 0.97
    yu, _ = lid_curves(F, u)
    out = []
    ln = (3.4 if f_ else 1.5)
    for k, (dy, dr) in enumerate(((0.9, 1.9), (0.0, 2.6), ((0.9 if f_ else -0.2), 2.6 + ln))):
        y = yu + dy
        z = np.sqrt(np.maximum((EYE_R + dr) ** 2 - u * u - y * y, 1.0))
        out.append(np.stack([sg * (ce[0] + u * (1 + 0.05 * k * f_ * (t > 0))), ce[1] + y, ce[2] + z], -1))
    P = np.array(out)
    N = P - ce * [sg, 1, 1]
    N /= np.linalg.norm(N, axis=-1, keepdims=True)
    N = N + [0, 0.6, 0.3]
    N /= np.linalg.norm(N, axis=-1, keepdims=True)
    # blau 2/3 .. 1: die Spitzen fransen aus (siehe Shader), alpha längs
    return grid(to_world(P), n_world(N.reshape(-1, 3)).reshape(N.shape), 13, shade=0.35, au=np.array([[0.5], [0.5], [0.98]]), av=(t[None, :] + 1) / 2)


def box_eye(F, sg):
    ce = eye_center(F)
    P, N = on_skin(F, np.array([[-12, 12], [-12, 12]]) * 1.0 * sg + sg * ce[0], np.array([[-4, -4], [4, 4]]) + ce[1], off=1.5)
    return grid(to_world(P), n_world(N.reshape(-1, 3)).reshape(N.shape), 13, shade=0.8, au=np.full((2, 2), 0.5), av=np.full((2, 2), 0.5))
