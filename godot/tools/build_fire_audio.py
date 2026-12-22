#!/usr/bin/env python3
"""Erzeugt die Klänge für brennende und explodierende Autos (Auftrag 56, Strang „autos“) als WAV nach assets/audio/fire/.

  python3 godot/tools/build_fire_audio.py

Alles ist selbst synthetisiert (numpy), nichts stammt aus dem Netz. Danach einmal `godot --headless --path godot --import`.

  explosion_0..1   Knall mit tiefem Druck, Nachgrollen, herabfallendes Blech
  fire_loop_0      Feuer: Rauschen mit unregelmäßigem Knistern, nahtlos (3 s)
  hiss_0           Vorwarnung: Druck entweicht, das Zischen steigt bis zum Knall
"""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "fire")


def shaped(rng, n, lo, hi, slope=0.0):
    """Rauschen zwischen `lo` und `hi` Hz (über das Spektrum geformt, also nahtlos zu schleifen); `slope` dB je Oktave."""
    f = np.fft.rfftfreq(n, 1.0 / SR)
    s = np.fft.rfft(rng.standard_normal(n))
    g = 1.0 / (1.0 + (lo / np.maximum(f, 1e-3)) ** 4) / (1.0 + (f / hi) ** 4)
    g *= (np.maximum(f, 20.0) / 200.0) ** (slope / 6.02)
    x = np.fft.irfft(s * g, n)
    return x / (np.max(np.abs(x)) + 1e-9)


def save(name, x, peak_db=-2.0):
    x = x - np.mean(x)
    x = x * (10 ** (peak_db / 20) / (np.max(np.abs(x)) + 1e-12))
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())
    print(name, round(len(x) / SR, 2), "s")


def explosion(seed):
    rng = np.random.default_rng(seed)
    n = int(3.6 * SR)
    t = np.arange(n) / SR
    att = 1.0 - np.exp(-t / 0.0012)
    crack = shaped(rng, n, 300, 6000) * np.exp(-t / 0.05)
    body = shaped(rng, n, 40, 900, -4) * np.exp(-t / 0.35)
    sweep = np.sin(2 * np.pi * np.cumsum(34 + 60 * np.exp(-t / 0.09)) / SR) * np.exp(-t / 0.42)
    rumble = shaped(rng, n, 28, 220, -5) * (1 - np.exp(-t / 0.08)) * np.exp(-t / 1.0)
    x = np.tanh(2.2 * (0.8 * crack + 1.1 * body + 1.2 * sweep) * att) + 0.65 * rumble
    # Blech und Glas fallen herunter
    for _ in range(26):
        at = rng.uniform(0.45, 2.6)
        i = int(at * SR)
        m = min(int(0.14 * SR), n - i)
        tt = np.arange(m) / SR
        fr = rng.uniform(700, 3600)
        ping = sum(np.sin(2 * np.pi * fr * k * tt + rng.uniform(0, 6)) / k for k in (1.0, 1.47, 2.09))
        x[i:i + m] += ping * np.exp(-tt / rng.uniform(0.012, 0.045)) * rng.uniform(0.02, 0.09) * (1 - np.exp(-tt / 0.0008))
    return x * np.clip((t[-1] - t) / 0.4, 0, 1)


def fire_loop():
    rng = np.random.default_rng(77)
    n = int(3.0 * SR)
    t = np.arange(n) / SR
    wob = 1.0 + 0.25 * np.sin(2 * np.pi * t * 2 / 3) + 0.15 * np.sin(2 * np.pi * t * 7 / 3 + 1)
    x = 0.5 * shaped(rng, n, 60, 500, -3) * wob + 0.14 * shaped(rng, n, 900, 5000) * wob
    for _ in range(70):
        i = rng.integers(0, n)
        m = int(rng.uniform(0.004, 0.02) * SR)
        tt = np.arange(m) / SR
        pop = rng.standard_normal(m) * np.exp(-tt / rng.uniform(0.0015, 0.005)) * (1 - np.exp(-tt / 0.0005))
        x[(i + np.arange(m)) % n] += pop * rng.uniform(0.05, 0.3)
    return x


def hiss():
    rng = np.random.default_rng(78)
    n = int(3.0 * SR)
    t = np.arange(n) / SR
    up = (t / t[-1]) ** 1.6
    low, high = shaped(rng, n, 1500, 4000), shaped(rng, n, 3500, 9000)
    x = low * (1 - up) * (0.3 + 0.7 * up) + high * up
    return x * (0.15 + 0.85 * up) * np.clip(t / 0.05, 0, 1) * np.clip((t[-1] - t) / 0.02, 0, 1)


save("explosion_0", explosion(11), -1.0)
save("explosion_1", explosion(12), -1.0)
save("fire_loop_0", fire_loop(), -9.0)
save("hiss_0", hiss(), -9.0)
