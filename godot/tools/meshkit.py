"""Kleine Bausteine für Geometrie in Godot-Koordinaten (x, y hoch, z): Quader, Prismen, Rohre, Polygon-Extrusion.

Alle Formen sammeln sich je Material in einem `Soup` und werden zu `Primitive`s für den GLB-Schreiber. Normalen sind je
Fläche (Low Poly, flächig), Vertex-Farbe ist optional (Teile mit Farbe je Ecke: Tönung eines Hauses).
"""
from __future__ import annotations

import math

import numpy as np

from glb import Material, Primitive


class Soup:
    """Dreiecke je Material; jede Fläche bekommt eigene Ecken (flache Normalen)."""

    def __init__(self):
        self.mats = {}   # name -> (Material, pos list, nrm list, col list, uv list, idx list, base)

    def _slot(self, material):
        key = material.key()
        if key not in self.mats:
            self.mats[key] = {"m": material, "pos": [], "nrm": [], "col": [], "uv": [], "idx": [], "base": 0}
        return self.mats[key]

    def tri_list(self, material, tris, color=None, uvs=None):
        """tris: (N,3,3) Dreiecke; Normale aus der Fläche."""
        tris = np.asarray(tris, np.float32).reshape(-1, 3, 3)
        if len(tris) == 0:
            return
        s = self._slot(material)
        n = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
        ln = np.linalg.norm(n, axis=1, keepdims=True)
        n = n / np.where(ln == 0, 1, ln)
        pos = tris.reshape(-1, 3)
        nrm = np.repeat(n, 3, axis=0)
        count = len(pos)
        s["pos"].append(pos)
        s["nrm"].append(nrm)
        if color is not None:
            c = np.asarray(color, np.float32)
            s["col"].append(np.tile(c, (count, 1)) if c.ndim == 1 else c.reshape(count, -1))
        else:
            s["col"].append(None)
        s["uv"].append(None if uvs is None else np.asarray(uvs, np.float32).reshape(count, 2))
        s["idx"].append(np.arange(count, dtype=np.uint32) + s["base"])
        s["base"] += count

    def quad(self, material, a, b, c, d, color=None, uvs=None):
        """Viereck a b c d (gegen den Uhrzeigersinn von der sichtbaren Seite)."""
        a, b, c, d = (np.asarray(v, np.float32) for v in (a, b, c, d))
        self.tri_list(material, [[a, b, c], [a, c, d]], color, None if uvs is None else [uvs[0], uvs[1], uvs[2], uvs[0], uvs[2], uvs[3]])

    def box(self, material, center, size, yaw=0.0, color=None, skip=(), pitch=0.0):
        """Quader. size = (längs x, hoch y, quer z), yaw um Y (Radiant, mathematisch positiv um +Y), center = Mitte."""
        sx, sy, sz = size[0] / 2, size[1] / 2, size[2] / 2
        c, s = math.cos(yaw), math.sin(yaw)
        cp, sp = math.cos(pitch), math.sin(pitch)

        def p(lx, ly, lz):
            # erst Neigung um z (Rinne nach vorn), dann Drehung um y
            x1, y1 = lx * cp - ly * sp, lx * sp + ly * cp
            return (center[0] + x1 * c + lz * s, center[1] + y1, center[2] - x1 * s + lz * c)

        corners = {(i, j, k): p(i * sx, j * sy, k * sz) for i in (-1, 1) for j in (-1, 1) for k in (-1, 1)}
        faces = {
            "+x": [(1, -1, -1), (1, 1, -1), (1, 1, 1), (1, -1, 1)],
            "-x": [(-1, -1, 1), (-1, 1, 1), (-1, 1, -1), (-1, -1, -1)],
            "+y": [(-1, 1, -1), (-1, 1, 1), (1, 1, 1), (1, 1, -1)],
            "-y": [(-1, -1, 1), (-1, -1, -1), (1, -1, -1), (1, -1, 1)],
            "+z": [(1, -1, 1), (1, 1, 1), (-1, 1, 1), (-1, -1, 1)],
            "-z": [(-1, -1, -1), (-1, 1, -1), (1, 1, -1), (1, -1, -1)],
        }
        for name, idx in faces.items():
            if name in skip:
                continue
            self.quad(material, *[corners[i] for i in idx], color=color)

    def prism(self, material, ring, y0, y1, color=None, cap_top=True):
        """Gerade Säule über einem Grundriss (Liste (x, z)); die Umlaufrichtung ist egal, der Deckel nur für konvexe Formen."""
        ring = [tuple(map(float, r)) for r in ring]
        area = sum(ring[i][0] * ring[(i + 1) % len(ring)][1] - ring[(i + 1) % len(ring)][0] * ring[i][1]
                   for i in range(len(ring)))
        if area > 0:
            ring = ring[::-1]
        n = len(ring)
        for i in range(n):
            a, b = ring[i], ring[(i + 1) % n]
            self.quad(material, (a[0], y0, a[1]), (b[0], y0, b[1]), (b[0], y1, b[1]), (a[0], y1, a[1]), color=color)
        if cap_top:
            for i in range(1, n - 1):
                self.tri_list(material, [[(ring[0][0], y1, ring[0][1]), (ring[i][0], y1, ring[i][1]),
                                          (ring[i + 1][0], y1, ring[i + 1][1])]], color)

    def tube(self, material, a, b, radius, sides=6, color=None):
        a, b = np.asarray(a, np.float32), np.asarray(b, np.float32)
        axis = b - a
        ln = float(np.linalg.norm(axis))
        if ln < 1e-6:
            return
        axis /= ln
        ref = np.array([0, 1, 0], np.float32) if abs(axis[1]) < 0.9 else np.array([1, 0, 0], np.float32)
        u = np.cross(axis, ref)
        u /= np.linalg.norm(u)
        v = np.cross(axis, u)
        ring = [(math.cos(2 * math.pi * k / sides), math.sin(2 * math.pi * k / sides)) for k in range(sides)]
        for k in range(sides):
            (c0, s0), (c1, s1) = ring[k], ring[(k + 1) % sides]
            p0 = a + radius * (c0 * u + s0 * v)
            p1 = a + radius * (c1 * u + s1 * v)
            q0 = b + radius * (c0 * u + s0 * v)
            q1 = b + radius * (c1 * u + s1 * v)
            self.tri_list(material, [[p0, p1, q1], [p0, q1, q0]], color)
        # Deckel oben
        for k in range(1, sides - 1):
            pts = [b + radius * (ring[i][0] * u + ring[i][1] * v) for i in (0, k, k + 1)]
            self.tri_list(material, [pts], color)

    def primitives(self):
        out = []
        for s in self.mats.values():
            pos = np.concatenate(s["pos"])
            nrm = np.concatenate(s["nrm"])
            idx = np.concatenate(s["idx"])
            col = None
            if all(c is not None for c in s["col"]):
                col = np.concatenate([np.asarray(c, np.float32).reshape(len(p), -1) for c, p in zip(s["col"], s["pos"])])
            uv = None
            if all(u is not None for u in s["uv"]):
                uv = np.concatenate(s["uv"])
            out.append(Primitive(s["m"], pos, idx, nrm, col, uv))
        return out


def quad_facing(soup, material, a, b, c, d, want, color=None):
    """Viereck so wickeln, dass die Normale zu `want` zeigt."""
    a, b, c, d = (np.asarray(v, np.float32) for v in (a, b, c, d))
    n = np.cross(b - a, c - a)
    if float(np.dot(n, np.asarray(want, np.float32))) < 0:
        a, b, c, d = d, c, b, a
    soup.quad(material, a, b, c, d, color=color)
