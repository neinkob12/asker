# Herkunft und Lizenzen der Dateien in assets/

| Ordner | Inhalt | Herkunft / Lizenz |
|---|---|---|
| `characters/quaternius/` | Figur „Mannequin“ mit Animationen (Idle, Walk, Jog, Sprint, Punch, Hit, Death …) | Quaternius, „Universal Animation Library“ (Standard), **CC0 1.0** (Public Domain). Bezogen aus dem GitHub-Repo `J-Ponzo/gltf-universal-animation-library` (glTF-Fassung für Godot). Lizenztext: `characters/quaternius/LICENSE-CC0.txt`. Eine Namensnennung ist bei CC0 nicht nötig. |
| `vehicles/`, `props/` | Autos, Transporter, Bus, Stadtbahn-Wagen, Straßenmöbel, Bäume | Eigene Modelle des Browser-Spiels (`src/game3d/world/data/*.json`, in Blender gebaut), hier nur nach GLB umgewandelt. Keine echten Marken oder Logos. |
| `world/` | Boden, Häuser, begehbare Fläche | Erzeugt aus den Kiez-Daten des Browser-Spiels. Grundlage sind Gebäude- und Straßendaten von Overture Maps bzw. OpenStreetMap (**ODbL**, © OpenStreetMap-Mitwirkende). Läden und Namen sind erfunden. |
| `characters/people/` | Eigener Baukasten der Passanten (Kleidung, Frisuren, Köpfe: `parts.bin`, `parts.json`, `person.gdshader`) | Selbst gebaut mit `tools/build_people.py` (Blender-Python/bmesh, ohne fremde Modelle), sitzt auf dem Skelett von Quaternius (siehe oben). Eigene Arbeit des Projekts. |
| `audio/step_*`, `punch_*`, `hit_*`, `whoosh_*`, `block_*`, `land_*`, `alert`, `click`, `deny`, `ambience_*` (`.wav`) | Schritte (Pflaster, Asphalt, Gras), Schläge, Treffer, Luftzug, Block, Landung, Warnton, Klick, Straßenkulisse Tag und Nacht | Selbst erzeugt mit `tools/build_audio.py` (numpy: gefiltertes Rauschen und gedämpfte Töne, feste Zufallsfolge), keine Aufnahmen. Eigene Arbeit des Projekts. Messwerte: `tools/analyze_audio.py`. |
| `audio/cloth1-4.ogg`, `dropLeather.ogg`, `handleCoins.ogg`, `handleCoins2.ogg` | Stoffrascheln, Leder, Münzen (Kasse, Kauf) | **Kenney** (kenney.nl), „RPG Audio“ aus den Kenney-Spenden von 2014, **CC0 1.0**. Bezogen aus einem GitHub-Spiegel (`ismetcabbar9-oss/kenney-audio-assets`, dessen `LICENSE.md` ist CC0 1.0). Dateinamen wie im Paket; `cloth1.ogg` und `handleCoins.ogg` sind mit ffmpeg um 9 dB leiser neu kodiert, sonst unverändert. Namensnennung bei CC0 nicht nötig. |
| `audio/crime/` (`.wav`) | Schüsse (Pistole, Revolver, Schrot, Maschinenpistole), Nachladen, Pumpen, Hahn, Schwung, Schlag und Stich, Einschläge, Alarm | Selbst erzeugt mit `tools/build_crime_audio.py` (numpy: gefiltertes Rauschen, gedämpfte Töne, feste Zufallsfolge), keine Aufnahmen. Eigene Arbeit des Projekts. |

Die Shader in `../shaders/` und alle Skripte sind eigener Code des Projekts.
