#!/usr/bin/env python3
"""Angst vor der Waffe (Auftrag 66, zweite Runde): aufgenommene Szenen -> data/angst.json (gelesen von `PanicPose`).

    python3 godot/tools/build_panic.py [--zip=<schon geladenes Archiv>]

Quelle: „Emotional body motion data“, Jung, Cho, Kim, Kim, Kim (doi 10.5281/zenodo.10052504, CC BY 4.0): Laien spielen fünf Sekunden lang ein
Gefühl, 19 Punkte je Bild, 30 Bilder je Sekunde. Gebraucht werden wenige Szenen „fearful“ (…_6) und je Person die ruhige Haltung (…_7); geladen
wird nur dieser Teil. In den Tabellen sind linke und rechte Arme vertauscht benannt (die Beine nicht), das wird hier gerichtet (`JOINTS`).

Je Bild 22 Werte im Raum des Körpers (Y oben, Blick +Z, links +X), Winkel im Bogenmaß als Unterschied zur ruhigen Haltung derselben Person:
  0 Hüfte tiefer (Anteil der Beinlänge)  1–6 Neigung vor und zur Seite: Bauch, Brust, Kopf  7 Brust gedreht  8, 9 Schulter hochgezogen (L, R;
  Anteil der Armlänge)  10–15 Handgelenk und Ellbogen links, vom Schultergelenk aus (Anteil der Armlänge)  16–21 dasselbe rechts
"""
import csv
import io
import json
import os
import sys
import zipfile

import numpy as np

import mocap_source as src

URL = "https://zenodo.org/records/10052504/files/Emotional%20Body%20Motion%20Data.zip"
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "data/angst.json")
JOINTS = ("Hips Spine Spine1 Neck Head RightShoulder RightArm RightForeArm RightHand LeftShoulder LeftArm LeftForeArm LeftHand "
          "RightUpLeg RightLeg RightFoot LeftUpLeg LeftLeg LeftFoot").split()

# Szene -> (Aufnahme, Beginn des Schrecks, ab hier Schleife); Bilder, 30 je Sekunde
CLIPS = {
    "up": {"zuckt": ("22_1_4_6", 0, 40), "gesicht": ("7_3_2_6", 8, 42), "duckt": ("5_4_2_6", 8, 30), "starr": ("6_4_3_6", 4, 26),
           "wehrt": ("22_4_3_6", 5, 26), "krumm": ("17_3_3_6", 4, 28)},
    "duck": {"klein": ("17_4_4_6", 4, 45)},
}
FADE = 14


def read(z, name):
    rows = list(csv.reader(io.TextIOWrapper(z.open(name + ".csv"), "utf-8-sig")))
    return np.array([[float(v) for v in r[1:]] for r in rows[1:]]).reshape(-1, 19, 3)


def smooth(a, sigma):
    r = int(sigma * 3) + 1
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / sigma) ** 2)
    k /= k.sum()
    p = np.pad(a, [(r, r)] + [(0, 0)] * (a.ndim - 1), mode="edge")
    return np.apply_along_axis(lambda v: np.convolve(v, k, "valid"), 0, p)


def measure(a):
    """Rohwerte je Bild im Raum des Körpers"""
    p = {j: a[:, i] for i, j in enumerate(JOINTS)}
    side = (p["LeftUpLeg"] - p["RightUpLeg"]) / 0.2 + (p["LeftArm"] - p["RightArm"]) / 0.35
    front = smooth(np.cross(side, [0, 1, 0]), 9)
    yaw = np.arctan2(front[:, 0], front[:, 2])
    c, s = np.cos(yaw), np.sin(yaw)

    def turn(v):
        return np.stack([v[:, 0] * c - v[:, 2] * s, v[:, 1], v[:, 0] * s + v[:, 2] * c], 1)

    def tilt(lo, hi):
        v = turn(p[hi] - p[lo])
        return np.arctan2(v[:, 2], v[:, 1]), np.arctan2(-v[:, 0], np.hypot(v[:, 1], v[:, 2]))

    def dist(i, k):
        return np.median(np.linalg.norm(p[i] - p[k], axis=1))

    leg = dist("LeftUpLeg", "LeftLeg") + dist("LeftLeg", "LeftFoot")
    arm = dist("LeftArm", "LeftForeArm") + dist("LeftForeArm", "LeftHand")
    foot = np.minimum(p["LeftFoot"][:, 1], p["RightFoot"][:, 1])
    out = [(p["Hips"][:, 1] - np.median(foot)) / leg]
    for lo, hi in (("Hips", "Spine1"), ("Spine1", "Neck"), ("Neck", "Head")):
        out += list(tilt(lo, hi))
    sh = turn(p["LeftArm"] - p["RightArm"])
    out.append(np.arctan2(-sh[:, 2], sh[:, 0]))
    for q in ("Left", "Right"):
        out.append((p[q + "Arm"][:, 1] - p["Spine1"][:, 1]) / arm)
    for q in ("Left", "Right"):
        for j in ("Hand", "ForeArm"):
            out += list(turn(p[q + j] - p[q + "Arm"]).T / arm)
    return np.stack(out, 1)


def main():
    path = next((a[6:] for a in sys.argv[1:] if a.startswith("--zip=")), "")
    z = zipfile.ZipFile(path if path else io.BufferedReader(src._Remote(URL), 1 << 20))
    data = {"about": "Emotional body motion data (Jung, Cho, Kim, Kim, Kim; doi 10.5281/zenodo.10052504, CC BY 4.0), bearbeitet: Ausschnitte, "
                     "auf die Figuren uebertragen, zu Schleifen geschlossen", "fps": 30, "width": 22, "clips": {}}
    for mode, clips in CLIPS.items():
        data["clips"][mode] = {}
        for name, (rec, start, loop) in clips.items():
            calm = np.median(measure(read(z, rec[:-1] + "7")), axis=0)
            m = measure(read(z, rec))
            m[:, 0] = np.maximum(calm[0] - m[:, 0], -0.01)
            m[:, 1:8] -= calm[1:8]
            m[:, 8:10] -= calm[8:10]
            m = smooth(m, 0.7)[start:]
            loop -= start
            k = np.linspace(0, 1, FADE)[:, None]             # Ende in den Anfang der Schleife blenden
            k = k * k * (3 - 2 * k)
            m[-FADE:] = m[-FADE:] * (1 - k) + m[loop - FADE:loop] * k
            data["clips"][mode][name] = {"loop": loop, "rows": len(m), "v": [int(round(v * 1000)) for v in m.ravel()]}
            print("%-5s %-8s %3d Bilder, Schleife ab %d | Hüfte bis −%.2f, Neigung bis %.0f°, Hände hoch %.2f / %.2f" % (
                mode, name, len(m), loop, m[:, 0].max(), np.degrees(m[:, 3].max()), m[loop:, 11].mean(), m[loop:, 17].mean()))
    with open(OUT, "w") as f:
        json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
    print(OUT, os.path.getsize(OUT) // 1024, "KB")


if __name__ == "__main__":
    main()
