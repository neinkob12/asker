#!/usr/bin/env python3
"""Erzeugt die Klänge für Aufprall und Überrollen (Auftrag 55, Strang „Wucht“) als WAV nach assets/audio/impact/.

  python3 godot/tools/build_impact_audio.py

Alles ist selbst synthetisiert (numpy), nichts stammt aus dem Netz. Wie `build_crime_audio.py`: weicher Einsatz (mindestens 1 ms),
Filter ohne Resonanz, feste Samen je Klang. Danach einmal `godot --headless --path godot --import`.

Klänge (Dateiname ohne Endung):
  body_hit_0..3        leichter bis mittlerer Aufprall eines Körpers auf Blech (dumpfer Schlag, kurzes Blechticken)
  body_hit_hard_0..1   harter Aufprall (tiefer Schlag, Knacken, Blech)
  overrun_0..2         Überrollen: zwei dumpfe Stöße kurz hintereinander (Vorder-, Hinterachse), Fahrwerk wippt
  tram_hit_0..1        Bahn erfasst jemanden: sehr tiefer, schwerer Schlag mit langem Nachhall im Blech
"""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "impact")


def rng_for(name):
    return np.random.default_rng(sum(ord(c) * (i + 17) for i, c in enumerate(name)))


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


def fade_out(x, ms=12.0):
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


def thump(t, at, f0, f1, tau, amp, sweep=0.03):
    """Dumpfer Schlag: Sinus, dessen Tonhöhe von f0 auf f1 fällt (Phase aus der Summe, ohne Knacken)."""
    tt = np.clip(t - at, 0, None)
    f = f1 + (f0 - f1) * np.exp(-tt / sweep)
    phase = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(phase) * env(tt, 0.002, tau) * (t >= at) * amp


def burst(t, at, noise, fc, tau, amp, hp=0.0):
    """Rauschstoß ab `at`: Tiefpass bei fc (und optional Hochpass bei hp), weicher Einsatz."""
    tt = np.clip(t - at, 0, None)
    n = lowpass(noise, fc)
    if hp > 0:
        n = highpass(n, hp)
    return n * env(tt, 0.0012, tau) * (t >= at) * amp


def ring(t, at, freqs, tau, amp):
    """Blechklang: ein paar unharmonische Teiltöne, klingen ab."""
    tt = np.clip(t - at, 0, None)
    sig = np.zeros(len(t))
    for j, f in enumerate(freqs):
        sig += np.sin(2 * np.pi * f * tt) * env(tt, 0.001, tau / (1 + 0.5 * j)) / (1 + 0.6 * j)
    return sig * (t >= at) * amp


def body_hit(i, hard):
    r = rng_for(f"body_hit_{'hard' if hard else 'light'}_{i}")
    k = lambda lo, hi: r.uniform(lo, hi)
    t = tvec(0.75 if hard else 0.45)
    n = r.standard_normal(len(t))
    if hard:
        sig = thump(t, 0.0, 78 * k(0.9, 1.15), 42, 0.17 * k(0.9, 1.2), 1.0, 0.04)
        sig += burst(t, 0.0, n, 700 * k(0.9, 1.2), 0.05, 1.0)                        # Körper schlägt auf
        sig += burst(t, 0.004, r.standard_normal(len(t)), 2600, 0.014, 0.55, 600)   # Knacken
        sig += ring(t, 0.003, [310 * k(0.9, 1.1), 780 * k(0.9, 1.1), 1330], 0.09, 0.22)   # Haube und Stoßstange
        sig += burst(t, 0.012, r.standard_normal(len(t)), 5200, 0.03, 0.18, 2500)       # Scheibe, Splitter
        sig += burst(t, 0.02, r.standard_normal(len(t)), 260, 0.18, 0.4)                # Nachrollen
    else:
        sig = thump(t, 0.0, 95 * k(0.9, 1.15), 55, 0.1 * k(0.9, 1.2), 1.0, 0.03)
        sig += burst(t, 0.0, n, 900 * k(0.9, 1.2), 0.032, 0.85)
        sig += ring(t, 0.002, [420 * k(0.9, 1.1), 1100 * k(0.9, 1.1)], 0.045, 0.14)
        sig += burst(t, 0.0, r.standard_normal(len(t)), 3000, 0.008, 0.16, 1600)
        sig += burst(t, 0.015, r.standard_normal(len(t)), 300, 0.1, 0.25)
    return normalize(fade_out(sig), -3.0 if hard else -5.0)


def overrun(i):
    r = rng_for(f"overrun_{i}")
    k = lambda lo, hi: r.uniform(lo, hi)
    t = tvec(0.7)
    gap = k(0.13, 0.19)
    sig = thump(t, 0.0, 70 * k(0.9, 1.1), 38, 0.09, 1.0, 0.03)
    sig += burst(t, 0.0, r.standard_normal(len(t)), 520, 0.05, 0.7)
    sig += thump(t, gap, 62 * k(0.9, 1.1), 34, 0.1, 0.85, 0.03)                         # Hinterachse
    sig += burst(t, gap, r.standard_normal(len(t)), 460, 0.06, 0.6)
    sig += ring(t, 0.0, [95 * k(0.95, 1.05), 160], 0.2, 0.18)                           # Aufbau wippt
    sig += burst(t, gap + 0.03, r.standard_normal(len(t)), 200, 0.22, 0.35)
    return normalize(fade_out(sig), -5.0)


def tram_hit(i):
    r = rng_for(f"tram_hit_{i}")
    k = lambda lo, hi: r.uniform(lo, hi)
    t = tvec(1.3)
    sig = thump(t, 0.0, 58 * k(0.9, 1.1), 30, 0.3, 1.0, 0.06)
    sig += burst(t, 0.0, r.standard_normal(len(t)), 420, 0.12, 0.9)
    sig += ring(t, 0.004, [180 * k(0.95, 1.05), 463, 782 * k(0.95, 1.05), 1190], 0.32, 0.3)   # Blech der Front
    sig += burst(t, 0.0, r.standard_normal(len(t)), 2400, 0.02, 0.4, 500)
    sig += burst(t, 0.05, r.standard_normal(len(t)), 180, 0.45, 0.35)                   # Nachhall zwischen den Häusern
    return normalize(fade_out(sig, 25.0), -3.0)


def main():
    for i in range(4):
        write_wav(f"body_hit_{i}", body_hit(i, False))
    for i in range(2):
        write_wav(f"body_hit_hard_{i}", body_hit(i, True))
        write_wav(f"tram_hit_{i}", tram_hit(i))
    for i in range(3):
        write_wav(f"overrun_{i}", overrun(i))
    print("fertig:", sorted(os.listdir(OUT)))


if __name__ == "__main__":
    main()
