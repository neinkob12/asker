"""Hände und Schuhe der Leute, aus weichen Körpern modelliert (people_sculpt.py).

Hand: in der Ruhelage des Skeletts (Finger nach außen, Handfläche nach unten), Knöchel genau auf den Fingerknochen. Maße einer echten
Hand: vom Handgelenk bis zur Spitze rund 18,5 cm (Kinn bis Haaransatz), der Mittelfinger knapp die Hälfte davon."""
import numpy as np

from people_sculpt import cap, chain, decimate, ell, nearest, rot, sculpt, ss, su

#        Knöchel (x hinter dem Handgelenk, z), Glieder, Radius am Ansatz und an der Spitze (mm)
FINGERS = {
    "index": (120.0, 29.5, (40.7, 26.0, 20.5), 9.0, 6.8), "middle": (121.6, 6.5, (42.3, 28.5, 22.0), 9.2, 7.0),
    "ring": (119.1, -16.5, (39.3, 26.5, 21.5), 8.8, 6.6), "pinky": (107.7, -39.5, (32.0, 20.5, 18.5), 7.7, 5.8)}
_FINE = {}


def finger_points(name):
    """Mittellinie in mm relativ zum Handgelenk (x außen, y oben, z nach vorn)"""
    x, z, ln, r0, r1 = FINGERS[name]
    y = {"index": -2.0, "middle": 0.4, "ring": 0.1, "pinky": -1.6}[name]
    pts = [np.array([x, y, z])]
    zs = {"index": 0.0, "middle": -1.6, "ring": -1.4, "pinky": -2.6}[name]
    for i, l in enumerate(ln):
        pts.append(pts[-1] + [l, 0.0, zs])
    return pts, r0, r1


THUMB = [np.array([24.0, -20.0, 28.0]), np.array([61.5, -42.0, 51.3]), np.array([100.5, -63.9, 71.5]), np.array([120.0, -74.8, 81.0])]


def hand_sdf(female):
    def f(p):
        # Handteller: hinten schmal, vorn breit, Handrücken leicht gewölbt
        d = chain(p, [(-14, 0, -4), (20, -1, -2), (60, 0, -4), (100, 0, -5)], [18, 19, 13, 11], 14)
        d = su(d, cap(p, (20, -3, 14), (112, -2, 27), 15, 10.5), 14)
        d = su(d, cap(p, (22, -3, -18), (100, -2, -36), 15, 9.5), 14)
        d = su(d, cap(p, (60, 1.0, 4), (114, 0.5, 6), 13, 11), 10)
        d = su(d, cap(p, (60, 0.6, -10), (112, 0.3, -16), 13, 10.5), 10)
        # Ballen von Daumen und kleinem Finger, Mulde in der Handfläche
        d = su(d, ell(p, (40, -13, 24), (31, 13, 15), rot(0, -28, 0)), 14)
        d = su(d, ell(p, (46, -11, -27), (34, 11, 12), rot(0, 8, 0)), 14)
        d = ss(d, ell(p, (74, -21, -2), (26, 10, 17)), 12)
        # Handgelenk: breiter als dick
        d = su(d, cap(p, (-26, 0, -9), (10, 0, -9), 18.5, 18), 12)
        d = su(d, cap(p, (-26, 0, 7), (10, 0, 8), 18.5, 18), 12)
        for name in FINGERS:
            pts, r0, r1 = finger_points(name)
            k = 0.92 if female else 1.0
            rr = [r0 * k, (r0 * 0.93) * k, (r0 * 0.5 + r1 * 0.5) * k, r1 * k]
            tip = pts[3] - [rr[3] * 0.9, 0, 0]
            g = chain(p, [pts[0] - [16, 0, 0], pts[0], pts[0] + (pts[1] - pts[0]) * 0.5, pts[1]], [rr[0], rr[0] * 1.04, rr[0] * 0.93, rr[1] * 1.03], 4)
            g = su(g, chain(p, [pts[1], pts[1] + (pts[2] - pts[1]) * 0.5, pts[2], tip], [rr[1] * 1.03, rr[2] * 0.99, rr[2] * 1.02, rr[3]], 4), 4)
            # Knöchel oben, Fingerkuppe unten, Nagel als flache Platte
            g = su(g, ell(p, pts[0] + [0, rr[0] * 0.45, 0], (9, 7.5, 7.5)), 9)
            g = su(g, ell(p, pts[1] + [0, rr[1] * 0.28, 0], (7, 7.4 * k, 7.0 * k)), 5)
            g = su(g, ell(p, tip + [-3, -1.6, 0], (9, rr[3] * 0.95, rr[3] * 0.98)), 5)
            g = ss(g, ell(p, tip + [2.0, rr[3] * 1.52, 0], (8.5, rr[3] * 0.72, rr[3] * 0.80)), 1.2)
            d = np.where(p[:, 0] < pts[0][0] + 14, su(d, g, 5.0), np.minimum(d, g))
        t = THUMB
        g = chain(p, [t[0], t[1], (t[1] + t[2]) / 2, t[2], t[3] - (t[3] - t[2]) * 0.30], [15.5, 11.5, 9.8, 10.3, 8.4], 7)
        ax = (t[3] - t[2]) / np.linalg.norm(t[3] - t[2])
        up = np.array([0.35, 0.80, 0.25])
        up = up - ax * (up @ ax)
        up /= np.linalg.norm(up)
        g = ss(g, ell(p, t[3] - ax * 4 + up * 13, (7.5, 7.5, 7.5)), 2)
        # Schwimmhaut zum Zeigefinger
        g = su(g, cap(p, (52, -20, 34), (88, -14, 33), 9, 6), 16)
        return su(d, g, 9)
    return f


def rest_bones(R, side="L"):
    """Knochenanfänge und -enden (mm, relativ zum Handgelenk)"""
    w = np.array(R["DEF-hand." + side])
    out = {}
    for name in FINGERS:
        pts, _, _ = finger_points(name)
        for i in range(3):
            out["DEF-f_%s.0%d." % (name, i + 1)] = (pts[i], pts[i + 1])
    out["DEF-thumb.01."] = (THUMB[0], THUMB[1])
    out["DEF-thumb.02."] = (THUMB[1], THUMB[2])
    out["DEF-thumb.03."] = (THUMB[2], THUMB[3])
    return w, out


def seg(p, a, b):
    ab = b - a
    t = ((p - a) @ ab) / (ab @ ab)
    return t, np.linalg.norm(p - a - np.clip(t, 0, 1)[:, None] * ab, axis=1)


def sm(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def weights(p, bones, index):
    """Je Punkt: nächster Finger, darin weich von Glied zu Glied, am Ansatz weich in die Hand."""
    n = len(p)
    W = np.zeros((n, len(index)))
    chains = {}
    for name in list(FINGERS) + ["thumb"]:
        ks = ["DEF-%s%s.0%d." % ("" if name == "thumb" else "f_", name, i) for i in (1, 2, 3)]
        chains[name] = ks
    D = np.stack([np.min([seg(p, *bones[k])[1] for k in ks], 0) - (2.0 if nm == "thumb" else 0) for nm, ks in chains.items()], 1)
    pick = D.argmin(1)
    hb = index["DEF-hand.L"]
    for c, (name, ks) in enumerate(chains.items()):
        m = pick == c
        if not m.any():
            continue
        q = p[m]
        L = [np.linalg.norm(bones[k][1] - bones[k][0]) for k in ks]
        t = [seg(q, *bones[k])[0] * l for k, l in zip(ks, L)]       # mm entlang jedes Glieds
        if name == "thumb":
            a0 = sm(-6, 26, t[0]) * sm(30, 16, D[m, c])
            soft = 8
        else:
            a0 = sm(-13, 7, t[0])
            soft = 6
        a1, a2 = sm(-soft, soft, t[1]), sm(-soft, soft, t[2])
        w = np.zeros((m.sum(), len(index)))
        w[:, hb] = 1 - a0
        w[:, index[ks[0] + "L"]] = a0 * (1 - a1)
        w[:, index[ks[1] + "L"]] += a0 * a1 * (1 - a2)
        w[:, index[ks[2] + "L"]] += a0 * a1 * a2
        W[m] = w
    return W


def bake_hand(R, k, female, targets, index):
    """Beide Hände in der Ruhelage, je Zielzahl ein Teil (Felder wie people_refine.finish)."""
    key = bool(female)
    if key not in _FINE:
        _FINE[key] = sculpt(hand_sdf(female), (-24, -96, -62), (196, 34, 100), 1.5)
    p, t, n = _FINE[key]
    # hinten offen: der Stumpf steckt im Ärmel
    w0, bones = rest_bones(R)
    out = []
    q, tr = p, t
    for goal in targets:
        q, tr = decimate(q, tr, goal, lambda x: 1.0 + 1.0 * (x[:, 0] > 95) + 0.6 * (x[:, 2] > 40), 6 if q is p else 0)
        i = nearest(p, q)
        nq = n[i]
        W = weights(q, bones, index)
        pts = [finger_points(f)[0] for f in FINGERS]
        # Knöchel und Kuppen rötlich, Nägel heller und glatt (Lippen-Kanal bleibt 0)
        warm = np.zeros(len(q))
        nail = np.zeros(len(q))
        for a in pts:
            for j, c in ((0, a[0]), (1, a[1]), (2, a[2])):
                warm = np.maximum(warm, 0.55 * np.exp(-((np.linalg.norm(q - c - [0, 6, 0], axis=1) / 10) ** 2)))
            warm = np.maximum(warm, 0.45 * np.exp(-((np.linalg.norm(q - a[3], axis=1) / 11) ** 2)))
            nail = np.maximum(nail, (np.linalg.norm((q - a[3] + [6, -6, 0]) / [7, 3.5, 6], axis=1) < 1) * (nq[:, 1] > 0.6))
        warm = np.maximum(warm, 0.35 * (nq[:, 1] < -0.4))
        shade = 1.0 - 0.16 * np.exp(-((q[:, 0] - 128) / 14) ** 2) * (np.abs(nq[:, 2]) > 0.75) + 0.0 * nail
        L = dict(pos=q * 0.001 * k + w0, nrm=nq, slot=np.zeros(len(q), int), idx=tr, w=W, shade=shade, au=np.zeros(len(q)), av=1 - warm, det=np.zeros(len(q)))
        swap = [index[b[:-1] + ("R" if b.endswith(".L") else "L")] if b.endswith((".L", ".R")) else index[b] for b in index]
        Rr = dict(L, pos=L["pos"] * [-1, 1, 1], nrm=nq * [-1, 1, 1], idx=tr[:, ::-1] + len(q), w=W[:, swap])
        out.append({c: np.concatenate([L[c], Rr[c]]) for c in L})
    return out


# --- Schuhe -------------------------------------------------------------------------------------------------------------------


def shoe_outline(z, kind):
    """Halbe Breite und seitlicher Versatz der Sohle (mm) über der Länge z (Ferse -103 .. Spitze 190), linker Fuß, +x außen"""
    zz = [-104, -96, -80, -40, 0, 45, 95, 135, 165, 182, 191]
    w = [6, 21, 31, 32.5, 33.5, 39, 46.5, 44, 34, 19, 5]
    o = [0, 0, 0, 1, 2.5, 3, 1, -3, -7, -9, -10]
    if kind == "dress":
        zz = [-102, -94, -78, -40, 0, 45, 95, 140, 175, 198, 210]
        w = [6, 19, 28.5, 29, 29.5, 35, 41, 36, 24, 12, 4]
    if kind == "boots":
        w = [v + 2.5 for v in w]
    return np.interp(z, zz, w), np.interp(z, zz, o)


def shoe_top(z, kind):
    zz = [-104, -80, -40, 0, 30, 60, 100, 140, 175, 191]
    h = [62, 82, 86, 90, 88, 74, 58, 49, 41, 30]
    if kind == "dress":
        zz = [-102, -80, -40, 0, 35, 70, 110, 150, 190, 210]
        h = [58, 74, 76, 80, 76, 60, 48, 41, 32, 22]
    if kind in ("boots",):
        h = [v + 6 for v in h]
    return np.interp(z, zz, h)


def upper_sdf(kind):
    def f(p):
        x, y, z = p.T
        w, o = shoe_outline(np.clip(z, -104, 210 if kind == "dress" else 191), kind)
        h = shoe_top(z, kind)
        t = np.clip((y - 16) / np.maximum(h - 16, 1), 0, 1.4)
        # Querschnitt: unten steil, oben rund über den Spann; die Innenseite steigt höher
        prof = np.sqrt(np.maximum(1 - np.clip(t, 0, 1) ** 2.6, 0.0))
        dx = np.abs(x - o * (1 - 0.6 * t)) - w * (0.30 + 0.70 * prof) + 1.0
        d = np.maximum(dx * 0.75, (y - h) * 0.7)
        d = np.maximum(d, 14 - y)
        d = np.maximum(d, np.maximum(-103 - z, z - (209 if kind == "dress" else 190)))
        # Einstieg
        hole = ell(p, (0, 96, -44), (27, 36, 42))
        if kind in ("sneakers", "dress"):
            d = ss(d, hole, 6)
            # Fersenkappe zieht hoch, gepolsterter Rand
            if kind == "sneakers":
                d = su(d, np.hypot(np.hypot(x / 29.0, (z + 44) / 46.0) * 34 - 34, y - 80 + 0.10 * (z + 44)) - 5.2, 6)
        if kind == "sneakers":
            # Zunge und die beiden Ösenleisten
            d = su(d, ell(p, (0, 88, 6), (19, 15, 8), rot(-32, 0, 0)), 4)
            d = ss(d, ell(p, (1, 88, 42), (8.5, 13, 34), rot(26, 0, 0)), 3)
            d = su(d, ell(p, (1, 70, 43), (9, 8, 36), rot(24, 0, 0)), 2)
            d = d - 1.0 * np.exp(-((z - 142 + 0.006 * x * x) / 3.0) ** 2) * (y > 26) - 0.8 * (np.exp(-(((np.abs(x) - 26) + (z - 20) * 0.10) / 4.0) ** 2)) * (z > -60) * (z < 95)
        if kind == "dress":
            d = d - 1.0 * np.exp(-((z - 118 + 0.008 * x * x) / 2.6) ** 2) * (y > 22)          # Kappennaht
            d = ss(d, ell(p, (0, 84, 34), (5, 12, 26), rot(24, 0, 0)), 3)
        if kind in ("boots", "hightop"):
            top = 190 if kind == "boots" else 152
            r = np.interp(y, [60, 90, 120, top], [44, 41, 38, 40 if kind == "boots" else 39])
            sh = (np.hypot(x / 1.02, (z + 34) / 1.10) - r) * 0.85
            sh = np.maximum(sh, np.maximum(56 - y, y - top))
            roll = np.hypot(np.hypot(x / 1.02, (z + 34) / 1.10) - (39 if kind == "boots" else 38), y - top) - 4.4
            d = su(su(d, sh, 26), roll, 4)
            d = ss(d, ell(p, (0, top + 14, -34), (30, 26, 35)), 2)
            # Falten am Knöchel
            d = d + 1.1 * np.cos(y * 0.30 + 0.02 * z) * np.exp(-((y - 104) / 24) ** 2)
        return d
    return f


def sole(kind, lv):
    """Sohle als glattes Band um den Umriss: Lauffläche, Seitenwand mit Kehle, Oberkante unter dem Oberleder."""
    long = 210 if kind == "dress" else 191
    n = (11, 5, 4)[lv]
    # Stationen dichter an Ferse und Spitze
    u = (1 - np.cos(np.linspace(0, np.pi, n))) / 2
    z = -104 + (long + 104) * u
    w, o = shoe_outline(z, kind)
    w = np.maximum(w, 7)
    zz, xx = np.concatenate([z, z[::-1]]), np.concatenate([o + w, (o - w)[::-1]])
    c = np.stack([xx, zz], 1)
    m = len(c)
    d = np.roll(c, -1, 0) - np.roll(c, 1, 0)
    N = np.stack([d[:, 1], -d[:, 0]], 1)
    N /= np.linalg.norm(N, axis=1, keepdims=True)
    N *= np.sign((N * (c - [0, 40])).sum(1).mean())
    toe = 9.0 * sm(120, 195, zz) + 3.0 * sm(-85, -108, zz)
    hi = {"sneakers": 25.0, "hightop": 25.0, "boots": 24.0, "dress": 15.0}[kind] + 5.0 * sm(120, 185, zz) + 3.0 * sm(-50, -95, zz)
    heel = 8.0 * sm(-34, -28, zz) * sm(75, 25, zz) if kind in ("dress", "boots") else 0.0 * zz
    e = 3.0 if kind == "dress" else (5.5 if kind == "boots" else 4.5)
    #        (Höhe 0 unten .. 1 oben, Überstand, Neigung der Normale, Schatten)
    rows = [(0.0, e - 1.5, -0.9, 0.78), (0.18, e, -0.1, 0.90), (0.88, e, 0.35, 1.0), (1.03, -6.0, 3.0, 0.85)]
    if lv:
        rows = [rows[0], rows[2], rows[3]] if lv == 1 else [rows[0], rows[3]]
    P, NN, S = [], [], []
    for t, off, ny, sh in rows:
        y = (toe + heel) * (1 - t) + hi * t
        q = c + N * off
        P.append(np.stack([q[:, 0], y, q[:, 1]], 1))
        v = np.stack([N[:, 0], np.full(m, ny), N[:, 1]], 1)
        NN.append(v / np.linalg.norm(v, axis=1, keepdims=True))
        S.append(np.full(m, sh))
    # Lauffläche
    P.append(P[0].copy())
    NN.append(np.tile([0, -1.0, 0], (m, 1)))
    S.append(np.full(m, 0.6))
    k = len(rows)
    T = []
    for i in range(k - 1):
        for j in range(m):
            a, b = i * m + j, i * m + (j + 1) % m
            T += [(a, b, b + m), (a, b + m, a + m)]
    g = k * m
    for j in range(n - 1):
        a, b, c_, d_ = g + j, g + j + 1, g + m - 2 - j, g + m - 1 - j
        T += [(a, b, c_), (a, c_, d_)]
    P, NN, T = np.concatenate(P), np.concatenate(NN), np.array(T)
    fn = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]])
    flip = (fn * (NN[T[:, 0]] + NN[T[:, 1]] + NN[T[:, 2]])).sum(1) < 0
    T[flip] = T[flip][:, ::-1]
    return P, T, NN, np.concatenate(S)


def tube(path, r, sides=4, flat=0.6):
    P = np.asarray(path, float)
    T = np.gradient(P, axis=0)
    T /= np.linalg.norm(T, axis=1, keepdims=True)
    A = np.array([0, 1.0, 0]) - T * T[:, 1:2]
    A /= np.maximum(np.linalg.norm(A, axis=1, keepdims=True), 1e-9)
    B = np.cross(T, A)
    w = np.arange(sides) * 2 * np.pi / sides + np.pi / 4
    D = A[:, None] * np.sin(w)[None, :, None] * flat + B[:, None] * np.cos(w)[None, :, None]
    Q = (P[:, None] + D * r).reshape(-1, 3)
    t = []
    for i in range(len(P) - 1):
        for k in range(sides):
            a, b, c, d = i * sides + k, i * sides + (k + 1) % sides, (i + 1) * sides + (k + 1) % sides, (i + 1) * sides + k
            t += [(a, b, c), (a, c, d)]
    t = np.array(t)
    N = D.reshape(-1, 3) / np.linalg.norm(D.reshape(-1, 3), axis=1, keepdims=True)
    fn = np.cross(Q[t[:, 1]] - Q[t[:, 0]], Q[t[:, 2]] - Q[t[:, 0]])
    if (fn * N[t[:, 0]]).sum() < 0:
        t = t[:, ::-1]
    return Q, t, N


def surface_y(f, x, z, y0=130.0):
    """Höhe der Oberfläche über (x, z)"""
    p = np.stack([np.asarray(x, float), np.full(len(x), y0), np.asarray(z, float)], 1)
    for _ in range(60):
        p[:, 1] -= np.clip(f(p), -3, 5) * 0.8
    return p[:, 1]


def bake_shoes(kind, targets, index, slot_shoes, slot_sole, wfoot):
    up = upper_sdf(kind)
    top = {"boots": 210, "hightop": 172}.get(kind, 108)
    a = sculpt(up, (-66, 6, -122), (66, top, 222), 2.6)
    out = []
    for lv, goal in enumerate(targets):
        parts = []
        for (p, t, n), g, slot in ((a, int(goal * 0.68), slot_shoes),):
            q, tr = decimate(p, t, g, lambda x: 1.0 + 1.0 * (x[:, 1] > 60), 5)
            nq = n[nearest(p, q)]
            sh = np.where(slot == slot_shoes, 0.86 + 0.14 * sm(20, 60, q[:, 1]), 0.92 + 0 * q[:, 1])
            # Inneres des Einstiegs dunkel
            if slot == slot_shoes:
                ins = np.hypot(q[:, 0] / 30, (q[:, 2] + 40) / 40) < 1
                sh = np.where(ins & (nq[:, 1] > 0.2) & (q[:, 1] < top - 26), 0.35, sh)
            parts.append((q, tr, nq, np.full(len(q), slot), sh))
        P, t, N, sh = sole(kind, lv)
        parts.append((P, t, N, np.full(len(P), slot_sole), sh))
        if lv == 0 and kind in ("sneakers", "hightop", "boots"):
            # Schnürung: Querstege, dazu die Schleife
            zs = {"sneakers": (20, 32, 44, 56, 68), "hightop": (28, 40, 52, 64), "boots": (30, 44, 58)}[kind]
            for i, z in enumerate(zs):
                x = np.linspace(-14, 14, 4)
                zz = z + x * 0.10 * (1 if i % 2 else -1)
                y = surface_y(up, x, zz, 104.0) + np.array([0.2, 2.0, 2.0, 0.2])
                Q, t, N = tube(np.stack([x, y, zz], 1), 2.6)
                parts.append((Q, t, N, np.full(len(Q), slot_sole), np.full(len(Q), 0.98)))
            z0 = zs[0] - 5
            y0 = float(surface_y(up, np.array([0.0]), np.array([z0 * 1.0]), 104.0)[0]) + 3
            for sg in (1, -1):
                for path in ([(0, y0, z0), (sg * 12, y0 + 4, z0 + 2), (sg * 22, y0 - 5, z0 + 8), (sg * 12, y0 - 2, z0 + 11), (0, y0, z0 + 1)], [(0, y0, z0), (sg * 12, y0 - 2, z0 + 9), (sg * 19, y0 - 15, z0 + 20)]):
                    Q, t, N = tube(path, 1.7, 3)
                    parts.append((Q, t, N, np.full(len(Q), slot_sole), np.full(len(Q), 0.95)))
        if kind in ("sneakers", "dress"):
            # Socke
            ys = np.array([62, 90, 135.0]) if lv == 0 else np.array([62, 135.0])
            n = 12 if lv == 0 else 6
            w = np.arange(n) * 2 * np.pi / n
            rx, rz = np.interp(ys, [62, 90, 135], [31, 35, 42]), np.interp(ys, [62, 90, 135], [40, 40, 44])
            Q = np.array([[(rx[i] * np.cos(c), y, -36 + rz[i] * np.sin(c)) for c in w] for i, y in enumerate(ys)]).reshape(-1, 3)
            N = np.array([[(np.cos(c), 0, np.sin(c)) for c in w] for _ in ys]).reshape(-1, 3)
            t = []
            for i in range(len(ys) - 1):
                for k in range(n):
                    e, f, g_, h = i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k
                    t += [(e, g_, f), (e, h, g_)]
            parts.append((Q, np.array(t), N, np.full(len(Q), slot_sole), np.full(len(Q), 0.80)))
        o, P, T, N, S, H = 0, [], [], [], [], []
        for sg in (1, -1):
            for q, t, n, s, h in parts:
                P.append(q * [sg, 1, 1] * 0.001 + [sg * 0.089, 0, 0])
                T.append((t if sg > 0 else t[:, ::-1]) + o)
                N.append(n * [sg, 1, 1])
                S.append(s)
                H.append(h)
                o += len(q)
        P = np.concatenate(P)
        out.append(dict(pos=P, nrm=np.concatenate(N), slot=np.concatenate(S), shade=np.concatenate(H), idx=np.concatenate(T), w=wfoot(P), au=np.zeros(o), av=np.ones(o), det=np.zeros(o)))
    return out
