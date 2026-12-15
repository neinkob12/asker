# Köln Tycoon 3D – Godot-Versuch

Ein kleiner Prototyp, um zu sehen, wie sich der 3D-Ableger (Ego-Sicht, Chlodwigplatz) in einer richtigen Engine anfühlt.
Er läuft **nur in Godot 4.8 (stable, Standard-Version ohne .NET)** mit dem Renderer Forward+. Das Browser-Spiel in `src/game3d/` bleibt unberührt.

## Installieren (Windows, drei Schritte)

1. Auf <https://godotengine.org/download/windows> die **Standard-Version 4.8** laden (nicht die „.NET“-Version). Alternativ über Steam.
2. Die ZIP-Datei entpacken. Es gibt keinen Installer, die `Godot_v4.8-stable_win64.exe` startet direkt.
3. Godot starten, **Importieren**, `godot/project.godot` aus diesem Ordner wählen, **Importieren & Bearbeiten**. Beim ersten Mal baut Godot einmalig seinen Zwischenspeicher (`.godot/`, etwa eine Minute). Dann **F5** (Projekt starten).

Eine Grafikkarte mit Vulkan wird gebraucht (jede aus den letzten Jahren).

## Steuerung

| Taste | Wirkung |
|---|---|
| W A S D, Maus | Gehen, Umsehen (die Maus wird eingefangen) |
| Shift | Rennen |
| Leertaste | Springen (im Auto: Handbremse) |
| Linke Maustaste | Schlagen; getroffene Passanten fallen als Ragdoll, stehen nach einigen Sekunden wieder auf oder bleiben liegen |
| E | Neben einem geparkten Auto: einsteigen. Im Auto: aussteigen |
| W / S, A / D im Auto | Gas / Bremse und Rückwärts, Lenken |
| N | Tageszeit weiter: Abend, Nacht, Tag |
| T | Uhr laufen lassen |
| H | Tastenhilfe ein/aus, F3 Bilder pro Sekunde, R zurück zum Start |
| Esc | Maus freigeben |

## Was der Prototyp zeigt

- Den Kiez um den Chlodwigplatz aus den Daten des Browser-Spiels: Häuser mit Fassaden, Fenstern und Dächern, Fahrbahn, Gehweg, Bordstein, Rasen, Gleisbett, Platz mit Brunnen und dem Severinstor.
- Geparkte Autos, Laternen, Bänke, Bäume (Modelle aus Blender als GLB), eine abgestellte Stadtbahn und ein Bus als Kulisse.
- Fahren mit `VehicleBody3D` (echte Federung), Verfolgerkamera, Räder drehen und lenken.
- Rund 36 Passanten mit Skelett und `AnimationTree`, die über ein `NavigationRegion3D` auf den Gehwegen laufen.
- Ragdoll mit `PhysicalBoneSimulator3D`, ohne Blut und ohne Waffen.
- Stimmung: Abenddämmerung zum Start, Sonne mit Schatten, Dunst, leichtes SSAO und Glow; nachts leuchten Laternen (echte Lichter) und Fenster. Formen flächig und kantig (Low Poly), Farben gedämpft.

Nicht dabei: Verkehr mit Regeln, fahrende Bahn, Läden zum Betreten, Handy, Geld, Sterben, Ton.

## Modelle neu erzeugen

Die GLB-Dateien entstehen aus den Daten des Browser-Spiels, ohne Blender. Python 3 mit `pip install numpy shapely mapbox-earcut`, dann aus der Repo-Wurzel:

```
python3 godot/tools/export_models.py     # Fahrzeuge, Straßenmöbel, Bäume nach godot/assets/
python3 godot/tools/build_world.py       # Boden, Häuser, begehbare Fläche, data/placement.json
godot --headless --path godot --import   # Godot neu importieren
godot --headless --path godot --script tools/bake_navmesh.gd   # Navmesh neu berechnen (data/navmesh.res)
```

Prüfskripte (alle `godot --headless --path godot --script tools/<name>.gd`): `check_world`, `check_vehicle`, `check_peds`.

## Eigenes Animationspaket einsetzen

Siehe `assets/characters/README.md`. Herkunft und Lizenzen aller Dateien: `assets/LIZENZ.md`.

## Ordner

`scenes/` Hauptszene, `scripts/` GDScript, `shaders/` Fassade, Dach, Boden, Lack, Figur, Flat, `assets/` Modelle, `data/` Platzierung und Navmesh, `tools/` Export- und Prüfskripte.

## Welt-Ausstattung

Die Welt entsteht aus `tools/build_world.py` (deterministisch, gleicher Lauf = gleiche Datei).

- **Bäume:** Straßenbäume 8 bis 14 m hoch (`height` pro Baum, Modell wird skaliert).
- **Kleinkram** (`tools/clutter.py`): Fahrräder, Poller, Fahrradständer, Blumenkübel, Café-Tische und Stühle, Sonnenschirme, Stromkästen an Wänden, Abfalleimer an Laternen, Wartehäuschen mindestens 3 m von den Gleisen. Prüfung mit Abständen: keine Ausstattung an Wänden oder Straßen zu nah, Gehweg frei, Durchgang mindestens 1,5 m.
- **Grün** (`tools/greenery.py`, `scripts/greenery.gd`): Grasbüschel, Büsche, Hecken, Efeu an Wänden, Baumscheiben mit Steinring, Gullys (Kanaldeckel).
- **Boden** (`shaders/ground.gdshader`): Gehweg mit versetzten Steinreihen, Gleise als Metall, Zebrastreifen, Fahrbahnmarkierungen.
- **Fassaden** (`tools/facade_extras.py`, `assets/props/facade_parts.glb`): Balkone, Fallrohre, Schornsteine. Ladenmarkisen mit Streifen, feinere Putztextur (`shaders/facade.gdshader`).
- **Fahrzeuge** (`tools/export_models.py` → `assets/props/furniture.glb`): Fahrrad (`veh_bike`) und E-Roller (`veh_escooter`) als feste Requisiten. Die Räder der Autos (`scripts/vehicle.gd`) sitzen im Ruhezustand 2,3 cm tief; das Bild ist um diesen Betrag angehoben, die Physik bleibt unverändert.

Neu erzeugen: `python3 tools/export_models.py`, dann `python3 tools/build_world.py`, dann `godot --headless --import`.
