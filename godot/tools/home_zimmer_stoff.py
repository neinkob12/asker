"""Stoff für das Zimmer der eigenen Wohnung (Auftrag 67, docs/wohnung.md): kleine Stoffrechnung in numpy, dazu Kissen, Kleider und Hüllen.

`Tuch` ist ein Netz aus Punkten mit festen Kantenlängen: Es fällt, faltet sich, liegt auf und stößt an sich selbst an. So entstehen echte Falten
statt gemalter. Alles fest gewürfelt (`seed`), fertige Rechnungen liegen im Temp-Ordner (Schlüssel = dieses Skript und die Angaben).
"""
import hashlib
import math
import os
import pickle
import tempfile

import numpy as np
from scipy.spatial import Delaunay, cKDTree

from shopkit import Shop, mix, rot, seed, srgb  # noqa: F401

HERE = open(__file__, "rb").read()


def gemerkt(name, fn, *key):
    """Fertige Rechnung wiederverwenden, solange Skript und Angaben gleich sind."""
    h = hashlib.sha1(HERE + repr((name, key)).encode()).hexdigest()
    path = os.path.join(tempfile.gettempdir(), "zimmer_stoff_%s.pickle" % h)
    if os.path.exists(path):
        with open(path, "rb") as f:
            return pickle.load(f)
    out = fn()
    with open(path + ".%d" % os.getpid(), "wb") as f:
        pickle.dump(out, f)
    os.replace(path + ".%d" % os.getpid(), path)
    return out


def normals(pos, tri):
    """Weiche Normalen, nach Fläche gewichtet."""
    g = np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]])
    n = np.zeros_like(pos)
    for k in range(3):
        for a in range(3):
            n[:, a] += np.bincount(tri[:, k], g[:, a], len(pos))
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


def welle(p, f, key, oct=3):
    """Glattes Rauschen um 0 (etwa -1 bis 1) an Punkten (n, k), `f` Wellen je Meter."""
    r, out = seed(key), np.zeros(len(p))
    for o in range(oct):
        for _ in range(4):
            v = r.normal(size=p.shape[1])
            out += 0.6 ** o * np.sin(p @ (v / np.linalg.norm(v)) * f * 1.8 ** o * 6.28 + r.uniform(0, 6.28))
    return out / 3.5


def gitter(nu, nv):
    """(n, 2) Lagen 0 bis 1 und Dreiecke eines Gitters, Diagonalen im Wechsel."""
    u, v = np.meshgrid(np.linspace(0, 1, nu), np.linspace(0, 1, nv))
    tri = []
    for j in range(nv - 1):
        for i in range(nu - 1):
            a = j * nu + i
            q = (a, a + 1, a + nu + 1, a + nu)
            tri += [(q[0], q[1], q[2]), (q[0], q[2], q[3])] if (i + j) % 2 else [(q[0], q[1], q[3]), (q[1], q[2], q[3])]
    return np.column_stack([u.ravel(), v.ravel()]), np.array(tri)


def schnitt(poly, step):
    """Dreiecksnetz eines Umrisses (shapely): Punkte (n, 2) und Dreiecke. Rand genau auf dem Umriss."""
    from shapely import contains_xy
    b = poly.exterior
    m = max(int(b.length / step), 8)
    rand = [b.interpolate(k * b.length / m) for k in range(m)]
    pts = [(q.x, q.y) for q in rand] + [c for c in list(b.coords)[:-1]]
    x0, y0, x1, y1 = poly.bounds
    ins = poly.buffer(-step * 0.55)
    h = step * 0.9
    for j, y in enumerate(np.arange(y0, y1 + h, h)):
        x = np.arange(x0 + (j % 2) * step / 2, x1 + step, step)
        pts += [(a, y) for a in x[contains_xy(ins, x, np.full(len(x), y))]]
    pts = np.array(pts)
    keep = [0]
    tree = cKDTree(pts)
    near = tree.query_pairs(step * 0.35)
    weg = {max(p) for p in near}
    keep = [i for i in range(len(pts)) if i not in weg]
    pts = pts[keep]
    t = Delaunay(pts).simplices
    c = pts[t].mean(axis=1)
    t = t[contains_xy(poly.buffer(1e-6), c[:, 0], c[:, 1])]
    a, b2, d = pts[t[:, 0]], pts[t[:, 1]], pts[t[:, 2]]
    flip = ((b2 - a)[:, 0] * (d - a)[:, 1] - (b2 - a)[:, 1] * (d - a)[:, 0]) < 0
    t[flip] = t[flip][:, [0, 2, 1]]
    return pts, t


class Tuch:
    """Netz mit festen Kanten. `rest` = flache Lage (n, 2), `x` = Lage im Raum. `gegen(p)` gibt (neue Punkte, berührt) zurück."""

    def __init__(self, rest, tri, x, dick=0.008, biege=0.25, dehn=0.9, merkt=0.0):
        self.rest, self.tri, self.x, self.dick = np.asarray(rest, float), np.asarray(tri), np.asarray(x, float).copy(), dick
        n = len(self.x)
        e = np.sort(np.concatenate([self.tri[:, [0, 1]], self.tri[:, [1, 2]], self.tri[:, [2, 0]]]), axis=1)
        o = np.concatenate([self.tri[:, 2], self.tri[:, 0], self.tri[:, 1]])
        uq, inv = np.unique(e, axis=0, return_inverse=True)
        inv = inv.reshape(-1)
        order = np.argsort(inv, kind="stable")
        s = inv[order]
        same = np.nonzero(s[1:] == s[:-1])[0]
        bend = np.sort(np.column_stack([o[order[same]], o[order[same + 1]]]), axis=1)
        cnt = np.bincount(inv)
        self.rand = np.unique(uq[cnt == 1])
        self.i = np.concatenate([uq[:, 0], bend[:, 0]])
        self.j = np.concatenate([uq[:, 1], bend[:, 1]])
        self.len = np.linalg.norm(self.rest[self.i] - self.rest[self.j], axis=1)
        nb = len(uq)                                            # `merkt` = so viel vom Knick der Anfangslage bleibt als Knitterfalte
        jetzt = np.linalg.norm(self.x[self.i] - self.x[self.j], axis=1)
        self.len[nb:] += merkt * (np.minimum(jetzt[nb:], self.len[nb:]) - self.len[nb:])
        self.k = np.concatenate([np.full(len(uq), dehn), np.full(len(bend), biege)])
        self.w = np.maximum(np.bincount(self.i, self.k, n) + np.bincount(self.j, self.k, n), 1e-9) * 0.62
        self.v = np.zeros_like(self.x)
        self.fest = np.zeros(n, bool)
        self.pairs = np.zeros((0, 2), int)

    def _kanten(self, p):
        d = p[self.i] - p[self.j]
        ln = np.maximum(np.linalg.norm(d, axis=1), 1e-9)
        c = (d * (0.5 * self.k * (ln - self.len) / ln)[:, None])
        n = len(p)
        for a in range(3):
            q = (np.bincount(self.j, c[:, a], n) - np.bincount(self.i, c[:, a], n)) / self.w
            q[self.fest] = 0
            p[:, a] += q

    def _selbst(self, p, neu):
        if neu:
            q = cKDTree(p).query_pairs(self.dick * 1.6, output_type="ndarray")
            if len(q):
                q = q[np.linalg.norm(self.rest[q[:, 0]] - self.rest[q[:, 1]], axis=1) > self.dick * 2.4]
            self.pairs = q
        if not len(self.pairs):
            return
        i, j = self.pairs[:, 0], self.pairs[:, 1]
        d = p[i] - p[j]
        ln = np.maximum(np.linalg.norm(d, axis=1), 1e-9)
        c = d * (0.5 * np.maximum(self.dick - ln, 0) / ln)[:, None]
        n = len(p)
        m = np.maximum(np.bincount(i, minlength=n) + np.bincount(j, minlength=n), 1)
        for a in range(3):
            q = (np.bincount(i, c[:, a], n) - np.bincount(j, c[:, a], n)) / m
            q[self.fest] = 0
            p[:, a] += q

    def lauf(self, gegen, steps, its=10, dt=0.012, damp=0.985, reib=0.5, g=-9.81):
        for s in range(steps):
            self.v *= damp
            self.v[:, 1] += g * dt
            vmax = 2.2
            ln = np.linalg.norm(self.v, axis=1, keepdims=True)
            self.v *= np.minimum(1, vmax / np.maximum(ln, 1e-9))
            old = self.x
            p = self.x + self.v * dt
            p[self.fest] = old[self.fest]
            for k in range(its):
                self._kanten(p)
                self._selbst(p, k == 0)
                q, hit = gegen(p)
                q[hit] += (old[hit] - q[hit]) * reib * np.array([1, 0, 1.0])
                p = np.where(self.fest[:, None], old, q)
            self.v = (p - old) / dt
            if len(self.pairs):                                     # Stoff auf Stoff rutscht kaum
                i, j = self.pairs[:, 0], self.pairs[:, 1]
                nah = np.linalg.norm(p[i] - p[j], axis=1) < self.dick * 1.15
                i, j = i[nah], j[nah]
                m = np.maximum(np.bincount(i, minlength=len(p)) + np.bincount(j, minlength=len(p)), 1)
                dv = (self.v[j] - self.v[i]) * 0.45
                for a in range(3):
                    self.v[:, a] += (np.bincount(i, dv[:, a], len(p)) - np.bincount(j, dv[:, a], len(p))) / m
            self.x = p
        return self

    def glatt(self, k=1, f=0.35):
        """Nimmt feines Zittern heraus."""
        e = np.unique(np.sort(np.concatenate([self.tri[:, [0, 1]], self.tri[:, [1, 2]], self.tri[:, [2, 0]]]), axis=1), axis=0)
        n = len(self.x)
        m = np.bincount(e[:, 0], minlength=n) + np.bincount(e[:, 1], minlength=n)
        for _ in range(k):
            s = np.zeros_like(self.x)
            for a in range(3):
                s[:, a] = np.bincount(e[:, 0], self.x[e[:, 1], a], n) + np.bincount(e[:, 1], self.x[e[:, 0], a], n)
            self.x = self.x + (s / m[:, None] - self.x) * f
        return self


def rand_abstand(rest, rand):
    """Abstand jedes Punkts zum Rand des Tuchs (m, in der flachen Lage)."""
    return cKDTree(rest[rand]).query(rest)[0]


def haut(p, mat, x, tri, farbe, innen=None, dick=0.004, uv=None, layer=None, unten=None, saum=None):
    """Legt ein Tuch als zwei Häute an: oben `farbe`, unten `innen`. `dick` = halbe Stärke (Zahl oder je Punkt, am Rand 0 = geschlossen).
    `unten` = Maske der Dreiecke, die auch von unten gebraucht werden (spart, was aufliegt)."""
    n = normals(x, tri)
    t = np.broadcast_to(np.asarray(dick, float), (len(x),))[:, None]
    p.add(mat, x + n * t, n, tri, farbe, uv=uv, layer=layer)
    q = tri if unten is None else tri[unten]
    if len(q):
        used = np.unique(q)
        re = np.zeros(len(x), int)
        re[used] = np.arange(len(used))
        f = innen if innen is not None else farbe
        p.add(mat, (x - n * t)[used], -n[used], re[q], f if isinstance(f, str) or np.ndim(f) == 1 else np.asarray(f)[used])


def loft(p, mat, rings, farbe, zu=(False, False)):
    """Haut über geschlossene Ringe (m, n, 3), glatt; `zu` schließt Anfang und Ende."""
    g = np.asarray(rings, float)
    m, n, _ = g.shape
    a = np.arange(m - 1)[:, None] * n + np.arange(n)
    b = np.arange(m - 1)[:, None] * n + (np.arange(n) + 1) % n
    tri = np.concatenate([np.stack([a, b, b + n], -1).reshape(-1, 3), np.stack([a, b + n, a + n], -1).reshape(-1, 3)])
    pos = g.reshape(-1, 3)
    nn = normals(pos, tri)
    aus = (g - g.mean(axis=1, keepdims=True)).reshape(-1, 3)
    if np.einsum("ij,ij->", nn, aus) < 0:
        nn = -nn
    p.add(mat, pos, nn, tri, farbe)
    f1 = farbe if isinstance(farbe, str) or np.ndim(farbe) == 1 else tuple(np.asarray(farbe).mean(axis=0))
    for k, an in ((0, zu[0]), (m - 1, zu[1])):
        if an:
            q = g[k]
            c = q.mean(axis=0)
            d = c - g[1 if k == 0 else m - 2].mean(axis=0)
            p.add(mat, np.vstack([[c], q]), [d] * (n + 1), [(0, 1 + j, 1 + (j + 1) % n) for j in range(n)], f1)


def bogen(pts, n=6):
    """Glatte Kurve durch die Punkte (Catmull-Rom), `n` Stücke je Abschnitt."""
    q = np.asarray(pts, float)
    q = np.vstack([2 * q[0] - q[1], q, 2 * q[-1] - q[-2]])
    out = []
    for i in range(1, len(q) - 2):
        for k in range(n):
            t = k / n
            a, b, c, d = q[i - 1], q[i], q[i + 1], q[i + 2]
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    out.append(q[-2])
    return np.array(out)


def kissen(p, mat, w, d, h, farbe, key, at=(0, 0, 0), turn=None, delle=0.0, keder=None, n=(17, 13), uv=None, layer=None, flach=0.45):
    """Kopfkissen, liegt flach (Breite x, Tiefe z, Höhe y): gewölbt, Ecken spitz und dünn, Falten zu den Zipfeln, `delle` = Kopf lag drauf."""
    g, tri = gitter(*n)
    q = np.sin((g * 2 - 1) * math.pi / 2) * (1 - 1e-9)                    # Punkte dichter am Rand
    u, v = q[:, 0], q[:, 1]
    x = u * w / 2 * (1 - 0.075 * (1 - v * v) * np.abs(u) ** 3)
    z = v * d / 2 * (1 - 0.085 * (1 - u * u) * np.abs(v) ** 3)
    dome = ((1 - np.abs(u) ** 2.6) * (1 - np.abs(v) ** 2.6)) ** 0.55
    ecke = np.abs(u * v) ** 1.5
    r = np.hypot(u, v)
    a = np.arctan2(np.abs(v), np.abs(u))
    pts = np.column_stack([x, z])
    falten = np.sin(a * 13 + u * 2.0 + v) * np.clip(r - 0.45, 0, 1) * (1 - np.maximum(np.abs(u), np.abs(v)) ** 6) * 0.16 * (0.4 + ecke)
    lump = welle(pts, 2.4, key) * 0.09
    oben = dome * (1 + lump + falten - delle * np.exp(-((u - 0.12) ** 2 / 0.16 + (v + 0.05) ** 2 / 0.22)))
    t = np.eye(3) if turn is None else turn
    at = np.asarray(at, float)
    top = np.column_stack([x, oben * h * (1 - flach), z])
    bot = np.column_stack([x, -dome * h * flach, z])
    off = np.array([0, h * flach, 0])
    for s, sg in ((top, 1), (bot, -1)):
        nn = normals(s, tri)
        if (nn[:, 1].sum() > 0) != (sg > 0):
            nn = -nn
        kw = {} if uv is None else {"uv": np.column_stack([uv[0] + uv[2] * g[:, 0], uv[1] + uv[3] * g[:, 1]]), "layer": layer}
        p.add(mat, (s + off) @ t.T + at, nn @ t.T, tri, farbe, **kw)
    if keder is not None:                                                  # Naht rundherum
        nu, nv = n
        idx = list(range(nu)) + [nu * k + nu - 1 for k in range(1, nv)] + [nu * (nv - 1) + k for k in range(nu - 2, -1, -1)] + [nu * k for k in range(nv - 2, 0, -1)]
        path = (top[idx + idx[:1]] + off) @ t.T + at
        p.tube(mat, path, 0.0035, keder, sides=4, cap=False)


def falle(p, name, form, key, hoehen, at, dreh, step=0.03, dick=0.007, knauf=0.55, steps=170, ordnung=None):
    """Lässt ein ausgeschnittenes Kleidungsstück (shapely-Umriss, Meter) zerknüllt auf ein Höhenfeld fallen und gibt (rest, tri, x) zurück.
    `hoehen` = Hoehenfeld, es wächst mit. `knauf` = wie eng es zusammengeschoben startet."""
    def rechne():
        rest, tri = schnitt(form, step)
        rng = seed(key)
        c = rest - rest.mean(axis=0)
        a = rng.uniform(0, 3.14)
        r = np.array([(math.cos(a), -math.sin(a)), (math.sin(a), math.cos(a))])
        q = c @ r
        q[:, 0] *= knauf
        q[:, 1] *= 0.5 + knauf * 0.5
        w = welle(c, 2.6, key + "w")
        y = 0.10 + 0.075 * w + np.abs(c @ r)[:, 0] * 0.15
        q = q @ r.T
        d = np.array([(math.cos(dreh), math.sin(dreh)), (-math.sin(dreh), math.cos(dreh))])
        q = q @ d.T
        x = np.column_stack([q[:, 0] + at[0], y + hoehen.at(q[:, 0] + at[0], q[:, 1] + at[1]).max(), q[:, 1] + at[1]])
        t = Tuch(rest, tri, x, dick=dick * 1.3, biege=0.12)

        def gegen(p2):
            p2 = p2.copy()
            boden = hoehen.at(p2[:, 0], p2[:, 2]) + dick * 0.6
            hit = p2[:, 1] < boden
            p2[hit, 1] = boden[hit]
            return p2, hit
        t.lauf(gegen, steps, its=8, reib=0.35)
        t.glatt(1, 0.3)
        t.x[:, 1] = np.maximum(t.x[:, 1], hoehen.at(t.x[:, 0], t.x[:, 2]) + dick * 0.55)
        return rest, tri, t.x, np.unique(t.rand)
    rest, tri, x, rand = gemerkt(name, rechne, key, at, dreh, step, dick, knauf, steps, hoehen.kenn(), form.wkt)
    hoehen.drauf(x, tri, dick)
    return rest, tri, x, rand


class Hoehenfeld:
    """Höhe über dem Boden in einem Raster: was schon liegt."""

    def __init__(self, r=0.9, step=0.012):
        self.r, self.step, self.n = r, step, int(2 * r / step)
        self.h = np.zeros((self.n, self.n))

    def kenn(self):
        return hashlib.sha1(np.round(self.h, 5).tobytes()).hexdigest()

    def _ij(self, x, z):
        return np.clip(((x + self.r) / self.step).astype(int), 0, self.n - 1), np.clip(((z + self.r) / self.step).astype(int), 0, self.n - 1)

    def at(self, x, z):
        i, j = self._ij(x, z)
        return self.h[i, j]

    def drauf(self, x, tri, dick):
        from scipy.ndimage import gaussian_filter, maximum_filter
        neu = np.zeros_like(self.h)
        for a, b in ((1 / 3, 1 / 3), (0.6, 0.2), (0.2, 0.6), (0.2, 0.2), (0.05, 0.05), (0.9, 0.05), (0.05, 0.9), (0.48, 0.48), (0.04, 0.48), (0.48, 0.04)):
            q = x[tri[:, 0]] * (1 - a - b) + x[tri[:, 1]] * a + x[tri[:, 2]] * b
            i, j = self._ij(q[:, 0], q[:, 2])
            np.maximum.at(neu, (i, j), q[:, 1] + dick * 0.6)
        neu = maximum_filter(neu, 3)
        self.h = np.maximum(self.h, neu)
        self.h = np.maximum(self.h, gaussian_filter(self.h, 1.0))


# ------------------------------------------------------------------------------------------------ Schnittmuster (Meter, x Breite, y Länge)
def shirt():
    from shapely.geometry import Point, Polygon
    q = Polygon([(-0.26, 0), (0.26, 0), (0.25, 0.47), (0.43, 0.38), (0.48, 0.50), (0.22, 0.68), (0.09, 0.71), (-0.09, 0.71), (-0.22, 0.68), (-0.48, 0.50), (-0.43, 0.38), (-0.25, 0.47)])
    return q.difference(Point(0, 0.73).buffer(0.085))


def hoodie():
    from shapely.geometry import Polygon
    from shapely.ops import unary_union
    leib = Polygon([(-0.28, 0), (0.28, 0), (0.28, 0.48), (0.24, 0.66), (0.10, 0.70), (-0.10, 0.70), (-0.24, 0.66), (-0.28, 0.48)])
    aermel = [Polygon([(s * 0.22, 0.67), (s * 0.27, 0.46), (s * 0.62, 0.12), (s * 0.72, 0.20)]) for s in (-1, 1)]
    kapuze = Polygon([(-0.12, 0.68), (0.12, 0.68), (0.17, 0.86), (0.10, 0.99), (-0.10, 0.99), (-0.17, 0.86)])
    return unary_union([leib, kapuze] + aermel).buffer(0.012).buffer(-0.012)


def jeans():
    from shapely.geometry import Polygon
    return Polygon([(-0.21, 1.02), (0.21, 1.02), (0.25, 0.72), (0.22, 0.0), (0.05, 0.0), (0.015, 0.70), (-0.015, 0.70), (-0.05, 0.0), (-0.22, 0.0), (-0.25, 0.72)])


def socke():
    from shapely.geometry import LineString
    return LineString([(0, 0.24), (0, 0.06), (0.03, 0.01), (0.13, -0.01)]).buffer(0.042)


def stueck(p, mat, teil, farbe, innen=None, dick=0.006, naht=None, zier=None):
    """Zeichnet ein gefallenes Kleidungsstück: Rand dünn, Saum etwas dunkler, `zier(rest)` gibt (Maske, Farbe) für Aufdruck, Bund, Taschen."""
    rest, tri, x, rand = teil
    d = rand_abstand(rest, rand)
    t = dick * np.clip(d / 0.02, 0.12, 1)
    col = np.tile(srgb(farbe), (len(x), 1))
    col *= (1 + 0.05 * welle(rest, 3.0, p.name + farbe))[:, None]
    for m, c in (zier(rest) if zier else []):
        col[m] = srgb(c)
    s = d < 0.004
    col[s] = col[s] * 0.86 if naht is None else srgb(naht)
    inn = np.tile(srgb(innen or mix(farbe, "#000000", 0.18)), (len(x), 1))
    haut(p, mat, x, tri, np.clip(col, 0, 1), innen=inn, dick=t)


# ------------------------------------------------------------------------------------------------ Kleider am Bügel
def buegel(p, holz="#c49a68"):
    """Holzbügel in der x/y-Ebene, Haken hängt über der Stange bei y = 0 (Mitte der Stange), Stangenradius 12 mm."""
    p.tube("chrom", bogen([(-0.013, 0.004, 0), (-0.009, 0.0125, 0), (0.0, 0.0155, 0), (0.0145, 0.004, 0), (0.0125, -0.012, 0), (0.0, -0.026, 0), (0.0, -0.05, 0)], 3), 0.0016, "#c6cace", sides=5)
    arme = bogen([(-0.205, -0.112, 0), (-0.13, -0.078, 0), (-0.05, -0.05, 0), (0.0, -0.044, 0), (0.05, -0.05, 0), (0.13, -0.078, 0), (0.205, -0.112, 0)], 3)
    p.tube("lackholz", arme, 0.0095, holz, sides=6, flat=0.55)


def am_buegel(p, art, farbe, key, lang=0.70):
    """Shirt, Hemd, Hoodie oder Jacke am Bügel, x = Schulterbreite, Stange läuft entlang z durch (0, 0, 0)."""
    buegel(p)
    rng = seed(key)
    ph = rng.uniform(0, 6, 4)
    t = {"shirt": 0.016, "hemd": 0.018, "hoodie": 0.030, "jacke": 0.034}[art]
    mat = {"shirt": "stoff_fein", "hemd": "stoff_fein", "hoodie": "strick", "jacke": "stoff"}[art]
    prof = [(-0.052, 0.055, 0.55), (-0.060, 0.085, 0.7), (-0.078, 0.150, 0.8), (-0.112, 0.212, 0.9), (-0.17, 0.226, 1.0), (-0.32, 0.222, 1.05), (-0.48, 0.226, 1.15), (-lang + 0.05, 0.235, 1.25), (-lang, 0.232 if art != "hoodie" else 0.215, 1.05)]
    n, rings = 16, []
    for y, w, f in prof:
        ring = []
        tief = np.clip((-y - 0.10) / 0.4, 0, 1)
        for j in range(n):
            a = math.tau * j / n
            c, s = math.cos(a), math.sin(a)
            wv = tief * (0.45 * math.sin(3 * c * 2.2 + ph[0] + y * 2) + 0.35 * math.sin(c * 11 + ph[1]))
            ring.append((w * math.copysign(abs(c) ** 0.85, c), y - 0.018 * (abs(c) < 0.35) * (y > -0.07), t * f * (math.copysign(abs(s) ** 0.7, s) + wv * 0.8)))
        rings.append(ring)
    loft(p, mat, rings, farbe, (False, True))
    kurz = art == "shirt"
    for s in (-1, 1):
        w = 0.6 if art == "hemd" else 0.62
        weg = [(s * 0.200, -0.120, 0), (s * 0.232, -0.20, 0.004), (s * 0.246, -0.30, 0.010 * s)] + ([] if kurz else [(s * 0.250, -0.45, 0.012), (s * 0.238, -w, 0.016)])
        rr = [0.052, 0.058, 0.056] + ([] if kurz else [0.046, 0.034])
        b = bogen(weg, 2)
        r = np.interp(np.linspace(0, 1, len(b)), np.linspace(0, 1, len(rr)), rr)
        ringe = [[(q[0] + ra * 0.62 * math.cos(a), q[1] + 0.25 * ra * math.cos(a) * s, q[2] + ra * 0.75 * (t / 0.03) ** 0.4 * math.sin(a)) for a in np.linspace(0, math.tau, 8, endpoint=False)] for q, ra in zip(b, r)]
        loft(p, mat, ringe, mix(farbe, "#000000", 0.04), (False, True))
        if art == "hoodie":
            p.tube(mat, [(s * 0.238, -w + 0.005, 0.016), (s * 0.236, -w - 0.045, 0.016)], [0.030, 0.027], mix(farbe, "#000000", 0.2), sides=8)
    if art == "hoodie":
        loft(p, mat, [[(0.092 * k * math.cos(a), -0.075 + 0.05 * i - 0.02 * math.sin(a), -0.030 + 0.050 * k * math.sin(a) - 0.012 * i) for a in np.linspace(0, math.tau, 12, endpoint=False)] for i, k in enumerate((1.0, 1.08, 0.78))], mix(farbe, "#ffffff", 0.03), (False, True))
        p.rbox(mat, (0, -lang + 0.022, 0), (0.43, 0.045, t * 2.3), mix(farbe, "#000000", 0.2), bevel=0.012, n=1)
    elif art in ("hemd", "jacke"):
        for s in (-1, 1):
            p.rbox(mat, (s * 0.040, -0.052, t * 0.75), (0.075, 0.034, 0.007), mix(farbe, "#ffffff", 0.08), bevel=0.003, turn=rot(0, -18, s * -30))


def gelegt(p, mat, w, d, h, farbe, at, turn=None, lagen=2, key="f"):
    """Gefaltetes Teil: `lagen` weiche Schichten, vorn runder Bug, an den Seiten sieht man die Lagen. Höhe über alles `h`."""
    t0 = np.eye(3) if turn is None else turn
    at = np.asarray(at, float)
    e = h / lagen
    rng = seed(key)
    for k in range(lagen):
        c = np.array([rng.uniform(-0.004, 0.004), e * (k + 0.5), rng.uniform(-0.003, 0.003)])
        ww, dd = w - 0.006 * (k % 2), d - 0.004 * k
        nx, m = 5, 14
        rings = []
        for i in range(nx):
            x = -ww / 2 + ww * i / (nx - 1)
            y0 = 0.10 * e * math.sin(i * 2.1 + k)
            dick = e * (0.55 if i not in (0, nx - 1) else 0.42)
            rings.append([(x, y0 + dick * math.copysign(abs(math.sin(a)) ** 0.55, math.sin(a)) * (1 if math.cos(a) > -0.5 else 0.92), dd / 2 * math.copysign(abs(math.cos(a)) ** 0.28, math.cos(a))) for a in np.linspace(0, math.tau, m, endpoint=False)])
        q = np.array(rings) + c
        loft(p, mat, q @ t0.T + at, mix(farbe, "#000000", 0.05 * (k % 2)), (True, True))


def polster(p, mat, w, d, h, farbe, at=(0, 0, 0), turn=None, n=(15, 15), kante=5.0, ecke=5.0, form=None, naht=None, unten=0.35):
    """Festes Polster, liegt flach (Breite x, Tiefe z, Höhe y ab 0): Umriss als runde Ecke (`ecke`), Kante gewölbt (`kante`), `form(u, v)` hebt oder senkt."""
    g, tri = gitter(*n)
    q = np.sin((g * 2 - 1) * math.pi / 2)
    u, v = q[:, 0], q[:, 1]
    r = np.maximum((np.abs(u) ** ecke + np.abs(v) ** ecke) ** (1 / ecke), 1e-6) / np.maximum(np.maximum(np.abs(u), np.abs(v)), 1e-6)
    r = 1 + (r - 1) * np.maximum(np.abs(u), np.abs(v)) ** 2
    x, z = u / r * w / 2, v / r * d / 2
    dome = ((1 - np.abs(u) ** kante) * (1 - np.abs(v) ** kante)) ** 0.42
    f = form(u, v) if form else 0.0
    t = np.eye(3) if turn is None else turn
    at = np.asarray(at, float)
    for s, sg in ((np.column_stack([x, h * unten + dome * h * (1 - unten) + f, z]), 1), (np.column_stack([x, h * unten - dome * h * unten + f, z]), -1)):
        nn = normals(s, tri)
        if (nn[:, 1].sum() > 0) != (sg > 0):
            nn = -nn
        p.add(mat, s @ t.T + at, nn @ t.T, tri, farbe)
        if sg > 0 and naht is not None:
            nu, nv = n
            idx = list(range(nu)) + [nu * k + nu - 1 for k in range(1, nv)] + [nu * (nv - 1) + k for k in range(nu - 2, -1, -1)] + [nu * k for k in range(nv - 2, 0, -1)]
            p.tube(mat, s[idx + idx[:1]] @ t.T + at, 0.0035, naht, sides=4, cap=False)
