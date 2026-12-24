#!/usr/bin/env python3
"""Faustschläge echter Boxer für die Ich-Sicht (Auftrag 67): CMU-Aufnahmen → `data/schlaege.bin`.

    python3 godot/tools/build_punches.py --cache=/ordner        # lädt die gebrauchten Aufnahmen (nie ins Repo), baut alles

Quelle: CMU Graphics Lab Motion Capture Database (mocap.cs.cmu.edu), frei auch für kommerzielle Projekte, BVH-Fassung von Bruce Hahne.
Je Bild (60/s) und Arm: Schulter vor dem Auge, Richtung von Ober- und Unterarm, Drehung der Hand; dazu die Bewegung des Kopfes. Das Auge sitzt am
Kopf des Boxers, die Blickrichtung ist je Schlag fest (dorthin, wo die Faust trifft). Längen und Ziel setzt erst das Spiel (`scripts/hand_box.gd`).
Beschreibung: docs/haende.md, „Schläge aus Aufnahmen“.
"""
import json
import os
import sys
import urllib.request

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "data", "schlaege")
URL = "https://raw.githubusercontent.com/una-dinosauria/cmu-mocap/master/data/%03d/%s.bvh"
UNIT = 0.05644                  # Einheit der BVH-Fassung in Metern
FPS = 60
EYE = np.array([0.0, 0.075, 0.075])      # Auge über und vor dem Kopfgelenk (m: rechts, hoch, vor)

# Je Schlag: Aufnahme, Hand, Bild des Treffers (120/s, ohne die T-Haltung am Anfang), `t` = (Beginn, Treffer, Ende) der Bahn in Sekunden:
# Beginn und Ende im Spiel. `x`: so weit neben der Mitte bleibt die Faust beim Ausrichten des Blicks (m, zur Schlaghand).
CLIPS = {
	"jab": [("14_01", "L", 5335), ("14_02", "L", 753), ("14_03", "L", 5392), ("14_02", "L", 3054)],
	"over": [("14_01", "R", 2607), ("14_02", "R", 2820), ("14_03", "R", 2064), ("14_02", "R", 3533), ("14_01", "R", 1879)],
	"hook": [("14_01", "L", 2913), ("14_01", "R", 4486), ("14_02", "R", 1796), ("14_01", "R", 2855), ("14_01", "L", 2384), ("14_02", "L", 1987)],
	"upper": [("14_02", "R", 4078), ("14_03", "R", 1433), ("17_10", "L", 2259)],
	"body": [("14_03", "R", 3495), ("14_03", "L", 3519)],
	"heavy": [("14_03", "R", 3037), ("17_10", "R", 2167), ("14_03", "R", 2484)],
}
TIMES = {"jab": (0.14, 0.5), "over": (0.23, 0.78), "hook": (0.215, 0.76), "upper": (0.225, 0.78), "body": (0.2, 0.68), "heavy": (0.2, 0.86)}
PRE = 0.25                      # so viel steht vor dem Beginn mit drin (Ausholen des schweren Schlags)
GUARD = ("14_02", 5290, 5530)   # Deckung in Bewegung, wird zur Schleife


def opt(key, fallback):
	return next((a.split("=", 1)[1] for a in sys.argv if a.startswith("--" + key + "=")), fallback)


def fetch(cache, name):
	os.makedirs(cache, exist_ok=True)
	p = os.path.join(cache, name + ".bvh")
	if not os.path.exists(p):
		d = urllib.request.urlopen(URL % (int(name.split("_")[0]), name), timeout=120).read()
		with open(p, "wb") as f:
			f.write(d)
	return p


def load(path):
	"""BVH → Orte und Drehungen je Gelenk (Meter, 120 Bilder/s)"""
	with open(path) as f:
		lines = f.read().split("\n")
	names, par, off, ch, st, i = [], [], [], [], [], 0
	while not lines[i].startswith("MOTION"):
		t = lines[i].split()
		if t and t[0] in ("ROOT", "JOINT", "End"):
			names.append(t[1] if t[0] != "End" else names[-1] + "_end")
			par.append(st[-1] if st else -1)
			st.append(len(names) - 1)
			ch.append([])
			off.append(None)
		elif t and t[0] == "OFFSET":
			off[st[-1]] = np.array(t[1:4], float) * UNIT
		elif t and t[0] == "CHANNELS":
			ch[st[-1]] = t[2:]
		elif t and t[0] == "}":
			st.pop()
		i += 1
	n = int(lines[i + 1].split()[1])
	data = np.array(" ".join(lines[i + 3:i + 3 + n]).split(), float).reshape(n, -1)
	c, pos, rot = 0, [], []
	for k in range(len(names)):
		r, o = np.tile(np.eye(3), (n, 1, 1)), np.tile(off[k], (n, 1))
		for h in ch[k]:
			v, a = data[:, c], "XYZ".index(h[0])
			c += 1
			if h.endswith("position"):
				o[:, a] += v * UNIT
				continue
			m, w, b, d = np.zeros((n, 3, 3)), np.radians(v), (a + 1) % 3, (a + 2) % 3
			m[:, a, a] = 1.0
			m[:, b, b] = m[:, d, d] = np.cos(w)
			m[:, b, d], m[:, d, b] = -np.sin(w), np.sin(w)
			r = r @ m
		q = par[k]
		pos.append(o if q < 0 else pos[q] + np.einsum("nij,nj->ni", rot[q], o))
		rot.append(r if q < 0 else rot[q] @ r)
	return {a: pos[k][1:] for k, a in enumerate(names)}, {a: rot[k][1:] for k, a in enumerate(names)}


def smooth(x, half=3):
	"""leichte Glättung längs der Zeit (Savitzky-Golay dritten Grades: Spitzen bleiben)"""
	t = np.arange(-half, half + 1)
	w = np.linalg.pinv(np.vander(t, 4, increasing=True))[0]
	p = np.concatenate([x[:1]] * half + [x] + [x[-1:]] * half)
	return sum(w[j] * p[j:len(p) - 2 * half + j] for j in range(2 * half + 1))


def unit(v):
	return v / np.linalg.norm(v, axis=-1, keepdims=True)


def quat(m):
	"""Drehmatrizen (Spalten = Achsen) → Quaternionen x, y, z, w ohne Vorzeichensprung"""
	out = []
	for r in m:
		k = np.array([[r[0, 0] - r[1, 1] - r[2, 2], 0, 0, 0], [r[0, 1] + r[1, 0], r[1, 1] - r[0, 0] - r[2, 2], 0, 0],
			[r[0, 2] + r[2, 0], r[1, 2] + r[2, 1], r[2, 2] - r[0, 0] - r[1, 1], 0], [r[2, 1] - r[1, 2], r[0, 2] - r[2, 0], r[1, 0] - r[0, 1], np.trace(r)]])
		q = np.linalg.eigh(k / 3.0)[1][:, 3]
		out.append(-q if out and out[-1] @ q < 0 else q)
	return np.array(out)


def heading(rot, a, b):
	f = rot["Head"][max(a, 0):b, :, 2].mean(0) * [1, 0, 1]
	return f / np.linalg.norm(f)


def frame(f):
	"""Welt → Kamerabild (rechts, hoch, −Z vor) für die Blickrichtung `f`"""
	return np.array([np.cross(f, [0, 1, 0]), [0, 1, 0], -f])


def view(pos, rot, ids, f):
	"""alles für die Bilder `ids` (120/s, auch gebrochen) aus der Sicht des Boxers: [n, 2 Arme, 13] und Kopf [n, 6]"""
	lo, hi = int(ids[0]) - 8, int(ids[-1]) + 9
	pick = np.clip(np.arange(lo, hi), 0, len(pos["Head"]) - 1)
	m = frame(f)
	hr = m @ rot["Head"][pick]
	eye = pos["Head"][pick] + np.einsum("nij,j->ni", rot["Head"][pick], EYE * [-1, 1, 1])
	arms = []
	for s, sx in (("Left", 1.0), ("Right", -1.0)):
		sh, el, wr = (pos[s + k][pick] for k in ("Arm", "ForeArm", "Hand"))
		r = rot[s + "Hand"][pick]
		z = -r[:, :, 0] * sx                        # Finger zeigen in der T-Haltung nach außen; im Spiel ist das −Z der Hand
		y = r[:, :, 1]
		h = np.stack([np.cross(y, z), y, z], -1)
		parts = [smooth((sh - eye) @ m.T), unit(smooth(unit(el - sh) @ m.T)), unit(smooth(unit(wr - el) @ m.T)), unit(smooth(quat(m @ h)))]
		arms.append(np.concatenate(parts, -1))
	yaw = np.arctan2(-hr[:, 0, 2], -hr[:, 2, 2])      # Kopf schaut entlang seiner +Z-Achse
	pitch = np.arcsin(np.clip(hr[:, 1, 2], -1, 1))
	roll = -np.arcsin(np.clip(hr[:, 1, 0], -1, 1))
	head = smooth(np.concatenate([np.degrees(np.stack([pitch, yaw, roll], -1)), eye @ m.T], -1), 6)
	at = np.asarray(ids) - lo
	k, u = at.astype(int), (at - at.astype(int))[:, None]
	a = np.stack(arms, 1)
	a = a[k] * (1 - u[..., None]) + a[k + 1] * u[..., None]
	for c in (slice(3, 6), slice(6, 9), slice(9, 13)):
		a[..., c] = unit(a[..., c])
	return a, head[k] * (1 - u) + head[k + 1] * u


def clip(cache, kind, src):
	name, side, hit = src[:3]
	pos, rot = load(fetch(cache, name))
	t_hit, t_end = TIMES[kind]
	n = int(round((PRE + t_end) * FPS)) + 1
	ids = hit + (np.arange(n) / FPS - PRE - t_hit) * 120.0
	f = heading(rot, hit - 20, hit + 10)
	i = 0 if side == "L" else 1
	# Blick so drehen, dass die Faust fast in der Mitte trifft (höchstens 24°): Den Rest zieht das Spiel zum Fadenkreuz
	for _ in range(3):
		a, _h = view(pos, rot, np.array([hit, hit + 1.0]), f)
		p = a[0, i, :3] + a[0, i, 3:6] * 0.3 + a[0, i, 6:9] * 0.33
		w = np.clip(np.arctan2(p[0] - (0.04 if i else -0.04), -p[2]), -0.42, 0.42) * 0.8
		f = f * np.cos(w) + np.cross(f, [0, 1, 0]) * np.sin(w)
	a, h = view(pos, rot, ids, f)
	h = h - h[int(PRE * FPS)]
	return a, h, i


def guard(cache):
	"""Deckung als Schleife: Ende läuft über eine halbe Sekunde in den Anfang"""
	name, lo, hi = GUARD
	pos, rot = load(fetch(cache, name))
	over = 30
	ids = np.arange(lo, hi, 2.0)
	a, h = view(pos, rot, ids, heading(rot, lo, hi))
	n = len(ids) - over
	w = (0.5 - 0.5 * np.cos(np.pi * np.arange(over) / over))
	b = a[:n].copy()
	b[:over] = a[n:] * (1 - w[:, None, None]) + a[:over] * w[:, None, None]
	for c in (slice(3, 6), slice(6, 9), slice(9, 13)):
		b[..., c] = unit(b[..., c])
	return b, np.zeros((n, 6)), 0


def main():
	cache = opt("cache", "/tmp/cmu")
	head, blob, off = {"fps": FPS, "pre": PRE, "clips": []}, [], 0
	for kind, src in [("guard", GUARD)] + [(k, s) for k, v in CLIPS.items() for s in v]:
		a, h, side = guard(cache) if kind == "guard" else clip(cache, kind, src)
		d = np.concatenate([a.reshape(len(a), 26), h], -1).astype("<f4")
		head["clips"].append({"kind": kind, "side": side, "from": "%s:%s" % (src[0], src[2] if kind != "guard" else src[1]), "off": off, "n": len(d)})
		blob.append(d.tobytes())
		off += d.size
		v = np.linalg.norm(np.diff(a[:, side, :3] + a[:, side, 3:6] * 0.3 + a[:, side, 6:9] * 0.33, axis=0), axis=1) * FPS
		print("%-6s %s %d Bilder, Faust höchstens %.1f m/s" % (kind, head["clips"][-1]["from"], len(d), v.max()))
	with open(OUT + ".bin", "wb") as f:
		f.write(b"".join(blob))
	with open(OUT + ".json", "w") as f:
		json.dump(head, f, separators=(",", ":"))


if __name__ == "__main__":
	main()
