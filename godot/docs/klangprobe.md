# Klangprobe

Eine Seite im Pausenmenü („Klangprobe“), auf der man alle Töne des Spiels anhören kann, und ein Messwerkzeug, das sie vorher prüft.
Sie ist ein eigenes System (`godot/scripts/soundtest/`) und braucht keinen anderen Teil des Spiels.

## Die Seite

- Pause öffnen, Seite „Klangprobe“ wählen. Direkt dorthin: `-- --systems=soundtest --soundtest`.
- Die Töne stehen in Gruppen: Grundtöne, Bahn, Waffen und Überfälle, Verkehr. Töne mit Endziffer (`hit_0`, `hit_1` …) sind eine Familie und stehen in einer Zeile.
- „Abspielen“ spielt die nächste Variante der Familie, so wie das Spiel sie wählt. Schleifen (Dauertöne) laufen vier Sekunden.
- „Alle der Reihe nach“ spielt alles mit kurzer Pause, „Stopp“ bricht ab, „Liste kopieren“ legt die Zahlen in die Zwischenablage.
- Zahlen je Zeile: Länge in Sekunden, Spitze und Mittel in dBFS (aus der Quelldatei gelesen, weil Godot beim Import komprimiert), „Schleife“ bei Dauertönen. OGG zeigt nur die Länge.

## Das Messwerkzeug

`python3 godot/tools/audit_audio.py` (`--md` für eine Tabelle, `--only <teil>` zum Eingrenzen) misst jede WAV: Länge, Spitze, Mittel,
Gleichanteil, erstes und letztes Sample. Mängel: übersteuert, fast stumm, Gleichanteil, Knack am Anfang oder Ende,
bei Schleifen eine Naht, die lauter springt als der übrige Ton.

Stand: 87 Dateien (23 neue Waffenklänge aus Auftrag 55: Revolver, Schrotflinte, Maschinenpistole, Pumpe, Hahn, Hülse, Nachladen, Schläger, Messer, Körper), kein Mangel. Die erste Messung fand einen: `alert.wav` endete bei −36,8 dBFS statt leise null (Knackgefahr); der
Ton blendet jetzt in den letzten 12 ms aus (`alert()` in `build_audio.py`). Gehört hat die Töne bei der Entstehung niemand, die Zahlen
sagen nur, dass nichts kaputt ist, nicht, dass es gut klingt. Seit Auftrag 65 sind Schüsse und Einschläge neu, dazu kamen Hall und Hülsen
(`waffen.md`, „Schussgefühl“); die Waffenklänge unten sind neu gemessen (71 Dateien, kein Mangel).

## Alle Werte

| Datei | Länge s | Spitze dBFS | Mittel dBFS | Gleichanteil % | Anfang dBFS | Ende dBFS | Mängel |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| alert.wav | 0.68 | -9.0 | -18.7 | 0.00 | -180.0 | -180.0 | – |
| ambience_day.wav (Schleife) | 24.00 | -16.0 | -30.8 | -0.00 | -53.9 | -48.7 | – |
| ambience_night.wav (Schleife) | 24.00 | -19.0 | -32.2 | -0.00 | -29.0 | -29.1 | – |
| block_0.wav | 0.20 | -6.0 | -17.8 | 0.00 | -65.2 | -65.2 | – |
| block_1.wav | 0.20 | -6.0 | -18.1 | -0.00 | -56.5 | -56.5 | – |
| block_2.wav | 0.20 | -6.0 | -18.8 | 0.00 | -60.5 | -60.5 | – |
| click.wav | 0.05 | -10.0 | -24.8 | -0.00 | -53.7 | -53.8 | – |
| deny.wav | 0.27 | -9.0 | -18.3 | -0.00 | -80.8 | -70.3 | – |
| hit_0.wav | 0.34 | -6.0 | -18.0 | 0.00 | -48.7 | -48.7 | – |
| hit_1.wav | 0.34 | -6.0 | -18.2 | 0.00 | -51.9 | -51.9 | – |
| hit_2.wav | 0.34 | -6.0 | -18.4 | 0.00 | -60.5 | -60.5 | – |
| hit_3.wav | 0.34 | -6.0 | -19.7 | 0.00 | -51.2 | -51.2 | – |
| hit_4.wav | 0.34 | -6.0 | -18.6 | 0.00 | -54.7 | -54.7 | – |
| land_0.wav | 0.34 | -6.0 | -18.8 | 0.00 | -59.9 | -59.9 | – |
| land_1.wav | 0.34 | -6.0 | -17.9 | 0.00 | -54.7 | -54.7 | – |
| land_2.wav | 0.34 | -6.0 | -18.4 | 0.00 | -56.7 | -56.7 | – |
| punch_0.wav | 0.26 | -6.0 | -18.4 | 0.00 | -59.7 | -59.7 | – |
| punch_1.wav | 0.26 | -6.0 | -17.2 | 0.00 | -55.2 | -55.2 | – |
| punch_2.wav | 0.26 | -6.0 | -19.0 | 0.00 | -55.3 | -55.3 | – |
| punch_3.wav | 0.26 | -6.0 | -17.6 | 0.00 | -51.3 | -51.3 | – |
| punch_4.wav | 0.26 | -6.0 | -18.8 | 0.00 | -52.1 | -52.1 | – |
| punch_5.wav | 0.26 | -6.0 | -18.2 | 0.00 | -53.3 | -53.3 | – |
| step_asphalt_0.wav | 0.20 | -6.0 | -19.3 | 0.00 | -63.9 | -63.9 | – |
| step_asphalt_1.wav | 0.20 | -6.0 | -18.7 | 0.00 | -66.2 | -66.2 | – |
| step_asphalt_2.wav | 0.20 | -6.0 | -20.6 | 0.00 | -66.2 | -66.2 | – |
| step_asphalt_3.wav | 0.20 | -6.0 | -18.5 | -0.00 | -58.9 | -58.9 | – |
| step_asphalt_4.wav | 0.20 | -6.0 | -19.2 | 0.00 | -55.7 | -55.7 | – |
| step_asphalt_5.wav | 0.20 | -6.0 | -18.9 | 0.00 | -56.9 | -56.9 | – |
| step_grass_0.wav | 0.24 | -6.0 | -21.8 | 0.00 | -62.7 | -62.7 | – |
| step_grass_1.wav | 0.24 | -6.0 | -20.5 | 0.00 | -65.7 | -65.7 | – |
| step_grass_2.wav | 0.24 | -6.0 | -21.8 | 0.00 | -62.4 | -62.4 | – |
| step_grass_3.wav | 0.24 | -6.0 | -20.7 | 0.00 | -52.1 | -52.1 | – |
| step_grass_4.wav | 0.24 | -6.0 | -21.6 | 0.00 | -59.4 | -59.4 | – |
| step_grass_5.wav | 0.24 | -6.0 | -19.8 | 0.00 | -57.6 | -57.6 | – |
| step_pavement_0.wav | 0.19 | -6.0 | -19.9 | 0.00 | -56.7 | -56.7 | – |
| step_pavement_1.wav | 0.19 | -6.0 | -18.7 | -0.00 | -57.2 | -57.2 | – |
| step_pavement_2.wav | 0.19 | -6.0 | -20.5 | -0.00 | -60.5 | -60.5 | – |
| step_pavement_3.wav | 0.19 | -6.0 | -20.2 | 0.00 | -64.3 | -64.3 | – |
| step_pavement_4.wav | 0.19 | -6.0 | -20.9 | 0.00 | -62.4 | -62.4 | – |
| step_pavement_5.wav | 0.19 | -6.0 | -19.6 | 0.00 | -71.2 | -71.2 | – |
| whoosh_0.wav | 0.18 | -6.0 | -21.5 | 0.00 | -46.3 | -46.3 | – |
| whoosh_1.wav | 0.18 | -6.0 | -20.8 | 0.00 | -61.4 | -61.4 | – |
| whoosh_2.wav | 0.24 | -6.0 | -21.5 | -0.00 | -47.0 | -47.0 | – |
| whoosh_3.wav | 0.21 | -6.0 | -20.9 | 0.00 | -47.4 | -47.4 | – |
| crime/alarm.wav (Schleife) | 3.20 | -9.0 | -16.6 | -0.00 | -90.3 | -90.3 | – |
| crime/casing_0.wav | 0.42 | -9.0 | -30.4 | -0.00 | -180.0 | -180.0 | – |
| crime/casing_1.wav | 0.42 | -9.0 | -29.8 | 0.00 | -180.0 | -180.0 | – |
| crime/casing_2.wav | 0.42 | -9.0 | -30.4 | 0.00 | -180.0 | -180.0 | – |
| crime/casing_3.wav | 0.42 | -9.0 | -30.4 | -0.00 | -180.0 | -180.0 | – |
| crime/casing_shot_0.wav | 0.34 | -9.0 | -31.3 | -0.00 | -90.3 | -90.3 | – |
| crime/casing_shot_1.wav | 0.34 | -9.0 | -32.6 | 0.00 | -180.0 | -180.0 | – |
| crime/dry.wav | 0.09 | -8.0 | -27.4 | 0.00 | -74.7 | -74.7 | – |
| crime/hammer.wav | 0.16 | -8.0 | -27.3 | 0.00 | -76.3 | -76.3 | – |
| crime/impact_asphalt_0.wav | 0.32 | -5.0 | -29.9 | -0.00 | -76.3 | -76.3 | – |
| crime/impact_asphalt_1.wav | 0.32 | -5.0 | -30.0 | -0.00 | -90.3 | -90.3 | – |
| crime/impact_earth_0.wav | 0.32 | -5.0 | -23.0 | -0.00 | -47.5 | -47.5 | – |
| crime/impact_earth_1.wav | 0.32 | -5.0 | -21.6 | 0.00 | -55.5 | -55.5 | – |
| crime/impact_glass_0.wav | 0.75 | -5.0 | -30.1 | -0.00 | -180.0 | -180.0 | – |
| crime/impact_glass_1.wav | 0.75 | -5.0 | -29.6 | 0.00 | -180.0 | -180.0 | – |
| crime/impact_glass_2.wav | 0.75 | -5.0 | -29.2 | 0.00 | -180.0 | -180.0 | – |
| crime/impact_metal_0.wav | 0.50 | -5.0 | -27.3 | 0.00 | -80.8 | -80.8 | – |
| crime/impact_metal_1.wav | 0.50 | -5.0 | -26.1 | 0.00 | -76.3 | -76.3 | – |
| crime/impact_metal_2.wav | 0.50 | -5.0 | -24.5 | 0.00 | -73.4 | -73.4 | – |
| crime/impact_wood_0.wav | 0.32 | -5.0 | -27.1 | -0.00 | -78.3 | -78.3 | – |
| crime/impact_wood_1.wav | 0.32 | -5.0 | -26.6 | 0.00 | -180.0 | -180.0 | – |
| crime/impact_world_0.wav | 0.32 | -5.0 | -26.6 | 0.00 | -73.4 | -73.4 | – |
| crime/impact_world_1.wav | 0.32 | -5.0 | -25.0 | 0.00 | -64.7 | -64.7 | – |
| crime/impact_world_2.wav | 0.32 | -5.0 | -26.9 | 0.00 | -65.2 | -65.2 | – |
| crime/pistol_0.wav | 0.42 | -1.6 | -22.1 | -0.01 | -180.0 | -180.0 | – |
| crime/pistol_1.wav | 0.42 | -2.2 | -22.3 | 0.01 | -180.0 | -180.0 | – |
| crime/pistol_2.wav | 0.42 | -1.6 | -22.1 | 0.00 | -180.0 | -180.0 | – |
| crime/pistol_3.wav | 0.42 | -1.6 | -22.7 | -0.01 | -180.0 | -180.0 | – |
| crime/pistol_4.wav | 0.42 | -1.6 | -20.3 | 0.01 | -180.0 | -180.0 | – |
| crime/pump.wav | 0.50 | -6.0 | -28.0 | 0.00 | -80.8 | -80.8 | – |
| crime/reload.wav | 1.25 | -7.0 | -31.3 | 0.00 | -180.0 | -180.0 | – |
| crime/reload_neu.wav | 1.45 | -7.0 | -32.4 | -0.00 | -180.0 | -180.0 | – |
| crime/reload_revolver.wav | 1.60 | -7.0 | -31.9 | -0.00 | -180.0 | -180.0 | – |
| crime/reload_revolver_neu.wav | 2.70 | -7.0 | -35.4 | 0.00 | -180.0 | -180.0 | – |
| crime/reload_smg.wav | 1.70 | -7.0 | -30.8 | 0.00 | -180.0 | -180.0 | – |
| crime/reload_smg_neu.wav | 1.75 | -7.0 | -31.6 | -0.00 | -180.0 | -180.0 | – |
| crime/revolver_0.wav | 0.60 | -1.2 | -19.8 | -0.01 | -180.0 | -180.0 | – |
| crime/revolver_1.wav | 0.60 | -1.2 | -19.1 | -0.01 | -180.0 | -180.0 | – |
| crime/revolver_2.wav | 0.60 | -1.2 | -19.2 | -0.01 | -180.0 | -180.0 | – |
| crime/revolver_3.wav | 0.60 | -1.2 | -20.5 | -0.00 | -180.0 | -180.0 | – |
| crime/revolver_4.wav | 0.60 | -1.2 | -20.3 | 0.00 | -180.0 | -180.0 | – |
| crime/shell.wav | 0.22 | -8.0 | -30.1 | 0.00 | -90.3 | -90.3 | – |
| crime/shell_neu.wav | 0.62 | -8.0 | -31.9 | 0.00 | -90.3 | -90.3 | – |
| crime/shotgun_0.wav | 0.75 | -1.0 | -18.6 | -0.00 | -180.0 | -180.0 | – |
| crime/shotgun_1.wav | 0.75 | -1.0 | -18.1 | -0.00 | -180.0 | -180.0 | – |
| crime/shotgun_2.wav | 0.75 | -1.0 | -18.3 | 0.00 | -180.0 | -180.0 | – |
| crime/shotgun_3.wav | 0.75 | -1.0 | -18.8 | 0.00 | -180.0 | -180.0 | – |
| crime/shotgun_4.wav | 0.75 | -1.0 | -18.8 | 0.01 | -180.0 | -180.0 | – |
| crime/smg_0.wav | 0.26 | -2.2 | -20.0 | 0.02 | -180.0 | -180.0 | – |
| crime/smg_1.wav | 0.26 | -2.2 | -21.6 | -0.00 | -180.0 | -180.0 | – |
| crime/smg_2.wav | 0.26 | -2.2 | -21.9 | -0.01 | -180.0 | -180.0 | – |
| crime/smg_3.wav | 0.26 | -2.2 | -23.4 | -0.01 | -180.0 | -180.0 | – |
| crime/smg_4.wav | 0.26 | -2.2 | -22.0 | 0.01 | -180.0 | -180.0 | – |
| crime/smg_5.wav | 0.26 | -2.2 | -22.1 | 0.03 | -180.0 | -180.0 | – |
| crime/stab_0.wav | 0.28 | -6.0 | -24.9 | -0.00 | -78.3 | -78.3 | – |
| crime/stab_1.wav | 0.28 | -6.0 | -24.3 | 0.00 | -58.9 | -58.9 | – |
| crime/swing_bat_0.wav | 0.42 | -8.0 | -23.2 | -0.00 | -52.1 | -52.1 | – |
| crime/swing_bat_1.wav | 0.42 | -8.0 | -25.7 | -0.00 | -59.9 | -59.9 | – |
| crime/swing_knife_0.wav | 0.20 | -10.0 | -26.6 | 0.00 | -180.0 | -180.0 | – |
| crime/swing_knife_1.wav | 0.20 | -10.0 | -27.8 | 0.00 | -180.0 | -180.0 | – |
| crime/tail_alley_0.wav | 1.10 | -4.0 | -22.9 | -0.00 | -52.6 | -52.6 | – |
| crime/tail_alley_1.wav | 1.10 | -4.0 | -22.9 | -0.00 | -67.4 | -67.4 | – |
| crime/tail_room_0.wav | 0.55 | -4.0 | -23.0 | -0.00 | -52.8 | -52.8 | – |
| crime/tail_room_1.wav | 0.55 | -4.0 | -22.7 | 0.00 | -43.1 | -43.1 | – |
| crime/tail_station_0.wav | 2.40 | -4.0 | -23.5 | 0.00 | -62.0 | -62.0 | – |
| crime/tail_station_1.wav | 2.40 | -4.0 | -23.8 | -0.00 | -74.7 | -74.7 | – |
| crime/tail_street_0.wav | 1.50 | -4.0 | -22.9 | -0.00 | -180.0 | -180.0 | – |
| crime/tail_street_1.wav | 1.50 | -4.0 | -22.1 | 0.00 | -61.4 | -61.4 | – |
| crime/thud_body_0.wav | 0.34 | -5.0 | -20.1 | 0.00 | -54.9 | -54.9 | – |
| crime/thud_body_1.wav | 0.34 | -5.0 | -19.0 | 0.00 | -52.1 | -52.1 | – |
| crime/thud_body_2.wav | 0.34 | -5.0 | -18.5 | 0.00 | -60.8 | -60.8 | – |
| traffic/engine.wav (Schleife) | 1.00 | -10.0 | -18.5 | 0.00 | -12.9 | -12.9 | – |
| traffic/horn_0.wav | 0.55 | -8.0 | -11.1 | 0.00 | -180.0 | -180.0 | – |
| traffic/horn_1.wav | 0.40 | -8.0 | -11.4 | 0.00 | -180.0 | -180.0 | – |
| traffic/horn_bus.wav | 0.70 | -8.0 | -10.9 | 0.00 | -180.0 | -180.0 | – |
| tram/beep.wav | 1.20 | -10.0 | -16.8 | 0.00 | -180.0 | -180.0 | – |
| tram/bell.wav | 1.50 | -8.0 | -20.9 | -0.00 | -180.0 | -180.0 | – |
| tram/brake.wav | 2.40 | -9.0 | -22.5 | -0.00 | -90.3 | -90.3 | – |
| tram/door.wav | 1.10 | -7.0 | -22.5 | -0.00 | -180.0 | -180.0 | – |
| tram/roll.wav (Schleife) | 3.00 | -9.0 | -24.2 | 0.00 | -24.0 | -29.0 | – |

87 Dateien gemessen, 0 mit Mängeln
