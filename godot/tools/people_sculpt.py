"""Werkzeuge zum Modellieren der Leute: weiche Körper aus Abstandsfunktionen, Netz daraus, Verfeinern, Ausdünnen.

Kopf und Hände entstehen als Abstandsfunktion (viele weich verschmolzene Ellipsoide und Kapseln, abgezogene Mulden), werden fein
vernetzt (`surface_nets`) und dann auf die gewünschte Dreieckszahl ausgedünnt (`decimate`, Quadrik-Verfahren von Blender). Kleidung
kommt als grobes Netz aus people_body.py, wird gewölbt verfeinert (`refine`), bekommt Falten und wird genauso ausgedünnt. Die Normalen
stammen immer vom feinen Netz: So zeigt auch das ausgedünnte Netz jede Falte.
"""
import heapq
import math

import bpy
import numpy as np
from mathutils.kdtree import KDTree

# --- Abstandsfunktionen (Punkte als Feld n x 3, Maße frei) ---------------------------------------------------------------


def ell(p, c, r, rot=None):
    """Ellipsoid: genäherter Abstand (genau genug für weiche Übergänge)."""
    q = p - np.asarray(c, float)
    if rot is not None:
        q = q @ rot
    r = np.asarray(r, float)
    k0 = np.linalg.norm(q / r, axis=1)
    k1 = np.linalg.norm(q / (r * r), axis=1)
    return k0 * (k0 - 1.0) / np.maximum(k1, 1e-9)


def cap(p, a, b, ra, rb=None):
    """Kapsel von a nach b mit Radius ra bis rb."""
    rb = ra if rb is None else rb
    a, b = np.asarray(a, float), np.asarray(b, float)
    ab = b - a
    t = np.clip(((p - a) @ ab) / (ab @ ab), 0, 1)
    return np.linalg.norm(p - (a + t[:, None] * ab), axis=1) - (ra + (rb - ra) * t)


def chain(p, pts, radii, k=0.0):
    """Kapselkette durch die Punkte."""
    d = None
    for i in range(len(pts) - 1):
        e = cap(p, pts[i], pts[i + 1], radii[i], radii[i + 1])
        d = e if d is None else (np.minimum(d, e) if k <= 0 else su(d, e, k))
    return d


def spline_through(pts, radii, n=4):
    """Weiche Kurve durch die Punkte (Catmull-Rom), n Stücke je Abschnitt; die Radien wandern mit."""
    q = np.concatenate([np.asarray(pts, float), np.asarray(radii, float)[:, None]], 1)
    e = np.concatenate([q[:1], q, q[-1:]])
    out = []
    for i in range(len(q) - 1):
        a, b, c, d = e[i:i + 4]
        for k in range(n):
            t = k / n
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    out = np.array(out + [q[-1]])
    return out[:, :3], out[:, 3]


def su(a, b, k):
    """weiche Vereinigung"""
    h = np.maximum(k - np.abs(a - b), 0.0) / k
    return np.minimum(a, b) - h * h * h * k / 6.0


def ss(a, b, k):
    """weich abziehen: a ohne b"""
    return -su(-a, b, k)


def rot(rx=0.0, ry=0.0, rz=0.0):
    """Drehmatrix in Grad (x, dann y, dann z)."""
    a, b, c = np.radians([rx, ry, rz])
    X = np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]])
    Y = np.array([[np.cos(b), 0, np.sin(b)], [0, 1, 0], [-np.sin(b), 0, np.cos(b)]])
    Z = np.array([[np.cos(c), -np.sin(c), 0], [np.sin(c), np.cos(c), 0], [0, 0, 1]])
    return Z @ Y @ X


def gradient(f, p, h):
    g = np.empty_like(p)
    for i in range(3):
        e = np.zeros(3)
        e[i] = h
        g[:, i] = f(p + e) - f(p - e)
    return g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-12)


def surface_nets(f, lo, hi, step):
    """Netz der Nullfläche von f im Quader lo..hi: (Punkte, Vierecke); Umlaufsinn gegen den Uhrzeigersinn von außen."""
    lo, hi = np.asarray(lo, float), np.asarray(hi, float)
    n = np.ceil((hi - lo) / step).astype(int) + 1
    ax = [lo[i] + step * np.arange(n[i]) for i in range(3)]
    # erst grob abtasten, dann nur Blöcke nahe der Fläche fein rechnen
    B = 8
    nb = [int(np.ceil(k / B)) for k in n]
    cx = [ax[i][0] + step * (np.arange(nb[i]) * B + (B - 1) / 2) for i in range(3)]
    G = np.stack(np.meshgrid(*cx, indexing="ij"), -1).reshape(-1, 3)
    fc = f(G)
    near_ = np.abs(fc) < step * B * 0.87 * 1.9
    val = np.repeat(np.repeat(np.repeat(np.sign(fc).reshape(nb), B, 0), B, 1), B, 2)[:n[0], :n[1], :n[2]] * step * B
    bl = np.argwhere(near_.reshape(nb)) * B
    o = np.stack(np.meshgrid(*[np.arange(B)] * 3, indexing="ij"), -1).reshape(-1, 3)
    for i in range(0, len(bl), 256):
        ij = (bl[i:i + 256, None] + o[None]).reshape(-1, 3)
        ij = ij[(ij < n).all(1)]
        val[tuple(ij.T)] = f(lo + step * ij)
    s = val < 0
    c = np.zeros(tuple(n - 1), int)
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                c += s[dx:n[0] - 1 + dx, dy:n[1] - 1 + dy, dz:n[2] - 1 + dz]
    act = (c > 0) & (c < 8)
    vid = np.full(act.shape, -1, int)
    cells = np.argwhere(act)
    vid[tuple(cells.T)] = np.arange(len(cells))
    # Schnittpunkte auf den zwölf Kanten mitteln
    acc, cnt = np.zeros((len(cells), 3)), np.zeros(len(cells))
    for a in range(3):
        o = [i for i in range(3) if i != a]
        for u in (0, 1):
            for w in (0, 1):
                d0 = np.zeros(3, int)
                d0[o[0]], d0[o[1]] = u, w
                d1 = d0.copy()
                d1[a] = 1
                v0, v1 = val[tuple((cells + d0).T)], val[tuple((cells + d1).T)]
                m = (v0 < 0) != (v1 < 0)
                t = np.where(m, v0 / np.where(m, v0 - v1, 1.0), 0.0)
                pt = (cells + d0).astype(float)
                pt[:, a] += t
                acc[m] += pt[m]
                cnt[m] += 1
    pos = lo + step * acc / np.maximum(cnt, 1)[:, None]
    quads = []
    for a in range(3):
        o1, o2 = (a + 1) % 3, (a + 2) % 3
        sl0, sl1 = [slice(None)] * 3, [slice(None)] * 3
        sl0[a], sl1[a] = slice(0, n[a] - 1), slice(1, n[a])
        e = np.argwhere(s[tuple(sl0)] != s[tuple(sl1)])
        e = e[(e[:, o1] > 0) & (e[:, o2] > 0) & (e[:, o1] < n[o1] - 1) & (e[:, o2] < n[o2] - 1)]
        ins = s[tuple(e.T)]
        q = []
        for u, w in ((1, 1), (0, 1), (0, 0), (1, 0)):
            k = e.copy()
            k[:, o1] -= u
            k[:, o2] -= w
            q.append(vid[tuple(k.T)])
        q = np.stack(q, 1)
        q[~ins] = q[~ins][:, ::-1]
        quads.append(q)
    return pos, np.concatenate(quads)


def tris_of(quads):
    return np.concatenate([quads[:, [0, 1, 2]], quads[:, [0, 2, 3]]])


def sculpt(f, lo, hi, step, snap=2):
    """Fein vernetzte Nullfläche: (Punkte, Dreiecke, Normalen aus dem Gefälle)."""
    p, q = surface_nets(f, lo, hi, step)
    for _ in range(snap):
        n = gradient(f, p, step * 0.35)
        p = p - n * np.clip(f(p), -step * 0.5, step * 0.5)[:, None]
    return p, tris_of(q), gradient(f, p, step * 0.35)


# --- Ausdünnen -----------------------------------------------------------------------------------------------------------


def blender_decimate(pos, tri, target):
    """Schnelles Ausdünnen (Quadriken) auf `target` Dreiecke."""
    if len(tri) <= target:
        return pos, tri
    me = bpy.data.meshes.new("d")
    me.from_pydata(pos.tolist(), [], tri.tolist())
    ob = bpy.data.objects.new("d", me)
    bpy.context.scene.collection.objects.link(ob)
    mod = ob.modifiers.new("d", "DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = target / len(tri)
    mod.use_collapse_triangulate = True
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
    m2 = ev.to_mesh()
    m2.calc_loop_triangles()
    p = np.empty(len(m2.vertices) * 3, np.float32)
    m2.vertices.foreach_get("co", p)
    t = np.empty(len(m2.loop_triangles) * 3, np.int32)
    m2.loop_triangles.foreach_get("vertices", t)
    ev.to_mesh_clear()
    bpy.data.objects.remove(ob)
    bpy.data.meshes.remove(me)
    return p.reshape(-1, 3).astype(float), t.reshape(-1, 3)


def decimate(pos, tri, target, weight_fn, pre=5, tag=None, seam=4.0):
    """Ausdünnen mit Gewicht: grob mit Blender auf das `pre`-fache, dann eigenes Quadrik-Verfahren, in dem `weight_fn(Punkte)`
    den Fehler je Punkt vervielfacht (Augen und Mund behalten viele Dreiecke, der Scheitel wenige).
    `tag` (je Dreieck, nur ohne Vorstufe `pre=0`): Farb-Platz; Grenzen zwischen zwei Plätzen bleiben als Linie stehen. Dann kommen
    drei Felder zurück: Punkte, Dreiecke, Kennung je Dreieck."""
    p, t = blender_decimate(pos, tri, target * pre) if pre else (np.asarray(pos, float), np.asarray(tri))
    P = p.tolist()
    T = [tuple(q) for q in t.tolist()]
    W = np.asarray(weight_fn(p), float).tolist()
    Q = [[0.0] * 10 for _ in P]
    vt = [set() for _ in P]

    def plane(a, b, c, w):
        ux, uy, uz = b[0] - a[0], b[1] - a[1], b[2] - a[2]
        vx, vy, vz = c[0] - a[0], c[1] - a[1], c[2] - a[2]
        nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
        ln = math.sqrt(nx * nx + ny * ny + nz * nz)
        if ln < 1e-12:
            return None
        nx, ny, nz = nx / ln, ny / ln, nz / ln
        d = -(nx * a[0] + ny * a[1] + nz * a[2])
        w = w * ln * 0.5
        return [w * nx * nx, w * nx * ny, w * nx * nz, w * nx * d, w * ny * ny, w * ny * nz, w * ny * d, w * nz * nz, w * nz * d, w * d * d]

    edges = {}
    for i, f in enumerate(T):
        q = plane(P[f[0]], P[f[1]], P[f[2]], 1.0)
        for v in f:
            vt[v].add(i)
            if q:
                Q[v] = [x + y for x, y in zip(Q[v], q)]
        for a, b in ((f[0], f[1]), (f[1], f[2]), (f[2], f[0])):
            e = (a, b) if a < b else (b, a)
            edges[e] = edges.get(e, 0) + 1
    sides = {}
    if tag is not None:
        for i, f in enumerate(T):
            for a, b in ((f[0], f[1]), (f[1], f[2]), (f[2], f[0])):
                sides.setdefault((a, b) if a < b else (b, a), set()).add(int(tag[i]))
    # Ränder festhalten: Ebene senkrecht zur Fläche durch die Randkante
    for i, f in enumerate(T):
        for a, b, c in ((f[0], f[1], f[2]), (f[1], f[2], f[0]), (f[2], f[0], f[1])):
            e = (a, b) if a < b else (b, a)
            line = edges[e] == 1
            if line or (tag is not None and len(sides[e]) > 1):
                A, B, C = P[a], P[b], P[c]
                n = _cross(_sub(B, A), _sub(C, A))
                m = [A[k] + n[k] / max(_len(n), 1e-12) * _len(_sub(B, A)) for k in range(3)]
                q = plane(A, B, m, 12.0 if line else seam)
                if q:
                    for v in (a, b):
                        Q[v] = [x + y for x, y in zip(Q[v], q)]

    def cost(a, b):
        q = [x + y for x, y in zip(Q[a], Q[b])]
        A, B = P[a], P[b]
        m = [(A[k] + B[k]) * 0.5 for k in range(3)]
        # kleinster Fehler: Gleichung 3x3, sonst Mitte oder ein Ende
        a00, a01, a02, b0, a11, a12, b1, a22, b2, _ = q
        c00, c01, c02 = a11 * a22 - a12 * a12, a02 * a12 - a01 * a22, a01 * a12 - a02 * a11
        det = a00 * c00 + a01 * c01 + a02 * c02
        tr = a00 + a11 + a22
        cand = [m, A, B]
        if abs(det) > 1e-4 * tr * tr * tr:
            c11, c12, c22 = a00 * a22 - a02 * a02, a01 * a02 - a00 * a12, a00 * a11 - a01 * a01
            x = [-(c00 * b0 + c01 * b1 + c02 * b2) / det, -(c01 * b0 + c11 * b1 + c12 * b2) / det, -(c02 * b0 + c12 * b1 + c22 * b2) / det]
            if _len(_sub(x, m)) < 1.2 * _len(_sub(A, B)):
                cand = [x]
        best = None
        for x in cand:
            X, Y, Z = x
            e = a00 * X * X + 2 * a01 * X * Y + 2 * a02 * X * Z + 2 * b0 * X + a11 * Y * Y + 2 * a12 * Y * Z + 2 * b1 * Y + a22 * Z * Z + 2 * b2 * Z + q[9]
            if best is None or e < best[0]:
                best = (e, x)
        w = max(W[a], W[b])
        ln = _len(_sub(A, B))
        # ein Hauch Kantenlänge: hält die Dreiecke auf ebenen Stellen brauchbar geformt
        return w * (max(best[0], 0.0) + 1e-4 * tr * ln * ln), best[1]

    ver = [0] * len(P)
    heap = []
    for a, b in sorted(edges):
        c, x = cost(a, b)
        heap.append((c, a, b, 0, 0, x))
    heapq.heapify(heap)
    alive = len(T)
    dead = [False] * len(T)
    gone = [False] * len(P)
    while alive > target and heap:
        c, a, b, va, vb, x = heapq.heappop(heap)
        if gone[a] or gone[b] or ver[a] != va or ver[b] != vb:
            continue
        both = vt[a] & vt[b]
        na = {v for i in vt[a] for v in T[i]}
        nb = {v for i in vt[b] for v in T[i]}
        if not both or len(na & nb) - 2 != len(both):
            continue                                  # würde das Netz verkleben
        ok = True
        for s, i in [(a, i) for i in vt[a] - both] + [(b, i) for i in vt[b] - both]:
            f = T[i]
            old = [P[v] for v in f]
            new = [x if v == s else P[v] for v in f]
            n0, n1 = _cross(_sub(old[1], old[0]), _sub(old[2], old[0])), _cross(_sub(new[1], new[0]), _sub(new[2], new[0]))
            l0, l1 = _len(n0), _len(n1)
            if l1 < 1e-9 or (n0[0] * n1[0] + n0[1] * n1[1] + n0[2] * n1[2]) < 0.35 * l0 * l1:
                ok = False
                break
        if not ok:
            continue
        for i in both:
            dead[i] = True
            alive -= 1
            for v in T[i]:
                vt[v].discard(i)
        for i in vt[b]:
            T[i] = tuple(a if v == b else v for v in T[i])
        vt[a] |= vt[b]
        vt[b] = set()
        gone[b] = True
        P[a] = list(x)
        W[a] = max(W[a], W[b])
        Q[a] = [u + v for u, v in zip(Q[a], Q[b])]
        ver[a] += 1
        for v in sorted({v for i in vt[a] for v in T[i]} - {a}):
            e = (a, v) if a < v else (v, a)
            c, y = cost(*e)
            heapq.heappush(heap, (c, e[0], e[1], ver[e[0]], ver[e[1]], y))
    t = np.array([f for i, f in enumerate(T) if not dead[i]], int)
    u, inv = np.unique(t, return_inverse=True)
    if tag is not None:
        return np.array(P)[u], inv.reshape(-1, 3), np.array([tag[i] for i in range(len(T)) if not dead[i]], int)
    return np.array(P)[u], inv.reshape(-1, 3)


def _sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def _cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def _len(a):
    return math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2])


def nearest(src, dst):
    """Index des nächsten Punkts in `src` für jeden Punkt in `dst`."""
    kd = KDTree(len(src))
    for i, p in enumerate(src.tolist()):
        kd.insert(p, i)
    kd.balance()
    return np.array([kd.find(p)[1] for p in dst.tolist()], int)


def vertex_normals(pos, tri):
    a, b, c = pos[tri[:, 0]], pos[tri[:, 1]], pos[tri[:, 2]]
    fn = np.cross(b - a, c - a)
    n = np.zeros_like(pos)
    for i in range(3):
        np.add.at(n, tri[:, i], fn)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
