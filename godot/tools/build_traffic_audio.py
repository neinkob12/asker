#!/usr/bin/env python3
"""Erzeugt die Klänge des Straßenverkehrs als WAV (einmal laufen lassen, Ergebnis liegt in assets/audio/traffic/).

  python3 godot/tools/build_traffic_audio.py

Alles ist selbst synthetisiert (numpy), nichts stammt aus dem Netz. Danach einmal `godot --headless --path godot --import`,
damit die .import-Dateien entstehen (die gehören mit ins Repository).

  engine.wav     Motorbrummen als nahtlose Schleife (ganze Perioden; das Rauschen wird per FFT gefiltert, also ebenfalls periodisch).
                 Zur Laufzeit wird die Tonhöhe mit dem Tempo verschoben (pitch_scale).
  horn_0/1.wav   Pkw-Hupe, zwei Töne im Terzabstand, weicher Einsatz und Ausklang.
  horn_bus.wav   Bus-Hupe, tiefer.
Fester Seed je Klang, also bei jedem Lauf dieselben Dateien.
"""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "traffic")
PEAK_DB = -8.0


def rng_for(name):
    return np.random.default_rng(sum(ord(c) * (i + 11) for i, c in enumerate(name)))


def fft_lowpass(x, fc, sr=SR):
    """Tiefpass im Frequenzbereich: sanfte Flanke, und das Ergebnis bleibt periodisch (für Schleifen)."""
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1.0 / sr)
    spec *= 1.0 / (1.0 + (f / fc) ** 4)
    return np.fft.irfft(spec, len(x))


def normalize(x, peak_db=PEAK_DB):
    x = x - np.mean(x)
    return x * (10 ** (peak_db / 20) / (np.max(np.abs(x)) + 1e-12))


def write_wav(name, x):
    os.makedirs(OUT, exist_ok=True)
    pcm = (np.clip(x, -1.0, 1.0) * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def engine():
    dur = 1.0
    n = int(SR * dur)
    t = np.arange(n) / SR
    r = rng_for("engine")
    f0 = 46.0                                   # 46 Hz in einer Sekunde = ganze Perioden
    x = np.zeros(n)
    for k in range(1, 13):
        amp = 1.0 / k ** 1.15
        x += amp * np.sin(2 * np.pi * f0 * k * t + r.uniform(0, 2 * np.pi))
    # Zündtakt: leichtes Pulsieren mit ganzzahliger Frequenz
    x *= 1.0 + 0.28 * np.sin(2 * np.pi * 23.0 * t)
    noise = fft_lowpass(r.standard_normal(n), 380.0)
    x = x / np.max(np.abs(x)) * 0.8 + noise / (np.max(np.abs(noise)) + 1e-9) * 0.35
    x = fft_lowpass(x, 1100.0)
    write_wav("engine", normalize(x, -10.0))


def horn(name, f1, f2, dur, seed):
    t = np.arange(int(SR * dur)) / SR
    r = rng_for(seed)
    x = np.zeros_like(t)
    for f, a in ((f1, 1.0), (f2, 0.9)):
        f = f * r.uniform(0.99, 1.01)
        for k, ak in ((1, 1.0), (2, 0.55), (3, 0.40), (4, 0.22), (5, 0.12)):
            x += a * ak * np.sin(2 * np.pi * f * k * t)
    x = np.tanh(1.4 * x)                       # leicht angezerrt wie ein Blechmembran-Horn
    att = np.clip(t / 0.03, 0, 1) ** 2
    rel = np.clip((dur - t) / 0.08, 0, 1) ** 2
    write_wav(name, normalize(x * att * rel))


if __name__ == "__main__":
    engine()
    horn("horn_0", 420.0, 525.0, 0.55, "horn0")
    horn("horn_1", 395.0, 495.0, 0.40, "horn1")
    horn("horn_bus", 300.0, 372.0, 0.70, "hornbus")
    print("Fertig:", sorted(os.listdir(OUT)))
