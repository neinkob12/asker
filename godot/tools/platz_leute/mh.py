"""Vorzeige-Platz, Leute (Auftrag 68, B): liest Grundnetz, Formen, Gewichte und Kleidung von MakeHuman (CC0) und passt sie an unser Skelett an.

`Human` ist ein Mensch aus Zahlen (Alter, Geschlecht, Gewicht, Gesicht …) in der Haltung von MakeHuman (Arme schräg unten), in Metern.
`Fit` bringt jeden Punkt dieses Menschen auf unser Skelett (`DEF-…`): Modelliert wird mit hängenden Armen, danach wird die Ruhelage (T-Haltung)
so zurückgerechnet, dass die Figur im Stehen und Gehen genau so aussieht wie modelliert (wie in people_body.py).
"""
import glob
import gzip
import json
import os

import numpy as np

SRC = os.environ.get("MH_DIR", "")            # Ordner mit den entpackten Paketen (`…_cc0`, `…_ccby`)
DATA = os.environ.get("MPFB_DATA", "")        # data-Ordner von MPFB (3dobjs, rigs, targets), CC0
DM = 0.1


def read_obj(path):
    """Punkte, Kachelkoordinaten und je Gruppe die Flächen als Listen (Punkt, UV)."""
    v, vt, faces, cur = [], [], {}, "all"
    for line in open(path, encoding="utf-8", errors="replace"):
        p = line.split()
        if not p:
            continue
        if p[0] == "v":
            v.append([float(x) for x in p[1:4]])
        elif p[0] == "vt":
            vt.append([float(x) for x in p[1:3]])
        elif p[0] == "g":
            cur = p[1] if len(p) > 1 else "all"
        elif p[0] == "f":
            f = []
            for c in p[1:]:
                a = c.split("/")
                f.append((int(a[0]) - 1, int(a[1]) - 1 if len(a) > 1 and a[1] else -1))
            faces.setdefault(cur, []).append(f)
    return np.array(v, float), np.array(vt, float).reshape(-1, 2), faces


class Base:
    """Das Grundnetz (nur einmal gelesen)."""
    _it = None

    @classmethod
    def get(cls):
        if cls._it is None:
            cls._it = cls()
        return cls._it

    def __init__(self):
        self.v, self.vt, self.groups = read_obj(DATA + "/3dobjs/base.obj")
        self.joint = {g[6:]: sorted({i for f in fs for i, _ in f}) for g, fs in self.groups.items() if g.startswith("joint-")}
        self.body = self.groups["body"]
        self._t = {}
        w = json.load(open(DATA + "/rigs/rigify/weights.human_toes.json"))["weights"]
        self.w = np.zeros((len(self.v), len(BONES)))
        for name, pairs in w.items():
            m = bone_map(name)
            if not m:
                continue
            for i, x in pairs:
                for b, share in m:
                    self.w[int(i), BI[b]] += float(x) * share
        s = self.w.sum(1)
        self.loose = s < 1e-6
        self.w[~self.loose] /= s[~self.loose, None]

    def target(self, name):
        if name not in self._t:
            idx, d = [], []
            with gzip.open(DATA + "/targets/" + name + ".target.gz", "rt") as f:
                for line in f:
                    p = line.split()
                    if len(p) == 4 and p[0] != "#":
                        idx.append(int(p[0]))
                        d.append([float(x) for x in p[1:]])
            self._t[name] = (np.array(idx, int), np.array(d, float).reshape(-1, 3))
        return self._t[name]


SIDES = ("L", "R")
BONES = (["DEF-hips", "DEF-spine.001", "DEF-spine.002", "DEF-spine.003", "DEF-neck", "DEF-head"]
         + [b + "." + s for b in ["DEF-shoulder", "DEF-upper_arm", "DEF-forearm", "DEF-hand", "DEF-thigh", "DEF-shin", "DEF-foot", "DEF-toe"]
            + ["DEF-%s.0%d" % (f, k) for f in ("thumb", "f_index", "f_middle", "f_ring", "f_pinky") for k in (1, 2, 3)] for s in SIDES])
BI = {b: i for i, b in enumerate(BONES)}


def bone_map(n):
    """Knochen von Rigify auf unsere: [(Knochen, Anteil)]."""
    if n.startswith("mhmask"):
        return []
    s = "L" if ".L" in n else ("R" if ".R" in n else "")
    stem = n.replace("DEF-", "")
    if stem.startswith(("elbow-helper",)):
        return [("DEF-upper_arm." + s, 0.5), ("DEF-forearm." + s, 0.5)]
    if stem.startswith("knee-helper"):
        return [("DEF-thigh." + s, 0.5), ("DEF-shin." + s, 0.5)]
    if stem.startswith("pelvis-helper"):
        return [("DEF-hips", 0.5), ("DEF-thigh." + s, 0.5)]
    if stem.startswith("shoulder-helper"):
        return [("DEF-shoulder." + s, 0.5), ("DEF-upper_arm." + s, 0.5)]
    for k in ("upper_arm", "forearm", "hand", "thigh", "shin", "foot"):
        if stem.startswith(k):
            return [("DEF-%s.%s" % (k, s), 1.0)]
    if stem.startswith("shoulder"):
        return [("DEF-shoulder." + s, 1.0)]
    if stem.startswith("toe"):
        return [("DEF-toe." + s, 1.0)]
    if stem.startswith("palm"):
        return [("DEF-hand." + s, 1.0)]
    if stem.startswith(("f_", "thumb")):
        return [("DEF-" + stem[:-2] + "." + s, 1.0)]
    if stem.startswith("breast"):
        return [("DEF-spine.003", 1.0)]
    if stem.startswith("pelvis") or stem == "spine":
        return [("DEF-hips", 1.0)]
    if stem in ("spine.001", "spine.002", "spine.003"):
        return [("DEF-" + stem, 1.0)]
    if stem in ("spine.004", "spine.005"):
        return [("DEF-neck", 1.0)]
    return [("DEF-head", 1.0)]


def three(x, names):
    """Wert 0..1 auf drei Stufen (klein, mittel, groß) verteilt."""
    x = min(max(x, 0.0), 1.0)
    if x < 0.5:
        return [(names[0], 1 - 2 * x), (names[1], 2 * x)]
    return [(names[1], 2 - 2 * x), (names[2], 2 * x - 1)]


class Human:
    """p: sex 'f'|'m', age 0.5 (25 Jahre) .. 1 (90), muscle, weight, height, prop 0..1, cup, firm, race {caucasian, african, asian},
    face {Zielname ohne Seite: Stärke}."""

    def __init__(self, p):
        b = Base.get()
        self.p = p
        v = b.v.copy()

        def add(name, w):
            if abs(w) > 1e-4:
                i, d = b.target(name)
                v[i] += d * w

        g = "female" if p["sex"] == "f" else "male"
        old = max(0.0, (p["age"] - 0.5) * 2)
        ages = [("young", 1 - old), ("old", old)]
        mus = three(p["muscle"], ["minmuscle", "averagemuscle", "maxmuscle"])
        wei = three(p["weight"], ["minweight", "averageweight", "maxweight"])
        for a, wa in ages:
            for r, wr in p["race"].items():
                add("macrodetails/%s-%s-%s" % (r, g, a), wa * wr)
            for m, wm in mus:
                for w, ww in wei:
                    k = wa * wm * ww
                    if k < 1e-4:
                        continue
                    add("macrodetails/universal-%s-%s-%s-%s" % (g, a, m, w), k)
                    stem = "%s-%s-%s-%s" % (g, a, m, w)
                    h = p.get("height", 0.5)
                    if h != 0.5:
                        add("macrodetails/height/%s-%s" % (stem, "maxheight" if h > 0.5 else "minheight"), k * abs(h - 0.5) * 2)
                    pr = p.get("prop", 0.6)
                    if pr != 0.5:
                        add("macrodetails/proportions/%s-%s" % (stem, "idealproportions" if pr > 0.5 else "uncommonproportions"), k * abs(pr - 0.5) * 2)
                    if g == "female":
                        for c, wc in three(p.get("cup", 0.5), ["mincup", "averagecup", "maxcup"]):
                            for f, wf in three(p.get("firm", 0.5), ["minfirmness", "averagefirmness", "maxfirmness"]):
                                n = "breast/%s-%s-%s" % (stem, c, f)
                                if wc * wf > 1e-4 and os.path.exists(DATA + "/targets/" + n + ".target.gz"):
                                    add(n, k * wc * wf)
        for name, w in p.get("face", {}).items():
            d, n = name.split("/")
            for q in ([d + "/" + n] if os.path.exists(DATA + "/targets/" + name + ".target.gz") else [d + "/l-" + n, d + "/r-" + n]):
                add(q, w)
        self.v = v * DM
        self.v_dm = v

    def joint(self, n):
        return self.v[Base.get().joint[n]].mean(0)


def rot_between(a, b):
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    c = np.cross(a, b)
    d = float(a @ b)
    if d > 1 - 1e-9:
        return np.eye(3)
    K = np.array([[0, -c[2], c[1]], [c[2], 0, -c[0]], [-c[1], c[0], 0]])
    return np.eye(3) + K + K @ K / (1 + d)


def axis_rot(ax, ang):
    ax = ax / np.linalg.norm(ax)
    K = np.array([[0, -ax[2], ax[1]], [ax[2], 0, -ax[0]], [-ax[1], ax[0], 0]])
    return np.eye(3) + np.sin(ang) * K + (1 - np.cos(ang)) * K @ K


def frame(d, up):
    d = d / np.linalg.norm(d)
    u = up - d * (up @ d)
    u /= np.linalg.norm(u)
    return np.stack([d, u, np.cross(d, u)], 1)


FINGERS = {"thumb": 1, "f_index": 2, "f_middle": 3, "f_ring": 4, "f_pinky": 5}


class Fit:
    """Abbildung MakeHuman -> unser Skelett. rest: {Knochen: Ort} (Ruhelage), hang: {Knochen: 4x4} (Ruhelage -> hängende Arme)."""

    # Unser Skelett trägt die Schultern hoch und hinten und den Kopf tief: Die sichtbare Schulter sitzt darum unter dem Gelenk, der Kopf darüber
    DROP = np.array([0.0, -0.036, 0.040])
    HEAD_UP = {"m": np.array([0.0, 0.030, 0.012]), "f": np.array([0.0, 0.034, 0.012])}

    def __init__(self, human, rest, hang):
        self.h = human
        self.hang = np.array([hang.get(b, np.eye(4)) for b in BONES])
        J = human.joint
        src, dst = {}, {}

        def hp(b):
            m = hang.get(b)
            p = np.array(rest[b])
            return p if m is None else m[:3, :3] @ p + m[:3, 3]

        for s in SIDES:
            k = "l" if s == "L" else "r"
            src.update({"shoulder." + s: J(k + "-clavicle"), "upper_arm." + s: J(k + "-shoulder"), "forearm." + s: J(k + "-elbow"), "hand." + s: J(k + "-hand"),
                        "thigh." + s: J(k + "-upper-leg"), "shin." + s: J(k + "-knee"), "foot." + s: J(k + "-ankle"), "toe." + s: J(k + "-foot-1")})
            for f, n in FINGERS.items():
                for q in (1, 2, 3, 4):
                    src["%s.0%d.%s" % (f, q, s)] = J("%s-finger-%d-%d" % (k, n, q))
        src.update({"hips": J("pelvis"), "neck": J("neck"), "head": J("head")})
        for b in BONES:
            dst[b[4:]] = hp(b)
        for s in SIDES:
            dst["upper_arm." + s] = dst["upper_arm." + s] + self.DROP
        up = self.HEAD_UP[human.p["sex"]]
        dst["head"] = dst["head"] + up
        dst["neck"] = dst["neck"] + up * 0.35
        # Maßstab: Beine und Rumpf bestimmen ihn, der Kopf bekommt denselben
        leg = lambda q: (np.linalg.norm(q["thigh.L"] - q["shin.L"]) + np.linalg.norm(q["shin.L"] - q["foot.L"]))
        arm = lambda q: (np.linalg.norm(q["upper_arm.L"] - q["forearm.L"]) + np.linalg.norm(q["forearm.L"] - q["hand.L"]))
        trunk = lambda q: np.linalg.norm(q["neck"] - (q["thigh.L"] + q["thigh.R"]) / 2)
        self.scale = (leg(dst) + arm(dst) + trunk(dst)) / (leg(src) + arm(src) + trunk(src))
        self.info = {"leg": leg(dst) / leg(src), "arm": arm(dst) / arm(src), "trunk": trunk(dst) / trunk(src)}
        g = self.scale
        A = {}

        def seg(b, c, R=None, ws=None):
            d0, d1 = src[c] - src[b], dst[c] - dst[b]
            if R is None:
                R = rot_between(d0, d1)
            u = d0 / np.linalg.norm(d0)
            along = np.linalg.norm(d1) / np.linalg.norm(d0)
            w = ws if ws is not None else g
            M = R @ (w * np.eye(3) + (along - w) * np.outer(u, u))
            A[b] = (M, dst[b] - M @ src[b])

        # Rumpf: senkrecht stückweise gestreckt, waagerecht im Maßstab
        mid = lambda q: (q["thigh.L"] + q["thigh.R"]) / 2
        sm, dm, sn, dn = mid(src), mid(dst), src["neck"], dst["neck"]
        ky = (dn[1] - dm[1]) / (sn[1] - sm[1])
        shear = ((dn[2] - dm[2]) - g * (sn[2] - sm[2])) / (sn[1] - sm[1])
        M = np.array([[g, 0, 0], [0, ky, 0], [0, shear, g]])
        t = np.array([0, dm[1], dm[2]]) - M @ np.array([0, sm[1], sm[2]])
        for b in ("hips", "spine.001", "spine.002", "spine.003"):
            A[b] = (M, t)
        # Hals und Kopf
        Mh = (1.0 + (g - 1.0) * 0.72) * np.eye(3)
        head_t = dst["head"] - Mh @ src["head"]
        seg("neck", "head")
        A["head"] = (Mh, head_t)
        self.head_t = head_t
        self.tw = {}
        for s in SIDES:
            A["shoulder." + s] = (M, t)
            # der Oberarm hängt an der Schulter des Skeletts, die Schulter an der des Rumpfes: Versatz wandert ins Schlüsselbein
            off = dst["upper_arm." + s] - (M @ src["upper_arm." + s] + t)
            A["shoulder." + s] = (M, t + off)
            seg("upper_arm." + s, "forearm." + s)
            seg("forearm." + s, "hand." + s)
            fs = frame(src["f_middle.01." + s] - src["hand." + s], src["f_index.01." + s] - src["f_pinky.01." + s])
            fd = frame(dst["f_middle.01." + s] - dst["hand." + s], dst["f_index.01." + s] - dst["f_pinky.01." + s])
            Rh = fd @ fs.T
            A["hand." + s] = (g * Rh, dst["hand." + s] - g * Rh @ src["hand." + s])
            # Drehung zwischen Unterarm und Hand: läuft über den Unterarm verteilt
            Rf = rot_between(src["hand." + s] - src["forearm." + s], dst["hand." + s] - dst["forearm." + s])
            ax = (dst["hand." + s] - dst["forearm." + s])
            ax = ax / np.linalg.norm(ax)
            D = Rh @ Rf.T
            q = np.array([D[2, 1] - D[1, 2], D[0, 2] - D[2, 0], D[1, 0] - D[0, 1]])
            c = np.clip((np.trace(D) - 1) / 2, -1, 1)
            ang = np.arccos(c)
            q = q / max(np.linalg.norm(q), 1e-9) * ang
            self.tw[s] = (float(q @ ax), src["forearm." + s], src["hand." + s], dst["forearm." + s], ax)
            self.info["twist" + s] = np.degrees(self.tw[s][0])
            for f in FINGERS:
                for k in (1, 2, 3):
                    b = "%s.0%d.%s" % (f, k, s)
                    if k < 3:
                        c = "%s.0%d.%s" % (f, k + 1, s)
                        d0 = src[c] - src[b]
                        d1 = dst[c] - dst[b]
                        side0 = fs[:, 2]
                        side1 = fd[:, 2]
                        R = frame(d1, side1) @ frame(d0, side0).T
                        u = d0 / np.linalg.norm(d0)
                        al = np.linalg.norm(d1) / np.linalg.norm(d0)
                        Mf = R @ (g * np.eye(3) + (al - g) * np.outer(u, u))
                        A[b] = (Mf, dst[b] - Mf @ src[b])
                    else:
                        A[b] = (A["%s.02.%s" % (f, s)][0], None)
                        Mf = g * R
                        A[b] = (Mf, dst[b] - Mf @ src[b])
            seg("thigh." + s, "shin." + s)
            seg("shin." + s, "foot." + s)
            # Füße: Sohle bleibt waagerecht und steht auf 0
            sole = human.v[Base.get().w[:, BI["DEF-foot." + s]] > 0.3][:, 1].min()
            al = (dst["foot." + s][1]) / (src["foot." + s][1] - sole)
            Mf = np.diag([g, al, g])
            A["foot." + s] = (Mf, dst["foot." + s] - Mf @ src["foot." + s])
            A["toe." + s] = A["foot." + s]
        self.A = np.array([np.block([[A[b[4:]][0], A[b[4:]][1][:, None]], [np.zeros((1, 3)), 1]]) for b in BONES])
        self.src, self.dst = src, dst

    def to_hang(self, v, w):
        """Punkte in Metern (MakeHuman) mit Gewichten (n, Knochen) in die hängende Haltung auf unserem Skelett."""
        M = np.einsum("nb,bij->nij", w, self.A)
        out = np.einsum("nij,nj->ni", M[:, :3, :3], v) + M[:, :3, 3]
        # Verdrehung des Unterarms
        for s in SIDES:
            ang, e, h, e1, ax = self.tw[s]
            d = h - e
            t = np.clip(((v - e) @ d) / (d @ d), 0, 1)
            a = ang * t * w[:, BI["DEF-forearm." + s]]
            r = out - e1
            c, sn = np.cos(a)[:, None], np.sin(a)[:, None]
            rot = r * c + np.cross(np.broadcast_to(ax, r.shape), r) * sn + ax * (r @ ax)[:, None] * (1 - c)
            k = (np.abs(a) > 1e-6)
            out[k] = (rot + e1)[k]
        return out

    def rest_mats(self, w):
        return np.einsum("nb,bij->nij", w, self.hang)

    def to_rest(self, vh, w, vecs=()):
        """Aus der hängenden Haltung in die Ruhelage; `vecs`: Richtungen (Normalen, Tangenten), die mitdrehen."""
        M = self.rest_mats(w)
        Ri = np.linalg.inv(M[:, :3, :3])
        out = [np.einsum("nij,nj->ni", Ri, vh - M[:, :3, 3])]
        for d in vecs:
            q = np.einsum("nij,nj->ni", Ri, d)
            out.append(q / np.maximum(np.linalg.norm(q, axis=1, keepdims=True), 1e-9))
        return out


class Cloth:
    """Kleidungsstück, Haare, Wimpern … (.mhclo): hängt an drei Punkten des Grundnetzes."""

    def __init__(self, path):
        self.dir = os.path.dirname(path)
        self.name = os.path.basename(self.dir)
        self.meta, rows, dele, mode = {}, [], set(), ""
        for line in open(path, encoding="utf-8", errors="replace"):
            p = line.split()
            if not p:
                continue
            if p[0] == "#":
                if len(p) > 2 and p[1] in ("author", "license"):
                    self.meta[p[1]] = " ".join(p[2:])
                continue
            if p[0] == "verts":
                mode = "v"
                continue
            if p[0] == "delete_verts":
                mode = "d"
                continue
            if mode == "v" and (p[0].lstrip("-").isdigit()):
                if len(p) == 1:
                    rows.append([int(p[0])] * 3 + [1, 0, 0, 0, 0, 0])
                else:
                    rows.append([int(x) for x in p[:3]] + [float(x) for x in p[3:9]] if len(p) >= 9 else [int(x) for x in p[:3]] + [float(x) for x in p[3:6]] + [0, 0, 0])
                continue
            if mode == "d" and (p[0].isdigit()):
                i = 0
                while i < len(p):
                    if i + 2 < len(p) and p[i + 1] == "-":
                        dele.update(range(int(p[i]), int(p[i + 2]) + 1))
                        i += 3
                    else:
                        dele.add(int(p[i]))
                        i += 1
                continue
            # andere Angaben dürfen auch mitten zwischen den Punkten stehen
            self.meta[p[0]] = p[1:]
        self.rows = np.array(rows, float)
        self.delete = dele
        obj = self.meta["obj_file"][0]
        self.v0, self.vt, gr = read_obj(os.path.join(self.dir, obj))
        self.faces = [f for fs in gr.values() for f in fs]

    def fit(self, human):
        """Punkte in Metern (MakeHuman-Haltung) und Gewichte."""
        r = self.rows
        i = r[:, :3].astype(int)
        v = human.v_dm
        out = sum(v[i[:, k]] * r[:, 3 + k, None] for k in range(3))
        d = r[:, 6:9].copy()
        for k, ax in ((0, "x"), (1, "y"), (2, "z")):
            m = self.meta.get(ax + "_scale")
            if m:
                a, b, l = int(m[0]), int(m[1]), float(m[2])
                d[:, k] *= abs(v[a][k] - v[b][k]) / l
        w = Base.get().w
        ww = sum(w[i[:, k]] * np.clip(r[:, 3 + k, None], 0, None) for k in range(3))
        s = ww.sum(1)
        bad = s < 1e-6
        if bad.any():
            good = np.where(~Base.get().loose)[0]
            from scipy.spatial import cKDTree
            _, q = cKDTree(v[good]).query(out[bad])
            ww[bad] = w[good[q]]
            s = ww.sum(1)
        return (out + d) * DM, ww / s[:, None]


def find(name):
    c = glob.glob(SRC + "/*/*/" + name + "/*.mhclo")
    if not c:
        raise FileNotFoundError(name)
    return sorted(c)[0]
