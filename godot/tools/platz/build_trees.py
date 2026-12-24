"""Bäume des Vorzeige-Platzes (Auftrag 68): Gerüst, Rinde, Zweigkarten, vier Arten von Fernsicht.

  blender -b --python tools/platz/bake_twigs.py -- <Quellen> <Zweige>       (Zweigbilder, einmal)
  python3 tools/platz/build_trees.py <Zweige> [--nur=platane_a] [--keine-bilder]     danach `godot --headless --path . --import`

Das Gerüst wächst zu Punkten im Kronenraum hin (Space Colonization, Runions 2007), die Dicke folgt der Summe der Äste darüber. An dünnen Ästen sitzen
Karten mit Zweigbildern. Je Baum drei Stufen: 0 nah, 1 mittel (weniger, größere Karten), 2 fern (Bild eines ganzen Astes). Maße in Metern, Höhe rund TOP.

Farbe je Ecke, Laub: R = Verdeckung (0 innen), G = Zufall je Karte, B = Phase im Wind, A = wie frei die Ecke flattert (0 am Ansatz).
Holz: R = Verdeckung, G = Anteil Borke (unten am Stamm), B = Phase, A = wie dünn der Ast ist.
"""
import math
import random
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter
from scipy.spatial import cKDTree

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from glb import Material, Node, Primitive, Writer  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "assets/platz/natur"

# Kronenraum: Liste von Kugeln (x, y, z, Radius, Stauchung); `trunk` Stammverlauf bis zur Gabel, `r` Halbmesser am Fuß,
# `cards` Karten der Stufe 0, `size` Kantenlänge einer Karte, `hang` Hängen der Zweige, `points` Ziele, `uv` Rindenkachel in Metern
SPECIES = {
    "platane_a": dict(bild="platane", seed=4, r=0.40, trunk=[(0, 0, 0), (0.05, 1.6, 0.04), (0.02, 3.4, 0.10), (0.10, 4.7, 0.05)],
                      crown=[(0, 9.6, 0, 4.3, 1.0), (2.6, 8.2, 1.0, 2.9, 0.85), (-2.7, 8.6, 1.2, 2.8, 0.85), (0.3, 8.4, -2.9, 2.8, 0.85), (0.8, 12.2, 0.6, 2.9, 1.0), (-1.5, 11.6, -1.0, 2.6, 0.9), (0.6, 7.6, 3.0, 2.2, 0.8)],
                      wide=1.28, points=1900, cards=6600, size=1.0, hang=0.25, uv=1.5),
    "platane_b": dict(bild="platane", seed=11, r=0.44, trunk=[(0, 0, 0), (-0.06, 1.5, 0.03), (-0.16, 3.0, 0.02), (-0.10, 4.1, 0.12)],
                      crown=[(0.4, 9.4, 0.2, 4.0, 1.05), (-3.0, 7.7, -0.6, 2.7, 0.8), (2.9, 8.8, -1.2, 2.8, 0.85), (1.6, 7.6, 2.8, 2.5, 0.8), (-1.4, 9.0, 2.6, 2.5, 0.9), (-0.4, 12.4, -0.2, 2.8, 0.95), (1.9, 11.4, 0.9, 2.4, 0.9)],
                      wide=1.28, points=1900, cards=6600, size=1.0, hang=0.25, uv=1.5),
    "platane_c": dict(bild="platane", seed=23, r=0.37, trunk=[(0, 0, 0), (0.03, 1.8, -0.03), (0.12, 3.8, -0.02), (0.06, 5.2, 0.05)],
                      crown=[(0, 10.4, 0, 3.7, 1.15), (2.4, 9.0, -1.4, 2.5, 0.9), (-2.4, 9.4, -0.8, 2.5, 0.9), (0.2, 8.6, 2.6, 2.5, 0.85), (0.2, 13.0, 0.2, 2.4, 1.0)],
                      wide=1.22, points=1600, cards=5600, size=1.0, hang=0.25, uv=1.5),
    "linde": dict(bild="linde", seed=31, r=0.27, trunk=[(0, 0, 0), (0.03, 1.4, 0.02), (0.02, 2.8, 0.0)],
                  crown=[(0, 6.0, 0, 2.9, 1.1), (0.2, 8.6, 0.1, 2.3, 1.2), (1.0, 4.9, 1.0, 1.9, 0.8), (-1.1, 4.9, -0.8, 1.9, 0.8), (0, 10.4, 0, 1.3, 1.0)],
                  points=1200, cards=4600, size=0.80, hang=0.35, uv=1.2),
    "ahorn": dict(bild="ahorn", seed=41, r=0.26, trunk=[(0, 0, 0), (-0.03, 1.3, 0.03), (0.02, 2.7, 0.0)],
                  crown=[(0, 6.4, 0, 3.2, 1.0), (1.8, 5.6, 0.8, 2.2, 0.85), (-1.8, 5.8, 0.6, 2.2, 0.85), (0, 5.6, -2.0, 2.1, 0.85), (0.2, 8.8, 0, 2.1, 0.9)],
                  points=1200, cards=4400, size=0.85, hang=0.2, uv=1.2),
    "birke": dict(bild="birke", seed=51, r=0.15, trunk=[(0, 0, 0), (0.05, 2.0, 0.0), (0.10, 4.5, 0.05), (0.06, 7.0, 0.0), (0.1, 9.0, 0.02)],
                  crown=[(0.1, 6.0, 0, 2.1, 1.3), (0.1, 8.8, 0, 1.6, 1.3), (0.9, 5.0, 0.5, 1.5, 1.0), (-0.9, 5.4, -0.4, 1.5, 1.0)],
                  points=700, cards=2700, size=0.75, hang=1.5, uv=0.9),
    "robinie": dict(bild="robinie", seed=61, r=0.24, trunk=[(0, 0, 0), (0.05, 1.4, 0.03), (0.16, 3.0, 0.0)],
                    crown=[(1.4, 6.4, 0.3, 1.9, 0.75), (-1.4, 7.2, 0.6, 2.0, 0.8), (0.2, 6.2, -1.7, 1.8, 0.75), (0.2, 9.4, 0.1, 2.1, 0.85), (-0.5, 5.6, 1.9, 1.6, 0.7), (1.3, 8.4, -1.0, 1.6, 0.8)],
                    points=900, cards=2900, size=0.85, hang=0.5, uv=1.1),
    "pappel": dict(bild="linde", seed=71, r=0.26, trunk=[(0, 0, 0), (0.0, 2.5, 0.03), (0.05, 6.0, 0.0), (0.0, 10.0, 0.04), (0.0, 13.0, 0.0)],
                   crown=[(0, 5.0, 0, 1.25, 1.9), (0, 8.4, 0, 1.45, 1.9), (0, 11.6, 0, 1.15, 1.9)],
                   points=1000, cards=3900, size=0.72, hang=-0.9, uv=1.2),
}


def unit(v):
    return v / (np.linalg.norm(v, axis=-1, keepdims=True) + 1e-12)


class Skeleton:
    def __init__(self, k):
        self.rng = np.random.default_rng(k["seed"])
        self.k = k
        self.pos, self.parent = [], []
        self.grow()
        self.thicken()

    def grow(self):
        k, rng = self.k, self.rng
        step = 0.30
        tr = np.array(k["trunk"], float)
        s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(tr, axis=0), axis=1))]
        for d in np.arange(0, s[-1], step):
            self.pos.append(np.array([np.interp(d, s, tr[:, c]) for c in range(3)]))
            self.parent.append(len(self.pos) - 2)
        pts = []                                                  # Ziele: außen dichter als innen
        vol = np.array([c[3] ** 2 for c in k["crown"]])
        while len(pts) < k["points"]:
            c = k["crown"][rng.choice(len(vol), p=vol / vol.sum())]
            d = unit(rng.standard_normal(3)) * rng.random() ** 0.28 * c[3]
            p = np.array(c[:3]) + d * (1, c[4], 1)
            pts.append(p)
        pts = np.array(pts)
        alive = np.ones(len(pts), bool)
        last = np.zeros((len(pts), 3))
        first = max(2, len(self.pos) - (3 if len(tr) < 5 else int(len(self.pos) * 0.62)))
        for it in range(170):
            P = np.array(self.pos)
            tree = cKDTree(P[first:])
            d, i = tree.query(pts[alive])
            near = d < (30.0 if it < 14 else 4.0)
            idx = i[near] + first
            dirs = unit(pts[alive][near] - P[idx])
            acc = np.zeros_like(P)
            np.add.at(acc, idx, dirs)
            new = 0
            for n in np.unique(idx):
                back = unit(P[n] - P[self.parent[n]]) if self.parent[n] >= 0 else np.array((0, 1.0, 0))
                g = unit(unit(acc[n]) + 0.55 * back + rng.standard_normal(3) * 0.16 + (0, 0.10, 0))
                q = P[n] + g * step
                self.pos.append(q)
                self.parent.append(int(n))
                new += 1
            d, _ = cKDTree(np.array(self.pos[-new:]) if new else P).query(pts[alive])
            a = np.flatnonzero(alive)
            alive[a[d < 0.55]] = False
            if not alive.any() or new == 0 or len(self.pos) > 14000:
                break
        self.pos = np.array(self.pos)
        self.parent = np.array(self.parent)
        # Doppelgänger (fast derselbe Punkt mit demselben Elternteil) weglassen
        keep = np.ones(len(self.pos), bool)
        kids = {}
        for n, p in enumerate(self.parent):
            kids.setdefault(p, []).append(n)
        for p, ks in kids.items():
            for a in range(len(ks)):
                for b in range(a):
                    if keep[ks[b]] and np.linalg.norm(self.pos[ks[a]] - self.pos[ks[b]]) < 0.12:
                        keep[ks[a]] = False
        for n in range(len(self.pos)):
            if self.parent[n] >= 0 and not keep[self.parent[n]]:
                keep[n] = False
        new = np.cumsum(keep) - 1
        self.parent = np.where(self.parent[keep] >= 0, new[self.parent[keep]], -1)
        self.pos = self.pos[keep]

    def thicken(self):
        n = len(self.pos)
        ex = 2.45
        w = np.zeros(n)
        kids = [[] for _ in range(n)]
        for i in range(n - 1, 0, -1):
            kids[self.parent[i]].append(i)
        order = range(n - 1, -1, -1)
        for i in order:
            w[i] = max(w[i], 0.0065 ** ex)
            if self.parent[i] >= 0:
                w[self.parent[i]] += w[i]
        r = w ** (1 / ex)
        base = r[len(self.k["trunk"])]
        self.r = r * (1 + (self.k["r"] / base - 1) * np.clip((r - 0.007) / (base - 0.007), 0, 1) ** 0.6)
        self.kids = [sorted(c, key=lambda q: -self.r[q]) for c in kids]
        # glätten: jeder Knoten rückt zwischen Elternteil und dickstes Kind
        for _ in range(3):
            q = self.pos.copy()
            for i in range(1, n):
                if self.kids[i]:
                    q[i] = self.pos[i] * 0.5 + (self.pos[self.parent[i]] + self.pos[self.kids[i][0]]) * 0.25
            self.pos = q
        # Schwere: dünne lange Äste hängen ein wenig durch
        self.dist = np.zeros(n)
        for i in range(1, n):
            self.dist[i] = self.dist[self.parent[i]] + np.linalg.norm(self.pos[i] - self.pos[self.parent[i]])

    def chains(self):
        """Astzüge: jeder folgt immer dem dicksten Kind, die übrigen beginnen einen neuen Zug am Elternknoten."""
        out, stack = [], [(0, None)]
        while stack:
            i, start = stack.pop()
            c = [] if start is None else [start]
            while True:
                c.append(i)
                for q in self.kids[i][1:]:
                    stack.append((q, i))
                if not self.kids[i]:
                    break
                i = self.kids[i][0]
            out.append(c)
        return out


def wood(sk, k, min_r, div, shade):
    """Röhren je Astzug; `div` teilt die Zahl der Ecken."""
    P, N, C, U, I = [], [], [], [], []
    base = 0
    rng = np.random.default_rng(5)
    lump = rng.random(4) * 6.28
    for c in sk.chains():
        c = [n for j, n in enumerate(c) if j == 0 or sk.r[n] >= min_r]
        if len(c) < 2 or sk.r[c[1]] < min_r:
            continue
        p = sk.pos[c]
        r = sk.r[c].copy()
        if c[0] != 0:
            r[0] = min(r[0], r[1] * 1.25)                      # Ansatz steckt im dickeren Ast
        if div > 1 and len(c) > 4:
            pick = sorted(set(list(range(0, len(c), div)) + [len(c) - 1]))
            p, r = p[pick], r[pick]
        if c[0] == 0:                                          # Wurzelanlauf: feinere Ringe am Fuß
            foot = [(-0.12, 1.75), (0.0, 1.55), (0.10, 1.30), (0.22, 1.14), (0.42, 1.04)] if div == 1 else [(-0.1, 1.6), (0.22, 1.12)]
            p = np.vstack([[p[0] + (0, y, 0) for y, _ in foot], p[p[:, 1] > 0.5]])
            r = np.r_[[r[0] * f for _, f in foot], r[-(len(p) - len(foot)):]]
        big = r[:2].max()
        n = int(np.clip(round(big * 46), 4, 20) / (1 if div == 1 else 1.7))
        n = max(n, 3)
        tang = unit(np.gradient(p, axis=0))
        u = unit(np.cross(tang[0], (0.31, 0.2, 0.93)))
        L = 0.0
        tiles = max(1, round(6.283 * big / k["uv"])) if big > 0.13 else max(0.12, 6.283 * big / k["uv"])
        for j in range(len(p)):
            u = unit(u - tang[j] * np.dot(u, tang[j]))
            w = np.cross(tang[j], u)
            if j:
                L += np.linalg.norm(p[j] - p[j - 1])
            for a in range(n + 1):
                t = a / n * 6.2832
                bump = 1.0
                if big > 0.12:                                 # kein Rohr: Wülste, die sich langsam drehen, am Fuß Wurzeln
                    bump += 0.05 * math.sin(3 * t + lump[0] + L * 0.5) + 0.035 * math.sin(5 * t + lump[1] - L * 0.8)
                    if c[0] == 0:
                        bump += 0.13 * max(0.0, 1 - p[j][1] / 0.45) * math.sin(5 * t + lump[2]) * (p[j][1] < 0.45)
                d = math.cos(t) * u + math.sin(t) * w
                P.append(p[j] + d * r[j] * bump)
                N.append(d)
                U.append((a / n * tiles, L / k["uv"]))
                y = p[j][1]
                crust = np.clip(1.0 - y / 2.4, 0, 1) if r[j] > 0.08 else 0.0
                C.append((shade(p[j] + d * r[j], d, wood=True), crust, (p[0][0] * 0.13 + p[0][2] * 0.21) % 1.0, np.clip(1 - r[j] / 0.12, 0, 1)))
        for j in range(len(p) - 1):
            for a in range(n):
                q = base + j * (n + 1) + a
                I += [q, q + n + 1, q + 1, q + 1, q + n + 1, q + n + 2]
        base += len(p) * (n + 1)
    return [np.array(x, np.float32) for x in (P, N, C, U)] + [np.array(I, np.uint32)]


class Shade:
    """Verdeckung aus der Dichte der Karten: wie viel Himmel kommt an diese Stelle."""
    def __init__(self, centers, weight):
        self.lo = centers.min(0) - 1.5
        self.h = 0.4
        n = np.ceil((centers.max(0) + 1.5 - self.lo) / self.h).astype(int)
        g = np.zeros(n)
        np.add.at(g, tuple(((centers - self.lo) / self.h).astype(int).T), weight)
        self.g = gaussian_filter(g, 0.9)
        self.n = n
        d = []
        for el, m in ((0.12, 6), (0.7, 5), (1.35, 2)):
            for a in range(m):
                w = 6.283 * a / m + el
                d.append((math.cos(w) * math.cos(el), math.sin(el), math.sin(w) * math.cos(el)))
        self.dirs = np.array(d)

    def __call__(self, p, nrm, wood=False):
        t = np.arange(0.35, 4.6, 0.42)
        q = p + self.dirs[:, None, :] * t[None, :, None]
        i = ((q - self.lo) / self.h).astype(int)
        ok = ((i >= 0) & (i < self.n)).all(-1)
        i = np.clip(i, 0, self.n - 1)
        opt = (self.g[i[..., 0], i[..., 1], i[..., 2]] * ok).sum(1)
        see = np.exp(-opt * 0.42)
        w = 0.35 + self.dirs[:, 1]
        if wood:
            w = w * np.clip(0.35 + self.dirs @ nrm, 0, 1)
        return float((see * w).sum() / (w.sum() + 1e-6))


def spots(sk, k, count, rng):
    """Ansatzpunkte der Zweigkarten: an allen dünnen Ästen, an den Enden am dichtesten."""
    P, D = [], []
    thin = [i for i in range(1, len(sk.pos)) if sk.r[i] < 0.034 and sk.pos[i][1] > sk.k["trunk"][-1][1] * (0.55 if len(sk.k["trunk"]) < 5 else 0.3)]
    w = np.array([3.0 if not sk.kids[i] else 1.0 / (1 + sk.r[i] * 40) for i in thin])
    c = rng.choice(len(thin), count, p=w / w.sum())
    for j in np.sort(c):
        i = thin[j]
        a, b = sk.pos[sk.parent[i]], sk.pos[i]
        P.append(a + (b - a) * rng.random())
        D.append(unit(b - a))
    return np.array(P), np.array(D)


def cards(sk, k, P, D, size, shade, rng, mid, fields=4, flat=0.0):
    """Je Karte ein geknicktes, gebogenes Blech aus sechs Ecken auf zwei Reihen. Normale weich von der Kronenmitte weg."""
    pos, nrm, col, uv, idx = [], [], [], [], []
    for j in range(len(P)):
        out = unit(P[j] - mid) * (1, 0.75, 1)
        d = unit(D[j] * 0.7 + out * 0.65 + rng.standard_normal(3) * 0.55 + (0, 0.12 - k["hang"] * rng.random(), 0))
        side = unit(np.cross(d, rng.standard_normal(3) * 0.75 + (0, 1.0, 0)))
        up = np.cross(side, d)
        if up[1] < 0:
            side, up = -side, -up
        s = size * rng.uniform(0.72, 1.18)
        f = rng.integers(0, fields)
        u0, v0 = (f % 2) * 0.5, (f // 2) * 0.5
        mirror = rng.random() < 0.5
        sag = rng.uniform(0.05, 0.30) + 0.12 * max(k["hang"], 0)
        fold = rng.uniform(0.06, 0.24)
        ao = shade(P[j] + d * s * 0.5, d)
        ao1 = shade(P[j] + d * s * 0.95, d)
        rnd, ph = rng.random(), rng.random()
        b = len(pos)
        for r, (t, ww) in enumerate(((0.0, 1.0), (0.5, 1.0), (1.0, 1.0))):
            for c in range(3):
                x = (c - 1) * 0.5
                y = t * s * 0.98 - 0.03 * s
                p = P[j] + d * y + side * x * s * ww + up * (abs(x) * fold * s * 1.0 - sag * s * t * t)
                p = p - np.array((0, 1, 0)) * sag * s * t * t * 0.3
                pos.append(p)
                n = unit(unit(p - mid) * 1.0 + up * 0.55 + side * x * 0.5 + np.array((0, 0.25, 0)))
                nrm.append(n)
                uu = c * 0.5 if not mirror else 1 - c * 0.5
                uv.append((u0 + 0.004 + uu * 0.492, v0 + 0.4965 - t * 0.492))
                col.append((ao + (ao1 - ao) * t, rnd, ph, t * 0.8 + abs(x) * 0.4 * t))
        for r in range(2):
            for c in range(2):
                q = b + r * 3 + c
                idx += [q, q + 1, q + 3, q + 1, q + 4, q + 3]
    return [np.array(x, np.float32) for x in (pos, nrm, np.clip(col, 0, 1), uv)] + [np.array(idx, np.uint32)]


def tree(name):
    k = dict(SPECIES[name])
    wide = k.get("wide", 1.0)                                  # Krone in die Breite
    k["crown"] = [(x * wide, y, z * wide, r * (1 + (wide - 1) * 0.75), f / (1 + (wide - 1) * 0.6)) for x, y, z, r, f in k["crown"]]
    sk = Skeleton(k)
    rng = np.random.default_rng(k["seed"] + 100)
    top = np.array([c[1] for c in k["crown"]])
    mid = np.array((np.mean([c[0] for c in k["crown"]]), top.min() * 0.75 + top.max() * 0.25 - 0.5, np.mean([c[2] for c in k["crown"]])))
    P, D = spots(sk, k, k["cards"], rng)
    shade = Shade(P + D * k["size"] * 0.4, k["size"] ** 2 * 0.42)
    root = Node(name)
    info = []
    H, L, F = Material(k["bild"] + "_holz"), Material(k["bild"] + "_laub", double_sided=True), Material(k["bild"] + "_fern", double_sided=True)
    for lod, (min_r, div, share, scale) in enumerate(((0.0085, 1, 1.0, 1.0), (0.018, 2, 0.42, 1.42), (0.045, 3, 0.085, 2.6))):
        w = wood(sk, k, min_r, div, shade)
        pick = rng.permutation(len(P))[:int(len(P) * share)]
        q = P[pick] - (D[pick] * k["size"] * 0.55 if lod == 2 else 0)
        c = cards(sk, k, q, D[pick], k["size"] * scale, shade, rng, mid)
        root.add(Node(f"{name}_{lod}", [Primitive(H, w[0], w[4], w[1], w[2], w[3]), Primitive(F if lod == 2 else L, c[0], c[4], c[1], c[2], c[3])]))
        info.append(f"{len(w[4]) // 3}+{len(c[4]) // 3}")
    hi = max(p[1] for p in P) + k["size"] * 0.6
    wr = Writer()
    wr.compact = True
    size = wr.write(OUT / f"baum_{name}.glb", [root])
    return f"{name}: {len(sk.pos)} Knoten, Höhe {hi:.1f}, Dreiecke Holz+Laub {' | '.join(info)}, {size / 1024:.0f} KB"


# ------------------------------------------------------------------ Bilder
def fill(rgb, a):
    """Farbe unter die durchsichtigen Stellen ziehen, sonst gibt es dunkle Säume in den Mipmaps."""
    i = distance_transform_edt(a < 0.5, return_distances=False, return_indices=True)
    return rgb[i[0], i[1]]


def load(src, art, n, mode):
    return np.asarray(Image.open(f"{src}/{art}_{n}_{mode}.png").convert("RGBA"), np.float32) / 255


def pictures(src, art):
    col = [load(src, art, n, "farbe") for n in range(4)]
    nrm = [load(src, art, n, "normale") for n in range(4)]
    pack(art + "_laub", col, nrm, 2048)
    # Fernbild: ein ganzer Ast aus vielen Zweigen
    fc, fn = [], []
    for n in range(4):
        rng = random.Random(f"{art}{n}")
        S = 1024
        c = Image.new("RGBA", (S, S))
        m = Image.new("RGBA", (S, S), (128, 128, 255, 0))
        jobs = []
        for q in range(30):
            y = 0.04 + 0.78 * q / 30
            w = 0.36 * math.sin(math.pi * min(1, 0.22 + y * 0.95)) ** 0.7
            x = 0.5 + rng.uniform(-w, w)
            jobs.append((x, y, (0.5 - x) * 95 + rng.uniform(-35, 35)))
        rng.shuffle(jobs)
        for z, (x, y, ang) in enumerate(jobs):
            i = rng.randrange(4)
            sz = int(S * rng.uniform(0.36, 0.44))
            dim = 0.62 + 0.38 * z / len(jobs)
            a = Image.fromarray((np.dstack([col[i][..., :3] * dim, col[i][..., 3]]) * 255).astype(np.uint8)).resize((sz, sz), Image.LANCZOS).rotate(ang, Image.BICUBIC)
            b = nrm[i].copy()
            t = math.radians(ang)
            v = b[..., :2] * 2 - 1
            b[..., 0], b[..., 1] = (v[..., 0] * math.cos(t) - v[..., 1] * math.sin(t)) * 0.5 + 0.5, (v[..., 0] * math.sin(t) + v[..., 1] * math.cos(t)) * 0.5 + 0.5
            b = Image.fromarray((b * 255).astype(np.uint8)).resize((sz, sz), Image.LANCZOS).rotate(ang, Image.BICUBIC)
            at = (int(x * S - sz / 2), int((1 - y) * S - sz * 0.72))
            c.alpha_composite(a, (max(at[0], 0), max(at[1], 0)))
            m.paste(b, (max(at[0], 0), max(at[1], 0)), a.getchannel("A"))
        fc.append(np.asarray(c, np.float32) / 255)
        mm = np.asarray(m, np.float32) / 255
        fn.append(np.dstack([mm[..., :3], fc[-1][..., 3]]))
    pack(art + "_fern", fc, fn, 1024)
    return art


def pack(name, col, nrm, size):
    h = size // 2
    A = np.zeros((size, size, 4), np.uint8)
    B = np.zeros((size, size, 3), np.uint8)
    for n in range(4):
        x, y = (n % 2) * h, (n // 2) * h
        c, a = col[n][..., :3], col[n][..., 3]
        c = np.dstack([fill(c / np.maximum(a, 0.02)[..., None] if False else c, a), a])
        m = fill(nrm[n][..., :3], nrm[n][..., 3])
        A[y:y + h, x:x + h] = np.asarray(Image.fromarray((np.clip(c, 0, 1) * 255).astype(np.uint8)).resize((h, h), Image.LANCZOS))
        B[y:y + h, x:x + h] = np.asarray(Image.fromarray((np.clip(m, 0, 1) * 255).astype(np.uint8)).resize((h, h), Image.LANCZOS))
    Image.fromarray(A).save(OUT / f"{name}.webp", quality=88, exact=True, method=5)
    Image.fromarray(B).save(OUT / f"{name}_normale.webp", quality=88, method=5)


if __name__ == "__main__":
    src = sys.argv[1]
    only = next((a.split("=")[1].split(",") for a in sys.argv if a.startswith("--nur=")), list(SPECIES))
    with ProcessPoolExecutor(3) as ex:
        jobs = [ex.submit(tree, n) for n in only]
        if "--keine-bilder" not in sys.argv:
            jobs += [ex.submit(pictures, src, a) for a in sorted({SPECIES[n]["bild"] for n in only})]
        for j in jobs:
            print(j.result(), flush=True)
