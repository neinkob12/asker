#!/usr/bin/env python3
"""Erzeugt die Klänge für Waffen, Einschläge und Alarm (Auftrag 54, Teil „Überfälle“; Auftrag 55 Strang „arms“: Revolver,
Schrotflinte, Maschinenpistole, Schläger, Messer) als WAV nach assets/audio/crime/.

  python3 godot/tools/build_crime_audio.py

Alles ist selbst synthetisiert (numpy), nichts stammt aus dem Netz. Wie `build_audio.py`: weicher Einsatz (mindestens 1 ms),
Filter ohne Resonanz, feste Samen je Klang. Nur numpy nötig. Danach einmal `godot --headless --path godot --import`.
Die Klänge von Auftrag 54 (Pistole, Einschläge, Alarm) laufen weiter über die einfachen Schleifenfilter, damit ihre Dateien
byte-gleich bleiben; die neuen nehmen `lowpass_fast` (gleiche Filter, Faltung statt Schleife).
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


def lowpass_fast(x, fc):
    """Wie `lowpass` (zweimal Tiefpass erster Ordnung), aber als Faltung mit der abgeschnittenen Impulsantwort."""
    a = 1.0 - np.exp(-2.0 * np.pi * fc / SR)
    n = int(min(max(7.0 / a, 24), 4000))
    k = a * (1.0 - a) ** np.arange(n)
    y = np.convolve(x, k)[: len(x)]
    return np.convolve(y, k)[: len(x)]


def highpass_fast(x, fc):
    return x - lowpass_fast(x, fc)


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


# --- Auftrag 55: neue Waffen ---

def tick(t, at, f, amp, dur=0.03, noise=None, r=None):
    """Ein kurzes Klicken (metallisch): Rauschen im Band plus ein Ton, ab dem Zeitpunkt `at`."""
    tt = np.clip(t - at, 0, None)
    m = (t >= at)
    n = highpass_fast(lowpass_fast(r.standard_normal(len(t)), 5200), 800) if noise is None else noise
    s = n * env(tt, 0.0008, dur / 3.0) * m
    s += np.sin(2 * np.pi * f * tt) * env(tt, 0.0008, dur / 2.0) * m * 0.35
    return s * amp


def revolver(i):
    r = rng_for(f"revolver_{i}")
    k = lambda lo, hi: r.uniform(lo, hi)
    t = tvec(0.95)
    n = r.standard_normal(len(t))
    crack = highpass_fast(n, 1400) * env(t, 0.0006, 0.009 * k(0.9, 1.2))
    body = lowpass_fast(n, 2100 * k(0.85, 1.15)) * env(t, 0.001, 0.055 * k(0.9, 1.2))
    thump = np.sin(2 * np.pi * (42 + 95 * np.exp(-t / 0.03)) * t) * env(t, 0.002, 0.11)
    tail = lowpass_fast(r.standard_normal(len(t)), 700) * env(t, 0.012, 0.26 * k(0.9, 1.2)) * 0.34
    return normalize(fade_out(crack * 0.95 + body * 1.15 + thump * 1.1 + tail), -2.5)


def shotgun(i):
    r = rng_for(f"shotgun_{i}")
    k = lambda lo, hi: r.uniform(lo, hi)
    t = tvec(1.1)
    n = r.standard_normal(len(t))
    crack = highpass_fast(n, 900) * env(t, 0.0008, 0.012 * k(0.9, 1.2))
    body = lowpass_fast(n, 1700 * k(0.85, 1.15)) * env(t, 0.0012, 0.075 * k(0.9, 1.2))
    thump = np.sin(2 * np.pi * (34 + 80 * np.exp(-t / 0.04)) * t) * env(t, 0.003, 0.14)
    tail = lowpass_fast(r.standard_normal(len(t)), 600) * env(t, 0.015, 0.34 * k(0.9, 1.2)) * 0.4
    return normalize(fade_out(crack * 0.8 + body * 1.2 + thump * 1.2 + tail), -2.0)


def smg(i):
    r = rng_for(f"smg_{i}")
    k = lambda lo, hi: r.uniform(lo, hi)
    t = tvec(0.28)
    n = r.standard_normal(len(t))
    crack = highpass_fast(n, 2200) * env(t, 0.0005, 0.005 * k(0.9, 1.2))
    body = lowpass_fast(n, 3200 * k(0.85, 1.15)) * env(t, 0.0008, 0.016 * k(0.9, 1.2))
    thump = np.sin(2 * np.pi * (70 + 120 * np.exp(-t / 0.015)) * t) * env(t, 0.0015, 0.035)
    tail = lowpass_fast(r.standard_normal(len(t)), 1100) * env(t, 0.006, 0.07) * 0.2
    return normalize(fade_out(crack * 0.95 + body * 1.0 + thump * 0.8 + tail, 6.0), -3.5)


def pump():
    r = rng_for("pump")
    t = tvec(0.5)
    sig = tick(t, 0.02, 520, 0.9, 0.07, r=r) + tick(t, 0.07, 1500, 0.5, 0.03, r=r)      # Vorderschaft zurück
    sig += tick(t, 0.24, 380, 1.0, 0.09, r=r) + tick(t, 0.30, 2100, 0.6, 0.025, r=r)     # und vor: Patrone im Lauf
    return normalize(fade_out(sig), -6.0)


def hammer():
    r = rng_for("hammer")
    t = tvec(0.16)
    sig = tick(t, 0.0, 1300, 0.9, 0.025, r=r) + tick(t, 0.055, 2500, 0.7, 0.02, r=r)      # Hahn spannen: zwei Zähne
    return normalize(fade_out(sig, 4.0), -8.0)


def shell():
    r = rng_for("shell")
    t = tvec(0.22)
    sig = tick(t, 0.0, 900, 0.8, 0.06, r=r) + tick(t, 0.07, 2000, 0.45, 0.025, r=r)       # Patrone ins Magazin
    return normalize(fade_out(sig, 5.0), -8.0)


def reload_revolver():
    r = rng_for("reload_revolver")
    t = tvec(1.6)
    sig = tick(t, 0.02, 1100, 0.7, 0.05, r=r)                                           # Trommel raus
    for j in range(6):
        sig += tick(t, 0.38 + 0.085 * j, 1800 + 120 * j, 0.45, 0.02, r=r)               # Patronen rein, Zahnrad
    sig += tick(t, 1.2, 800, 0.9, 0.07, r=r) + tick(t, 1.27, 2300, 0.6, 0.02, r=r)     # Trommel zu
    return normalize(fade_out(sig), -7.0)


def reload_smg():
    r = rng_for("reload_smg")
    t = tvec(1.7)
    sig = tick(t, 0.02, 700, 0.8, 0.06, r=r)                                            # Magazin raus
    sig += tick(t, 0.62, 550, 1.0, 0.08, r=r) + tick(t, 0.68, 1700, 0.6, 0.03, r=r)    # Magazin rein
    sig += tick(t, 1.12, 420, 1.0, 0.09, r=r) + tick(t, 1.2, 2200, 0.7, 0.025, r=r)    # Verschluss zurück und vor
    return normalize(fade_out(sig), -7.0)


# Auftrag 59, neue Bewegung (`--anim=neu`): dieselben Klänge, die Klicks sitzen auf den Bildern der neuen Nachlade-Bewegung
# (Zeiten = Anteile aus `hand_motion_data.gd` und `hand_reload.gd` mal `reload_time` der Waffe).
def reload_new():
    r = rng_for("reload_neu")
    t = tvec(1.45)
    sig = tick(t, 0.20, 1900, 0.5, 0.03, r=r)                                           # Magazin fällt
    sig += tick(t, 0.80, 1500, 0.8, 0.045, r=r) + tick(t, 0.86, 2300, 0.4, 0.02, r=r)  # Magazin rein
    sig += tick(t, 1.12, 1100, 0.9, 0.05, r=r) + tick(t, 1.19, 2600, 0.8, 0.025, r=r)  # Schlitten zurück und vor
    return normalize(fade_out(sig), -7.0)


def reload_revolver_new():
    r = rng_for("reload_revolver_neu")
    t = tvec(2.7)
    sig = tick(t, 0.34, 1100, 0.7, 0.05, r=r)                                           # Trommel raus
    sig += tick(t, 0.77, 1500, 0.5, 0.03, r=r)                                          # Ausstoßer
    for j in range(6):
        sig += tick(t, 0.98 + 0.045 * j + 0.012 * (j % 3), 3300 + 260 * (j % 4), 0.2, 0.03, r=r)      # Hülsen am Boden
    sig += tick(t, 1.70, 900, 0.8, 0.05, r=r) + tick(t, 1.76, 2000, 0.5, 0.02, r=r)    # Schnelllader sitzt und löst aus
    sig += tick(t, 2.38, 800, 0.9, 0.07, r=r) + tick(t, 2.43, 2300, 0.6, 0.02, r=r)    # Trommel zu
    return normalize(fade_out(sig), -7.0)


def reload_smg_new():
    r = rng_for("reload_smg_neu")
    t = tvec(1.75)
    sig = tick(t, 0.21, 700, 0.8, 0.06, r=r)                                            # Magazin fällt
    sig += tick(t, 0.92, 550, 1.0, 0.08, r=r) + tick(t, 0.98, 1700, 0.6, 0.03, r=r)    # Magazin rein
    sig += tick(t, 1.41, 420, 0.9, 0.07, r=r) + tick(t, 1.49, 2200, 0.9, 0.03, r=r)    # Verschluss zurück und vor
    return normalize(fade_out(sig), -7.0)


def shell_new():
    r = rng_for("shell_neu")
    t = tvec(0.62)
    sig = tick(t, 0.37, 900, 0.5, 0.05, r=r) + tick(t, 0.45, 2000, 0.6, 0.03, r=r)      # Patrone an die Klappe, rein
    return normalize(fade_out(sig, 5.0), -8.0)


def swing_bat(i):
    r = rng_for(f"swing_bat_{i}")
    t = tvec(0.42)
    n = r.standard_normal(len(t))
    sw = np.exp(-((t - 0.17) / 0.09) ** 2)                                              # Anschwellen und Abklingen
    sig = lowpass_fast(n, 1100 + r.uniform(-120, 120)) * sw + lowpass_fast(n, 380) * sw * 0.8
    sig *= (1 - np.exp(-t / 0.02))
    return normalize(fade_out(sig, 12.0), -8.0)


def swing_knife(i):
    r = rng_for(f"swing_knife_{i}")
    t = tvec(0.2)
    n = r.standard_normal(len(t))
    sw = np.exp(-((t - 0.06) / 0.035) ** 2)
    sig = highpass_fast(lowpass_fast(n, 7000), 2200 + r.uniform(-200, 200)) * sw
    sig *= (1 - np.exp(-t / 0.006))
    return normalize(fade_out(sig, 8.0), -10.0)


def thud_body(i):
    r = rng_for(f"thud_body_{i}")
    k = lambda lo, hi: r.uniform(lo, hi)
    t = tvec(0.34)
    n = r.standard_normal(len(t))
    sig = np.sin(2 * np.pi * (70 + 70 * np.exp(-t / 0.02)) * t * k(0.92, 1.1)) * env(t, 0.001, 0.07)
    sig += lowpass_fast(n, 650 * k(0.85, 1.2)) * env(t, 0.0008, 0.035) * 0.9
    sig += highpass_fast(lowpass_fast(n, 4000), 1800) * env(t, 0.0005, 0.006) * 0.35    # kurzer Schlag-Anschlag
    return normalize(fade_out(sig, 10.0), -5.0)


def stab(i):
    r = rng_for(f"stab_{i}")
    k = lambda lo, hi: r.uniform(lo, hi)
    t = tvec(0.28)
    n = r.standard_normal(len(t))
    sig = highpass_fast(lowpass_fast(n, 5200), 1500) * env(t, 0.002, 0.03 * k(0.9, 1.2)) * 0.6    # Zischen der Klinge
    sig += lowpass_fast(n, 420 * k(0.9, 1.2)) * env(t, 0.004, 0.05) * 1.1                            # nass, dumpf
    sig += np.sin(2 * np.pi * 130 * t) * env(t, 0.003, 0.04) * 0.5
    return normalize(fade_out(sig, 10.0), -6.0)


def main():
    for i in range(3):
        write_wav(f"pistol_{i}", pistol(i))
        write_wav(f"impact_world_{i}", impact(i, "world"))
    for i in range(2):
        write_wav(f"impact_metal_{i}", impact(i, "metal"))
    write_wav("reload", reload_sound())
    write_wav("dry", dry())
    write_wav("alarm", alarm())
    # Auftrag 55
    for i in range(3):
        write_wav(f"revolver_{i}", revolver(i))
        write_wav(f"shotgun_{i}", shotgun(i))
        write_wav(f"smg_{i}", smg(i))
        write_wav(f"thud_body_{i}", thud_body(i))
    for i in range(2):
        write_wav(f"swing_bat_{i}", swing_bat(i))
        write_wav(f"swing_knife_{i}", swing_knife(i))
        write_wav(f"stab_{i}", stab(i))
    write_wav("pump", pump())
    write_wav("hammer", hammer())
    write_wav("shell", shell())
    write_wav("reload_revolver", reload_revolver())
    write_wav("reload_smg", reload_smg())
    write_wav("reload_neu", reload_new())
    write_wav("reload_revolver_neu", reload_revolver_new())
    write_wav("reload_smg_neu", reload_smg_new())
    write_wav("shell_neu", shell_new())
    print("fertig:", sorted(os.listdir(OUT)))


if __name__ == "__main__":
    main()
