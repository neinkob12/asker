#!/usr/bin/env python3
"""Vorzeige-Platz, realistische Leute (Auftrag 68, Session B; docs/platz/figuren.md).

Baut aus MakeHuman-Daten (Grundnetz, Formen, Häute: CC0; einzelne Kleider CC BY, siehe assets/LIZENZ.md) Menschen an unserem Skelett:
  python3 godot/tools/build_people_echt.py --ziel=/tmp/leute [--nur=m1,f2] [--texturen]
  godot --headless --path godot --script res://tools/build_people_echt.gd -- --quelle=/tmp/leute
  python3 godot/tools/build_people_echt.py --ziel=/tmp/leute --packen [--nur=…]
Umgebung: MH_DIR (Ordner mit den entpackten Paketen von files.makehumancommunity.org/asset_packs), MPFB_DATA (data-Ordner von MPFB).
Braucht bpy, numpy, scipy, pillow, meshoptimizer, zstandard. Wer aussieht wie: tools/platz_leute/leute.py.
"""
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "platz_leute")]
import bpy  # noqa: E402,F401
import numpy as np  # noqa: E402

import build_people as bp  # noqa: E402
import haut  # noqa: E402
import leute  # noqa: E402
import mh  # noqa: E402
import netz  # noqa: E402


def args():
    a = {}
    for x in sys.argv[1:]:
        if x.startswith("--"):
            k, _, v = x[2:].partition("=")
            a[k] = v or "1"
    return a


def one(job):
    key, out = job
    info = netz.build(key, leute.PEOPLE[key], bp, out)
    print("fertig", key, json.dumps(info["tris"]), flush=True)
    return info


def pack(key, src):
    """`<name>.roh` -> `assets/platz/leute/<name>.netz`: 8 Byte Länge, dann Zstandard (Godots eigenes `.res` packt nur in 4-KB-Stücken)."""
    import zstandard
    raw = open(os.path.join(src, key + ".roh"), "rb").read()
    out = zstandard.ZstdCompressor(level=19, write_content_size=True).compress(raw)
    open(os.path.join(os.path.dirname(HERE), "assets/platz/leute", key + ".netz"), "wb").write(len(raw).to_bytes(8, "little") + out)
    return len(out)


if __name__ == "__main__":
    A = args()
    out = A["ziel"]
    os.makedirs(out, exist_ok=True)
    keys = [k for k in leute.PEOPLE if "nur" not in A or k.split("_")[0] in A["nur"].split(",") or k in A["nur"].split(",")]
    if "packen" in A:
        from concurrent.futures import ThreadPoolExecutor
        with ThreadPoolExecutor(3) as ex:
            print("%.1f MB" % (sum(ex.map(lambda k: pack(k, out), keys)) / 1e6))
        sys.exit(0)
    if "texturen" in A:
        haut.textures(os.path.join(os.path.dirname(HERE), "assets/platz/leute"), A.get("nur", ""))
    if "netze" in A or "texturen" not in A:
        if len(keys) == 1:
            one((keys[0], out))
        else:
            # je Person ein eigenes Programm (bpy verträgt keine Kinder), höchstens `--kerne` zugleich
            run, bad = [], 0
            for k in keys:
                while len(run) >= int(A.get("kerne", 4)):
                    bad += run.pop(0).wait() != 0
                run.append(subprocess.Popen([sys.executable, os.path.abspath(__file__), "--ziel=" + out, "--nur=" + k]))
            bad += sum(p.wait() != 0 for p in run)
            sys.exit(1 if bad else 0)
