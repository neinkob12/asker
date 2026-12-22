# Grafikprobe: echte Oberflächen am Chlodwigplatz (Auftrag 57, 22.12.2026)

Bereich: Chlodwigplatz und Anfang der Severinstraße (`GrafikProbe.AREA`, weicher Übergang von 10 m). Low Poly bleibt, die Formen sind unverändert.
Schalter im Pausenmenü: **„Neue Grafik: an | aus“**; `-- --probe=0` startet im alten Bild, `-- --probe=alles` zeigt die neuen Oberflächen
auf der ganzen Karte (zum Ausprobieren, noch nicht abgenommen). Zum Ausrollen `AREA` durch `WHOLE_MAP` ersetzen.
Licht und Stimmung gelten immer für das ganze Bild, nur Oberflächen, Spiegelbilder und Lichtkegel hängen am Bereich.

| Teil | Wo |
|---|---|
| Materialien von Poly Haven (CC0) | `tools/build_materials.py` packt 15 Karten in `assets/materials/farbe.jpg` und `flaeche.jpg` (Herkunft: `LIZENZ.md` daneben) |
| Gemeinsame Rechnung | `shaders/material.gdshaderinc`: `mat_farbe`, `mat_flaeche`, `mat_kippen` (Normale), `stadt_spiegel` (Spiegelbild), `probe_maske` |
| Boden, Fassade, Dach, Torburg, Möbel, Lack, Schaufenster | Blöcke mit `probe` in den Shadern; ohne Probe läuft die alte Rechnung |
| Nasse Straße | Wasserfilm, Pfützen und Regenringe im Boden-Shader, dazu die Bildschirm-Spiegelung (SSR) |
| Schmutz | Fahnen unter Fensterbänken und Traufe, Spritzwasser, Putzrisse; am Boden Risse, Flicken, Ölflecken. Plakate und Graffiti kommen aus `finds` |
| Lichtkegel | `shaders/lichtkegel.gdshader`, dritte Lage in `WorldBuilder._add_lamp_glows` |
| Stimmung je Tageszeit | `DayNight._probe_mood` |

## Regeln

- Die Farbkarte ist ein **Faktor** um einen festen Mittelwert: Das Haus behält seine Farbe, die Karte bringt nur die Oberfläche.
- Neue Fläche: Feld in `LAYERS` (`build_materials.py`) und `M_*` (`material.gdshaderinc`) eintragen, für GLB-Teile den Materialnamen in `Mats.STOFFE`.
- Wände genau auf der Kante haben keine Ableitungen. Karten liefern dann NaN, und das Leuchten macht weiße Bälle daraus: immer über `mat_farbe` und
  `mat_flaeche` lesen, dort wird es abgefangen. Kein `pow` mit negativer Basis.
- Scheiben und Lack spiegeln eine gerechnete Häuserzeile, nicht die echte Umgebung.

## Grafikstufen

| Stufe | Spiegelung (SSR) | Rücklicht (SSIL) | Dunst im Raum | Oberflächen |
|---|---|---|---|---|
| hoch | 48 Schritte | ja | ja | alles |
| mittel (volle Auflösung) | 24 Schritte | nein | nein | ohne Normalen an Möbeln |
| mittel (85 %) | nein | nein | nein | ohne Normalen an Möbeln |
| niedrig | nein | nein | nein | **alte Oberflächen** (`probe_maske` liefert 0), nur die Farbstimmung ist neu |

SDFGI ist bewusst nicht an: SSIL und das angepasste Umgebungslicht reichen für die Probe, SDFGI wäre deutlich teurer.

## Bilder und Messwerte

`tools/shot_grafik.gd` macht die Vergleichsbilder von festen Punkten (`--stufe=`, `--probe=0`).
Auf einem Rechner ohne Grafikkarte: **keine Bildrate gemessen.**

- Materialkarten: 32 MB Grafikspeicher (11 MB Farbe, 21 MB Fläche), 15 MB im Repo. Der erste Import dauert einmalig rund eine halbe Minute.
- Rechenzeit des Hauptfadens (`perf_stress`, 180 Bilder je Lage, ms im Mittel, vorher → nachher): ruhig 11,7 → 9,1, Menge 15,0 → 15,2,
  Regen 14,5 → 13,0, Nacht 14,0 → 14,4, Fahrt 10,4 → 10,5. Das ist Streuung, kein Gewinn: Die Probe kostet nur auf der Grafikkarte.
- `perf_stress` auf mittel und niedrig (ruhig, Regen, Nacht) und `census` auf allen drei Stufen, je mit und ohne Probe: Rechenzeit in der
  Streuung (8,5 bis 12,4 ms), geschätzte Zeichenaufrufe bis auf wenige Prozent gleich (an der Haltestelle 719 zu 745, am Platz 1384 zu 1383).
- Zeit je Bild mit Software-Treiber (640x360, Severinstraße, Nachtregen), nur zum Vergleich, **keine Bildrate**: hoch 292 → 1239 ms, mittel 107 → 965 ms
  (Spiegelung im Bild), niedrig 90 → 211 ms, darum behält niedrig jetzt die alten Oberflächen (danach 141 ms, dabei liefen andere Prüfungen mit).
  Einzelläufe; hoch und mittel kosten also deutlich mehr, wie viel auf einer Grafikkarte, zeigt erst F3 auf dem Rechner des Spielers
