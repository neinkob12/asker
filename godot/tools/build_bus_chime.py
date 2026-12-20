#!/usr/bin/env python3
"""Erzeugt die Türklänge des Busses (Auftrag 56) als WAV nach assets/audio/traffic/ (einmal laufen lassen):

  python3 godot/tools/build_bus_chime.py

  bus_chime.wav   „Ding-dong“ beim Öffnen der Türen: zwei weiche Glockentöne.
  bus_beep.wav    kurzer Warnton vor dem Schließen: drei schnelle Pieptöne.
Selbst synthetisiert (numpy), nichts aus dem Netz. Danach einmal `godot --headless --path godot --import`.
"""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "traffic")


def bell(freq, dur, decay):
    t = np.arange(int(SR * dur)) / SR
    x = np.sin(2 * np.pi * freq * t) + 0.35 * np.sin(2 * np.pi * freq * 2.76 * t) + 0.15 * np.sin(2 * np.pi * freq * 5.4 * t)
    env = np.exp(-decay * t) * np.minimum(1.0, t / 0.004)
    return x * env


def beep(freq, dur):
    t = np.arange(int(SR * dur)) / SR
    env = np.minimum(1.0, t / 0.006) * np.minimum(1.0, (dur - t) / 0.01)
    return np.sin(2 * np.pi * freq * t) * env


def save(name, x, peak_db=-9.0):
    x = x * (10 ** (peak_db / 20) / (np.max(np.abs(x)) + 1e-12))
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print(name, len(x) / SR, "s")


chime = np.zeros(int(SR * 1.8))
a = bell(880.0, 1.0, 5.0)
b = bell(660.0, 1.1, 4.5)
chime[: len(a)] += a
chime[int(SR * 0.42) : int(SR * 0.42) + len(b)] += b
save("bus_chime.wav", chime)

pips = np.zeros(int(SR * 0.9))
for k in range(3):
    p = beep(1250.0, 0.11)
    s0 = int(SR * 0.28 * k)
    pips[s0 : s0 + len(p)] += p
save("bus_beep.wav", pips, -12.0)
