#!/usr/bin/env python3
"""Erzeugt die Klänge des Straßenlebens als WAV (Auftrag 55, Strang `life`; einmal laufen lassen, Ergebnis liegt in assets/audio/life/).

  python3 godot/tools/build_life_audio.py            # alles
  python3 godot/tools/build_life_audio.py rain       # nur Regen (rain_light, rain_heavy)

Alles ist selbst synthetisiert (numpy), nichts stammt aus dem Netz. Danach einmal `godot --headless --path godot --import`,
damit die .import-Dateien entstehen (die gehören mit ins Repository).

  rain_light.wav, rain_heavy.wav   Regen als nahtlose Schleife (8 s, FFT-gefiltertes Rauschen plus Tropfen; periodisch)
  thunder_0..2.wav                 Donner: Knall, Grollen mit Nachhall (4 bis 7 s), tief gefiltert
  coo_0/1.wav, wings.wav           Taube: Gurren (drei Silben), Flügelschlag beim Auffliegen
  caw_0/1.wav                      Krähe
  busker.wav                       Straßenmusiker: gezupfte Gitarre (Karplus-Strong), Akkordfolge als Schleife (gut 10 s)
  wind.wav                         Wind: breitbandiges Rauschen mit langsamem Auf- und Abschwellen (10 s, periodisch)
  lantern_hum.wav                  Laternenbrummen: 100 Hz mit Obertönen und feinem Knistern (2 s, periodisch)
  radio_beat.wav, radio_talk.wav, radio_classic.wav
                                   Autoradio: ruhiger Beat, Nachrichten-Gemurmel (Formantrauschen, keine Wörter), Klassik-ähnlich;
                                   je 48 s als Schleife, 22,05 kHz mono
Fester Seed je Klang, also bei jedem Lauf dieselben Dateien.
"""
import os
import sys
import wave

import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "life")


def rng_for(name):
    return np.random.default_rng(sum(ord(c) * (i + 13) for i, c in enumerate(name)))


def fft_filter(x, lo=None, hi=None, order=4, sr=SR):
    """Band im Frequenzbereich (sanfte Flanken). Das Ergebnis bleibt periodisch (für Schleifen)."""
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1.0 / sr)
    g = np.ones_like(f)
    if hi:
        g *= 1.0 / (1.0 + (f / hi) ** order)
    if lo:
        g *= 1.0 - 1.0 / (1.0 + (f / lo) ** order)
    return np.fft.irfft(spec * g, len(x))


def normalize(x, peak_db=-6.0):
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
    print("  %-16s %5.1f s  %4d KB" % (name, len(x) / SR, len(pcm) * 2 // 1024))


# ------------------------------------------------------------------------------------------------ Regen

def rain(name, density, bright, peak_db):
    n = SR * 8
    r = rng_for(name)
    base = fft_filter(r.standard_normal(n), lo=900.0, hi=bright)          # Rauschen, wie Regen auf Asphalt
    hush = fft_filter(r.standard_normal(n), lo=120.0, hi=700.0) * 0.5      # dazu ein dumpfes Grundrauschen
    drops = np.zeros(n)
    idx = r.integers(0, n, int(density * 8))
    drops[idx] = r.uniform(0.3, 1.0, len(idx))
    drops = fft_filter(drops, lo=1500.0, hi=7500.0, order=2)               # einzelne Tropfen
    wob = 1.0 + 0.12 * np.sin(2 * np.pi * np.arange(n) / SR * 0.25 + r.uniform(0, 6.28))
    x = (base / np.std(base) * 0.55 + hush / np.std(hush) * 0.25 + drops / (np.std(drops) + 1e-9) * 0.22) * wob
    write_wav(name, normalize(x, peak_db))


# ------------------------------------------------------------------------------------------------ Wind und Laterne

def wind():
    n = SR * 10
    r = rng_for("wind")
    base = fft_filter(r.standard_normal(n), lo=90.0, hi=900.0, order=3)
    whistle = fft_filter(r.standard_normal(n), lo=1100.0, hi=2400.0, order=4)
    t = np.arange(n) / SR
    swell = 0.55 + 0.30 * np.sin(2 * np.pi * t / 10.0 * 1.0 + 0.7) + 0.15 * np.sin(2 * np.pi * t / 10.0 * 3.0 + 2.1)
    x = (base / np.std(base) * 0.8 + whistle / np.std(whistle) * 0.12 * (0.5 + 0.5 * np.sin(2 * np.pi * t / 10.0 * 2.0))) * swell
    write_wav("wind", normalize(x, -8.0))


def lantern_hum():
    n = SR * 2
    r = rng_for("lantern_hum")
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * 100.0 * t) * 0.6 + np.sin(2 * np.pi * 200.0 * t + 0.4) * 0.25 + np.sin(2 * np.pi * 300.0 * t + 1.1) * 0.12
    x += np.sin(2 * np.pi * 50.0 * t) * 0.08
    crackle = np.zeros(n)
    idx = r.integers(0, n, 14)
    crackle[idx] = r.uniform(0.2, 1.0, len(idx))
    crackle = fft_filter(crackle, lo=2500.0, hi=6000.0, order=2)
    x = x / np.std(x) * 0.7 + crackle / (np.std(crackle) + 1e-9) * 0.05
    write_wav("lantern_hum", normalize(x, -12.0))


# ------------------------------------------------------------------------------------------------ Donner

def thunder(name, dur, low, seed_shift):
    n = int(SR * dur)
    r = rng_for(name + str(seed_shift))
    t = np.arange(n) / SR
    x = r.standard_normal(n)
    # Grollen: tief gefiltertes Rauschen mit mehreren abklingenden Wellen (Echos an Wolken und Häusern)
    rumble = fft_filter(x, lo=25.0, hi=low, order=3)
    env = np.zeros(n)
    t0 = 0.0
    amp = 1.0
    while t0 < dur * 0.8:
        k = (t > t0)
        env += amp * k * np.exp(-(t - t0) / r.uniform(0.5, 1.3)) * np.clip((t - t0) / 0.05, 0, 1)
        t0 += r.uniform(0.35, 1.1)
        amp *= r.uniform(0.55, 0.9)
    rumble *= env
    # Knall am Anfang: kurzes, helleres Rauschen
    crack = fft_filter(r.standard_normal(n), lo=150.0, hi=2400.0) * np.exp(-t / 0.09) * np.clip(t / 0.004, 0, 1)
    crack *= 1.4
    y = rumble / (np.max(np.abs(rumble)) + 1e-9) + crack / (np.max(np.abs(crack)) + 1e-9) * 0.6
    y *= np.clip((dur - t) / 0.8, 0, 1)
    write_wav(name, normalize(y, -5.0))


# ------------------------------------------------------------------------------------------------ Tauben und Krähen

def coo(name, f0, seed):
    r = rng_for(name)
    dur = 1.1
    n = int(SR * dur)
    t = np.arange(n) / SR
    x = np.zeros(n)
    # drei Silben: kurz-lang-lang, jede ein weicher Ton mit leichtem Absinken
    for start, ln, f in ((0.02, 0.17, f0 * 1.00), (0.24, 0.30, f0 * 1.08), (0.62, 0.38, f0 * 0.96)):
        m = (t >= start) & (t < start + ln)
        tt = t[m] - start
        fr = f * (1.0 + 0.10 * np.exp(-tt / 0.06)) * (1.0 - 0.12 * tt / ln)
        ph = 2 * np.pi * np.cumsum(fr) / SR
        env = np.sin(np.pi * tt / ln) ** 1.4
        trem = 1.0 + 0.25 * np.sin(2 * np.pi * 21.0 * tt)
        x[m] += env * trem * (np.sin(ph) + 0.35 * np.sin(2 * ph) + 0.1 * np.sin(3 * ph))
    x = fft_filter(x, lo=120.0, hi=1500.0, order=2)
    write_wav(name, normalize(x, -10.0))


def wings():
    r = rng_for("wings")
    dur = 0.75
    n = int(SR * dur)
    t = np.arange(n) / SR
    noise = fft_filter(r.standard_normal(n), lo=250.0, hi=2600.0, order=2)
    pulse = np.zeros(n)
    k = 0.0
    rate = 11.0
    while k < dur:
        i = int(k * SR)
        w = int(0.03 * SR)
        e = np.hanning(w * 2)[w:] if w * 2 > 0 else np.ones(1)
        end = min(n, i + len(e))
        pulse[i:end] += e[: end - i] * r.uniform(0.7, 1.0)
        k += 1.0 / rate * r.uniform(0.9, 1.1)
        rate *= 0.985
    y = noise * (0.15 + pulse) * np.exp(-t / 0.5) * np.clip(t / 0.03, 0, 1)
    write_wav("wings", normalize(y, -10.0))


def caw(name, f0):
    r = rng_for(name)
    dur = 0.55
    n = int(SR * dur)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for start, ln in ((0.02, 0.2), (0.28, 0.22)):
        m = (t >= start) & (t < start + ln)
        tt = t[m] - start
        fr = f0 * (1.25 - 0.35 * tt / ln)
        ph = np.cumsum(fr) / SR
        saw = 2.0 * (ph - np.floor(ph + 0.5))
        env = np.sin(np.pi * tt / ln) ** 0.8
        out[m] += env * saw
    out = fft_filter(out, lo=300.0, hi=2300.0, order=2)
    out *= 1.0 + 0.3 * np.sign(np.sin(2 * np.pi * 90.0 * t))
    write_wav(name, normalize(out, -10.0))


# ------------------------------------------------------------------------------------------------ Gitarre (Karplus-Strong)

def pluck(freq, dur, r, bright=0.5, sr=SR):
    n = int(sr * dur)
    period = max(2, int(sr / freq))
    buf = r.uniform(-1, 1, period) * (np.hanning(period) ** 0.3)
    out = np.zeros(n)
    for i in range(n):
        j = i % period
        out[i] = buf[j]
        buf[j] = (buf[j] + buf[(j + 1) % period]) * 0.5 * (0.996 - 0.002 * (1 - bright))
    return out


def midi(m):
    return 440.0 * 2 ** ((m - 69) / 12.0)


def busker():
    r = rng_for("busker")
    bpm = 90.0
    beat = 60.0 / bpm
    bars = [[57, 60, 64, 69], [53, 57, 60, 65], [48, 55, 60, 64], [55, 59, 62, 67]]    # Am F C G
    total = int(SR * beat * 4 * 4) + int(SR * 2.5)
    x = np.zeros(total)
    for b, chord in enumerate(bars * 1):
        for step in range(8):                                  # Achtel
            note = chord[[0, 2, 3, 2, 1, 2, 3, 2][step]]
            t0 = int((b * 4 + step * 0.5) * beat * SR)
            p = pluck(midi(note), 1.6, r, 0.6) * (0.9 if step % 2 == 0 else 0.65)
            x[t0:t0 + len(p)] += p[: total - t0]
        # Bass-Anschlag auf der Eins
        t0 = int(b * 4 * beat * SR)
        p = pluck(midi(chord[0] - 12), 2.0, r, 0.3) * 0.8
        x[t0:t0 + len(p)] += p[: total - t0]
    loop = int(SR * beat * 16)
    y = x[:loop].copy()
    tail = x[loop:]
    y[: len(tail)] += tail                                      # Ausklang in den Anfang legen: nahtlos
    y = fft_filter(y, lo=70.0, hi=5200.0, order=2)
    write_wav("busker", normalize(y, -9.0))


# ------------------------------------------------------------------------------------------------ Autoradio

def kick(n):
    t = np.arange(n) / SR
    f = 50.0 + 90.0 * np.exp(-t / 0.035)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.18)


def snare(n, r):
    t = np.arange(n) / SR
    return fft_filter(r.standard_normal(n), lo=900.0, hi=6500.0, order=2) * np.exp(-t / 0.09) * 0.7


def hat(n, r):
    t = np.arange(n) / SR
    return fft_filter(r.standard_normal(n), lo=5500.0, hi=10000.0, order=2) * np.exp(-t / 0.03) * 0.35


def radio_beat():
    r = rng_for("radio_beat")
    bpm = 82.0
    beat = 60.0 / bpm
    n = int(SR * beat * 4 * 16)                                 # 16 Takte, rund 47 s
    x = np.zeros(n)

    def add(sample, at):
        i = int(at * SR)
        e = min(n, i + len(sample))
        x[i:e] += sample[: e - i]

    k = kick(int(SR * 0.4))
    s = snare(int(SR * 0.3), r)
    h = hat(int(SR * 0.1), r)
    roots = [45, 41, 48, 43]                                    # A F C G (tiefer Grundton)
    chords = [[57, 60, 64], [53, 57, 60], [60, 64, 67], [55, 59, 62]]
    for bar in range(16):
        t0 = bar * 4 * beat
        for q in (0, 1.5, 2.5):
            add(k * (1.0 if q == 0 else 0.8), t0 + q * beat)
        for q in (1, 3):
            add(s, t0 + q * beat)
        for e in range(8):
            add(h * (1.0 if e % 2 == 0 else 0.6), t0 + e * 0.5 * beat)
        # Bass: Grundton, weich
        m = roots[bar % 4]
        for q, ln in ((0, 1.4), (2, 0.9), (3, 0.9)):
            nn = int(SR * beat * ln)
            tt = np.arange(nn) / SR
            note = np.sin(2 * np.pi * midi(m) * tt) + 0.3 * np.sin(4 * np.pi * midi(m) * tt)
            add(note * np.exp(-tt / (beat * ln * 0.8)) * 0.6, t0 + q * beat)
        # Pad: weiche Akkordfläche
        nn = int(SR * beat * 4)
        tt = np.arange(nn) / SR
        pad = np.zeros(nn)
        for cm in chords[bar % 4]:
            pad += np.sin(2 * np.pi * midi(cm) * tt) + 0.4 * np.sin(2 * np.pi * midi(cm) * 2.003 * tt)
        env = np.clip(tt / 0.4, 0, 1) * np.clip((beat * 4 - tt) / 0.4, 0, 1)
        add(pad * env * 0.07, t0)
    x = fft_filter(x, lo=45.0, hi=4800.0, order=2)
    write_wav("radio_beat", normalize(x, -9.0))


def vowel_filter(sig, f1, f2, sr=SR):
    spec = np.fft.rfft(sig)
    f = np.fft.rfftfreq(len(sig), 1.0 / sr)
    g = 1.0 / (1.0 + ((f - f1) / (0.35 * f1)) ** 2) + 0.7 / (1.0 + ((f - f2) / (0.25 * f2)) ** 2)
    return np.fft.irfft(spec * g, len(sig))


def radio_talk():
    """Gemurmel einer Sprecherin: stimmhafte Impulse, Formanten wechseln im Silbentakt, Pausen zwischen den Sätzen. Keine Wörter."""
    r = rng_for("radio_talk")
    n = SR * 48
    x = np.zeros(n)
    t = 0.0
    vowels = [(730, 1090), (270, 2290), (300, 870), (530, 1840), (660, 1720), (440, 1020)]
    while t < 45.0:
        # ein Satz: 2 bis 4 s, danach Pause
        ln = r.uniform(2.0, 4.0)
        f0 = r.uniform(165.0, 215.0)                            # Sprechstimme (Frau)
        pos = t
        while pos < t + ln:
            syl = r.uniform(0.11, 0.24)
            i = int(pos * SR)
            m = int(syl * SR)
            if i + m >= n:
                break
            tt = np.arange(m) / SR
            fr = f0 * (1.0 + 0.12 * np.sin(2 * np.pi * 0.7 * (pos + tt)) - 0.1 * (pos - t) / ln)
            ph = np.cumsum(fr) / SR
            glottal = np.where((ph % 1.0) < 0.12, 1.0, 0.0) - 0.12
            f1, f2 = vowels[r.integers(0, len(vowels))]
            seg = vowel_filter(glottal.astype(float), f1, f2)
            consonant = fft_filter(r.standard_normal(m), lo=2500.0, hi=7000.0, order=2) * 0.15 * np.exp(-tt / 0.03)
            env = np.sin(np.pi * np.clip(tt / syl, 0, 1)) ** 0.7
            x[i:i + m] += (seg / (np.std(seg) + 1e-9) * 0.4 + consonant) * env
            pos += syl * r.uniform(0.9, 1.2)
            if r.random() < 0.12:
                pos += r.uniform(0.08, 0.2)                    # Atempause
        t = pos + r.uniform(0.5, 1.4)
    # Jingle am Anfang: zwei sanfte Töne
    for k, m in enumerate((72, 76, 79)):
        i = int((0.1 + k * 0.18) * SR)
        tt = np.arange(int(0.5 * SR)) / SR
        x[i:i + len(tt)] += 0.35 * np.sin(2 * np.pi * midi(m) * tt) * np.exp(-tt / 0.25)
    x = fft_filter(x, lo=140.0, hi=3800.0, order=2)
    x *= 1.0 + 0.1 * np.sin(2 * np.pi * np.arange(n) / SR * 0.5)
    write_wav("radio_talk", normalize(x, -10.0))


def radio_classic():
    r = rng_for("radio_classic")
    bpm = 66.0
    beat = 60.0 / bpm
    bars = 18
    n = int(SR * beat * 4 * bars) + SR * 4
    x = np.zeros(n)
    prog = [[48, 55, 60, 63, 67], [44, 51, 56, 60, 63], [41, 48, 53, 56, 60], [43, 50, 55, 59, 62]]   # c f g Läufe
    scale = [60, 62, 63, 65, 67, 68, 70, 72, 74, 75, 77, 79]
    pos = 0
    for bar in range(bars):
        chord = prog[bar % 4]
        for step in range(16):                                  # Sechzehntel: Arpeggio, langsam
            note = chord[[0, 2, 4, 3, 1, 3, 4, 2][step % 8]] + (12 if step % 8 in (2, 4) else 0)
            t0 = int((bar * 4 + step * 0.25) * beat * SR)
            tt = np.arange(int(SR * 1.8)) / SR
            fr = midi(note)
            tone = (np.sin(2 * np.pi * fr * tt) + 0.5 * np.sin(4 * np.pi * fr * tt) * np.exp(-tt / 0.4)
                    + 0.2 * np.sin(6 * np.pi * fr * tt) * np.exp(-tt / 0.2))
            env = np.clip(tt / 0.006, 0, 1) * np.exp(-tt / 0.7)
            x[t0:t0 + len(tt)] += tone * env * (0.5 if step % 4 else 0.7)
        # eine langsame Melodie darüber, jeden zweiten Takt
        if bar % 2 == 0:
            for q, d in ((0, 1.5), (1.5, 0.5), (2, 2.0)):
                m = scale[(bar * 3 + int(q * 2)) % 9 + 2]
                t0 = int((bar * 4 + q) * beat * SR)
                tt = np.arange(int(SR * beat * d * 1.4)) / SR
                tone = np.sin(2 * np.pi * midi(m) * tt) + 0.3 * np.sin(4 * np.pi * midi(m) * tt)
                vib = 1.0 + 0.004 * np.sin(2 * np.pi * 5.2 * tt)
                tone = np.sin(2 * np.pi * midi(m) * tt * vib) + 0.3 * np.sin(4 * np.pi * midi(m) * tt * vib)
                env = np.clip(tt / 0.05, 0, 1) * np.exp(-tt / (beat * d))
                x[t0:t0 + len(tt)] += tone * env * 0.55
    loop = int(SR * beat * 4 * bars)
    y = x[:loop].copy()
    tail = x[loop:]
    y[: len(tail)] += tail[: len(y)]
    # etwas Raumklang: zwei Echos
    for d, g in ((0.11, 0.3), (0.23, 0.18)):
        y += np.roll(y, int(d * SR)) * g
    y = fft_filter(y, lo=60.0, hi=6000.0, order=2)
    write_wav("radio_classic", normalize(y, -10.0))


# ------------------------------------------------------------------------------------------------

JOBS = {
    "rain": lambda: (rain("rain_light", 90, 4200.0, -14.0), rain("rain_heavy", 260, 7000.0, -8.0)),
    "thunder": lambda: (thunder("thunder_0", 6.0, 220.0, 1), thunder("thunder_1", 4.6, 300.0, 2), thunder("thunder_2", 7.0, 170.0, 3)),
    "birds": lambda: (coo("coo_0", 360.0, 1), coo("coo_1", 330.0, 2), wings(), caw("caw_0", 520.0), caw("caw_1", 460.0)),
    "busker": busker,
    "wind": lambda: (wind(), lantern_hum()),
    "radio": lambda: (radio_beat(), radio_talk(), radio_classic()),
}

if __name__ == "__main__":
    which = sys.argv[1:] or list(JOBS)
    for k in which:
        print(k)
        JOBS[k]()
