"""Rennen aus Messpunkten echter Läufer (Auftrag 59, nach „die Beine sind zu sehr geknickt“).

Quelle: Maus u. a., „Constructing predictive models of human running“ (CC0): vier Personen auf dem Laufband, 28 Messpunkte am Körper,
250 Bilder/s. Gemittelt werden einige Doppelschritte hintereinander, deshalb schließt die Schleife von selbst. Vom Laufband (2,6 bis
3,1 m/s) zum schnellen Rennen kommt man wie echte Läufer: Der Bodenkontakt wird kürzer und die Flugphase länger, die Beine bleiben, wie
sie gemessen sind. Achsen der Quelle: x rechts, y vorn, z oben; Ziel: x links, y oben, z vorn.
"""
import numpy as np

import mocap_clips as mc
from mocap_retarget import FPS, SIDES, Body, runs, smooth
from mocap_source import qaxis, qbetween, qinv, qmul, qrot, qslerp

HZ = 250


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


def frame(up, side):
    """Drehung aus Oben-Richtung und Links-Richtung [Bild, 3] (oben gilt genau, links wird angepasst)"""
    y = unit(up)
    x = unit(side - y * np.sum(side * y, 1, keepdims=True))
    z = np.cross(x, y)
    m = np.stack([x, y, z], 2)
    q = np.zeros((len(m), 4))
    for i, a in enumerate(m):
        t = np.trace(a)
        if t > 0:
            s = np.sqrt(t + 1) * 2
            q[i] = [(a[2, 1] - a[1, 2]) / s, (a[0, 2] - a[2, 0]) / s, (a[1, 0] - a[0, 1]) / s, s / 4]
        else:
            k = int(np.argmax(np.diag(a)))
            j, l = (k + 1) % 3, (k + 2) % 3
            s = np.sqrt(max(1 + a[k, k] - a[j, j] - a[l, l], 1e-12)) * 2
            q[i, k], q[i, j], q[i, l], q[i, 3] = s / 4, (a[j, k] + a[k, j]) / s, (a[l, k] + a[k, l]) / s, (a[l, j] - a[j, l]) / s
    q *= np.cumprod(np.concatenate([[1.0], np.where(np.sum(q[1:] * q[:-1], 1) < 0, -1.0, 1.0)]))[:, None]
    return q


def average(m, first, count):
    """Mittel über `count` Doppelschritte ab dem Auftritt links Nummer `first`: Messpunkte je Phase, Kontakt, Dauer, Tempo des Bandes"""
    ball = {s: 0.5 * (m[s + "_mti"] + m[s + "_mtv"]) for s in "lr"}
    low = {s: np.minimum(m[s + "_hee"][:, 1] - np.percentile(m[s + "_hee"][:, 1], 2), ball[s][:, 1] - np.percentile(ball[s][:, 1], 2)) for s in "lr"}
    speed = {s: -np.gradient(smooth(ball[s][:, 2:3], 2.0, False)[:, 0]) * HZ for s in "lr"}
    belt = float(np.mean([np.median(speed[s][low[s] < 0.012]) for s in "lr"]))
    down = {s: (low[s] < 0.018) & (speed[s] > 0.75 * belt) for s in "lr"}                 # am Boden: tief und so schnell wie das Band
    td = [a for a, n in runs(down["l"], False) if n > 25 and a > 0]
    st = np.array(td[first:first + count + 1])
    N = 400
    out = {k: np.zeros((N, 3)) for k in m}
    con = {s: np.zeros(N) for s in "lr"}
    for a, z in zip(st[:-1], st[1:]):
        t = a + np.arange(N) / N * (z - a)
        i, f = t.astype(int), (t % 1)[:, None]
        for k in m:
            out[k] += (m[k][i] * (1 - f) + m[k][i + 1] * f) / count
        for s in "lr":
            con[s] += down[s][i] / count
    return out, {s: con[s] > 0.5 for s in "lr"}, float(np.mean(np.diff(st))) / HZ, belt, np.std(np.diff(st)) / HZ


def warp(con, duty):
    """Phase der Messung zu jedem Bild der Schleife: Bodenkontakt auf `duty` verkürzt, Flug entsprechend länger, weiche Übergänge"""
    ground = con["l"] | con["r"]
    share = ground.mean()
    rate = np.where(ground, 2 * duty / share, (1 - 2 * duty) / (1 - share))
    rate = smooth(rate[:, None], len(rate) * 0.012, True)[:, 0]
    t = np.concatenate([[0.0], np.cumsum(rate)])
    t /= t[-1]
    return np.interp(np.arange(FPS) / FPS, t, np.arange(len(rate) + 1) / len(rate))


def runner(rig, m, spec):
    pts, con, T, belt, jitter = average(m, spec.get("first", 60), spec.get("count", 10))
    duty0 = 0.5 * (con["l"].mean() + con["r"].mean())
    duty = spec.get("duty", 0.27)
    ph = warp(con, duty)
    N = len(con["l"])
    at = np.round(ph * N).astype(int) % N
    p = {k: np.stack([np.interp(ph, np.arange(N + 1) / N, np.append(v[:, c], v[0, c])) for c in range(3)], 1) for k, v in pts.items()}
    con_r = {S: con[s][at] for S, s in (("L", "l"), ("R", "r"))}
    leg = np.mean([np.linalg.norm(pts[s + "_trc"] - pts[s + "_kne"], axis=1).mean() + np.linalg.norm(pts[s + "_kne"] - pts[s + "_anl"], axis=1).mean() for s in "lr"])
    size = rig.leg / leg
    rest = lambda n: rig.grot[rig.idx[n]]
    g = {}

    def put(names, q):
        for n in names:
            g[n] = qmul(q, np.broadcast_to(rest(n), q.shape))

    # Rumpf: Becken aus den vier Punkten am Beckenkamm, Brust aus Kreuzbein, Halswirbel und Schultern, dazwischen gemischt
    left = (p["l_sip"] + p["l_sia"] - p["r_sip"] - p["r_sia"]) / 2
    fwd = (p["l_sia"] + p["r_sia"] - p["l_sip"] - p["r_sip"]) / 2
    pelvis = frame(np.cross(fwd, left), left)
    chest = frame(p["cvii"] - p["sacr"], p["l_acr"] - p["r_acr"])
    tilt = lambda q: float(np.degrees(np.mean(np.arcsin(np.clip(-qrot(q, np.array([0, 0, 1.0]))[:, 1], -1, 1)))))
    fix = lambda q, want: qmul(qaxis([1, 0, 0], np.full(FPS, np.radians(want - tilt(q)))), q)
    lean = spec.get("lean", tilt(chest))
    pelvis, chest = fix(pelvis, lean * 0.6), fix(chest, lean)
    put(["DEF-hips"], pelvis)
    for n, w in (("DEF-spine.001", 0.3), ("DEF-spine.002", 0.65), ("DEF-spine.003", 1.0)):
        put([n], qslerp(pelvis, chest, w * np.ones(FPS)))
    mid = (p["l_hea"] + p["r_hea"]) / 2
    side = p["l_hea"] - p["r_hea"]
    head = fix(frame(np.cross(p["front"] - mid, side), side), 0.0)
    put(["DEF-neck"], qslerp(chest, head, 0.5 * np.ones(FPS)))
    put(["DEF-head"], head)
    for S, s in (("L", "l"), ("R", "r")):
        b = lambda n: "DEF-%s.%s" % (n, S)
        put([b("shoulder")], chest)
        way = lambda a, z: rig.gpos[rig.idx[b(z)]] - rig.gpos[rig.idx[b(a)]]
        # Bein: Richtung aus den Messpunkten, Kniescharnier quer zum Bein (Becken und Knöchel gemittelt)
        ankle = p[s + "_anl"] - p[s + "_anm"]
        ankle = ankle if S == "L" else -ankle
        hinge = unit(unit(left) + 0.6 * unit(ankle))
        for n, z, d in (("thigh", "shin", p[s + "_kne"] - p[s + "_trc"]), ("shin", "foot", p[s + "_anl"] - p[s + "_kne"])):
            q = frame(-d, hinge)
            put([b(n)], qmul(q, qbetween(way(n, z)[None], np.array([[0, -1.0, 0]]))))
        ball = 0.5 * (p[s + "_mti"] + p[s + "_mtv"])
        toes = ball - p[s + "_hee"]
        out = (p[s + "_mtv"] - p[s + "_mti"]) * (1 if S == "L" else -1)
        out = out - np.array([0, 1.0, 0]) * out[:, 1:2] * 0.6
        q = frame(np.cross(toes, out), out)
        # flach im mittleren Stand: nimmt die Höhe der Messpunkte am Schuh heraus
        a, k = runs(con_r[S], True)[0]
        i = (a + np.arange(k)) % FPS
        pt = np.degrees(np.arcsin(np.clip(-qrot(q, np.array([0, 0, 1.0]))[:, 1], -1, 1)))
        q = qmul(q, qaxis([1, 0, 0], np.full(FPS, np.radians(-np.median(pt[i[k // 4:max(k // 4 + 1, k * 5 // 8)]])))))
        put([b("foot"), b("toe")], q)
        # Arm: Ellbogenachse aus Ober- und Unterarm (beim Laufen immer deutlich gebeugt), Hand folgt dem Unterarm
        wr = 0.5 * (p[s + "_wrm"] + p[s + "_wrl"])
        up, lo = unit(p[s + "_elb"] - p[s + "_acr"]), unit(wr - p[s + "_elb"])
        up = unit(up * np.array([spec.get("narrow", 0.55), 1.0, 1.0]))                     # Ellbogen näher am Körper: das Verstärken spreizt sie sonst ab
        ax = smooth(unit(np.cross(lo, up)), 1.0, True)
        u0, l0 = unit(way("upper_arm", "forearm")), unit(way("forearm", "hand"))
        # Ruhelage: T-Haltung, gebeugt wird nach vorn; Scharnier senkrecht
        a0 = np.array([0, 1.0, 0]) if S == "L" else np.array([0, -1.0, 0])
        for n, d, d0 in (("upper_arm", up, u0), ("forearm", lo, l0)):
            q = qmul(frame(d, ax), np.broadcast_to(qinv(frame(d0[None], a0[None])), (FPS, 4)))
            put([b(n)], q)
        # Hand: Daumen oben, Handfläche zum Körper (die Punkte am Handgelenk sind dafür zu ungenau)
        thumb = qrot(q, np.array([0, 0, 1.0]))
        want = np.array([0.35 if S == "R" else -0.35, 1.0, 0.0]) + 0.6 * thumb
        want = unit(want - lo * np.sum(want * lo, 1, keepdims=True))
        put([b("hand")], qmul(qbetween(thumb, want), q))
    g = {k: v / np.linalg.norm(v, axis=1, keepdims=True) for k, v in g.items()}
    if "amp" in spec:
        mc.amplify(rig, g, spec["amp"])
    mc.upright(rig, g, "F")
    if "knees" in spec:
        mc.knees(rig, g, con_r, *spec["knees"])
    if "elbow" in spec:
        mc.elbows(rig, g, spec["elbow"])
    mc.gaze(rig, g, spec.get("gaze", 5))
    hip = 0.5 * (p["l_trc"] + p["r_trc"]) * size
    hip[:, [0, 2]] -= hip[:, [0, 2]].mean(0)
    stride = belt * T * size * duty0 / duty * spec.get("stretch", 1.0)
    travel = np.zeros((FPS, 3))
    travel[:, 2] = np.arange(FPS) / FPS * stride
    body = Body(rig, g, hip + travel, True, travel)
    body.step = np.array([0, 0, stride])
    body.plant(con_r, spec.get("reach", 1.0), spec.get("rise", 0.0), 0.022)
    body.toes(con_r)
    body.twist()
    return body, con_r, {"stride": stride, "speed": belt, "cadence": 1 / T, "duty": duty0, "drop": body.drop, "turn": lean, "cost": jitter * 100, "frames": [spec.get("first", 60)]}
