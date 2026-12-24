#!/usr/bin/env python3
"""Misst alle WAV-Dateien unter godot/assets/audio/ und meldet Mängel (Auftrag 54, Klangprobe).

  python3 godot/tools/audit_audio.py            # Tabelle und Mängel
  python3 godot/tools/audit_audio.py --md       # Tabelle als Markdown (für docs/klangprobe.md)
  python3 godot/tools/audit_audio.py --only tram/ crime/   # nur Dateien, deren Pfad so beginnt

Je Datei: Länge, Kanäle, Abtastrate, Spitze (dBFS), Mittelwert (RMS, dBFS), Gleichanteil (in % des Vollausschlags), erstes und
letztes Sample (dBFS). Mängel:
  - Spitze über -0,3 dBFS (Übersteuern beim Mischen und Begrenzen)
  - Gleichanteil über 1 % (Knacken beim Start und Ende, wandernde Nulllinie)
  - erstes oder letztes Sample lauter als -40 dBFS bei Tönen, die keine Schleife sind (Knacken, weil der Ton hart anfängt oder aufhört)
Schleifen (roll, ambience_*, engine, alarm) sind vom dritten Punkt ausgenommen; für sie wird stattdessen der Sprung zwischen letztem und
erstem Sample gemeldet (über -40 dBFS und mehr als doppelt so groß wie der übliche Schritt von Sample zu Sample = hörbarer Knacks an der Naht). OGG-Dateien werden nicht gemessen. Endet mit Exit-Code 0, auch
wenn es Mängel gibt (der Bericht ist der Zweck).
"""
import os
import sys
import wave

import numpy as np

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
LOOPS = {"roll", "rim_loop", "ambience_day", "ambience_night", "engine", "alarm"}
PEAK_MAX = -0.3
DC_MAX = 0.01
EDGE_MAX = -40.0


def db(x: float) -> float:
    return 20.0 * np.log10(max(abs(x), 1e-9))


def read(path):
    with wave.open(path, "rb") as w:
        ch, width, sr, n = w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getnframes()
        raw = w.readframes(n)
    if width == 2:
        x = np.frombuffer(raw, dtype="<i2").astype(np.float64) / 32768.0
    elif width == 1:
        x = (np.frombuffer(raw, dtype=np.uint8).astype(np.float64) - 128.0) / 128.0
    elif width == 3:
        b = np.frombuffer(raw, dtype=np.uint8).reshape(-1, 3)
        v = b[:, 0].astype(np.int32) | (b[:, 1].astype(np.int32) << 8) | (b[:, 2].astype(np.int32) << 16)
        v = np.where(v >= 1 << 23, v - (1 << 24), v)
        x = v.astype(np.float64) / (1 << 23)
    else:
        raise ValueError("Format %d Bit nicht unterstützt" % (width * 8))
    return x.reshape(-1, ch), sr


def measure(path):
    x, sr = read(path)
    mono = x.mean(axis=1) if x.shape[1] > 1 else x[:, 0]
    rel = os.path.relpath(path, ROOT).replace(os.sep, "/")
    base = os.path.basename(path)[:-4]
    loop = base in LOOPS
    peak = float(np.max(np.abs(x)))
    rms = float(np.sqrt(np.mean(x ** 2)))
    dc = float(np.mean(mono))
    first = float(np.max(np.abs(x[0])))
    last = float(np.max(np.abs(x[-1])))
    jump = float(np.max(np.abs(x[-1] - x[0])))
    # üblicher Sprung von einem Sample zum nächsten (99. Perzentil): die Naht fällt nur auf, wenn sie deutlich größer ist
    step99 = float(np.percentile(np.abs(np.diff(x, axis=0)), 99)) if len(x) > 2 else 0.0
    issues = []
    if db(peak) > PEAK_MAX:
        issues.append("Spitze %.1f dBFS über %.1f" % (db(peak), PEAK_MAX))
    if abs(dc) > DC_MAX:
        issues.append("Gleichanteil %.2f %%" % (abs(dc) * 100))
    if loop:
        if db(jump) > EDGE_MAX and jump > 2.0 * step99:
            issues.append("Sprung an der Schleifennaht %.1f dBFS (üblicher Schritt %.1f dBFS)" % (db(jump), db(step99)))
    else:
        if db(first) > EDGE_MAX:
            issues.append("erstes Sample %.1f dBFS (Knackgefahr am Anfang)" % db(first))
        if db(last) > EDGE_MAX:
            issues.append("letztes Sample %.1f dBFS (Knackgefahr am Ende)" % db(last))
    return {"path": rel, "len": len(x) / sr, "ch": x.shape[1], "sr": sr, "peak": db(peak), "rms": db(rms), "dc": dc * 100,
            "first": db(first), "last": db(last), "loop": loop, "issues": issues}


def main():
    md = "--md" in sys.argv
    only = []
    if "--only" in sys.argv:
        only = sys.argv[sys.argv.index("--only") + 1:]
    files = []
    for d, _, fs in os.walk(ROOT):
        for f in fs:
            if f.endswith(".wav"):
                files.append(os.path.join(d, f))
    files.sort(key=lambda p: (os.path.dirname(p) != ROOT, p))
    res = []
    for p in files:
        rel = os.path.relpath(p, ROOT).replace(os.sep, "/")
        if only and not any(rel.startswith(o) for o in only):
            continue
        try:
            res.append(measure(p))
        except Exception as e:  # noqa: BLE001
            print("nicht gemessen: %s (%s)" % (rel, e))
    if md:
        print("| Datei | Länge s | Spitze dBFS | Mittel dBFS | Gleichanteil % | Anfang dBFS | Ende dBFS | Mängel |")
        print("| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |")
        for r in res:
            print("| %s%s | %.2f | %.1f | %.1f | %.2f | %.1f | %.1f | %s |" % (r["path"], " (Schleife)" if r["loop"] else "", r["len"], r["peak"], r["rms"], r["dc"],
                                                                             r["first"], r["last"], "; ".join(r["issues"]) or "–"))
    else:
        print("%-34s %7s %8s %8s %8s %8s %8s" % ("Datei", "Länge", "Spitze", "Mittel", "DC %", "Anfang", "Ende"))
        for r in res:
            print("%-34s %6.2fs %7.1f %8.1f %8.2f %8.1f %8.1f%s" % (r["path"] + ("*" if r["loop"] else ""), r["len"], r["peak"], r["rms"], r["dc"], r["first"], r["last"],
                                                              ("   <- " + "; ".join(r["issues"])) if r["issues"] else ""))
        print("(* = Schleife; Werte in dBFS)")
    bad = [r for r in res if r["issues"]]
    print("\n%d Dateien gemessen, %d mit Mängeln" % (len(res), len(bad)))
    for r in bad:
        print("  MANGEL %s: %s" % (r["path"], "; ".join(r["issues"])))


if __name__ == "__main__":
    main()
