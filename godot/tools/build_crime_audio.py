#!/usr/bin/env python3
"""Erzeugt die Klänge für Waffen, Einschläge und Alarm (Auftrag 54, Teil „Überfälle“) als WAV nach assets/audio/crime/.

  python3 godot/tools/build_crime_audio.py

Alles ist selbst synthetisiert (numpy), nichts stammt aus dem Netz. Wie `build_audio.py`: weicher Einsatz (mindestens 1 ms),
Filter ohne Resonanz, feste Samen je Klang. Nur numpy nötig. Danach einmal `godot --headless --path godot --import`.
"""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "crime")


def rng_for(name):
    return np.random.default_rng(sum(ord(c) * (i + 11) for i, c in enumerate(name)))


def lowpass(x, fc):
    """Tiefpass erster Ordnung, zweimal hintereinander (12 dB je Oktave), keine Überhöhung."""
    a = 1.0 - np.exp(-2.0 * np.pi * fc / SR)
    for _ in range(2):
        y = np.empty_like(x)
        acc = 0.0
        for i in range(len(x)):
            acc += a * (x[i] - acc)
            y[i] = acc
        x = y
    return x


def highpass(x, fc):
    return x - lowpass(x, fc)


def tvec(dur):
    return np.arange(int(dur * SR)) / SR


def env(t, attack, tau):
    return (1.0 - np.exp(-t / attack)) * np.exp(-t / tau)


def normalize(x, peak_db=-3.0):
    x = x - np.mean(x)
    return x * (10 ** (peak_db / 20) / (np.max(np.abs(x)) + 1e-12))


def fade_out(x, ms=8.0):
    n = int(ms * 1e-3 * SR)
    x = x.copy()
    x[-n:] *= np.linspace(1, 0, n) ** 2
    return x


def write_wav(name, x):
    os.makedirs(OUT, exist_ok=True)
    pcm = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def pistol(i):
    r = rng_for(f"pistol_{i}")
    k = lambda lo, hi: r.uniform(lo, hi)
    t = tvec(0.7)
    n = r.standard_normal(len(t))
    crack = highpass(n, 1800) * env(t, 0.0006, 0.006 * k(0.9, 1.2))              # scharfer Knall
    body = lowpass(n, 2600 * k(0.85, 1.15)) * env(t, 0.001, 0.03 * k(0.9, 1.2))   # Wumms
    thump = np.sin(2 * np.pi * (52 + 110 * np.exp(-t / 0.025)) * t) * env(t, 0.002, 0.07)
    tail = lowpass(r.standard_normal(len(t)), 900) * env(t, 0.01, 0.17 * k(0.9, 1.2)) * 0.28   # Hall zwischen den Häusern
    sig = crack * 0.9 + body * 1.1 + thump * 0.9 + tail
    return normalize(fade_out(sig))


def reload_sound():
    r = rng_for("reload")
    t = tvec(1.25)
    sig = np.zeros(len(t))

    def click(at, f, amp, dur=0.03):
        tt = np.clip(t - at, 0, None)
        m = (t >= at)
        n = highpass(lowpass(r.standard_normal(len(t)), 5200), 900)
        s = n * env(tt, 0.0008, dur / 3.0) * m
        s += np.sin(2 * np.pi * f * tt) * env(tt, 0.0008, dur / 2.0) * m * 0.35
        return s * amp

    sig += click(0.02, 1900, 0.5, 0.03)       # Magazin raus
    sig += click(0.42, 1500, 0.8, 0.045)      # Magazin rein
    sig += click(0.58, 2300, 0.5, 0.02)
    sig += click(0.92, 1100, 1.0, 0.06)       # Schlitten zurück
    sig += click(1.0, 2600, 0.7, 0.025)       # und vor
    return normalize(fade_out(sig), -7.0)


def dry():
    r = rng_for("dry")
    t = tvec(0.09)
    n = highpass(lowpass(r.standard_normal(len(t)), 5000), 1200)
    sig = n * env(t, 0.0006, 0.012) + np.sin(2 * np.pi * 2100 * t) * env(t, 0.0006, 0.01) * 0.3
    return normalize(fade_out(sig, 3.0), -8.0)


def impact(i, kind):
    r = rng_for(f"impact_{kind}_{i}")
    k = lambda lo, hi: r.uniform(lo, hi)
    t = tvec(0.22)
    n = r.standard_normal(len(t))
    if kind == "world":
        sig = lowpass(n, 3200 * k(0.8, 1.2)) * env(t, 0.0008, 0.018) + np.sin(2 * np.pi * 180 * t) * env(t, 0.001, 0.03) * 0.4
        sig += highpass(n, 3000) * env(t, 0.0005, 0.006) * 0.4
    else:
        f = 1500 * k(0.9, 1.2)
        sig = highpass(n, 1500) * env(t, 0.0006, 0.012) * 0.6 + np.sin(2 * np.pi * f * t) * env(t, 0.0008, 0.06) * 0.7
        sig += np.sin(2 * np.pi * f * 2.41 * t) * env(t, 0.0008, 0.03) * 0.3
    return normalize(fade_out(sig), -6.0)


def alarm():
    t = tvec(3.2)
    sig = np.zeros(len(t))
    period = 0.32
    for j in range(int(3.2 / period)):
        at = j * period
        tt = np.clip(t - at, 0, None)
        m = ((t >= at) & (t < at + period)).astype(float)
        f = 1180 if j % 2 == 0 else 880
        tone = np.sin(2 * np.pi * f * tt) + 0.4 * np.sin(2 * np.pi * 2 * f * tt) + 0.2 * np.sin(2 * np.pi * 3 * f * tt)
        sig += tone * m * (1 - np.exp(-tt / 0.004)) * np.exp(-tt / 0.3) * 0.5
    return normalize(fade_out(sig), -9.0)


def main():
    for i in range(3):
        write_wav(f"pistol_{i}", pistol(i))
        write_wav(f"impact_world_{i}", impact(i, "world"))
    for i in range(2):
        write_wav(f"impact_metal_{i}", impact(i, "metal"))
    write_wav("reload", reload_sound())
    write_wav("dry", dry())
    write_wav("alarm", alarm())
    print("fertig:", sorted(os.listdir(OUT)))


if __name__ == "__main__":
    main()
