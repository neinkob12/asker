"""Klänge der U-Bahn-Station, alle gerechnet (keine Aufnahmen): Lüftung, Rolltreppe, fernes Rollen im Tunnel, Luftzug, Gong.
    python3 godot/tools/build_underground_audio.py  ->  assets/audio/underground/*.wav (mono, 32 kHz)"""
import os
import wave

import numpy as np

SR = 32000
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio", "underground")


def noise(n, lo, hi, seed, slope=0.0):
    """Nahtlos wiederholbares Rauschen: im Frequenzbild erzeugt."""
    r = np.random.default_rng(seed)
    f = np.fft.rfftfreq(n, 1 / SR)
    a = ((f > lo) & (f < hi)) * np.power(np.maximum(f, 1.0) / lo, slope)
    x = np.fft.irfft(a * np.exp(2j * np.pi * r.random(len(f))), n)
    return x / np.abs(x).max()


def save(name, x, db):
    os.makedirs(OUT, exist_ok=True)
    x = x * (10 ** (db / 20) / (np.abs(x).max() + 1e-9))
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


def tone(n, f, seed=0):
    return np.sin(2 * np.pi * round(f * n / SR) * np.arange(n) / n + seed)      # ganze Perioden: nahtlos


n = SR * 6
t = np.arange(n) / SR
vent = noise(n, 60, 900, 1, -0.8) + 0.25 * noise(n, 900, 4000, 2, -1.0) + 0.16 * tone(n, 98) + 0.07 * tone(n, 196, 1.0)
save("lueftung", vent * (1 + 0.06 * tone(n, 0.5)), -14)

n = SR * 4
t = np.arange(n) / SR
steps = 0.5 + 0.5 * np.cos(2 * np.pi * 6 * t / 4 * 1.0) ** 8
rolltreppe = 0.5 * noise(n, 90, 500, 3, -0.7) + 0.2 * tone(n, 120) + 0.12 * tone(n, 240, 0.4) + 0.12 * noise(n, 1200, 3800, 4, -0.6) * steps
save("rolltreppe", rolltreppe, -15)

n = SR * 14
t = np.arange(n) / SR
huell = np.exp(-((t - 6.5) / 2.6) ** 2)
stoss = np.zeros(n)
for i in range(60):
    for d in (0.0, 0.16):
        c = 1.5 + i * 0.62 + d
        stoss += np.exp(-((t - c) / 0.03) ** 2)
fern = noise(n, 28, 170, 5, -0.6) + 0.35 * noise(n, 170, 700, 6, -1.0) * (0.6 + stoss) + 0.05 * np.sin(2 * np.pi * (520 + 60 * np.sin(t * 0.7)) * t) * huell ** 3
save("fernes_rollen", fern * huell, -9)

n = SR * 8
zug = noise(n, 180, 1500, 7, -0.9) * (0.55 + 0.45 * tone(n, 0.25)) + 0.3 * noise(n, 60, 240, 8, -0.4)
save("luftzug", zug, -16)

n = int(SR * 3.4)
t = np.arange(n) / SR
g = np.zeros(n)
for start, f in ((0.0, 659.3), (0.55, 523.3), (1.1, 392.0)):
    q = np.maximum(t - start, 0)
    a = (t >= start) * np.exp(-q * 2.1) * np.minimum(q / 0.006, 1)
    g += a * (np.sin(2 * np.pi * f * q) + 0.35 * np.sin(4 * np.pi * f * q) * np.exp(-q * 3) + 0.15 * np.sin(2 * np.pi * f * 3.01 * q) * np.exp(-q * 6))
save("gong", g * np.minimum((n / SR - t) / 0.4, 1), -8)
n = int(SR * 0.5)
t = np.arange(n) / SR
save("aufzug", (np.sin(2 * np.pi * 1046.5 * t) + 0.3 * np.sin(2 * np.pi * 2093 * t)) * np.exp(-t * 9) * np.minimum(t / 0.004, 1), -12)
print("Klänge der U-Bahn fertig")
