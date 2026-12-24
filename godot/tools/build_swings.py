#!/usr/bin/env python3
"""Hiebe mit Schläger, Latte und Eisen für die Ich-Sicht (Auftrag 67): CMU-Aufnahmen → `data/hiebe.bin`.

    python3 godot/tools/build_swings.py --cache=/ordner        # lädt die gebrauchten Aufnahmen (nie ins Repo), baut alles

Quelle wie `build_punches.py` (CMU, dort auch die Rechnung). Baseballschlag für den Schläger, Holzhacken für Latte und Eisen. Je Bild (60/s, in Spielzeit): Griff vor dem Auge, Richtung zur Spitze, Richtung der Finger, Bewegung des Kopfes.
In der Aufnahme fehlt das Gerät: Es liegt quer durch die Faust, vom kleinen Finger zum Daumen und `TILT` Grad zu den Fingern geneigt.
Beschreibung: docs/haende.md, „Hiebe aus Aufnahmen“.
"""
import json
import os

import numpy as np

import build_punches as bp

OUT = os.path.join(bp.HERE, "..", "data", "hiebe")
TILT = 26.0
# Waffe: Trefferzeit und Dauer im Spiel (s), Hände, Aufnahmen (Datei, Bild des Treffers bei 120/s, Tempo gegen die Aufnahme)
SWINGS = {
	"bat": (0.24, 0.64, "LR", [("124_07", 346, 1.0), ("124_07", 1023, 1.0)]),
	"plank": (0.3, 0.76, "LR", [("80_71", 519, 1.0), ("80_71", 631, 1.0), ("80_71", 845, 1.0)]),
	"crowbar": (0.2, 0.52, "R", [("80_71", 417, 1.2), ("80_71", 735, 1.2)]),
}


def build(cache, src, t_hit, t_end, hands):
	name, hit, rate = src
	pos, rot = bp.load(bp.fetch(cache, name))
	n = int(round(t_end * bp.FPS)) + 1
	ids = hit + (np.arange(n) / bp.FPS - t_hit) * 120.0 * rate
	f = bp.heading(rot, hit - 70, hit - 40)          # Blick vor dem Schlag: dorthin, wo er treffen soll
	a, h = bp.view(pos, rot, ids, f)
	p, d, e = [], [], []
	for i, s in enumerate("LR"):
		if s not in hands:
			continue
		q = a[:, i, 9:13]
		x, y, z, w = q.T
		thumb = np.stack([1 - 2 * (y * y + z * z), 2 * (x * y + z * w), 2 * (x * z - y * w)], -1) * (1.0 if i == 0 else -1.0)
		fing = -np.stack([2 * (x * z + y * w), 2 * (y * z - x * w), 1 - 2 * (x * x + y * y)], -1)
		p.append(a[:, i, :3] + a[:, i, 3:6] * 0.3 + a[:, i, 6:9] * 0.3 + fing * 0.07)
		d.append(thumb)
		e.append(fing)
	p, d, e = (np.mean(v, 0) for v in (p, d, e))
	d = bp.unit(d)
	e = bp.unit(e - d * (e * d).sum(1)[:, None])
	c, s = np.cos(np.radians(TILT)), np.sin(np.radians(TILT))
	d, e = d * c + e * s, e * c - d * s
	return np.concatenate([bp.smooth(p, 2), bp.unit(bp.smooth(d, 2)), bp.unit(bp.smooth(e, 2)), h - h[0]], -1)


def main():
	cache = bp.opt("cache", "/tmp/cmu")
	head, blob, off = {"fps": bp.FPS, "clips": []}, [], 0
	for kind, (t_hit, t_end, hands, srcs) in SWINGS.items():
		for src in srcs:
			x = build(cache, src, t_hit, t_end, hands).astype("<f4")
			k = int(round(t_hit * bp.FPS))
			print("%-14s %s:%d  Treffer p %s d %s  Griff höchstens %.1f m/s" % (kind, src[0], src[1], np.round(x[k, :3], 2), np.round(x[k, 3:6], 2),
				np.linalg.norm(np.diff(x[:, :3], axis=0), axis=1).max() * bp.FPS))
			head["clips"].append({"kind": kind, "from": "%s:%d" % src[:2], "off": off, "n": len(x), "hit": t_hit})
			blob.append(x.tobytes())
			off += x.size
	with open(OUT + ".bin", "wb") as f:
		f.write(b"".join(blob))
	with open(OUT + ".json", "w") as f:
		json.dump(head, f, separators=(",", ":"))


if __name__ == "__main__":
	main()
