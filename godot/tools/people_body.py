"""Körper und Kleidung der Leute aus einem Guss (Auftrag 56, Strang figuren).

Bis hierher waren die Figuren aus einzelnen Röhren zusammengesteckt (Rumpf, Arme, Beine), in der T-Haltung modelliert:
Mit hängenden Armen, also fast immer, standen Schulterkappen neben dem Hals und der Rumpf hatte keinen Übergang.
Jetzt gilt:

* **Modelliert wird mit hängenden Armen** (`HANG`: mittlere Armhaltung aus dem Gehen der Animationsbibliothek). Beim Schreiben
  rechnet `Part.finish` jeden Punkt mit der umgekehrten Gewichtung in die Ruhelage (T-Haltung) des Skeletts zurück. Im Spiel
  steht die Schulter dann genau so, wie sie hier geformt ist.
* **Ein Netz statt Röhren:** Rumpf, Schultern und Arme sind eine geschlossene Haut mit Ringen und festen Spalten
  (F vorn, I innen unter dem Arm, B hinten, O außen über der Schulter, S Trapezmuskel). Unter der Achsel teilt sich der Ring
  in Rumpf und Arme, im Schritt in zwei Beine. Jedes Kleidungsstück ist dieselbe Haut mit Abstand, also sitzt es.
* **Haut nur, wo man sie sieht** (`build_skin`): Unter Stoff liegt kein Körper, der durchscheinen könnte.
"""
import math

import numpy as np
from mathutils import Matrix, Vector

# --- Maße (Mann, normal; Meter in der Ruhelage, Kinn bei 1,575, Scheitel bei rund 1,82) -----------------------------

BUILDS = {
    # sh Brustkorb-Breite, delt Schulterkappe, waist Taille, hip Becken, belly Bauch, bust Brust (Frau), pec Brust (Mann),
    # arm/leg Umfang, glute Gesäß, neck Halsdicke, trap Trapezmuskel, deep Tiefe des Brustkorbs
    "m_slim": dict(sh=0.94, delt=0.90, waist=0.93, hip=0.93, belly=0.0, bust=0.0, pec=0.004, arm=0.86, leg=0.89, glute=0.004, neck=0.93, trap=0.0, deep=0.92),
    "m_norm": dict(sh=0.98, delt=0.97, waist=1.0, hip=0.98, belly=0.006, bust=0.0, pec=0.009, arm=1.0, leg=1.0, glute=0.010, neck=1.0, trap=0.001, deep=1.0),
    "m_heavy": dict(sh=1.06, delt=1.07, waist=1.30, hip=1.14, belly=0.075, bust=0.0, pec=0.016, arm=1.20, leg=1.17, glute=0.016, neck=1.16, trap=0.002, deep=1.14),
    "m_broad": dict(sh=1.055, delt=1.09, waist=1.04, hip=1.0, belly=0.0, bust=0.0, pec=0.018, arm=1.18, leg=1.07, glute=0.012, neck=1.07, trap=0.004, deep=1.05),
    "f_slim": dict(sh=0.85, delt=0.75, waist=0.85, hip=0.93, belly=0.0, bust=0.024, pec=0.0, arm=0.74, leg=0.88, glute=0.012, neck=0.78, trap=-0.004, deep=0.85),
    "f_norm": dict(sh=0.88, delt=0.80, waist=0.90, hip=1.0, belly=0.004, bust=0.034, pec=0.0, arm=0.82, leg=0.98, glute=0.020, neck=0.81, trap=-0.003, deep=0.88),
    "f_heavy": dict(sh=0.99, delt=0.97, waist=1.16, hip=1.15, belly=0.045, bust=0.052, pec=0.0, arm=1.06, leg=1.19, glute=0.030, neck=0.92, trap=0.0, deep=1.02),
    "f_pear": dict(sh=0.87, delt=0.81, waist=0.95, hip=1.12, belly=0.014, bust=0.030, pec=0.0, arm=0.88, leg=1.15, glute=0.032, neck=0.82, trap=-0.003, deep=0.88),
}

# Rumpf von unten nach oben: Höhe, Halbbreite, Tiefe vorn, Tiefe hinten, Mitte z
T_Y = [0.84, 0.88, 0.93, 0.98, 1.04, 1.10, 1.16, 1.23, 1.30, 1.37, 1.43, 1.475, 1.505, 1.535]
T_RX = [0.168, 0.174, 0.172, 0.162, 0.147, 0.139, 0.143, 0.154, 0.165, 0.170, 0.166, 0.150, 0.106, 0.064]
T_RF = [0.080, 0.092, 0.100, 0.102, 0.099, 0.097, 0.101, 0.110, 0.116, 0.110, 0.092, 0.070, 0.060, 0.056]
T_RB = [0.094, 0.104, 0.108, 0.098, 0.086, 0.084, 0.092, 0.104, 0.112, 0.114, 0.108, 0.092, 0.074, 0.060]
T_ZC = [-0.036, -0.036, -0.036, -0.033, -0.028, -0.025, -0.025, -0.027, -0.029, -0.031, -0.034, -0.036, -0.030, -0.022]

# Spalten des Rings: Winkel ab vorn (Grad) zur linken Seite
ANG = {"F0": 0, "F1": 27, "F2": 56, "I1": 80, "I2": 103, "B2": 126, "B1": 153, "B0": 180, "G0": 10, "H0": 170}
ANG_FAR = {"F0": 0, "F2": 50, "I1": 91, "B2": 131, "B0": 180}

ARM_S = [0.075, 0.12, 0.18, 0.235, 0.274, 0.315, 0.37, 0.45, 0.532]
ARM_OUT = [0.050, 0.046, 0.042, 0.038, 0.036, 0.041, 0.038, 0.031, 0.023]
ARM_FRT = [0.057, 0.053, 0.050, 0.043, 0.040, 0.043, 0.040, 0.033, 0.029]

L_Y = [0.90, 0.80, 0.72, 0.64, 0.585, 0.532, 0.48, 0.40, 0.32, 0.22, 0.14, 0.09]
L_RX = [0.090, 0.086, 0.078, 0.067, 0.058, 0.054, 0.050, 0.055, 0.050, 0.039, 0.034, 0.035]
L_RF = [0.088, 0.092, 0.084, 0.072, 0.063, 0.060, 0.050, 0.044, 0.040, 0.034, 0.033, 0.036]
L_RB = [0.108, 0.094, 0.080, 0.066, 0.055, 0.048, 0.053, 0.066, 0.058, 0.040, 0.036, 0.038]
L_Z = [-0.018, -0.010, -0.004, 0.0, 0.002, 0.0, -0.008, -0.016, -0.022, -0.030, -0.034, -0.036]


def smooth(a, b, x):
    if b <= a:
        return 1.0 if x >= b else 0.0
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def bump(c, w, x):
    d = (x - c) / w
    return math.exp(-d * d)


def spow(v, e):
    return math.copysign(abs(v) ** e, v)


def body_section(B, y):
    """Halbbreite, Tiefe vorn, Tiefe hinten und Mitte des nackten Rumpfs in der Höhe y."""
    rx = float(np.interp(y, T_Y, T_RX))
    rf = float(np.interp(y, T_Y, T_RF))
    rb = float(np.interp(y, T_Y, T_RB))
    zc = float(np.interp(y, T_Y, T_ZC))
    k_sh = smooth(1.12, 1.30, y) * (1.0 - smooth(1.47, 1.53, y))
    k_hip = 1.0 - smooth(0.97, 1.09, y)
    k_waist = smooth(0.98, 1.06, y) * (1.0 - smooth(1.14, 1.27, y))
    rx *= 1.0 + (B["sh"] - 1.0) * k_sh + (B["hip"] - 1.0) * k_hip + (B["waist"] - 1.0) * k_waist
    dk = 1.0 + (B["deep"] - 1.0) * (k_sh + k_waist * 0.8) + (B["hip"] - 1.0) * 0.5 * k_hip
    rf *= dk
    rb *= dk
    if y > 1.50:
        nk = 1.0 + (B["neck"] - 1.0) * smooth(1.50, 1.53, y)
        rx, rf, rb = rx * nk, rf * nk, rb * nk
    rf += B["belly"] * bump(1.06, 0.12, y)
    rx += B["belly"] * 0.35 * bump(1.05, 0.12, y)
    rb += B["belly"] * 0.15 * bump(1.05, 0.12, y)
    return rx, rf, rb, zc


def body_point(B, y, ang, off=0.0, drape=0.0, squash=None):
    """Punkt der Rumpfhaut (Winkel in Grad ab vorn, + = links). `drape` lässt Stoff von Brust und Schulterblatt gerade fallen."""
    rx, rf, rb, zc = squash if squash else body_section(B, y)
    a = math.radians(ang)
    s, c = math.sin(a), math.cos(a)
    e = 2.0 / 2.35
    x = rx * spow(s, e)
    zr = (rf if c >= 0 else rb) * spow(c, e)
    # Brust, Brustmuskel, Gesäß, Schulterblatt: Beulen auf der Haut
    ax = abs(x)
    if c > 0:
        zr += B["bust"] * bump(1.285, 0.062, y) * (0.35 + 0.65 * bump(0.075, 0.055, ax)) * smooth(0.0, 0.4, c)
        zr += B["pec"] * bump(1.335, 0.055, y) * bump(0.070, 0.06, ax)
    else:
        zr -= B["glute"] * bump(0.905, 0.075, y) * (0.45 + 0.55 * bump(0.075, 0.05, ax)) * smooth(0.0, 0.4, -c)
        zr -= 0.006 * bump(1.36, 0.06, y) * bump(0.085, 0.045, ax)
    p = Vector((x, y, zc + zr))
    if off:
        # Abstand senkrecht zum Ring (Richtung der Ellipse genügt)
        n = Vector((s / max(rx, 0.03), 0.0, c / max(rf if c >= 0 else rb, 0.03))).normalized()
        p += n * off
    if drape > 0.0 and y < 1.30:
        q = body_point(B, 1.30 if c < 0 else 1.29, ang, off)
        fall = 0.10 * (1.30 - y)            # fällt leicht nach innen
        fx = max(abs(q.x) - fall, 0.0)
        if fx > abs(p.x):
            p.x += (math.copysign(fx, p.x if p.x else 1.0) - p.x) * drape * (1.0 if abs(s) > 0.05 else 0.0)
        if c >= 0:
            fz = q.z - fall * 0.9
            if fz > p.z:
                p.z += (fz - p.z) * drape
        else:
            fz = q.z + fall * 0.9
            if fz < p.z:
                p.z += (fz - p.z) * drape * 0.7
    return p


class Rig:
    """Knochen und Hänge-Haltung (aus build_people.py gesetzt)."""
    rest = {}
    hang = {}        # Knochen -> Matrix 4x4 (Ruhelage -> hängend)
    J = {}
    E = {}
    W = {}
    wide = {}        # breite Achse des Handgelenks


def setup_rig(rest, hang):
    Rig.rest = rest
    Rig.hang = hang
    for s in "LR":
        Rig.J[s] = hang["DEF-upper_arm." + s] @ rest["DEF-upper_arm." + s]
        Rig.E[s] = hang["DEF-forearm." + s] @ rest["DEF-forearm." + s]
        Rig.W[s] = hang["DEF-hand." + s] @ rest["DEF-hand." + s]
        Rig.wide[s] = (hang["DEF-hand." + s].to_3x3() @ Vector((0, 0, 1))).normalized()


# --- Gewichte ------------------------------------------------------------------------------------------------------

TB = ["DEF-hips", "DEF-spine.001", "DEF-spine.002", "DEF-spine.003", "DEF-neck", "DEF-head"]


def w_trunk(y):
    r = Rig.rest
    bounds = [1.03, r["DEF-spine.002"].y, r["DEF-spine.003"].y, 1.512, 1.585]
    widths = [0.05, 0.05, 0.05, 0.035, 0.03]
    out = {}
    prev = 1.0
    for i, b in enumerate(TB):
        nxt = smooth(bounds[i] - widths[i], bounds[i] + widths[i], y) if i < len(bounds) else 0.0
        if prev - nxt > 1e-4:
            out[b] = prev - nxt
        prev = nxt
    return out


def mix(a, b, k):
    out = {n: v * (1 - k) for n, v in a.items()}
    for n, v in b.items():
        out[n] = out.get(n, 0.0) + v * k
    return out


def w_armchain(s, side):
    """Gewichte entlang des Arms (Meter ab Schultergelenk)."""
    k = smooth(0.274 - 0.045, 0.274 + 0.045, s)
    h = smooth(0.547 - 0.03, 0.547 + 0.03, s)
    return {"DEF-upper_arm." + side: 1 - k, "DEF-forearm." + side: k * (1 - h), "DEF-hand." + side: k * h}


def w_lower(p, cling=1.0):
    """Becken und Beine: der Oberschenkel übernimmt über die Leiste, in der Mitte teilen sich beide Beine den Stoff."""
    y = p.y
    t = 1.0 - smooth(0.80, 0.985, y)
    if t <= 0.0:
        return w_trunk(y)
    s = min(max(p.x / 0.055, -1.0), 1.0)
    # vorn an der Leiste folgt der Stoff dem Bein früher als hinten
    out = mix(w_trunk(y), {"DEF-thigh.L": 0.5 + 0.5 * s, "DEF-thigh.R": 0.5 - 0.5 * s}, t * cling)
    return {b: v for b, v in out.items() if v > 1e-4}


def w_leg(y, side):
    r = Rig.rest
    yk, ya = r["DEF-shin.L"].y, r["DEF-foot.L"].y
    k = smooth(yk + 0.055, yk - 0.055, y) if False else 1.0 - smooth(yk - 0.055, yk + 0.055, y)
    f = 1.0 - smooth(ya - 0.03, ya + 0.045, y)
    return {"DEF-thigh." + side: 1 - k, "DEF-shin." + side: k * (1 - f), "DEF-foot." + side: k * f}


def w_skirt(p):
    """Rock und Mantel: hängt am Becken, folgt den Oberschenkeln nach unten immer mehr."""
    k = 1.0 - smooth(0.80, 0.985, p.y)
    if k < 1e-3:
        return w_trunk(p.y)
    s = min(max(p.x / 0.03, -1.0), 1.0)
    return mix(w_trunk(p.y), {"DEF-thigh.L": 0.5 + 0.5 * s, "DEF-thigh.R": 0.5 - 0.5 * s}, k)


# --- Netz -----------------------------------------------------------------------------------------------------------


class Cols:
    """Welche Spalten es gibt (nah: alle, fern: ausgedünnt)."""

    def __init__(self, far):
        self.far = far
        self.ang = ANG_FAR if far else ANG
        self.front = ["F0", "F2"] if far else ["F0", "F1", "F2"]
        self.back = ["B2", "B0"] if far else ["B2", "B1", "B0"]
        self.inner = ["I1"] if far else ["I1", "I2"]
        self.outer = ["O2", "O3"] if far else ["O1", "O2", "O3", "O4"]
        self.trap = ["S1"] if far else ["S1", "S2"]

    def ring(self, middle):
        left = self.front + middle + self.back
        out = [(n, "L") for n in left]
        out += [(n, "R") for n in reversed(left) if n not in ("F0", "B0")]
        return out

    def torso(self):
        return self.ring(self.inner)

    def skirt(self):
        """Rock und Mantel: je Bein eine eigene Spalte nahe der Mitte, sonst sticht der Oberschenkel beim Gehen durch."""
        if self.far:
            return self.torso()
        left = ["F0", "G0", "F1", "F2"] + self.inner + ["B2", "B1", "H0", "B0"]
        return [(n, "L") for n in left] + [(n, "R") for n in reversed(left) if n not in ("F0", "B0")]

    def shoulder(self):
        return self.ring(self.outer)

    def neck(self):
        return self.ring(self.trap)

    def arm(self):
        return ["F2"] + self.outer + ["B2"] + list(reversed(self.inner))

    def leg(self):
        return self.front + self.inner + self.back + ["C"]


def key(n, side):
    return n if n in ("F0", "B0", "C") else n + side


def mirror(p, side):
    return p if side == "L" else Vector((-p.x, p.y, p.z))


ARM_PHI = {"F2": -22, "O1": 22, "O2": 67, "O3": 113, "O4": 158, "B2": 202, "I2": 247, "I1": 293}
ARM_PHI_FAR = {"F2": -14, "O2": 58, "O3": 122, "B2": 194, "I1": 270}


def arm_frame(s, side):
    """Punkt der Armachse (links), Achse, außen, vorn."""
    J, E, W = Rig.J["L"], Rig.E["L"], Rig.W["L"]
    la, lb = (E - J).length, (W - E).length
    if s <= la:
        c = J.lerp(E, s / la)
        d = (E - J).normalized()
    else:
        c = E.lerp(W, (s - la) / lb)
        d = (W - E).normalized()
    k = smooth(la - 0.03, la + 0.03, s)
    d = ((E - J).normalized().lerp((W - E).normalized(), k)).normalized()
    f = Vector((0, 0, 1))
    # zum Handgelenk hin dreht sich die breite Achse mit der Hand
    kw = smooth(la + 0.05, la + lb, s)
    wide = Rig.wide["L"]
    if wide.dot(f) < 0:
        wide = -wide
    f = f.lerp(wide, kw)
    f = (f - d * f.dot(d)).normalized()
    o = f.cross(d).normalized()
    if o.x < 0:
        o = -o
    return c, d, o, f


def arm_point(B, col, s, side, far, off=0.0, scale=1.0):
    c, d, o, f = arm_frame(s, side)
    ko = float(np.interp(s, ARM_S, ARM_OUT))
    kf = float(np.interp(s, ARM_S, ARM_FRT))
    m = B["arm"] if s > 0.12 else B["arm"] + (B["delt"] - B["arm"]) * (1 - smooth(0.05, 0.12, s))
    if s > 0.44:
        m = 1.0 + (m - 1.0) * (1.0 - 0.5 * smooth(0.44, 0.53, s))
    phi = math.radians((ARM_PHI_FAR if far else ARM_PHI)[col])
    p = c + o * math.sin(phi) * (ko * m * scale + off) + f * math.cos(phi) * (kf * m * scale + off)
    return mirror(p, side)


def leg_section(B, y):
    v = [float(np.interp(-y, [-q for q in L_Y], t)) for t in (L_RX, L_RF, L_RB, L_Z)]
    m = 1.0 + (B["leg"] - 1.0) * smooth(0.10, 0.45, y)
    return v[0] * m, v[1] * m, v[2] * m, v[3]


LEG_ANG = {"F0": -34, "F1": 12, "F2": 50, "I1": 84, "I2": 112, "B2": 140, "B1": 172, "B0": 214, "C": 270}
LEG_ANG_FAR = {"F0": -30, "F2": 40, "I1": 95, "B2": 145, "B0": 210, "C": 270}


def leg_point(B, col, y, side, far, off=0.0, fall=0.0, hem=0.0):
    rx, rf, rb, zc = leg_section(B, y)
    if fall > 0.0:
        # Hosenbein fällt vom Oberschenkel gerade herunter
        qx, qf, qb, qz = leg_section(B, 0.62)
        taper = 1.0 - 0.28 * smooth(0.62, 0.1, y) if False else 1.0 - 0.26 * (1.0 - smooth(0.1, 0.62, y))
        if y < 0.62:
            rx += max(qx * taper - rx, 0.0) * fall
            rf += max(qf * taper - rf, 0.0) * fall
            rb += max(qb * taper - rb, 0.0) * fall
    a = math.radians((LEG_ANG_FAR if far else LEG_ANG)[col])
    s, c = math.sin(a), math.cos(a)
    cx = Rig.rest["DEF-thigh.L"].x + 0.004 * smooth(0.6, 0.9, y)
    x = cx + s * (rx + off + hem)
    z = zc + c * ((rf if c >= 0 else rb) + off + hem)
    if s < 0 and y > 0.70:
        x = max(x, 0.003)          # innen berühren sich die Schenkel, sie durchdringen sich nicht
    return mirror(Vector((x, y, z)), side)


class Shell:
    """Baut Ringe eines Kleidungsstücks (oder der Haut) in ein `Part`."""

    def __init__(self, P, B, slot, off=0.0, drape=0.0, far=False, sleeve_off=None, shade=1.0, over=False):
        self.P, self.B, self.slot = P, B, slot
        self.off, self.drape, self.far = off, drape, far
        self.soff = off if sleeve_off is None else sleeve_off
        self.C = Cols(far)
        self.shade = shade
        self.over = over
        self.wide = False          # Auftrag 64: weit offene Kittel lassen auch die Spalte neben der Mitte frei

    def v(self, p, w, shade=1.0, slot=None):
        return self.P.vert(p, w, slot or self.slot, shade * self.shade)

    def band(self, a, b, order, ref, closed=True):
        """Verbindet zwei Ringe (dict Name -> Punkt) entlang `order`; fehlende Spalten bleiben offen."""
        grp = ("band", len(self.P.grps))
        order = [n for n in order if n in b]
        n = len(order)
        i = 0
        while i < (n if closed else n - 1):
            k0 = order[i]
            if k0 not in a:
                i += 1
                continue
            j = i + 1
            while order[j % n] not in a and j < i + n:
                j += 1
            if not closed and j >= n:
                break
            k1 = order[j % n]
            if a[k0] is not None and a[k1] is not None:
                # Spalten, die es oben noch nicht gibt (Schlitz am Mantel), fächern sich auf
                self.P.quad(a[k0], a[k1], b[k1], b[order[(j - 1) % n]], ref, grp)
                for m in range(i, j - 1):
                    self.P.tri(a[k0], b[order[(m + 1) % n]], b[order[m % n]], ref, grp)
            i = j

    def names(self, ring):
        return [key(n, s) for n, s in ring]

    # Rumpfring unterhalb der Achsel
    def torso_ring(self, y, off=None, drape=None, wf=None, shade=1.0, slot=None, tilt=0.0, grow=0.0, gap=None, split=False):
        off = self.off if off is None else off
        if self.over:
            off = max(off, 0.004 + 0.012 * (1.0 - smooth(1.02, 1.09, y)) + 0.006 * (1.0 - smooth(0.90, 0.97, y)))      # über Hosenbund und Gürtel
        drape = self.drape if drape is None else drape
        out = {}
        ring = self.C.torso() if not split else self.C.skirt()
        for n, s in ring:
            ang = self.C.ang[n]
            if gap and (n == "F0" or (n == "G0" and self.wide)):
                continue
            yy = y + tilt * math.cos(math.radians(ang))
            p = body_point(self.B, yy, ang, off + grow, drape)
            p = mirror(p, s)
            armpit = 0.80 if (n[0] == "I" and y > 1.27) else 1.0
            w = wf(p) if wf else self.trunk_w(p, n, s)
            out[key(n, s)] = self.v(p, w, shade * armpit, slot)
        if gap:
            for s in "LR":
                p = mirror(body_point(self.B, y, gap, off + grow, drape), s)
                out["E" + s] = self.v(p, wf(p) if wf else self.trunk_w(p, "F0", s), shade, slot)
        return out

    def trunk_w(self, p, n, s):
        w = w_trunk(p.y) if p.y > 0.99 else w_lower(p)
        if n[0] == "I" or n in ("F2", "B2"):
            k = 0.16 * smooth(1.24, 1.36, p.y)
            if k > 0:
                w = mix(w, {"DEF-upper_arm." + s: 1.0}, k)
        return w

    # Schulterpartie: Hals, Trapez, Schulterkappe, Oberarmansatz
    def shoulders(self, arms=True, neck=1.0, neck_drop=0.0, collar_y=0.0, gap=None, upto=0, shade=1.0, back_drop=None):
        """Ringe K0 (Halsausschnitt) bis K4 (Achsel). Gibt (Rumpfring K4, Armringe {Seite: ring}, K0) zurück.
        `neck` weitet den Ausschnitt, `neck_drop` senkt ihn vorn, `arms=False` lässt die Ärmel weg (Weste, Trägerhemd)."""
        B, C, off = self.B, self.C, self.off
        sp3 = "DEF-spine.003"
        J = Rig.J["L"]
        dl = B["delt"]
        o2 = self.soff
        rings = []
        bd = neck_drop * 0.35 if back_drop is None else back_drop

        def fb(n, s, y, tilt, w, drop=0.0, sh=1.0, o=off):
            a = C.ang[n]
            if n == "F0" and gap:
                return
            c = math.cos(math.radians(a))
            yy = y - tilt * c - neck_drop * drop * max(c, 0.0) ** 1.5
            return self.v(mirror(body_point(B, yy, a, o), s), w, sh * shade)

        def edge(ring, y, tilt, w, drop=0.0):
            if gap:
                for s in "LR":
                    ring["E" + s] = self.v(mirror(body_point(B, y - tilt - neck_drop * drop, gap, off), s), w, shade)

        # K0 Halsansatz: vorn tiefer als hinten
        k0 = {}
        w0 = {sp3: 0.72, "DEF-neck": 0.28}
        for n, s in C.neck():
            if n[0] == "S":
                a = 90 if self.far else (72 if n == "S1" else 108)
                rx, rf, rb, zc = body_section(B, 1.535)
                x = (rx + off * 0.6) * neck * math.sin(math.radians(a))
                t = max(x - rx * 0.95, 0.0) / (0.122 - rx * 0.95)
                p = Vector((x, 1.532 + collar_y + (B["trap"] - 0.038) * t + (off if arms else min(off, 0.020)) * (0.4 + 0.6 * min(t * 3, 1)),
                            zc + (rf if a < 90 else rb) * 1.0 * math.cos(math.radians(a)) * (1 - 0.6 * t) + (J.z * 0.75 - zc) * t))
                k0[key(n, s)] = self.v(mirror(p, s), w0, shade)
            else:
                a = C.ang[n]
                c = math.cos(math.radians(a))
                rx, rf, rb, zc = body_section(B, 1.535)
                drop = (0.020 + neck_drop) * max(c, 0.0) - (0.014 - bd) * max(-c, 0.0)
                yy = 1.532 + collar_y - drop + off * 0.4
                sn = math.sin(math.radians(a))
                r = (rf if c >= 0 else rb) + off * 0.6
                z = zc + r * (neck if c >= 0 else 1.0 + (neck - 1.0) * 0.6) * c
                p = Vector(((rx + off * 0.6) * neck * sn, yy, z))
                if neck > 1.15 or neck_drop > 0.0:
                    # weiter Ausschnitt liegt auf Brust und Rücken auf
                    q = body_point(B, yy, a, off)
                    if abs(q.z - zc) > abs(p.z - zc):
                        p.z = q.z
                if not (n == "F0" and gap):
                    k0[key(n, s)] = self.v(mirror(p, s), w0, shade)
        if gap:
            for s in "LR":
                q = k0["F1" + s if not self.far else "F2" + s].co
                k0["E" + s] = self.v(Vector((q.x * 0.72, q.y - 0.012, q.z + 0.012)), w0, shade)
        rings.append(k0)
        # K1 Trapezmuskel, K2 Schulterdach
        k1 = {}
        for n, s in C.neck():
            if n[0] == "S":
                dz = 0.0 if self.far else (0.028 if n == "S1" else -0.030)
                p = Vector((0.122 if arms else 0.108, 1.494 + B["trap"] + (off if arms else min(off, 0.024)), J.z * 0.75 + dz * (1.0 + off * 6)))
                k1[key(n, s)] = self.v(mirror(p, s), {sp3: 0.45, "DEF-shoulder." + s: 0.55}, shade)
            else:
                k1[key(n, s)] = fb(n, s, 1.492, 0.014, {sp3: 1.0} if n != "F2" and n != "B2" else {sp3: 0.7, "DEF-shoulder." + s: 0.3}, 0.9)
        edge(k1, 1.492, 0.014, {sp3: 1.0}, 0.9)
        k1 = {a: b for a, b in k1.items() if b is not None}
        rings.append(k1)
        k2, k3, k4 = {}, {}, {}
        for n, s in C.shoulder():
            sh, ua = "DEF-shoulder." + s, "DEF-upper_arm." + s
            if n[0] == "O":
                if not arms:
                    continue
                fz = {"O1": 1.0, "O2": 0.46, "O3": -0.46, "O4": -1.0}[n]
                if self.far:
                    fz = {"O2": 0.8, "O3": -0.8}[n]
                outer = n in ("O2", "O3")
                p2 = J + Vector((0.034 * dl if outer else 0.004, (0.031 if outer else 0.040) * (0.6 + 0.4 * dl), 0.047 * dl * fz))
                n2 = Vector((0.5 if outer else 0.1, 0.85, 0.35 * fz)).normalized()
                k2[key(n, s)] = self.v(mirror(p2 + n2 * o2, s), {ua: 0.72 if outer else 0.6, sh: 0.28 if outer else 0.4}, shade)
                p3 = J + Vector((0.052 * dl if outer else 0.024 * dl, -0.008, 0.057 * dl * fz))
                n3 = Vector((1.0 if outer else 0.35, 0.1, 0.8 * fz)).normalized()
                k3[key(n, s)] = self.v(mirror(p3 + n3 * o2, s), {ua: 0.94, sh: 0.06}, shade)
                p4 = arm_point(B, n, 0.078, "L", self.far, o2)
                k4[key(n, s)] = self.v(mirror(p4, s), {ua: 1.0}, shade)
            else:
                arm = n in ("F2", "B2")
                k2[key(n, s)] = fb(n, s, 1.468, 0.006, {sp3: 0.55, sh: 0.33, ua: 0.12} if arm else {sp3: 1.0}, 0.8)
                k3[key(n, s)] = fb(n, s, 1.425, 0.0, {sp3: 0.60, sh: 0.10, ua: 0.30} if arm else {sp3: 1.0}, 0.45)
                k4[key(n, s)] = fb(n, s, 1.372, 0.0, {sp3: 0.62, ua: 0.38} if arm else {sp3: 1.0}, sh=0.93 if arm else 1.0)
        for r, y, dr in ((k2, 1.468, 0.8), (k3, 1.425, 0.45), (k4, 1.372, 0.0)):
            edge(r, y, 0.0, {sp3: 1.0}, dr)
        k2, k3, k4 = [{a: b for a, b in r.items() if b is not None} for r in (k2, k3, k4)]
        # Achsel: gemeinsame Kante von Rumpf und Arm
        for s in "LR":
            for n in C.inner:
                q = body_point(B, 1.372, C.ang[n], off)
                q.y = 1.385 - off * 0.5
                k4[key(n, s)] = self.v(mirror(q, s), {sp3: 0.62, "DEF-upper_arm." + s: 0.38}, 0.62 * shade)
        ref = Vector((0, 1.42, -0.02))
        nk = self.names(C.neck())
        self.band_gap(k0, k1, nk, ref + Vector((0, -0.05, 0)), gap)
        # Trapez -> Schulterdach
        su = self.names(C.shoulder())
        for part in (C.front, C.back):
            for s in "LR":
                seq = [key(n, s) for n in part]
                self.band(k1, k2, seq, ref, closed=False)
        if gap:
            f1 = "F2" if self.far else "F1"
            for s in "LR":
                self.band(k1, k2, ["E" + s, f1 + s], ref, closed=False)
        if arms:
            for s in "LR":
                ref = mirror(Vector((0.150, 1.415, J.z)), s)
                q = lambda n: k2[key(n, s)]
                t = lambda n: k1[key(n, s)]
                if self.far:
                    self.P.quad(t("F2"), t("S1"), q("O2"), q("F2"), ref)
                    self.P.tri(t("S1"), q("O3"), q("O2"), ref)
                    self.P.quad(t("S1"), t("B2"), q("B2"), q("O3"), ref)
                else:
                    self.P.quad(t("F2"), t("S1"), q("O1"), q("F2"), ref)
                    self.P.tri(t("S1"), q("O2"), q("O1"), ref)
                    self.P.quad(t("S1"), t("S2"), q("O3"), q("O2"), ref)
                    self.P.tri(t("S2"), q("O4"), q("O3"), ref)
                    self.P.quad(t("S2"), t("B2"), q("B2"), q("O4"), ref)
            ref = Vector((0, 1.42, -0.02))
            self.band_gap(k2, k3, su, ref, gap)
            self.band_gap(k3, k4, su, ref, gap)
        else:
            for a, b in ((k2, k3), (k3, k4)):
                for part in (C.front, C.back):
                    for s in "LR":
                        self.band(a, b, [key(n, s) for n in part], ref, closed=False)
                if gap:
                    f1 = "F2" if self.far else "F1"
                    for s in "LR":
                        self.band(a, b, ["E" + s, f1 + s], ref, closed=False)
        arm_rings = {}
        for s in "LR":
            arm_rings[s] = {n: k4.get(key(n, s)) for n in C.arm()} if arms else None
        return k4, arm_rings, k0, k1

    def band_gap(self, a, b, order, ref, gap):
        if not gap:
            self.band(a, b, order, ref)
            return
        seq = order[1:]                      # ohne F0
        self.band(a, b, ["EL"] + seq + ["ER"], ref, closed=False)

    def trunk(self, top, ys, gap=None, split=0.0, **kw):
        """Rumpf ab dem Achselring abwärts; gibt den letzten Ring zurück. `split`: darunter hat jedes Bein seine eigene Mittelspalte."""
        prev = top
        order = self.names(self.C.torso() if not split else self.C.skirt())
        for i, y in enumerate(ys):
            k = {a: (b(y) if callable(b) else b) for a, b in kw.items() if a != "wf"}
            r = self.torso_ring(y, gap=gap, wf=kw.get("wf"), split=y < split, **k)
            self.band_gap(prev, r, order, Vector((0, y, -0.01)), gap)
            prev = r
        return prev

    def lip(self, ring, order, center, k=0.22, up=0.012, shade=0.42, slot=None, closed=True):
        """Umgeschlagene Kante nach innen: Man sieht nie von unten in einen hohlen Stoff."""
        r2 = {}
        for n in order:
            if n not in ring or n in r2:
                continue
            v = ring[n]
            p = v.co.lerp(Vector((center.x, v.co.y, center.z)), k) + Vector((0, up, 0))
            r2[n] = self.P.copy(v, p, shade * self.shade, slot or self.slot)
        self.band(ring, r2, order, Vector((center.x, center.y + 0.6, center.z)), closed)
        return r2

    def arm(self, side, first, stations, off=None, slot=None, end_lip=True, shade=1.0, wob=None):
        """Ärmel oder Arm: `first` ist der Achselring (oder None), `stations` Meter ab Schultergelenk."""
        off = self.soff if off is None else off
        order = self.C.arm()
        prev = first
        for i, s in enumerate(stations):
            o = off(s) if callable(off) else off
            r = {}
            for n in order:
                p = arm_point(self.B, n, s, side, self.far, o)
                w = w_armchain(s, side)
                inner = n[0] == "I" or n in ("F2", "B2")
                if s < 0.16 and n[0] == "I":
                    w = mix(w, {"DEF-spine.003": 1.0}, 0.10)
                sh = 0.78 if (n[0] == "I" and s < 0.2) else (0.92 if inner and s < 0.3 else 1.0)
                r[n] = self.v(p, w, sh * shade, slot)
            if prev:
                c = arm_frame(s, side)[0]
                self.band(prev, r, order, mirror(c, side))
            prev = r
        if end_lip and prev:
            c, d, o, f = arm_frame(stations[-1], side)
            r2 = {}
            for n in order:
                v = prev[n]
                p = v.co.lerp(mirror(c, side), 0.35) - mirror(d, side) * 0.006
                r2[n] = self.P.copy(v, p, 0.45, slot or self.slot)
            self.band(prev, r2, order, mirror(c - d * 0.5, side))
        return prev

    def pelvis(self, ys, off=None, slot=None, wf=None, cap=True, shade=1.0):
        """Hosenbund bis zum Schritt; gibt den Schrittring je Bein zurück."""
        off = self.off if off is None else off
        order = self.names(self.C.torso())
        prev = None
        for y in ys:
            r = {}
            for n, s in self.C.torso():
                # am Bund liegt jede Hose eng an, weit wird sie erst darunter
                p = mirror(body_point(self.B, y, self.C.ang[n], off + (min(off, 0.007) - off) * smooth(0.89, 0.97, y)), s)
                r[key(n, s)] = self.v(p, w_lower(p) if wf is None else wf(p), shade, slot)
            if prev:
                self.band(prev, r, order, Vector((0, y, -0.02)))
            prev = r
        # Schritt: der Ring teilt sich, C liegt zwischen den Beinen
        kr = {}
        for n, s in self.C.torso():
            a = body_point(self.B, 0.872, self.C.ang[n], off)
            b = leg_point(self.B, n, 0.872, "L", self.far, off)
            k = smooth(0.02, 0.10, abs(a.x))
            p = a.lerp(b, 0.55 * k)
            if n == "F0":
                p = Vector((0, 0.876, a.z - 0.012))
            elif n == "B0":
                p = Vector((0, 0.872, a.z + 0.030))
            p = mirror(p, s)
            kr[key(n, s)] = self.v(p, w_lower(p), shade * (0.85 if n in ("F0", "B0") else 1.0), slot)
        self.band(prev, kr, order, Vector((0, 0.92, -0.02)))
        zc = (kr["F0"].co.z + kr["B0"].co.z) * 0.5
        c = self.v(Vector((0, 0.848 - off * 0.5, zc)), {"DEF-hips": 0.4, "DEF-thigh.L": 0.3, "DEF-thigh.R": 0.3}, 0.6, slot)
        kr["C"] = c
        return {s: {n: kr[key(n, s)] for n in self.C.leg()} for s in "LR"}

    def leg(self, side, first, ys, off=None, slot=None, fall=0.0, hem=None, lip=True, shade=1.0):
        off = self.off if off is None else off
        order = self.C.leg()
        prev = first
        for y in ys:
            r = {}
            for n in order:
                h = hem(y) if hem else 0.0
                p = leg_point(self.B, n, y, side, self.far, off, fall, h)
                w = w_leg(y, side)
                if y > 0.76:
                    k = 0.30 * smooth(0.74, 0.86, y)
                    w = mix(w, {"DEF-hips": 1.0}, k)
                sh = 0.74 if (n == "C" and y > 0.7) else (0.88 if (n in ("C", "F0", "B0") and y > 0.55) else 1.0)
                r[n] = self.v(p, w, sh * shade, slot)
            if prev:
                self.band(prev, r, order, mirror(Vector((0.092, y + 0.02, -0.01)), side))
            prev = r
        if lip and prev:
            y = ys[-1]
            c = mirror(Vector((0.089, y, leg_section(self.B, y)[3])), side)
            r2 = {n: self.P.copy(prev[n], prev[n].co.lerp(c, 0.35) + Vector((0, 0.008, 0)), 0.42, slot or self.slot) for n in order}
            self.band(prev, r2, order, c + Vector((0, 0.5, 0)))
        return prev

    # Streifen auf dem Rumpf: Reißverschluss, Knopfleiste, Tasche, Schürze, Gürtel
    def strip(self, angs, ys, off, slot, wf=None, drape=None, shade=1.0, sides=True, closed=False, thick=0.010, fn=None):
        drape = self.drape if drape is None else drape
        rows = []
        for y in ys:
            row = []
            for a in angs:
                q = body_point(self.B, min(y, 1.47), abs(a), off, drape)
                if fn:
                    q = fn(q, a, y)
                p = Vector((math.copysign(q.x, a) if a else 0.0, y, q.z))
                row.append(self.v(p, wf(p) if wf else (w_trunk(y) if y > 0.99 else w_lower(p)), shade, slot))
            rows.append(row)
        ref = Vector((0, sum(ys) / len(ys), -0.01))
        n = len(angs)
        for i in range(len(rows) - 1):
            for k in range(n if closed else n - 1):
                self.P.quad(rows[i][k], rows[i][(k + 1) % n], rows[i + 1][(k + 1) % n], rows[i + 1][k], ref)
        if sides and not self.far:
            loop = rows[0] + [r[-1] for r in rows[1:]] + list(reversed(rows[-1][:-1])) + [r[0] for r in reversed(rows[1:-1])]
            if closed:
                loops = [rows[0], rows[-1]]
            else:
                loops = [loop]
            for lp in loops:
                mid = sum((v.co for v in lp), Vector()) / len(lp)
                inner = []
                for v in lp:
                    d = Vector((v.co.x, 0, v.co.z + 0.01))
                    d = d.normalized() if d.length > 1e-5 else Vector((0, 0, 1))
                    inner.append(self.P.copy(v, v.co - d * thick, shade * 0.8, slot))
                m = len(lp)
                for i in range(m):
                    self.P.quad(lp[i], lp[(i + 1) % m], inner[(i + 1) % m], inner[i], mid if not closed else Vector((0, (rows[0][0].co.y + rows[-1][0].co.y) / 2, -0.01)))
        return rows


TORSO_YS = [1.32, 1.265, 1.21, 1.15, 1.09, 1.03, 0.98]
TORSO_YS_FAR = [1.28, 1.10, 0.99]
ARM_ST = [0.12, 0.18, 0.235, 0.274, 0.315, 0.37, 0.45, 0.53]
ARM_ST_FAR = [0.16, 0.255, 0.30, 0.53]


def ys_to(hem, far):
    base = TORSO_YS_FAR if far else TORSO_YS
    return [y for y in base if y > hem + 0.02] + [hem]


def stations_to(end, far, start=0.0):
    base = ARM_ST_FAR if far else ARM_ST
    return [s for s in base if start < s < end - 0.02] + [end]


# --- Haut ------------------------------------------------------------------------------------------------------------


def build_skin(P, B, top, legs, far):
    """top: 'long' (nur Hände und Hals), 'short' (Unterarme dazu), 'none' (Schultern und Brust frei).
    legs: 'long' (keine), 'knee' (ab Oberschenkel, Rock), 'short' (ab Mitte Oberschenkel, kurze Hose)."""
    S = Shell(P, B, "skin", 0.0, 0.0, far)
    if top == "none":
        k4, arms, k0, k1 = S.shoulders(neck=1.0)
        S.trunk(k4, [1.32, 1.26] if not far else [1.27])
        for s in "LR":
            S.arm(s, arms[s], stations_to(0.545, far), end_lip=False)
    else:
        # Brustbein, Schlüsselbein und Trapez: füllen den Ausschnitt
        k4, arms, k0, k1 = S.shoulders(arms=False, neck=1.0)
        if top == "short":
            for s in "LR":
                S.arm(s, None, stations_to(0.545, far, 0.10), end_lip=False)
        else:
            for s in "LR":
                S.arm(s, None, [0.45, 0.545], end_lip=False)
    # Hals: vom Ansatz in den Kopf, vorn Kehle, hinten Nacken
    order = S.names(S.C.neck())
    prev = k0
    nk = B["neck"]
    for y, rx, rf, rb, zc in ([(1.560, 0.056, 0.050, 0.055, -0.006), (1.615, 0.056, 0.050, 0.056, 0.004), (1.66, 0.052, 0.040, 0.050, 0.006)] if not far
                              else [(1.58, 0.056, 0.050, 0.055, -0.002), (1.66, 0.052, 0.040, 0.050, 0.006)]):
        r = {}
        for n, s in S.C.neck():
            a = math.radians({"S1": 90 if far else 72, "S2": 108}.get(n, S.C.ang.get(n, 0)))
            c = math.cos(a)
            p = Vector((rx * nk * math.sin(a), y - 0.012 * max(c, 0) + 0.008 * max(-c, 0), zc + (rf if c >= 0 else rb) * (0.5 + 0.5 * nk) * c))
            r[key(n, s)] = S.v(mirror(p, s), w_trunk(y), 0.90 if y < 1.59 else 0.72)
        S.band(prev, r, order, Vector((0, y - 0.02, 0.0)))
        prev = r
    if legs != "long":
        for s in "LR":
            S.leg(s, None, ([0.80, 0.72, 0.64, 0.585, 0.532, 0.48, 0.40, 0.32, 0.22, 0.14, 0.09] if legs == "knee" else [0.64, 0.585, 0.532, 0.48, 0.40, 0.32, 0.22, 0.14, 0.09])
                  if not far else ([0.80] if legs == "knee" else []) + [0.62, 0.53, 0.40, 0.09], lip=False)
    for s in "LR" if far else "":              # nah und mittel: people_hand.py
        build_hand(P, s, far, 0.90 + 0.10 * B["arm"] if B["arm"] >= 1 else 0.80 + 0.20 * B["arm"])


def build_hand(P, side, far, k=1.0):
    """Hand in der Ruhelage (Finger nach außen, Handfläche nach unten); Finger hängen an ihren eigenen Knochen."""
    sg = 1 if side == "L" else -1
    R = Rig.rest
    hb = "DEF-hand." + side
    W = R[hb]

    def at(x, y, z):
        return Vector((W.x + sg * x * k, W.y + y * k, W.z + z * k))

    def ring(pts, w, shade=1.0):
        return [P.vert(p, w, "skin", shade, rest=True) for p in pts]

    def tube(rows, cap=True, ref=None):
        for i in range(len(rows) - 1):
            a, b = rows[i], rows[i + 1]
            n = len(a)
            c = sum((v.co for v in a + b), Vector()) / (2 * n)
            for j in range(n):
                P.quad(a[j], a[(j + 1) % n], b[(j + 1) % n], b[j], c)
        if cap:
            e = rows[-1]
            c = sum((v.co for v in rows[-2]), Vector()) / len(rows[-2])
            if len(e) == 4:
                P.quad(e[0], e[1], e[2], e[3], c)
            else:
                m = P.vert(sum((v.co for v in e), Vector()) / len(e), {hb: 1.0}, "skin", 1.0, rest=True)
                for j in range(len(e)):
                    P.tri(e[j], e[(j + 1) % len(e)], m, c)

    def quad_at(x, y, z, hy, hz):
        return [at(x, y + hy, z + hz), at(x, y + hy, z - hz), at(x, y - hy, z - hz), at(x, y - hy, z + hz)]

    def hexa(x, y, z, hy, hz):
        return [at(x, y + hy, z + hz * 0.55), at(x, y + hy, z - hz * 0.55), at(x, y + hy * 0.2, z - hz), at(x, y - hy, z - hz * 0.6),
                at(x, y - hy, z + hz * 0.6), at(x, y + hy * 0.1, z + hz)]

    hw = {hb: 1.0}
    if far:
        tube([ring(quad_at(0.0, 0, 0, 0.020, 0.027), hw), ring(quad_at(0.085, 0, 0.0, 0.015, 0.040), hw),
              ring(quad_at(0.170, -0.012, 0.0, 0.009, 0.030), {"DEF-f_middle.01." + side: 1.0})])
        return
    tube([ring(hexa(-0.004, 0, 0, 0.021, 0.028), hw), ring(hexa(0.035, 0.000, 0.004, 0.019, 0.036), hw),
          ring(hexa(0.088, 0.000, 0.000, 0.015, 0.042), hw)])
    # Finger: Zeige-, Mittel-, Ring- und kleiner Finger mit zwei Gliedern
    for name, z, ln, r in (("index", 0.030, 0.074, 0.0098), ("middle", 0.0095, 0.082, 0.0102), ("ring", -0.0110, 0.076, 0.0098), ("pinky", -0.0300, 0.060, 0.0085)):
        b1, b2 = "DEF-f_%s.01.%s" % (name, side), "DEF-f_%s.02.%s" % (name, side)
        x0 = 0.084 if name != "pinky" else 0.078
        tube([ring(quad_at(x0, 0.001, z * 0.98, r * 1.05, r), {hb: 0.55, b1: 0.45}),
              ring(quad_at(x0 + ln * 0.5, -0.002, z, r, r * 0.95), {b1: 0.5, b2: 0.5}),
              ring(quad_at(x0 + ln * 0.92, -0.006, z * 0.96, r * 0.80, r * 0.76), {b2: 1.0}),
              ring(quad_at(x0 + ln, -0.008, z * 0.95, r * 0.45, r * 0.45), {b2: 1.0})])
    t1, t2 = "DEF-thumb.01." + side, "DEF-thumb.02." + side
    tube([ring(quad_at(0.018, -0.006, 0.026, 0.014, 0.012), {hb: 0.8, t1: 0.2}), ring(quad_at(0.052, -0.014, 0.046, 0.0115, 0.0115), {t1: 0.7, hb: 0.3}),
          ring(quad_at(0.086, -0.020, 0.056, 0.0095, 0.0095), {t2: 1.0}), ring(quad_at(0.108, -0.023, 0.060, 0.0055, 0.0055), {t2: 1.0})])


# --- Oberteile -------------------------------------------------------------------------------------------------------


def neckband(S, k0, slot, tall, grow=0.0, shade=0.94, gap=None, lean=0.0):
    """Bündchen oder Kragen: steht vom Halsausschnitt nach oben und schließt nach innen."""
    order = S.names(S.C.neck())
    seq = order if not gap else ["EL"] + order[1:] + ["ER"]
    up, inn = {}, {}
    base = {}
    c = Vector((0, 1.53, -0.008))
    for n in seq:
        v = k0[n]
        d = Vector((v.co.x, 0, v.co.z - c.z))
        d = d.normalized() if d.length > 1e-5 else Vector((0, 0, 1))
        base[n] = S.P.copy(v, v.co + d * 0.003 - Vector((0, 0.005, 0)), shade * 0.9, slot)
        up[n] = S.P.copy(v, v.co + d * (grow + lean) + Vector((0, tall, 0)), shade, slot)
        inn[n] = S.P.copy(v, v.co.lerp(Vector((c.x, v.co.y, c.z)), 0.14) + d * (grow + lean) * 0.5 + Vector((0, tall * 0.25, 0)), shade * 0.5, slot)
    S.band(base, up, seq, c, closed=not gap)
    S.band(up, inn, seq, c + Vector((0, -0.3, 0)), closed=not gap)
    return up


def cuff(S, side, s0, s1, off, slot, shade=0.92):
    if S.far:
        return
    S.arm(side, None, [s0, s1], off, slot, shade=shade)


def hem_band(S, y0, y1, off, slot, drape=None, gap=None, wf=None, shade=0.92):
    order = S.names(S.C.torso())
    a = S.torso_ring(y1, off=off, drape=drape, slot=slot, gap=gap, wf=wf, shade=shade)
    b = S.torso_ring(y0, off=off - 0.003, drape=drape, slot=slot, gap=gap, wf=wf, shade=shade)
    S.band_gap(a, b, order, Vector((0, (y0 + y1) / 2, -0.02)), gap)
    if not gap:
        S.lip(b, order, Vector((0, y0, -0.02)), slot=slot)
    return b


def loose(o0, o1):
    """Ärmelweite: oben o0, am Unterarm o1 (Stoff fällt weiter als der Arm)."""
    return lambda s: o0 + (o1 - o0) * smooth(0.10, 0.36, s)


def build_top(P, kind, B, far, under=False):
    """`under`: nur die Vorderseite, für alles, was unter einer offenen Jacke steckt."""
    spec = {
        "tee": dict(off=0.010, sl=0.014, drape=0.92, hem=0.925, end=0.185, neck=1.16, drop=0.012),
        "sweater": dict(off=0.016, sl=0.015, drape=0.88, hem=0.93, end=0.515, neck=1.06, drop=0.0),
        "hoodie": dict(off=0.024, sl=0.022, drape=0.9, hem=0.92, end=0.515, neck=1.10, drop=0.0),
        "bomber": dict(off=0.027, sl=0.026, drape=0.75, hem=0.95, end=0.510, neck=1.08, drop=0.0),
        "coat": dict(off=0.030, sl=0.026, drape=0.65, hem=0.60, end=0.525, neck=1.12, drop=0.02),
        "vest": dict(off=0.013, sl=0.014, drape=0.3, hem=0.94, end=0.525, neck=1.05, drop=0.0),
        "police": dict(off=0.014, sl=0.016, drape=0.35, hem=0.965, end=0.522, neck=1.05, drop=0.0),
        "shirt": dict(off=0.012, sl=0.015, drape=0.88, hem=0.922, end=0.522, neck=1.05, drop=0.006),
        "tank": dict(off=0.011, sl=0.0, drape=0.8, hem=0.93, end=0.0, neck=1.32, drop=0.045),
    }[kind]
    S = Shell(P, B, "top", spec["off"], spec["drape"], far, spec["sl"], over=True)
    if under:
        ys = [1.46, 1.41, 1.36] + ys_to(max(spec["hem"], 0.92), far)
        S.strip([-56, -27, 0, 27, 56], ys if not far else [1.46, 1.36, 1.1, max(spec["hem"], 0.92)], min(spec["off"], 0.018), "top", sides=False)
        rx = body_section(B, 1.535)
        S2 = Shell(P, B, "top", min(spec["off"], 0.016), 0.0, far)
        k4, arms, k0, k1 = S2.shoulders(arms=False, neck=spec["neck"], neck_drop=spec["drop"])
        if not far:
            neckband(S2, k0, "top2" if kind != "hoodie" else "top", 0.022 if kind != "shirt" else 0.036, lean=0.004)
        return
    sleeveless = kind == "tank"
    k4, arms, k0, k1 = S.shoulders(arms=not sleeveless, neck=spec["neck"], neck_drop=spec["drop"], back_drop=0.02 if sleeveless else None)
    order = S.names(S.C.torso())
    hem = spec["hem"]
    band = kind in ("sweater", "hoodie", "bomber")
    if kind == "coat":
        ys = ([1.32, 1.265, 1.21, 1.15, 1.09, 1.03, 0.97, 0.90, 0.80, 0.70, 0.60] if not far else [1.28, 1.10, 0.95, 0.60])
        order = S.names(S.C.skirt())
        last = S.trunk(k4, ys, split=0.96, wf=lambda p: w_skirt(p) if p.y < 0.99 else S.trunk_w(p, "F0", "L"),
                       grow=coat_grow)
    else:
        ys = ys_to(hem + (0.035 if band and not far else 0.0), far)
        # ohne Bund fällt der Saum lose über Hosenbund und Gesäßtaschen
        last = S.trunk(k4, ys, grow=(lambda y: 0.0) if band else (lambda y: 0.006 * bump(0.99, 0.035, y) - 0.001 * (1 - smooth(0.93, 0.97, y))))
    if band and not far:
        hem_band(S, hem - 0.012, hem + 0.037, spec["off"] - 0.006, "top2", drape=spec["drape"] * 0.75)
        S.lip(last, order, Vector((0, hem, -0.02)), k=0.15)
    else:
        S.lip(last, order, Vector((0, hem, -0.02)), k=0.25 if kind != "coat" else 0.4)
    if not sleeveless:
        end = spec["end"]
        for s in "LR":
            if kind == "tee":
                S.arm(s, arms[s], [0.12, end] if not far else [end], lambda q: spec["sl"] + 0.010 * smooth(0.08, 0.18, q))
            else:
                w = {"sweater": loose(0.015, 0.014), "hoodie": loose(0.022, 0.021), "bomber": loose(0.026, 0.026), "coat": loose(0.026, 0.024)}.get(kind, loose(spec["sl"], 0.013))
                S.arm(s, arms[s], stations_to(end - (0.03 if not far else 0.0), far), w)
                cuff(S, s, end - 0.034, end, 0.011 if band else 0.016, "top2" if band or kind in ("coat", "shirt") else "top")
    if far:
        if kind in ("coat", "police", "hoodie", "shirt"):
            neckband(S, k0, "top2" if kind == "coat" else "top", 0.03)
        if kind == "vest":
            V = Shell(P, B, "top2", 0.030, 0.45, far)
            v4, _, v0, _ = V.shoulders(arms=False, neck=1.35, neck_drop=0.06)
            V.trunk(v4, ys_to(0.95, far))
        if kind == "police":
            S.strip([0, 50, 91, 131, 180, -131, -91, -50], [1.005, 0.955], 0.026, "top2", closed=True, sides=False)
        return
    # Kragen und Zierde
    if kind in ("tee", "sweater"):
        neckband(S, k0, "top2" if kind == "sweater" else "top", 0.011 if kind == "tee" else 0.030, lean=-0.004)
    elif kind == "tank":
        neckband(S, k0, "top2", 0.005, lean=-0.002)
        # Armausschnitt: schmaler Saum
    elif kind == "hoodie":
        neckband(S, k0, "top", 0.022, lean=0.004)
        build_hood(S)
        # Kängurutasche und Kordeln
        S.strip([-46, -27, 0, 27, 46], [1.10, 1.04, 0.975], spec["off"] + 0.007, "top", shade=0.93, thick=0.012)
        for sg in (1, -1):
            P.cord([Vector((sg * 0.030, 1.505, S_front(S, 1.50) + 0.006)), Vector((sg * 0.034, 1.44, S_front(S, 1.44) + 0.007)), Vector((sg * 0.036, 1.36, S_front(S, 1.36) + 0.008))],
                   0.0035, w_trunk, "top2")
    elif kind == "bomber":
        neckband(S, k0, "top2", 0.038, lean=0.002)
        S.strip([-2.6, 2.6], [1.50, 1.44, 1.37, 1.30, 1.21, 1.12, 1.03, 0.955], spec["off"] + 0.004, "metal", shade=0.8, thick=0.006, drape=spec["drape"])
        for sg in (1, -1):
            S.strip([sg * 34, sg * 44], [1.13, 1.03], spec["off"] + 0.005, "top2", shade=0.85, thick=0.006)
    elif kind == "coat":
        neckband(S, k0, "top2", 0.050, lean=0.014)
        lapels(S, "top2", 1.30, 0.030)
        S.strip([1.0, 6.0], [1.28, 1.2, 1.1, 1.0, 0.9, 0.78, 0.62], spec["off"] + 0.008, "top", shade=0.80, thick=0.010, wf=lambda p: w_skirt(p) if p.y < 0.99 else w_trunk(p.y),
                fn=lambda q, a, y: q + Vector((0, 0, coat_grow(y))))
        for y in (1.24, 1.13, 1.02):
            P.box((0.034, y, body_point(B, y, 12, spec["off"], spec["drape"]).z + 0.008), (0.018, 0.018, 0.008), w_trunk(y), "top2", shade=0.7)
        for sg in (1, -1):
            S.strip([sg * 36, sg * 62], [0.965, 0.915], spec["off"] + 0.022, "top", shade=0.88, thick=0.010, wf=w_skirt)
    elif kind in ("shirt", "vest"):
        shirt_collar(S, k0, "top2" if kind == "shirt" else "top")
        S.strip([-4.0, 4.0], [1.50, 1.44, 1.37, 1.30, 1.21, 1.12, 1.03, hem + 0.012], spec["off"] + 0.004, "top" if kind == "vest" else "top2", shade=0.92, thick=0.005)
        if kind == "shirt":
            S.strip([24, 48], [1.345, 1.28], spec["off"] + 0.005, "top", shade=0.90, thick=0.006)
        else:
            V = Shell(P, B, "top2", 0.030, 0.45, far)
            v4, _, v0, _ = V.shoulders(arms=False, neck=1.35, neck_drop=0.075)
            vl = V.trunk(v4, ys_to(0.945, far))
            V.lip(vl, order, Vector((0, 0.945, -0.02)))
            for y in (1.26, 1.18, 1.10, 1.02):
                P.box((0.0, y, body_point(B, y, 0, 0.030, 0.45).z + 0.002), (0.014, 0.014, 0.008), w_trunk(y), "metal", shade=0.9)
    elif kind == "police":
        shirt_collar(S, k0, "top")
        S.strip([-3.0, 3.0], [1.50, 1.44, 1.37, 1.30, 1.21, 1.12, 1.02], spec["off"] + 0.004, "top", shade=0.86, thick=0.005)
        a_all = [0, 27, 56, 80, 103, 126, 153, 180, -153, -126, -103, -80, -56, -27]
        S.strip(a_all, [1.008, 0.955], 0.027, "top2", closed=True, shade=0.95)
        P.box((0, 0.982, body_point(B, 0.982, 0, 0.027).z + 0.004), (0.045, 0.034, 0.010), w_trunk(0.982), "metal", shade=0.9)
        for sg in (1, -1):
            S.strip([sg * 20, sg * 46], [1.335, 1.265], spec["off"] + 0.006, "top", shade=0.90, thick=0.007)
            S.strip([sg * 19, sg * 47], [1.340, 1.322], spec["off"] + 0.010, "top2", shade=0.95, thick=0.008)
            # Schulterklappe folgt dem Trapezmuskel
            J = Rig.J["L"]
            pts = []
            for x, y, dz in ((0.112, 1.500, 0.022), (0.112, 1.501, -0.022), (0.190, 1.488, 0.022), (0.190, 1.489, -0.022)):
                pts.append(P.vert(Vector((sg * x, y + B["trap"] * (1 if x < 0.15 else 0) + 0.009 + 0.010 * (B["delt"] - 1), J.z * (0.75 if x < 0.15 else 1.0) + dz)),
                                  {"DEF-spine.003": 0.3, "DEF-shoulder." + ("L" if sg > 0 else "R"): 0.7}, "top2", 0.95))
            P.quad(pts[0], pts[1], pts[3], pts[2], Vector((sg * 0.15, 1.0, J.z)))


def S_front(S, y):
    return body_point(S.B, y, 0, S.off, S.drape).z


def shirt_collar(S, k0, slot):
    """Hemdkragen: Steg um den Hals, umgeschlagene Kragenblätter mit zwei Ecken vorn."""
    P = S.P
    order = S.names(S.C.neck())
    c = Vector((0, 1.53, -0.008))
    stand, fold = {}, {}
    for n in order:
        v = k0[n]
        d = Vector((v.co.x, 0, v.co.z - c.z)).normalized() if Vector((v.co.x, 0, v.co.z - c.z)).length > 1e-5 else Vector((0, 0, 1))
        stand[n] = P.copy(v, v.co - d * 0.001 + Vector((0, 0.034, 0)), 0.9, slot)
        front = max(d.z, 0.0)
        fold[n] = P.copy(v, v.co + d * 0.014 + Vector((0, 0.002 - 0.014 * front, 0)), 1.0, slot)
    # vorn klafft der Kragen: F0 fehlt im Umschlag, dafür zwei Spitzen
    seq = order[1:]
    S.band(stand, fold, seq, c, closed=False)
    b = {n: P.copy(k0[n], k0[n].co, 0.8, slot) for n in order}
    S.band(b, stand, order, c)
    first = "F1" if not S.far else "F2"
    for s in "LR":
        sg = 1 if s == "L" else -1
        a, f = stand[first + s], fold[first + s]
        mid = stand["F0"]
        zt = S_front(S, 1.475) + 0.010
        tip = P.vert(Vector((sg * 0.030, 1.468, zt)), w_trunk(1.47), slot, 1.0)
        near = P.vert(Vector((sg * 0.008, 1.525, mid.co.z + 0.006)), w_trunk(1.52), slot, 0.95)
        P.quad(a, near, tip, f, Vector((0, 1.50, -0.05)))


def coat_grow(y):
    """Der Mantel fällt unter der Hüfte weiter und lässt vorn Platz für den Oberschenkel."""
    return 0.022 * (1 - smooth(0.6, 0.95, y)) + 0.032 * math.exp(-((y - 0.79) / 0.10) ** 2)


def lapels(S, slot, ybottom, z_off):
    """Revers: zwei Dreiecke, die vom Kragen zur Schließkante laufen."""
    P, B = S.P, S.B
    for sg in (1, -1):
        w = w_trunk(1.40)
        top_in = body_point(B, 1.50, 12, S.off + 0.013)
        top_out = body_point(B, 1.475, 34, S.off + 0.016)
        notch = body_point(B, 1.425, 40, S.off + 0.020, S.drape)
        low = body_point(B, ybottom, 3, S.off + 0.013, S.drape)
        vs = [P.vert(Vector((sg * p.x, p.y, p.z + e)), w, slot, s) for p, s, e in ((top_in, 0.9, 0.0), (top_out, 1.0, 0.0), (notch, 1.0, 0.004), (low, 0.95, 0.0))]
        ref = Vector((0, 1.40, -0.1))
        P.tri(vs[0], vs[1], vs[2], ref)
        P.tri(vs[0], vs[2], vs[3], ref)


def build_hood(S, slot="top"):
    """Kapuze im Nacken: ein weicher Wulst, der hinten herunterhängt und vorn am Schlüsselbein ausläuft."""
    P = S.P
    n = 9
    rows = []
    prof = [(0.0, 0.0), (0.030, 0.030), (0.060, 0.016), (0.072, -0.030), (0.050, -0.085), (0.010, -0.110)]
    B = S.B
    nk = 0.5 + 0.5 * B["neck"]
    for i in range(n):
        a = math.radians(-128 + 256 * i / (n - 1))      # 0 = Nacken
        back = 0.5 + 0.5 * math.cos(a)
        size = 0.30 + 0.70 * back ** 0.8
        cx = Vector((math.sin(a), 0, -math.cos(a)))
        base = Vector((0.074 * nk * cx.x, 1.535 - 0.030 * (1 - back), -0.010 + 0.070 * nk * cx.z))
        row = []
        for r, h in prof:
            q = base + cx * (r * size) + Vector((0, h * size * (1.25 if h < 0 else 1.0), 0))
            row.append(P.vert(q, mix(w_trunk(1.45), {"DEF-neck": 1.0}, 0.2 if h > -0.02 else 0.0), slot, 0.80 if r < 0.01 else 0.97))
        rows.append(row)
    for i in range(n - 1):
        for k in range(len(prof) - 1):
            mid = (rows[i][0].co + rows[i][5].co + rows[i + 1][0].co + rows[i + 1][5].co) / 4
            P.quad(rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k], mid)


# --- Hosen und Röcke ---------------------------------------------------------------------------------------------------

LEG_YS = [0.80, 0.72, 0.64, 0.585, 0.532, 0.48, 0.40, 0.32, 0.22, 0.14]
LEG_YS_FAR = [0.74, 0.585, 0.48, 0.32]


def build_bottom(P, kind, B, far):
    spec = {
        "jeans": dict(off=0.008, fall=0.45, end=0.055, hem=0.004),
        "trousers": dict(off=0.010, fall=0.75, end=0.050, hem=0.004),
        "joggers": dict(off=0.017, fall=0.65, end=0.100, hem=0.0),
        "cargo": dict(off=0.016, fall=0.80, end=0.055, hem=0.004),
        "leggings": dict(off=0.003, fall=0.0, end=0.100, hem=0.0),
        "shorts": dict(off=0.016, fall=0.6, end=0.560, hem=0.012),
        "skirt": None,
    }[kind]
    if kind == "skirt":
        S = Shell(P, B, "bottom", 0.007, 0.0, far)
        ys = [1.03, 0.98, 0.93, 0.87, 0.78, 0.68, 0.60] if not far else [1.02, 0.90, 0.60]
        order = S.names(S.C.skirt())
        prev = None
        for y in ys:
            r = {}
            for n, s in S.C.skirt():
                ang = S.C.ang[n]
                p = body_point(B, max(y, 0.90), ang, 0.007)
                g = 0.012 + 0.042 * (1 - smooth(0.56, 0.90, y)) + 0.026 * bump(0.78, 0.07, y) if y < 0.95 else 0.0
                a = math.radians(ang)
                p = Vector((p.x + math.sin(a) * g, y, p.z + math.cos(a) * g * 0.9))
                p = mirror(p, s)
                r[key(n, s)] = S.v(p, w_skirt(p), 1.0 if y > 0.7 else 0.96)
            if prev:
                S.band(prev, r, order, Vector((0, y, -0.02)))
            prev = r
        S.lip(prev, order, Vector((0, 0.60, -0.02)), k=0.45, up=0.03)
        if not far:
            hem_band(S, 0.995, 1.035, 0.011, "bottom2", drape=0.0)
        return
    S = Shell(P, B, "bottom", spec["off"], 0.0, far)
    legs = S.pelvis([1.03, 0.98, 0.918] if not far else [1.02, 0.93])
    end = spec["end"]
    for s in "LR":
        ys = [y for y in (LEG_YS_FAR if far else LEG_YS) if y > end + 0.03] + [end]
        cuffed = kind in ("joggers",) and not far
        if cuffed:
            ys[-1] = 0.125
        hem = (lambda y: spec["hem"] * (1 - smooth(end, end + 0.12, y))) if spec["hem"] else None
        fall = spec["fall"]
        S.leg(s, legs[s], ys, fall=fall, hem=hem)
        if cuffed:
            S.leg(s, None, [0.135, 0.085], off=0.010, slot="bottom2", fall=0.0, shade=0.92)
        if kind == "jeans" and not far:
            S.leg(s, None, [end + 0.028, end - 0.002], off=0.0125, slot="bottom2", fall=fall, shade=0.95, hem=hem)
        if kind == "cargo" and not far:
            cargo_pocket(S, s, fall)
    if not far:
        order = S.names(S.C.torso())
        a = S.torso_ring(1.034, off=min(spec["off"], 0.007) + 0.003, drape=0.0, slot="bottom2", shade=0.95)
        b = S.torso_ring(0.998, off=min(spec["off"], 0.007) + 0.003, drape=0.0, slot="bottom2", shade=0.95)
        S.band(a, b, order, Vector((0, 1.015, -0.02)))
        if kind in ("jeans", "trousers", "cargo", "shorts"):
            # Gesäßtaschen
            for sg in (1, -1):
                S.strip([sg * 140, sg * 162], [0.955, 0.90], spec["off"] + 0.002, "bottom2" if kind == "jeans" else "bottom", shade=0.9, sides=False, wf=w_lower)


def cargo_pocket(S, side, fall):
    P = S.P
    ys = (0.76, 0.62)
    cols = ("F2", "I1", "I2", "B2")
    rows, inner = [], []
    for y in ys:
        rows.append([S.v(leg_point(S.B, c, y, side, S.far, S.off + 0.018, fall), w_leg(y, side), 0.95, "bottom2") for c in cols])
        inner.append([S.v(leg_point(S.B, c, y, side, S.far, S.off - 0.002, fall), w_leg(y, side), 0.7, "bottom2") for c in cols])
    ref = mirror(Vector((0.089, 0.69, 0)), side)
    for k in range(3):
        P.quad(rows[0][k], rows[0][k + 1], rows[1][k + 1], rows[1][k], ref)
        P.quad(rows[0][k], rows[0][k + 1], inner[0][k + 1], inner[0][k], ref)
        P.quad(rows[1][k], rows[1][k + 1], inner[1][k + 1], inner[1][k], ref + Vector((0, 0.0, 0)))
    for k in (0, 3):
        P.quad(rows[0][k], rows[1][k], inner[1][k], inner[0][k], ref)


# --- Ebenen über dem Oberteil ----------------------------------------------------------------------------------------------


def build_layer(P, kind, B, far):
    if kind in ("jacket", "puffer"):
        puffy = kind == "puffer"
        off = 0.042 if not puffy else 0.048
        dr = 0.85
        gap = (13 if not puffy else 8)
        S = Shell(P, B, "layer", off, dr, far, 0.036 if not puffy else 0.044)
        hem = 0.90 if not puffy else 0.925
        k4, arms, k0, k1 = S.shoulders(neck=1.20, neck_drop=0.012, gap=gap)
        if puffy and not far:
            ys = []
            grow = {}
            y = 1.345
            i = 0
            while y > hem + 0.02:
                ys.append(y)
                grow[round(y, 4)] = 0.006 if i % 2 == 0 else -0.007
                y -= 0.038 if i % 2 == 0 else 0.034
                i += 1
            ys.append(hem)
            grow[round(hem, 4)] = -0.007
            last = S.trunk(k4, ys, gap=gap, grow=lambda q: grow[round(q, 4)], shade=lambda q: 1.0 if grow[round(q, 4)] > 0 else 0.80)
        else:
            last = S.trunk(k4, ys_to(hem, far), gap=gap)
        order = ["EL"] + S.names(S.C.torso())[1:] + ["ER"]
        S.lip(last, order, Vector((0, hem, -0.02)), k=0.28, closed=False)
        for s in "LR":
            if puffy and not far:
                st, i, q = [], 0, 0.115
                while q < 0.48:
                    st.append(q)
                    q += 0.036
                    i += 1
                S.arm(s, arms[s], st + [0.49], lambda q: 0.043 + (0.005 if int(round((q - 0.115) / 0.036)) % 2 == 0 else -0.005))
            else:
                S.arm(s, arms[s], stations_to(0.50, far), loose(0.036, 0.032) if not puffy else 0.042)
            if not far:
                cuff(S, s, 0.485, 0.520, 0.022 if not puffy else 0.024, "layer2")
        if far:
            neckband(S, k0, "layer2", 0.045, gap=gap, lean=0.010)
            return
        neckband(S, k0, "layer2", 0.045 if not puffy else 0.068, gap=gap, lean=0.012 if not puffy else 0.004)
        # Kante der Öffnung: nach innen umgeschlagenes Futter mit Reißverschluss
        edge_ys = [1.495, 1.45, 1.40, 1.33, 1.24, 1.15, 1.06, 0.98, hem]
        for sg in (1, -1):
            S.strip([sg * (gap - 1.5), sg * (gap + 2.5)], edge_ys, off + 0.004, "layer2", shade=0.92, thick=0.026, drape=dr)
        if not puffy:
            for sg in (1, -1):
                S.strip([sg * 30, sg * 40], [1.10, 0.99], off + 0.005, "layer2", shade=0.85, thick=0.006)
            S.strip([-22, 0, 22], [1.0], off, "layer") if False else None
            a_back = [56, 80, 103, 126, 153, 180, -153, -126, -103, -80, -56]
            S.strip(a_back, [hem + 0.045, hem - 0.004], off + 0.003, "layer2", shade=0.95, sides=False)
    elif kind == "apron":
        S = Shell(P, B, "layer", 0.028, 0.75, far)
        zz = lambda y: 0.014 * (1 - smooth(0.6, 1.0, y))
        # unter der Hüfte hält der Latz Abstand zum Oberschenkel (wie der Mantel), sonst kommt das Hosenbein beim Stehen durch

        def fn(q, a, y):
            g = zz(y) + (coat_grow(y) + 0.010 if y < 1.0 else 0.0)
            return q + Vector((math.sin(math.radians(a)) * g * 0.6, 0, math.cos(math.radians(a)) * g))
        S.strip([-40, -20, 0, 20, 40], [1.36, 1.28, 1.18, 1.06], 0.028, "layer", fn=fn, thick=0.006)
        S.strip([-72, -40, 0, 40, 72], [1.06, 0.96, 0.86, 0.74, 0.62], 0.029, "layer", fn=fn, wf=w_skirt, thick=0.006)
        if far:
            return
        a_all = [0, 27, 56, 80, 103, 126, 153, 180, -153, -126, -103, -80, -56, -27]
        S.strip(a_all, [1.070, 1.040], 0.034, "layer2", closed=True, shade=0.95)
        S.strip([-22, 0, 22], [0.96, 0.86], 0.040, "layer2", shade=0.95, wf=w_skirt, thick=0.008, fn=fn)
        for sg in (1, -1):
            P.cord([body_pt(B, 1.355, sg * 36, 0.030), body_pt(B, 1.43, sg * 38, 0.026), body_pt(B, 1.49, sg * 50, 0.024), Vector((sg * 0.080, 1.535, -0.03)), Vector((sg * 0.03, 1.545, -0.088))],
                   0.007, w_trunk, "layer2", flat=0.4)
    elif kind == "hivis":
        S = Shell(P, B, "layer", 0.040, 0.75, far)
        k4, _, k0, k1 = S.shoulders(arms=False, neck=1.38, neck_drop=0.05)
        order = S.names(S.C.torso())
        last = S.trunk(k4, ys_to(0.90, far))
        S.lip(last, order, Vector((0, 0.9, -0.02)))
        a_all = [0, 27, 56, 80, 103, 126, 153, 180, -153, -126, -103, -80, -56, -27] if not far else [0, 50, 91, 131, 180, -131, -91, -50]
        for y in (1.20, 1.03) if not far else (1.12,):
            S.strip(a_all, [y + 0.026, y - 0.026], 0.0435, "layer2", closed=True, sides=False)
        for sg in (1, -1):
            for a in (36, 146) if not far else ():
                S.strip([sg * (a - 9), sg * (a + 9)], [1.465, 1.43, 1.37, 1.30, 1.226] if not far else [1.465, 1.37, 1.226], 0.0435, "layer2", sides=False)
        if not far:
            S.strip([-2.2, 2.2], [1.42, 1.32, 1.2, 1.1, 1.0, 0.905], 0.045, "metal", shade=0.85, thick=0.006)


def body_pt(B, y, a, off, drape=0.75):
    a = (a + 180.0) % 360.0 - 180.0
    q = body_point(B, y, abs(a), off, drape)
    return Vector((math.copysign(q.x, a), q.y, q.z))


# --- Zubehör am Körper ---------------------------------------------------------------------------------------------------


def build_acc(P, kind, B, far):
    if kind == "scarf":
        n = 12
        rows = []
        for i in range(n):
            a = 2 * math.pi * i / n
            c = Vector((math.sin(a), 0, math.cos(a)))
            base = Vector((0.074 * c.x, 1.530 - 0.012 * c.z, -0.006 + 0.070 * c.z))
            row = []
            for r, h in ((0.0, -0.022), (0.026, -0.020), (0.034, 0.008), (0.020, 0.034), (0.0, 0.030)):
                row.append(P.vert(base + c * r + Vector((0, h, 0)), {"DEF-spine.003": 0.55, "DEF-neck": 0.45}, "acc", 0.9 if r < 0.01 else 1.0))
            rows.append(row)
        for i in range(n):
            j = (i + 1) % n
            mid = (rows[i][0].co + rows[i][4].co + rows[j][0].co + rows[j][4].co) / 4
            for k in range(4):
                P.quad(rows[i][k], rows[i][k + 1], rows[j][k + 1], rows[j][k], mid)
        S = Shell(P, B, "acc2", 0.044, 0.45, far)
        S.strip([10, 30], [1.50, 1.42, 1.33, 1.22, 1.14], 0.044, "acc2", thick=0.014)
    elif kind == "backpack":
        zb = -0.135
        prof = [(0.99, 0.115, 0.045), (1.02, 0.135, 0.085), (1.15, 0.145, 0.105), (1.32, 0.138, 0.095), (1.42, 0.115, 0.070), (1.455, 0.070, 0.035)]
        ang = [-90, -62, -25, 25, 62, 90]
        if far:
            prof = [prof[0], prof[2], prof[4]]
            ang = [-90, -40, 40, 90]
        rows = []
        for y, w, d in prof:
            row = []
            for a in ang:
                r = math.radians(a)
                row.append(P.vert(Vector((w * spow(math.sin(r), 0.7), y, zb - d * spow(math.cos(r), 0.7))), w_trunk(min(max(y, 1.10), 1.44)), "acc", 0.86 + 0.14 * smooth(1.0, 1.3, y)))
            rows.append(row)
        for i in range(len(rows) - 1):
            for k in range(len(ang) - 1):
                P.quad(rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k], Vector((0, 1.2, zb)))
        for row, up in ((rows[0], -1), (rows[-1], 1)):
            m = P.vert(Vector((0, row[0].co.y, zb)), w_trunk(min(max(row[0].co.y, 1.10), 1.44)), "acc", 0.85)
            for k in range(len(ang) - 1):
                P.tri(row[k], row[k + 1], m, Vector((0, 1.2, zb)))
        if far:
            return
        # Vortasche
        f = []
        for y in (1.03, 1.19):
            f.append([P.vert(Vector((x, y, zb - z)), w_trunk(max(y, 1.10)), "acc2", 0.95) for x, z in ((-0.10, 0.082), (-0.075, 0.130), (0.075, 0.130), (0.10, 0.082))])
        for k in range(3):
            P.quad(f[0][k], f[0][k + 1], f[1][k + 1], f[1][k], Vector((0, 1.11, zb)))
        for row in f:
            P.quad(row[0], row[1], row[2], row[3], Vector((0, 1.11, zb)))
        for sg in (1, -1):
            # Träger: über die Schulter, vorn herunter und unter dem Arm zurück
            path = [Vector((sg * 0.075, 1.45, -0.135)), Vector((sg * 0.090, 1.535, -0.060)), Vector((sg * 0.098, 1.530, 0.010))]
            path += [body_pt(B, y, sg * a, 0.047) for y, a in ((1.44, 48), (1.34, 50), (1.23, 56), (1.12, 72))]
            path += [body_pt(B, 1.05, sg * 105, 0.047), Vector((sg * 0.12, 1.03, -0.14))]
            P.cord(path, 0.021, w_trunk, "acc2", flat=0.30)
    elif kind == "satchel":
        def run(keys, n):
            ks = [i / (n - 1) * (len(keys) - 1) for i in range(n)]
            return [body_pt(B, float(np.interp(k, range(len(keys)), [q[0] for q in keys])), float(np.interp(k, range(len(keys)), [q[1] for q in keys])), 0.048) for k in ks]

        path = run([(1.00, 78), (1.16, 40), (1.30, 6), (1.44, -34)], 8 if not far else 4)
        path += [Vector((-0.098, 1.540, -0.005)), Vector((-0.088, 1.530, -0.095))]
        path += run([(1.44, -142), (1.30, -176), (1.16, -214), (1.00, -256)], 8 if not far else 4)
        P.cord(path, 0.017, w_trunk, "acc2", flat=0.30)
        hw = {"DEF-hips": 0.75, "DEF-thigh.L": 0.25}
        P.box((0.243, 0.90, -0.03), (0.075, 0.21, 0.27), hw, "acc", shade=0.93)
        P.box((0.286, 0.945, -0.03), (0.014, 0.12, 0.272), hw, "acc2", shade=0.98)
        P.box((0.296, 0.895, -0.03), (0.008, 0.024, 0.030), hw, "metal", shade=1.0)
