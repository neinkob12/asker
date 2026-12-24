"""Hängt in einem Ladenmodell etwas in der Luft? (Auftrag 64, docs/laeden-innen.md)

Zerlegt jedes Modell in seine Einzelteile und verbindet Teile, die sich berühren (Abstand bis TOL) oder durchdringen. Jede Gruppe muss am größten
Teil hängen oder auf dem Boden stehen (bei `ground`). Was übrig bleibt, wird mit Lage und Lücke gemeldet; Ende mit Fehler, wenn es etwas gibt.

  python3 tools/check_shop_joints.py [essen|handel|gastro|dienste|zimmer|kueche|bau] [modell …]
"""
import hashlib
import importlib
import multiprocessing
import os
import pickle
import sys
import tempfile

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

CACHE = os.path.join(tempfile.gettempdir(), "laden_fugen")
RULES = open(__file__, "rb").read()
TOL = 0.0016            # so viel Luft (m) sieht niemand


def pieces(p):
    """Alle zusammenhängenden Netze: Dreiecke als (n, 3, 3)."""
    out = []
    for items in p.parts.values():
        for it in items:
            pos, tri = np.asarray(it[0], float), np.asarray(it[2])
            if not len(tri):
                continue
            key = np.unique(np.round(pos, 5), axis=0, return_inverse=True)[1].reshape(-1)
            t = key[tri]
            n = key.max() + 1
            lab = connected_components(coo_matrix((np.ones(len(t) * 2), (np.r_[t[:, 0], t[:, 1]], np.r_[t[:, 1], t[:, 2]])), (n, n)), False)[1]
            of = lab[t[:, 0]]
            for k in np.unique(of):
                out.append(pos[tri[of == k]])
    return out


def _seg_seg(p1, q1, p2, q2):
    d1, d2, r = q1 - p1, q2 - p2, p1 - p2
    a, e, f = (d1 * d1).sum(-1) + 1e-18, (d2 * d2).sum(-1) + 1e-18, (d2 * r).sum(-1)
    b, c = (d1 * d2).sum(-1), (d1 * r).sum(-1)
    den = a * e - b * b
    s = np.where(den > 1e-16, np.clip((b * f - c * e) / np.where(den > 1e-16, den, 1), 0, 1), 0.0)
    t = np.clip((b * s + f) / e, 0, 1)
    s = np.clip((b * t - c) / a, 0, 1)
    return np.linalg.norm(p1 + d1 * s[..., None] - p2 - d2 * t[..., None], axis=-1)


def _pt_tri(p, t):
    """Abstand Punkt zu Dreieck, wenn der Fußpunkt innen liegt, sonst groß (den Rest machen die Kanten)."""
    n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
    ln = np.linalg.norm(n, axis=1) + 1e-18
    n = n / ln[:, None]
    ok = np.ones(len(p), bool)
    for k in range(3):
        e = t[:, (k + 1) % 3] - t[:, k]
        ok &= (np.cross(e, p - t[:, k]) * n).sum(1) >= -1e-9
    return np.where(ok, np.abs(((p - t[:, 0]) * n).sum(1)), 9.0)


def _cut(a, b, t):
    """Schneidet die Strecke a-b das Dreieck?"""
    n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
    da, db = ((a - t[:, 0]) * n).sum(1), ((b - t[:, 0]) * n).sum(1)
    hit = da * db < 0
    x = a + (b - a) * (da / np.where(np.abs(da - db) > 1e-18, da - db, 1))[:, None]
    for k in range(3):
        e = t[:, (k + 1) % 3] - t[:, k]
        hit &= (np.cross(e, x - t[:, k]) * n).sum(1) >= -1e-12
    return hit


def gap(A, B, limit):
    """Kleinster Abstand zweier Netze, 0 bei Durchdringung, `limit` wenn weiter weg."""
    lo, hi = B.min((0, 1)) - limit, B.max((0, 1)) + limit
    A = A[((A.max(1) >= lo) & (A.min(1) <= hi)).all(1)]
    if not len(A):
        return limit
    lo, hi = A.min((0, 1)) - limit, A.max((0, 1)) + limit
    B = B[((B.max(1) >= lo) & (B.min(1) <= hi)).all(1)]
    if not len(B):
        return limit
    best = limit
    amin, amax, bmin, bmax = A.min(1), A.max(1), B.min(1), B.max(1)
    for s in range(0, len(A), 200):
        near = ((amin[s:s + 200, None] <= bmax[None] + limit) & (amax[s:s + 200, None] >= bmin[None] - limit)).all(2)
        i, j = np.nonzero(near)
        if not len(i):
            continue
        a, b = A[i + s], B[j]
        for k in range(3):
            if _cut(a[:, k], a[:, (k + 1) % 3], b).any() or _cut(b[:, k], b[:, (k + 1) % 3], a).any():
                return 0.0
            best = min(best, _pt_tri(a[:, k], b).min(), _pt_tri(b[:, k], a).min())
            for m in range(3):
                best = min(best, _seg_seg(a[:, k], a[:, (k + 1) % 3], b[:, m], b[:, (m + 1) % 3]).min())
        if best <= 0.0003:
            return best
    return best


def loose(p):
    """Liste (Mitte, Maße, Lücke) der Teile, die nirgends hängen."""
    ps = pieces(p)
    n = len(ps)
    lo, hi = np.array([q.min((0, 1)) for q in ps]), np.array([q.max((0, 1)) for q in ps])
    parent = list(range(n))

    def root(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i
    order = np.argsort(-(hi - lo).prod(1) - (hi - lo).sum(1) * 1e-3)
    for x, i in enumerate(order):
        js = order[x + 1:]
        js = js[((lo[js] <= hi[i] + TOL) & (hi[js] >= lo[i] - TOL)).all(1)]
        for j in js:
            if root(i) != root(j) and gap(ps[i], ps[j], TOL * 1.01) <= TOL:
                parent[root(j)] = root(i)
    groups = {}
    for i in range(n):
        groups.setdefault(root(i), []).append(i)
    size = {g: (hi[m].max(0) - lo[m].min(0)).sum() + 0.001 * len(m) for g, m in groups.items()}
    main = max(size, key=size.get)
    out = []
    steht = p.ground or abs(lo[:, 1].min()) < 0.002          # Warenreihen haben keinen Bodenschatten, stehen aber auf dem Regalboden (y = 0)
    for g, m in groups.items():
        a, b = lo[m].min(0), hi[m].max(0)
        if g == main or (steht and a[1] < 0.004):
            continue
        body = np.concatenate([ps[i] for i in m])
        inside = [k for k in range(n) if root(k) != g and (lo[k] <= a).all() and (hi[k] >= b).all() and len(ps[k]) >= 12 and _inside(body.mean((0, 1)), ps[k])]
        if inside:
            continue                                  # steckt ganz in einem anderen Teil, unsichtbar
        others = [ps[k] for k in range(n) if root(k) != g and (lo[k] <= b + 0.05).all() and (hi[k] >= a - 0.05).all()]
        d = min([gap(body, o, 0.05) for o in others], default=0.05)
        out.append(((a + b) / 2, b - a, d, len(m)))
    return out


def _inside(pt, t):
    d = np.array([0.5377, 0.7911, 0.2917])
    far = pt + d * 50
    return bool(_cut(np.tile(pt, (len(t), 1)), np.tile(far, (len(t), 1)), t).sum() % 2)


def cached(p):
    """Unveränderte Modelle nicht noch einmal rechnen (Zwischenspeicher im Temp-Ordner, Schlüssel = Netz und dieses Skript)."""
    h = hashlib.sha1(RULES)
    h.update(str(p.ground).encode())
    for items in p.parts.values():
        for it in items:
            h.update(np.round(np.asarray(it[0], float), 6).tobytes())
            h.update(np.asarray(it[2]).tobytes())
    f = os.path.join(CACHE, h.hexdigest())
    if os.path.exists(f):
        with open(f, "rb") as q:
            return pickle.load(q)
    out = loose(p)
    os.makedirs(CACHE, exist_ok=True)
    with open(f + ".%d" % os.getpid(), "wb") as q:
        pickle.dump(out, q)
    os.replace(f + ".%d" % os.getpid(), f)
    return out


def job(a):
    mod, k = a
    fn = getattr(MODS[mod], "BUILD", None) or MODS[mod].ALL
    p = fn[k]()
    return [(q.name, cached(q)) for q in (p if isinstance(p, (list, tuple)) else [p])]


MODS = {}


def load(src):
    if src in ("zimmer", "kueche", "bau"):               # Einrichtung der eigenen Wohnung (build_home_models.py)
        import build_home_models
        import shopkit
        sheet, _ = build_home_models.load(src)
        if sheet.items:
            sheet.pack()
        shopkit.use_sheet(sheet)
        for m in build_home_models.SOURCES[src]:
            if m in sys.modules:
                MODS[m] = sys.modules[m]
        return
    b = importlib.import_module({"essen": "build_shop_food", "gastro": "build_shop_gastro", "handel": "build_shop_retail", "dienste": "build_shop_dienste"}[src])
    if src in ("essen", "gastro"):
        import shopkit
        sheet = shopkit.Sheet(16)
    else:
        make_sheet = importlib.import_module("shopdienste_base" if src == "dienste" else "shopretail_kit").make_sheet
        import shopkit
        shopkit.use_sheet(make_sheet())
    for m in getattr(b, "PARTS", None) or b.MODULES:
        try:
            MODS[m] = importlib.import_module(m)
        except ModuleNotFoundError:
            continue
        if src in ("essen", "gastro"):
            MODS[m].cells(sheet)
    if src in ("essen", "gastro"):
        sheet.pack()
        shopkit.use_sheet(sheet)


def main():
    args = sys.argv[1:] or ["essen"]
    load(args[0])
    want = set(args[1:])
    jobs = [(m, k) for m, mod in MODS.items() for k in range(len(getattr(mod, "BUILD", None) or mod.ALL))]
    bad = 0
    with multiprocessing.Pool(min(4, multiprocessing.cpu_count())) as pool:
        for name, items in (r for rs in pool.imap(job, jobs) for r in rs):
            if want and name not in want:
                continue
            for c, s, d, m in sorted(items, key=lambda q: -q[1].sum())[:6]:
                print("%-20s lose bei (%.3f %.3f %.3f), Maße %.3f %.3f %.3f, Lücke %s mm, %d Teile" % (name, *c, *s, "%.1f" % (d * 1000) if d < 0.05 else "über 50", m))
            if len(items) > 6:
                print("%-20s … und %d weitere" % (name, len(items) - 6))
            bad += bool(items)
    print("Modelle mit losen Teilen: %d" % bad)
    sys.exit(bad > 0)


if __name__ == "__main__":
    main()
