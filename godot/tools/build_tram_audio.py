#!/usr/bin/env python3
"""Erzeugt die Klänge der Stadtbahn als WAV (Auftrag 54, Teil Bahn): godot/assets/audio/tram/.

  python3 godot/tools/build_tram_audio.py

Alles ist selbst synthetisiert (numpy, ohne scipy): Rollen als nahtlose Schleife, Klingel, Türsignal, Tür (Druckluft), Bremsen
(Kreischen). Filter laufen über die FFT mit weichen Flanken (kein Klingeln, kein harter Einsatz). Feste Samen: gleiche Ausgabe.
"""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "tram")


def rng_for(name: str) -> np.random.Generator:
    return np.random.default_rng(sum(ord(c) * (i + 11) for i, c in enumerate(name)))


def tvec(dur):
    return np.arange(int(dur * SR)) / SR


def band(x, lo, hi, soft=0.25):
    """Bandpass über die FFT: weiche Flanken (Anteil `soft` der Eckfrequenz), periodisch (darum für Schleifen geeignet)."""
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    m = np.ones_like(f)
    if lo > 0:
        m *= np.clip((f - lo * (1 - soft)) / (lo * 2 * soft), 0, 1)
    if hi > 0:
        m *= np.clip((hi * (1 + soft) - f) / (hi * 2 * soft), 0, 1)
    return np.fft.irfft(spec * m, len(x))


def normalize(x, peak_db=-6.0):
    x = x - np.mean(x)
    return x * (10 ** (peak_db / 20) / (np.max(np.abs(x)) + 1e-12))


def fade(x, ms_in=4.0, ms_out=12.0):
    x = x.copy()
    a, b = int(ms_in * 1e-3 * SR), int(ms_out * 1e-3 * SR)
    x[:a] *= np.linspace(0, 1, a) ** 2
    x[-b:] *= np.linspace(1, 0, b) ** 2
    return x


def write_wav(name, x):
    os.makedirs(OUT, exist_ok=True)
    pcm = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def roll():
    """Rollgeräusch, 3 s, nahtlos: tiefes Grollen, mittleres Rauschen, Schienenstöße im Abstand von 0,5 s."""
    r = rng_for("roll")
    n = int(3.0 * SR)
    t = np.arange(n) / SR
    rumble = band(r.standard_normal(n), 35, 140)
    mid = band(r.standard_normal(n), 180, 1100)
    hiss = band(r.standard_normal(n), 1500, 4200) * 0.18
    wobble = 0.8 + 0.2 * np.sin(2 * np.pi * (1 / 1.5) * t)           # ganze Perioden in 3 s: bleibt nahtlos
    sig = (rumble * 1.4 + mid * 0.8 + hiss) * wobble
    clack = np.zeros(n)
    for k in range(6):
        i = int(k * 0.5 * SR)
        tt = np.arange(int(0.12 * SR)) / SR
        c = band(r.standard_normal(len(tt)), 300, 2400) * np.exp(-tt / 0.018) * (0.55 if k % 2 == 0 else 0.4)
        end = min(n, i + len(c))
        clack[i:end] += c[: end - i]
    sig = sig / (np.std(sig) + 1e-9) * 0.5 + clack * 1.2
    return normalize(sig, -9.0)


def bell():
    """Klingel: zwei Schläge in schneller Folge, zweimal; Glockenton mit leicht unharmonischen Obertönen."""
    out = np.zeros(int(1.5 * SR))
    freqs = [(1245.0, 1.0), (2493.0, 0.45), (3720.0, 0.22), (5030.0, 0.1)]
    for start in (0.0, 0.17, 0.62, 0.79):
        tt = tvec(0.55)
        s = sum(a * np.sin(2 * np.pi * f * (1.0 + 0.004 * k) * tt) * np.exp(-tt / (0.20 / (1 + 0.6 * k)))
                for k, (f, a) in enumerate(freqs))
        s *= 1 - np.exp(-tt / 0.0015)
        i = int(start * SR)
        out[i:i + len(s)] += s
    return normalize(fade(out), -8.0)


def beep():
    """Türsignal beim Schließen: drei Pieptöne, 1,2 kHz mit weichem Einsatz."""
    out = np.zeros(int(1.2 * SR))
    for k in range(3):
        tt = tvec(0.22)
        s = np.sin(2 * np.pi * 1200 * tt) + 0.3 * np.sin(2 * np.pi * 2400 * tt)
        s *= np.clip(tt / 0.01, 0, 1) * np.clip((0.22 - tt) / 0.02, 0, 1)
        i = int(k * 0.36 * SR)
        out[i:i + len(s)] += s
    return normalize(out, -10.0)


def door():
    """Tür: Druckluftzischen und ein dumpfer Schlag am Ende."""
    r = rng_for("door")
    n = int(1.1 * SR)
    t = np.arange(n) / SR
    hiss = band(r.standard_normal(n), 1800, 7000) * np.clip(t / 0.05, 0, 1) * np.exp(-t / 0.35)
    motor = np.sin(2 * np.pi * (160 + 60 * t) * t) * 0.25 * np.clip(t / 0.1, 0, 1) * np.clip((0.8 - t) / 0.2, 0, 1)
    thunk = band(r.standard_normal(n), 60, 400) * np.exp(-np.clip(t - 0.8, 0, None) / 0.05) * (t >= 0.8)
    return normalize(fade(hiss * 0.9 + motor + thunk * 2.2), -7.0)


def brake():
    """Bremsen: Kreischen (Rauschband um 2,5 kHz, die Mitte wandert) über zischendem Grund, 2,4 s."""
    r = rng_for("brake")
    n = int(2.4 * SR)
    t = np.arange(n) / SR
    base = r.standard_normal(n)
    out = np.zeros(n)
    # Mitte wandert: vier Bänder, überblendet
    for k, (lo, hi) in enumerate([(1900, 2500), (2300, 3000), (2800, 3600), (2400, 3100)]):
        w = np.exp(-((t - (0.3 + 0.6 * k)) / 0.45) ** 2)
        out += band(base, lo, hi, 0.1) * w
    tone = np.sin(2 * np.pi * (1050 + 250 * np.sin(2 * np.pi * 0.7 * t)) * t) * 0.18
    grund = band(r.standard_normal(n), 200, 3000) * 0.35
    env = np.clip(t / 0.25, 0, 1) * np.clip((2.4 - t) / 0.7, 0, 1)
    return normalize(fade((out * 1.4 + tone + grund) * env), -9.0)


def main():
    for name, fn in [("roll", roll), ("bell", bell), ("beep", beep), ("door", door), ("brake", brake)]:
        x = fn()
        write_wav(name, x)
        print(f"  {name}.wav {len(x) / SR:.2f} s")


if __name__ == "__main__":
    main()
