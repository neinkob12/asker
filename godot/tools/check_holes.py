"""Prüft die Löcher in den Hauswänden (build_facades.py, docs/haeuser.md): Fläche stimmt, Loch ist leer, ohne Liste bleibt die Wand gleich.
   python3 godot/tools/check_holes.py    # schreibt nichts"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import build_facades as bf  # noqa: E402

LN, P, Q, U, N = 10.0, (3.0, 4.0), (9.0, 12.0), (0.6, 0.8), (0.8, -0.6)
errors = 0


class Pieces:
    def __init__(self):
        self.rects = []

    def add(self, v, tri, n3, col, uv, uv2):
        self.rects.append(uv)


def run(holes, top):
    bf.HOLES[:] = holes
    out = Pieces()
    bf.wall_open(out, P, Q, N, 1.0, (0, 0), LN, 0, (1, 1, 1), top)
    return out.rects


def area(rects):
    return sum((r[1][0] - r[0][0]) * ((r[3][1] - r[0][1]) + (r[2][1] - r[1][1])) / 2 for r in rects)


def check(name, ok):
    global errors
    errors += not ok
    print(f"  {'OK    ' if ok else 'FEHLER'} {name}")


def hole(a, b, y0, y1, off=0.0):
    at = lambda t: [P[0] + U[0] * t + N[0] * off, P[1] + U[1] * t + N[1] * off]  # noqa: E731
    return {"von": at(b), "bis": at(a), "y0": y0, "y1": y1}


full = (12.0 + 14.0) / 2 * LN
check("ohne Liste ein Stück", len(run([], (12.0, 14.0))) == 1)
shop = [hole(2, 3, 0, 2.4, 0.2), hole(3.5, 7, 0.5, 3)]
rects = run(shop, (12.0, 14.0))
check("Fläche ohne Tür und Schaufenster", abs(area(rects) - (full - 2.4 - 3.5 * 2.5)) < 1e-6)
for t, y, want in ((2.5, 1.0, False), (5.0, 1.0, False), (5.0, 0.2, True), (3.2, 1.0, True), (2.5, 5.0, True)):
    hit = any(r[0][0] < t < r[1][0] and r[0][1] < y < min(r[2][1], r[3][1]) for r in rects)
    check(f"bei {t} m, Höhe {y} m ist {'Wand' if want else 'nichts'}", hit == want)
check("Loch an einer anderen Wand zählt nicht", len(run([hole(2, 3, 0, 2.4, 1.0)], (12.0, 14.0))) == 1)
rects = run([hole(8, 12, 0, 2)], (12.0, 14.0))
check("Loch über die Naht: diese Hälfte lässt ihren Teil aus", abs(area(rects) - (full - 4.0)) < 1e-6)
at = [P[0] + U[0] * 5, P[1] + U[1] * 5]
check("Loch quer zur Wand zählt nicht", len(run([{"von": [at[0] - N[0] * 0.3, at[1] - N[1] * 0.3], "bis": [at[0] + N[0] * 0.3, at[1] + N[1] * 0.3], "y0": 0, "y1": 2}], (12.0, 14.0))) == 1)
print(f"check_holes: {errors} Fehler")
sys.exit(1 if errors else 0)
