#!/usr/bin/env python3
"""Echte Hände mit Unterarm für die Ego-Sicht (Stil `echt`, Auftrag 66).

    python3 tools/build_hands_real.py                          # aus tools/hands_src/hand_real.npz, rund eine Minute
    python3 tools/build_hands_real.py --quelle=<…>.blend       # Form neu aus dem Paket von Blender Studio holen (braucht das Python-Paket bpy)

Quelle der Form: „Human Base Meshes“ v1.4.1, Blender Studio, CC0 (https://www.blender.org/download/demo-files/, Körper `GEO-body_male_realistic`).
Im Repo liegt nur der daraus geschnittene rechte Arm. Falten, Adern, Nägel und Hautfarbe entstehen in `hands_real/bake.py`, keine Fotos.
Schritte: extract (Arm ausschneiden), frame (Achsen), rest (Gelenke, Gewichte, gestreckte Finger), bake (Texturen), export (Dateien des Spiels).
Danach `godot --headless --path godot --import`; ändern sich Maße, die Griffe mit `tools/tune_grips.gd` neu suchen. Braucht numpy, scipy, numba, Pillow."""
import os, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "hands_src", "hand_real.npz")
STEPS = os.path.join(HERE, "hands_real")


def main() -> None:
    blend = next((a[9:] for a in sys.argv[1:] if a.startswith("--quelle=")), "")
    with tempfile.TemporaryDirectory() as work:
        run = lambda step, *args: subprocess.run([sys.executable, "-W", "ignore", os.path.join(STEPS, step + ".py"), *args], cwd=work, check=True)
        if blend:
            run("extract", os.path.abspath(blend))
            shutil.copy(os.path.join(work, "hand_src.npz"), SRC)
        else:
            shutil.copy(SRC, os.path.join(work, "hand_src.npz"))
        for step in ("frame", "rest", "bake", "export"):
            print("==", step, flush=True)
            run(step)


main()
