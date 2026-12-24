#!/usr/bin/env python3
"""Himmel für den Vorzeige-Platz (Auftrag 68, docs/platz/licht.md): macht aus den HDR-Aufnahmen von Poly Haven (CC0) fünf Halbkugeln.
Je Himmel: Sonne in die Bildmitte gedreht, Sonnenscheibe gekappt (die Sonne rechnet das Spiel selbst), auf Beleuchtung 1 gebracht, nur die obere Hälfte.
Danach packt `tools/build_himmel.gd` die fertigen BC6H-Blöcke (assets/platz/licht/himmel_*.res, je rund 5 MB).

  python3 tools/build_himmel.py /tmp/himmel && godot --headless --path . --script res://tools/build_himmel.gd -- --ordner=/tmp/himmel
"""
import os
import sys
import urllib.request

import numpy as np

URL = "https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/4k/{n}_puresky_4k.hdr"
# Name -> Aufnahme, Kappung (Vielfaches der mittleren Helligkeit), Farbfaktor
SKIES = {
    "tag": ("kloofendal_48d_partly_cloudy", 30.0, (1.0, 1.04, 0.98)),
    "gold": ("kloppenheim_06", 30.0, (1.0, 1.0, 1.0)),
    "blau": ("qwantani_dusk_1", 14.0, (1.0, 1.0, 1.0)),
    "nacht": ("kloppenheim_07", 14.0, (1.0, 1.0, 1.0)),
    "grau": ("overcast_soil", 6.0, (0.97, 1.0, 1.03)),
}


def read(path):
    """Radiance-Datei (RGBE, lauflängenkodiert) als float32 (Höhe, Breite, 3)."""
    b = open(path, "rb").read()
    i = b.index(b"\n\n") + 2
    j = b.index(b"\n", i)
    d = b[i:j].split()
    h, w = int(d[1]), int(d[3])
    buf = np.frombuffer(b, np.uint8)
    p = j + 1
    out = np.empty((h, 4, w), np.uint8)
    for y in range(h):
        p += 4
        for c in range(4):
            x, row = 0, out[y, c]
            while x < w:
                n = int(buf[p])
                p += 1
                if n > 128:
                    n -= 128
                    row[x:x + n] = buf[p]
                    p += 1
                else:
                    row[x:x + n] = buf[p:p + n]
                    p += n
                x += n
    o = out.transpose(0, 2, 1).astype(np.float32)
    return o[..., :3] * np.exp2(o[..., 3:] - 136.0)


W4 = np.array([0, 4, 9, 13, 17, 21, 26, 30, 34, 38, 43, 47, 51, 55, 60, 64], np.float32) / 64.0


def bc6h(img):
    """BC6H ohne Vorzeichen, nur Modus 11 (ein Feld, zwei Enden mit 10 Bit, 16 Stufen): für Himmel genau genug und in Sekunden fertig."""
    h, w, _ = img.shape
    ph, pw = max(4, (h + 3) // 4 * 4), max(4, (w + 3) // 4 * 4)
    img = np.pad(img, ((0, ph - h), (0, pw - w), (0, 0)), "edge")
    v = np.clip(img, 0, 60000).astype(np.float16).view(np.uint16).astype(np.float32) * 64.0 / 31.0      # Bits der Halbzahl: nahezu logarithmisch
    v = v.reshape(ph // 4, 4, pw // 4, 4, 3).transpose(0, 2, 1, 3, 4).reshape(-1, 16, 3)
    mid = v.mean(1, keepdims=True)
    d = v - mid
    cov = np.einsum("nki,nkj->nij", d, d)
    ax = np.ones((len(v), 3), np.float32)
    for _ in range(6):
        ax = np.einsum("nij,nj->ni", cov, ax) + 1e-3
        ax /= np.linalg.norm(ax, axis=1, keepdims=True)
    t = np.einsum("nki,ni->nk", d, ax)
    e0 = mid[:, 0] + ax * t.min(1)[:, None]
    e1 = mid[:, 0] + ax * t.max(1)[:, None]
    up = e1 >= e0
    q0 = np.where(up, np.floor(e0 / 64 - 0.5), np.ceil(e0 / 64 - 0.5)).clip(0, 1022).astype(np.int64)
    q1 = np.where(up, np.ceil(e1 / 64 - 0.5), np.floor(e1 / 64 - 0.5)).clip(0, 1022).astype(np.int64)
    unq = lambda q: np.where(q == 0, 0, q * 64 + 32).astype(np.float32)
    a, b = unq(q0), unq(q1)
    pal = a[:, None] + (b - a)[:, None] * W4[None, :, None]
    idx = np.empty((len(v), 16), np.int64)
    for k in range(0, len(v), 65536):
        idx[k:k + 65536] = ((v[k:k + 65536, :, None] - pal[k:k + 65536, None]) ** 2).sum(-1).argmin(-1)
    swap = idx[:, 0] >= 8                       # der erste Index hat nur drei Bits
    idx[swap] = 15 - idx[swap]
    q0[swap], q1[swap] = q1[swap].copy(), q0[swap].copy()
    lo = np.full(len(v), 3, np.uint64)
    hi = np.zeros(len(v), np.uint64)
    pos = 5
    for f in [q0[:, 0], q0[:, 1], q0[:, 2], q1[:, 0], q1[:, 1], q1[:, 2]]:
        f = f.astype(np.uint64)
        if pos < 64:
            lo |= f << np.uint64(pos)
            if pos + 10 > 64:
                hi |= f >> np.uint64(64 - pos)
        else:
            hi |= f << np.uint64(pos - 64)
        pos += 10
    pos = 1
    for k in range(16):
        hi |= idx[:, k].astype(np.uint64) << np.uint64(pos)
        pos += 3 if k == 0 else 4
    return np.stack([lo, hi], 1).astype("<u8").tobytes()


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for key, (name, cap, tint) in SKIES.items():
        f = os.path.join(out, name + ".hdr")
        if not os.path.exists(f):
            req = urllib.request.Request(URL.format(n=name), headers={"User-Agent": "asset-fetch/1.0"})
            open(f, "wb").write(urllib.request.urlopen(req).read())
        a = read(f)
        h, w, _ = a.shape
        lum = a @ np.array([0.2126, 0.7152, 0.0722], np.float32)
        y, x = np.unravel_index(lum.argmax(), lum.shape)
        elev = 90.0 - 180.0 * (y + 0.5) / h
        a = np.roll(a, w // 2 - x, axis=1)[: h // 2]
        a = a * np.array(tint, np.float32)
        lum = a @ np.array([0.2126, 0.7152, 0.0722], np.float32)
        th = (np.arange(h // 2) + 0.5) / h * np.pi
        om = (np.sin(th) * np.cos(th) * (np.pi / h) * (2 * np.pi / w))[:, None] / np.pi
        for _ in range(3):                      # Kappung und Beleuchtung hängen voneinander ab
            e = float((lum * om).sum())
            k = np.minimum(1.0, cap * e / np.maximum(lum, 1e-6))
            a, lum = a * k[..., None], lum * k
        a /= float((lum * om).sum())
        col, top = (a * om[..., None]).sum((0, 1)).round(2), lum.max() / e
        with open(os.path.join(out, key + ".raw"), "wb") as fo:
            while True:
                fo.write(bc6h(a))
                if a.shape[0] == 1 and a.shape[1] == 1:
                    break
                if a.shape[0] > 1:
                    a = (a[0::2] + a[1::2]) * 0.5
                if a.shape[1] > 1:
                    a = (a[:, 0::2] + a[:, 1::2]) * 0.5
        print("%-6s Sonne %.1f Grad, Farbe der Beleuchtung %s, hellste Stelle %.1f" % (key, elev, col, top))


main()
