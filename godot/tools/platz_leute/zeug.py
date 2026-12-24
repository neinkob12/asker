"""Vorzeige-Platz, Leute: was man über der Kleidung trägt, im Code gebaut: Schutzweste, Koppel, Schürze, Warnstreifen, Aufschrift, Mützen, Helme,
Schal, Rucksack, Umhängetasche. Alles tastet mit Strahlen den angezogenen Körper ab und sitzt deshalb auf jeder Figur.

Alle Teile einer Person sind eine Fläche („zeug“) mit einem gemeinsamen Bild (`atlas`, 4 x 4 Kacheln). Je Punkt: COLOR.g färben, COLOR.b mit der
zweiten Farbe, COLOR.a Rauheit. Haltung: hängende Arme, y nach oben, z nach vorn; Winkel 0 = vorn, positiv = nach links (+x).
"""
import math

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import mh

CELL = {"weste_vorn": (0, 0), "weste_hinten": (1, 0), "rettung": (2, 0), "feuerwehr": (3, 0),
        "gurt": (0, 1), "tuch": (1, 1), "strick": (2, 1), "leder": (3, 1),
        "glatt": (0, 2), "schwarz": (1, 2), "metall": (2, 2), "silber": (3, 2),
        "filz": (0, 3), "gelb": (1, 3), "sohle": (2, 3), "rot": (3, 3)}
ROUGH = {"leder": 0.55, "glatt": 0.35, "schwarz": 0.30, "metall": 0.35, "silber": 0.40, "gelb": 0.55}
D = math.radians


def rounded(w, h, d, n=5, p=4.0):
    """Abgerundeter Quader (Superellipsoid) als Kugelnetz: (Punkte, Dreiecke, UV)."""
    U, V = 4 * n, 2 * n
    P, T, Q = [], [], []
    for j in range(V + 1):
        b = -math.pi / 2 + math.pi * j / V
        for i in range(U + 1):
            a = 2 * math.pi * i / U
            q = np.array([math.cos(b) * math.sin(a), math.sin(b), math.cos(b) * math.cos(a)])
            q = q / (np.abs(q) ** p).sum() ** (1 / p)
            P.append(q * [w / 2, h / 2, d / 2])
            Q.append([(q[0] * 0.5 + 0.5) * 0.9, (0.5 - q[1] * 0.5) * 0.9])
    for j in range(V):
        for i in range(U):
            k = j * (U + 1) + i
            T += [(k, k + 1, k + U + 1), (k + 1, k + U + 2, k + U + 1)]
    return np.array(P), np.array(T), np.array(Q)


class Zeug:
    def __init__(self, J, v, t, w, kopf_v, kopf_t, eye_y):
        """J: Gelenke in der hängenden Haltung; v, t, w: Haut und Kleidung zusammen; kopf_*: Kopfhaut."""
        self.J, self.v, self.t, self.w, self.eye_y = J, v, t, w, eye_y
        self.out = dict(v=[], n=[], uv=[], t=[], w=[], col=[])
        self.n = 0
        self.head = BVHTree.FromPolygons([Vector(p) for p in kopf_v], [tuple(int(i) for i in q) for q in kopf_t])
        self.hc = np.array([0.0, eye_y + 0.02, (kopf_v[:, 2].max() + kopf_v[:, 2].min()) / 2 - 0.008])
        self.rim = None
        self.trees = {}
        self.zc = (J["hips"][2] + J["neck"][2]) / 2
        self.rows = np.arange(J["shin.L"][1], J["neck"][1] + 0.02, 0.02)
        self.ang = np.linspace(-math.pi, math.pi, 73)[:-1]
        self.R = self._torso()

    def tree(self, *bones):
        if bones not in self.trees:
            s = self.w[:, [mh.BI["DEF-" + b] for b in bones]].sum(1)
            t = self.t[(s[self.t] > 0.5).all(1)]
            self.trees[bones] = BVHTree.FromPolygons([Vector(p) for p in self.v], [tuple(int(i) for i in q) for q in t])
        return self.trees[bones]

    def _torso(self):
        tr = self.tree("hips", "spine.001", "spine.002", "spine.003", "thigh.L", "thigh.R", "neck", "shoulder.L", "shoulder.R")
        R = np.full((len(self.rows), len(self.ang)), np.nan)
        for i, y in enumerate(self.rows):
            for j, a in enumerate(self.ang):
                d = np.array([math.sin(a), 0, math.cos(a)])
                h = tr.ray_cast(Vector(np.array([0, y, self.zc]) + d * 0.6), Vector(-d), 0.6)
                if h[0] is not None:
                    R[i, j] = 0.6 - h[3]
            ok = np.nonzero(~np.isnan(R[i]))[0]
            if len(ok):
                R[i] = np.interp(np.arange(len(self.ang)), ok, R[i][ok], period=len(self.ang))
        for i in range(len(R)):
            if np.isnan(R[i]).any():
                R[i] = R[i - 1] if i else 0.12
        # Stoff spannt über Mulden: Maximum mit dem geglätteten Umfang
        k = np.array([1, 2, 3, 2, 1.0]) / 9
        S = sum(np.roll(R, q - 2, 1) * k[q] for q in range(5))
        return np.maximum(S, R * 0.985)

    def rad(self, y, a, hang=False):
        """Abstand der Kleidung von der Körperachse in Höhe y, Winkel a. `hang`: unterhalb der Hüfte fällt es senkrecht."""
        f = (y - self.rows[0]) / 0.02
        i = int(np.clip(f, 0, len(self.rows) - 2))
        f = np.clip(f - i, 0, 1)
        g = ((a + math.pi) / (2 * math.pi) * len(self.ang)) % len(self.ang)
        j = int(g)
        g -= j
        k = (j + 1) % len(self.ang)
        q = lambda r: r[j] * (1 - g) + r[k] * g
        r = q(self.R[i]) * (1 - f) + q(self.R[i + 1]) * f
        if hang:
            for yy in np.arange(y, self.J["hips"][1] + 0.05, 0.04):
                r = max(r, self.rad(yy, a) - 0.05 * (yy - y))
        return r

    def at(self, y, a, off, hang=False):
        r = self.rad(y, a, hang) + off
        return np.array([math.sin(a) * r, y, self.zc + math.cos(a) * r])

    # --- Grundformen
    def add(self, p, n, uv, t, cell, tint=0, w=None, rough=None):
        cx, cy = CELL[cell]
        u = (np.clip(uv, 0, 1) * 0.94 + 0.03 + [cx, cy]) / 4
        self.out["v"].append(p)
        self.out["n"].append(n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9))
        self.out["uv"].append(u)
        self.out["t"].append(t + self.n)
        self.out["w"].append(self.weigh(p) if w is None else w)
        c = np.ones((len(p), 4))
        c[:, 1], c[:, 2], c[:, 3] = tint > 0, tint == 2, rough or ROUGH.get(cell, 0.88)
        self.out["col"].append(c)
        self.n += len(p)

    def weigh(self, p):
        """Knochen vom Rumpf in der Nähe (Arme ausgenommen)."""
        bones = [mh.BI["DEF-" + b] for b in ("hips", "spine.001", "spine.002", "spine.003", "neck", "thigh.L", "thigh.R")]
        if not hasattr(self, "_near"):
            from scipy.spatial import cKDTree
            ix = np.nonzero(self.w[:, bones].sum(1) > 0.75)[0]
            self._near = (cKDTree(self.v[ix]), ix)
        _, k = self._near[0].query(p, 6)
        q = np.zeros((len(p), self.w.shape[1]))
        q[:, bones] = self.w[self._near[1][k]][:, :, bones].mean(1)
        return q / q.sum(1, keepdims=True)

    def only(self, n, **b):
        w = np.zeros((n, self.w.shape[1]))
        for k, x in b.items():
            w[:, mh.BI["DEF-" + k.replace("__", ".").replace("_L", ".L").replace("_R", ".R")]] = x
        return w

    def sheet(self, G, cell, tint=0, thick=0.008, uv=None, w=None, closed=False, center=None):
        """Gitter von Punkten (Zeilen von unten nach oben) als Blatt mit umgeschlagenem Rand."""
        G = np.asarray(G, float)
        m, k = G.shape[:2]
        du = np.gradient(G, axis=1)
        if closed:
            du[:, 0] = du[:, -1] = G[:, 1] - G[:, -2]
        N = np.cross(du, np.gradient(G, axis=0))
        N /= np.maximum(np.linalg.norm(N, axis=2, keepdims=True), 1e-9)
        c = np.array([0, G[..., 1].mean(), self.zc]) if center is None else center
        if (N * (G - c)).sum() < 0:
            N = -N
        U = np.stack(np.meshgrid(np.linspace(0, 1, k), np.linspace(1, 0, m)), -1) if uv is None else uv
        P, NN, UU = [G.reshape(-1, 3)], [N.reshape(-1, 3)], [U.reshape(-1, 2)]
        T = []
        for i in range(m - 1):
            for j in range(k - 1):
                a, b, d, e = i * k + j, i * k + j + 1, (i + 1) * k + j, (i + 1) * k + j + 1
                T += [(a, b, d), (b, e, d)]
        base = m * k
        rand = [(np.s_[0, :], -1, 0), (np.s_[m - 1, :], 1, 0)] + ([] if closed else [(np.s_[:, 0], -1, 1), (np.s_[:, k - 1], 1, 1)])
        for s, sg, ax in rand:
            q, nq, uq = G[s], N[s], U[s]
            out = np.gradient(G, axis=ax)[s] * sg
            out /= np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-9)
            L = len(q)
            P += [q, q - nq * thick + out * thick * 0.2]
            NN += [nq * 0.5 + out, out]
            UU += [uq, uq]
            for j in range(L - 1):
                T += [(base + j, base + j + 1, base + L + j), (base + j + 1, base + L + j + 1, base + L + j)]
            base += 2 * L
        P = np.concatenate(P)
        self.add(P, np.concatenate(NN), np.concatenate(UU), np.array(T), cell, tint, None if w is None else w(P))

    def pad(self, a0, a1, y0, y1, off, cell, tint=0, thick=0.01, hang=False, top=None, w=None, size=None, step=0.03):
        """Stück auf dem Rumpf zwischen zwei Winkeln (Grad) und zwei Höhen. `top` engt es nach oben ein (Faktor)."""
        full = abs(a1 - a0) >= 359.9
        m = max(2, int((y1 - y0) / step) + 1)
        k = max(3, int(abs(a1 - a0) / 7) + 1)
        mid = (a0 + a1) / 2
        G = []
        for i in range(m):
            s = i / (m - 1)
            f = 1.0 if top is None else top(s)
            G.append([self.at(y0 + (y1 - y0) * s, D(mid + (a0 + (a1 - a0) * j / (k - 1) - mid) * f), off, hang) for j in range(k)])
        uv = None
        if size:                     # Bild in echter Größe (m je Kachel) statt gestreckt
            uv = np.stack(np.meshgrid(np.linspace(0, min(1, D(abs(a1 - a0)) * 0.16 / size), k), np.linspace(min(1, (y1 - y0) / size), 0, m)), -1)
        self.sheet(G, cell, tint, thick, uv, w, full)

    def lift(self, G, off):
        """Hebt ein Gitter überall mindestens `off` über Haut und Kleidung und füllt Zwischenreihen ein."""
        G = np.asarray(G, float)
        n = G.shape[1]
        i = np.linspace(0, n - 1, 2 * n - 1)
        k = np.minimum(i.astype(int), n - 2)
        G = G[:, k] + (G[:, k + 1] - G[:, k]) * (i - k)[None, :, None]
        tr = self.tree("hips", "spine.001", "spine.002", "spine.003", "neck", "shoulder.L", "shoulder.R", "upper_arm.L", "upper_arm.R")
        last = G.shape[1] - 1
        for step in range(5):
            for q in np.ndindex(G.shape[:2]):
                p = G[q]
                o, nn, _f, _d = tr.find_nearest(Vector(p), 0.15)
                if o is None:
                    continue
                nn = np.array(nn)
                d = float((p - np.array(o)) @ nn)
                if d < off:
                    G[q] = p + nn * (off - d)
                elif d > off + 0.004 and 1 < q[1] < last - 1:
                    G[q] = p - nn * (d - off - 0.004) * 0.7
            if step < 4:
                G[:, 1:-1] = G[:, 1:-1] * 0.5 + (G[:, :-2] + G[:, 2:]) * 0.25
        return G

    def over(self, x, yf, yb, width, off, cell, tint=0, thick=0.006):
        """Träger über die Schulter bei x: vorn von Höhe yf hinauf, hinten hinunter bis yb."""
        tr = self.tree("hips", "spine.001", "spine.002", "spine.003", "neck", "shoulder.L", "shoulder.R", "upper_arm.L", "upper_arm.R")
        top = self.J["neck"][1] - 0.10
        rows = []
        for e in (-0.5, 0.5):
            xx = x + e * width
            pts = []
            a = math.atan2(xx, 0.11)
            for y in np.linspace(yf, top, max(2, int((top - yf) / 0.04) + 1)):
                aa = math.asin(np.clip(xx / max(self.rad(y, a), 0.05), -0.95, 0.95))
                pts.append(self.at(y, aa, off))
            zf = pts[-1][2]
            back = []
            for y in np.linspace(top, yb, max(2, int((top - yb) / 0.04) + 1)):
                aa = math.pi - math.asin(np.clip(xx / max(self.rad(y, math.pi - a), 0.05), -0.95, 0.95))
                back.append(self.at(y, aa, off))
            zb = back[0][2]
            for z in np.linspace(zf, zb, 9)[1:-1]:
                h = tr.ray_cast(Vector((xx, self.J["neck"][1] + 0.12, z)), Vector((0, -1, 0)), 0.6)
                y = h[0][1] if h[0] is not None else top
                pts.append(np.array([xx, max(y + off, top), z]))
            rows.append(pts + back)
        a = np.array(rows)
        for _ in range(3):
            a[:, 1:-1] = np.maximum(a[:, 1:-1] * [1, 0, 1], 0) * 0 + a[:, 1:-1] * 0.5 + (a[:, :-2] + a[:, 2:]) * 0.25
        self.sheet(self.lift(a, off), cell, tint, thick, center=np.array([x, top - 0.10, self.zc]))

    # --- Kopf
    def crown(self, a, e):
        """Abstand der Kopfhaut vom Kopfmittelpunkt in Richtung (Winkel, Höhenwinkel)."""
        d = np.array([math.sin(a) * math.cos(e), math.sin(e), math.cos(a) * math.cos(e)])
        h = self.head.ray_cast(Vector(self.hc + d * 0.35), Vector(-d), 0.35)
        return d, (0.35 - h[3]) if h[0] is not None else 0.09

    def dome(self, rim, off, cell, tint, rows=9, seg=36, shape=None, thick=0.004, uvrep=1.0):
        """Kappe über dem Kopf. rim(a) = Höhe des Rands über den Augen, off(a, s) = Abstand vom Kopf, s 0 Rand .. 1 Scheitel."""
        G = []
        R = np.zeros((rows, seg + 1))
        E = np.zeros((rows, seg + 1))
        for j in range(seg + 1):
            a = 2 * math.pi * j / seg - math.pi
            e0 = math.atan2(self.eye_y + rim(a) - self.hc[1], 0.095)
            for i in range(rows):
                e = e0 + (math.pi / 2 - e0) * i / (rows - 1)
                E[i, j] = e
                R[i, j] = self.crown(a, e)[1]
        for _ in range(2):             # der Stoff liegt nicht in jeder Mulde
            S = R.copy()
            S[:, :-1] = (R[:, :-1] * 2 + np.roll(R[:, :-1], 1, 1) + np.roll(R[:, :-1], -1, 1)) / 4
            S[1:-1] = (S[1:-1] * 2 + S[:-2] + S[2:]) / 4
            S[:, -1] = S[:, 0]
            R = np.maximum(S, R - 0.002)
        for i in range(rows):
            row = []
            for j in range(seg + 1):
                a = 2 * math.pi * j / seg - math.pi
                e = E[i, j]
                d = np.array([math.sin(a) * math.cos(e), math.sin(e), math.cos(a) * math.cos(e)])
                p = self.hc + d * (R[i, j] + off(a, i / (rows - 1)))
                row.append(p if shape is None else shape(p, a, i / (rows - 1)))
            G.append(row)
        self.hat(rim)
        U = np.stack(np.meshgrid(np.linspace(0, 1, seg + 1), np.linspace(1, 0, rows) * uvrep), -1)
        self.sheet(G, cell, tint, thick, U, lambda p: self.only(len(p), head=1.0), True, self.hc)
        return np.array(G)

    def hat(self, rim):
        self.rim = lambda p: self.eye_y + rim(math.atan2(p[0], p[2] - self.hc[2]))

    def visor(self, G, a0, reach, drop, cell, tint, back=False, curve=0.35):
        """Schirm vorn an der untersten Reihe der Kappe."""
        row = G[0]
        ang = np.linspace(-a0, a0, 15)
        rows = []
        for s in np.linspace(0, 1, 5):
            r = []
            for a in ang:
                aa = a + (math.pi if back else 0)
                f = ((aa + math.pi) / (2 * math.pi)) % 1.0 * (len(row) - 1)
                i = int(f)
                p = row[i] + (row[min(i + 1, len(row) - 1)] - row[i]) * (f - i)
                k = math.sqrt(max(0.0, 1 - (a / a0) ** 2)) ** 0.8
                z = -1.0 if back else 1.0
                r.append(p + np.array([math.sin(aa) * 0.012 * s * k, -drop * s * k - curve * 0.05 * (a / a0) ** 2 * s + 0.004, z * reach * s * k]))
            rows.append(r)
        self.sheet(rows, cell, tint, 0.004, None, lambda p: self.only(len(p), head=1.0), center=np.array([0, -5.0, 0]))

    # --- fertige Stücke
    def cap(self, tint=1, back=False):
        """Schirmmütze."""
        rim = lambda a: 0.044 + 0.010 * math.cos(a) * (-1 if back else 1)
        G = self.dome(rim, lambda a, s: 0.012 + 0.012 * math.sin(math.pi * min(1, s * 1.15)) ** 0.8, "tuch", tint)
        self.visor(G, D(62), 0.068, 0.016, "tuch", tint, back)
        p, t, uv = rounded(0.014, 0.008, 0.014, 3, 2.2)
        q = p + G[-1].mean(0) + [0, 0.002, 0]
        self.add(q, p, uv, t, "tuch", tint, self.only(len(q), head=1.0))

    def beanie(self, tint=1):
        rim = lambda a: 0.022 + 0.022 * math.cos(a)
        self.dome(rim, lambda a, s: 0.013 + 0.005 * (s < 0.30) + 0.020 * s ** 2.5 * (0.6 - 0.8 * (1 - s) * math.cos(a)), "strick", tint, rows=11, uvrep=0.9)

    def uniform_cap(self, tint=0, cell="filz"):
        """Dienstmütze: Band, ausladender Teller, glänzender Schirm. Ohne Stern und Wappen."""
        rim = lambda a: 0.040 + 0.016 * math.cos(a)

        def form(p, a, s):
            c = self.hc
            top = c[1] + 0.112 + 0.016 * math.cos(a) * max(0.0, 1 - max(0.0, s - 0.6) / 0.4)          # vorn höher
            low = self.eye_y + rim(a)
            d = np.array([math.sin(a), 0, math.cos(a)])
            r0 = self.crown(a, math.atan2(low - c[1], 0.095))[1] * math.cos(math.atan2(low - c[1], 0.095)) + 0.010
            k = s * 10
            if k <= 3:
                r, y = r0, low + 0.038 * k / 3
            elif k <= 6:
                f = (k - 3) / 3
                r, y = r0 + 0.030 * math.sin(f * math.pi / 2), low + 0.038 + (top - 0.012 - low - 0.038) * f ** 1.4
            else:
                f = (k - 6) / 4
                r, y = (r0 + 0.030) * math.cos(f * math.pi / 2) ** 0.7, top - 0.012 + 0.012 * math.sin(f * math.pi / 2)
            return np.array([c[0], y, c[2]]) + d * r
        G = self.dome(rim, lambda a, s: 0.0, cell, tint, rows=11, shape=form)
        self.visor(G, D(58), 0.050, 0.030, "schwarz", 0)
        self.sheet([G[0] + (G[0] - self.hc) * [0.02, 0, 0.02] + [0, 0.004, 0], G[3] * 0.72 + G[0] * 0.28 + (G[0] - self.hc) * [0.02, 0, 0.02]], "silber" if tint == 0 else "schwarz", 0, 0.001,
                   w=lambda p: self.only(len(p), head=1.0), closed=True, center=self.hc)

    def helmet(self, fire=True, tint=1):
        low = 0.012 if fire else 0.048
        rim = lambda a: low + (0.050 if fire else 0.012) * max(0, math.cos(a)) ** 0.7
        G = self.dome(rim, lambda a, s: 0.022 + 0.014 * math.sin(math.pi * s * 0.5), "glatt", tint, rows=10, thick=0.006)
        self.visor(G, D(75), 0.040, 0.008, "schwarz" if fire else "glatt", 0 if fire else tint)
        c = [G[i][len(G[0]) // 2] for i in range(1, 10)] + [G[i][0] for i in range(9, 1, -1)]          # Kamm von vorn nach hinten
        c = np.array(c)
        up = (c - self.hc) / np.linalg.norm(c - self.hc, axis=1, keepdims=True) * 0.008
        self.sheet([c + up + [-0.017, 0, 0], c + up * 1.3, c + up + [0.017, 0, 0]], "gelb" if fire else "glatt", 0 if fire else tint, 0.008, w=lambda p: self.only(len(p), head=1.0), center=self.hc)

    def straps_rows(self):
        J = self.J
        return J["hips"][1], J["neck"][1], J["upper_arm.L"][1]

    def vest(self):
        hip, neck, arm = self.straps_rows()
        y0, y1 = hip + 0.13, arm - 0.005
        slim = lambda s: 1.0 if s < 0.62 else 1.0 - 0.36 * min(1, (s - 0.62) / 0.16)
        self.pad(-60, 60, y0, y1, 0.020, "weste_vorn", 0, 0.018, top=slim)
        self.pad(120, 240, y0, y1 + 0.02, 0.020, "weste_hinten", 0, 0.018, top=slim)
        for s in (-1, 1):
            self.pad(90 - 34 if s > 0 else -90 - 34, 90 + 34 if s > 0 else -90 + 34, y0 + 0.02, y0 + 0.17, 0.013, "gurt", 0, 0.012, size=0.4)
            self.over(0.078 * s, y1 - 0.05, y1 - 0.05, 0.050, 0.016, "gurt")
        for a, b, h, o in ((-46, -24, 0.115, 0.050), (-20, 2, 0.115, 0.050), (12, 44, 0.10, 0.044)):          # Taschen unten
            self.pad(a, b, y0 + 0.025, y0 + 0.025 + h, o, "gurt", 0, 0.032, size=0.4)
            self.pad(a - 1, b + 1, y0 + 0.02 + h * 0.62, y0 + 0.032 + h, o + 0.005, "gurt", 0, 0.012, size=0.4)
        self.pad(26, 40, y1 - 0.15, y1 - 0.04, 0.050, "schwarz", 0, 0.032)                                       # Funkgerät
        p, t, uv = rounded(0.010, 0.09, 0.010, 3, 3)
        self.add(p + self.at(y1 + 0.0, D(28), 0.040), p, uv, t, "schwarz", 0, self.only(len(p), spine__003=1.0))

    def belt(self, pouches=True, cell="leder"):
        y = self.J["hips"][1] + 0.055
        self.pad(-180, 180, y, y + 0.045, 0.010, cell, 0, 0.006)
        self.pad(-7, 7, y - 0.002, y + 0.047, 0.015, "schwarz", 0, 0.008)
        if pouches:
            for a, b, h in ((36, 52, 0.09), (64, 84, 0.11), (-58, -40, 0.10), (-150, -128, 0.12), (140, 158, 0.09)):
                self.pad(a, b, y + 0.035 - h, y + 0.05, 0.040, cell, 0, 0.032)

    def fall(self, p):
        """Gewichte für das, was vor den Oberschenkeln hängt: teils Hüfte, teils das Bein der Seite."""
        w = self.weigh(p)
        hip = self.J["thigh.L"][1]
        k = np.clip((hip + 0.04 - p[:, 1]) / 0.16, 0, 1)[:, None]
        s = np.clip(0.5 + p[:, 0] / 0.16, 0, 1)
        q = np.zeros_like(w)
        q[:, mh.BI["DEF-hips"]] = 0.40
        q[:, mh.BI["DEF-thigh.L"]] = 0.60 * s
        q[:, mh.BI["DEF-thigh.R"]] = 0.60 * (1 - s)
        return w * (1 - k) + q * k

    def apron(self, bib=True, tint=1):
        hip, neck, arm = self.straps_rows()
        y = hip + 0.075
        self.pad(-82, 82, self.J["shin.L"][1] + 0.12, y + 0.02, 0.022, "tuch", tint, 0.004, hang=True, w=self.fall, step=0.045, size=0.8)
        self.pad(-180, 180, y - 0.005, y + 0.020, 0.024, "tuch", 2, 0.004, size=0.8)
        self.pad(-40, -8, y - 0.17, y - 0.05, 0.030, "tuch", tint, 0.005, size=0.8, hang=True, w=self.fall)
        self.pad(8, 40, y - 0.17, y - 0.05, 0.030, "tuch", tint, 0.005, size=0.8, hang=True, w=self.fall)
        if bib:
            y1 = arm - 0.10
            self.pad(-48, 48, y, y1, 0.016, "tuch", tint, 0.004, top=lambda s: 1.0 - 0.26 * s, size=0.8)
            for s in (-1, 1):
                self.over(0.080 * s, y1 - 0.02, y + 0.01, 0.024, 0.014, "tuch", 2, 0.004)
                self.pad(*sorted((s * 30, s * 38)), y1 - 0.035, y1 - 0.012, 0.021, "metall", 0, 0.004)

    def decal(self, coat, fields, uvof, cell, off=0.0022):
        """Aufnäher: schneidet aus dem Stoffnetz `coat` heraus, was in allen Feldern (Wert je Punkt, von, bis) liegt, und hebt es knapp an.
        So liegt ein Streifen auch auf Falten an."""
        v, t, w = self.coats[coat]
        n = np.zeros_like(v)
        cr = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
        for k in range(3):
            np.add.at(n, t[:, k], cr)
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        F = np.stack([f[0] for f in fields], 1)
        lo, hi = np.array([f[1] for f in fields]), np.array([f[2] for f in fields])
        ok = ~((F[t] < lo).all(1).any(1) | (F[t] > hi).all(1).any(1))
        A = np.concatenate([v, n, w, F], 1)
        P, T = [], []
        base = 0
        nf = 6 + w.shape[1]
        for q in t[ok]:
            poly = [A[i] for i in q]
            for k in range(len(fields)):
                for sg, lim in ((1, lo[k]), (-1, -hi[k])):
                    out = []
                    for i in range(len(poly)):
                        a, b = poly[i], poly[(i + 1) % len(poly)]
                        da, db = sg * a[nf + k] - lim, sg * b[nf + k] - lim
                        if da >= 0:
                            out.append(a)
                        if (da >= 0) != (db >= 0):
                            out.append(a + (b - a) * (da / (da - db)))
                    poly = out
                    if len(poly) < 3:
                        break
                if len(poly) < 3:
                    break
            if len(poly) < 3:
                continue
            P += poly
            T += [(base, base + i, base + i + 1) for i in range(1, len(poly) - 1)]
            base += len(poly)
        if not P:
            return
        P = np.array(P)
        _, first, inv = np.unique(np.round(P[:, :3], 5), axis=0, return_index=True, return_inverse=True)
        P, T = P[first], inv.ravel()[np.array(T)]
        T = T[(T[:, 0] != T[:, 1]) & (T[:, 1] != T[:, 2]) & (T[:, 0] != T[:, 2])]
        self.add(P[:, :3] + P[:, 3:6] / np.maximum(np.linalg.norm(P[:, 3:6], axis=1, keepdims=True), 1e-9) * off, P[:, 3:6], uvof(P[:, :3], P[:, nf:]), T, cell, 0, P[:, 6:nf])
        self.out["col"][-1][:, 2] = 1          # nicht gefärbt, aber b = 1: Der Shader zieht Aufnäher ein Stück zur Kamera

    def stripes(self, text=None, cell="silber"):
        """Reflexstreifen auf Jacke und Hose, dazu die Aufschrift auf Brust und Rücken."""
        hip, neck, arm = self.straps_rows()
        top, legs = self.outer, self.legs
        B = lambda c, *names: self.coats[c][2][:, [mh.BI["DEF-" + x] for x in names]].sum(1)
        V = self.coats[top][0]
        ax = B(top, "upper_arm.L", "upper_arm.R", "forearm.L", "forearm.R", "hand.L", "hand.R")
        plain = lambda p, f: np.stack([np.clip(0.5 + (p[:, 0] + p[:, 2]) * 1.2, 0, 1), np.clip((f[:, 0] - f[:, 0].min()) * 2.0, 0, 1)], 1)
        for y in (hip + 0.10, arm - 0.17):
            self.decal(top, [(V[:, 1], y, y + 0.05), (ax, -1, 0.5)], plain, cell)

        def limb(coat, bones, a, b, bands):
            v = self.coats[coat][0]
            d = self.J[b] - self.J[a]
            s = (v - self.J[a]) @ d / (d @ d)
            for s0, s1 in bands:
                self.decal(coat, [(s, s0, s1), (B(coat, *bones), 0.5, 2)], lambda p, f: np.stack([np.clip(0.5 + (p[:, 2]) * 2, 0, 1), np.clip((f[:, 0] - f[:, 0].min()) * 0.5, 0, 1)], 1), cell)
        for s in ("L", "R"):
            arms = ("upper_arm." + s, "forearm." + s)
            limb(top, arms, "forearm." + s, "hand." + s, ((0.45, 0.66),))
            limb(top, arms, "upper_arm." + s, "forearm." + s, ((0.62, 0.80),))
            limb(legs, ("shin." + s, "foot." + s), "shin." + s, "foot." + s, ((0.40, 0.52), (0.62, 0.74)))
        if text:
            for back, w, h, y, x0 in ((True, 0.27, 0.075, arm - 0.105, 0.0), (False, 0.105, 0.036, arm - 0.098, 0.075)):
                sg = -1 if back else 1
                x = V[:, 0] * sg
                z = (V[:, 2] - self.zc) * sg
                self.decal(top, [(x, x0 - w / 2, x0 + w / 2), (V[:, 1], y, y + h), (z, 0.02, 1), (ax, -1, 0.5)],
                           lambda p, f: np.stack([(f[:, 0] - x0 + w / 2) / w, 1 - (f[:, 1] - y) / h], 1), text, 0.0030)

    def scarf(self, tint=1):
        J = self.J
        tr = self.tree("neck", "spine.003", "head", "shoulder.L", "shoulder.R")
        c0 = J["neck"] + (J["head"] - J["neck"]) * 0.12
        rng = np.random.default_rng(3)
        for lap, (up, tube) in enumerate(((0.0, 0.026), (0.030, 0.023))):
            G = []
            ph = rng.uniform(0, 6, 4)
            for k in range(9):
                f = 2 * math.pi * k / 8
                row = []
                for j in range(33):
                    a = 2 * math.pi * j / 32
                    d = np.array([math.sin(a), 0, math.cos(a)])
                    c = c0 + [0, up - 0.030 * math.cos(a) + 0.006 * math.sin(2 * a + ph[0]), 0.012]
                    h = tr.ray_cast(Vector(c + d * 0.22), Vector(-d), 0.22)
                    r = min(0.095, 0.22 - h[3]) if h[0] is not None else 0.065
                    t = tube * (1 + 0.14 * math.sin(3 * a + ph[1]) + 0.10 * math.sin(4 * f + 5 * a + ph[2]))
                    row.append(c + d * (r + t * 0.75 + t * math.cos(f)) + np.array([0, t * 1.15 * math.sin(f), 0]))
                G.append(row)
            self.sheet(G, "strick", tint, 0.0, w=lambda p: 0.5 * self.only(len(p), neck=1.0) + 0.5 * self.only(len(p), spine__003=1.0), closed=True, center=c0)
        y = J["upper_arm.L"][1]
        self.pad(4, 26, y - 0.24, y + 0.02, 0.018, "strick", tint, 0.010)

    def backpack(self, tint=1):
        hip, neck, arm = self.straps_rows()
        w = self.only(1, spine__003=0.7, spine__002=0.3)[0]
        y = arm - 0.17
        z = self.at(y, math.pi, 0.0)[2]
        for (ww, h, d), (dy, dz), cell, tn in (((0.29, 0.42, 0.15), (0, 0.060), "tuch", tint), ((0.23, 0.20, 0.06), (-0.09, 0.145), "tuch", tint), ((0.05, 0.02, 0.02), (0.215, 0.05), "gurt", 0)):
            p, t, uv = rounded(ww, h, d, 5, 5.0)
            q = p + [0, y + dy, z - dz]
            n = np.sign(p) * np.abs(p / np.array([ww / 2, h / 2, d / 2])) ** 4
            self.add(q, n, uv, t, cell, tn, np.repeat(w[None], len(q), 0))
        for s in (-1, 1):
            self.over(0.082 * s, arm - 0.20, arm - 0.02, 0.045, 0.010, "gurt")
            self.pad(*sorted((s * 38, s * 100)), arm - 0.235, arm - 0.210, 0.010, "gurt", 0, 0.004, size=0.4)

    def satchel(self, tint=1, side=1):
        hip, neck, arm = self.straps_rows()
        tr = self.tree("hips", "spine.001", "spine.002", "spine.003", "neck", "shoulder.L", "shoulder.R")
        path = []
        for k in range(15):                         # vorn von der Hüfte zur anderen Schulter, hinten zurück
            s = k / 14
            path.append(self.at(hip + 0.05 + (arm + 0.02 - hip - 0.05) * s, D(side * (88 - 118 * s ** 0.9)), 0.008))
        zf = path[-1]
        back = [self.at(arm + 0.02 + (hip + 0.05 - arm - 0.02) * k / 14, D(side * (92 + 118 * (1 - k / 14) ** 0.9)), 0.008) for k in range(15)]
        for f in np.linspace(0, 1, 7)[1:-1]:
            p = zf * (1 - f) + back[0] * f
            h = tr.ray_cast(Vector((p[0], neck + 0.12, p[2])), Vector((0, -1, 0)), 0.5)
            path.append(np.array([p[0], (h[0][1] + 0.008) if h[0] is not None else p[1] + 0.05, p[2]]))
        P = np.array(path + back)
        for _ in range(2):
            P[1:-1] = P[1:-1] * 0.5 + (P[:-2] + P[2:]) * 0.25
        d = np.gradient(P, axis=0)
        n = P - np.array([0, 0, self.zc]) * [0, 0, 1] - P * [0, 1, 0] * 0.6
        b = np.cross(d, n)
        b /= np.linalg.norm(b, axis=1, keepdims=True)
        self.sheet(self.lift([P - b * 0.018, P, P + b * 0.018], 0.007), "gurt", 0, 0.004)
        q0 = self.at(hip - 0.03, D(side * 90), 0.045)
        w = self.only(1, hips=0.8, spine__001=0.2)[0]
        for (ww, h, dd), off, cell, tn in (((0.08, 0.23, 0.31), 0.0, "tuch", tint), ((0.03, 0.15, 0.315), 0.034, "tuch", tint), ((0.012, 0.03, 0.03), 0.052, "metall", 0)):
            p, t, uv = rounded(ww, h, dd, 5, 5.0)
            uv = np.stack([p[:, 2] / dd * 0.9 + 0.5, 0.5 - p[:, 1] / h * 0.9], 1)
            nn = np.sign(p) * np.abs(p / np.array([ww / 2, h / 2, dd / 2])) ** 4
            self.add(p + q0 + [side * off, 0.04 if off == 0.034 else (0.0 if off == 0 else -0.02), 0], nn, uv, t, cell, tn, np.repeat(w[None], len(p), 0))

    def coat(self):
        """Kittel: der Schoß unter dem Hemd bis über die Knie, vorn offen, zwei Taschen (oben ist das Hemd selbst der Kittel)."""
        hip = self.J["hips"][1]
        self.pad(8, 352, self.J["shin.L"][1] + 0.09, hip + 0.09, 0.024, "glatt", 1, 0.004, hang=True, w=self.fall, step=0.045, size=0.8)
        for s in (-1, 1):
            self.pad(*sorted((s * 30, s * 66)), hip - 0.14, hip + 0.02, 0.031, "glatt", 1, 0.005, hang=True, w=self.fall, size=0.8)
        for k in range(len(self.out["col"])):          # Baumwolle, nicht Lack
            q = self.out["col"][k]
            q[:, 3] = np.where((q[:, 1] > 0.5) & (q[:, 3] < 0.4), 0.88, q[:, 3])

    def felt_hat(self, tint=1):
        """Filzhut mit Krempe und Band, Krone mit Kniff."""
        rim = lambda a: 0.050

        def form(p, a, s):
            k = max(0.0, s - 0.55) / 0.45
            dent = 0.016 * k * math.exp(-((p[0]) / 0.022) ** 2)
            return p + np.array([0, 0.020 * math.sin(math.pi * min(1, s * 1.4) / 2) - dent, 0])
        G = self.dome(rim, lambda a, s: 0.012 + 0.012 * math.sin(math.pi * s) ** 0.6, "tuch", tint, rows=12, shape=form)
        row = G[0]
        d = (row - self.hc) * [1, 0, 1]
        d /= np.linalg.norm(d, axis=1, keepdims=True)
        up = np.abs(d[:, :1]) * [[0, 1, 0]]
        self.sheet([row + d * r + up * u - np.array([0, 0.004 * (r > 0.03), 0]) for r, u in ((0, 0), (0.018, 0.002), (0.036, 0.007), (0.050, 0.015))], "tuch", tint, 0.003,
                   None, lambda p: self.only(len(p), head=1.0), True, np.array([0, -5.0, 0]))
        self.sheet([G[i] + d * 0.003 for i in (0, 1, 2)], "gurt", 0, 0.001, w=lambda p: self.only(len(p), head=1.0), closed=True, center=self.hc)

    def glasses(self, name, H, F, dark=False, tint=0):
        """Brillengestell aus dem Paket (CC0) auf der Nase dieses Menschen."""
        from PIL import Image
        import glob
        import haut
        cl = mh.Cloth(mh.find(name))
        v, w = cl.fit(H)
        p = F.to_hang(v, w)
        t = np.array([(f[0][0], f[k][0], f[k + 1][0]) for f in cl.faces for k in range(1, len(f) - 1)])
        tu = np.array([(f[0][1], f[k][1], f[k + 1][1]) for f in cl.faces for k in range(1, len(f) - 1)])
        pic, _ = haut.mats_of(cl)
        if pic and not dark:                      # Gläser (bläulich oder durchsichtig im Bild) weglassen
            im = np.asarray(Image.open(pic).convert("RGBA"), np.float32) / 255
            uv = cl.vt[tu].mean(1) % 1.0
            c = im[np.clip(((1 - uv[:, 1]) * im.shape[0]).astype(int), 0, im.shape[0] - 1), np.clip((uv[:, 0] * im.shape[1]).astype(int), 0, im.shape[1] - 1)]
            t = t[~((c[:, 2] > c[:, 0] + 0.25) | (c[:, 3] < 0.6))]
        n = np.zeros_like(p)
        cr = np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]])
        for k in range(3):
            np.add.at(n, t[:, k], cr)
        self.add(p, n, np.full((len(p), 2), 0.5), t, "schwarz" if not tint else "glatt", tint, self.only(len(p), head=1.0))

    def parts(self):
        return {k: np.concatenate(v) for k, v in self.out.items()}


    def wear(self, gear, H, F):
        """Alle Stücke einer Person anlegen (Liste aus leute.py)."""
        for g in gear:
            if g[0] == "glasses":
                self.glasses(g[1], H, F, tint=g[2])
            elif g[0] == "stripes":
                self.stripes(*g[1:])
            else:
                getattr(self, g[0])(*g[1:])


def cut_hair(cards, z):
    """Unter Mütze und Helm wächst kein Haar: von jeder Strähne bleibt, was unter dem Rand hervorkommt."""
    if z is None or z.rim is None:
        return cards
    out = []
    for c in cards:
        k = np.array([p[1] < z.rim(p) - 0.003 for p in c[0]])
        if k.all():
            out.append(c)
            continue
        if not k[-1]:
            continue
        i = len(k) - int(np.argmin(k[::-1]))
        if len(k) - i >= 2 and np.linalg.norm(c[0][-1] - c[0][i]) > 0.016 and c[0][i][2] < z.hc[2] + 0.045:          # an der Stirn schaut nichts hervor
            pts = c[0][i:].copy()
            out.append((pts, c[1][i:]) + tuple(c[2:]))
    return out


def atlas(size=2048):
    """Bild und Relief für alle Stücke: (RGB, Normalen). Helle Kacheln (tuch, strick, glatt) werden im Spiel gefärbt."""
    import os

    from PIL import Image, ImageDraw, ImageFont
    from scipy import ndimage
    font = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/fonts/BarlowCondensed-Bold.ttf")
    n = size // 4
    rng = np.random.default_rng(9)
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    C, HH = np.zeros((size, size, 3), np.float32), np.zeros((size, size), np.float32)
    fein = ndimage.gaussian_filter(rng.normal(0, 1, (n, n)), 0.8)
    grob = ndimage.gaussian_filter(rng.normal(0, 1, (n, n)), 14, mode="wrap")
    fein, grob = fein / fein.std(), grob / grob.std()

    def put(name, col, h, vary=0.05):
        cx, cy = CELL[name]
        c = np.asarray(col, np.float32)
        c = np.broadcast_to(c, (n, n, 3)) * (1 + vary * (0.5 * fein + 0.7 * grob))[..., None]
        C[cy * n:(cy + 1) * n, cx * n:(cx + 1) * n] = c
        HH[cy * n:(cy + 1) * n, cx * n:(cx + 1) * n] = h

    def words(text, h, w=0.86, box=None):
        im = Image.new("L", (n, n), 0)
        d = ImageDraw.Draw(im)
        s = int(h * n)
        f = ImageFont.truetype(font, s)
        while d.textlength(text, font=f) > w * n:
            s -= 2
            f = ImageFont.truetype(font, s)
        d.text((n / 2, (box or 0.5) * n), text, font=f, fill=255, anchor="mm")
        return np.asarray(im, np.float32) / 255
    webe = np.sin(x * 2 * np.pi / 6) * np.sin(y * 2 * np.pi / 6)
    navy = np.array([0.085, 0.105, 0.155])
    molle = ((y % 42) > 26).astype(np.float32) * (0.75 + 0.25 * np.sign(np.sin(x * 2 * np.pi / 56)))
    for name, h, by in (("weste_vorn", 0.13, 0.30), ("weste_hinten", 0.17, 0.27)):
        t = words("POLIZEI", h, 0.46 if name == "weste_vorn" else 0.60, by)
        feld = np.exp(-(((x / n - 0.5) / (0.30 if name == "weste_vorn" else 0.36)) ** 8 + ((y / n - by) / 0.085) ** 8))
        m = molle * (1 - feld) * (y > 0.12 * n)
        c = navy * (1 + 0.35 * m + 0.10 * webe)[..., None]
        c = c * (1 - feld[..., None] * 0.35)
        c = c * (1 - t[..., None]) + np.array([0.80, 0.83, 0.86]) * t[..., None]
        put(name, c, 1.4 * ndimage.gaussian_filter(m, 1) + 0.25 * webe + 0.8 * feld)
    for name, text, bg in (("rettung", "RETTUNG", (0.62, 0.65, 0.68)), ("feuerwehr", "FEUERWEHR", (0.62, 0.65, 0.68))):
        t = words(text, 0.80, 0.90)[..., None]
        put(name, np.array(bg) * (1 - t) + np.array([0.07, 0.09, 0.14]) * t, 0.2 * webe)
    put("gurt", navy * 0.95 * (1 + 0.14 * webe)[..., None], 0.7 * webe)
    twill = np.sin((x + y) * 2 * np.pi / 7)
    put("tuch", np.full(3, 0.74) * (1 + 0.05 * twill)[..., None], 0.35 * twill, 0.04)
    rippe = np.abs(np.sin(x * np.pi / 16)) ** 0.7
    masche = np.abs(np.sin(y * np.pi / 9 + np.sign(np.sin(x * np.pi / 8)) * 0.9))
    put("strick", np.full(3, 0.80) * (0.62 + 0.38 * rippe * (0.7 + 0.3 * masche))[..., None], 3.2 * rippe + 1.0 * masche, 0.05)
    put("leder", np.array([0.060, 0.052, 0.050]) * np.ones((n, n, 1)), 0.5 * fein, 0.10)
    put("glatt", np.full((n, n, 3), 0.76), 0.0 * x, 0.02)
    put("schwarz", np.full((n, n, 3), 0.055), 0.0 * x, 0.04)
    put("metall", np.full((n, n, 3), 0.55), 0.1 * fein, 0.06)
    wabe = np.maximum(np.sin(x * 2 * np.pi / 10), np.sin((x * 0.5 + y * 0.866) * 2 * np.pi / 10))
    put("silber", np.array([0.72, 0.75, 0.77]) * (1 + 0.06 * wabe)[..., None], 0.3 * wabe, 0.03)
    put("filz", np.array([0.070, 0.088, 0.135]) * np.ones((n, n, 1)), 0.3 * fein, 0.08)
    put("gelb", np.array([0.78, 0.80, 0.16]) * np.ones((n, n, 1)), 0.2 * webe, 0.04)
    put("sohle", np.full((n, n, 3), 0.12), 0.0 * x)
    put("rot", np.array([0.55, 0.09, 0.08]) * np.ones((n, n, 1)), 0.2 * webe)
    gx, gy = ndimage.sobel(HH, 1) / 8, ndimage.sobel(HH, 0) / 8
    N = np.stack([-gx * 0.9, gy * 0.9, np.ones_like(gx)], -1)
    N /= np.linalg.norm(N, axis=-1, keepdims=True)
    return np.clip(C, 0, 1), N * 0.5 + 0.5
