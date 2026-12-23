#!/usr/bin/env python3
"""Erzeugt die Klänge für Waffen, Einschläge und Alarm (Auftrag 54, Teil „Überfälle“; Auftrag 55 Strang „arms“: Revolver,
Schrotflinte, Maschinenpistole, Schläger, Messer) als WAV nach assets/audio/crime/.

  python3 godot/tools/build_crime_audio.py

Alles ist selbst synthetisiert (numpy), nichts stammt aus dem Netz. Wie `build_audio.py`: weicher Einsatz (mindestens 1 ms),
Filter ohne Resonanz, feste Samen je Klang. Nur numpy nötig. Danach einmal `godot --headless --path godot --import`.
Nachladen, Leerklick und Alarm von Auftrag 54 laufen weiter über die einfachen Schleifenfilter, damit ihre Dateien
byte-gleich bleiben; alles andere nimmt `lowpass_fast` (gleiche Filter, Faltung statt Schleife).
"""
import os
import sys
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


# --- Auftrag 65: Knall mit Wumms, Hall je Ort, Einschläge je Material, Hülsen ---

def band(x, lo, hi):
    return highpass_fast(lowpass_fast(x, hi), lo)


def drive(x, amount):
    """Weiche Sättigung: hebt den Körper des Knalls an, ohne dass die Spitze übersteuert (macht ihn lauter und dichter)."""
    return np.tanh(x * amount) / np.tanh(amount)


# Länge, Knall (Höhe, Dauer), Körper (Band, Dauer), Bass (von, nach Hz, Dauer), Antrieb, Verschluss (s nach dem Schuss, 0 = keiner), Spitze
GUNS = {
    "pistol": (0.42, 1700, 0.0045, (190, 2300), 0.026, (190, 52), 0.075, 2.4, 0.045, -1.6),
    "revolver": (0.6, 1200, 0.008, (120, 1700), 0.05, (165, 40), 0.12, 3.0, 0.0, -1.2),
    "shotgun": (0.75, 750, 0.012, (80, 1300), 0.075, (130, 33), 0.16, 3.4, 0.0, -1.0),
    "smg": (0.26, 2000, 0.0035, (230, 2700), 0.017, (210, 66), 0.045, 2.2, 0.026, -2.2),
}


def gun(name, i):
    r = rng_for(f"{name}_65_{i}")
    k = lambda lo, hi: r.uniform(lo, hi)  # noqa: E731
    dur, crack_hz, crack_t, body_hz, body_t, bass, bass_t, amount, bolt, peak = GUNS[name]
    t = tvec(dur)
    n, m = r.standard_normal(len(t)), r.standard_normal(len(t))
    crack = highpass_fast(n, crack_hz * k(0.85, 1.15)) * env(t, 0.00035, crack_t * k(0.85, 1.25))
    snap = band(m, 2600, 7500) * env(t, 0.0003, 0.0016) * 1.3                    # der erste Schlag
    body = band(n, body_hz[0], body_hz[1] * k(0.85, 1.2)) * env(t, 0.0009, body_t * k(0.85, 1.2))
    body /= np.max(np.abs(body)) + 1e-9
    sweep = bass[1] + (bass[0] - bass[1]) * np.exp(-t / 0.018)
    thump = np.sin(2 * np.pi * np.cumsum(sweep * k(0.94, 1.06)) / SR) * env(t, 0.0012, bass_t)
    air = lowpass_fast(r.standard_normal(len(t)), 420) * env(t, 0.004, bass_t * 1.3)
    air /= np.max(np.abs(air)) + 1e-9
    # Körper und Bass gesättigt, der helle Schlag bleibt obenauf stehen (nur Bass klingt wie eine Trommel, nicht wie ein Schuss)
    sig = drive(body * 1.0 + thump * 0.42 + air * 0.3, amount) * 0.62 + crack / np.max(np.abs(crack)) * 1.0 + snap / np.max(np.abs(snap)) * 0.45
    if bolt > 0:
        at = bolt * k(0.9, 1.15)
        sig = sig + tick(t, at, 1750 * k(0.9, 1.1), 0.09, 0.02, r=r) + tick(t, at + 0.02, 2600 * k(0.9, 1.1), 0.07, 0.014, r=r)
    sig = normalize(sig, peak)
    sig[:16] *= np.linspace(0, 1, 16)
    return fade_out(sig, 25.0)


# Ort: Länge, erste Echos (Zahl, frühestes, spätestes s), Höhe, Nachhall (s), Tiefe
PLACES = {
    "street": (1.5, 5, 0.09, 0.42, 1300, 0.3, 130),
    "alley": (1.1, 14, 0.018, 0.3, 2300, 0.2, 170),
    "room": (0.55, 18, 0.004, 0.07, 3400, 0.11, 190),
    "station": (2.4, 16, 0.03, 0.5, 1700, 0.62, 110),
}


def tail(place, i):
    """Nur der Hall, ohne den Knall: einzelne Echos der Häuser und dahinter ein dichter Nachhall, der dumpfer wird."""
    r = rng_for(f"tail_65_{place}_{i}")
    dur, echoes, first, last, bright, t60, low = PLACES[place]
    t = tvec(dur)
    src = tvec(0.09)
    burst = band(r.standard_normal(len(src)), low, bright) * env(src, 0.0012, 0.022)
    sig = np.zeros(len(t))
    for j in range(echoes):
        at = first * (last / first) ** (j / max(echoes - 1, 1)) * r.uniform(0.9, 1.1)
        dull = lowpass_fast(burst, bright * (1.0 - 0.6 * j / echoes))
        a = int(at * SR)
        e = min(a + len(dull), len(sig))
        sig[a:e] += dull[: e - a] * r.uniform(0.6, 1.0) * 0.85 ** (j * 6 / echoes)
    sig /= np.max(np.abs(sig)) + 1e-9
    wash = band(r.standard_normal(len(t)), low, bright * 0.7) * (1 - np.exp(-t / (first * 1.5 + 0.004))) * np.exp(-t / t60)
    deep = lowpass_fast(r.standard_normal(len(t)), 260) * (1 - np.exp(-t / 0.02)) * np.exp(-t / (t60 * 1.3))
    sig = sig * 0.75 + wash / np.max(np.abs(wash)) * 0.7 + deep / np.max(np.abs(deep)) * 0.4
    return normalize(fade_out(sig, 80.0), -4.0)


def partials(t, r, freqs, tau, at=0.0):
    tt = np.clip(t - at, 0, None)
    return sum(np.sin(2 * np.pi * f * tt + r.uniform(0, 6.3)) * env(tt, 0.0004, tau * (freqs[0] / f) ** 0.6) * a * (t >= at)
               for f, a in zip(freqs, (1.0, 0.7, 0.5, 0.35, 0.25)))


def casing(i):
    """Messing auf Stein: drei, vier helle Hüpfer, jeder leiser und schneller."""
    r = rng_for(f"casing_65_{i}")
    t = tvec(0.42)
    f = r.uniform(3300, 4600)
    sig, at, gap, amp = np.zeros(len(t)), 0.0, r.uniform(0.09, 0.13), 1.0
    for _ in range(4):
        sig += partials(t, r, [f, f * 1.51, f * 2.17], 0.022, at) * amp + tick(t, at, f * 0.7, 0.25 * amp, 0.006, r=r)
        at, gap, amp = at + gap, gap * r.uniform(0.5, 0.7), amp * r.uniform(0.4, 0.6)
    return normalize(fade_out(sig, 20.0), -9.0)


def casing_shot(i):
    """Schrothülse: Pappe mit Messingboden, dumpf und kurz."""
    r = rng_for(f"casing_shot_65_{i}")
    t = tvec(0.34)
    sig = np.zeros(len(t))
    for at, amp in ((0.0, 1.0), (r.uniform(0.1, 0.13), 0.5), (r.uniform(0.17, 0.2), 0.25)):
        sig += tick(t, at, r.uniform(700, 900), amp, 0.03, r=r) + partials(t, r, [2100, 3350], 0.012, at) * amp * 0.25
    return normalize(fade_out(sig, 20.0), -9.0)


def impact_new(kind, i):
    r = rng_for(f"impact_65_{kind}_{i}")
    k = lambda lo, hi: r.uniform(lo, hi)  # noqa: E731
    t = tvec({"glass": 0.75, "metal": 0.5}.get(kind, 0.32))
    n = r.standard_normal(len(t))
    hit = band(n, 300, 4200) * env(t, 0.0004, 0.006)
    if kind == "world":                    # Putz: Schlag, dann rieselt es
        sig = hit * 1.1 + band(n, 120, 1500) * env(t, 0.0008, 0.022) * 1.4 + np.sin(2 * np.pi * 150 * k(0.85, 1.15) * t) * env(t, 0.001, 0.03) * 0.8
        for _ in range(14):
            sig += tick(t, k(0.03, 0.24), k(1500, 3600), k(0.03, 0.14), 0.006, r=r)
    elif kind == "asphalt":
        sig = hit * 1.3 + band(n, 200, 2400) * env(t, 0.0006, 0.014) * 1.2 + partials(t, r, [2900 * k(0.8, 1.3), 4300], 0.05) * 0.22
    elif kind == "metal":                  # Blech: schepperndes Scheibchen mit unreinen Obertönen
        f = 620 * k(0.8, 1.35)
        sig = hit * 0.9 + partials(t, r, [f, f * 1.73, f * 2.56, f * 3.91, f * 5.3], 0.075) * 0.5 + np.sin(2 * np.pi * 170 * t) * env(t, 0.001, 0.03) * 0.5
    elif kind == "glass":                  # Loch, dann fallen Splitter
        sig = highpass_fast(n, 2400) * env(t, 0.0004, 0.02) * 0.9 + hit * 0.5
        for _ in range(26):
            f = k(2600, 7800)
            sig += partials(t, r, [f, f * 1.47], 0.022, 0.02 + 0.55 * k(0, 1) ** 1.7) * k(0.05, 0.3)
    elif kind == "wood":
        f = 310 * k(0.85, 1.2)
        sig = hit * 0.8 + partials(t, r, [f, f * 2.3, f * 3.7], 0.03) * 0.9 + band(n, 900, 3800) * env(t, 0.004, 0.03) * 0.5
    else:                                  # Erde: dumpf
        sig = lowpass_fast(n, 700) * env(t, 0.001, 0.035) * 3.0 + np.sin(2 * np.pi * 95 * t) * env(t, 0.002, 0.045) * 0.7
    return normalize(fade_out(sig, 25.0), -5.0)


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


def till_open():
    """Ladenkasse: Taste, Riegel schnappt, die Lade rollt auf und schlägt an, Münzen klirren nach."""
    r = rng_for("till_open")
    t = tvec(0.85)
    sig = tick(t, 0.0, 1700, 0.35, 0.02, r=r) + tick(t, 0.075, 620, 1.0, 0.05, r=r)
    roll = band(r.standard_normal(len(t)), 260, 1500) * np.clip((t - 0.08) / 0.02, 0, 1) * np.exp(-np.clip(t - 0.08, 0, None) / 0.055)
    sig += roll * 0.45 + tick(t, 0.20, 340, 1.0, 0.07, r=r) + tick(t, 0.205, 1150, 0.5, 0.03, r=r)
    for j in range(9):
        at = 0.205 + 0.03 * j + 0.012 * r.random()
        sig += partials(t, r, [3100 + 900 * r.random(), 5200 + 1100 * r.random(), 7600], 0.045, at) * 0.16 * np.exp(-j / 3.2)
    return normalize(fade_out(sig, 30.0), -6.0)


def note(i):
    """Ein Bündel Scheine klatscht auf die Platte: Papier, kurz und trocken."""
    r = rng_for(f"note_{i}")
    t = tvec(0.20)
    sig = band(r.standard_normal(len(t)), 900, 5200) * env(t, 0.004, 0.022) * 0.9
    sig += lowpass(r.standard_normal(len(t)), 420) * env(t, 0.002, 0.018) * 1.6
    late = np.clip(t - 0.045, 0, None)
    sig += band(r.standard_normal(len(t)), 2200, 7000) * env(late, 0.006, 0.02) * (t >= 0.045) * 0.25
    return normalize(fade_out(sig, 12.0), -9.0)


def robbery_sounds():
    write_wav("till_open", till_open())
    for i in range(3):
        write_wav(f"note_{i}", note(i))


def main():
    if "--nur=ueberfall" in sys.argv:
        robbery_sounds()
        return
    robbery_sounds()
    for name, many in (("pistol", 5), ("revolver", 5), ("shotgun", 5), ("smg", 6)):
        for i in range(many):
            write_wav(f"{name}_{i}", gun(name, i))
    for place in PLACES:
        for i in range(2):
            write_wav(f"tail_{place}_{i}", tail(place, i))
    for i in range(4):
        write_wav(f"casing_{i}", casing(i))
    for i in range(2):
        write_wav(f"casing_shot_{i}", casing_shot(i))
    for kind, many in (("world", 3), ("metal", 3), ("glass", 3), ("wood", 2), ("earth", 2), ("asphalt", 2)):
        for i in range(many):
            write_wav(f"impact_{kind}_{i}", impact_new(kind, i))
    write_wav("reload", reload_sound())
    write_wav("dry", dry())
    write_wav("alarm", alarm())
    # Auftrag 55
    for i in range(3):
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
