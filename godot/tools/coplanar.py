"""Gemeinsame Hilfen gegen Flimmern (Z-Fighting): findet gleich ausgerichtete, sich überdeckende Dreiecke, die näher als
`TOL` übereinander liegen, und schiebt das später gezeichnete Dreieck ein Stück entlang seiner Normalen heraus.

Benutzt von `check_flicker.py` (Prüfung) und `glb.Writer.write(..., separate=True)` (Behebung für fertige Modelle).
Braucht shapely (nur beim Bauen, nicht im Spiel).
"""
from __future__ import annotations

from collections import defaultdict

import numpy as np

TOL = 0.01          # Abstand in Metern, darunter flimmert es
LIFT = 0.015        # um so viel (je Lage) wird ein Dreieck herausgeschoben: mehr als TOL
MIN_AREA = 2e-4     # Überdeckung in m², darunter ist es kein Streifen mehr, den man sieht


def plane_data(tris):
    n = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
    area2 = np.linalg.norm(n, axis=1)
    ok = area2 > 1e-9
    n = n / np.where(ok, area2, 1.0)[:, None]
    d = np.einsum("ij,ij->i", n, tris[:, 0])
    return n, d, ok


def overlaps(tris, tol=TOL, min_area=MIN_AREA, skip=None):
    """Paare (i, j, Abstand, Überdeckung) mit i < j: gleich ausgerichtete Dreiecke, näher als `tol`, sich überdeckend.
    `skip` (bool je Dreieck) nimmt Dreiecke aus, die nicht zählen (etwa Unterseiten im Boden)."""
    from shapely.geometry import Polygon
    from shapely.strtree import STRtree

    n, d, ok = plane_data(tris)
    if skip is not None:
        ok = ok & ~skip
    groups = defaultdict(list)
    for i in np.nonzero(ok)[0]:
        groups[tuple(np.round(n[i] * 50).astype(int))].append(i)   # Normalen auf etwa 1 Grad gerundet
    found = []
    for members in groups.values():
        if len(members) < 2:
            continue
        members = np.array(members)
        mean = n[members].mean(axis=0)
        mean /= np.linalg.norm(mean)
        ref = np.array([0.0, 1.0, 0.0]) if abs(mean[1]) < 0.9 else np.array([1.0, 0.0, 0.0])
        u = np.cross(mean, ref)
        u /= np.linalg.norm(u)
        v = np.cross(mean, u)
        order = members[np.argsort(d[members], kind="stable")]
        ds = d[order]
        lo = np.searchsorted(ds, ds - tol, side="left")
        hi = np.searchsorted(ds, ds + tol, side="right")
        keep = np.nonzero(hi - lo > 1)[0]
        if len(keep) < 2:
            continue
        sel = order[keep]
        polys = [Polygon([(p @ u, p @ v) for p in tris[i]]) for i in sel]
        tree = STRtree(polys)
        for a, i in enumerate(sel):
            for b in tree.query(polys[a]):
                if b <= a:
                    continue
                j = sel[b]
                if abs(d[i] - d[j]) > tol:
                    continue
                if polys[a].intersection(polys[b]).area >= min_area:
                    lo_i, hi_i = (int(i), int(j)) if i < j else (int(j), int(i))
                    found.append((lo_i, hi_i, float(abs(d[i] - d[j])), float(polys[a].intersection(polys[b]).area)))
    return found


def hidden_bottoms(tris, floor=0.03):
    """Unterseiten, die im Boden liegen (y <= floor): zählen nicht."""
    n, _, ok = plane_data(tris)
    return (n[:, 1] < -0.9) & (tris[:, :, 1].max(axis=1) <= floor)


def separate(prims, lift=LIFT):
    """Wiederholt `_separate_once`, bis nichts mehr übereinander liegt (eine verschobene Lage kann auf eine dritte treffen)."""
    total = 0
    for _ in range(8):
        prims, n = _separate_once(prims, lift)
        total += n
        if n == 0:
            break
    return prims, total


def _separate_once(prims, lift=LIFT):
    """Schiebt in den Primitiven eines Knotens später gezeichnete Dreiecke, die auf früheren liegen, um `lift` je Lage
    entlang ihrer Normalen heraus. Gibt neue Primitive zurück (die Ecken der verschobenen Dreiecke werden kopiert).
    Rückgabe: (Primitive, Zahl der verschobenen Dreiecke)."""
    from glb import Primitive

    tri_list, owner = [], []
    for pi, p in enumerate(prims):
        idx = p.index.reshape(-1, 3)
        tri_list.append(p.position[idx].astype(np.float64))
        owner += [(pi, k) for k in range(len(idx))]
    if not tri_list:
        return prims, 0
    tris = np.concatenate(tri_list)
    pairs = overlaps(tris, skip=hidden_bottoms(tris))
    if not pairs:
        return prims, 0
    n, d, _ = plane_data(tris)
    shift = np.zeros(len(tris))          # Verschiebung entlang der Normalen
    for i, j, _, _ in sorted(pairs, key=lambda t: (t[1], t[0])):
        # j soll mindestens `lift` über i liegen (i ist schon an seinem Platz, weil alle Paare mit i als j früher kamen)
        shift[j] = max(shift[j], d[i] + shift[i] + lift - d[j])
    moved = np.nonzero(shift > 1e-9)[0]
    by_prim = defaultdict(list)
    for t in moved:
        by_prim[owner[t][0]].append((owner[t][1], t))
    out = []
    for pi, p in enumerate(prims):
        if pi not in by_prim:
            out.append(p)
            continue
        idx = p.index.reshape(-1, 3).copy()
        pos = [p.position]
        nrm = [p.normal] if p.normal is not None else None
        col = [p.color] if p.color is not None else None
        uv = [p.uv] if p.uv is not None else None
        uv2 = [p.uv2] if p.uv2 is not None else None
        base = len(p.position)
        for k, t in by_prim[pi]:
            verts = idx[k]
            off = (n[t] * shift[t]).astype(np.float32)
            pos.append(p.position[verts] + off)
            if nrm is not None:
                nrm.append(p.normal[verts])
            if col is not None:
                col.append(p.color[verts])
            if uv is not None:
                uv.append(p.uv[verts])
            if uv2 is not None:
                uv2.append(p.uv2[verts])
            idx[k] = [base, base + 1, base + 2]
            base += 3
        out.append(Primitive(p.material, np.concatenate(pos), idx.reshape(-1),
                             None if nrm is None else np.concatenate(nrm), None if col is None else np.concatenate(col),
                             None if uv is None else np.concatenate(uv), None if uv2 is None else np.concatenate(uv2)))
    return out, len(moved)
