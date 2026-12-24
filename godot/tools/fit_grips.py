#!/usr/bin/env python3
"""Griffe der echten Hand (Stil `echt`) berechnen: Lage der Hand und alle 23 Gelenkwinkel gegen die sichtbare Oberfläche der Waffe.

Die alten Griffe schlossen die Finger um grobe Kästen; die Haut steckte bis zu 20 mm in der Waffe und die Gelenke standen, wie es gerade
kam. Hier wird alles zusammen gesucht (Gradienten mit JAX, mehrere Starts):
  - die Haut darf nicht in die sichtbare Oberfläche (und nicht in die andere Hand), 1,5 mm Druck sind erlaubt
  - Handteller, Ballen, Daumenbeuge und die Glieder der Finger sollen anliegen
  - Finger liegen nebeneinander, das Endglied beugt mit dem Mittelglied mit (rund 40 Grad im festen Griff), jedes Gelenk in seinen Grenzen
  - Kuppen mit Ziel (Zeigefinger am Abzug, Daumen) treffen es
Vorbereitung: `godot --headless --path godot --script tools/export_grips.gd -- --aus=<ordner>`; Pakete: numpy, scipy, jax[cpu], libigl.
Aufruf: `python3 tools/fit_grips.py <ordner> <griff> [<griff> …]`, Ergebnis je Griff als Zeile für `HandsBalance.REAL_GRIPS` und als `<griff>.fit.json`.
Reihenfolge bei zwei Händen: erst rechts, dann links (die Linke kennt die Haut der Rechten).
"""
import json, sys, os, functools
import numpy as np, jax, jax.numpy as jnp, igl
from scipy import ndimage
from scipy.spatial import cKDTree
jax.config.update("jax_enable_x64", False)

# Maßstab je Waffe für diese Hand (die Rohmaße sind echte Maße, die Hand ist 8 % größer als der Durchschnitt)
SCALE = {"pistol": 1.1, "revolver": 1.1, "smg": 1.1, "shotgun": 1.1, "knife": 1.12, "bat": 1.0, "crowbar": 1.1, "plank": 1.0, "broken_bottle": 1.15}
# je Griff: Waffe, Seite, Lage (x: Richtung zum kleinen Finger bzw. bei der Linken zum Daumen, z: Richtung zum Ellbogen), Ort der Handwurzel,
# Ziele der Kuppen (Raum der Waffe, Maßstab 1), Gewichte. Das sind Startwerte und Wünsche, den Rest findet die Rechnung.
G = {
    "pistol_r": dict(w="pistol", side=1, x=(0, -.97, .2), z=(.10, -.08, .99), o=(.03, .012, .085), index=(.001, .031, -.047), thumb=(-.026, .044, -.03), web=(0, .03, .022)),
    "revolver_r": dict(w="revolver", side=1, x=(0, -.97, .2), z=(-.10, -.08, .99), o=(.03, .012, .085), index=(.001, .031, -.051), thumb=(-.028, .044, -.02), web=(.004, .027, .022)),
    "revolver_l": dict(w="revolver", side=0, x=(0, .98, -.1), z=(-.30, -.08, .95), o=(-.055, -.02, .07), thumb=(-.03, .022, -.045), other="revolver_r", fingers_on_other=True),
    "smg_r": dict(w="smg", side=1, x=(0, -.97, .2), z=(-.10, -.08, .99), o=(.03, .012, .085), index=(.001, .031, -.044), thumb=(-.027, .034, -.025), web=(.004, .024, .022), skip=("Mag",)),
    "smg_l": dict(w="smg", side=0, x=(0, .98, .1), z=(-.30, -.12, .94), o=(-.045, .0, -.12), thumb=(-.024, .03, -.2), knuckles=.016),
    "shotgun_r": dict(w="shotgun", side=1, x=(0, -.95, .3), z=(-.10, -.08, .99), o=(.03, -.005, .09), index=(.001, .01, -.055), thumb=(-.024, .022, -.016), thumb_w=.02, web=(.004, .012, .034)),
    "shotgun_l": dict(w="shotgun", side=0, keep=True, thumb=(-.034, .035, -.34), arm=100.),
    "knife_r": dict(w="knife", side=1, keep=True, thumb_wrap=True), "bat_r": dict(w="bat", side=1, keep=True, thumb_wrap=True),
    "bat_l": dict(w="bat", side=0, keep=True, thumb_wrap=True), "crowbar_r": dict(w="crowbar", side=1, keep=True, thumb_wrap=True),
    "plank_r": dict(w="plank", side=1, keep=True, thumb_wrap=True), "plank_l": dict(w="plank", side=0, keep=True, thumb_wrap=True),
    "broken_bottle_r": dict(w="broken_bottle", side=1, keep=True, arm=4000., thumb_wrap=True),
}
MIR = np.array([-1.0, 1, 1])


def quat_mat(q):
    x, y, z, w = q
    return np.array([[1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w)], [2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w)], [2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)]])


class Hand:
    def __init__(s, d):
        V = np.array(d["verts"]); n = len(V); per = len(d["bones"]) // n
        B = np.array(d["bones"], int).reshape(n, per); W = np.array(d["weights"]).reshape(n, per)
        nb = len(d["rest"]); D = np.zeros((n, nb)); np.add.at(D, (np.arange(n)[:, None], B), W)
        s.V, s.D, s.I = V, D / D.sum(1, keepdims=True), np.array(d["index"], int).reshape(-1, 3)
        s.par = [r["parent"] for r in d["rest"]]; s.pos = np.array([r["pos"] for r in d["rest"]]); s.fix = np.array([quat_mat(r["fix"]) for r in d["rest"]])
        inv = np.array([r["inv"] for r in d["rest"]]); s.iR = inv[:, :3].transpose(0, 2, 1); s.iT = inv[:, 3]
        s.chain = [[int(b) for b in c["bones"]] for c in d["chains"]]; s.tip = np.array([c["tip"] for c in d["chains"]])
        s.gR = s.iR.transpose(0, 2, 1); s.gT = -np.einsum("bij,bj->bi", s.gR, s.iT)

    def bones(s, a):
        """Winkel (Grad, Aufbau wie `HandGrip`) → Drehung und Ort je Knochen im Raum der Hand."""
        r = jnp.deg2rad(a); I = jnp.eye(3); loc = [I] * len(s.par)
        def rx(t): c, k = jnp.cos(t), jnp.sin(t); return jnp.array([[1, 0, 0], [0, c, -k], [0, k, c]])
        def ry(t): c, k = jnp.cos(t), jnp.sin(t); return jnp.array([[c, 0, k], [0, 1, 0], [-k, 0, c]])
        def rz(t): c, k = jnp.cos(t), jnp.sin(t); return jnp.array([[c, -k, 0], [k, c, 0], [0, 0, 1]])
        for f in range(4):
            for j in range(3): loc[s.chain[f][j]] = (ry(r[12+f]) if j == 0 else I) @ rx(-r[f*3+j])
        for j in range(3): loc[s.chain[4][j]] = ry(r[19+j]) @ rx(-r[16+j]) @ (rz(r[22]) if j == 0 else I)
        R, T = [], []
        for b, p in enumerate(s.par):
            q = jnp.asarray(s.fix[b]) @ loc[b]
            if p < 0: R.append(q); T.append(jnp.asarray(s.pos[b]))
            else: R.append(R[p] @ q); T.append(T[p] + R[p] @ jnp.asarray(s.pos[b]))
        return jnp.stack(R), jnp.stack(T)

    def skin(s, R, T, V, D):
        M = jnp.einsum("bij,bjk->bik", R, s.iR); t = jnp.einsum("bij,bj->bi", R, s.iT) + T
        return jnp.einsum("vb,bij,vj->vi", D, M, V) + D @ t

    def joints(s, R, T):
        out = []
        for c in range(5):
            b = s.chain[c]; out.append(jnp.stack([T[b[0]], T[b[1]], T[b[2]], T[b[2]] + R[b[2]] @ s.tip[c]]))
        return jnp.stack(out)


class Field:
    """Abstandsfeld einer Oberfläche (innen negativ) auf einem Gitter, dazwischen linear."""
    def __init__(s, V, F, lo, hi, step=.002):
        s.lo = np.asarray(lo); n = np.ceil((np.asarray(hi) - s.lo) / step).astype(int) + 1; s.step = step
        ax = [s.lo[i] + step * np.arange(n[i]) for i in range(3)]
        P = np.stack(np.meshgrid(*ax, indexing="ij"), -1).reshape(-1, 3)
        F = np.asarray(F, np.int64); V = np.asfortranarray(V.astype(float))
        d = np.sqrt(np.maximum(igl.point_mesh_squared_distance(P, V, F)[0], 0)); w = igl.fast_winding_number(V, F, P)
        # Innen zählt der Weg bis ins Freie, nicht bis zur nächsten Fläche: Die Teile einer Waffe stecken ineinander, dazwischen liegen Flächen,
        # die niemand sieht. An ihnen gemessen steckte die Hand scheinbar nur 5 mm im Griff, in Wahrheit 20 (`tools/skin_probe.gd`).
        d = d.reshape(n); ins = np.abs(w).reshape(n) > .5; e = (ndimage.distance_transform_edt(ins) - .5) * step
        s.g = np.where(ins, -np.where(e < 1.6 * step, np.minimum(d, e + .5 * step), e), d).astype(np.float32)


def sample(g, lo, step, p):
    g = jnp.asarray(g); lo = jnp.asarray(lo, jnp.float32); q = (p - lo) / step; n = jnp.array(g.shape) - 1; c = jnp.clip(q, 0, n - 1e-3); i = jnp.floor(c).astype(int); f = c - i; out = 0.
    for a in (0, 1):
        for b in (0, 1):
            for e in (0, 1):
                w = (f[..., 0] if a else 1-f[..., 0]) * (f[..., 1] if b else 1-f[..., 1]) * (f[..., 2] if e else 1-f[..., 2])
                out = out + w * g[i[..., 0]+a, i[..., 1]+b, i[..., 2]+e]
    return out + jnp.sqrt(jnp.sum((q - c)**2, -1) + 1e-12) * step


def rot6(v):
    x = v[:3] / jnp.linalg.norm(v[:3]); z = v[3:] - x * jnp.dot(x, v[3:]); z = z / jnp.linalg.norm(z)
    return jnp.stack([x, jnp.cross(z, x), z], 1)


def thin(P, cell):
    _, i = np.unique(np.floor(P / cell).astype(int), axis=0, return_index=True); return np.sort(i)


# Grenzen der Gelenke (Grad): Finger je Glied, Spreizung, Daumen Beugen/Gieren/Rollen
LO = np.array([0, 5, 3]*4 + [-12]*4 + [-25, -15, -15, -45, -8, -8, -25.]); HI = np.array([88, 105, 62]*4 + [14]*4 + [70, 55, 70, 45, 8, 8, 45.])


def fit(folder, key, H, log=True):
    g = G[key]; w = json.load(open(f"{folder}/{g['w']}.json")); s = SCALE[g["w"]]; left = g["side"] == 0; mir = MIR if left else np.ones(3)
    tris = np.concatenate([np.array(p["tris"]).reshape(-1, 3) for p in w["parts"] if not any(k in p["name"] for k in g.get("skip", ()))]) * s * mir
    F = np.arange(len(tris)).reshape(-1, 3)
    old = w["grips"][key]; oxf = np.array(old["xf"]); so = 1.0
    if g.get("keep"): x0, z0 = oxf[0], oxf[2]; o0 = oxf[3] * so
    else: x0, z0, o0 = np.array(g["x"], float), np.array(g["z"], float), np.array(g["o"]) * s
    # Die Linke wird als rechte Hand am gespiegelten Gegenstand gerechnet: x dreht sich dabei um
    x0 = x0 * mir * (-1 if left else 1); z0 = z0 * mir; o0 = o0 * mir
    c = o0 - z0 / np.linalg.norm(z0) * .08; f1 = Field(tris, F, c - .16, c + .16)
    fields = [f1]
    if g.get("other"):
        r = json.load(open(f"{folder}/{g['other']}.fit.json")); fields.append(Field(np.array(r["skin"]) * mir, H.I, c - .16, c + .16))
    # Haut: Prüfpunkte, Kontaktflächen
    use = np.where((H.V[:, 2] < .02) & (H.D[:, 16:].sum(1) < .2))[0]; use = use[thin(H.V[use], .0045)]; Vs, Ds = H.V[use], H.D[use]
    top = H.D.argmax(1); pads = []
    for cc in range(5):
        for j in range(3):
            b = H.chain[cc][j]; loc = (H.V - H.gT[b]) @ H.gR[b]; L = np.linalg.norm((H.gT[H.chain[cc][j+1]] - H.gT[b]) if j < 2 else H.tip[cc])
            t = -loc[:, 2] / L; r = np.hypot(loc[:, 0], loc[:, 1]); m = (top == b) & (t > (.35 if j < 2 else .45)) & (t < (.8 if j < 2 else .85)) & (loc[:, 1] < -.7 * r); pads.append(np.where(m)[0])
    V = H.V; palmar = np.zeros(len(V), bool); n = np.zeros_like(V); fn = np.cross(V[H.I[:, 1]] - V[H.I[:, 0]], V[H.I[:, 2]] - V[H.I[:, 0]])
    for k in range(3): np.add.at(n, H.I[:, k], fn)
    if (n * (V - V.mean(0))).sum() < 0: n = -n
    n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12; palmar = n[:, 1] < -.5
    box = lambda x0, x1, z0, z1: np.where(palmar & (V[:, 0] > x0) & (V[:, 0] < x1) & (V[:, 2] < z0) & (V[:, 2] > z1))[0]
    pads += [box(-.04, -.012, -.072, -.092), box(.008, .04, -.072, -.092), box(.012, .045, -.02, -.055), box(-.03, 0, -.03, -.065)]     # Ballen unter Zeige-/Mittelfinger, unter Ring-/kleinem, Kleinfingerballen, Hohlhand
    web = np.where((V[:, 0] < -.035) & (V[:, 2] < -.045) & (V[:, 2] > -.075) & (n[:, 0] < -.3))[0]; pads.append(web)
    names = [f"{'ZMRKD'[q//3]}{q%3+1}" for q in range(15)] + ["Ballen Z", "Ballen K", "Kante", "Hohlhand", "Beuge"]
    pads = [p[thin(V[p], .003)] for p in pads]; pn = max(map(len, pads)); assert min(map(len, pads)) > 0, [len(p) for p in pads]
    PI = np.array([np.resize(p, pn) for p in pads]); PV, PD = V[PI.ravel()], H.D[PI.ravel()]
    wrap = bool(g.get("thumb_wrap")); idx = g.get("index")
    # wie wichtig ist Anliegen: Glieder 1..3 je Finger, Daumen, Ballen
    pw = np.array([.15, .8, 1.]*4 + [0, .1, .9] + [.8, .8, .5, .35, 0.])
    if idx is not None: pw[:3] = 0, 0, .0; pw[19] = 2.; pw[15] = .3
    if "thumb_w" in g: pw[13:15] = 1., 2.5
    if g.get("thumb") is None and not wrap: pw[12:15] = 0
    if g.get("other"): pw[:12] = np.array([.1, .7, .9]*4); pw[15:19] = .3, .2, .4, .2
    rad = np.array(json.load(open(os.path.join(os.path.dirname(__file__), "../data/hand_echt.json")))["radii"]); rad[4, 0] = .017
    tm = lambda p: jnp.asarray(np.array(p) * s * mir)
    a0 = np.array([45, 60, 35]*4 + [0]*4 + ([35, 20, 30, 0, 0, 0, 20.] if wrap else [10, 5, 5, 0, 0, 0, 0.]), float)
    if idx is not None: a0[:3] = 25, 45, 25
    if g.get("keep"): a0 = .5 * a0 + .5 * np.clip(np.array(old["angles"]), LO, HI)
    zw = z0 / np.linalg.norm(z0); xw = x0 / np.linalg.norm(x0)

    def pose(p):
        a = LO + (HI - LO) * jax.nn.sigmoid(p[9:]); Rw = rot6(p[:6]); o = p[6:9] * .01; return a, Rw, o

    def dist(q):
        d = sample(fields[0].g, fields[0].lo, fields[0].step, q)
        return d if len(fields) == 1 else (d, sample(fields[1].g, fields[1].lo, fields[1].step, q))

    def terms(p, k):
        a, Rw, o = pose(p); R, T = H.bones(a); mm = 1000.
        q = H.skin(R, T, Vs, Ds) @ Rw.T + o; d = dist(q); t = {}
        ds = [d] if len(fields) == 1 else list(d)
        t["tief"] = sum(jnp.sum(jax.nn.relu(-(e * mm) - 1.2)**2) for e in ds) * k
        q = H.skin(R, T, PV, PD) @ Rw.T + o; d = dist(q)
        if len(fields) > 1: d = jnp.minimum(*d)
        d = d.reshape(PI.shape) * mm; near = -jax.nn.logsumexp(-d / 1.5, axis=1, b=1. / pn) * 1.5
        e = jax.nn.relu(near - .5); t["liegt"] = jnp.sum(pw * 40. * (jnp.sqrt(1 + (e / 4)**2) - 1) * 2)
        J = H.joints(R, T); Jw = J @ Rw.T + o
        pad = lambda c: Jw[c, 2] * .3 + Jw[c, 3] * .7
        if idx is not None:
            padp = pad(0) + (Rw @ (R[H.chain[0][2]] @ jnp.array([0, -1., 0]))) * rad[0, 2] * .85; t["abzug"] = jnp.sum(((padp - tm(idx)) * mm)**2) * .6
        if g.get("thumb") is not None: t["daumen"] = jnp.sum(((pad(4) - tm(g["thumb"])) * mm)**2) * g.get("thumb_w", .12)
        if "web" in g: t["beuge"] = jnp.sum(((H.skin(R, T, V[web], H.D[web]).mean(0) @ Rw.T + o - tm(g["web"])) * mm)**2 * jnp.array([.6, .15, .15]))     # quer am strengsten: Die Daumenbeuge sitzt hinter dem Griff, nicht daneben
        if "knuckles" in g: t["hoehe"] = ((Jw[:4, 0].mean(0)[1] - g["knuckles"] * s) * mm)**2 * .5      # so hoch sitzt die Reihe der Knöchel am Griff
        A = a[:12].reshape(4, 3); t["gelenke"] = jnp.sum((A[:, 2] - .55 * A[:, 1])**2) * .02 + jnp.sum(jnp.diff(A[1:], axis=0)**2) * .012 + jnp.sum(a[12:16]**2) * .08 + jnp.sum(a[20:22]**2) * .2 + jnp.sum(a[17:19]**2) * .006 + a[22]**2 * .01 + jnp.sum(jax.nn.relu(A[:, 0] - 75)**2) * .1
        # Finger nebeneinander: Abstand gleicher Stellen benachbarter Finger = Summe der Dicken
        t["neben"] = 0.
        for f in range(0 if idx is None else 1, 3):
            P = jnp.stack([J[f, 1], (J[f, 1] + J[f, 2]) / 2, J[f, 2], J[f, 3]]); Q0, Q1 = J[f+1, :-1], J[f+1, 1:]
            u = jnp.clip(jnp.sum((P[:, None] - Q0) * (Q1 - Q0), -1) / jnp.sum((Q1 - Q0)**2, -1), 0, 1); dd = jnp.sqrt(jnp.min(jnp.sum((P[:, None] - Q0 - u[..., None] * (Q1 - Q0))**2, -1), 1) + 1e-12) * mm
            want = (rad[f, [1, 1, 2, 2]] + rad[f+1, [1, 1, 2, 2]]) * mm * .97; t["neben"] += jnp.sum(jax.nn.relu(want - dd)**2 * 1.2 + jax.nn.relu(dd - want - 3)**2 * .25)
        # Daumen nicht durch die eigenen Finger
        P = jnp.concatenate([J[4, 1:2], (J[4, 1:2] + J[4, 2:3]) / 2, J[4, 2:3], (J[4, 2:3] + J[4, 3:]) / 2, J[4, 3:]]); r4 = np.array([rad[4, 1]]*3 + [rad[4, 2]]*2)
        for f in range(4):
            Q0, Q1 = J[f, :-1], J[f, 1:]; u = jnp.clip(jnp.sum((P[:, None] - Q0) * (Q1 - Q0), -1) / jnp.sum((Q1 - Q0)**2, -1), 0, 1)
            dd = jnp.sqrt(jnp.sum((P[:, None] - Q0 - u[..., None] * (Q1 - Q0))**2, -1) + 1e-12) * mm; t["neben"] += jnp.sum(jax.nn.relu((r4[:, None] + rad[f]) * mm * .95 - dd)**2) * 1.0
        if wrap:   # Faust: der Daumen legt sich vorn über Zeige- und Mittelfinger
            t["daumen"] = jnp.sum(((pad(4) - (Jw[0, 1] + Jw[0, 2] + Jw[1, 2] * 0) / 2) * mm)**2) * .02
        ang = lambda u, v: 1 - jnp.dot(u, v); t["arm"] = ang(Rw[:, 2], zw) * g.get("arm", 900.) + ang(Rw[:, 0], xw) * 120.
        return t

    def cost(p, k): return sum(terms(p, k).values())
    vg = jax.jit(jax.vmap(jax.value_and_grad(cost), in_axes=(0, None)))
    rng = np.random.default_rng(3); N = 12; ps = []
    for i in range(N):
        e = 0 if i == 0 else 1; a = np.clip(a0 + rng.normal(0, 9, 23) * e, LO + 1, HI - 1); a[20:22] = 0; u = (a - LO) / (HI - LO)
        ps.append(np.concatenate([xw + rng.normal(0, .1, 3) * e, zw + rng.normal(0, .12, 3) * e, (o0 + rng.normal(0, .008, 3) * e) * 100, np.log(u / (1 - u))]))
    p = jnp.array(np.array(ps), jnp.float32); m = v = 0.; steps = 900
    for i in range(steps):
        k = .02 + 2. * min(i / 600, 1)**2; f, gr = vg(p, k); gr = jnp.nan_to_num(gr); m = .9 * m + .1 * gr; v = .995 * v + .005 * gr**2
        lr = .03 * (.5 * (1 + np.cos(np.pi * i / steps)) + .02); p = p - lr * (m / (1 - .9**(i+1))) / (jnp.sqrt(v / (1 - .995**(i+1))) + 1e-8)
    f, _ = vg(p, 2.02); f = np.nan_to_num(np.asarray(f), nan=1e9); b = int(f.argmin()); pb = p[b]; a, Rw, o = map(np.asarray, pose(pb)); R, T = H.bones(a)
    full = np.asarray(H.skin(R, T, H.V, H.D)) @ Rw.T + o; keep = np.where((H.V[:, 2] < .02) & (H.D[:, 16:].sum(1) < .2))[0]
    dd = [np.asarray(sample(q.g, q.lo, q.step, jnp.asarray(full[keep]))) for q in fields]; deep = [float(-e.min() * 1000) for e in dd]
    q = np.asarray(H.skin(R, T, PV, PD)) @ Rw.T + o; e = np.min([np.asarray(sample(x.g, x.lo, x.step, jnp.asarray(q))) for x in fields], 0).reshape(PI.shape).min(1) * 1000
    if log:
        print(f"# {key}: Kosten {np.sort(f)[:4].round(0)}  Haut höchstens {[round(x, 1) for x in deep]} mm in Waffe/anderer Hand"); print("#   ", {k: round(float(x), 1) for k, x in terms(pb, 2.02).items()})
        print("#    Abstand der Flächen (mm):", " ".join(f"{n}={x:.0f}" for n, x in zip(names, e))); j = int(np.argmin(dd[0])); print("#    tiefste Stelle: Waffe", (full[keep[j]] * mir / s).round(3), "Hand", H.V[keep[j]].round(3), "Knochen", H.D[keep[j]].argmax())
        print("#    Winkel:", a.round(0).astype(int).tolist())
    # zurück in den Raum der Waffe
    sg = -1 if left else 1; x = Rw[:, 0] * mir * sg; z = Rw[:, 2] * mir; o = o * mir / s
    V3 = lambda v: "Vector3(%.4f, %.4f, %.4f)" % tuple(v)
    row = f'\t"{key}": {{"x": {V3(x)}, "z": {V3(z)}, "palm": Vector3(0, 0, 0), "at": {V3(o)}, "pose": [{", ".join("%.1f" % t for t in a)}]}},'
    json.dump({"row": row, "skin": (full * mir).tolist(), "deep": deep}, open(f"{folder}/{key}.fit.json", "w")); print(row, flush=True)


if __name__ == "__main__":
    H = Hand(json.load(open(sys.argv[1] + "/hand.json"))); pr = json.load(open(sys.argv[1] + "/hand.json"))["probe"]
    R, T = H.bones(jnp.array(pr["angles"])); J = H.joints(R, T); assert np.abs(np.array([J[1, 3], J[4, 3]]) - np.array(pr["tips"])).max() < 1e-4, "Skelett rechnet anders als das Spiel"
    for k in sys.argv[2:]: fit(sys.argv[1], k, H)
