#!/usr/bin/env python3
"""Baut die Bäume der Stadt (assets/props/trees.glb), Low Poly aus Grundformen.  Aufruf: python3 godot/tools/trees.py

Je Art ein Knoten mit drei Teilen: Wood (Stamm, Äste), Leaves (Krone) und Tufts (einzelne Blätter darüber, nur in der Nähe, Auftrag 58). Die Reihenfolge ist die Nummer `variant` in placement.json:
0 Linde, 1 Säulenpappel, 2 Platane, 3 Ahorn, 4 Birke, 5 Platane (zweite Form), 6 junger Baum mit Pfählen, 7 Robinie.
Die Modelle sind in Metern gebaut; world_builder.gd skaliert sie gleichmäßig auf die Höhe des einzelnen Baums.

Eine Krone besteht aus mehreren verbeulten Kugeln. Dreiecke, die in einer anderen Kugel stecken, fallen weg: Die Krone ist eine geschlossene
Form ohne Innenleben und kostet weniger als die alten Modelle.
"""
from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from build_finds import smooth_normals  # noqa: E402
from glb import Material, Node, Primitive, Writer, srgb_to_linear  # noqa: E402

OUT = Path(__file__).resolve().parents[1] / "assets/props/trees.glb"
BARK = Material("bark", (1, 1, 1, 1), roughness=0.95)
LEAF = Material("leaves", (1, 1, 1, 1), roughness=0.85)
NAMES = ("linde", "pappel", "platane", "ahorn", "birke", "platane_b", "jung", "robinie")
YOUNG = 6


def icosphere():
    t = (1 + 5 ** 0.5) / 2
    v = [(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t), (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)]
    f = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
         (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    v = [np.array(p) / math.sqrt(1 + t * t) for p in v]
    cache, out = {}, []

    def mid(a, b):
        k = (min(a, b), max(a, b))
        if k not in cache:
            m = v[a] + v[b]
            v.append(m / np.linalg.norm(m))
            cache[k] = len(v) - 1
        return cache[k]
    for a, b, c in f:
        ab, bc, ca = mid(a, b), mid(b, c), mid(c, a)
        out += [(a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)]
    return np.array(v), np.array(out)


SPHERE = icosphere()


class Tree:
    def __init__(self, name, seed):
        self.name, self.rng = name, random.Random(seed)
        self.wood, self.wood_col, self.blobs, self.leaf_n = [], [], [], []

    def limb(self, pts, radii, sides, colors):
        """Ast oder Stamm als Kette von Ringen; `colors` ist eine Liste, jede Fläche würfelt daraus (Platane: gescheckt)."""
        rings = []
        if sides >= 5:                      # Auftrag 58: runde Stämme, dicke mit Wurzelanlauf
            sides = sides * 2 if max(radii) > 0.15 else sides + 3
            if max(radii) > 0.2 and pts[0][1] < 0:
                r0 = radii[0]
                pts = [pts[0], (pts[0][0], 0.12, pts[0][2]), *pts[1:]]
                radii = [r0 * 1.12, r0 * 0.88 + radii[1] * 0.12, *radii[1:]]
        for k, (p, r) in enumerate(zip(pts, radii)):
            p = np.array(p, float)
            d = np.array(pts[min(k + 1, len(pts) - 1)], float) - np.array(pts[max(k - 1, 0)], float)
            d /= np.linalg.norm(d)
            u = np.cross(d, (0, 0, 1) if abs(d[2]) < 0.8 else (1, 0, 0))
            u /= np.linalg.norm(u)
            w = np.cross(u, d)
            rings.append([p + r * (math.cos(2 * math.pi * i / sides) * u + math.sin(2 * math.pi * i / sides) * w) for i in range(sides)])
        for a, b in zip(rings, rings[1:]):
            for i in range(sides):
                j = (i + 1) % sides
                c = self.rng.choice(colors)
                c = [x * self.rng.uniform(0.93, 1.05) for x in c]
                for tri in ((a[i], b[j], b[i]), (a[i], a[j], b[j])):
                    n = np.cross(tri[1] - tri[0], tri[2] - tri[0])
                    m = sum(tri) / 3 - (sum(a) + sum(b)) / (2 * sides)
                    self.wood.append(tri if np.dot(n, m) > 0 else (tri[0], tri[2], tri[1]))
                    self.wood_col.append(c)

    def blob(self, x, y, z, rx, ry=None, rz=None, flat=0.72):
        """Verbeulte Kugel; die Unterseite ist um `flat` gestaucht, sonst wirkt die Krone wie ein Luftballon."""
        self.blobs.append((np.array((x, y, z), float), np.array((rx, ry or rx * 0.82, rz or rx), float), flat))

    def leaves(self, dark, light):
        verts, faces = SPHERE
        lo = min(c[1] - r[1] * f for c, r, f in self.blobs)
        hi = max(c[1] + r[1] for c, r, f in self.blobs)
        pos, col = [], []
        dark, light = np.array(dark, float), np.array(light, float)
        for k, (c, r, flat) in enumerate(self.blobs):
            v = verts * np.array([[self.rng.uniform(0.86, 1.1)] for _ in verts])
            v[:, 1] = np.where(v[:, 1] < 0, v[:, 1] * flat, v[:, 1])
            a = self.rng.uniform(0, 6.28)
            v = np.stack([v[:, 0] * math.cos(a) - v[:, 2] * math.sin(a), v[:, 1], v[:, 0] * math.sin(a) + v[:, 2] * math.cos(a)], 1)
            p = c + v * r * 0.93                 # die Blätter stehen darüber hinaus
            tone = self.rng.uniform(-0.12, 0.12)
            soft = v / np.array((1, 1, 1)) / r
            soft /= np.linalg.norm(soft, axis=1, keepdims=True)
            for f in faces:
                tri = p[f]
                inside = False
                for j, (c2, r2, f2) in enumerate(self.blobs):
                    if j != k:
                        q = (tri - c2) / r2
                        q[:, 1] = np.where(q[:, 1] < 0, q[:, 1] / f2, q[:, 1])
                        inside = inside or bool((np.linalg.norm(q, axis=1) < 0.84).all())
                if inside:
                    continue
                pos += [*tri]
                self.leaf_n += [*soft[f]]
                for q, n in zip(tri, soft[f]):       # Farbe je Ecke: keine Facetten im Laub
                    t = 0.5 * (q[1] - lo) / (hi - lo) + 0.32 * (n[1] * 0.5 + 0.5) + 0.1 + tone
                    col.append(dark + (light - dark) * min(1.0, max(0.0, t)))
        return pos, col

    def tufts(self, dark, light, size=0.2, cover=0.85):
        """Einzelne Blätter (je zwei Dreiecke, geknickt) auf der Krone. Die Normale zeigt von der Mitte der Kugel weg: Die Krone bleibt weich
        schattiert und franst nur am Rand aus."""
        rng = random.Random(self.name)
        lo = min(c[1] - r[1] * f for c, r, f in self.blobs)
        hi = max(c[1] + r[1] for c, r, f in self.blobs)
        dark, light = np.array(dark, float), np.array(light, float)
        pos, nrm, col = [], [], []
        for k, (c, r, flat) in enumerate(self.blobs):
            area = 4 * math.pi * ((r[0] * r[1]) ** 1.6 / 3 + (r[0] * r[2]) ** 1.6 / 3 + (r[1] * r[2]) ** 1.6 / 3) ** (1 / 1.6)
            for _ in range(int(area * cover / (size * size))):
                d = np.array([rng.gauss(0, 1) for _ in range(3)])
                d /= np.linalg.norm(d)
                e = d * (1, flat if d[1] < 0 else 1, 1)
                p = c + e * r * rng.uniform(0.9, 1.08)
                hidden = False
                for j, (c2, r2, f2) in enumerate(self.blobs):
                    if j != k:
                        q = (p - c2) / r2
                        q[1] = q[1] / f2 if q[1] < 0 else q[1]
                        hidden = hidden or np.linalg.norm(q) < 0.93
                if hidden:
                    continue
                n = d / r
                n /= np.linalg.norm(n)
                s = size * rng.uniform(0.7, 1.35)
                side = np.cross(n, [rng.gauss(0, 1) for _ in range(3)])
                side /= np.linalg.norm(side)
                along = np.cross(n, side) * 0.8 + n * rng.uniform(0.1, 0.75) + np.array((0, -0.35, 0))
                along /= np.linalg.norm(along)
                a, b = p - along * s * 0.5, p + along * s * 0.62
                w = side * s * 0.36
                mid = p + n * s * 0.1
                t = 0.5 * (p[1] - lo) / (hi - lo) + 0.32 * (n[1] * 0.5 + 0.5) + 0.14 + rng.uniform(-0.2, 0.22)
                tone = dark + (light - dark) * min(1.15, max(0.0, t))
                for tri in ((a, mid + w, b), (a, b, mid - w)):
                    pos += tri
                    nrm += [n * 0.8 + along * u * 0.2 for u in (-1, 0, 1)]
                    col.append(tone)
        nrm = np.array(nrm)
        return np.array(pos, np.float32), (nrm / np.linalg.norm(nrm, axis=1, keepdims=True)).astype(np.float32), col

    def node(self, dark, light):
        root = Node(self.name)
        wood = np.array(self.wood, np.float32).reshape(-1, 3)
        leaf, lcol = self.leaves(dark, light)
        fine, fine_n, fcol = self.tufts(dark, light, 0.13 if self.name == "jung" else 0.21 if self.name in ("birke", "robinie", "pappel") else 0.27)
        for name, mat, p, n, c in (("Wood", BARK, wood, smooth_normals(wood, 62.0), self.wood_col),
                                   ("Leaves", LEAF, np.array(leaf, np.float32), np.array(self.leaf_n, np.float32), np.array(lcol) * 0.8), ("Tufts", LEAF, fine, fine_n, fcol)):
            idx = np.arange(len(p), dtype=np.uint32)
            c = np.array(c, np.float32)
            colors = srgb_to_linear(np.clip(c if len(c) == len(p) else np.repeat(c, 3, axis=0), 0, 255)).astype(np.float32)
            root.add(Node(name, [Primitive(mat, p, idx, n, colors)]))
        self.count = (len(wood) // 3, len(leaf) // 3, len(fine) // 3)
        return root


GREY = [(112, 100, 86), (100, 90, 78)]
BROWN = [(96, 78, 62), (84, 68, 54)]
PLANE = [(196, 188, 160), (168, 160, 130), (138, 130, 104), (182, 178, 158), (118, 110, 92)]
WHITE = [(226, 222, 212), (212, 208, 198), (232, 230, 222)]


def branches(t, start, targets, r0, colors, bend=0.35):
    """Äste vom Stammende in die Kronenteile, mit einem Knick nach oben."""
    s = np.array(start, float)
    for q in targets:
        q = np.array(q, float)
        mid = s + (q - s) * 0.5 + np.array((0, -bend, 0)) + (q - s) * np.array((0.12, 0, 0.12))
        t.limb([s - (0, 0.25, 0), mid, q], [r0, r0 * 0.7, r0 * 0.32], 5, colors)


def build():
    out = []
    # 0 Linde: dichte Eiform auf kurzem Stamm
    t = Tree("linde", 3)
    t.limb([(0, -0.1, 0), (0.03, 0.4, 0), (0.05, 2.6, 0.02), (0.02, 4.6, 0)], [0.34, 0.23, 0.18, 0.12], 7, BROWN)
    branches(t, (0.05, 2.7, 0.02), [(1.3, 4.6, 0.4), (-1.1, 4.7, 0.8), (0.1, 4.8, -1.3)], 0.11, BROWN)
    for a in range(5):
        w = a * 1.257 + 0.3
        t.blob(math.cos(w) * 1.35, 4.5 + 0.35 * (a % 2), math.sin(w) * 1.35, 1.55, 1.5)
    for a in range(3):
        w = a * 2.094
        t.blob(math.cos(w) * 0.8, 6.5 + 0.3 * a, math.sin(w) * 0.8, 1.5, 1.6)
    t.blob(0.1, 8.4, 0, 1.15, 1.6)
    out.append((t, (50, 78, 34), (134, 164, 72)))
    # 1 Säulenpappel: eine schlanke Spindel; die Teile überlappen stark, damit keine Scheiben entstehen
    t = Tree("pappel", 5)
    t.limb([(0, -0.1, 0), (0, 0.4, 0), (0.03, 3.2, 0)], [0.3, 0.2, 0.15], 6, GREY)
    for x, y, z, r, h in ((0, 3.4, 0, 0.95, 2.0), (0.3, 5.0, 0.2, 1.05, 2.5), (-0.3, 5.6, -0.2, 1.05, 2.6), (0.1, 7.4, -0.15, 0.95, 2.5), (0, 9.2, 0.05, 0.62, 2.2)):
        t.blob(x, y, z, r, h, flat=0.85)
    out.append((t, (48, 80, 40), (122, 156, 74)))
    # 2 und 5 Platane: hoher gescheckter Stamm, starke Äste, weite lockere Krone mit Durchblick
    t = Tree("platane", 8)
    t.limb([(0, -0.1, 0), (0, 0.5, 0), (0.1, 2.4, 0.04), (0.02, 4.4, 0.0)], [0.55, 0.36, 0.29, 0.27], 8, PLANE)
    top = [(2.3, 7.4, 0.5), (-2.0, 7.6, 1.2), (0.3, 7.8, -2.3), (-0.6, 9.4, 0.2), (0.8, 7.2, 2.4)]
    branches(t, (0.02, 4.4, 0), top, 0.19, PLANE, 0.2)
    for (x, y, z), r in zip(top, (2.15, 2.1, 2.15, 2.1, 1.95)):
        t.blob(x * 1.12, y + 0.35, z * 1.12, r, r * 0.78, flat=0.6)
    t.blob(1.2, 8.9, -0.8, 1.9, 1.45, flat=0.7)
    t.blob(-2.3, 8.3, -1.0, 1.4, 1.1, flat=0.6)
    t.blob(3.1, 7.6, -1.2, 1.15, 0.95, flat=0.6)
    out.append((t, (58, 84, 38), (150, 172, 82)))
    # 3 Ahorn: breite Kuppel
    t = Tree("ahorn", 13)
    t.limb([(0, -0.1, 0), (0, 0.4, 0), (-0.05, 2.5, 0.05), (0, 4.2, 0)], [0.36, 0.25, 0.2, 0.13], 7, GREY)
    branches(t, (-0.05, 2.6, 0.05), [(1.7, 4.7, -0.4), (-1.5, 4.6, -0.8), (-0.1, 4.8, 1.7)], 0.12, GREY)
    for a in range(6):
        w = a * 1.047
        t.blob(math.cos(w) * 1.95, 4.9 + 0.3 * (a % 2), math.sin(w) * 1.95, 1.5, 1.25, flat=0.65)
    for a in range(3):
        w = a * 2.094 + 0.5
        t.blob(math.cos(w) * 1.0, 6.6, math.sin(w) * 1.0, 1.6, 1.35)
    t.blob(0, 7.7, 0, 1.3, 1.1)
    out.append((t, (62, 82, 32), (164, 168, 70)))
    # 4 Birke: weißer Stamm mit dunklen Narben, lockere, hängende Büschel
    t = Tree("birke", 21)
    t.limb([(0, -0.1, 0), (0.02, 0.35, 0)], [0.24, 0.16], 6, GREY)
    y, r = 0.35, 0.16
    while y < 6.4:
        step = t.rng.uniform(0.7, 1.1)
        t.limb([(0.02 + y * 0.03, y, 0), (0.02 + (y + step) * 0.03, y + step, 0)], [r, r - 0.012], 6, WHITE)
        t.limb([(0.02 + (y + step) * 0.03, y + step, 0), (0.02 + (y + step + 0.07) * 0.03, y + step + 0.07, 0)], [r - 0.008, r - 0.012], 6, [(58, 54, 50)])
        y, r = y + step + 0.07, r - 0.014
    for x, y, z, q in ((0.95, 4.1, 0.3, 0.9), (-0.75, 4.6, 0.6, 0.95), (0.2, 5.1, -0.95, 0.95), (0.7, 6.0, 0.5, 1.0), (-0.45, 6.6, -0.3, 1.05), (0.3, 7.9, 0.05, 0.85)):
        t.blob(x, y, z, q, q * 1.25, flat=1.05)
        branches(t, (0.15, y - 1.2, 0), [(x, y - 0.1, z)], 0.045, WHITE, 0.0)
    out.append((t, (78, 104, 46), (176, 190, 96)))
    t = Tree("platane_b", 34)
    t.limb([(0, -0.1, 0), (0.02, 0.5, 0), (-0.12, 2.2, 0.06), (-0.05, 3.9, 0.1)], [0.6, 0.4, 0.32, 0.3], 8, PLANE)
    top = [(-2.6, 6.9, -0.3), (1.6, 8.0, -1.4), (0.2, 8.9, 1.2), (1.9, 6.8, 1.6)]
    branches(t, (-0.05, 3.9, 0.1), top, 0.22, PLANE, 0.1)
    for (x, y, z), r in zip(top, (2.1, 2.2, 2.2, 2.0)):
        t.blob(x * 1.1, y + 0.3, z * 1.1, r, r * 0.76, flat=0.6)
    t.blob(-1.2, 8.3, -1.4, 1.95, 1.4, flat=0.65)
    t.blob(-1.7, 7.6, 1.8, 1.45, 1.1, flat=0.6)
    t.blob(3.0, 7.7, 0.1, 1.2, 0.95, flat=0.6)
    out.append((t, (54, 80, 36), (142, 166, 78)))
    # 6 Junger Baum: dünner Stamm zwischen zwei Pfählen mit Gurt
    t = Tree("jung", 55)
    t.limb([(0, -0.05, 0), (0.02, 2.0, 0), (0, 3.4, 0)], [0.06, 0.045, 0.03], 5, BROWN)
    post = [(158, 128, 88), (146, 118, 80)]
    for x in (-0.42, 0.42):
        t.limb([(x, -0.05, 0), (x, 1.55, 0)], [0.045, 0.045], 5, post)
    t.limb([(-0.42, 1.42, 0), (0.42, 1.42, 0)], [0.03, 0.03], 4, post)
    for x, y, z, r in ((0.35, 2.7, 0.1, 0.62), (-0.32, 2.85, -0.15, 0.62), (0.02, 3.5, 0.08, 0.62), (0, 4.15, 0, 0.42)):
        t.blob(x, y, z, r, r * 1.05, flat=0.85)
    out.append((t, (70, 100, 42), (162, 186, 84)))
    # 7 Robinie: gegabelter Stamm, lichte flache Etagen
    t = Tree("robinie", 89)
    t.limb([(0, -0.1, 0), (0, 0.4, 0), (0.12, 2.4, 0)], [0.32, 0.22, 0.19], 6, BROWN)
    top = [(1.5, 5.6, 0.3), (-1.2, 6.4, 0.5), (0.2, 5.4, -1.4), (0.3, 8.0, 0.2)]
    branches(t, (0.12, 2.5, 0), top, 0.13, BROWN, 0.1)
    for (x, y, z), r in zip(top, (1.4, 1.45, 1.3, 1.35)):
        t.blob(x * 0.95, y + 0.2, z * 0.95, r * 1.08, r * 0.95, flat=0.6)
    t.blob(1.2, 7.1, -0.7, 1.2, 1.0, flat=0.6)
    t.blob(-0.6, 5.2, 1.6, 1.15, 0.95, flat=0.6)
    out.append((t, (74, 100, 50), (156, 180, 98)))
    nodes = [t.node(d, l) for t, d, l in out]
    size = Writer().write(OUT, nodes)
    print(f"  trees.glb: {size / 1024:.0f} KB, " + ", ".join(f"{t.name} {t.count[0]}+{t.count[1]}+{t.count[2]}" for t, _, _ in out))


if __name__ == "__main__":
    build()
