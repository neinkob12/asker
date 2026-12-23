"""Verfeinerung der Kleidung und Haut: aus dem groben Netz von people_body.py wird ein rundes Netz mit Falten.

1. Jede Kante wird zweimal geteilt, die neuen Punkte wölben sich nach den Normalen der Enden (gewölbte Dreiecke statt Ecken).
2. Falten als Verschiebung nach außen: um den Ellbogen, in der Achsel, am Bund, im Schritt, in der Kniekehle, gestaucht am Saum.
   Der Ort steht in der Ruhelage, gerechnet wird in der hängenden Haltung (dort sieht man sie).
3. Ausdünnen auf die Dreieckszahl der Stufe (`people_sculpt.decimate`): Dreiecke bleiben, wo Falten und Kanten sind."""
import numpy as np
from mathutils.kdtree import KDTree

from people_sculpt import decimate

ELBOW, KNEE, WRIST = 0.466, 0.53, 0.739

# Wie stark ein Stoff Falten wirft (Rumpf, Ärmel, Bein)
CLOTH = {
    "tee": (0.8, 0.9, 0), "sweater": (0.9, 1.0, 0), "hoodie": (1.1, 1.25, 0), "bomber": (0.9, 1.1, 0), "coat": (0.6, 1.0, 0), "vest": (0.5, 0.9, 0),
    "police": (0.7, 0.9, 0), "shirt": (0.9, 1.0, 0), "tank": (0.5, 0, 0), "jacket": (0.8, 1.2, 0), "puffer": (0.0, 0.3, 0), "apron": (0.4, 0, 0),
    "hivis": (0.5, 0, 0), "jeans": (0, 0, 1.0), "trousers": (0, 0, 0.8), "joggers": (0, 0, 1.2), "cargo": (0, 0, 1.3), "shorts": (0, 0, 0.7),
    "skirt": (0, 0, 0.0), "leggings": (0, 0, 0.15),
}


def ss(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def bell(c, w, x):
    return np.exp(-(((x - c) / w) ** 2))


def norm(a):
    return a / np.maximum(np.linalg.norm(a, axis=1, keepdims=True), 1e-12)


def weld(pos):
    _, first, inv = np.unique(np.round(pos * 5000).astype(np.int64), axis=0, return_index=True, return_inverse=True)
    return first, inv.ravel()


def normals(pos, tri):
    first, inv = weld(pos)
    w = inv[tri]
    fn = np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]])
    acc = np.zeros((len(first), 3))
    for k in range(3):
        np.add.at(acc, w[:, k], fn)
    return norm(acc)[inv]


def split(m):
    """Einmal teilen: aus jedem Dreieck vier, Kantenmitten gewölbt."""
    t, p, n = m["tri"], m["pos"], m["nrm"]
    e = np.sort(np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]), 1)
    u, inv = np.unique(e, axis=0, return_inverse=True)
    inv = inv.ravel()
    a, b = u[:, 0], u[:, 1]
    d = p[b] - p[a]
    ln = np.linalg.norm(d, axis=1)
    bow = ((d * n[b]).sum(1)[:, None] * n[b] - (d * n[a]).sum(1)[:, None] * n[a]) / 8
    k = np.clip(((n[a] * n[b]).sum(1) - 0.1) / 0.5, 0, 1) * ss(0.010, 0.022, ln)
    out = {}
    out["pos"] = np.concatenate([p, (p[a] + p[b]) / 2 + bow * k[:, None]])
    out["nrm"] = np.concatenate([n, norm(n[a] + n[b] + 1e-9)])
    for q in ("w", "shade", "au", "av", "det"):
        out[q] = np.concatenate([m[q], (m[q][a] + m[q][b]) / 2])
    out["slot"] = np.concatenate([m["slot"], m["slot"][a]])
    c = len(p) + inv.reshape(3, -1)
    out["tri"] = np.concatenate([np.stack([t[:, 0], c[0], c[2]], 1), np.stack([c[0], t[:, 1], c[1]], 1), np.stack([c[2], c[1], t[:, 2]], 1), np.stack([c[0], c[1], c[2]], 1)])
    return out


def to_rest(pos, nrm, w, H):
    """Umkehrung der Gewichtung: aus der hängenden Haltung in die Ruhelage. H: (Knochen, 4, 4)"""
    M = np.linalg.inv(np.einsum("nb,bij->nij", w, H))
    p = np.einsum("nij,nj->ni", M[:, :3, :3], pos) + M[:, :3, 3]
    return p, norm(np.einsum("nij,nj->ni", M[:, :3, :3], nrm))


def neck(r, male):
    """Hals: Kopfnicker vom Ohr zum Brustbein, Grube dazwischen, beim Mann der Kehlkopf, Schlüsselbeine."""
    x, y, z = np.abs(r[:, 0]), r[:, 1], r[:, 2]
    t = np.clip((1.640 - y) / 0.145, 0, 1)
    line = 0.060 - 0.046 * t ** 1.2
    h = (0.0050 if male else 0.0038) * bell(line, 0.011, x) * (z > -0.03) * ss(1.475, 1.50, y)
    h -= 0.0045 * bell(0, 0.011, x) * bell(1.492, 0.014, y) * (z > 0)
    if male:
        h += 0.0070 * bell(0, 0.010, x) * bell(1.552, 0.013, y) * (z > 0)
    # Schlüsselbein
    h += 0.0045 * np.exp(-((y - 1.478 - 0.10 * (x - 0.03)) / 0.008) ** 2) * ss(0.012, 0.03, x) * (1 - ss(0.12, 0.16, x)) * (z > -0.01)
    return h


def ridge(x, sharp=1.6):
    """Faltenprofil 0..1: runder Rücken, engere Rinne"""
    return np.abs(np.cos(x * 0.5)) ** sharp


def folds(kind, r, hang):
    """Höhe der Falten (m) am Ort r der Ruhelage."""
    body, arm, leg = CLOTH.get(kind, (0, 0, 0))
    x, y, z = np.abs(r[:, 0]), r[:, 1], r[:, 2]
    sg = np.sign(r[:, 0] + 1e-9)
    h = np.zeros(len(r))
    on_arm = ss(0.21, 0.27, x) * (y > 1.25)
    on_leg = ss(0.90, 0.82, y) * (1 - on_arm)
    on_body = (1 - on_arm) * ss(0.86, 0.92, y)
    if arm:
        # Winkel um den Arm: 0 vorn (Beuge), Falten laufen als Wendel und werden in der Beuge tief
        a = np.arctan2(y - 1.441, z + 0.068)
        bend = 0.35 + 0.65 * (0.5 + 0.5 * np.cos(a + 0.5))
        h += arm * on_arm * 0.0065 * bell(ELBOW, 0.085, x) * bend * ridge((x - ELBOW) * 175 + 1.3 * np.sin(a + sg * 0.6) + 0.5 * sg)
        h += arm * on_arm * 0.0050 * bell(0.655, 0.075, x) * ridge(x * 190 + 1.6 * np.sin(a * 1.0 + 1.0 + sg))
        h += arm * on_arm * 0.0040 * bell(0.32, 0.10, x) * ridge(x * 105 + 2.0 * a + sg)
    if body:
        # Achsel: strahlenförmig zur Brust und zum Rücken
        dx, dy = x - 0.165, y - 1.335
        rad = np.hypot(dx, dy)
        ang = np.arctan2(dy, -dx)
        h += body * on_body * 0.0060 * bell(0.055, 0.060, rad) * ridge(ang * 7.0 + 0.6 * sg) * (y < 1.44)
        # Bund: gestaucht, an den Seiten mehr als vorn
        side = 0.55 + 0.45 * ss(0.04, 0.13, x)
        lo = 0.0065 * bell(1.02, 0.065, y) * side * ridge(y * 118 + 1.4 * np.sin(r[:, 0] * 17 + 0.8) + 0.9 * np.sin(z * 14))
        # lange weiche Züge über Bauch und Rücken
        lon = 0.0045 * bell(1.14, 0.10, y) * ridge(r[:, 0] * 48 + y * 21 * sg + 1.2 * np.sin(y * 13), 1.2)
        h += body * on_body * (lo + lon)
    if leg:
        lx = x - 0.092
        a = np.arctan2(lx, z + 0.005)
        back, front = 0.5 - 0.5 * np.cos(a), 0.5 + 0.5 * np.cos(a)
        # Schritt: Strahlen von der Mitte schräg nach außen oben
        dx, dy = x + 0.004, y - 0.795
        ang, rad = np.arctan2(dy, dx), np.hypot(dx, dy)
        h += leg * 0.0055 * bell(0.075, 0.055, rad) * ridge(ang * 7.5 + 0.7 * sg) * (0.4 + 0.6 * front)
        # Gesäßfalte und Kniekehle
        h += leg * on_leg * 0.0055 * back * bell(0.735, 0.045, y) * ridge(y * 150 + 1.2 * np.sin(a))
        h += leg * on_leg * (0.0065 * back + 0.0035 * front) * bell(KNEE - 0.01, 0.075, y) * ridge(y * 165 + 1.4 * np.sin(a + 0.8 * sg))
        # Saum staucht auf dem Schuh, darüber lange Züge
        stack = leg if kind not in ("shorts", "leggings") else 0.0
        h += stack * on_leg * 0.0075 * bell(0.150, 0.075, y) * ridge(y * 172 + 1.7 * np.sin(a + 0.9 * sg)) * (0.65 + 0.35 * front)
        h += leg * on_leg * 0.0030 * bell(0.36, 0.13, y) * ridge(a * 2.0 + y * 24 * sg)
        h += leg * on_leg * 0.0030 * bell(0.66, 0.06, y) * ridge(a * 3.0 - y * 26 * sg)
    if kind == "skirt":
        a = np.arctan2(r[:, 0], z + 0.03)
        h += 0.011 * ss(0.90, 0.60, y) * ridge(a * 9.0 + 0.8 * np.sin(y * 9), 1.1)
    # Knopfleiste, Reißverschluss und Taschenkanten liegen glatt
    h *= 1 - on_body * (z > 0.0) * (1 - ss(0.025, 0.075, x)) * (kind in ("jacket", "puffer", "shirt", "bomber", "police", "vest", "coat", "polo", "rolled", "kittel", "blazer"))
    if kind in ("coat", "kittel"):
        a = np.arctan2(r[:, 0], z + 0.03)
        h += 0.008 * ss(0.95, 0.65, y) * ridge(a * 6.0 + 0.6, 1.1)
    return h


FOLD_SLOTS = (2, 3, 4, 15, 18, 19)


def build(m, kind, H, targets):
    """m: grobes Netz (pos, nrm, tri nach außen, w dicht, slot, shade, au, av, det). Gibt je Zielzahl ein fertiges Teil in der Ruhelage."""
    base = len(m["tri"])
    m = split(split(m))
    r, _ = to_rest(m["pos"], m["nrm"], m["w"], H)
    m["nrm"] = normals(m["pos"], m["tri"])
    if kind in CLOTH:
        h = folds(kind, r, m["pos"]) * np.isin(m["slot"], FOLD_SLOTS)
        # am Rand zu einem anderen Platz auslaufen (Bündchen, Kragen)
        m["pos"] = m["pos"] + m["nrm"] * h[:, None]
        m["shade"] = m["shade"] * (1 - 0.14 * np.clip(1 - h / 0.004, 0, 1) * (folds(kind, r + 1e-9, None) > 0.0006))
        m["nrm"] = normals(m["pos"], m["tri"])
    elif kind.startswith("skin"):
        m["pos"] = m["pos"] + m["nrm"] * neck(r, kind == "skin_m")[:, None]
        m["nrm"] = normals(m["pos"], m["tri"])
    first, inv = weld(m["pos"])
    tri = inv[m["tri"]]
    tag = m["slot"][m["tri"][:, 0]]
    ok = (tri[:, 0] != tri[:, 1]) & (tri[:, 1] != tri[:, 2]) & (tri[:, 2] != tri[:, 0])
    p, t, g = m["pos"][first], tri[ok], tag[ok]
    out = []
    for frac, cap in targets:
        goal = min(int(base * frac), cap)
        if len(t) > goal:
            p, t, g = decimate(p, t, goal, lambda q: np.ones(len(q)), 0, g)
        out.append(finish(m, p, t, g, H))
    return out


def nearest_facing(src, sn, dst, dn):
    kd = KDTree(len(src))
    for i, p in enumerate(src.tolist()):
        kd.insert(p, i)
    kd.balance()
    out = []
    for p, n in zip(dst.tolist(), dn):
        best = min(((d + 0.01 * (1 - float(sn[i] @ n)), i) for _, i, d in kd.find_n(p, 6)))
        out.append(best[1])
    return np.array(out, int)


def finish(m, p, t, g, H):
    """Punkte je Platz trennen, Eigenschaften vom feinen Netz holen, in die Ruhelage rechnen."""
    keys = np.stack([t.ravel(), np.repeat(g, 3)], 1)
    u, inv = np.unique(keys, axis=0, return_inverse=True)
    pos, slot = p[u[:, 0]], u[:, 1]
    k = np.zeros(len(u), int)
    for s in np.unique(slot):
        src = np.nonzero(m["slot"] == s)[0]
        dst = np.nonzero(slot == s)[0]
        # zwei Lagen Stoff liegen dicht beieinander: die Normale entscheidet mit
        fn = normals(p, t)[u[dst, 0]]
        k[dst] = src[nearest_facing(m["pos"][src], m["nrm"][src], pos[dst], fn)]
    w = m["w"][k]
    q, n = to_rest(pos, m["nrm"][k], w, H)
    d = dict(pos=q, nrm=n, slot=slot, idx=inv.reshape(-1, 3), w=w)
    for c in ("shade", "au", "av", "det"):
        d[c] = m[c][k]
    return d
