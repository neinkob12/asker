#!/usr/bin/env python3
"""Autoflamme, Feuerball und Qualm als Strömung rechnen und als Bildbogen fürs Spiel malen (Auftrag 66, docs/autobrand.md).

    python3 godot/tools/sim_fire.py --art=flamme|knall|qualm [--fein=1.0] [--out=…png]

Kein Rauschmuster: ein kleiner Gaslöser (versetztes Gitter, Druck über FFT/DCT, MacCormack-Transport, Wirbelverstärkung) mit Brennstoff, Hitze
und Ruß. Leuchten tut heißer Ruß nach Planck, kalter Ruß verdeckt: deshalb wird die Flamme oben von selbst dunkelrot und dann schwarzer Qualm.
Der Bogen hat 8 × 8 Bilder: RGB = Wurzel(Licht / HDR), A = Deckung (vormultipliziert zu mischen). `qualm`: R = Licht von oben, G = Licht von
unten (Feuer), A = Deckung. Braucht `numpy`, `scipy`, `numba`, `pillow` (nur zum Bauen, nicht im Spiel).
"""
import os
import sys
import time

import numpy as np
from numba import njit, prange
from PIL import Image
from scipy import fft

HERE = os.path.dirname(os.path.abspath(__file__))
HDR = 6.0
CELLS = 8


def opt(name, default):
    for a in sys.argv[1:]:
        if a.startswith("--%s=" % name):
            return a.split("=", 1)[1]
    return default


# ------------------------------------------------------------------------------------------------------------- Löser

@njit(fastmath=True, inline="always")
def tri(f, x, y, z):
    nx, ny, nz = f.shape
    z = min(max(z, 0.0), nz - 1.001)
    i, j, k = int(np.floor(x)), int(np.floor(y)), int(z)
    a, b, c = x - i, y - j, z - k
    i0, j0 = i % nx, j % ny
    i1, j1 = (i + 1) % nx, (j + 1) % ny
    lo = (f[i0, j0, k] * (1 - a) + f[i1, j0, k] * a) * (1 - b) + (f[i0, j1, k] * (1 - a) + f[i1, j1, k] * a) * b
    hi = (f[i0, j0, k + 1] * (1 - a) + f[i1, j0, k + 1] * a) * (1 - b) + (f[i0, j1, k + 1] * (1 - a) + f[i1, j1, k + 1] * a) * b
    return lo * (1 - c) + hi * c


@njit(parallel=True, fastmath=True)
def trace(u, v, w, dt, n, o):
    """Woher kommt das Gas in jeder Zelle? (Mittelpunktsregel); o = Lage der Werte in der Zelle (0,5 Mitte, 0 Fläche), Tempo in Zellen/s"""
    nx, ny, nz = n
    ox, oy, oz = o
    out = np.empty((nx, ny, nz, 3), np.float32)
    for i in prange(nx):
        for j in range(ny):
            for k in range(nz):
                x, y, z = i + ox, j + oy, k + oz
                a = tri(u, x, y - 0.5, z - 0.5)
                b = tri(v, x - 0.5, y, z - 0.5)
                c = tri(w, x - 0.5, y - 0.5, z)
                xm, ym, zm = x - 0.5 * dt * a, y - 0.5 * dt * b, z - 0.5 * dt * c
                out[i, j, k, 0] = x - dt * tri(u, xm, ym - 0.5, zm - 0.5) - ox
                out[i, j, k, 1] = y - dt * tri(v, xm - 0.5, ym, zm - 0.5) - oy
                out[i, j, k, 2] = z - dt * tri(w, xm - 0.5, ym - 0.5, zm) - oz
    return out


@njit(parallel=True, fastmath=True)
def carry(f, p, q):
    """MacCormack: hin, zurück, halben Fehler abziehen, nie über die Nachbarwerte am Herkunftsort hinaus"""
    nx, ny, nz = f.shape
    new, out = np.empty_like(f), np.empty_like(f)
    for i in prange(nx):
        for j in range(ny):
            for k in range(nz):
                new[i, j, k] = tri(f, p[i, j, k, 0], p[i, j, k, 1], p[i, j, k, 2])
    for i in prange(nx):
        for j in range(ny):
            for k in range(nz):
                g = new[i, j, k] + 0.5 * (f[i, j, k] - tri(new, q[i, j, k, 0], q[i, j, k, 1], q[i, j, k, 2]))
                a, b = int(np.floor(p[i, j, k, 0])), int(np.floor(p[i, j, k, 1]))
                c = int(min(max(p[i, j, k, 2], 0.0), nz - 1.001))
                lo, hi = 1e9, -1e9
                for l in range(2):
                    for m in range(2):
                        for r in range(2):
                            h = f[(a + l) % nx, (b + m) % ny, c + r]
                            lo, hi = min(lo, h), max(hi, h)
                out[i, j, k] = min(max(g, lo), hi)
    return out


def move(fields, u, v, w, dt, o):
    n = fields[0].shape
    p, q = trace(u, v, w, dt, n, o), trace(u, v, w, -dt, n, o)
    return [carry(f, p, q) for f in fields]


class Gas:
    def __init__(self, size, cell):
        self.h = cell
        self.n = tuple(int(round(s / cell / 8)) * 8 for s in size)
        nx, ny, nz = self.n
        self.u, self.v = np.zeros((nx, ny, nz), "f4"), np.zeros((nx, ny, nz), "f4")
        self.w = np.zeros((nx, ny, nz + 1), "f4")
        self.fuel, self.heat, self.soot = (np.zeros((nx, ny, nz), "f4") for _ in range(3))
        self.x, self.y, self.z = np.meshgrid((np.arange(nx) + 0.5) * cell - size[0] / 2, (np.arange(ny) + 0.5) * cell - size[1] / 2,
                                             (np.arange(nz) + 0.5) * cell, indexing="ij", sparse=True)
        k = lambda n: 2 * np.cos(2 * np.pi * np.arange(n) / n) - 2
        self.lap = (k(nx)[:, None, None] + k(ny)[None, : ny // 2 + 1, None] + (2 * np.cos(np.pi * np.arange(nz) / nz) - 2)[None, None, :]).astype("f4")
        self.lap[0, 0, 0] = 1.0
        self.blast = None
        self.rim = np.clip((size[2] - self.z) / (0.12 * size[2]), 0, 1).astype("f4")

    def project(self, extra):
        div = (np.roll(self.u, -1, 0) - self.u) + (np.roll(self.v, -1, 1) - self.v) + (self.w[:, :, 1:] - self.w[:, :, :-1]) - extra
        s = fft.dct(div, axis=2, type=2, workers=4)
        s = fft.fft(fft.rfft(s, axis=1, workers=4), axis=0, workers=4) / self.lap
        s[0, 0, 0] = 0
        p = fft.idct(fft.irfft(fft.ifft(s, axis=0, workers=4), n=self.n[1], axis=1, workers=4), axis=2, type=2, workers=4).astype("f4")
        self.u -= p - np.roll(p, 1, 0)
        self.v -= p - np.roll(p, 1, 1)
        self.w[:, :, 1:-1] -= p[:, :, 1:] - p[:, :, :-1]

    def swirl(self, eps, dt):
        """Wirbel verstärken, die das Gitter sonst verschluckt"""
        a = 0.5 * (self.u + np.roll(self.u, -1, 0))
        b = 0.5 * (self.v + np.roll(self.v, -1, 1))
        c = 0.5 * (self.w[:, :, 1:] + self.w[:, :, :-1])
        d = lambda f, ax: (np.roll(f, -1, ax) - np.roll(f, 1, ax)) * 0.5
        wx, wy, wz = d(c, 1) - d(b, 2), d(a, 2) - d(c, 0), d(b, 0) - d(a, 1)
        m = np.sqrt(wx * wx + wy * wy + wz * wz)
        gx, gy, gz = d(m, 0), d(m, 1), d(m, 2)
        g = 1.0 / (np.sqrt(gx * gx + gy * gy + gz * gz) + 1e-3)
        gx, gy, gz = gx * g * eps * dt, gy * g * eps * dt, gz * g * eps * dt
        fz = gx * wy - gy * wx
        self.u += gy * wz - gz * wy
        self.v += gz * wx - gx * wz
        self.w[:, :, 1:-1] += 0.5 * (fz[:, :, 1:] + fz[:, :, :-1])

    def stir(self, noise, t, dt, k, rise):
        """Böen: weiche Kräfte, die mit der Flamme aufsteigen; ohne sie steht das Feuer im groben Gitter als glatte Säule"""
        up = int(rise * t / self.h)
        for f, a, b in ((self.u, 0, 1), (self.v, 2, 3)):
            w = 0.5 + 0.5 * np.sin(1.9 * t + a)
            f += np.roll(noise[a] * w + noise[b] * (1 - w), up, 2) * (k * dt / self.h) * np.minimum(self.heat + 0.15, 1)

    def step(self, dt, c):
        u, v, w = self.u, self.v, self.w
        self.fuel, self.heat, self.soot = move([self.fuel, self.heat, self.soot], u, v, w, dt, (0.5, 0.5, 0.5))
        self.u, self.v, self.w = move([u], u, v, w, dt, (0.0, 0.5, 0.5))[0], move([v], u, v, w, dt, (0.5, 0.0, 0.5))[0], move([w], u, v, w, dt, (0.5, 0.5, 0.0))[0]
        burn = np.minimum(self.fuel, c["burn"] * dt * (0.25 + self.heat))
        self.fuel -= burn
        self.heat = np.minimum(self.heat + burn * c["hot"], c.get("top", 1.25))
        self.heat -= dt * (c["cool4"] * self.heat ** 4 + c["cool"] * self.heat)
        self.heat = np.maximum(self.heat, 0)
        self.soot += burn * c["soot"]
        self.soot *= np.exp(-dt * c["thin"]) * (1 - (1 - self.rim) * 0.2)
        self.heat *= 1 - (1 - self.rim) * 0.2
        lift = (c["lift"] * self.heat - c.get("weight", 0) * self.soot) / self.h
        self.w[:, :, 1:-1] += dt * 0.5 * (lift[:, :, 1:] + lift[:, :, :-1])
        if c["swirl"] > 0:
            self.swirl(c["swirl"], dt)
        k = np.exp(-dt * c.get("drag", 0.1))
        self.u, self.v, self.w = self.u * k, self.v * k, self.w * k
        self.w[:, :, 0] = 0
        self.w[:, :, -1] = 0
        grow = burn * (c["grow"] / dt)                       # heißes Gas braucht mehr Platz
        if self.blast is not None:
            grow = grow + self.blast * self.soot.clip(0, 1)
        self.project(grow - grow.mean())


# -------------------------------------------------------------------------------------------------------------- Bild

def planck(heat):
    """Farbe und Helligkeit von glühendem Ruß; `heat` 1 = 1650 K (so gelb, wie eine Kamera eine Autoflamme sieht)"""
    t = np.maximum(heat, 0.05) * 1250.0 + 400.0
    out = np.empty(heat.shape + (3,), "f4")
    for i, (lam, k) in enumerate(((620e-9, 1.0), (545e-9, 0.92), (460e-9, 0.80))):
        out[..., i] = k * np.exp(-1.4388e-2 / lam * (1 / t - 1 / 1650.0)) * [1.0, 0.36, 0.055][i]
    return out


def shoot(gas, thick, glow, axis=1):
    """Von vorn nach hinten durch das Gas: Licht und Deckung je Bildpunkt (oben = letzte Zeile zuerst)"""
    heat, soot = np.moveaxis(gas.heat, axis, 0), np.moveaxis(gas.soot, axis, 0)
    n = heat.shape[1:]
    light, clear = np.zeros(n + (3,), "f4"), np.ones(n, "f4")
    for h, s in zip(heat, soot):
        a = 1 - np.exp(-s * thick * gas.h)
        light += (clear * a)[..., None] * planck(h) * glow
        clear *= 1 - a
    return light.transpose(1, 0, 2)[::-1], (1 - clear).T[::-1]


def shoot_smoke(gas, thick):
    s = np.exp(-np.cumsum(gas.soot[:, :, ::-1], 2)[:, :, ::-1] * thick * gas.h * 0.35)       # von oben
    b = np.exp(-np.cumsum(gas.soot, 2) * thick * gas.h * 0.5)
    n = gas.n
    top, low, clear = np.zeros((n[0], n[2]), "f4"), np.zeros((n[0], n[2]), "f4"), np.ones((n[0], n[2]), "f4")
    for j in range(n[1]):
        a = 1 - np.exp(-gas.soot[:, j] * thick * gas.h)
        top += clear * a * s[:, j]
        low += clear * a * b[:, j]
        clear *= 1 - a
    return np.stack([top, low, top * 0], -1).transpose(1, 0, 2)[::-1], (1 - clear).T[::-1]


def sheet(frames, path, w, h, hdr):
    big = Image.new("RGBA", (w * CELLS, h * CELLS))
    for i, (light, a) in enumerate(frames):
        light = np.sqrt(np.clip(light / hdr, 0, 1))
        cols = [Image.fromarray(np.ascontiguousarray(ch, "f4"), "F").resize((w, h), Image.BICUBIC) for ch in (light[..., 0], light[..., 1], light[..., 2], a)]
        c = np.stack([np.asarray(x) for x in cols], -1)
        rim = np.minimum(np.minimum(np.arange(w), np.arange(w)[::-1])[None, :] / 6.0, np.minimum(np.arange(h) / 6.0, 1)[:, None]).clip(0, 1)      # kein Schnitt am Bildrand
        c = np.maximum(c, 0) * rim[..., None]
        big.paste(Image.fromarray((np.clip(c, 0, 1) * 255 + 0.5).astype("u1"), "RGBA"), ((i % CELLS) * w, (i // CELLS) * h))
    big.save(path, optimize=True)
    print("geschrieben:", path, big.size, "%.1f MB" % (os.path.getsize(path) / 1e6))


def loop(frames, n, blend):
    """Endlos: das Ende geht in den Anfang über"""
    out = []
    for i in range(n):
        light, a = frames[i + blend]
        if i >= n - blend:
            k = (i - (n - blend) + 1) / (blend + 1)
            l2, a2 = frames[i + blend - n]
            light, a = light * (1 - k) + l2 * k, a * (1 - k) + a2 * k
        out.append((light, a))
    return out


# ------------------------------------------------------------------------------------------------------------- Szenen

def puffs(g, list_):
    m = np.zeros(g.n, "f4")
    for x, y, z, r in list_:
        m = np.maximum(m, np.clip(1.35 - np.sqrt((g.x - x) ** 2 + (g.y - y) ** 2 + (g.z - z) ** 2) / r, 0, 1))
    return m


def fine_scale(g, cell):
    return g.h / cell


def grain(g, rnd, fine):
    """weiches Rauschen, Streuung 1"""
    f = [fft.fftfreq(g.n[0])[:, None, None], fft.fftfreq(g.n[1])[None, :, None], fft.rfftfreq(g.n[2])[None, None, :]]
    x = fft.irfftn(fft.rfftn(rnd.normal(size=g.n)) / (1 + (f[0] ** 2 + f[1] ** 2 + f[2] ** 2) / fine ** 2) ** 1.5, s=g.n)
    return ((x - x.mean()) / x.std()).astype("f4")


def flamme(fine):
    """2 m breite Flammenwand, wie sie aus Motorraum und Fenstern schlägt; 64 Bilder zu 1/30 s, endlos"""
    g = Gas((2.8, 1.4, 4.2), 0.034 / fine)
    c = {"burn": 3.6, "hot": 2.9, "top": 1.1, "cool4": 1.65, "cool": 0.55, "soot": 2.4, "thin": 1.5, "lift": 19.0, "swirl": 0.3, "grow": 0.5, "drag": 0.35}
    rnd = np.random.default_rng(4)
    spots = [(rnd.uniform(-0.72, 0.72), rnd.uniform(-0.22, 0.22), rnd.uniform(0.12, 0.23), rnd.uniform(0, 6.28), rnd.uniform(5, 13)) for _ in range(13)]
    gust = [grain(g, rnd, 0.028 * fine_scale(g, 0.034)) for _ in range(4)]
    out, dt, t = [], 1 / 60.0, 0.0
    for f in range(64 + 12 + 75):
        for _ in range(2):
            t += dt
            m = np.zeros(g.n, "f4")
            for x, y, r, ph, sp in spots:
                k = max(0.0, 0.55 + 0.75 * np.sin(sp * t + ph))
                m = np.maximum(m, k * np.clip(1.6 - np.sqrt((g.x - x - 0.06 * np.sin(3 * t + ph)) ** 2 + (g.y - y) ** 2) / r, 0, 1) * (g.z < 0.11))
            g.stir(gust, t, dt, 9.0, 3.2)
            g.fuel += dt * 9.0 * m
            g.heat = np.maximum(g.heat, 0.75 * m)
            g.step(dt, c)
        if f >= 75:
            light, a = shoot(g, 2.6, 1.7)
            keep = int(g.n[2] * 0.857)                      # die oberen 0,6 m sind Auslauf
            out.append((light[-keep:], a[-keep:]))
    return loop(out, 64, 12), (224, 288), HDR


def knall(fine):
    """Tank reißt auf: 9 m Raum, 64 Bilder zu 1/24 s; heller Blitz, rollender Feuerball mit Rußkruste, dann schwarzer Pilz"""
    g = Gas((10.0, 10.0, 9.0), 0.0834 / fine)
    c = {"burn": 1.5, "hot": 1.9, "top": 1.15, "cool4": 1.05, "cool": 0.22, "soot": 1.5, "thin": 0.35, "lift": 11.0, "swirl": 0.25, "grow": 0.6, "drag": 0.5}
    rnd = np.random.default_rng(8)
    lobes = [(0, 0, 0.7, 0.75)] + [(1.0 * np.cos(a) * r, np.sin(a) * r, rnd.uniform(0.35, 1.3), rnd.uniform(0.3, 0.62))
                                   for a, r in zip(rnd.uniform(0, 6.28, 16), rnd.uniform(0.4, 1.25, 16))]
    m = puffs(g, lobes)
    rough = grain(g, rnd, 0.03 * fine_scale(g, 0.0834))
    g.fuel = np.clip(m * (2.1 + 1.0 * rough), 0, 5).astype("f4")
    g.heat = np.where(m > 0.05, 0.95, 0).astype("f4")
    g.soot = 0.4 * m
    wild = (np.clip(1.0 + 0.9 * grain(g, rnd, 0.03 * fine_scale(g, 0.0834)), 0, 3)).astype("f4")        # reißt ungleich auf: Zungen statt Kugel
    gust = [grain(g, rnd, 0.03 * fine_scale(g, 0.0834)) for _ in range(4)]
    out, dt = [], 1 / 72.0
    for f in range(64):
        for i in range(3):
            t = f / 24.0 + i * dt
            g.blast = wild * (26.0 * np.exp(-t / 0.055))         # der Stoß: in einer Zehntelsekunde auf doppelten Durchmesser
            g.stir(gust, t, dt, 5.0, 2.0)
            g.step(dt, c)
        out.append(shoot(g, 2.0, 2.0))
    return out, (284, 256), HDR


def qualm(fine):
    """Ein Ballen fetter Reifenqualm, 64 Bilder zu 1/16 s: quillt auf, zerfasert, vergeht"""
    g = Gas((3.2, 3.2, 3.2), 0.04 / fine)
    c = {"burn": 0, "hot": 0, "cool4": 0, "cool": 0.35, "soot": 0, "thin": 0.10, "lift": 2.6, "swirl": 0.0, "grow": 0, "drag": 0.5}
    rnd = np.random.default_rng(2)
    m = puffs(g, [(*rnd.uniform(-0.5, 0.5, 2), rnd.uniform(0.7, 1.5), rnd.uniform(0.25, 0.5)) for _ in range(14)])
    g.soot, g.heat = (1.6 * m).astype("f4"), (0.9 * m).astype("f4")
    g.u, g.v = (grain(g, rnd, 0.05 * fine_scale(g, 0.04)) * 0.9 / g.h * (m + 0.15)).astype("f4"), (grain(g, rnd, 0.05 * fine_scale(g, 0.04)) * 0.9 / g.h * (m + 0.15)).astype("f4")
    g.w[:, :, 1:-1] = (grain(g, rnd, 0.05 * fine_scale(g, 0.04)) * 0.9 / g.h * (m + 0.15))[:, :, 1:]
    out, dt = [], 1 / 48.0
    for f in range(64 + 5):
        for _ in range(3):
            g.step(dt, c)
        if f >= 5:
            light, a = shoot_smoke(g, 2.6)
            k = min(1.0, (68 - f) / 20.0)
            out.append((light * k, a * k))
    return out, (192, 192), 1.0


def main():
    art = opt("art", "flamme")
    t = time.time()
    frames, (w, h), hdr = {"flamme": flamme, "knall": knall, "qualm": qualm}[art](float(opt("fein", "1")))
    print("%s: %.0f s, hellstes %.2f, dichtestes %.2f" % (art, time.time() - t, max(f[0].max() for f in frames), max(f[1].max() for f in frames)))
    sheet(frames, opt("out", os.path.join(HERE, "../assets/fire/%s.png" % art)), w, h, hdr)


if __name__ == "__main__":
    main()
