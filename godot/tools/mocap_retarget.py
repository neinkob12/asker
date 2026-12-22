"""Bewegungen auf das Skelett des Spiels übertragen (Auftrag 59). Nur Rechnung, kein Lesen oder Schreiben von Dateien.

Achsen wie im Spiel: Y oben, Figur schaut nach +Z, +X ist ihre linke Seite; Meter, Sekunden, Quaternionen (x, y, z, w).
Ablauf: Lage aller Knochen je Bild -> Drehungen übertragen -> Füße an den Boden heften -> Beine per Zwei-Knochen-Rechnung.
"""
import numpy as np

from mocap_source import qaxis, qbetween, qinv, qmul, qrot, qslerp

SIDES = ("L", "R")
FPS = 30


class Rig:
    """Zielskelett aus der glTF-Datei der Figur: Namen, Eltern, Ruhelage (örtlich und im Raum)."""

    def __init__(self, gltf):
        nodes = gltf.nodes
        parent = {}
        for i, n in enumerate(nodes):
            for c in n.get("children", []):
                parent[c] = i
        self.names, self.parents, self.lrot, self.lpos = [], [], [], []

        def walk(i, p):
            n = nodes[i]
            k = len(self.names)
            self.names.append(n["name"])
            self.parents.append(p)
            q = np.array(n.get("rotation", [0, 0, 0, 1]), float)
            self.lrot.append(q / np.linalg.norm(q))
            self.lpos.append(np.array(n.get("translation", [0, 0, 0]), float))
            for c in n.get("children", []):
                walk(c, k)

        walk(gltf.index["root"], -1)
        self.idx = {n: i for i, n in enumerate(self.names)}
        self.lrot, self.lpos = np.array(self.lrot), np.array(self.lpos)
        self.grot, self.gpos = self.fk(self.lrot[None], self.lpos[self.idx["DEF-hips"]][None])
        self.grot, self.gpos = self.grot[0], self.gpos[0]
        self.leg = self.dist("DEF-thigh.L", "DEF-shin.L") + self.dist("DEF-shin.L", "DEF-foot.L")

    def dist(self, a, b):
        return float(np.linalg.norm(self.gpos[self.idx[a]] - self.gpos[self.idx[b]]))

    def fk(self, lrot, hips):
        """örtliche Drehungen [Bild, Knochen, 4] und Ort der Hüfte (örtlich) -> Drehungen und Orte im Raum"""
        n = len(lrot)
        g = np.zeros((n, len(self.names), 4))
        p = np.zeros((n, len(self.names), 3))
        for i, par in enumerate(self.parents):
            lp = hips if self.names[i] == "DEF-hips" else np.broadcast_to(self.lpos[i], (n, 3))
            if par < 0:
                g[:, i], p[:, i] = lrot[:, i], lp
            else:
                g[:, i] = qmul(g[:, par], lrot[:, i])
                p[:, i] = p[:, par] + qrot(g[:, par], lp)
        return g, p


SPAN = {  # Richtung eines Gliedes: Knochen -> nächstes Gelenk (Ziel / Quelle)
    "upper_arm": ("forearm", "Shoulder", "Elbow"), "forearm": ("hand", "Elbow", "Wrist"), "hand": ("f_middle.01", "Wrist", "Wrist_End"),
    "thigh": ("shin", "Hip", "Knee"), "shin": ("foot", "Knee", "Ankle")}


def map_bvh(rig, bvh, a, z):
    """Drehungen im Raum für jeden übertragenen Knochen, Bilder a..z der Aufnahme. Rumpf 1:1, Glieder in ihrer Richtung angeglichen."""
    src = {}
    r = lambda n: bvh.rot[a:z, bvh.idx[n]]
    src["DEF-hips"] = r("Hips")
    src["DEF-spine.001"] = qslerp(r("Chest"), r("Chest2"), 0.3 * np.ones(z - a))
    src["DEF-spine.002"] = qslerp(r("Chest2"), r("Chest3"), 0.6 * np.ones(z - a))
    src["DEF-spine.003"] = r("Chest4")
    src["DEF-neck"], src["DEF-head"] = r("Neck"), r("Head")
    for s, full in (("L", "Left"), ("R", "Right")):
        src["DEF-shoulder." + s] = r(full + "Collar")
        for bone, joint in (("upper_arm", "Shoulder"), ("forearm", "Elbow"), ("hand", "Wrist"), ("thigh", "Hip"), ("shin", "Knee"),
                            ("foot", "Ankle"), ("toe", "Toe")):
            src["DEF-%s.%s" % (bone, s)] = r(full + joint)
    out = {}
    rest = bvh_rest(bvh)
    for n, q in src.items():
        i = rig.idx[n]
        align = np.array([0, 0, 0, 1.0])
        kind = n[4:-2]
        if kind in SPAN:
            nxt, s0, s1 = SPAN[kind]
            side = n[-1]
            full = "Left" if side == "L" else "Right"
            d = rig.gpos[rig.idx["DEF-%s.%s" % (nxt, side)]] - rig.gpos[i]
            e = rest[bvh.idx[full + s1]] - rest[bvh.idx[full + s0]]
            align = qbetween(d, e)
        out[n] = qmul(qmul(q, align), rig.grot[i])
    return out


def bvh_rest(bvh):
    p = np.zeros_like(bvh.offsets)
    for i, par in enumerate(bvh.parents):
        p[i] = bvh.offsets[i] + (p[par] if par >= 0 else 0)
    return p


def smooth(x, sigma, loop):
    """Gauß-Glättung über Bilder (Spalten einzeln)"""
    if sigma <= 0:
        return x
    n = int(3 * sigma) + 1
    k = np.exp(-0.5 * (np.arange(-n, n + 1) / sigma) ** 2)
    k /= k.sum()
    x = np.asarray(x, float)
    y = np.pad(x, [(n, n)] + [(0, 0)] * (x.ndim - 1), mode="wrap" if loop else "edge")
    return np.apply_along_axis(lambda c: np.convolve(c, k, "valid"), 0, y)


def runs(mask, loop):
    """zusammenhängende True-Stücke als (Beginn, Länge); bei Schleifen über das Ende hinweg"""
    n = len(mask)
    if mask.all():
        return [(0, n)]
    out, start = [], 0
    if loop:
        start = int(np.argmin(mask))
    i = 0
    while i < n:
        if mask[(start + i) % n]:
            j = i
            while j < n and mask[(start + j) % n]:
                j += 1
            out.append(((start + i) % n, j - i))
            i = j
        else:
            i += 1
    return out


def clean(mask, loop, gap, least):
    m = mask.copy()
    for inv, lim in ((True, gap), (False, least)):
        for a, l in runs(~m if inv else m, loop):
            edge = not loop and (a == 0 or a + l == len(m))
            if l < lim and not edge and l < len(m):
                m[(a + np.arange(l)) % len(m)] = inv
    return m


class Body:
    """Eine übertragene Bewegung in der Welt: Drehungen je Knochen, Ort der Hüfte, dazu Füße."""

    def __init__(self, rig, grot, hips, loop, travel):
        """grot {Knochen: [Bild, 4]}, hips [Bild, 3] Welt, travel [Bild, 3] Weg der Figur (wird am Ende abgezogen), bei Schleifen + Schritt"""
        self.rig, self.g, self.hips, self.loop, self.travel = rig, {k: v.copy() for k, v in grot.items()}, hips.copy(), loop, travel
        self.n = len(hips)
        self.step = None         # Weg einer ganzen Schleife

    def _off(self, a, b):
        r = self.rig
        return qrot(qinv(r.grot[r.idx[a]]), r.gpos[r.idx[b]] - r.gpos[r.idx[a]])

    def leg_points(self, s):
        th = self.hips + qrot(self.g["DEF-hips"], self._off("DEF-hips", "DEF-thigh." + s))
        kn = th + qrot(self.g["DEF-thigh." + s], self._off("DEF-thigh." + s, "DEF-shin." + s))
        an = kn + qrot(self.g["DEF-shin." + s], self._off("DEF-shin." + s, "DEF-foot." + s))
        return th, kn, an

    def sole(self, s, ankle):
        """Ferse und Ballen auf der Sohle"""
        r = self.rig
        i, j = r.idx["DEF-foot." + s], r.idx["DEF-toe." + s]
        an, to = r.gpos[i], r.gpos[j]
        inv = qinv(r.grot[i])
        q = self.g["DEF-foot." + s]
        heel = ankle + qrot(q, qrot(inv, np.array([0, -an[1], -0.045])))
        ball = ankle + qrot(q, qrot(inv, np.array([to[0] - an[0], -an[1], to[2] - an[2]])))
        return heel, ball

    def plant(self, contact, stretch=1.0, rise=0.0, clear=0.004):
        """Füße heften. contact {Seite: [Bild] bool}. stretch streckt den Schritt in Laufrichtung (Weg der Hüfte ist schon gestreckt)."""
        n, loop = self.n, self.loop
        target, knee = {}, {}
        for s in SIDES:
            th, kn, an = self.leg_points(s)
            rel = an - th
            a = th + rel * np.array([1, 1, stretch])
            heel, ball = self.sole(s, a)
            low = np.minimum(heel[:, 1], ball[:, 1])
            wb = 1.0 / (1.0 + np.exp(np.clip((ball[:, 1] - heel[:, 1]) / 0.006, -40, 40)))      # 1 = Ballen trägt
            corr = np.full((n, 3), np.nan)
            stances = runs(contact[s], loop)
            for b, l in stances:
                k = (b + np.arange(l)) % n
                wrap = ((b + np.arange(l)) // n)[:, None] * (self.step if loop else np.zeros(3))
                h, c = heel[k] + wrap, ball[k] + wrap
                dh, dc = np.diff(h, axis=0), np.diff(c, axis=0)
                w = 0.5 * (wb[k][1:] + wb[k][:-1])[:, None]
                slip = np.concatenate([np.zeros((1, 3)), np.cumsum(dh * (1 - w) + dc * w, 0)])
                x = -slip
                x -= x.mean(0)
                x[:, 1] = -low[k]
                corr[k] = x
            # Schwungphase: weich von der letzten zur nächsten Verschiebung, nie unter den Boden
            if not stances:
                corr[:] = 0.0
                corr[:, 1] = np.maximum(-low, 0)
            else:
                order = sorted(stances)
                for q in range(len(order)):
                    b, l = order[q]
                    e = b + l
                    if q + 1 < len(order):
                        nx = order[q + 1][0]
                    elif loop:
                        nx = order[0][0] + n
                    else:
                        nx = n
                    m = nx - e
                    if m <= 0:
                        continue
                    c0 = corr[(e - 1) % n]
                    c1 = corr[nx % n] if (loop or nx < n) else c0
                    u = (np.arange(m) + 1.0) / (m + 1.0)
                    u = (u * u * (3 - 2 * u))[:, None]
                    corr[(e + np.arange(m)) % n] = c0 + (c1 - c0) * u
                if not loop and order[0][0] > 0:
                    corr[:order[0][0]] = corr[order[0][0]]
                under = np.maximum(-(low + corr[:, 1]) + clear, 0) * ~contact[s]
                corr[:, 1] += np.maximum(smooth(under, 1.5, loop), under)
            target[s], knee[s] = a + corr, kn
        # Hüfte: mittlere Höhenkorrektur mitnehmen, dann nur so weit senken, wie das längste Bein braucht
        lift = np.mean([np.mean(target[s][:, 1] - self.leg_points(s)[2][:, 1]) for s in SIDES])
        self.hips[:, 1] += lift + rise
        reach = self.rig.leg * 0.994
        for _ in range(4):
            over = np.zeros(n)
            for s in SIDES:
                th = self.leg_points(s)[0]
                d = target[s] - th
                flat2 = np.minimum(np.sum(d[:, [0, 2]] ** 2, 1), reach ** 2 * 0.98)
                over = np.maximum(over, np.maximum(-d[:, 1] - np.sqrt(reach ** 2 - flat2), 0))
            self.drop = float(over.max())
            if over.max() < 1e-4:
                break
            self.hips[:, 1] -= np.maximum(smooth(over, 3.0, loop), 0) * 1.15 + (over * 0.3)
        for s in SIDES:
            self._reach(s, target[s], knee[s])
        self.ankle = target

    def _reach(self, s, target, knee):
        r = self.rig
        th, kn, an = self.leg_points(s)
        l1, l2 = r.dist("DEF-thigh.L", "DEF-shin.L"), r.dist("DEF-shin.L", "DEF-foot.L")
        d = target - th
        dist = np.clip(np.linalg.norm(d, axis=1), abs(l1 - l2) + 0.02, l1 + l2 - 1e-4)[:, None]
        u = d / np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-6)
        # Knierichtung aus der Aufnahme, bei fast gestrecktem Bein aus der Blickrichtung des Fußes
        front = qrot(self.g["DEF-thigh." + s], qrot(qinv(r.grot[r.idx["DEF-thigh." + s]]), np.array([0, 0, 1.0])))
        v = kn - th
        bend = v - u * np.sum(v * u, 1, keepdims=True)
        pole = bend * 6.0 + front * 0.35
        pole = smooth(pole / np.linalg.norm(pole, axis=1, keepdims=True), 1.0, self.loop)
        pole -= u * np.sum(pole * u, 1, keepdims=True)
        pole /= np.linalg.norm(pole, axis=1, keepdims=True)
        a = (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist)
        k2 = th + u * a + pole * np.sqrt(np.maximum(l1 * l1 - a * a, 0))
        self.g["DEF-thigh." + s] = qmul(qbetween(kn - th, k2 - th), self.g["DEF-thigh." + s])
        self.g["DEF-shin." + s] = qmul(qbetween(an - kn, th + u * dist - k2), self.g["DEF-shin." + s])

    def toes(self, contact):
        """Zehen bleiben flach, solange der Ballen trägt und die Ferse steigt; in der Luft gestreckt mit dem Fuß."""
        r = self.rig
        for s in SIDES:
            i, j = r.idx["DEF-foot." + s], r.idx["DEF-toe." + s]
            stiff = qmul(self.g["DEF-foot." + s], qmul(qinv(r.grot[i]), r.grot[j]))
            fw = qrot(self.g["DEF-foot." + s], qrot(qinv(r.grot[i]), np.array([0, 0, 1.0])))
            yaw = np.arctan2(fw[:, 0], fw[:, 2])
            pitch = np.arcsin(np.clip(-fw[:, 1], -1, 1))                          # > 0: Ferse oben
            flat = qmul(qaxis([0, 1, 0], yaw), np.broadcast_to(r.grot[j], (self.n, 4)))
            w = smooth(contact[s].astype(float), 1.2, self.loop) * (pitch > 0) * 0.9
            self.g["DEF-toe." + s] = qslerp(stiff, flat, w)

    def twist(self, share=0.5):
        """Drehung der Hand um den Unterarm zur Hälfte in den Unterarm legen (kein Knick am Handgelenk)."""
        r = self.rig
        for s in SIDES:
            f, h = "DEF-forearm." + s, "DEF-hand." + s
            rest = qmul(qinv(r.grot[r.idx[f]]), r.grot[r.idx[h]])
            d = qmul(qmul(qinv(self.g[f]), self.g[h]), qinv(rest))
            ang = 2 * np.arctan2(d[:, 1], d[:, 3])
            ang = (ang + np.pi) % (2 * np.pi) - np.pi
            self.g[f] = qmul(self.g[f], qaxis([0, 1, 0], ang * share))

    def locals(self, fingers):
        """örtliche Drehungen je Knochen und Ort der Hüfte im Raum ihres Elternknochens"""
        r = self.rig
        hips = self.hips - self.travel
        out = {}
        for n in r.names:
            if n == "root":
                continue
            p = r.names[r.parents[r.idx[n]]]
            if n in self.g:
                pq = r.grot[r.idx["root"]] if p == "root" else self.g[p]
                q = qmul(qinv(np.broadcast_to(pq, (self.n, 4))), self.g[n])
            else:
                q = np.broadcast_to(np.asarray(fingers.get(n, r.lrot[r.idx[n]]), float), (self.n, 4)).copy()
            sg = np.cumprod(np.concatenate([[1.0], np.where(np.sum(q[1:] * q[:-1], 1) < 0, -1.0, 1.0)]))
            out[n] = q * sg[:, None]
        root = r.idx["root"]
        return out, qrot(qinv(r.grot[root]), hips - r.gpos[root])
