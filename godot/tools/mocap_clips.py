"""Schneidet aus einer Aufnahme eine Gangart (Schleife), einen Stand oder eine einmalige Bewegung (Auftrag 59)."""
import numpy as np

from mocap_retarget import FPS, SIDES, Body, clean, map_bvh, smooth
from mocap_source import qaxis, qinv, qmul, qrot, qslerp

DEBUG = False
FULL = {"L": "Left", "R": "Right"}


def mirror(bvh):
    """Aufnahme spiegeln (links wird rechts): Die Ruhelage ist eine gerade T-Haltung, also reicht Tauschen und Vorzeichen."""
    flip = [bvh.idx[n.replace("Left", "#").replace("Right", "Left").replace("#", "Right")] for n in sorted(bvh.idx, key=bvh.idx.get)]
    bvh.rot = bvh.rot[:, flip] * np.array([1, -1, -1, 1.0])
    bvh.pos = bvh.pos[:, flip] * np.array([-1, 1, 1.0])
    bvh.offsets = np.asarray(bvh.offsets)[flip] * np.array([-1, 1, 1.0])


def heading(bvh, sigma=20):
    f = qrot(bvh.rot[:, 0], np.array([0, 0, 1.0]))
    return smooth(np.unwrap(np.arctan2(f[:, 0], f[:, 2]))[:, None], sigma, False)[:, 0]


def strikes(bvh, side, way, sideways=False):
    """Bilder, in denen der Fuß am weitesten in Laufrichtung vor der Hüfte steht (Auftritt)"""
    j = bvh.pos[:, bvh.idx[FULL[side] + "Ankle"]] - bvh.pos[:, 0]
    x = smooth(np.sum(j * way, 1)[:, None], 2.0, False)[:, 0]
    pk = [i for i in range(8, len(x) - 8) if x[i] == x[i - 8:i + 9].max()]
    if not pk:
        return []
    if sideways:                                   # der nachgezogene Fuß kommt nie vor die Hüfte
        return [i for i in pk if x[i] > x[max(0, i - 45):i + 46].mean() + 0.03]
    hi = np.percentile(x, 75) * 0.4
    return [i for i in pk if x[i] > hi]


def way_of(bvh, sigma=16):
    v = np.gradient(smooth(bvh.pos[:, 0] * np.array([1, 0, 1]), sigma, False), axis=0) / bvh.dt
    sp = np.linalg.norm(v, axis=1)
    return v / np.maximum(sp, 1e-3)[:, None], sp


def pick_gait(bvh, lo, hi, cycles, fast=0.8, at=None, sideways=False):
    """Beste Stelle mit `cycles` Doppelschritten: gerade, gleichmäßig, Anfang passt zum Ende, zügig."""
    way, sp = way_of(bvh)
    st = [i for i in strikes(bvh, "L", way, sideways) if lo + 45 <= i <= hi - 5]
    ang = np.unwrap(np.arctan2(way[:, 0], way[:, 2]))
    face = heading(bvh)
    top = np.percentile(sp[lo:hi], 90)
    best = None
    inv = qinv(qaxis([0, 1, 0], face))[:, None]
    rel = qmul(np.broadcast_to(inv, bvh.rot.shape), bvh.rot)
    off = qrot(inv, bvh.pos - bvh.pos[:, :1])
    up = off[:, bvh.idx["Neck"]]
    roll, lean = np.degrees(np.arctan2(up[:, 0], up[:, 1])), np.degrees(np.arctan2(up[:, 2], up[:, 1]))
    ground = bvh.pos[:, 0] * np.array([1, 0, 1])
    far = np.percentile([np.linalg.norm(ground[st[i + 1]] - ground[st[i]]) for i in range(len(st) - 1)] or [1.0], 85)
    for i in range(len(st) - cycles):
        if at is not None and abs(st[i] - at) > 6:
            continue
        a, z = st[i], st[i + cycles]
        steps = np.diff(st[i:i + cycles + 1])
        med = np.median(steps)
        if z - a > 110 * cycles or steps.min() < 0.8 * med or steps.max() > 1.25 * med or med < 24:
            continue
        ac, zc = a - int(med / 2), z
        turn = np.degrees(ang[ac:zc].max() - ang[ac:zc].min())
        v = sp[a:z].mean()
        slow = max(0.0, fast * top - v) / top
        close = np.degrees(np.mean([np.linalg.norm(off[a, k] - off[z, k]) for k in range(1, off.shape[1])]) * 2.0)
        short = max(0.0, fast * far - np.linalg.norm(ground[z] - ground[a]) / cycles) / far
        push = abs(sp[z] - sp[a]) / v
        parts = [turn / 8.0, 10.0 * slow, close * 0.2, 6.0 * steps.std() / med, 16.0 * short, 5.0 * push, abs(roll[a:z].mean()) / 3.0]
        cost = sum(parts)
        if DEBUG:
            print("%5d %3d B. %.2f m/s dreht %3.0f roll %3.0f lehnt %3.0f Kosten %5.1f " % (a, z - a, v, turn, roll[a:z].mean(), lean[a:z].mean(), cost),
                  " ".join("%.1f" % p for p in parts))
        if best is None or cost < best[0]:
            best = (cost, a, z, st[i:i + cycles + 1], turn, v)
    return best


def contacts(bvh, a, z, limit=0.34):
    """Fuß am Boden? Aus Höhe und Tempo von Ferse und Ballen in der Aufnahme (60 Bilder/s)"""
    out = {}
    v_hip = np.linalg.norm(np.gradient(bvh.pos[:, 0], axis=0)[:, [0, 2]], axis=1) / bvh.dt
    lim = max(0.28, limit * float(np.mean(v_hip[a:z])))
    for s in SIDES:
        an, to = bvh.pos[:, bvh.idx[FULL[s] + "Ankle"]], bvh.pos[:, bvh.idx[FULL[s] + "Toe"]]
        rest = 0.0
        q = bvh.rot[:, bvh.idx[FULL[s] + "Ankle"]]
        o = bvh.offsets[bvh.idx[FULL[s] + "Toe"]]
        heel = an + qrot(q, np.array([0, o[1], -0.05]))
        m = np.zeros(len(an), bool)
        for p in (heel, to):
            sp = np.linalg.norm(np.gradient(smooth(p, 1.0, False), axis=0), axis=1) / bvh.dt
            base = np.percentile(p[a:z, 1], 4)
            m |= (sp < lim) & (p[:, 1] < base + 0.045)
        out[s] = m
    return out


def fetch(rig, bvh, a, z):
    """Stück a..z (Bilder einschließlich Rand) übertragen: Drehungen, Hüftmitte in Metern des Zielskeletts"""
    g = map_bvh(rig, bvh, a, z)
    leg = np.linalg.norm(bvh.offsets[bvh.idx["LeftKnee"]]) + np.linalg.norm(bvh.offsets[bvh.idx["LeftAnkle"]])
    sc = rig.leg / leg
    mid = 0.5 * (bvh.pos[a:z, bvh.idx["LeftHip"]] + bvh.pos[a:z, bvh.idx["RightHip"]]) * sc
    r = rig
    m = 0.5 * (r.gpos[r.idx["DEF-thigh.L"]] + r.gpos[r.idx["DEF-thigh.R"]]) - r.gpos[r.idx["DEF-hips"]]
    hips = mid - qrot(g["DEF-hips"], qrot(qinv(r.grot[r.idx["DEF-hips"]]), m))
    return g, hips, sc


def resample(x, at, quat):
    i = np.clip(np.floor(at).astype(int), 0, len(x) - 2)
    u = at - i
    return qslerp(x[i], x[i + 1], u) if quat else x[i] + (x[i + 1] - x[i]) * u[:, None]


def turned(g, hips, yaw):
    """Bewegung in ein mitgedrehtes Bezugssystem legen: Drehungen und zurückgelegter Weg ohne Kurve"""
    q = qinv(qaxis([0, 1, 0], yaw))
    g = {k: qmul(q, v) for k, v in g.items()}
    d = np.diff(hips, axis=0)
    qm = qslerp(q[:-1], q[1:], 0.5 * np.ones(len(d)))
    p = np.concatenate([[[0, 0, 0]], np.cumsum(qrot(qm, d * np.array([1, 0, 1])), 0)])
    p[:, 1] = hips[:, 1]
    return g, p


def gait(rig, bvh, cut, spec):
    """Gangart als Schleife: jeder Doppelschritt genau eine Sekunde, Beginn mit dem Auftritt links."""
    lo, hi = spec.get("range", cut)
    best, cyc = None, 1                             # der Raum der Aufnahmen ist nur 4 m groß: längere gerade Stücke sind selten
    for c in spec.get("cycles", (1, 2)):
        b = pick_gait(bvh, lo, min(hi, len(bvh.pos)), c, spec.get("fast", 0.9), spec.get("at"), spec.get("way") in ("L", "R"))
        if b is not None and (best is None or b[0] - 0.7 * (c - 1) < best[0]):
            best, cyc = b, c
    if best is None:
        return None
    cost, a, z, st, turn, speed = best
    pre = int(np.median(np.diff(st)) * 0.5)
    b0, b1 = a - pre - 4, z + 4
    g, hips, sc = fetch(rig, bvh, b0, b1)
    way, _ = way_of(bvh)
    face = heading(bvh)
    con = contacts(bvh, a, z)
    # Bezugsrichtung: gerade Linie durch die Laufrichtung (Kurven werden ausgerollt), Seitwärts- und Rückwärtsgang behalten den Blick
    mode = spec.get("way", "F")
    ang = np.unwrap(np.arctan2(way[b0:b1, 0], way[b0:b1, 2])) if mode == "F" else np.unwrap(face[b0:b1])
    t = np.arange(b1 - b0)
    line = np.polyval(np.polyfit(t, ang, 1), t)
    g, hips = turned(g, hips, line)
    if mode in ("L", "R", "B"):                    # Laufrichtung genau auf die Achse drehen
        d = hips[z - b0] - hips[a - b0]
        want = {"B": np.pi, "L": np.pi / 2, "R": -np.pi / 2}[mode]
        e = (np.arctan2(d[0], d[2]) - want + np.pi) % (2 * np.pi) - np.pi
        g, hips = turned(g, hips, np.full(len(hips), e))
    # Takt: Auftritte links auf ganze Sekunden
    n = FPS * cyc
    beats = np.array(st) - b0
    tt = np.arange(-pre * FPS // int(np.median(np.diff(st))), n + 1)
    dt0 = np.interp(tt / FPS, np.arange(cyc + 1), beats)
    first = beats[0] + tt / FPS * (beats[1] - beats[0])
    dt0 = np.where(tt < 0, first, dt0)
    dt0 = np.clip(dt0, 0, b1 - b0 - 1.001)
    gr = {k: resample(v, dt0, True) for k, v in g.items()}
    hr = resample(hips, dt0, False)
    k0 = int(np.sum(tt < 0))
    raw = hr[-1] - hr[k0]
    axis = 0 if mode in ("L", "R") else 2
    stretch = spec.get("stretch", 1.0)
    dist = raw[axis]
    lead = np.zeros(3)
    lead[axis] = dist / n
    rest = hr - hr[k0] - (np.arange(len(hr)) - k0)[:, None] * (raw * np.array([1, 0, 1]) / n)
    rest[:, 1] = hr[:, 1]
    # Schleife schließen: der Unterschied zwischen Anfang und Ende (im kleinen Raum bremst jeder vor der Kurve) verteilt sich gleichmäßig
    # auf den ganzen Takt, gerechnet je Gelenk; danach wird nur die Naht leicht geglättet.
    u = np.arange(n) / n - 0.5
    gl = level(rig, {k: v[k0:k0 + n + 1] for k, v in gr.items()}, u)
    m = 0
    head = rest[k0:k0 + n]
    rl = head - u[:, None] * (rest[k0 + n] - rest[k0])
    rl = seam(rl)
    rl[:, [0, 2]] -= rl[:, [0, 2]].mean(0)
    step = np.zeros(3)
    step[axis] = dist * stretch
    travel = np.arange(n)[:, None] * step / n
    rl[:, 1] = rl[:, 1].mean() + (rl[:, 1] - rl[:, 1].mean()) * spec.get("bounce", 1.0)
    con_r = {s: clean(np.interp(np.clip(dt0[k0:k0 + n], 0, None), np.arange(b1 - b0), con[s][b0:b1].astype(float)) > 0.5, True,
                      max(2, FPS // 12), FPS // 8) for s in SIDES}
    if "amp" in spec:
        amplify(rig, gl, spec["amp"])
    if spec.get("upright", True):
        upright(rig, gl, mode)
    if "lean" in spec:                             # Vorlage des Rumpfes im Mittel (Grad)
        repose(rig, gl, {"DEF-hips": (spec["lean"] - pitch_of(rig, gl["DEF-spine.003"], "DEF-spine.003")) * 0.35}, ("DEF-thigh", "DEF-shin", "DEF-foot", "DEF-toe"))
        repose(rig, gl, {"DEF-spine.001": spec["lean"] - pitch_of(rig, gl["DEF-spine.003"], "DEF-spine.003")})
    if "pose" in spec:
        repose(rig, gl, spec["pose"])
    if "knees" in spec:
        knees(rig, gl, con_r, *spec["knees"])
    if "elbow" in spec:
        elbows(rig, gl, spec["elbow"])
    if spec.get("gaze") is not None:
        gaze(rig, gl, spec["gaze"])
    body = Body(rig, gl, rl + travel, True, travel)
    body.step = step
    body.plant(con_r, spec.get("reach", stretch))
    body.toes(con_r)
    body.twist()
    info = {"stride": abs(dist * stretch) / cyc, "speed": speed * sc, "turn": turn, "cost": cost, "frames": [int(a), int(z)],
            "duty": float(np.mean([con_r[s].mean() for s in SIDES])), "drop": body.drop, "cadence": 60.0 * cyc / (z - a)}
    return body, con_r, info


def seam(x, width=3):
    """Naht einer Schleife glätten: nur nahe am Anfang, sonst unverändert"""
    n = len(x)
    y = smooth(x, 1.3, True)
    d = np.minimum(np.arange(n), n - np.arange(n))
    w = np.clip(1.0 - d / (width + 1.0), 0, 1)[:, None]
    return x + (y - x) * w


def tree(rig, g):
    return {n: rig.names[rig.parents[rig.idx[n]]] for n in g}, [n for n in rig.names if n in g]


def level(rig, g, u):
    """g hat ein Bild mehr als die Schleife; das letzte soll gleich dem ersten sein"""
    par, order = tree(rig, g)
    out = {}
    for n in order:
        q = qmul(qinv(g[par[n]]), g[n]) if par[n] in g else g[n].copy()
        d = qmul(qinv(q[-1]), q[0])
        d = d if d[3] >= 0 else -d
        one = np.tile([0.0, 0, 0, 1], (len(u), 1))
        q = qmul(q[:-1], np.where((u < 0)[:, None], qslerp(one, qinv(np.tile(d, (len(u), 1))), np.abs(u)), qslerp(one, np.tile(d, (len(u), 1)), np.abs(u))))
        q *= np.cumprod(np.concatenate([[1.0], np.where(np.sum(q[1:] * q[:-1], 1) < 0, -1.0, 1.0)]))[:, None]
        if np.dot(q[0], q[-1]) > 0:
            q = seam(q)
        q /= np.linalg.norm(q, axis=1, keepdims=True)
        out[n] = qmul(out[par[n]], q) if par[n] in out else q
    return out


def pitch_of(rig, q, bone):
    f = qrot(q, qrot(qinv(rig.grot[rig.idx[bone]]), np.array([0, 0, 1.0])))
    return float(np.degrees(np.mean(np.arcsin(np.clip(-f[:, 1], -1, 1)))))


def upright(rig, g, mode):
    """Schräglage aus der Kurve herausnehmen: Der ganze Körper kippt im Mittel nicht mehr zur Seite (außer beim Seitwärtsgang)."""
    if mode in ("L", "R"):
        return
    v = qrot(g["DEF-spine.003"], qrot(qinv(rig.grot[rig.idx["DEF-spine.003"]]), np.array([0, 1.0, 0]))).mean(0)
    w = qrot(g["DEF-spine.001"], qrot(qinv(rig.grot[rig.idx["DEF-spine.001"]]), np.array([0, 1.0, 0]))).mean(0)
    ang = np.arctan2(v[0] + w[0], v[1] + w[1])
    q = qaxis([0, 0, 1], ang)
    for k in g:
        g[k] = qmul(q, g[k])
    side = qrot(g["DEF-head"], qrot(qinv(rig.grot[rig.idx["DEF-head"]]), np.array([0, 1.0, 0]))).mean(0)
    q = qaxis([0, 0, 1], np.arctan2(side[0], side[1]))
    g["DEF-head"] = qmul(q, g["DEF-head"])


def gaze(rig, g, want):
    """Kopf im Mittel auf `want` Grad (0 = geradeaus, + = nach unten): Die Aufgenommenen schauen auf den Boden vor sich."""
    d = want - pitch_of(rig, g["DEF-head"], "DEF-head")
    repose(rig, g, {"DEF-neck": d * 0.55})
    repose(rig, g, {"DEF-head": want - pitch_of(rig, g["DEF-head"], "DEF-head")})


def amplify(rig, g, amp):
    """Ausschlag um die mittlere Haltung verstärken (aus schnellem Joggen wird Rennen): {Knochenart: Faktor}, örtlich gerechnet"""
    par = {n: rig.names[rig.parents[rig.idx[n]]] for n in g}
    order = [n for n in rig.names if n in g]
    loc = {n: (qmul(qinv(g[par[n]]), g[n]) if par[n] in g else g[n].copy()) for n in order}
    for n in order:
        kind = n[4:].split(".")[0]
        f = amp.get(kind)
        if f is None:
            continue
        q = loc[n]
        ref = q[0]
        q = np.where(np.sum(q * ref, 1, keepdims=True) < 0, -q, q)
        mean = q.mean(0)
        mean /= np.linalg.norm(mean)
        d = qmul(qinv(mean), q)
        ang = 2 * np.arctan2(np.linalg.norm(d[:, :3], axis=1), d[:, 3])
        ax = d[:, :3] / np.maximum(np.linalg.norm(d[:, :3], axis=1, keepdims=True), 1e-9)
        loc[n] = qmul(mean, np.concatenate([ax * np.sin(ang * f / 2)[:, None], np.cos(ang * f / 2)[:, None]], 1))
    for n in order:
        g[n] = qmul(g[par[n]], loc[n]) if par[n] in g else loc[n]


def elbows(rig, g, least, soft=14.0):
    """Ellbogen mindestens `least` Grad beugen (weich): Beim Rennen im kleinen Raum lassen die Aufgenommenen den hinteren Arm hängen."""
    for s in SIDES:
        i = [rig.idx["DEF-%s.%s" % (b, s)] for b in ("upper_arm", "forearm", "hand")]
        up = qrot(qmul(g[rig.names[i[0]]], qinv(rig.grot[i[0]])), rig.gpos[i[1]] - rig.gpos[i[0]])
        lo = qrot(qmul(g[rig.names[i[1]]], qinv(rig.grot[i[1]])), rig.gpos[i[2]] - rig.gpos[i[1]])
        up, lo = up / np.linalg.norm(up, axis=1, keepdims=True), lo / np.linalg.norm(lo, axis=1, keepdims=True)
        bend = np.degrees(np.arccos(np.clip(np.sum(up * lo, 1), -1, 1)))
        want = soft * np.logaddexp(bend / soft, least / soft)
        hinge = np.cross(up, np.array([0.25 if s == "R" else -0.25, 0, 1.0]))      # gebeugt wird immer nach vorn, etwas zur Körpermitte
        ax = np.cross(up, lo)
        ax = smooth(np.where(np.sum(ax * hinge, 1, keepdims=True) > 0, ax, 0.0) + 0.5 * hinge, 2.0, True)
        ax /= np.maximum(np.linalg.norm(ax, axis=1, keepdims=True), 1e-6)
        h = np.radians(want - bend) / 2
        q = np.concatenate([ax * np.sin(h)[:, None], np.cos(h)[:, None]], 1)
        for n in g:
            if n == rig.names[i[1]] or (n.endswith("." + s) and (n.startswith("DEF-hand") or n.startswith("DEF-f_") or n.startswith("DEF-thumb"))):
                g[n] = qmul(q, g[n])


def knees(rig, g, con, thigh, shin):
    """Schwungbein beim Rennen: Knie `thigh` Grad höher nach vorn, Ferse `shin` Grad weiter zum Gesäß; am Boden bleibt alles, wie es war."""
    for s in SIDES:
        c = con[s]
        n = len(c)
        ph = np.zeros(n)
        for a in [i for i in range(n) if c[i - 1] and not c[i]]:
            m = 0
            while m < n and not c[(a + m) % n]:
                m += 1
            for k in range(m):
                ph[(a + k) % n] = (k + 0.5) / m
        up = smooth((np.sin(np.pi * ph ** 1.25) ** 2 * (ph > 0))[:, None], 1.0, True)[:, 0]
        back = smooth((np.sin(np.pi * ph ** 0.8) ** 2 * (ph > 0))[:, None], 1.0, True)[:, 0]
        q1 = qaxis([1, 0, 0], np.radians(-thigh * up))
        q2 = qaxis([1, 0, 0], np.radians(-thigh * up + shin * back))
        g["DEF-thigh." + s] = qmul(q1, g["DEF-thigh." + s])
        for b in ("shin", "foot", "toe"):
            k = "DEF-%s.%s" % (b, s)
            if k in g:
                g[k] = qmul(q2, g[k])


def repose(rig, g, pose, skip=()):
    """Feste Zusatzdrehung in Grad um die Querachse der Figur für einen Knochen samt allem daran: {Knochen: Grad} (+ = nach vorn)"""
    for n, deg in pose.items():
        q = qaxis([1, 0, 0], np.radians(deg))
        i = rig.idx[n]
        for k in g:
            if k.startswith(tuple(skip)) and skip:
                continue
            j = rig.idx[k]
            while j >= 0 and j != i:
                j = rig.parents[j]
            if j == i:
                g[k] = qmul(q, g[k])


def stand(rig, bvh, cut, spec):
    """Stehen als Schleife: das ruhigste Stück von `length` Sekunden, Füße fest."""
    lo, hi = spec.get("range", cut)
    hi = min(hi, len(bvh.pos))
    n60, m60 = int(spec.get("length", 8.0) * 60), 60
    n60 = min(n60, hi - lo - m60 - 2)
    rel = bvh.pos - bvh.pos[:, :1] * np.array([1, 0, 1])
    best = None
    for a in range(lo + m60, hi - n60, 6):
        d = np.linalg.norm(bvh.pos[a] - bvh.pos[a + n60], axis=1).mean() + 0.4 * np.linalg.norm(
            bvh.pos[a, [bvh.idx["LeftAnkle"], bvh.idx["RightAnkle"]]] - bvh.pos[a + n60 // 2, [bvh.idx["LeftAnkle"], bvh.idx["RightAnkle"]]], axis=1).mean()
        if best is None or d < best[0]:
            best = (d, a)
    a = best[1]
    g, hips, sc = fetch(rig, bvh, a - m60, a + n60 + 1)
    yaw = float(np.median(heading(bvh)[a:a + n60]))
    g, hips = turned(g, hips, np.full(len(hips), yaw))
    every = 2                                             # 30 Bilder/s
    idx = np.arange(m60, m60 + n60, every)
    m = m60 // every
    w = np.zeros(len(idx))
    w[-m:] = (lambda u: u * u * (3 - 2 * u))((np.arange(m) + 0.5) / m)
    gl = {}
    for k, v in g.items():
        head = v[idx]
        tail = np.concatenate([head[:-m], v[np.arange(0, m60, every)]])
        gl[k] = qslerp(head, tail, w)
    head = hips[idx]
    tail = np.concatenate([head[:-m], hips[np.arange(0, m60, every)]])
    h = head + (tail - head) * w[:, None]
    if spec.get("gaze") is not None:
        gaze(rig, gl, spec["gaze"])
    body = Body(rig, gl, h, True, np.zeros((len(h), 3)))
    body.step = np.zeros(3)
    th = 0.5 * sum(body.leg_points(s)[2] for s in SIDES)
    h -= np.array([th[:, 0].mean(), 0, th[:, 2].mean() - rig.gpos[rig.idx["DEF-foot.L"]][2]])
    body.hips = h.copy()
    con = {s: np.ones(len(h), bool) for s in SIDES}
    if spec.get("steps"):
        c = contacts(bvh, a, a + n60)
        con = {s: clean(c[s][a:a + n60:every][:len(h)], True, 3, 4) for s in SIDES}
    body.plant(con)
    body.toes(con)
    body.twist()
    return body, con, {"length": len(h) / FPS, "frames": [int(a), int(a + n60)], "drop": body.drop, "close": best[0]}


def once(rig, bvh, spec):
    """Einmalige Bewegung (Anlaufen, Anhalten, Drehen): Zeit wie aufgenommen, dazu der Weg je Bild (x, z, Drehung)."""
    a, z = spec["range"]
    g, hips, sc = fetch(rig, bvh, a, z)
    ends = min(40, a), min(40, len(bvh.pos) - z)         # Rand für die Glättung: sonst bremst der Weg an den Schnittstellen
    face = heading(bvh, 8)[a - ends[0]:z + ends[1]]
    first = face[ends[0]] if not spec.get("face_end") else face[ends[0] + z - a - 1]
    q0 = qinv(qaxis([0, 1, 0], np.full(z - a, first)))
    g = {k: qmul(q0, v) for k, v in g.items()}
    hips = qrot(q0, hips)
    base = hips[0] * np.array([1, 0, 1])
    hips = hips - base
    wide = qrot(np.broadcast_to(q0[:1], (len(face), 4)), fetch(rig, bvh, a - ends[0], z + ends[1])[1]) - base
    idx = np.arange(0, z - a, 2)
    con = contacts(bvh, a, z)
    con = {s: clean(con[s][a:z][idx], False, 3, 4) for s in SIDES}
    hp = hips[idx]
    path = smooth(wide * np.array([1, 0, 1]), 12.0, False)[ends[0]:][idx]
    yaw = smooth((face - first)[:, None], 16.0, False)[ends[0]:][idx, 0]
    body = Body(rig, {k: v[idx] for k, v in g.items()}, hp, False, path)
    body.plant(con)
    body.toes(con)
    body.twist()
    # Drehung der Figur aus der Pose nehmen (sie steht im Weg)
    q = qinv(qaxis([0, 1, 0], yaw))
    body.g = {k: qmul(q, v) for k, v in body.g.items()}
    loc = qrot(q, body.hips - path)
    body.hips, body.travel = loc, np.zeros_like(loc)
    return body, con, {"length": len(idx) / FPS, "travel": np.stack([path[:, 0], path[:, 2], yaw], 1), "frames": [int(a), int(z)], "drop": body.drop}


def stance(body):
    """Merkmale der Beinstellung je Bild (Knie und Knöchel zur Hüfte, m), um Stellen verschiedener Aufnahmen zu vergleichen"""
    out = []
    for s in SIDES:
        th, kn, an = body.leg_points(s)
        out += [an - th, 0.5 * (kn - th)]
    return np.concatenate(out, 1)


def phases(feat, loop_feat, cycles):
    """Zu jedem Bild einer einmaligen Bewegung die Stelle im Doppelschritt (0..1) einer Gangart: gleiche Beinstellung, gleiche Bewegung"""
    n = len(loop_feat) // cycles
    lf = loop_feat[:n]
    lv = (np.roll(lf, -1, 0) - np.roll(lf, 1, 0)) * 3.0
    fv = np.gradient(feat, axis=0) * 6.0
    # der Schritt in der Aufnahme ist verschieden groß: nur die Form zählt. Größe und Mitte aus dem Doppelschritt um das Bild herum,
    # sonst zählt das Stehen davor oder danach mit und die Füße landen beim Übergang ins Gehen daneben.
    spread = np.std(lf[:, [2, 8]], 0).mean()
    win = min(n, len(feat))
    out = []
    for i in range(len(feat)):
        a = min(max(i - win // 2, 0), len(feat) - win)
        near = feat[a:a + win]
        size = np.maximum(np.std(near[:, [2, 8]], 0).mean(), 0.05) / spread
        d = np.sum((feat[i] - near.mean(0) - (lf - lf.mean(0)) * size) ** 2, 1) + np.sum((fv[i] - lv * size) ** 2, 1)
        out.append(int(np.argmin(d)) / n)
    return out
