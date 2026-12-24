"""Rinden der neuen Bäume (Auftrag 68) als kachelbare Karten in assets/platz/natur/.  Aufruf: python3 tools/platz/build_bark.py [--cache=/tmp/ph]

platane: Borke in Platten, gerechnet (Voronoi mit verzerrten Rändern) über dem Foto `bark_platanus` (Poly Haven, CC0): cremefarbene junge Rinde,
         darüber olivgrüne und graubraune Schuppen, die Stufen haben. Unten am Stamm mischt der Shader die krustige Borke des Fotos dazu.
rinde:   Foto `bark_brown_02` (Poly Haven, CC0) für Ahorn, Linde, Robinie, Pappel. birke: gerechnet (weiß, dunkle Querrisse)."""
import io
import os
import sys
import urllib.request
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree

CACHE = next((a.split("=")[1] for a in sys.argv if a.startswith("--cache=")), "/tmp/ph")
OUT = Path(__file__).resolve().parents[2] / "assets/platz/natur"


def photo(name, kind, n):
    os.makedirs(CACHE, exist_ok=True)
    p = f"{CACHE}/{name}_{kind}.jpg"
    if not os.path.exists(p):
        req = urllib.request.Request(f"https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/{name}/{name}_{kind}_2k.jpg", headers={"User-Agent": "asset-build/1.0"})
        open(p, "wb").write(urllib.request.urlopen(req).read())
    return np.asarray(Image.open(p).convert("RGB").resize((n, n), Image.LANCZOS), np.float32) / 255


def noise(n, scale, seed, stretch=1.0):
    """Kachelbares Rauschen, Mittel 0, Streuung 1; `scale` in Bildpunkten."""
    g = np.random.default_rng(seed).standard_normal((n, n))
    f = gaussian_filter(g, (scale * stretch, scale), mode="wrap")
    return (f - f.mean()) / f.std()


def cells(n, count, seed, warp, stretch):
    """Voronoi, kachelbar: je Bildpunkt die Zufallszahl seiner Zelle und der Abstand zum Rand (Bildpunkte)."""
    rng = np.random.default_rng(seed)
    pts = rng.random((count, 2)) * (1, stretch)
    y, x = np.mgrid[0:n, 0:n] / n
    wx = noise(n, n / 60, seed + 1) * warp + noise(n, n / 260, seed + 2) * warp * 0.3
    wy = noise(n, n / 60, seed + 3) * warp + noise(n, n / 260, seed + 4) * warp * 0.3
    q = np.stack([(x + wx) % 1.0, ((y + wy) % 1.0) * stretch], -1).reshape(-1, 2)
    d, i = cKDTree(pts, boxsize=(1, stretch)).query(q, k=2, workers=-1)
    return rng.random(count)[i[:, 0]].reshape(n, n), ((d[:, 1] - d[:, 0]) * n).reshape(n, n)


def normal(h, strength):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    dy = (np.roll(h, 1, 0) - np.roll(h, -1, 0)) * strength
    n = np.stack([-dx, -dy, np.ones_like(h)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


def blend_n(a, b):
    n = np.stack([a[..., 0] + b[..., 0], a[..., 1] + b[..., 1], a[..., 2] * b[..., 2]], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


def save(name, rgb, nrm, rough, q=90):
    OUT.mkdir(parents=True, exist_ok=True)
    Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8)).save(OUT / f"{name}_farbe.jpg", quality=q, subsampling=0)
    f = np.dstack([nrm[..., 0] * 0.5 + 0.5, nrm[..., 1] * 0.5 + 0.5, rough])
    Image.fromarray((np.clip(f, 0, 1) * 255).astype(np.uint8)).save(OUT / f"{name}_flaeche.jpg", quality=q, subsampling=0)


def detail(name, n):
    """Helligkeit des Fotos ohne grobe Flecken (Mittel 1), Normale, Rauheit."""
    d = photo(name, "diff", n)
    lum = d.mean(-1)
    fine = lum / (gaussian_filter(lum, n / 24, mode="wrap") + 1e-3)
    nn = photo(name, "nor_gl", n) * 2 - 1
    return d, fine, nn / np.linalg.norm(nn, axis=-1, keepdims=True), photo(name, "arm", n)[..., 1]


def platane(n=2048):
    d, fine, pn, pr = detail("bark_platanus", n)
    col = np.zeros((n, n, 3), np.float32) + np.array((0.63, 0.61, 0.50), np.float32)          # junge Rinde
    col *= (1 + 0.05 * noise(n, n / 30, 1))[..., None]
    col = col + noise(n, n / 14, 2)[..., None] * np.array((0.012, 0.012, 0.002))
    h = np.zeros((n, n), np.float32)
    layers = [(170, 0.55, (0.545, 0.53, 0.42), 3, 0.012, 1.0), (330, 0.42, (0.455, 0.44, 0.36), 5, 0.011, 1.2), (600, 0.24, (0.37, 0.34, 0.275), 9, 0.009, 1.5)]
    for count, cover, tone, seed, warp, thick in layers:
        rnd, edge = cells(n, count, seed * 11, warp, 0.62)
        patch = noise(n, n / 9, seed * 7) * 0.16
        on = np.clip((cover + patch - rnd) * 40, 0, 1)
        # Nachbarplatten liegen aneinander: nur dort eine Stufe, wo die Maske wechselt
        on = gaussian_filter(on, 0.9, mode="wrap")
        shade = (0.90 + 0.2 * rnd / cover)[..., None]
        col = col * (1 - on[..., None]) + np.array(tone, np.float32) * shade * on[..., None]
        h += on * thick
        ring = np.clip(gaussian_filter(on, 5, mode="wrap") - on, 0, 1) * 2.2                    # Schatten neben der Schuppe
        col *= (1 - 0.42 * np.clip(ring, 0, 1))[..., None]
    col *= np.clip(0.62 + 0.38 * fine, 0.4, 1.4)[..., None]
    pock = noise(n, 3.2, 77)                                                                     # Poren
    col *= (1 - 0.30 * np.clip(pock - 2.0, 0, 1))[..., None]
    pn2 = pn.copy()
    pn2[..., :2] *= 0.42
    nrm = blend_n(normal(gaussian_filter(h, 1.1, mode="wrap") + 0.05 * noise(n, 5, 5), 1.7), pn2 / np.linalg.norm(pn2, axis=-1, keepdims=True))
    save("platane", col, nrm, np.clip(0.78 + 0.12 * (pr - pr.mean()) / pr.std() * 0.3, 0.5, 1))
    d = d * (0.30 / d.mean())                                                                    # Borke am Fuß, heller als im Foto
    d = d.mean(-1, keepdims=True) * 0.6 + d * 0.4
    save("borke", d * (0.40 / d.mean()) * np.array((1.0, 0.98, 0.86)), pn, pr)


def rinde(n=1024):
    d, _, pn, pr = detail("bark_brown_02", n)
    grey = d.mean(-1, keepdims=True)
    d = (grey * 0.55 + d * 0.45)
    save("rinde", d * (0.27 / d.mean()), pn, pr)


def birke(n=1024):
    col = np.zeros((n, n, 3), np.float32) + np.array((0.78, 0.76, 0.71), np.float32)
    col *= (1 + 0.05 * noise(n, n / 40, 3))[..., None]
    line = noise(n, 26, 5, 0.09)                                                                 # Querrisse
    lent = np.clip((line - 1.75) * 3, 0, 1)
    rnd, _ = cells(n, 34, 9, 0.02, 1.0)
    dark = np.clip((noise(n, 30, 8, 0.45) + 0.35 * noise(n, 5, 18) - 2.35) * 3, 0, 1)
    for m, tone in ((lent, (0.25, 0.22, 0.2)), (dark, (0.10, 0.095, 0.09))):
        col = col * (1 - m[..., None]) + np.array(tone, np.float32) * m[..., None]
    save("birke", col, normal(-gaussian_filter(lent + dark * 1.5, 1.2, mode="wrap") + 0.04 * noise(n, 4, 6), 1.2), 0.62 + 0.3 * np.clip(lent + dark, 0, 1))


if __name__ == "__main__":
    with ProcessPoolExecutor() as ex:
        for job in [ex.submit(f) for f in (platane, rinde, birke)]:
            job.result()
