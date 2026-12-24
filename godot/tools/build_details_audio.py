#!/usr/bin/env python3
"""Klänge der Straßendetails (Auftrag 67, docs/details.md) nach assets/audio/details/: alles selbst synthetisiert, feste Samen.

  fontaene     Hydrant sprudelt: Rauschen des Strahls, Prasseln der Tropfen (Schleife ohne Naht)

Aufruf `python3 godot/tools/build_details_audio.py`, danach einmal `godot --headless --path godot --import`.
"""
import os
import wave

import numpy as np

SR = 32000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "details")


def band(r, n, lo, hi, tilt=0.0):
    """Rauschen in einem Frequenzband, über FFT gebaut und darum von selbst nahtlos."""
    f = np.fft.rfftfreq(n, 1 / SR)
    a = 1 / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4) * np.maximum(f / 1000, 0.02) ** tilt
    x = np.fft.irfft(a * np.exp(1j * r.uniform(0, 2 * np.pi, len(f))), n)
    return x / np.std(x)


def fountain():
    r = np.random.default_rng(6701)
    n = SR * 4
    slow = 1 + 0.12 * band(r, n, 0.5, 5)
    x = band(r, n, 180, 1500, -0.3) * 0.7 * slow + band(r, n, 1800, 9000, -0.4) * 0.45
    drops = np.zeros(n)
    for _ in range(520):
        i, f, tau = r.integers(n), r.uniform(700, 3200), r.uniform(0.004, 0.016)
        k = np.arange(int(tau * 6 * SR))
        np.add.at(drops, (i + k) % n, np.sin(2 * np.pi * f * (1 + k / len(k) * 0.25) * k / SR) * np.exp(-k / (tau * SR)) * r.uniform(0.3, 1.0))
    x = x + drops * 1.1
    return x / np.max(np.abs(x)) * 0.7


def write(name, x):
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


if __name__ == "__main__":
    write("fontaene", fountain())
