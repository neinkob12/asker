# Herkunft und Lizenzen der Dateien in assets/

| Ordner | Inhalt | Herkunft / Lizenz |
|---|---|---|
| `characters/quaternius/` | Figur „Mannequin“ mit Animationen (Idle, Walk, Jog, Sprint, Punch, Hit, Death …) | Quaternius, „Universal Animation Library“ (Standard), **CC0 1.0** (Public Domain). Bezogen aus dem GitHub-Repo `J-Ponzo/gltf-universal-animation-library` (glTF-Fassung für Godot). Lizenztext: `characters/quaternius/LICENSE-CC0.txt`. Eine Namensnennung ist bei CC0 nicht nötig. |
| `vehicles/`, `props/` | Autos, Transporter, Bus, Stadtbahn-Wagen, Straßenmöbel, Bäume | Eigene Modelle des Browser-Spiels (`src/game3d/world/data/*.json`, in Blender gebaut), hier nur nach GLB umgewandelt. Keine echten Marken oder Logos. |
| `world/` | Boden, Häuser, begehbare Fläche | Erzeugt aus den Kiez-Daten des Browser-Spiels. Grundlage sind Gebäude- und Straßendaten von Overture Maps bzw. OpenStreetMap (**ODbL**, © OpenStreetMap-Mitwirkende). Läden und Namen sind erfunden. |

Die Shader in `../shaders/` und alle Skripte sind eigener Code des Projekts.
