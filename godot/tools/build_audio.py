#!/usr/bin/env python3
"""Erzeugt die Klänge des Godot-Versuchs als WAV (einmal laufen lassen, Ergebnis liegt in assets/audio/).

  /pfad/zu/venv/bin/python godot/tools/build_audio.py

Alles ist selbst synthetisiert (numpy), nichts stammt aus dem Netz. Ausnahme sind die Kenney-Aufnahmen (CC0), die
von Hand nach assets/audio/ kopiert wurden (siehe assets/LIZENZ.md).

Grundsätze gegen den „Blechdosen“-Klang:
  * Keine reinen Sinus mit hartem Einsatz: jede Hüllkurve beginnt mit einem Anstieg von mindestens 2 bis 4 ms.
  * Keine Resonanzfilter: Butterworth-Filter mit Q = 0,707, damit nichts klingelt.
  * Schritte und Schläge sind dumpf: gefiltertes Rauschen (Tiefpass 0,8 bis 2 kHz) plus ein tiefer Anteil (60 bis 120 Hz).
  * Pro Klang mehrere Varianten mit leicht anderen Parametern (fester Seed), zur Laufzeit kommen Tonhöhe und Lautstärke dazu.
"""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
PEAK_DB = -6.0


def rng_for(name: str) -> np.random.Generator:
    return np.random.default_rng(sum(ord(c) * (i + 7) for i, c in enumerate(name)))


def biquad(x, kind, fc, q=0.70710678, sr=SR):
    """Biquad nach den Audio-EQ-Formeln (Robert Bristow-Johnson), Q = 0,707 heißt: keine Überhöhung."""
    w0 = 2 * np.pi * fc / sr
    cw, sw = np.cos(w0), np.sin(w0)
    alpha = sw / (2 * q)
    if kind == "lp":
        b0, b1, b2 = (1 - cw) / 2, 1 - cw, (1 - cw) / 2
    elif kind == "hp":
        b0, b1, b2 = (1 + cw) / 2, -(1 + cw), (1 + cw) / 2
    else:
        raise ValueError(kind)
    a0, a1, a2 = 1 + alpha, -2 * cw, 1 - alpha
    b0, b1, b2, a1, a2 = b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0
    y = np.zeros_like(x)
    x1 = x2 = y1 = y2 = 0.0
    for i in range(len(x)):
        xi = x[i]
        yi = b0 * xi + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1 = x1, xi
        y2, y1 = y1, yi
        y[i] = yi
    return y


def lp(x, fc, order=2, sr=SR):
    for _ in range(order // 2):
        x = biquad(x, "lp", fc, sr=sr)
    return x


def hp(x, fc, sr=SR):
    return biquad(x, "hp", fc, sr=sr)


def tvec(dur, sr=SR):
    return np.arange(int(dur * sr)) / sr


def env(t, attack, tau):
    """Weicher Einsatz (1 - e^(-t/attack)) und exponentielles Abklingen."""
    return (1.0 - np.exp(-t / attack)) * np.exp(-t / tau)


def fade_out(x, ms=6.0, sr=SR):
    n = int(ms * 1e-3 * sr)
    x = x.copy()
    x[-n:] *= np.linspace(1, 0, n) ** 2
    return x


def normalize(x, peak_db=PEAK_DB):
    x = x - np.mean(x)          # kein Gleichanteil
    m = np.max(np.abs(x)) + 1e-12
    return x * (10 ** (peak_db / 20) / m)


def write_wav(name, x, sr=SR):
    os.makedirs(OUT, exist_ok=True)
    data = np.clip(x, -1.0, 1.0)
    pcm = (data * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(pcm.tobytes())


# ---------- Schritte ----------

SURFACES = {
    # Tiefpass, Dauer, Fersen-Tiefe, Fersen-Anteil, Zehen-Verzögerung, Zehen-Anteil, Zehen-Tiefpass
    "pavement": dict(lp=1700, dur=0.19, heel=105, heel_amp=0.55, noise_tau=0.016, toe_delay=0.048, toe_amp=0.30, toe_lp=2100),
    "asphalt": dict(lp=1250, dur=0.20, heel=92, heel_amp=0.70, noise_tau=0.020, toe_delay=0.055, toe_amp=0.20, toe_lp=1500),
    "grass": dict(lp=950, dur=0.24, heel=78, heel_amp=0.40, noise_tau=0.034, toe_delay=0.060, toe_amp=0.30, toe_lp=1100),
}


def footstep(surface, i):
    p = SURFACES[surface]
    r = rng_for(f"step_{surface}_{i}")
    k = lambda lo, hi: r.uniform(lo, hi)
    dur = p["dur"]
    t = tvec(dur)
    cut = p["lp"] * k(0.85, 1.15)
    tau = p["noise_tau"] * k(0.85, 1.2)
    # Fersenstoß: gefiltertes Rauschen, weicher Einsatz
    n = lp(r.standard_normal(len(t)), cut, order=4)
    heel_noise = n * env(t, 0.004 * k(0.8, 1.3), tau)
    # Tiefer Anteil, Tonhöhe fällt leicht
    f = p["heel"] * k(0.9, 1.1)
    heel = np.sin(2 * np.pi * (f * (0.78 + 0.22 * np.exp(-t / 0.03))) * t) * env(t, 0.005, 0.034 * k(0.9, 1.15))
    sig = heel_noise * 0.9 + heel * p["heel_amp"] * 1.6
    # Zehenabrollen: kürzerer, leiserer Stoß
    d0 = p["toe_delay"] * k(0.85, 1.2)
    tt = np.clip(t - d0, 0, None)
    toe_n = lp(r.standard_normal(len(t)), p["toe_lp"] * k(0.85, 1.15), order=4)
    toe = toe_n * env(tt, 0.004, tau * 0.8) * (t >= d0)
    sig = sig + toe * p["toe_amp"] * 1.2 * k(0.8, 1.2)
    if surface == "grass":
        sw = lp(hp(r.standard_normal(len(t)), 500), 1700, order=2)
        sig += sw * env(t, 0.012, 0.05) * 0.12
    return normalize(fade_out(sig))


# ---------- Schläge ----------

def punch(i):
    r = rng_for(f"punch_{i}")
    k = lambda lo, hi: r.uniform(lo, hi)
    t = tvec(0.26)
    f0 = k(64, 88)
    # dumpfer Körpertreffer: fallende tiefe Schwingung, kein Klingeln
    thump = np.sin(2 * np.pi * (f0 * (0.62 + 0.38 * np.exp(-t / 0.05))) * t) * env(t, 0.003, k(0.045, 0.07))
    body = lp(r.standard_normal(len(t)), k(650, 900), order=4) * env(t, 0.003, k(0.016, 0.028))
    cloth = lp(hp(r.standard_normal(len(t)), 300), k(1200, 1700), order=2) * env(t, 0.003, 0.012) * k(0.15, 0.28)
    return normalize(fade_out(thump * 1.0 + body * 0.55 + cloth))


def hit_received(i):
    r = rng_for(f"hit_{i}")
    k = lambda lo, hi: r.uniform(lo, hi)
    t = tvec(0.34)
    f0 = k(50, 68)
    thump = np.sin(2 * np.pi * (f0 * (0.65 + 0.35 * np.exp(-t / 0.06))) * t) * env(t, 0.004, k(0.05, 0.075))
    body = lp(r.standard_normal(len(t)), k(500, 700), order=4) * env(t, 0.004, k(0.03, 0.045))
    grunt = lp(r.standard_normal(len(t)), 420, order=2) * env(t, 0.02, 0.07) * 0.12
    return normalize(fade_out(thump + body * 0.6 + grunt))


def whoosh(i):
    r = rng_for(f"whoosh_{i}")
    k = lambda lo, hi: r.uniform(lo, hi)
    dur = k(0.17, 0.24)
    t = tvec(dur)
    n = r.standard_normal(len(t))
    # Mittenfrequenz steigt und fällt: zwei Tiefpässe hintereinander, dazwischen langsame Hüllkurve
    low = lp(n, k(500, 650), order=4)
    mid = lp(hp(n, 300), k(1000, 1300), order=2)
    shape = np.sin(np.pi * np.clip(t / dur, 0, 1)) ** 2.2
    return normalize(fade_out((low * 0.8 + mid * 0.5) * shape))


def block(i):
    r = rng_for(f"block_{i}")
    k = lambda lo, hi: r.uniform(lo, hi)
    t = tvec(0.2)
    thump = np.sin(2 * np.pi * (k(95, 125) * (0.7 + 0.3 * np.exp(-t / 0.04))) * t) * env(t, 0.003, 0.05)
    body = lp(r.standard_normal(len(t)), k(1100, 1500), order=4) * env(t, 0.003, 0.02)
    return normalize(fade_out(thump * 0.9 + body * 0.6))


def landing(i):
    r = rng_for(f"land_{i}")
    k = lambda lo, hi: r.uniform(lo, hi)
    t = tvec(0.34)
    thump = np.sin(2 * np.pi * (k(44, 56) * (0.7 + 0.3 * np.exp(-t / 0.05))) * t) * env(t, 0.005, k(0.05, 0.07))
    body = lp(r.standard_normal(len(t)), k(300, 420), order=4) * env(t, 0.005, 0.04)
    return normalize(fade_out(thump + body * 0.5))


# ---------- Oberfläche ----------

def soft_tone(f, dur, attack=0.012, release=0.08, harm=0.25):
    t = tvec(dur)
    e = np.minimum(t / attack, 1.0) * np.exp(-np.clip(t - (dur - release * 2), 0, None) / (release * 0.6))
    e = e * (1 - np.exp(-t / attack))
    return (np.sin(2 * np.pi * f * t) + harm * np.sin(2 * np.pi * 2 * f * t)) * e


def alert():
    seq = []
    for f in (640, 860, 640, 860):
        seq.append(soft_tone(f, 0.17))
    x = lp(np.concatenate(seq), 2600, order=2)
    # Die letzten 12 ms bis auf null ausblenden: Der Ton hörte sonst mitten in der Schwingung auf (Knacken am Ende).
    n = int(0.012 * SR)
    x[-n:] *= np.linspace(1.0, 0.0, n)
    return normalize(x, -9.0)


def click():
    r = rng_for("click")
    t = tvec(0.05)
    return normalize(lp(r.standard_normal(len(t)), 1800, order=2) * env(t, 0.002, 0.008) + np.sin(2 * np.pi * 420 * t) * env(t, 0.003, 0.012) * 0.5, -10.0)


def deny():
    return normalize(np.concatenate([soft_tone(230, 0.11, 0.01, 0.04), soft_tone(175, 0.16, 0.01, 0.06)]), -9.0)


# ---------- Stadt ----------

def slow_noise(n, rate_hz, r, sr):
    """Glatte Zufallskurve 0..1 mit etwa `rate_hz` Schwankungen pro Sekunde."""
    pts = max(int(n / sr * rate_hz) + 4, 4)
    v = r.uniform(0, 1, pts)
    x = np.interp(np.linspace(0, pts - 1, n), np.arange(pts), v)
    return x


def ambience(kind):
    """24 Sekunden, nahtlos (Überblendung des Endes in den Anfang), 16 kHz: ferner Verkehr, Wind, tiefes Brummen."""
    sr = 16000
    r = rng_for("ambience_" + kind)
    dur = 24.0
    extra = 2.0
    n = int((dur + extra) * sr)
    t = np.arange(n) / sr
    rumble = lp(r.standard_normal(n), 140, order=4, sr=sr)
    rumble *= 0.6 + 0.4 * slow_noise(n, 0.08, r, sr)
    # ferner Verkehr: breites Rauschen 150 bis 1100 Hz, Lautstärke schwankt, Vorbeifahrten als weiche Hügel
    traffic = lp(hp(r.standard_normal(n), 150, sr=sr), 1100, order=4, sr=sr)
    swell = 0.35 + 0.65 * slow_noise(n, 0.12, r, sr)
    passes = np.zeros(n)
    count = 6 if kind == "day" else 2
    for _ in range(count):
        c = r.uniform(1.0, dur + extra - 1.0)
        w = r.uniform(1.6, 3.2)
        passes += np.exp(-0.5 * ((t - c) / w) ** 2) * r.uniform(0.5, 1.0)
    traffic *= swell * 0.5 + passes * 0.6
    wind = lp(hp(r.standard_normal(n), 250, sr=sr), 700, order=2, sr=sr) * (0.1 + 0.9 * slow_noise(n, 0.05, r, sr))
    if kind == "day":
        mix = rumble * 0.9 + traffic * 0.55 + wind * 0.18
    else:
        mix = rumble * 1.0 + traffic * 0.20 + wind * 0.22
    # Nahtlos: Ende (die zusätzlichen 2 s) gleitend in den Anfang mischen
    ne = int(extra * sr)
    body = mix[: n - ne].copy()
    tail = mix[n - ne :]
    ramp = np.linspace(0, 1, ne)
    body[:ne] = body[:ne] * np.sin(ramp * np.pi / 2) + tail * np.cos(ramp * np.pi / 2)
    body = normalize(body, -16.0 if kind == "day" else -19.0)
    return body, sr


def main():
    for s in SURFACES:
        for i in range(6):
            write_wav(f"step_{s}_{i}", footstep(s, i))
    for i in range(6):
        write_wav(f"punch_{i}", punch(i))
    for i in range(5):
        write_wav(f"hit_{i}", hit_received(i))
    for i in range(4):
        write_wav(f"whoosh_{i}", whoosh(i))
    for i in range(3):
        write_wav(f"block_{i}", block(i))
    for i in range(3):
        write_wav(f"land_{i}", landing(i))
    write_wav("alert", alert())
    write_wav("click", click())
    write_wav("deny", deny())
    for kind in ("day", "night"):
        x, sr = ambience(kind)
        write_wav(f"ambience_{kind}", x, sr)
    print("fertig:", len(os.listdir(OUT)), "Dateien in", os.path.normpath(OUT))


if __name__ == "__main__":
    main()
