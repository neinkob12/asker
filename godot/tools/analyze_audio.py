#!/usr/bin/env python3
"""Misst jede Datei in assets/audio/ (WAV und OGG) und meldet, ob sie die Vorgaben einhält.

  /pfad/zu/venv/bin/python godot/tools/analyze_audio.py [--csv]

Gemessen wird (nichts davon ersetzt das Hören, es fängt nur grobe Fehler ab):
  Dauer, Spitze in dBFS (Vorgabe < -3), Gleichanteil (Mittelwert / Spitze, Vorgabe < 1 %), Schwerpunkt des Spektrums
  (Schritte < 1500 Hz, Schläge und Aufprall < 800 Hz), Abklingzeit (Hüllkurve von der Spitze bis -40 dB, Schritte und
  Schläge < 250 ms) und „Klingeln“: höchster schmaler Spektrumsberg über seiner Umgebung (Vorgabe < 12 dB).
"""
import glob
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")


def load(path):
    if path.endswith(".ogg"):
        tmp = tempfile.mktemp(suffix=".wav")
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", path, "-ac", "1", "-ar", "44100", tmp], check=True)
        path = tmp
    with wave.open(path, "rb") as w:
        sr = w.getframerate()
        ch = w.getnchannels()
        raw = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(np.float64) / 32768.0
    if ch > 1:
        raw = raw.reshape(-1, ch).mean(axis=1)
    return raw, sr


def metrics(x, sr):
    peak = np.max(np.abs(x))
    peak_db = 20 * np.log10(peak + 1e-12)
    dc = abs(np.mean(x)) / (peak + 1e-12)
    spec = np.abs(np.fft.rfft(x * np.hanning(len(x)))) ** 2
    freqs = np.fft.rfftfreq(len(x), 1 / sr)
    centroid = float(np.sum(freqs * spec) / (np.sum(spec) + 1e-12))
    # Abklingzeit
    hop = max(int(0.0025 * sr), 1)
    rms = np.array([np.sqrt(np.mean(x[i : i + hop] ** 2)) for i in range(0, len(x) - hop, hop)])
    ip = int(np.argmax(rms))
    below = np.where(rms[ip:] < rms[ip] * 10 ** (-40 / 20))[0]
    decay = (below[0] if len(below) else len(rms) - ip) * hop / sr
    # Klingeln: 1/6-Oktav-Baender (nur mit mindestens 4 FFT-Zeilen, sonst Rauschen der Messung), Berg gegenueber dem
    # Mittel der Umgebung (+-1 Oktave ohne die direkten Nachbarn). Bei kurzen Dateien ist das Raster grob.
    steps = 6
    edges = 80.0 * 2 ** (np.arange(0, steps * np.log2(min(8000.0, sr / 2.2) / 80.0)) / steps)
    bands = []
    for a, b in zip(edges[:-1], edges[1:]):
        m = (freqs >= a) & (freqs < b)
        bands.append(10 * np.log10(np.mean(spec[m]) + 1e-20) if m.sum() >= 4 else None)
    ring = 0.0
    for i, v in enumerate(bands):
        if v is None:
            continue
        around = [bands[j] for j in range(max(0, i - steps), min(len(bands), i + steps + 1)) if abs(j - i) > 1 and bands[j] is not None]
        if len(around) >= 3:
            ring = max(ring, v - float(np.mean(around)))
    return dict(dur=len(x) / sr, peak=peak_db, dc=dc * 100, centroid=centroid, decay=decay * 1000, ring=ring)


def limits(name):
    n = os.path.basename(name)
    if n.startswith(("step_", "footstep")):
        return dict(centroid=1500, decay=250)
    if n.startswith(("punch_", "hit_", "land_", "block_", "dropLeather")):
        return dict(centroid=800, decay=250)
    return dict()


def main():
    files = sorted(glob.glob(os.path.join(DIR, "*.wav")) + glob.glob(os.path.join(DIR, "*.ogg")))
    bad = 0
    print("%-22s %6s %7s %6s %8s %8s %6s  %s" % ("Datei", "Dauer", "Spitze", "DC%", "Schwerp.", "Abkling.", "Ring", "Urteil"))
    for f in files:
        x, sr = load(f)
        m = metrics(x, sr)
        lim = limits(f)
        why = []
        if m["peak"] >= -3.0:
            why.append("Spitze")
        if m["dc"] >= 1.0:
            why.append("Gleichanteil")
        if "centroid" in lim and m["centroid"] >= lim["centroid"]:
            why.append("zu hell")
        if "decay" in lim and m["decay"] >= lim["decay"]:
            why.append("klingt zu lang aus")
        tonal = os.path.basename(f).startswith(("alert", "deny", "click", "handleCoins"))  # absichtlich tonal bzw. Metall
        if m["ring"] >= 12.0 and not tonal:
            why.append("Klingeln")
        if why:
            bad += 1
        print("%-22s %5.2fs %6.1fdB %5.2f %7.0fHz %6.0fms %5.1fdB  %s" % (os.path.basename(f), m["dur"], m["peak"], m["dc"], m["centroid"], m["decay"], m["ring"], "OK" if not why else "; ".join(why)))
    print("--- %d Dateien, %d mit Befund" % (len(files), bad))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
