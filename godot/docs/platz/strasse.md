# Vorzeige-Platz: Straße und Häuser

Auftrag 68, Teil D. Gilt nur im Kreis um den Platz (`PlatzLook`, 95 m und 25 m Übergang), nur auf „mittel“ und „hoch“. Aus heißt: genau das alte Bild,
hin und her ohne Neustart. Teildatei `scripts/platz/strasse.gd` (Liste `PIECES`), Stücke unter `scripts/platz/strasse/`, Shader unter `shaders/platz/`,
Bilder unter `assets/platz/strasse/`, Bauskripte unter `tools/platz/`.

## Was es gibt

| Stück | Wo | Wie |
|---|---|---|
| Ladenfronten | `fronten.gd`, `build_fronten.py` | 90 Fronten mit denselben Läden, Namen, Maßen, Türen und Fenstern wie bisher, aber mit Profilen, Fasen, Sockel, Klinker, Buchstaben mit Tiefe, Leuchtkästen, Markisen mit Falten |
| Schaufenster | `schaufenster.gdshader`, `build_auslagen.py`, `ladenszene.py` | 16 Ladenräume in Cycles gerechnet (Farbe und Tiefe); der Shader läuft durch Auslage und Raum, beim Vorbeigehen verschiebt sich alles richtig |
| Spiegelbild | `spiegel.gdshaderinc`, `build_rundum.py` | Rundbild des Platzes, Tag und Nacht, in Schaufenstern und Wohnungsfenstern |
| Boden | `boden.gdshaderinc` (in `ground.gdshaderinc`), `build_materialien.py`, `build_spuren.py` | 2K-Karten mit Höhe: Asphalt mit Rissen und Flicken, Pflaster und Platten mit Fugen; Rollspuren, Öl, Bremsspuren, Dreck an Hauswänden |
| Hauswände | `wand.gdshaderinc` (in `fassade`, `fassade_teil`) | Putz und Klinker in 2K, Haarrisse, ausgebesserte Stellen, Rußfahnen, feuchter Sockel, Ruß und Moos auf Gesimsen |
| Torburg | `stone.gdshader` | Bruchstein mit Tiefe, Regenläufe, Moos |
| Straßenmöbel | `prop.gdshader` | Regenläufe, abgeplatzter Lack mit Rost, Kratzer; alles gerechnet, keine neuen Netze |
| Kleinkram | `kleinkram.gd`, `build_kleinkram.py` | Laub unter Bäumen und an Kanten, Unkraut an Wänden, Kippen, Papier, Aufkleber an Masten, Pappplakate an Laternen. Ohne Kollision, nicht im Wegenetz |

## Regeln

- **Der echte Raum gewinnt.** Steht der begehbare Laden und ist der Spieler näher als 9 m (oder geht die Tür auf), blendet das gerechnete Bild in 0,7 s
  in den echten Raum über (`NEAR_ROOM`, `FADE_TIME`). Die Auslage dicht am Glas bleibt.
- **Die alten Fronten verschwinden im Shader** (`front_weg.gdshaderinc`): Eine Karte (`fronten_nr.png`) sagt, zu welcher Front ein Punkt gehört. Auslagen auf
  dem Gehweg, Schirme, Rollgitter, Tische und die Kollision bleiben die alten. Wer Fronten ändert, baut `build_fronten.py` neu.
- **Reihenfolge nach einem Neubau der Welt:** `build_fronten.py`, `build_spuren.py`, `build_kleinkram.py`, danach `--import`.
- Eine neue Raumart: Szene in `build_auslagen.py`, Eintrag in `ROOMS` und `ROOM_OF` (`build_fronten.py`), Reihenfolge gleich halten.
- Materialfelder heißen `P_*` in `strasse_mat.gdshaderinc` und stehen in derselben Reihenfolge in `build_materialien.py`.
- `build_auslagen.py` braucht das Python-Paket `bpy` und rund vier Minuten je Raum; `--nur=<art>` rechnet einen, `--packen` baut nur die Bilder.
