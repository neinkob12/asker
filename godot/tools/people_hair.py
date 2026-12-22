"""Haare, Bärte, Hüte und Brillen der Leute, in den Millimetern des Kopfes (people_head.py).

Eine Frisur ist eine Kappe über der Kopfhaut (mit Haaransatz, der im Shader ausfranst) und darüber **Strähnen**: flache, spitz
zulaufende Bänder mit einem Grat, in Reihen versetzt wie Dachziegel. Der Shader zeichnet einzelne Haare längs, dafür trägt jeder
Punkt seine Lage quer zur Strähne (`det`). Zufall kommt nur aus festen Würfeln (`dice`), gleiche Teile geben dieselben Bytes."""
import math

import numpy as np

import people_head as H
from people_head import grid, join, n_world, smoothstep, to_world
from people_sculpt import cap as capsule
from people_sculpt import chain, ell, gradient, rot, spline_through, su

HAIR, STUB, HAT, HAT2, FRAME, LENS, BADGE, METAL = 1, 14, 11, 12, 10, 16, 17, 22
C0 = np.array([0.0, 140.0, -10.0])      # Mitte für Winkel: az 0 vorn, + links; phi 0 Scheitel


def dice(seed):
    return np.random.RandomState(seed)


def bell(c, w, x):
    return np.exp(-(((np.asarray(x, float) - c) / w) ** 2))


# --- Kopfhaut -----------------------------------------------------------------------------------------------------------------


def scalp_sdf(p):
    ax = p.copy()
    ax[:, 0] = np.abs(ax[:, 0])
    d = ell(ax, (0, 158, -14), (75, 71, 84))
    d = su(d, ell(ax, (0, 146, 14), (67, 74, 77)), 40)
    d = su(d, ell(ax, (0, 104, -44), (56, 50, 44)), 40)
    d = su(d, ell(ax, (0, 96, 10), (66, 42, 42)), 34)
    return su(d, capsule(ax, (0, 90, -30), (0, 0, -28), 50, 52), 30)


_AZ = np.arange(-180, 181, 6.0)
_PH = np.arange(0, 157, 6.0)


def _dirs(az, ph):
    a, b = np.radians(az), np.radians(ph)
    return np.stack([np.sin(a) * np.sin(b), np.cos(b), np.cos(a) * np.sin(b)], -1)


def _table():
    A, B = np.meshgrid(_AZ, _PH, indexing="ij")
    D = _dirs(A, B).reshape(-1, 3)
    lo, hi = np.zeros(len(D)), np.full(len(D), 220.0)
    for _ in range(22):
        m = (lo + hi) / 2
        ins = scalp_sdf(C0 + D * m[:, None]) < 0
        lo, hi = np.where(ins, m, lo), np.where(ins, hi, m)
    return lo.reshape(A.shape)


_R = _table()


def scalp(az, ph, off=0.0):
    """Punkt über der Kopfhaut (mm) und Normale."""
    az, ph = np.broadcast_arrays(np.asarray(az, float), np.asarray(ph, float))
    a = (az + 180.0) % 360.0 - 180.0
    i, j = (a + 180) / 6.0, np.clip(ph, 0, 155.9) / 6.0
    i0, j0 = np.minimum(i.astype(int), len(_AZ) - 2), np.minimum(j.astype(int), len(_PH) - 2)
    u, v = i - i0, j - j0
    r = (_R[i0, j0] * (1 - u) + _R[i0 + 1, j0] * u) * (1 - v) + (_R[i0, j0 + 1] * (1 - u) + _R[i0 + 1, j0 + 1] * u) * v
    D = _dirs(a, ph)
    P = C0 + D * r[..., None]
    N = gradient(scalp_sdf, P.reshape(-1, 3), 2.0).reshape(P.shape)
    return P + N * np.asarray(off, float)[..., None], N


# Haaransatz: Polarwinkel über dem Winkel ab vorn. Stirn, Geheimratsecke, Schläfe, Kotelette, Bogen über dem Ohr, Nacken
LINE = [(0, 60), (14, 60.5), (28, 60), (40, 66), (52, 78), (60, 92), (65, 110), (73, 116), (80, 101), (88, 95), (97, 97), (106, 113), (122, 125), (150, 130), (180, 131)]


def hairline(front=0.0, side=0.0, back=0.0):
    xs = [q[0] for q in LINE]
    ys = [q[1] + front * (1 - smoothstep(25, 70, q[0])) + side * float(bell(72, 12, q[0])) + back * float(smoothstep(100, 135, q[0])) for q in LINE]
    return lambda az: np.interp(np.abs((np.asarray(az, float) + 180.0) % 360.0 - 180.0), xs, ys)


def vol(base, top=0.0, front=0.0, side=0.0, back=0.0, part=0.0):
    """Haarfülle in mm: überall `base`, oben `top`, Tolle `front`, `part` eine Scheitelseite höher."""
    def f(az, u):
        a = (np.asarray(az, float) + 180.0) % 360.0 - 180.0
        h = np.clip(1.0 - u, 0, 1)
        o = base * (1.0 - 0.55 * smoothstep(0.72, 1.0, u)) + top * h ** 0.7
        o = o + front * bell(0, 44, a) * bell(0.60, 0.34, u) + side * bell(90, 36, np.abs(a)) * bell(0.6, 0.35, u) + back * bell(180, 52, np.abs(a)) * bell(0.55, 0.35, u)
        if part:
            x = np.sin(np.radians(a)) * u
            o = o + part * h * smoothstep(-0.36, -0.10, x) - part * 0.25 * bell(-0.30, 0.09, x) * h
        return np.maximum(o, 2.0)
    return f


# --- Bausteine ----------------------------------------------------------------------------------------------------------------


class Hair:
    def __init__(self, level):
        self.level = level
        self.out = []

    def add(self, d):
        self.out.append(d)
        return d

    def flow_det(self, az, ph, P, flow):
        """Ort quer zu den Haaren in Metern."""
        if flow == "back":
            q = P - C0
            return 0.095 * np.arctan2(q[..., 0], q[..., 1] + 40.0)
        if flow == "side":
            return P[..., 2] * 0.0011
        return 0.082 * np.radians(az) + 0.0008 * ph * 0.15

    def cap(self, edge, off, flow="down", slot=HAIR, n=(34, 7, 0), shade=1.0, fray=0.16, wave=0.0, au=None, det=None, under=0.0):
        """Kappe von Scheitel bis zum Haaransatz. `fray`: Dichte am Rand (0 stark ausgefranst, 1 glatte Kante)."""
        lv = self.level
        na, nu = (n[0], n[1]) if lv == 0 else ((18, 4) if lv == 1 else (10, 3))
        az = np.linspace(-180, 180, na + 1)
        # Spalten dort dichter, wo der Ansatz knickt (Schläfe bis hinter das Ohr)
        az = az + (7.0 if lv == 0 else 0.0) * np.sin(np.radians(az) * 2) * 0.5
        us = np.linspace(0, 1, nu + 1) ** 0.92
        if lv == 0 and fray < 1:
            us = np.append(us[:-1], [0.93, 1.0])
        U, A = np.meshgrid(us, az, indexing="ij")
        E = edge(A)
        ph = E * U
        o = off(A, U) if callable(off) else np.full(U.shape, float(off))
        if wave:
            o = o + wave * np.sin(np.radians(A * 7) + U * 9.0) * np.sin(np.pi * np.clip(U, 0, 1)) ** 0.5
        if fray < 1:
            # Der Rand taucht in die Haut: von der Seite darf keine Lücke zwischen Haar und Stirn stehen
            o = np.where(U >= 1.0, -1.2, np.where(U > 0.9, np.minimum(o * 0.62, 5.0), o))
        if lv == 2:
            o = np.where(U < 0.97, o + 5.0, o + 1.5)      # die groben Flächen schneiden sonst den Schädel
        o[0] = o[0].mean()
        P, _ = scalp(A, ph, o)
        N = self.normals(P)
        cov = np.where(U >= 1.0, fray + 0.10, np.where(U > 0.9, 0.80 if fray < 1 else 1.0, 1.0)) if fray < 1 else np.ones(U.shape)
        d = self.flow_det(A, ph, P, flow) if det is None else det(A, U, P)
        sh = shade * (0.90 + 0.10 * smoothstep(0.0, 0.4, 1 - U))
        self.add(grid(to_world(P), n_world(N.reshape(-1, 3)).reshape(N.shape), slot, shade=sh, au=0.0 if au is None else au, av=cov, det=d))
        if under and lv == 0:
            # Rand nach innen umgeschlagen (Hüte)
            Q, _ = scalp(A[-1:], ph[-1:] - 2.0, o[-1:] - under)
            R = np.concatenate([P[-1:], Q])
            nn = np.concatenate([C0 - Q, C0 - Q])
            nn[..., 1] -= 60
            self.add(grid(to_world(R), n_world(nn.reshape(-1, 3)).reshape(nn.shape), slot, shade=0.45))
        return P

    def normals(self, P, wrap=True):
        """Weiche Normalen eines Gitters (Zeilen x Spalten), nach außen."""
        dr = np.gradient(P, axis=0)
        dc = np.gradient(P, axis=1)
        if wrap:
            dc[:, 0] = dc[:, -1] = (P[:, 1] - P[:, -2]) * 0.5
        N = np.cross(dr, dc)
        ln = np.linalg.norm(N, axis=-1, keepdims=True)
        out = P - C0 * [1, 0.9, 1]
        out = out / np.linalg.norm(out, axis=-1, keepdims=True)
        N = np.where(ln > 1e-6, N / np.maximum(ln, 1e-9), out)
        flip = np.sign((N * out).sum(-1).mean()) or 1.0
        return N * flip

    def lock(self, path, nrm, width, thick, slot=HAIR, shade=1.0, det0=0.0, both=False, tip=0.10, root=1.0, base=0.35):
        """Eine Strähne: Punkte des Wegs, Richtung nach außen, größte Breite und Dicke (mm)."""
        path, nrm = np.asarray(path, float), np.asarray(nrm, float)
        k = len(path)
        t = np.linspace(0, 1, k)
        tan = np.gradient(path, axis=0)
        side = np.cross(tan, nrm)
        side /= np.maximum(np.linalg.norm(side, axis=1, keepdims=True), 1e-9)
        prof = np.minimum(base + (1 - base) * smoothstep(0, 0.3, t), 1.0) * (1 - (1 - tip) * smoothstep(0.45, 1.0, t) ** 1.3)
        w = width * 0.5 * prof
        h = thick * np.minimum(0.12 + 2.4 * t, 1.0) * (1 - 0.7 * t ** 3)
        L, R, M = path - side * w[:, None], path + side * w[:, None], path + nrm * h[:, None]
        nL, nR = nrm - side * 0.75, nrm + side * 0.75
        cols = [L, M, R]
        ns = [nL, nrm, nR]
        dt = [det0 - w * 0.001, np.full(k, det0), det0 + w * 0.001]
        sh = [0.87, 1.0, 0.87]
        if both:
            cols += [path - nrm * h[:, None] * 0.5, L]
            ns += [-nrm, nL]
            dt += [np.full(k, det0 + 0.02), dt[0]]
            sh += [0.55, 0.87]
        P, N = np.stack(cols, 1), np.stack(ns, 1)
        N = N / np.maximum(np.linalg.norm(N, axis=-1, keepdims=True), 1e-9)
        cov = np.where(t > 0.99, 0.30, np.where(t > 0.8, 0.85, 1.0)) * np.where(t < 0.01, root, 1.0)
        S = np.array(sh)[None, :] * shade * (0.86 + 0.16 * t[:, None])
        self.add(grid(to_world(P), n_world(N.reshape(-1, 3)).reshape(N.shape), slot, shade=np.clip(S, 0, 1), av=cov[:, None], det=np.stack(dt, 1)))

    def tiers(self, edge, off, rows, seed, slot=HAIR, width=22.0, thick=3.0, lift=3.0, seg=4, swirl=0.0, skip=None, droop=0.0, flow="down", part=None):
        """Reihen von Strähnen über der Kappe: rows = [(u Anfang, u Ende, Anzahl)]; `swirl` lässt sie seitlich laufen (Grad)."""
        if self.level == 2 or (self.level == 1 and not rows):
            return
        rnd = dice(seed)
        for ri, (u0, u1, cnt) in enumerate(rows):
            if self.level == 1:
                cnt = max(3, cnt // 4)
            for i in range(cnt):
                a = -180 + 360.0 * (i + (0.5 if ri % 2 else 0.0) + rnd.uniform(-0.3, 0.3)) / cnt
                du = rnd.uniform(-0.05, 0.06)
                w = width * rnd.uniform(0.75, 1.25) * (1.7 if self.level == 1 else 1.0)
                sw = swirl * rnd.uniform(0.6, 1.4) + rnd.uniform(-6, 6)
                li = lift * rnd.uniform(0.5, 1.5)
                if skip and skip(a):
                    continue
                k = seg if self.level == 0 else 2
                t = np.linspace(0, 1, k + 1)
                U = u0 + (u1 + du - u0) * t
                if flow == "back":
                    # von der Stirn nach hinten gekämmt: der Winkel wandert zum Hinterkopf
                    sg = 1.0 if a >= 0 else -1.0
                    A = sg * (abs(a) + (172 - abs(a)) * t * 0.42)
                elif flow == "side":
                    A = a + (75 if a > -25 else -40) * t * (1 - abs(a) / 200.0)
                else:
                    A = a + sw * t
                o = off(A, np.clip(U, 0, 1)) if callable(off) else np.full(k + 1, float(off))
                E = edge(A)
                # Spitzen enden kurz hinter dem Ansatz, an Schläfe und Nacken liegen sie an
                ph = np.minimum(E * U, E + 3.5 * rnd.uniform(0.0, 1.0))
                li = li * (1 - 0.75 * bell(66, 16, np.abs(A))) * (1 - 0.6 * smoothstep(120, 150, np.abs(A)))
                P, N = scalp(A, ph, o * (0.74 + 0.22 * smoothstep(0, 0.4, t) - 0.12 * t) + 0.4 + li * t ** 2)
                if droop:
                    P[:, 1] -= droop * t ** 2
                self.lock(P, N, w, thick * rnd.uniform(0.8, 1.2), slot, rnd.uniform(0.86, 1.0), det0=rnd.uniform(0, 3.0), root=1.0)

    def curtain(self, rows, a0, n=25, thick=9.0, fray=0.10, front_fray=0.45, jag=0.0, seed=1, slot=HAIR, shade=0.96, wave=0.0):
        """Offener Haarvorhang um Seiten und Hinterkopf, außen und innen: rows = (y, rx, rz, zc) in mm; vorn bleibt ±a0 frei."""
        lv = self.level
        n = n if lv == 0 else (13 if lv == 1 else 7)
        rows = [np.asarray(q, float) for q in rows]
        if lv == 0:
            fine = []
            for i in range(len(rows) - 1):
                fine += [rows[i], (rows[i] + rows[i + 1]) / 2]
            rows = fine + [rows[-1]]
        rnd = dice(seed)
        jit = rnd.uniform(-1, 1, n)
        R = np.array(rows)
        A = np.radians(a0 + (360 - 2 * a0) * np.arange(n) / (n - 1))
        t = np.linspace(0, 1, len(R))[:, None]
        ph = rnd.uniform(0, 6.28, n)
        gro = (0.8 + 2.6 * t) * (np.sin(np.arange(n) * 2.4 + ph * 0.3) if lv == 0 else 0)
        rx, rz = R[:, 1:2] + gro, R[:, 2:3] + gro
        if wave:
            wv = wave * np.sin(t * 13.0 + A[None, :] * 3) * smoothstep(0.1, 0.4, t)
            rx, rz = rx + wv, rz + wv
        y = R[:, 0:1] + jag * jit[None, :] * t ** 3
        P = np.stack([rx * np.sin(A), np.broadcast_to(y, rx.shape if rx.shape[1] > 1 else (len(R), n)), R[:, 3:4] + rz * np.cos(A)], -1)
        N = self.normals(P, wrap=False)
        cov = np.ones(P.shape[:2])
        cov[-1] = fray
        cov[-2] = min(0.9, cov[-2].min()) if lv == 0 else 1.0
        if lv == 0:
            cov[:, 0] = np.minimum(cov[:, 0], front_fray)
            cov[:, -1] = np.minimum(cov[:, -1], front_fray)
        det = 0.09 * A[None, :] + 0.002 * t
        sh = shade * (0.98 - 0.12 * t) * np.where(np.arange(n) % 2, 1.0, 0.93 if lv == 0 else 1.0)
        self.add(grid(to_world(P), n_world(N.reshape(-1, 3)).reshape(N.shape), slot, shade=sh, av=cov, det=np.broadcast_to(det, P.shape[:2])))
        if lv < 2:
            Q = P - N * thick
            self.add(grid(to_world(Q), n_world(-N.reshape(-1, 3)).reshape(N.shape), slot, shade=sh * 0.55, av=cov, det=np.broadcast_to(det, P.shape[:2]) + 1.0))
        return P, N

    def drapes(self, P, N, cnt, seed, width=22.0, thick=5.0, start=0.0, over=10.0):
        """Einzelne Strähnen auf dem Vorhang, die unten verschieden lang enden."""
        if self.level != 0:
            return
        rnd = dice(seed)
        k, n = P.shape[:2]
        for i in range(cnt):
            c = (i + 0.5 + rnd.uniform(-0.35, 0.35)) / cnt * (n - 1)
            c0 = int(min(c, n - 2))
            f = c - c0
            s0 = int(rnd.uniform(start, 0.45) * (k - 1))
            q = P[s0:, c0] * (1 - f) + P[s0:, c0 + 1] * f
            m = N[s0:, c0] * (1 - f) + N[s0:, c0 + 1] * f
            if len(q) > 6:
                q, m = q[::2] if len(q) % 2 else np.concatenate([q[:-1:2], q[-1:]]), m[::2] if len(m) % 2 else np.concatenate([m[:-1:2], m[-1:]])
            q = q + m * 0.8
            q[-1, 1] -= rnd.uniform(-0.4, 1.0) * over
            q += np.stack([np.sin(np.linspace(0, rnd.uniform(1, 3), len(q)) + rnd.uniform(0, 6)) * 2.5, np.zeros(len(q)), np.zeros(len(q))], 1)
            self.lock(q, m, width * rnd.uniform(0.7, 1.25), thick * rnd.uniform(0.8, 1.3), shade=rnd.uniform(0.85, 1.0), det0=rnd.uniform(0, 3))

    def flowing(self, P, N, a0, cnt, seed, off, width=26.0, thick=4.0, over=10.0, crown=0.10):
        """Strähnen vom Scheitel über die Kappe in den Vorhang hinein: kein Absatz zwischen Oberkopf und Länge."""
        if self.level == 2:
            return
        cnt = cnt if self.level == 0 else max(5, cnt // 4)
        rnd = dice(seed)
        k, n = P.shape[:2]
        e = hairline()
        for i in range(cnt):
            c = float(np.clip((i + 0.5 + rnd.uniform(-0.4, 0.4)) / cnt, 0.01, 0.99)) * (n - 1)
            c0 = int(min(c, n - 2))
            f = c - c0
            q, m = P[:, c0] * (1 - f) + P[:, c0 + 1] * f, N[:, c0] * (1 - f) + N[:, c0 + 1] * f
            az = a0 + (360 - 2 * a0) * c / (n - 1)
            az = az - 360 if az > 180 else az
            front = float(bell(a0, 26, abs(az)))
            u = np.array([crown + rnd.uniform(-0.05, 0.16), 0.42, 0.70])
            az_ = az * np.array([1 - 0.35 * front, 1 - 0.2 * front, 1.0])
            H_, M = scalp(az_, np.minimum(e(az_), 100) * u, off(az_, u) * [0.70, 1.0, 1.0] + 0.8)
            y1 = H_[-1, 1] - 22
            keep = q[:, 1] < y1
            q, m = q[keep], m[keep]
            j = slice(None, None, 2 if self.level == 0 and len(q) > 6 else 1)
            last_q, last_m = q[-1:], m[-1:]
            q, m = np.concatenate([q[j][:-1], last_q]) if len(q) > 2 else q, np.concatenate([m[j][:-1], last_m]) if len(m) > 2 else m
            q = q + m * 1.2
            q[-1, 1] -= rnd.uniform(-0.4, 1.0) * over
            path, nn = np.concatenate([H_, q]), np.concatenate([M, m])
            path[3:, 0] += 2.2 * np.sin(np.linspace(0, rnd.uniform(1, 3), len(q)) + rnd.uniform(0, 6))
            self.lock(path, nn, width * rnd.uniform(0.8, 1.3) * (1.6 if self.level else 1), thick * rnd.uniform(0.8, 1.3), shade=rnd.uniform(0.85, 1.0), det0=rnd.uniform(0, 3))

    def blob(self, sdf, lo, hi, tris, det_fn, slot=HAIR, shade=1.0, step=3.0, matt=0.0):
        """Dutt, Zopf, Locken: weicher Körper aus einer Abstandsfunktion."""
        from people_sculpt import decimate, nearest, sculpt
        t3 = tris if self.level == 0 else (max(24, tris // 4) if self.level == 1 else max(16, tris // 8))
        p, t, n = sculpt(sdf, lo, hi, step)
        q, tr = decimate(p, t, t3, lambda x: np.ones(len(x)), 5)
        k = nearest(p, q)
        sh = np.clip(shade * (0.80 + 0.20 * n[k][:, 1] + 0.10), 0, 1)
        self.add(dict(pos=to_world(q), nrm=n_world(n[k]), shade=sh, slot=np.full(len(q), slot), au=np.full(len(q), matt), av=np.ones(len(q)), det=det_fn(q), idx=tr))

    def done(self):
        return join(self.out)


# --- Frisuren -----------------------------------------------------------------------------------------------------------------

LONG_ROWS = [(150, 80, 88, -14), (95, 90, 94, -12), (30, 90, 92, -18), (-37, 97, 95, -29), (-126, 95, 85, -52), (-208, 80, 70, -72)]


def curl_field(p, base, f, amp, seed=0.0):
    """Löckchen als Unruhe auf einem Abstand."""
    x, y, z = p[:, 0] * f, p[:, 1] * f, p[:, 2] * f
    return base - amp * (np.sin(x + 1.7 * np.sin(y * 0.7 + seed)) * np.sin(y + 1.3 * np.sin(z * 0.8)) * np.sin(z + 1.5 * np.sin(x * 0.9 + seed)))


def build_hair(style, level, under_hat=False):
    G = Hair(level)
    edge = hairline()
    if under_hat:
        # unter Mütze und Hut liegt das Haar an, sonst wächst es durch den Stoff
        if style == "buzz":
            G.cap(edge, 2.4, slot=STUB, fray=0.05, n=(34, 6, 0))
            return G.done()
        G.cap(edge, 2.6, n=(34, 5, 0))
        if style in ("crop", "short", "sidepart", "medium"):
            G.tiers(hairline(back=2), 2.6, [(0.80, 1.05, 24 if style != "crop" else 16)], 5, width=17, thick=2.0, lift=1.5, seg=2)
        if style == "medium":
            P, N = G.curtain([(128, 81, 88, -14), (90, 84, 90, -14), (48, 78, 82, -20)], 86, thick=7, jag=9, seed=3)
            G.drapes(P, N, 12, 4, 20, 3.0, over=9)
        elif style == "bob":
            P, N = G.curtain([(128, 81, 88, -14), (80, 88, 90, -12), (30, 86, 86, -14)], 72, thick=8, jag=4, seed=3)
            G.drapes(P, N, 14, 4, 22, 3.5, over=4)
        elif style == "long":
            P, N = G.curtain([(128, 81, 88, -14)] + LONG_ROWS[1:], 76, jag=16, seed=5)
            G.drapes(P, N, 16, 6, 24, 4.5, over=16)
        elif style == "ponytail":
            tail(G, (0, 92, -96), low=True)
        return G.done()
    if style == "buzz":
        G.cap(edge, lambda a, u: 2.8 + 0 * u, slot=STUB, fray=0.05, n=(34, 6, 0))
    elif style == "crop":
        v = vol(4.5, 7, 5)
        G.cap(edge, v, n=(34, 6, 0))
        G.tiers(edge, v, [(0.10, 0.46, 9), (0.32, 0.70, 15), (0.56, 0.92, 20)], 11, width=21, thick=2.6, lift=3.0, seg=2, swirl=18)
        G.tiers(edge, v, [(0.74, 1.04, 11)], 12, width=15, thick=2.0, lift=2.2, seg=2, skip=lambda a: abs(a) > 62)
    elif style == "short":
        v = vol(7, 11, 8, 2, 5)
        G.cap(edge, v)
        G.tiers(edge, v, [(0.06, 0.45, 9), (0.28, 0.70, 14), (0.50, 0.90, 18), (0.72, 1.08, 20)], 21, width=26, thick=3.6, lift=5.0, seg=3, swirl=22)
    elif style == "quiff":
        v = vol(4, 14, 26)
        G.cap(edge, v, "back")
        G.tiers(edge, v, [(0.92, 0.30, 15), (0.66, 0.16, 11)], 31, width=24, thick=5.0, lift=8.0, seg=4, skip=lambda a: abs(a) > 66)
        G.tiers(edge, v, [(0.40, 0.90, 14), (0.70, 1.03, 16)], 32, width=20, thick=2.4, lift=2.0, seg=2, skip=lambda a: abs(a) < 62)
    elif style == "slick":
        v = vol(4.5, 8, 5, 0, 7)
        G.cap(edge, v, "back")
        G.tiers(edge, v, [(0.94, 0.42, 17), (0.60, 0.62, 12)], 41, width=20, thick=2.6, lift=2.0, seg=4, flow="back", skip=lambda a: abs(a) > 96)
        G.tiers(hairline(back=5), v, [(0.62, 1.05, 14)], 42, width=22, thick=2.6, lift=2.0, seg=3, skip=lambda a: abs(a) < 104)
    elif style == "sidepart":
        v = vol(5.5, 9, 7, 2, 3, 9)
        G.cap(edge, v, "side")
        G.tiers(edge, v, [(0.16, 0.60, 9), (0.36, 0.84, 13)], 51, width=27, thick=3.6, lift=3.5, seg=4, flow="side", skip=lambda a: abs(a) > 118)
        G.tiers(edge, v, [(0.60, 1.03, 19)], 52, width=20, thick=2.6, lift=2.2, seg=2, skip=lambda a: abs(a) < 38)
        G.tiers(edge, v, [(0.10, 0.60, 9)], 53, width=26, thick=3.0, lift=2.0, seg=3, skip=lambda a: abs(a) < 110)
    elif style == "undercut":
        G.cap(edge, lambda a, u: 2.8 + 0 * u, slot=STUB, fray=0.05, n=(34, 6, 0))
        top = lambda az: 58 + 9 * np.cos(np.radians(az))
        v = vol(9, 11, 15, 0, 0, 5)
        G.cap(top, v, "back", n=(26, 5, 0), fray=0.35)
        G.tiers(top, v, [(0.96, 0.30, 13), (0.66, 0.30, 9)], 61, width=23, thick=4.5, lift=6.0, seg=4, flow="back", skip=lambda a: abs(a) > 100)
        G.tiers(top, v, [(0.45, 1.10, 12)], 62, width=24, thick=3.6, lift=1.0, seg=3, skip=lambda a: abs(a) < 80)
    elif style == "curly":
        curls(G, edge, vol(13, 13, 6, 1, 2), 7.5, 0.185, 1150, trim=1.0)
    elif style == "afro":
        curls(G, edge, lambda a, u: 33 * (1.0 - smoothstep(0.72, 1.02, u) * 0.75), 4.8, 0.25, 1250, trim=1.0)
    elif style in ("medium", "bob", "long", "wavy"):
        # Kappe, die unten schmal wird, Vorhang darunter, darüber Strähnen vom Scheitel bis in die Spitzen
        front, a0, rows, kw, cnt = {
            "medium": (0, 80, [(150, 79, 86, -13), (120, 86, 92, -13), (85, 90, 93, -13), (42, 80, 84, -20)], dict(thick=8, jag=12, seed=7), 17),
            "bob": (2, 62, [(150, 79, 86, -12), (120, 89, 92, -12), (90, 94, 95, -12), (55, 95, 94, -13), (22, 87, 85, -14)], dict(thick=10, jag=4, seed=8, front_fray=0.7), 18),
            "long": (2, 70, [(150, 79, 86, -14), (120, 87, 92, -13)] + LONG_ROWS[1:], dict(jag=22, seed=9), 16),
            "wavy": (2, 66, [(150, 79, 86, -12), (122, 90, 95, -12), (96, 97, 99, -11), (40, 97, 97, -16), (-37, 105, 99, -28), (-110, 100, 90, -48), (-165, 92, 80, -62)], dict(jag=20, seed=10, wave=4.5), 16)}[style]
        v = lambda a, u: vol(6.5, 9, 3, 0, 1, 5)(a, u) * (1 - 0.35 * smoothstep(0.55, 0.9, u) * smoothstep(40, 70, np.abs((np.asarray(a) + 180) % 360 - 180)))
        G.cap(hairline(front=front, back=-6), v)
        P, N = G.curtain(rows, a0, **kw)
        G.tiers(edge, v, [(0.10, 1.0, 11)], 71, width=26, thick=3.2, lift=2.0, seg=4, swirl=8, skip=lambda a: abs(a) > 76)
        G.flowing(P, N, a0, cnt, 72, v, width=25, over=dict(medium=11, bob=4, long=20, wavy=18)[style], thick=5.5 if style == "wavy" else 4.2)
    elif style == "curly_long":
        curls(G, edge, vol(17, 13, 0, 5, 4), 7.5, 0.16, 900, trim=1.0)

        def mane(p):
            q = p.copy()
            r = np.interp(p[:, 1], [-150, -110, -37, 40, 100, 150], [66, 88, 102, 104, 98, 84])
            zc = np.interp(p[:, 1], [-150, -110, -37, 40, 150], [-66, -52, -30, -16, -12])
            rad = np.hypot(q[:, 0], (q[:, 2] - zc) * 1.05)
            d = np.maximum(np.abs(rad - r + 10) - 11, np.maximum(p[:, 1] - 150, -145 - p[:, 1]))
            az = np.degrees(np.arctan2(np.abs(p[:, 0]), p[:, 2] - zc))
            d = np.maximum(d, (62 - az) * 1.2)
            return curl_field(p, d, 0.15, 7.0)
        if level == 2:
            G.curtain(LONG_ROWS[:5], 66, jag=10, seed=11)
            return G.done()
        G.blob(mane, (-125, -165, -150), (125, 165, 70), 1000, lambda q: curl_det(q, 0.15), step=4.2, matt=1.0)
    elif style in ("ponytail", "bun", "manbun", "pigtails"):
        v = vol(5, 4, 2, 0, 1)
        G.cap(edge, v, "back")
        G.tiers(edge, v, [(0.95, 0.80, 18)], 111, width=21, thick=2.2, lift=0.8, seg=5, flow="back", skip=lambda a: abs(a) > 104)
        G.tiers(edge, v, [(0.98, 0.72, 11)], 112, width=20, thick=2.0, lift=0.8, seg=2, skip=lambda a: abs(a) < 112)
        if style == "ponytail":
            tail(G, (0, 166, -100))
        elif style == "pigtails":
            for sg in (1, -1):
                pig(G, sg)
        else:
            c = (0, 218, -66) if style == "bun" else (0, 196, -88)
            bun(G, c, 29 if style == "bun" else 25)
        if level == 0:
            wisps(G, 7 if style != "manbun" else 4)
    elif style == "braids":
        v = vol(6.5, 6, 0, 1, 3, 6)
        G.cap(edge, v)
        G.tiers(edge, v, [(0.05, 0.92, 15)], 121, width=26, thick=2.6, lift=0.8, seg=4)
        for sg in (1, -1):
            braid(G, [(sg * 66, 92, -58), (sg * 78, 55, -66), (sg * 88, 0, -62), (sg * 92, -60, -48), (sg * 88, -120, -34), (sg * 84, -190, -26)], 12.5)
    elif style == "balding":
        fringe(G)
    return G.done()


def curl_det(q, f, seed=0.0):
    x, y, z = q[:, 0] * f, q[:, 1] * f, q[:, 2] * f
    return 0.022 * (np.sin(x + 1.7 * np.sin(y * 0.7 + seed)) * np.sin(y + 1.3 * np.sin(z * 0.8)) * np.sin(z + 1.5 * np.sin(x * 0.9 + seed))) + 0.004 * np.sin(x * 2.3) + 0.004 * np.sin(y * 2.1 + z)


def curls(G, edge, off, amp, f, tris, trim):
    """Lockenkopf: unruhige Masse zwischen Kopfhaut und Hülle, dazu der ausfransende Ansatz."""
    if G.level == 2:
        G.cap(edge, lambda a, u: off(a, np.clip(u, 0, 1)), n=(30, 5, 0))         # fern reicht die Form
        G.out[-1]["au"] = np.ones(len(G.out[-1]["au"]))
        return
    G.cap(edge, 3.0, n=(30, 5, 0))
    if G.level:
        amp *= 0.5

    def fn(p):
        q = p - C0
        r = np.linalg.norm(q, axis=1)
        az = np.degrees(np.arctan2(q[:, 0], q[:, 2]))
        ph = np.degrees(np.arccos(np.clip(q[:, 1] / np.maximum(r, 1e-6), -1, 1)))
        u = ph / edge(az)
        d = scalp_sdf(p) - off(az, np.clip(u, 0, 1))
        d = np.maximum(d, (u - trim) * 70.0)
        return np.maximum(curl_field(p, d, f, amp), -(scalp_sdf(p) + 5))
    G.blob(fn, (-135, 20, -150), (135, 285, 130), tris, lambda q: curl_det(q, f), step=3.4, matt=1.0)


def tail(G, at, low=False):
    """Pferdeschwanz: Bündel mit Haargummi, unten spitz und zerzaust."""
    x, y, z = at
    if low:
        pts = [(x, y, z + 6), (x, y - 14, z - 14), (x, y - 60, z - 22), (x, y - 120, z - 14), (x, y - 172, z - 4)]
    else:
        pts = [(x, y, z + 8), (x, y + 6, z - 22), (x, y - 32, z - 52), (x, y - 100, z - 56), (x, y - 170, z - 40), (x + 3, y - 214, z - 30)]
    rr = [12, 14, 20, 18, 6] if low else [12, 13, 23, 23, 15, 4]
    P, R = spline_through(pts, rr, 5 if G.level == 0 else 2)
    s = 10 if G.level == 0 else (6 if G.level == 1 else 4)
    tube(G, P, R, s, (1.15, 0.85))
    if G.level == 0:
        rnd = dice(131)
        for i in range(8):
            a = i / 8 * 2 * np.pi
            o = np.array([np.cos(a) * 1.1, 0.0, np.sin(a) * 0.8])
            j = slice(5, None, 3)
            q = P[j] + o * R[j][:, None] * 0.9
            q[-1] += [np.cos(a) * 7, -rnd.uniform(0, 24), np.sin(a) * 6]
            G.lock(q, np.repeat(o[None], len(q), 0), 17, 3.2, det0=i * 0.31, shade=rnd.uniform(0.86, 1.0))
        k = 3
        ring(G, P[k], P[k + 1] - P[k - 1], R[k] * 1.12, 4.0, HAT2)


def ring(G, c, axis, r, t, slot, shade=0.8):
    """Haargummi"""
    axis = np.asarray(axis, float) / np.linalg.norm(axis)
    a = np.cross(axis, [1.0, 0.0, 0.01])
    a /= np.linalg.norm(a)
    b = np.cross(axis, a)
    w = np.linspace(0, 2 * np.pi, 11)
    rad = np.cos(w)[:, None] * a + np.sin(w)[:, None] * b
    P = np.stack([c + rad * (r + (t * 0.5 if k == 1 else 0)) + axis * t * (k - 1) for k in range(3)])
    N = np.stack([rad + axis * 0.6 * (k - 1) for k in range(3)])
    G.add(grid(to_world(P), n_world(N.reshape(-1, 3)).reshape(N.shape), HAIR, shade=0.35, det=0.0))


def tube(G, P, R, sides, squash=(1.0, 1.0), slot=HAIR, shade=0.96, twist=0.0):
    """Schlauch entlang eines Wegs, Strähnen laufen längs."""
    P = np.asarray(P, float)
    T = np.gradient(P, axis=0)
    T /= np.maximum(np.linalg.norm(T, axis=1, keepdims=True), 1e-9)
    X = np.array([1.0, 0, 0]) - T * T[:, :1]
    X /= np.maximum(np.linalg.norm(X, axis=1, keepdims=True), 1e-9)
    Z = np.cross(X, T)
    w = np.linspace(0, 2 * np.pi, sides + 1)
    tw = twist * np.arange(len(P))[:, None]
    c, s = np.cos(w[None] + tw)[..., None], np.sin(w[None] + tw)[..., None]
    D = X[:, None] * c * squash[0] + Z[:, None] * s * squash[1]
    Q = P[:, None] + D * np.asarray(R)[:, None, None]
    cov = np.ones(Q.shape[:2])
    cov[-1] = 0.3
    t = np.linspace(0, 1, len(P))[:, None]
    G.add(grid(to_world(Q), n_world(D.reshape(-1, 3)).reshape(D.shape), slot, shade=shade * (1 - 0.1 * t), av=cov, det=np.broadcast_to(w * 0.018, Q.shape[:2])))


def pig(G, sg):
    pts = [(sg * 70, 146, -34), (sg * 92, 146, -40), (sg * 108, 112, -44), (sg * 112, 50, -42), (sg * 108, -10, -36), (sg * 104, -52, -30)]
    P, R = spline_through(pts, [10, 12, 20, 21, 13, 3], 4 if G.level == 0 else 1)
    tube(G, P, R, 9 if G.level == 0 else 5)
    if G.level == 0:
        rnd = dice(140 + sg)
        for i in range(6):
            a = i / 6 * 2 * np.pi
            o = np.array([np.cos(a), 0.0, np.sin(a)])
            q = P[6::4] + o * R[6::4][:, None] * 0.9
            q[-1] += [np.cos(a) * 6, -rnd.uniform(0, 18), np.sin(a) * 6]
            G.lock(q, np.repeat(o[None], len(q), 0), 16, 3.2, det0=i * 0.37, shade=rnd.uniform(0.86, 1))
        ring(G, P[3], P[4] - P[2], R[3] * 1.15, 4.0, HAT2)


def bun(G, c, r):
    """Dutt: gewickelter Knoten aus einem Strang, der sich in einer Spirale legt."""
    c = np.asarray(c, float)
    up = np.array([0, 0.90, -0.42]) if c[1] > 205 else np.array([0, 0.55, -0.83])
    up /= np.linalg.norm(up)
    a = np.array([1.0, 0, 0])
    b = np.cross(up, a)

    def fn(p):
        q = p - c
        h = q @ up
        x, y = q @ a, q @ b
        rad, an = np.hypot(x, y), np.arctan2(y, x)
        d = np.sqrt((rad / 1.0) ** 2 + (h * 1.25) ** 2) - r
        groove = np.cos(an * 1.0 + rad / r * 7.0 + h / r * 3.0)
        return d - 1.8 * groove
    G.blob(fn, c - r * 1.5, c + r * 1.5, 230, lambda q: 0.0012 * np.linalg.norm(q - c, axis=1) + 0.012 * np.arctan2((q - c) @ b, (q - c) @ a) * 0.0 + 0.001 * ((q - c) @ up), step=2.6)


def wisps(G, cnt):
    """lose Härchen an Schläfe und Nacken"""
    rnd = dice(150)
    e = hairline()
    for i in range(cnt):
        sg = 1 if i % 2 else -1
        a = sg * (rnd.uniform(50, 66) if i < 4 else rnd.uniform(118, 165))
        P, N = scalp(np.full(4, a) + sg * np.linspace(0, 6, 4), e(a) * np.linspace(0.92, 1.22 if i < 4 else 1.10, 4), np.array([4, 5, 5, 3.0]))
        G.lock(P, N, 6.5, 1.6, det0=rnd.uniform(0, 3), tip=0.05)


def braid(G, pts, r):
    """Geflochtener Zopf: drei Stränge, die sich übereinander legen."""
    n = 24 if G.level == 0 else 9
    P, _ = spline_through(pts, [0] * len(pts), 12)
    i = np.linspace(0, len(P) - 1, n)
    P = np.stack([np.interp(i, np.arange(len(P)), P[:, k]) for k in range(3)], 1)
    if G.level > 0:
        tube(G, P, np.full(n, r * 0.95), 5 if G.level == 1 else 4)
        return
    t = np.linspace(0, 1, n)
    for k in range(3):
        ph = t * 2 * np.pi * 4.5 + k * 2 * np.pi / 3
        q = P + np.stack([np.sin(ph) * r * 0.62, 0 * ph, np.sin(ph * 2) * r * 0.36], 1)
        tube(G, q, r * 0.56 * (1 - 0.35 * t) * np.where(t > 0.97, 0.3, 1.0), 5, shade=0.98)


def fringe(G):
    """Haarkranz um die Glatze"""
    lv = G.level
    a = np.array([62, 72, 84, 98, 114, 132, 150, 166, 180.0]) if lv == 0 else (np.array([64, 90, 125, 155, 180.0]) if lv == 1 else np.array([66, 120, 180.0]))
    a = np.concatenate([a, 360 - a[:-1][::-1]])
    b = 180 - np.abs(180 - a)
    lo = hairline()(b)
    hi = np.interp(b, [60, 72, 90, 120, 150, 180], [84, 74, 72, 76, 86, 90])
    us = [0, 0.14, 0.5, 0.88, 1.0] if lv == 0 else [0, 0.5, 1.0]
    ok = [0.5, 5.0, 7.0, 5.0, 1.2] if lv == 0 else [0.8, 6.5, 1.5]
    U = np.array(us)[:, None]
    P, _ = scalp(np.broadcast_to(a, (len(us), len(a))), hi + (lo - hi) * U, np.array(ok)[:, None] * np.where(b < 66, 0.4, 1.0))
    N = G.normals(P, wrap=False)
    cov = np.where((U <= 0) | (U >= 1), 0.12, np.where((U < 0.2) | (U > 0.8), 0.7, 1.0)) * np.ones(P.shape[:2])
    G.add(grid(to_world(P), n_world(N.reshape(-1, 3)).reshape(N.shape), HAIR, shade=0.95, av=cov, det=0.082 * np.radians(np.broadcast_to(a, P.shape[:2]))))
    if lv == 0:
        rnd = dice(160)
        for i in range(24):
            q = 66 + 228 * (i + rnd.uniform(-0.3, 0.3)) / 23
            c = 180 - abs(180 - q)
            h, l = np.interp(c, [60, 72, 90, 120, 150, 180], [84, 74, 72, 76, 86, 90]), hairline()(c)
            Q, M = scalp(np.full(4, q) + (6 if q < 180 else -6) * np.linspace(0, 1, 4), h + (l * 1.03 - h) * np.linspace(0.08, 1, 4), np.array([4, 7, 7, 4.0]))
            G.lock(Q, M, 19, 2.6, det0=rnd.uniform(0, 3), shade=rnd.uniform(0.86, 1))


# --- Bärte --------------------------------------------------------------------------------------------------------------------

_BR = {}


def jaw(az, fy, off=0.0):
    """Haut der drei Männergesichter (die jeweils äußerste) um die senkrechte Achse: Winkel ab vorn, Höhe in mm."""
    az, fy = np.broadcast_arrays(np.asarray(az, float), np.asarray(fy, float))
    a = np.radians(az)
    D = np.stack([np.sin(a), 0 * a, np.cos(a)], -1).reshape(-1, 3)
    C = np.stack([0 * a, fy, 0 * a + 6.0], -1).reshape(-1, 3)
    best = None
    for f in ("m", "m2", "m3"):
        g = H.head_sdf(H.FACES[f])
        r = np.full(len(D), 125.0)
        for _ in range(45):
            r = r - np.clip(g(C + D * r[:, None]), -3, 6) * 0.75
        best = r if best is None else np.maximum(best, r)
    P = C + D * best[:, None]
    N = gradient(H.head_sdf(H.FACES["m"]), P, 1.5)
    P = P + N * np.broadcast_to(np.asarray(off, float), az.shape).reshape(-1, 1)
    return P.reshape(az.shape + (3,)), N.reshape(az.shape + (3,))


def patch(G, angs, lo, hi, off, slot=HAIR, rows=6, chin=True, shade=0.95, edge=0.1):
    """Bartfeld zwischen den Höhen lo(a) und hi(a), an allen Rändern ausgefranst; unten rundet es sich unter das Kinn."""
    if G.level:
        angs = angs[::2] if len(angs) % 2 else angs
        rows = 3
    A = np.asarray(angs, float)
    U = np.linspace(0, 1, rows)[:, None]
    lo_, hi_ = np.array([lo(a) for a in A]), np.array([hi(a) for a in A])
    Y = lo_ + (hi_ - lo_) * U
    o = off * np.sin(np.pi * np.clip(0.12 + 0.80 * U, 0, 1)) ** 0.7
    cov = np.ones(Y.shape)
    cov[-1] = edge
    cov[:, 0] = np.minimum(cov[:, 0], edge)
    cov[:, -1] = np.minimum(cov[:, -1], edge)
    o = o * np.clip((104 - np.abs(A)) / 34, 0.15, 1) if chin else o
    o = np.where(cov < 0.5, 0.0, o)
    P, N = jaw(np.broadcast_to(A, Y.shape), Y, o)
    if chin:
        # unter das Kinn ziehen
        Q = P[:1].copy()
        Q[..., 0] *= 0.93
        Q[..., 2] = 6 + (Q[..., 2] - 6) * 0.90
        Q[..., 1] -= 4
        P, N, cov = np.concatenate([Q, P]), np.concatenate([N[:1] * [0.5, 0, 0.5] + [0, -0.8, 0], N]), np.concatenate([cov[:1] * 0.8, cov])
    det = 0.075 * np.radians(np.broadcast_to(A, P.shape[:2]))
    G.add(grid(to_world(P), n_world(N.reshape(-1, 3)).reshape(N.shape), slot, shade=shade, av=cov, det=det))


def beard_locks(G, spec, seed, width=11.0, thick=2.4, length=22.0, out=3.0):
    """Büschel auf dem Bart: spec = [(Winkel, Höhe oben)]"""
    if G.level:
        return
    rnd = dice(seed)
    for a, y in spec:
        a = a + rnd.uniform(-3, 3)
        ys = np.maximum(y - np.linspace(0, 1, 3) * length * rnd.uniform(0.8, 1.2), 4 + 13 * float(smoothstep(8, 45, abs(a))) + 24 * float(smoothstep(45, 98, abs(a))))
        P, N = jaw(np.full(3, a), ys, np.array([1.5, 4.0, 4.0 + out]))
        G.lock(P, N, width * rnd.uniform(0.8, 1.2), thick, det0=rnd.uniform(0, 3), shade=rnd.uniform(0.85, 1.0))


def moustache(G, wide=25.0, high=8.0, droop=5.0, thick=4.0):
    """Schnurrbart aus zwei Flügeln unter der Nase, Haare laufen nach außen."""
    F = H.FACES["m"]
    n = 7 if G.level == 0 else 3
    t = np.linspace(0, 1, n)
    for sg in (1, -1):
        x = sg * (0.8 + wide * t)
        yc = 59.5 - droop * t ** 1.8
        h = high * 0.5 * (1 - 0.72 * t ** 2.2)
        X, Y = np.stack([x, x, x]), np.stack([yc - h, yc, yc + h])
        best = None
        for f in ("m", "m2", "m3"):
            P, N = H.on_skin(H.FACES[f], X, Y)
            best = P if best is None else np.where(P[..., 2:] > best[..., 2:], P, best)
        P = best + np.array([0, 0, 1.0]) * np.array([0.8, thick, 0.6])[:, None, None] * (1 - 0.5 * t[None, :, None])
        N = np.stack([N[0] * [1, 0, 1] + [0, -0.6, 0], N[1], N[2] * [1, 0, 1] + [0, 0.5, 0]])
        cov = np.ones(X.shape)
        cov[0], cov[2], cov[:, -1] = 0.45, 0.35, 0.3
        G.add(grid(to_world(P), n_world(N.reshape(-1, 3)).reshape(N.shape), HAIR, shade=0.95, av=cov, det=np.stack([yc * 0 + k * 0.004 + 0.25 * sg for k in range(3)])))


def build_beard(kind, level):
    G = Hair(level)
    full = [-98, -88, -76, -63, -50, -37, -25, -12, 0, 12, 25, 37, 50, 63, 76, 88, 98]
    cheek = lambda a: 34 + 16 * smoothstep(12, 30, abs(a)) + 46 * smoothstep(40, 96, abs(a))
    low = lambda a: 3 + 11 * smoothstep(10, 45, abs(a)) + 24 * smoothstep(45, 98, abs(a))
    if kind == "stubble":
        patch(G, full, low, lambda a: cheek(a) + 2, 0.9, STUB, edge=0.0)
        moustache_stub(G)
    elif kind == "beard":
        patch(G, full, low, cheek, 7.0)
        moustache(G, 27, 8, 6)
        beard_locks(G, [(a, 27) for a in range(-40, 41, 10)] + [(a, 48) for a in (-88, -78, -66, -54, 54, 66, 78, 88)] + [(a, 14) for a in range(-28, 29, 11)], 201)
    elif kind == "mustache":
        moustache(G, 29, 10.5, 9, 5.0)
    elif kind == "goatee":
        patch(G, [-30, -22, -11, 0, 11, 22, 30], low, lambda a: 33 - abs(a) * 0.1, 7.0)
        beard_locks(G, [(a, 20) for a in (-16, -6, 5, 15)], 202, length=20, out=4)
    elif kind == "sideburns":
        for sg in (1, -1):
            an = [74, 79, 85, 91]
            patch(G, [sg * q for q in (an if sg > 0 else an[::-1])], lambda a: 58 + 0.8 * abs(abs(a) - 82), lambda a: 118, 2.8, chin=False, edge=0.0)
    elif kind == "vandyke":
        moustache(G, 27, 7.5, 3)
        patch(G, [-24, -16, -8, 0, 8, 16, 24], low, lambda a: 33 - abs(a) * 0.15, 9.0)
        beard_locks(G, [(a, 18) for a in (-11, -4, 4, 11)], 203, length=27, out=7)
    elif kind == "chinstrap":
        patch(G, full, low, lambda a: 18 + 60 * smoothstep(48, 94, abs(a)), 4.0, rows=5)
    elif kind == "long":
        patch(G, full, low, lambda a: cheek(a) + 2, 9.0)
        moustache(G, 29, 9, 8, 5.0)

        def body(p):
            x, y, z = p.T
            t = np.clip((25 - y) / 135, 0, 1)
            w, dz, zc = 45 * (1 - t) ** 0.55 + 4, 26 * (1 - t) ** 0.6 + 3, 52 + 26 * t
            d = (np.sqrt((x / w) ** 2 + ((z - zc) / dz) ** 2) - 1) * np.minimum(w, dz)
            d = np.maximum(d, np.maximum(y - 22, -112 - y))
            return d - 1.6 * np.sin(x * 0.55 + 1.5 * np.sin(y * 0.06))
        G.blob(body, (-60, -120, 5), (60, 35, 110), 330, lambda q: q[:, 0] * 0.001, step=3.0)
        beard_locks(G, [(a, 25) for a in range(-44, 45, 11)], 204, length=24)
    return G.done()


def moustache_stub(G):
    n = 6
    x = np.linspace(-26, 26, n * 2 - 1)
    Y = np.stack([52 + 0 * x, 58 - np.abs(x) * 0.12, 64 - np.abs(x) * 0.3])
    P, N = H.on_skin(H.FACES["m2"], np.stack([x] * 3), Y)
    P = P + N * np.array([0.3, 0.8, 0.3])[:, None, None]
    cov = np.array([[0.0], [0.8], [0.0]]) * np.ones(Y.shape)
    cov[:, 0] = cov[:, -1] = 0
    G.add(grid(to_world(P), n_world(N.reshape(-1, 3)).reshape(N.shape), STUB, av=cov))


# --- Brillen -------------------------------------------------------------------------------------------------------------------


def wire(G, pts, r, slot, closed=False, sides=4, shade=1.0, flat=1.0):
    """Draht oder Bügel mit rundem Querschnitt"""
    P = np.asarray(pts, float)
    if closed:
        P = np.concatenate([P, P[:1]])
    T = np.gradient(P, axis=0)
    if closed:
        T[0] = T[-1] = P[1] - P[-2]
    T /= np.maximum(np.linalg.norm(T, axis=1, keepdims=True), 1e-9)
    ref = np.array([0.0, 0, 1.0]) if closed else np.array([0.0, 1.0, 0])
    A = ref - T * (T @ ref)[:, None]
    A /= np.maximum(np.linalg.norm(A, axis=1, keepdims=True), 1e-9)
    B = np.cross(T, A)
    w = np.linspace(0, 2 * np.pi, sides + 1) + np.pi / 4
    D = A[:, None] * np.cos(w)[None, :, None] + B[:, None] * np.sin(w)[None, :, None] * flat
    Q = P[:, None] + D * r
    G.add(grid(to_world(Q), n_world(D.reshape(-1, 3)).reshape(D.shape), slot, shade=shade))


def build_glasses(kind, level):
    G = Hair(level)
    n = 14 if level == 0 else 7
    w = np.linspace(0, 2 * np.pi, n, endpoint=False)
    slot = METAL if kind == "aviator" else FRAME
    #        halbe Breite, Höhe, Exponent (2 rund .. 5 eckig), Draht, Höhe der Mitte
    a, b, e, r, dy = {"round": (20.5, 20, 2.0, 1.2, 0), "square": (23, 17.5, 4.5, 1.6, 0), "thick": (23.5, 19, 3.4, 2.7, 0), "aviator": (25, 21.5, 2.5, 1.0, -3),
                      "shades": (26, 20, 3.4, 2.2, 0), "cateye": (23.5, 17, 2.8, 1.8, 1)}[kind]
    zf = lambda x: 98.5 - 0.0032 * x * x
    for sg in (1, -1):
        c, s = np.cos(w), np.sin(w)
        x = a * np.sign(c) * np.abs(c) ** (2 / e)
        y = b * np.sign(s) * np.abs(s) ** (2 / e)
        if kind == "cateye":
            y = y + 7.5 * smoothstep(4, 24, x) * (y > -4)
        if kind == "aviator":
            y = np.where(y < 0, y * (1 + 0.12 * (x < 0)), y * 0.80)
            x = x * np.where(y < 0, 0.93, 1.0)
        X = sg * (34.0 + x)
        P = np.stack([X, 113.0 + dy + y, zf(X)], 1)
        wire(G, P, r, slot, closed=True, sides=4 if level == 0 else 3)
        if kind in ("shades", "aviator"):
            m = np.concatenate([[[sg * 34, 113 + dy, zf(34) + 1.6]], P])
            G.add(dict(pos=to_world(m), nrm=n_world(np.stack([sg * 0.0 + (m[:, 0] - sg * 34) * 0.012, (m[:, 1] - 113) * 0.012, np.ones(len(m))], 1)), shade=np.ones(len(m)), slot=np.full(len(m), LENS),
                       au=np.zeros(len(m)), av=np.ones(len(m)), idx=np.array([[0, 1 + i, 1 + (i + 1) % n][::sg] for i in range(n)])))
        # Bügel bis hinter das Ohr
        xo = sg * (34 + a)
        wire(G, [(xo, 117 + dy, zf(xo)), (sg * 72, 119, 60), (sg * 79.5, 118, 6), (sg * 78, 108, -20)], max(r, 1.3), slot, flat=1.0 if kind != "thick" else 1.0)
    wire(G, [(-(34 - a) - 0.5, 117 + dy, zf(10)), (-4, 120 + dy, 101.5), (4, 120 + dy, 101.5), (34 - a + 0.5, 117 + dy, zf(10))], r, slot)
    if kind == "aviator":
        wire(G, [(-20, 129.5, zf(20)), (0, 128.5, 101), (20, 129.5, zf(20))], r, slot)
    return G.done()


# --- Hüte ---------------------------------------------------------------------------------------------------------------------


def hat_edge(front, side, back):
    return lambda az: np.interp(np.abs((np.asarray(az, float) + 180.0) % 360.0 - 180.0), [0, 40, 90, 140, 180], [front, front + 1.5, side, back - 2, back])


def visor(G, slot, y=170.0, length=62.0, wide=72.0, curve=16.0, drop=10.0, back=False, thick=2.6, shade=1.0, base=88.0):
    """Schirm: gewölbtes Blatt mit Ober- und Unterseite."""
    n, m = (11, 4) if G.level == 0 else (5, 2)
    u, v = np.meshgrid(np.linspace(-1, 1, n), np.linspace(0, 1, m))
    sg = -1.0 if back else 1.0
    ph = np.radians(u * 62)
    x = np.sin(ph) * (wide + 3 * v)
    z0 = base * np.cos(ph) - 2
    z = z0 + length * v * np.cos(ph * 0.92) ** 0.8
    yy = y - curve * u * u * (0.5 + 0.5 * v) - drop * v ** 1.3
    P = np.stack([x, yy, z * sg - (8 if back else 0)], -1)
    N = np.broadcast_to(np.array([0, 1.0, 0.18 * sg]), P.shape) + np.stack([u * 0.35, 0 * u, 0 * u], -1)
    G.add(grid(to_world(P), n_world(N.reshape(-1, 3)).reshape(N.shape), slot, shade=shade))
    if G.level < 2:
        Q = P - np.array([0, thick, 0])
        G.add(grid(to_world(Q), n_world(-N.reshape(-1, 3)).reshape(N.shape), slot, shade=shade * 0.5))
        E = np.stack([P[-1], Q[-1]])
        G.add(grid(to_world(E), n_world(np.stack([P[-1] - C0] * 2).reshape(-1, 3)).reshape(E.shape), slot, shade=shade * 0.9))


def band(G, edge, off0, off1, up, slot, shade=0.95, rib=False, bulge=0.0, n=30):
    """Band um den Kopf auf dem Hutrand: von `edge` aus `up` Grad nach oben."""
    if G.level == 2:
        off0, off1 = off0 + 5.0, off1 + 5.0
    na = n if G.level == 0 else (14 if G.level == 1 else 8)
    az = np.linspace(-180, 180, na + 1)
    us = np.linspace(0, 1, 5 if G.level == 0 and bulge else 2)
    A, U = np.meshgrid(az, us)
    P, N = scalp(A, edge(A) - up * U, off0 + (off1 - off0) * U + bulge * np.sin(np.pi * U) ** 0.6)
    N = N + np.array([0, 1.0, 0]) * (U[..., None] - 0.5) * (1.2 if bulge else 0)
    G.add(grid(to_world(P), n_world(N.reshape(-1, 3)).reshape(N.shape), slot, shade=shade, au=1.0 if rib else 0.0, det=0.10 * np.radians(A)))
    if G.level == 0:
        Q, _ = scalp(A[:1], edge(A[:1]) - up * 0.15, off0 - 6.0)
        R = np.concatenate([P[:1], Q])
        M = np.broadcast_to(np.array([0, -1.0, 0]), R.shape)
        G.add(grid(to_world(R), M, slot, shade=shade * 0.45))
        if bulge:
            Q, _ = scalp(A[-1:], edge(A[-1:]) - up * 0.98, np.zeros(A[-1:].shape) + off1 - 5.0)
            R = np.concatenate([P[-1:], Q])
            G.add(grid(to_world(R), -M, slot, shade=shade * 0.7))


def build_hat(kind, level):
    G = Hair(level)
    rib = lambda A, U, P: 0.10 * np.radians(A)
    if kind in ("cap", "capback"):
        e = hat_edge(64, 76, 92)
        off = lambda a, u: 9.0 + 5.0 * (1 - u) + 7.0 * bell(0 if kind == "cap" else 180, 48, np.abs((a + 180) % 360 - 180)) * bell(0.55, 0.32, u) - 0.9 * np.maximum(np.cos(np.radians(a * 6)), 0) ** 24
        G.cap(e, off, slot=HAT, fray=1.0, n=(48, 6, 0), under=6)
        band(G, e, 9.4, 9.8, 8, HAT, shade=0.92)
        visor(G, HAT2, 187 if kind == "cap" else 146, back=kind == "capback", wide=80, base=99 if kind == "cap" else 88)
        if level == 0:
            G.blob(lambda p: ell(p, (0, 245.5, -14), (6.5, 3, 6.5)), (-9, 240, -24), (9, 250, -4), 30, lambda q: q[:, 0] * 0, HAT2, step=2)
    elif kind == "beanie":
        e = hat_edge(70, 84, 100)
        off = lambda a, u: 8.0 + 9.0 * (1 - u) ** 1.3 + 7 * bell(180, 70, np.abs((a + 180) % 360 - 180)) * (1 - u) ** 1.0
        G.cap(e, off, slot=HAT, fray=1.0, n=(36, 7, 0), au=1.0, det=rib)
        band(G, e, 10.5, 10.5, 21, HAT2, shade=0.95, rib=True, bulge=3.5, n=36)
    elif kind == "flatcap":
        e = hat_edge(64, 76, 92)
        off = lambda a, u: 8.0 + 15 * bell(0, 60, a) * bell(0.75, 0.35, u) + 8 * bell(0.55, 0.3, u) - 6 * (1 - u)
        G.cap(e, off, slot=HAT, fray=1.0, n=(34, 6, 0), under=6)
        visor(G, HAT, 187, 40, 80, 17, 14, shade=0.93, base=98)
        if level == 0:
            G.blob(lambda p: ell(p, (0, 236, -14), (6, 3, 6)), (-9, 230, -24), (9, 242, -4), 26, lambda q: q[:, 0] * 0, HAT, step=2)
    elif kind == "bucket":
        e = hat_edge(66, 80, 92)
        off = lambda a, u: 9.0 + 11 * smoothstep(0.32, 0.55, u) * (1 - 0.8 * smoothstep(0.6, 1.0, u)) + 3 * (1 - u)
        G.cap(e, off, slot=HAT, fray=1.0, n=(34, 7, 0))
        brim(G, e, 9.0, 46, 26, HAT2)
    elif kind == "beret":
        e = hat_edge(62, 74, 96)
        off = lambda a, u: 5 + 34 * bell(0.70, 0.24, u) * (1 + 0.25 * np.cos(np.radians(a - 140))) + 6 * (1 - u)
        G.cap(e, off, slot=HAT, fray=1.0, n=(34, 9, 0), under=4)
        band(G, e, 6.5, 6.5, 6, HAT2, shade=0.85)
        if level == 0:
            wire(G, [(0, 233, -14), (0, 243, -13), (1.5, 248, -12)], 2.0, HAT2)
    elif kind == "scarf":
        # Kopftuch: über die Stirn bis tief in den Nacken, weicher Faltenwurf, Tuchenden im Nacken
        e = lambda az: np.interp(np.abs((np.asarray(az, float) + 180) % 360 - 180), [0, 40, 62, 90, 130, 180], [59, 68, 98, 124, 140, 146])
        off = lambda a, u: 7.0 + 6 * (1 - u) + 1.6 * np.sin(np.radians(a * 5) + u * 7) * u + 9 * bell(180, 55, np.abs((a + 180) % 360 - 180)) * bell(0.8, 0.3, u)
        G.cap(e, off, slot=HAT, fray=1.0, n=(40, 9, 0), under=5)
        band(G, e, 7.6, 8.0, 9, HAT2, shade=0.95)
        if level < 2:
            tube(G, *spline_through([(0, 52, -86), (6, 20, -104), (14, -30, -104), (20, -78, -98)], [13, 17, 20, 13], 3 if level == 0 else 1), 8 if level == 0 else 4, (1.3, 0.55), HAT2)
            tube(G, *spline_through([(0, 52, -86), (-10, 26, -102), (-20, -14, -100), (-26, -52, -94)], [12, 15, 17, 11], 3 if level == 0 else 1), 8 if level == 0 else 4, (1.3, 0.55), HAT2)
    elif kind in ("police_cap", "driver_cap"):
        pol = kind == "police_cap"
        n = 32 if level == 0 else (14 if level == 1 else 8)
        az = np.linspace(-180, 180, n + 1)
        A = np.radians(az)
        #  (Höhe, Halbbreite, Tiefe, Mitte z): Band, ausladender Teller, flacher Deckel
        prof = [(160, 85, 99, -4), (188, 85.5, 99.5, -4), (201, 91, 104, -4), (221, 104, 116, -3), (229, 103, 115, -3), (235, 90, 101, -4), (238, 60, 68, -4), (239, 0.5, 0.5, -4)]
        if not pol:
            prof = [(160, 85, 99, -4), (186, 85.5, 99.5, -4), (198, 90, 103, -4), (217, 99, 111, -4), (225, 98, 110, -4), (232, 86, 97, -5), (235, 58, 64, -5), (236, 0.5, 0.5, -5)]
        P = np.array([[(rx * math.sin(a), y + (9 if pol else 6) * math.cos(a) * float(smoothstep(190, 228, y)), zc + rz * math.cos(a)) for a in A] for y, rx, rz, zc in prof])
        N = G.normals(P)
        if level == 2:
            G.add(grid(to_world(P[[0, 1, 3, 5, 7]]), n_world(N[[0, 1, 3, 5, 7]].reshape(-1, 3)).reshape(5, -1, 3), HAT))
        else:
            G.add(grid(to_world(P), n_world(N.reshape(-1, 3)).reshape(N.shape), HAT))
        bp = np.array([[((86.5 + b) * math.sin(a), y, -4 + (100.5 + b) * math.cos(a)) for a in A] for y, b in ((160, 0), (173, 0.6), (187, 0))])
        G.add(grid(to_world(bp), n_world(G.normals(bp).reshape(-1, 3)).reshape(bp.shape), HAT2, shade=0.95))
        visor(G, HAT2, 164, 46, 80, 6, 22, shade=0.85, base=98)
        if level == 0:
            q = [(78 * math.sin(a), 166 + 3 * math.cos(a * 2), -4 + 103 * math.cos(a)) for a in np.radians(np.linspace(-62, 62, 11))]
            wire(G, q, 1.8, METAL if pol else HAT2, sides=4)
            for sg in (1, -1):
                G.blob(lambda p, sg=sg: ell(p, (sg * 76, 166, 45), (4, 4, 4)), (sg * 76 - 6, 160, 39), (sg * 76 + 6, 172, 51), 20, lambda q: q[:, 0] * 0, METAL, step=1.6)
            if pol:
                star = lambda p: np.maximum(np.hypot(p[:, 0], p[:, 1] - 206) - 13 - 2.2 * np.cos(np.arctan2(p[:, 0], p[:, 1] - 206) * 8), np.abs(p[:, 2] - 106) - 4 + 0.10 * np.hypot(p[:, 0], p[:, 1] - 206))
                G.blob(star, (-19, 187, 98), (19, 225, 113), 90, lambda q: q[:, 0] * 0, BADGE, step=1.8)
    elif kind == "hood_up":
        e = lambda az: np.interp(np.abs((np.asarray(az, float) + 180) % 360 - 180), [0, 35, 58, 72, 90, 130, 180], [50, 58, 92, 128, 146, 150, 152])
        off = lambda a, u: 15 + 6 * (1 - u) + 13 * bell(94, 26, np.abs((a + 180) % 360 - 180)) * smoothstep(0.35, 0.7, u) + 12 * bell(180, 60, np.abs((a + 180) % 360 - 180)) * bell(0.45, 0.3, u) + 7 * bell(0, 60, a) * smoothstep(0.5, 1.0, u)
        P = G.cap(e, off, slot=HAT, fray=1.0, n=(38, 9, 0))
        # Rand um das Gesicht: Wulst mit Futter
        if level < 2:
            k = [i for i, q in enumerate(np.linspace(-180, 180, P.shape[1])) if abs(q) < 118]
            rim = P[-1, k[0]:k[-1] + 1]
            wire(G, rim, 5.0, HAT2, sides=6 if level == 0 else 3, shade=0.92)
            inn = np.stack([rim, C0 + (rim - C0) * [0.88, 0.94, 0.80]])
            G.add(grid(to_world(inn), n_world((C0 - inn).reshape(-1, 3)).reshape(inn.shape), HAT, shade=0.35))
        # Kragen der Kapuze: vom Kiefer auf die Schultern
        na = 25 if level == 0 else 9
        w = np.radians(np.linspace(52, 308, na))
        rows = [(70, 80, 80, -14), (20, 84, 82, -16), (-22, 92, 88, -24), (-58, 98, 86, -34)]
        Q = np.array([[(rx * math.sin(a), y - 18 * max(math.cos(a), 0), zc + rz * math.cos(a)) for a in w] for y, rx, rz, zc in rows])
        N = G.normals(Q, wrap=False)
        G.add(grid(to_world(Q), n_world(N.reshape(-1, 3)).reshape(N.shape), HAT, shade=0.95))
        if level < 2:
            G.add(grid(to_world(Q - N * 6), n_world(-N.reshape(-1, 3)).reshape(N.shape), HAT, shade=0.45))
    elif kind == "hardhat":
        e = hat_edge(66, 80, 88)
        ridge = lambda a, u, P=None: 5.0 * np.maximum(1 - np.abs(np.sin(np.radians(a)) * np.sin(np.radians(e(a) * u))) / 0.16, 0) ** 0.5
        G.cap(e, lambda a, u: 15 + 4 * (1 - u) + ridge(a, u), slot=HAT, fray=1.0, n=(44, 7, 0))
        brim(G, e, 15, 13, 4, HAT, front=26)
        band(G, e, 6, 6, 8, HAT2, shade=0.6)
    elif kind == "headphones":
        a = np.linspace(0, np.pi, (15, 7, 5)[level])
        mid = np.stack([87 * np.cos(a), 112 + 127 * np.sin(a) ** 0.92, 0 * a - 8], 1)
        for k, (r, sl) in enumerate(((5.0, HAT2),)):
            P = np.stack([mid + np.array([0, 0, z]) + np.stack([np.cos(a), np.sin(a), 0 * a], 1) * q for z, q in ((-13, 0), (-11, 4), (0, 6), (11, 4), (13, 0), (0, -3), (-13, 0))], 1)
            N = np.stack([np.array([0, 0, z]) + np.stack([np.cos(a), np.sin(a), 0 * a], 1) * q for z, q in ((-0.8, 0.5), (-0.4, 1), (0, 1), (0.4, 1), (0.8, 0.5), (0, -1), (-0.8, 0.5))], 1)
            G.add(grid(to_world(P), n_world(N.reshape(-1, 3)).reshape(N.shape), sl, shade=0.95))
        for sg in (1, -1):
            n = (16, 7, 5)[level]
            w = np.linspace(0, 2 * np.pi, n + 1)
            pr = [(78, 25, HAT2), (80, 31, HAT2), (88, 32, HAT2), (90, 27, HAT2), (90, 29, HAT), (100, 29, HAT), (104, 24, HAT), (105, 0.5, HAT)]
            if level == 2:
                pr = [(80, 31, HAT2), (89, 31, HAT2), (90, 29, HAT), (103, 26, HAT), (105, 0.5, HAT)]
            for sl in (HAT2, HAT):
                rr = [(x, r) for x, r, q in pr if q == sl]
                P = np.array([[(sg * x, 103 + 1.18 * r * math.cos(b), -8 + r * math.sin(b)) for b in w] for x, r in rr])
                dx, dr = np.gradient([q[0] for q in rr]), np.gradient([q[1] for q in rr])
                N = np.array([[(-sg * dr[i], dx[i] * math.cos(b), dx[i] * math.sin(b)) for b in w] for i in range(len(rr))])
                G.add(grid(to_world(P), n_world(N.reshape(-1, 3)).reshape(N.shape), sl, shade=0.85 if sl == HAT2 else 1.0))
    return G.done()


def brim(G, e, off, wide, drop, slot, front=0.0):
    """Krempe rundum, Ober- und Unterseite"""
    na = 32 if G.level == 0 else (14 if G.level == 1 else 8)
    az = np.linspace(-180, 180, na + 1)
    P0, _ = scalp(az, e(az) - 1.5, np.full(len(az), off - 1.0))
    d = (P0 - C0) * [1, 0, 1]
    d /= np.linalg.norm(d, axis=1, keepdims=True)
    fr = front * bell(0, 45, az)
    rows = []
    for t in ((0, 0.5, 1.0) if G.level == 0 else (0, 1.0)):
        rows.append(P0 + d * ((wide + fr) * t)[:, None] - np.array([0, 1.0, 0]) * (drop * t ** 0.8 + 0.25 * fr * t)[:, None])
    P = np.stack(rows)
    N = np.broadcast_to(np.array([0, 1.0, 0]) + d * drop / max(wide, 1), P.shape)
    G.add(grid(to_world(P), n_world(N.reshape(-1, 3)).reshape(N.shape), slot, shade=0.96))
    if G.level < 2:
        Q = P - np.array([0, 2.6, 0])
        G.add(grid(to_world(Q), n_world(-N.reshape(-1, 3)).reshape(N.shape), slot, shade=0.5))
        R = np.stack([P[-1], Q[-1]])
        G.add(grid(to_world(R), np.stack([d, d]), slot, shade=0.85))
