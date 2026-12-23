"""Rückt beim Bauen Teile an, die ein paar Millimeter neben ihrem Nachbarn in der Luft hängen (Blüte neben dem Stiel, Deckel über dem Glas).

Gleiche Regel wie `check_shop_joints.py`: Was sich nicht berührt, ist lose. Jede lose Gruppe geht auf dem kürzesten Weg an das, was schon hängt
oder steht. Flache Teile (Klebestreifen, Schilder) bleiben 1 mm davor, sonst flimmern sie; alles andere greift 1 mm ein. Mehr als FERN rückt
nichts: Dann stimmt das Modell nicht, und die Prüfung meldet es weiter."""
import numpy as np
import trimesh
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree

import check_shop_joints as fugen

FERN = 0.026
MODELLE = ("aktionskorb", "apothekerglas_", "bandrollen", "blumeneimer_", "brille_", "brillenwand_", "buchtuete", "geldautomat", "kartenstaender", "kleiderstange_",
           "lippenstifte", "muetzenreihe", "pflanze_gummibaum", "pinnwand", "plakat_", "reihe_gesund_", "reihe_koerper_", "reihe_riegel", "schiene_", "schuhkartons",
           "schuhreihe_", "stehlampe", "strauss_", "ticketsaeule", "tontoepfe", "topf_", "topfreihe_", "uhr_", "wandspiegel", "wandstange", "wartebank", "wasserspender", "zettel_")


def _teile(p):
    """Zusammenhängende Netze als [Eintrag, Ecken, Dreiecke]."""
    out = []
    for items in p.parts.values():
        items[:] = [list(it) for it in items]
        for it in items:
            it[0] = np.asarray(it[0], float).copy()
            tri = np.asarray(it[2])
            if not len(tri):
                continue
            key = np.unique(np.round(it[0], 5), axis=0, return_inverse=True)[1].reshape(-1)
            t = key[tri]
            n = key.max() + 1
            lab = connected_components(coo_matrix((np.ones(len(t) * 2), (np.r_[t[:, 0], t[:, 1]], np.r_[t[:, 1], t[:, 2]])), (n, n)), False)[1]
            of = lab[t[:, 0]]
            for k in np.unique(of):
                out.append((it, np.unique(tri[of == k]), tri[of == k]))
    return out


def _proben(q):
    """Ecken, Kantenmitten und Viertel, Flächenmitten der Dreiecke (n, 3, 3)."""
    n = np.roll(q, -1, axis=1)
    return np.concatenate([q.reshape(-1, 3), ((q + n) / 2).reshape(-1, 3), (q * 0.75 + n * 0.25).reshape(-1, 3), (q * 0.25 + n * 0.75).reshape(-1, 3), q.mean(axis=1)])


def _nah(punkte, netz):
    """Kleinster Abstand der Punkte zu den Dreiecken und der Weg dorthin."""
    oben = cKDTree(_proben(netz)).query(punkte)[0].min()
    lo, hi = netz.min(axis=1), netz.max(axis=1)
    best, weg = 9.0, np.zeros(3)
    for s in range(0, len(punkte), 400):
        q = punkte[s:s + 400]
        i, j = np.nonzero((np.maximum(0, np.maximum(lo[None] - q[:, None], q[:, None] - hi[None])) ** 2).sum(axis=2) <= (oben + 1e-6) ** 2)      # nur, was näher sein kann
        if not len(i):
            continue
        v = trimesh.triangles.closest_point(netz[j], q[i]) - q[i]
        d = np.linalg.norm(v, axis=1)
        k = int(np.argmin(d))
        if d[k] < best:
            best, weg = d[k], v[k]
    return best, weg


def _weg(frei, fest):
    """Kürzester Weg (Länge, Vektor) der freien Dreiecke an die festen."""
    lo, hi = frei.min((0, 1)) - 0.05, frei.max((0, 1)) + 0.05
    fest = fest[((fest.max(1) >= lo) & (fest.min(1) <= hi)).all(1)]
    if not len(fest):
        return 9.0, np.zeros(3)
    a = _nah(_proben(frei), fest)
    q = _proben(fest)
    q = q[((q >= lo) & (q <= hi)).all(1)]
    if len(q):
        d, v = _nah(q, frei)
        if d < a[0]:
            return d, -v
    return a


def andocken(p):
    if not p.name.startswith(MODELLE):
        return p
    teile = _teile(p)
    dreiecke = lambda i: teile[i][0][0][teile[i][2]]
    ps = [dreiecke(i) for i in range(len(teile))]
    n = len(ps)
    lo, hi = np.array([q.min((0, 1)) for q in ps]), np.array([q.max((0, 1)) for q in ps])
    i, j = np.nonzero(np.triu(((lo[:, None] <= hi[None] + fugen.TOL) & (hi[:, None] >= lo[None] - fugen.TOL)).all(2), 1))
    of = np.arange(n)
    for a, b in zip(i, j):
        if of[a] != of[b] and fugen.gap(ps[a], ps[b], fugen.TOL * 1.01) <= fugen.TOL:
            of[of == of[b]] = of[a]
    gruppen = [np.nonzero(of == g)[0] for g in np.unique(of)]
    gross = max(gruppen, key=lambda m: (hi[m].max(0) - lo[m].min(0)).sum() + 0.001 * len(m))
    steht = p.ground or abs(lo[:, 1].min()) < 0.002
    frei = [m for m in gruppen if m is not gross and not (steht and lo[m, 1].min() < 0.004)]
    fest = np.concatenate([ps[k] for m in gruppen if not any(m is f for f in frei) for k in m])
    if p.name == "aktionskorb":                               # lose Ware fällt gerade nach unten, bis sie aufliegt
        for m in sorted(frei, key=lambda m: lo[m, 1].min()):
            for _ in range(40):
                neu = np.concatenate([dreiecke(t) for t in m])
                d = _weg(neu, fest)[0]
                if neu[:, :, 1].min() < 0.4212:
                    break                                     # liegt am Boden des Korbs
                for t in m:
                    teile[t][0][0][teile[t][1], 1] -= min(d, 0.04, neu[:, :, 1].min() - 0.4205) + 0.0002
                if d < 0.0008:
                    break
            neu = np.concatenate([dreiecke(t) for t in m])
            d, v = _weg(neu, fest)
            if 0.0008 < d < 0.006:                            # lehnt sich das letzte Stück an
                for t in m:
                    teile[t][0][0][teile[t][1]] += v * (1 + 0.0005 / d)
            fest = np.concatenate([fest] + [dreiecke(t) for t in m])
        return p
    wege = [_weg(np.concatenate([ps[k] for k in m]), fest) for m in frei]
    while frei:
        k = int(np.argmin([w[0] for w in wege]))
        m, (d, v) = frei.pop(k), wege.pop(k)
        if d > FERN:
            break
        flach = (hi[m].max(0) - lo[m].min(0)).min() < 0.002
        if d > (0.001 if flach else 0.0):
            zug = v / max(d, 1e-9) * (d - 0.001 if flach else d + 0.001)
            for t in m:
                teile[t][0][0][teile[t][1]] += zug
        neu = np.concatenate([dreiecke(t) for t in m])
        fest = np.concatenate([fest, neu])
        for q, w in enumerate(wege):                          # das angerückte Teil trägt jetzt selbst
            x = _weg(np.concatenate([ps[t] for t in frei[q]]), neu)
            if x[0] < w[0]:
                wege[q] = x
    return p


class Angedockt:
    """Verpackt einen Bauer, bleibt für den Prozess-Pool verschickbar."""

    def __init__(self, bau):
        self.bau = bau

    def __call__(self):
        p = self.bau()
        return [andocken(q) for q in p] if isinstance(p, (list, tuple)) else andocken(p)
