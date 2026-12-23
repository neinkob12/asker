"""Arbeitskleidung der Mitarbeiter in den Läden (Auftrag 64): Oberteile, Kittel, Schürzen, Beiwerk und Kopfbedeckungen.

Weicher Stoff entsteht wie die übrige Kleidung aus `Shell` (people_body.py) und läuft durch die Verfeinerung mit Falten. Hartes
(Knöpfe, Namensschild, Stifte, Schere, Schnallen) sind Quader und Scheiben mit flachen Normalen (`Hard`): Sie kommen erst nach der
Verfeinerung dazu, sonst würden sie rund gewölbt oder weggedünnt.

Alles hängt in build_people.py hinten an, die Teile der Passanten bleiben Byte für Byte gleich."""
import math

import numpy as np
from mathutils import Matrix, Vector

import people_body as body
from people_body import (Shell, body_pt, body_point, bump, coat_grow, cuff, hem_band, key, loose, mix, neckband, shirt_collar, smooth, stations_to,
                         w_skirt, w_trunk, ys_to)

TOPS = ("polo", "rolled", "chef")
UNDERS = ("rolled",)
LAYERS = ("kittel", "blazer", "bib", "half", "work")
EXTRAS = ("tie", "tape", "towel", "holster")
HATS = ("toque", "chefcap", "bandana")

# Falten: wie die Einträge in people_refine.CLOTH (Rumpf, Ärmel, Bein)
CLOTH = {"polo": (0.8, 0.8, 0), "rolled": (1.0, 0.9, 0), "chef": (0.6, 0.7, 0), "kittel": (0.55, 1.0, 0), "blazer": (0.45, 0.8, 0), "bib": (0.45, 0, 0), "half": (0.3, 0, 0), "work": (0.25, 0, 0)}
SMOOTH_FRONT = ("polo", "rolled", "kittel", "blazer")      # Knopfleiste und Revers liegen glatt

SPINE = {"DEF-spine.003": 1.0}


class Hard:
    """Kleine harte Teile am Rumpf: jede Fläche mit eigenen Punkten und flacher Normale."""

    def __init__(self, slots, bones):
        self.slots, self.bones = slots, bones
        self.pos, self.nrm, self.slot, self.shade, self.w, self.tri = [], [], [], [], [], []
        self.fine = []                 # nur in der nahen Stufe
        self.tag = None                # Ort und Richtung des Namensschilds (Schrift kommt im Spiel dazu)

    def face(self, pts, slot, w, shade=1.0, fine=True, out=None):
        pts = [Vector(p) for p in pts]
        n = (pts[1] - pts[0]).cross(pts[2] - pts[0]).normalized()
        if out is not None and n.dot(out) < 0:
            pts.reverse()
            n = -n
        k = len(self.pos)
        row = np.zeros(len(self.bones))
        for b, v in w.items():
            row[self.bones[b]] = v
        for p in pts:
            self.pos.append(tuple(p))
            self.nrm.append(tuple(n))
            self.slot.append(self.slots[slot])
            self.shade.append(shade)
            self.w.append(row)
        for i in range(1, len(pts) - 1):
            self.tri.append((k, k + i, k + i + 1))
            self.fine.append(fine)

    def box(self, c, size, rot, slot, w, shade=1.0, fine=True):
        c = Vector(c)
        ax = [rot @ Vector(v) for v in ((1, 0, 0), (0, 1, 0), (0, 0, 1))]
        h = [s / 2 for s in size]
        for a in range(3):
            b, d = (a + 1) % 3, (a + 2) % 3
            for s in (1, -1):
                m = c + ax[a] * h[a] * s
                self.face([m + ax[b] * h[b] * p + ax[d] * h[d] * q for p, q in ((1, 1), (-1, 1), (-1, -1), (1, -1))], slot, w, shade, fine, ax[a] * s)

    def disc(self, c, r, t, rot, slot, w, n=8, shade=1.0, fine=True, ry=None):
        """Knopf: Scheibe mit Rand, Achse = örtliches z."""
        c, ry = Vector(c), ry or r
        ring = [rot @ Vector((r * math.cos(2 * math.pi * i / n), ry * math.sin(2 * math.pi * i / n), 0)) for i in range(n)]
        z = rot @ Vector((0, 0, t))
        self.face([c + p + z for p in ring], slot, w, shade, fine, z)
        for i in range(n):
            a, b = ring[i], ring[(i + 1) % n]
            self.face([c + a * 1.06, c + b * 1.06, c + b + z, c + a + z], slot, w, shade * 0.82, fine, a + b)

    def loop(self, c, r, t, rot, slot, w, n=8, shade=1.0):
        """Ring aus Stäben (Scherengriff), Achse = örtliches z."""
        pts = [Vector(c) + rot @ Vector((r * math.cos(2 * math.pi * i / n), r * 1.25 * math.sin(2 * math.pi * i / n), 0)) for i in range(n)]
        for i in range(n):
            self.rod(pts[i], pts[(i + 1) % n], t, slot, w, shade)

    def rod(self, a, b, r, slot, w, shade=1.0, n=4, fine=True):
        a, b = Vector(a), Vector(b)
        d = (b - a).normalized()
        u = d.cross(Vector((0.3, 0.1, 1.0))).normalized()
        v = d.cross(u)
        ring = [u * math.cos(2 * math.pi * (i + 0.5) / n) * r + v * math.sin(2 * math.pi * (i + 0.5) / n) * r for i in range(n)]
        for i in range(n):
            p, q = ring[i], ring[(i + 1) % n]
            self.face([a + p, a + q, b + q, b + p], slot, w, shade, fine, p + q)
        self.face([a + p for p in ring], slot, w, shade, fine, -d)
        self.face([b + p for p in ring], slot, w, shade, fine, d)

    def mesh(self, level):
        """Als dichtes Teil (wie people_refine.finish) für die nahe (0) oder mittlere (1) Stufe."""
        tri = np.array([t for t, f in zip(self.tri, self.fine) if level == 0 or not f], int).reshape(-1, 3)
        used, inv = np.unique(tri.ravel(), return_inverse=True)
        n = len(used)
        return dict(pos=np.array(self.pos).reshape(-1, 3)[used], nrm=np.array(self.nrm).reshape(-1, 3)[used], slot=np.array(self.slot, int)[used], shade=np.array(self.shade)[used],
                    au=np.zeros(n), av=np.ones(n), det=np.zeros(n), w=np.array(self.w).reshape(n if not self.w else -1, len(self.bones))[used], idx=inv.reshape(-1, 3))


def joined(d, hard, level):
    """Hängt die harten Teile an ein fertiges Teil an."""
    if hard is None or not hard.tri:
        return d
    h = hard.mesh(level)
    if not len(h["idx"]):
        return d
    out = dict(d)
    out["idx"] = np.concatenate([np.asarray(d["idx"]).reshape(-1, 3), h["idx"] + len(d["pos"])])
    for k in ("pos", "nrm", "slot", "shade", "au", "av", "det", "w"):
        out[k] = np.concatenate([d[k], h[k]])
    return out


# --- Lage auf dem Stoff ----------------------------------------------------------------------------------------------------------


def frame(B, y, a, off, drape):
    """Punkt auf dem Stoff und Drehung: örtliches z zeigt vom Körper weg, y nach oben."""
    p = body_pt(B, y, a, off, drape)
    du = body_pt(B, y, a + 5, off, drape) - body_pt(B, y, a - 5, off, drape)
    dv = body_pt(B, y + 0.02, a, off, drape) - body_pt(B, y - 0.02, a, off, drape)
    x = du.normalized() if du.x > 0 or abs(a) > 90 else -du.normalized()
    z = x.cross(dv).normalized()
    if z.dot(Vector((p.x, 0, p.z + 0.03))) < 0:
        z = -z
    yv = z.cross(x).normalized()
    return p, Matrix((x, yv, z)).transposed()


def name_tag(P, B, y, a, off, drape):
    """Namensschild links auf der Brust: weiße Platte mit farbigem Streifen; die Schrift setzt `ClerkLook` im Spiel davor."""
    p, r = frame(B, y, a, off, drape)
    n = r @ Vector((0, 0, 1))
    c = p + n * 0.006
    P.hard.box(c, (0.070, 0.030, 0.005), r, "tag", SPINE, fine=False)
    P.hard.box(c + r @ Vector((0, 0.0112, 0.0010)), (0.070, 0.0076, 0.005), r, "tag2", SPINE)
    q = c + r @ Vector((0, -0.0038, 0.0030))
    P.hard.tag = [round(v, 5) for v in (*q, *n)]


def button(P, B, y, a, off, drape, slot, r=0.0055, lift=0.001, wf=w_trunk):
    p, m = frame(B, y, a, off, drape)
    P.hard.disc(p + m @ Vector((0, 0, lift)), r, 0.0028, m, slot, wf(y) if wf is w_trunk else wf(p))


def pens(P, B, y, a, off, drape, slots):
    """Stifte in der Brusttasche: Klammer und Kappe schauen heraus."""
    p, m = frame(B, y, a, off, drape)
    for i, s in enumerate(slots):
        q = p + m @ Vector((-0.014 + 0.017 * i, 0.004 * i, 0.003))
        up = m @ Vector((0.05 * (i - 0.5), 1, 0))
        P.hard.rod(q - up * 0.012, q + up * 0.026, 0.0042, s, SPINE, n=6)
        P.hard.box(q + up * 0.010 + m @ Vector((0, 0, 0.0055)), (0.0032, 0.030, 0.0016), m, "metal", SPINE)


def ribbon(P, rows, wf, slot, thick=0.010, shade=1.0, ref=None):
    """Tuch aus Punktreihen (außen) mit umgeschlagener Kante nach innen."""
    ref = ref or Vector((0, 1.2, -0.02))
    vs = [[P.vert(p, wf(p) if callable(wf) else wf, slot, shade) for p in row] for row in rows]
    for i in range(len(vs) - 1):
        for k in range(len(vs[0]) - 1):
            mid = (rows[i][k] + rows[i + 1][k + 1]) / 2
            P.quad(vs[i][k], vs[i][k + 1], vs[i + 1][k + 1], vs[i + 1][k], Vector((ref.x if abs(mid.x) > 0.04 else mid.x, min(ref.y, mid.y - 0.05) if mid.y > 1.47 else mid.y, ref.z)), ("tuch", id(rows)))
    loop = [(0, k) for k in range(len(vs[0]))] + [(i, len(vs[0]) - 1) for i in range(1, len(vs))]
    loop += [(len(vs) - 1, k) for k in range(len(vs[0]) - 2, -1, -1)] + [(i, 0) for i in range(len(vs) - 2, 0, -1)]
    inner = []
    c = sum((p for row in rows for p in row), Vector()) / (len(rows) * len(rows[0]))
    for i, k in loop:
        p = rows[i][k]
        d = Vector((p.x, 0, p.z + 0.02))
        d = d.normalized() if p.y < 1.47 else (d.normalized() * 0.5 + Vector((0, 1, 0))).normalized()
        inner.append(P.copy(vs[i][k], p - d * thick, shade * 0.7, slot))
    m = len(loop)
    for j in range(m):
        a, b = loop[j], loop[(j + 1) % m]
        P.quad(vs[a[0]][a[1]], vs[b[0]][b[1]], inner[(j + 1) % m], inner[j], c)
    return vs


# --- Oberteile -------------------------------------------------------------------------------------------------------------------


def placket(S, off, y0, y1, slot, width=4.0, shade=0.93):
    ys = [y for y in (1.50, 1.44, 1.37, 1.30, 1.21, 1.12, 1.03) if y > y1 + 0.015] + [y1]
    S.strip([-width, width], [y for y in ys if y <= y0], off + 0.004, slot, shade=shade, thick=0.005)


def build_top(P, kind, B, far, under=False):
    spec = {
        "polo": dict(off=0.0115, sl=0.014, drape=0.90, hem=0.915, end=0.205, neck=1.10, drop=0.010),
        "rolled": dict(off=0.012, sl=0.015, drape=0.88, hem=0.922, end=0.335, neck=1.08, drop=0.010),
        "chef": dict(off=0.017, sl=0.017, drape=0.82, hem=0.885, end=0.350, neck=1.05, drop=0.0),
    }[kind]
    off, dr = spec["off"], spec["drape"]
    S = Shell(P, B, "top", off, dr, far, spec["sl"], over=True)
    if under:
        S.strip([-56, -27, 0, 27, 56], ([1.46, 1.41, 1.36] + ys_to(spec["hem"], far)) if not far else [1.46, 1.36, 1.1, spec["hem"]], off, "top", sides=False)
        S2 = Shell(P, B, "top", off, 0.0, far)
        _, _, k0, _ = S2.shoulders(arms=False, neck=spec["neck"], neck_drop=spec["drop"])
        if not far:
            neckband(S2, k0, "top2", 0.036, lean=0.004)
        return
    k4, arms, k0, _ = S.shoulders(neck=spec["neck"], neck_drop=spec["drop"])
    order = S.names(S.C.torso())
    hem = spec["hem"]
    last = S.trunk(k4, ys_to(hem, far), grow=lambda y: 0.006 * bump(0.99, 0.035, y) - 0.001 * (1 - smooth(0.93, 0.97, y)))
    S.lip(last, order, Vector((0, hem, -0.02)), k=0.25)
    end = spec["end"]
    for s in "LR":
        if kind == "polo":
            S.arm(s, arms[s], [0.12, end] if not far else [end], lambda q: 0.014 + 0.008 * smooth(0.08, 0.18, q))
            cuff(S, s, end - 0.026, end + 0.002, 0.0245, "top2")
        else:
            S.arm(s, arms[s], stations_to(end - (0.02 if not far else 0.0), far), loose(spec["sl"], spec["sl"] + 0.004))
            # umgeschlagen: zwei Lagen übereinander
            cuff(S, s, end - 0.060, end - 0.004, 0.0245 if kind == "rolled" else 0.026, "top" if kind == "rolled" else "top2", shade=0.97)
            cuff(S, s, end - 0.034, end + 0.004, 0.0275 if kind == "rolled" else 0.029, "top" if kind == "rolled" else "top2", shade=0.93)
    if kind == "polo":
        if far:
            neckband(S, k0, "top2", 0.026)
            return
        shirt_collar(S, k0, "top2")
        placket(S, off, 1.50, 1.345, "top2", 2.7)
        for y in (1.455, 1.405, 1.355):
            button(P, B, y, 0, off + 0.0045, dr, "tag")
        name_tag(P, B, 1.345, 42, off + 0.004, dr)
    elif kind == "rolled":
        if far:
            neckband(S, k0, "top2", 0.03)
            return
        shirt_collar(S, k0, "top2")
        placket(S, off, 1.44, hem + 0.012, "top2")
        S.strip([24, 48], [1.345, 1.28], off + 0.005, "top", shade=0.90, thick=0.006)
        for y in (1.41, 1.325, 1.24, 1.155, 1.07, 0.985):
            button(P, B, y, 0, off + 0.0045, dr, "tag", 0.005)
    else:
        neckband(S, k0, "top2", 0.030, lean=0.004)
        # Zweireiher: die obere Lage läuft vom Kragen schräg zur Seite und dann gerade herunter
        edge = [(1.495, 14), (1.45, 24), (1.40, 27), (1.30, 27), (1.20, 27), (1.10, 27), (1.00, 26), (hem + 0.004, 25)]
        if far:
            return

        def panel(q, a, y):
            w = float(np.interp(-y, [-e[0] for e in edge], [e[1] for e in edge]))
            return body_point(B, min(y, 1.49), abs(a) * w, off + 0.005, dr) if a else q
        S.strip([-1.0, -0.5, 0, 0.5, 1.0], [e[0] for e in edge], off + 0.005, "top", shade=0.985, thick=0.007, fn=panel)
        for sg in (1, -1):
            for i, y in enumerate((1.375, 1.285, 1.195, 1.105, 1.015)):
                button(P, B, y, sg * (20 if i else 19), off + 0.0055, dr, "tag2", 0.0068)
        S.strip([-46, -33], [1.345, 1.27], off + 0.005, "top", shade=0.90, thick=0.006)


# --- Offene Kittel und Blazer ------------------------------------------------------------------------------------------------------


def open_coat(P, kind, B, far):
    long = kind == "kittel"
    off, dr, gap, hem = (0.033, 0.80, 15, 0.585) if long else (0.029, 0.62, 12, 0.865)
    S = Shell(P, B, "layer", off, dr, far, 0.029 if long else 0.026)
    S.wide = True
    k4, arms, k0, _ = S.shoulders(neck=1.20, neck_drop=0.014, gap=gap)
    order = ["EL"] + S.names(S.C.skirt() if long else S.C.torso())[1:] + ["ER"]
    if long:
        ys = [1.32, 1.265, 1.21, 1.15, 1.09, 1.03, 0.97, 0.90, 0.80, 0.70, hem] if not far else [1.28, 1.10, 0.95, hem]
        last = S.trunk(k4, ys, gap=gap, split=0.96, wf=lambda p: w_skirt(p) if p.y < 0.99 else S.trunk_w(p, "F0", "L"), grow=coat_grow)
        wf = lambda p: w_skirt(p) if p.y < 0.99 else w_trunk(p.y)
        gr = coat_grow
    else:
        gr = lambda y: 0.004 + 0.010 * (1 - smooth(0.86, 0.98, y))
        last = S.trunk(k4, ys_to(hem, far), gap=gap, grow=gr)
        wf = body.w_lower
    order = [n for n in order if n in last]
    S.lip(last, order, Vector((0, hem, -0.02)), k=0.30, closed=False)
    for s in "LR":
        S.arm(s, arms[s], stations_to(0.512, far), loose(0.029, 0.026) if long else loose(0.026, 0.021))
        cuff(S, s, 0.482, 0.516, 0.0285 if long else 0.024, "layer", shade=0.95)
    if far:
        neckband(S, k0, "layer2", 0.030, gap=gap, lean=0.010)
        return
    neckband(S, k0, "layer2", 0.026, gap=gap, lean=0.012)
    front = lambda q, a, y: q + Vector((0, 0, gr(y)))
    ys = [1.495, 1.45, 1.40, 1.33, 1.24, 1.15, 1.06, 0.98, 0.90] + ([0.80, 0.70, hem] if long else [hem])
    for sg in (1, -1):
        S.strip([sg * (gap - 1.0), sg * (gap + 3.0)], ys, off + 0.003, "layer", shade=0.95, thick=0.024, drape=dr, fn=front, wf=wf)
        lapel(S, sg, gap, 1.235 if long else 1.13, dr)
    cloth = lambda q, a, y: q + Vector((math.copysign(1, a) * math.sin(math.radians(abs(a))) * gr(y) * 0.8 * 0, 0, gr(y)))
    if long:
        for sg in (1, -1):
            S.strip([sg * 34, sg * 48, sg * 62], [0.965, 0.90, 0.815], off + 0.007, "layer", shade=0.94, thick=0.010, wf=w_skirt, fn=cloth)
            S.strip([sg * 33.5, sg * 48, sg * 62.5], [0.968, 0.948], off + 0.011, "layer", shade=0.88, thick=0.010, wf=w_skirt, fn=cloth)
        S.strip([27, 38, 50], [1.335, 1.245], off + 0.006, "layer", shade=0.94, thick=0.008)
        S.strip([26.5, 38, 50.5], [1.338, 1.322], off + 0.009, "layer", shade=0.88, thick=0.008)
        pens(P, B, 1.340, 41, off + 0.005, dr, ("tag2", "acc2"))
        name_tag(P, B, 1.372, 38, off + 0.004, dr)
        for y in (1.17, 1.06, 0.99):
            button(P, B, y, -(gap + 1.5), off + 0.0045 + gr(y), dr, "tag", 0.0062)
    else:
        for sg in (1, -1):
            S.strip([sg * 38, sg * 52, sg * 66], [0.975, 0.945], off + 0.007, "layer", shade=0.88, thick=0.010, wf=body.w_lower, fn=cloth)
        S.strip([31, 48], [1.318, 1.302], off + 0.005, "layer2", shade=0.92, thick=0.008)
        button(P, B, 1.085, -(gap + 1.0), off + 0.005 + gr(1.085), dr, "layer2", 0.0068)
        name_tag(P, B, 1.347, 40, off + 0.004, dr)


def lapel(S, sg, gap, low, dr):
    """Revers eines offenen Kittels: aufliegender Lappen mit Kerbe, an der Kante der Öffnung entlang."""
    P, B, off = S.P, S.B, S.off
    e = 0.0085
    line = [(1.500, gap + 2, gap + 22), (1.462, gap - 1, gap + 30), (1.430, gap - 1, gap + 31), (1.428, gap - 1, gap + 22), (1.405, gap - 1, gap + 27), (1.34, gap - 1, gap + 19), ((1.34 + low) / 2, gap - 1, gap + 10), (low, gap - 1, gap + 1)]
    rows = [[body_pt(B, min(y, 1.49), sg * (a + (b - a) * t), off + e + 0.004 * math.sin(math.pi * t), dr) + Vector((0, max(y - 1.49, 0), 0)) for t in (0, 0.5, 1.0)] for y, a, b in line]
    ribbon(P, rows, lambda p: w_trunk(p.y), "layer2", thick=0.010, shade=0.90, ref=Vector((0, 1.40, -0.05)))


# --- Schürzen ----------------------------------------------------------------------------------------------------------------------


def panel(S, spans, off, slot, grow, thick=0.006, cols=7, shade=1.0, wf=None):
    """Tuch vor dem Körper: `spans` = (Höhe, halber Winkel). Die Seiten dürfen schräg laufen."""
    n = cols if not S.far else 5
    ts = [-1 + 2 * i / (n - 1) for i in range(n)]
    ang = {round(y, 4): a for y, a in spans}
    if S.far:
        spans = [spans[0], spans[len(spans) // 2], spans[-1]]

    def fn(q, t, y):
        a = abs(t) * ang[round(y, 4)]
        p = body_point(S.B, min(y, 1.47), a, off, S.drape)
        g = grow(y)
        return p + Vector((math.sin(math.radians(a)) * g * 0.7, 0, max(math.cos(math.radians(a)), 0.15) * g))
    return S.strip(ts, [y for y, _ in spans], off, slot, fn=fn, thick=thick, shade=shade, wf=wf)


def belt(S, y, h, off, slot, grow=0.0):
    a_all = [0, 27, 56, 80, 103, 126, 153, 180, -153, -126, -103, -80, -56, -27]
    S.strip(a_all, [y + h / 2, y - h / 2], off + grow, slot, closed=True, shade=0.95)


def bow(S, y, off, slot, front=False):
    """Knoten mit zwei Schlaufen und Enden, im Rücken oder vorn."""
    P, B = S.P, S.B
    a0 = 0 if front else 180
    c = body_pt(B, y, a0, off, S.drape)
    z = 1 if front else -1
    w = lambda p: w_trunk(max(p.y, 0.99))
    for sg in (1, -1):
        P.cord([c + Vector((0, 0, z * 0.010)), c + Vector((sg * 0.030, 0.012, z * 0.016)), c + Vector((sg * 0.056, 0.004, z * 0.010)), c + Vector((sg * 0.034, -0.010, z * 0.012)), c + Vector((0, 0, z * 0.008))],
               0.008, lambda p: w_trunk(1.03), slot, flat=0.35)
        P.cord([c + Vector((0, 0, z * 0.010)), c + Vector((sg * 0.018, -0.05, z * 0.014)), c + Vector((sg * 0.030, -0.13, z * 0.012))], 0.008, lambda p: w_trunk(1.03), slot, flat=0.35)
    P.box(c + Vector((0, 0, z * 0.012)), (0.020, 0.020, 0.014), w_trunk(1.03), slot, shade=0.9)


def apron_grow(y):
    return 0.012 * (1 - smooth(0.6, 1.0, y)) + (coat_grow(y) + 0.010 if y < 1.0 else 0.0)


def build_apron(P, kind, B, far):
    S = Shell(P, B, "layer", 0.028, 0.78, far)
    off = 0.030 if kind != "half" else 0.026
    if kind == "half":
        panel(S, [(1.045, 84), (0.99, 88), (0.93, 90), (0.86, 88), (0.77, 86), (0.67, 84), (0.57, 82), (0.505, 82)], off, "layer", apron_grow, wf=w_skirt, cols=9)
        if far:
            return
        belt(S, 1.040, 0.034, off + 0.005, "layer2")
        bow(S, 1.036, off + 0.007, "layer2", front=True)
        panel(S, [(0.93, 32), (0.915, 32), (0.83, 31), (0.79, 30)], off + 0.008, "layer", apron_grow, thick=0.008, cols=5, shade=0.95, wf=w_skirt)
        return
    work = kind == "work"
    top = 34 if work else 27
    bib = [(1.375, top), (1.33, top + 1), (1.26, top + 5), (1.18, top + 15), (1.10, 60 if not work else 66), (1.045, 78)]
    skirt = [(1.045, 78), (0.97, 84), (0.88, 84), (0.78, 82), (0.68, 80), (0.60 if not work else 0.655, 78)]
    panel(S, bib, off, "layer", apron_grow)
    panel(S, skirt, off, "layer", apron_grow, wf=w_skirt, cols=9)
    if far:
        return
    # Saum oben am Latz
    panel(S, [(1.379, top + 0.6), (1.350, top + 0.9)], off + 0.003, "layer" if not work else "layer2", apron_grow, cols=5, shade=0.9)
    belt(S, 1.052, 0.026, off + 0.005, "layer2")
    bow(S, 1.05, off + 0.007, "layer2")
    a = top - 4
    for sg in (1, -1):
        if work:
            # Riemen über die Schulter, hinten gekreuzt
            path = [body_pt(B, 1.365, sg * a, off + 0.004, 0.78), body_pt(B, 1.43, sg * (a + 5), 0.027), Vector((sg * 0.108, 1.503 + B["trap"] + 0.026, -0.030)), body_pt(B, 1.43, sg * 140, 0.027), body_pt(B, 1.32, sg * 162, 0.027),
                    body_pt(B, 1.20, sg * 184, 0.030), body_pt(B, 1.07, sg * 218, 0.034)]
            P.cord(path, 0.012, w_trunk, "layer2", flat=0.28)
            p, m = frame(B, 1.352, sg * a, off + 0.006, 0.78)
            P.hard.box(p, (0.026, 0.022, 0.006), m, "metal", SPINE, fine=True)
        else:
            path = [body_pt(B, 1.365, sg * a, off + 0.003, 0.78), body_pt(B, 1.43, sg * (a + 6), 0.026), body_pt(B, 1.485, sg * 46, 0.024), Vector((sg * 0.078, 1.540, -0.030)), Vector((sg * 0.03, 1.552, -0.090))]
            P.cord(path, 0.009, w_trunk, "layer2", flat=0.32)
            p, m = frame(B, 1.362, sg * a, off + 0.005, 0.78)
            P.hard.disc(p, 0.0075, 0.003, m, "metal", SPINE)
    # Tasche mit Mittelnaht
    pw = 40 if work else 34
    panel(S, [(0.985, pw), (0.965, pw), (0.88, pw - 1), (0.835, pw - 3)], off + 0.007, "layer", apron_grow, thick=0.008, cols=5, shade=0.95, wf=w_skirt)
    panel(S, [(0.987, pw + 0.5), (0.968, pw + 0.5)], off + 0.011, "layer2", apron_grow, thick=0.010, cols=5, shade=0.92, wf=w_skirt)
    S.strip([-1.2, 1.2], [0.965, 0.90, 0.84], off + 0.0095, "layer2", shade=0.85, thick=0.004, wf=w_skirt, fn=lambda q, a_, y: q + Vector((0, 0, apron_grow(y))))
    if work:
        # Werkzeugtasche auf der Brust: Schraubendreher und Maulschlüssel
        panel_at(S, 1.315, 1.225, 4, 24, off + 0.006, "layer2")
        p, m = frame(B, 1.318, 19, off + 0.008, 0.78)
        P.hard.rod(p - m @ Vector((0, 0.03, 0)), p + m @ Vector((0, 0.040, 0)), 0.0085, "tag2", SPINE, n=6, fine=False)
        P.hard.rod(p + m @ Vector((0, 0.040, 0)), p + m @ Vector((0, 0.046, 0)), 0.006, "tag2", SPINE, n=6, shade=0.7)
        p, m = frame(B, 1.318, 9, off + 0.009, 0.78)
        P.hard.box(p + m @ Vector((0, 0.010, 0)), (0.012, 0.060, 0.005), m, "metal", SPINE)
        for sg in (1, -1):
            P.hard.box(p + m @ Vector((sg * 0.0085, 0.050, 0)), (0.007, 0.024, 0.006), m, "metal", SPINE)
        P.hard.box(p + m @ Vector((0, 0.041, 0)), (0.022, 0.010, 0.006), m, "metal", SPINE)
    else:
        name_tag(P, B, 1.312, 16, off + 0.003, 0.78)


def panel_at(S, y0, y1, a0, a1, off, slot):
    m = (a0 + a1) / 2
    S.strip([a0, m, a1], [y0, (y0 + y1) / 2, y1], off, slot, shade=0.95, thick=0.008, drape=0.78)


def build_layer(P, kind, B, far):
    if kind in ("kittel", "blazer"):
        open_coat(P, kind, B, far)
    else:
        build_apron(P, kind, B, far)


# --- Beiwerk -----------------------------------------------------------------------------------------------------------------------


def build_extra(P, kind, B, far):
    """Nur nah und mittel zu sehen (fern: leeres Teil gibt es nicht, PersonModel lässt es weg)."""
    if kind == "tie":
        off, dr = 0.019, 0.88

        def at(y, x, e):
            z = max(body_point(B, min(y, 1.485), 0, off, dr).z, body_point(B, min(y, 1.485), 12, off, dr).z)
            return Vector((x, y, z + e - abs(x) * 0.12))
        knot = [(1.510, 0.013), (1.497, 0.019), (1.478, 0.0125)]
        blade = [(1.480, 0.0115), (1.44, 0.017), (1.36, 0.024), (1.26, 0.030), (1.16, 0.035), (1.075, 0.038), (1.045, 0.022), (1.020, 0.001)]
        for part, e in ((knot, 0.010), (blade, 0.004)):
            rows = [[at(y, -w, e - 0.002), at(y, -w * 0.4, e), at(y, w * 0.4, e), at(y, w, e - 0.002)] for y, w in part]
            ribbon(P, rows, lambda p: w_trunk(p.y), "acc", thick=0.006)
    elif kind == "tape":
        off = 0.046
        path = [body_pt(B, 1.13, 20, off), body_pt(B, 1.22, 21, off), body_pt(B, 1.32, 24, off), body_pt(B, 1.42, 35, off - 0.010), Vector((0.098, 1.512 + B["trap"], 0.018)), Vector((0.090, 1.548 + B["trap"], -0.035)), Vector((0.045, 1.560, -0.098)),
                Vector((-0.045, 1.560, -0.098)), Vector((-0.090, 1.548 + B["trap"], -0.035)), Vector((-0.098, 1.512 + B["trap"], 0.018)), body_pt(B, 1.42, -35, off - 0.010), body_pt(B, 1.32, -24, off), body_pt(B, 1.22, -21, off), body_pt(B, 1.06, -19, off), body_pt(B, 0.99, -19, off)]
        P.cord(path, 0.0105, w_trunk, "acc", flat=0.16, shade=1.0)
        for sg, y, a in ((1, 1.127, 20), (-1, 0.987, -19)):
            p, m = frame(B, y, a, off, 0.75)
            P.hard.box(p, (0.023, 0.014, 0.005), m, "metal", w_trunk(y))
        # Teilstriche alle zwei Zentimeter
        for sg, a, lo, hi in ((1, 21, 1.15, 1.36), (-1, -21, 1.01, 1.36)):
            y = lo
            while y < hi:
                aa = float(np.interp(y, [1.13, 1.22, 1.32, 1.42], [20, 21, 24, 35]) if sg > 0 else -np.interp(y, [0.99, 1.06, 1.22, 1.32, 1.42], [19, 19, 21, 24, 35]))
                p, m = frame(B, y, aa, off + 0.0022 - (0.010 * smooth(1.32, 1.42, y)), 0.75)
                P.hard.box(p + m @ Vector((-0.005, 0, 0)), (0.009, 0.0022, 0.0012), m, "tag2", w_trunk(y))
                y += 0.022
    elif kind == "towel":
        # Geschirrtuch über der rechten Schulter: vorn länger als hinten
        off = 0.040
        sg = -1
        rows = []
        for y, a in ((1.17, 44), (1.24, 45), (1.32, 46), (1.40, 47)):
            rows.append([body_pt(B, y + e, sg * (a + d), off + g, 0.8) for d, g, e in ((-13, 0.000, 0.004), (-5, 0.006, -0.004), (4, 0.001, 0.003), (13, 0.006, -0.006))])
        t = B["trap"]
        for z, dy in ((0.038, 0.004), (0.000, 0.028), (-0.045, 0.034), (-0.085, 0.012)):
            rows.append([Vector((sg * x, 1.500 + t + dy + e - max(x - 0.13, 0) * 0.25, z)) for x, e in ((0.082, 0.020), (0.108, 0.012), (0.136, 0.006), (0.162, 0.001))])
        for y, a in ((1.40, 138), (1.32, 140), (1.24, 141)):
            rows.append([body_pt(B, y, sg * (a - d), off + g, 0.8) for d, g in ((-13, 0.0), (-5, 0.006), (4, 0.001), (13, 0.006))])
        w = lambda p: {"DEF-spine.003": 0.75, "DEF-shoulder.R": 0.25} if p.y > 1.45 else w_trunk(max(p.y, 1.28))
        ribbon(P, rows, w, "acc", thick=0.012, shade=1.0, ref=Vector((-0.02, 1.30, -0.03)))
    elif kind == "holster":
        # Köcher an der rechten Hüfte: Schere, Kamm, Klammern
        w = {"DEF-hips": 0.85, "DEF-thigh.R": 0.15}
        p, m = frame(B, 0.965, -62, 0.070, 0.6)
        P.hard.box(p, (0.080, 0.120, 0.022), m, "acc2", w, fine=False)
        P.hard.box(p + m @ Vector((0, -0.012, 0.014)), (0.070, 0.085, 0.010), m, "acc2", w, shade=0.85, fine=False)
        P.hard.box(p + m @ Vector((0, 0.030, 0.0145)), (0.082, 0.010, 0.012), m, "metal", w)
        for x, lean in ((-0.020, -0.12), (0.002, 0.10)):
            q = p + m @ Vector((x, 0.060, 0.004))
            up = (m @ Vector((lean, 1, 0))).normalized()
            P.hard.rod(q - up * 0.01, q + up * 0.022, 0.0035, "metal", w)
            P.hard.loop(q + up * 0.036, 0.0125, 0.0030, m, "metal", w)
        P.hard.box(p + m @ Vector((0.026, 0.074, -0.002)), (0.018, 0.050, 0.004), m, "frame", w)
        P.cord([body_pt(B, 1.015, -40, 0.052, 0.6), body_pt(B, 1.02, -62, 0.062, 0.6), body_pt(B, 1.015, -86, 0.052, 0.6)], 0.010, lambda q: w_trunk(1.02), "acc2", flat=0.3)


# --- Kopfbedeckungen ---------------------------------------------------------------------------------------------------------------


def build_hat(kind, level):
    import people_hair as h
    from people_head import grid, n_world, to_world
    from people_sculpt import spline_through
    G = h.Hair(level)
    if kind == "toque":
        # Kochmütze: steifes Band, darüber das gefältelte Tuch, oben eingefallen
        n = (56, 18, 9)[level]
        az = np.linspace(-180, 180, n + 1)
        A = np.radians(az)
        prof = [(166, 86, 100, -4, 0), (222, 86, 98, -6, 0), (226, 91, 103, -6, .5), (250, 103, 114, -9, 1), (276, 108, 118, -12, 1), (296, 100, 109, -14, .8), (300, 76, 84, -14, .5), (290, 40, 44, -14, .3), (286, 0.5, 0.5, -14, 0)]
        if level == 2:
            prof = [prof[0], prof[1], prof[4], prof[6], prof[8]]
        k = 14
        P = np.array([[((rx + f * 3.4 * math.cos(a * k)) * math.sin(a), y + f * 3 * math.sin(a * 3 + 0.6), zc + (rz + f * 3.4 * math.cos(a * k)) * math.cos(a)) for a in A] for y, rx, rz, zc, f in prof])
        N = G.normals(P - np.array([0, 60, 0]))
        sh = np.array([[0.93 + 0.07 * math.cos(a * k) * f for a in A] for *_, f in prof])
        G.add(grid(to_world(P[:2]), n_world(N[:2].reshape(-1, 3)).reshape(2, -1, 3), h.HAT2, shade=0.97))
        G.add(grid(to_world(P[1:]), n_world(N[1:].reshape(-1, 3)).reshape(len(prof) - 1, -1, 3), h.HAT, shade=np.clip(sh[1:], 0, 1)))
        if level == 0:
            R = np.stack([P[0], P[0] * [0.93, 1, 0.93] + [0, 6, 0]])
            G.add(grid(to_world(R), np.broadcast_to(np.array([0, -1.0, 0]), R.shape), h.HAT, shade=0.45))
    elif kind == "chefcap":
        e = h.hat_edge(63, 76, 97)
        G.cap(e, lambda a, u: 8.0 + 9.0 * h.bell(0.80, 0.30, u) + 3 * (1 - u), slot=h.HAT, fray=1.0, n=(36, 8, 0), under=5)
        h.band(G, e, 9.5, 10.5, 15, h.HAT2, shade=0.96)
        if level < 2:
            for sg in (1, -1):      # Bindebänder im Nacken
                h.tube(G, *spline_through([(sg * 6, 78, -103), (sg * 14, 52, -112), (sg * 20, 22, -110)], [6, 8, 6], 3 if level == 0 else 1), 6 if level == 0 else 4, (1.3, 0.4), h.HAT2)
    elif kind == "bandana":
        e = lambda az: np.interp(np.abs((np.asarray(az, float) + 180) % 360 - 180), [0, 40, 62, 90, 130, 180], [60, 66, 78, 90, 104, 112])
        off = lambda a, u: 7.0 + 4 * (1 - u) + 1.3 * np.sin(np.radians(a * 5) + u * 8) * u
        G.cap(e, off, slot=h.HAT, fray=1.0, n=(40, 8, 0), under=5)
        h.band(G, e, 8.6, 9.0, 10, h.HAT2, shade=0.96)
        if level < 2:
            sub = 3 if level == 0 else 1
            sd = 8 if level == 0 else 4
            G.blob(lambda p: h.ell(p, (0, 92, -112), (13, 10, 9)), (-16, 78, -124), (16, 106, -98), 60, lambda q: q[:, 0] * 0, h.HAT2, step=2)
            h.tube(G, *spline_through([(4, 90, -114), (24, 66, -124), (34, 30, -122)], [6, 13, 9], sub), sd, (1.3, 0.35), h.HAT2)
            h.tube(G, *spline_through([(-4, 90, -114), (-20, 58, -122), (-24, 14, -118)], [6, 13, 9], sub), sd, (1.3, 0.35), h.HAT2)
    return G.done()
