"""Baut alle Dinge der Läden „Handel und Dienste“ und die Tafeln, Stühle, Tische, Regale für alle (Auftrag 64, docs/laeden-innen.md):
assets/shops/handel.glb, handel.json, handel.jpg. Danach `godot --headless --path godot --import`. Gleiche Eingabe, gleiche Dateien.

  python3 tools/build_shop_retail.py            alles
"""
import importlib
import math
import os

import numpy as np

import shopkit
from shopretail_kit import make_sheet

MODULES = ["shopretail_base", "shopretail_buch", "shopretail_pflege", "shopretail_amt", "shopretail_mode", "shopretail_dienst", "shopretail_technik", "shopretail_garten"]


BUILDERS = []


class Job:
    """Verweis auf einen Bauer: Der Prozess-Pool kann nur Namen verschicken, keine Lambdas."""

    def __init__(self, k):
        self.k = k

    def __call__(self):
        return BUILDERS[self.k]()


def sparsam():
    """Farben, Normalen, Bildlagen und Punkte auf sinnvolle Stufen runden: Das Modell sieht gleich aus, die Datei packt git viel kleiner."""
    voll = shopkit.Primitive

    def rund(mat, pos, idx, nrm, col, uv, uv2):
        r = lambda a, n: np.round(np.asarray(a, np.float64) * n) / n
        return voll(mat, r(pos, 8192), idx, r(nrm, 64), r(col, 256), r(uv, 8192), uv2)

    shopkit.Primitive = rund


# Was man nie sieht, wird nicht gebaut: Regalware nur von vorn und von oben (Klettern), nie die Rückseite am Regal, Blumeneimer von allen Seiten, aber nie von unten.
VORN = ("reihe_", "flakonreihe_", "gondel")
RUNDUM = ("blumeneimer_", "topfreihe_", "strauss_")


def unsichtbar(p, fest, rundum):
    """Dreiecke, die aus keiner möglichen Blickrichtung frei zu sehen sind (Rückseiten, Böden, Verdecktes in der zweiten Reihe)."""
    import trimesh
    from trimesh.ray.ray_pyembree import RayMeshIntersector
    pos, tri = fest[0], fest[2]
    n = 420
    k = np.arange(n) + 0.5
    y, a = 1 - 2 * k / n, math.pi * (1 + 5 ** 0.5) * k
    dirs = np.column_stack([np.cos(a) * np.sqrt(1 - y * y), y, np.sin(a) * np.sqrt(1 - y * y)])
    dirs = dirs[(dirs[:, 1] > -0.15) & (dirs[:, 1] < 0.97)] if rundum else dirs[((dirs[:, 2] > 0.26) & (dirs[:, 1] > -0.93)) | (dirs[:, 1] > 0.5)]
    ray = RayMeshIntersector(trimesh.Trimesh(pos, tri, process=False))
    q = pos[tri]
    g = np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0])
    g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-12)
    seen = np.zeros(len(tri), bool)
    ecken = [(1 / 3, 1 / 3, 1 / 3)] + [w for i in range(3) for w in (np.roll((0.9, 0.05, 0.05), i), np.roll((0.04, 0.48, 0.48), i))]
    for w in ecken:                                      # sieben Punkte je Dreieck
        o = np.einsum("k,nkj->nj", np.asarray(w), q) + g * 0.00015
        for d in dirs:
            i = np.nonzero(~seen & (g @ d > 0.01))[0]
            if len(i):
                seen[i[~ray.intersects_any(o[i], np.repeat(d[None], len(i), 0))]] = True
    return ~seen


def verdecktes_weg():
    """Nach der Verdeckung (Schatten bleiben gleich), vor der fernen Stufe."""
    alt = shopkit._occlude

    def neu(p, meshes):
        alt(p, meshes)
        rundum = p.name.startswith(RUNDUM)
        if "fest" not in meshes or not (rundum or p.name.startswith(VORN)):
            return
        fest = meshes["fest"]
        tri = fest[2][~unsichtbar(p, fest, rundum)]
        used = np.unique(tri)
        re = np.zeros(len(fest[0]), int)
        re[used] = np.arange(len(used))
        for k in (0, 1, 3, 4, 5):
            fest[k] = fest[k][used]
        fest[2] = re[tri]

    shopkit._occlude = neu


def main():
    sparsam()
    verdecktes_weg()
    builders = BUILDERS
    for m in MODULES:
        if os.path.exists(os.path.join(os.path.dirname(os.path.abspath(__file__)), m + ".py")):
            builders += importlib.import_module(m).BUILD
    sheet = make_sheet()
    imp = os.path.join(shopkit.OUT, "handel.jpg.import")
    rows = -(-len(sheet.pages) // shopkit.COLS)
    if os.path.exists(imp) and f"slices/vertical={rows}\n" not in open(imp).read():
        os.remove(imp)                                   # andere Zahl an Feldern: Import neu anlegen
    # das Bild ist schon gepackt; write_all packt sonst ein zweites Mal
    sheet.pack = lambda: None
    shopkit.write_all("handel", [Job(k) for k in range(len(builders))], sheet)


if __name__ == "__main__":
    main()
