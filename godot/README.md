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
| Linke Maustaste | Schlagen (Fäuste, abwechselnd); getroffene Passanten fallen als Ragdoll, stehen nach einigen Sekunden wieder auf oder bleiben liegen |
| Rechte Maustaste (halten) | Blocken (nimmt 75 % vom Schlag, wenn du dem Angreifer zugewandt bist) |
| E | Das Anvisierte: Kunde ansprechen, bei Hein einkaufen, geparktes Auto nehmen, einsteigen/aussteigen (nur das Nächste im Blick) |
| Esc | Pausemenü (Weiter, Tasten, Hinweise und Ton an/aus, Neues Spiel, Beenden); Menüs geben die Maus frei |
| F9 | Neues Spiel (mit Nachfrage) |
| J | Am Boden: Joint rauchen (35 % Gesundheit) |
| Enter | Am Boden: aufgeben (nach 20 s von selbst) |
| W / S, A / D im Auto | Gas / Bremse und Rückwärts, Lenken |
| N | Tageszeit weiter: Abend, Nacht, Tag |
| T | Uhr laufen lassen |
| H | Tastenhilfe ein/aus, F3 Bilder pro Sekunde, R zurück zum Start |

## Was der Prototyp zeigt

- Den Kiez um den Chlodwigplatz aus den Daten des Browser-Spiels: Häuser mit Fassaden, Fenstern und Dächern, Fahrbahn, Gehweg, Bordstein, Rasen, Gleisbett, Platz mit Brunnen und dem Severinstor.
- Geparkte Autos, Laternen, Bänke, Bäume (Modelle aus Blender als GLB), eine abgestellte Stadtbahn und ein Bus als Kulisse.
- Fahren mit `VehicleBody3D` (echte Federung), Verfolgerkamera, Räder drehen und lenken.
- Rund 36 Passanten mit Skelett und `AnimationTree`, die über ein `NavigationRegion3D` auf den Gehwegen laufen.
- Ragdoll mit `PhysicalBoneSimulator3D`, ohne Blut und ohne Waffen.
- Stimmung: Abenddämmerung zum Start, Sonne mit Schatten, Dunst, leichtes SSAO und Glow; nachts leuchten Laternen (echte Lichter) und Fenster. Formen flächig und kantig (Low Poly), Farben gedämpft.

Nicht dabei: Verkehr mit Regeln, fahrende Bahn, Läden zum Betreten, Handy.

## Das Spiel (spielbarer Kern)

Start am Chlodwigplatz am Abend mit 1.250 € Schwarzgeld, 320 € sauber, 20 g Gras und 2 Joints.

- **Einkaufen:** Hein am Büdchen (E) verkauft Gras in Packs zu 28 g für Schwarzgeld, unter dem Straßenpreis.
- **Verkaufen:** 3 bis 6 Kunden warten an festen Orten (`scripts/spots_data.gd`), mit Handy oder Umsehen. E öffnet das Handelsfenster: Kunde nennt Menge und Preis, du wählst Preis (Regler oder Billig/Fair/Teuer). Zu teuer: Ablehnung oder Gegenangebot, je nach Geduld des Kunden. Abends und nachts kommen mehr Kunden. Stammkunden merken sich Fairness (kommen öfter, zahlen mehr). Ohne Ware heißt es „Hast du nichts?“.
- **Polizei:** Zwei Streifen (dunkelblau, ohne Waffen) laufen eine Runde. Ein Verkauf oder Kampf in ihrem Sichtkegel hebt die Aufmerksamkeit (Balken unten rechts); ab 70 rufen sie und jagen dich. Gefasst: Ware am Körper weg, 25 % vom Schwarzgeld weg, Aufwachen am Büdchen. Abseits der Sicht sinkt die Aufmerksamkeit.
- **Kampf:** Passanten haben Gesundheit; manche wehren sich, manche fliehen, manche gaffen. Bei 0 sinkt die Kamera, das Bild wird grau: J (Joint) oder Enter (aufgeben): 6 Stunden später am Büdchen, volle Gesundheit, 30 % weniger Schwarzgeld (mindestens 100 €). Kein Blut, keine Waffen.
- **Speichern:** `user://savegame.json` (Autosave alle paar Minuten und beim Beenden). Der Zufall läuft mit gespeichertem Seed.
- **Tipps:** Drei kurze Hinweise in der ersten Minute, im Pausemenü abschaltbar.
- **Töne:** Dateien in `assets/audio/` (Herkunft je Datei: `assets/LIZENZ.md`). Schritte je Untergrund (Pflaster, Asphalt, Gras; gelesen aus den Bodenkacheln), sechs Varianten mit kleiner Zufallsabweichung, Sprint schneller; weiche Schläge, Luftzug beim Verfehlen, Block, Landung, Stoffrascheln. Passanten haben leise, räumliche Schritte (nur nahe an der Kamera). Busse `Effects` und `Ambience`, Begrenzer auf Master. Leise Straßenkulisse (abends ruhiger), im Pausemenü abschaltbar (Ton und Straßenkulisse). Erzeugen: `python3 godot/tools/build_audio.py`; messen: `python3 godot/tools/analyze_audio.py` (Spitze, Gleichanteil, Spektralschwerpunkt, Abklingzeit, Klingeln). **Nichts davon ist gehört worden**, nur gemessen.
- **Passanten:** Baukasten mit Kleidung, Frisuren und Gesichtern (`tools/build_people.py` → `assets/characters/people/`, `scripts/person_look.gd`, `person_model.gd`), je Passant ein fester Look aus dem Seed. Fallen und Liegen: Ragdoll mit Gelenkgrenzen (`scripts/ragdoll.gd`), Stolpern vor dem Fall, Aufstehen aus Schlüsselhaltungen (`pose_lib.gd`, `pose_blend.gd`), Prüfung der Liegehaltung (`lying_check.gd`).

Alle Stellschrauben stehen in `scripts/balance.gd` (Preise, Kundenzahl, Polizei, Kampf, Sterben, Spielzeit: eine Spielstunde = 80 s).

### Prüfen

```
godot --headless --path godot --script tools/check_falls.gd -- --n=40   # 40 Stürze: Ruhe, Tempo, Gelenke, Aufstehen
xvfb-run godot --path godot --script tools/shot_peds.gd -- --mode=fall      # Bilder der Passanten (Modi: look, fall, getup, keys …), tools/shot_people.gd zeigt die Vielfalt
godot --headless --path godot --script tools/check_game.gd     # Ablauf: Kauf, Verkauf, Polizei, Kampf, Sterben, Speichern, Menüs
xvfb-run godot --path godot --script tools/shot_hands.gd -- <ordner>   # Bilder der Hände
```

Skripte mit `--script` nutzen `_initialize()` statt `_init()` (die Autoloads `GameState`, `Sfx`, `Controls` existieren erst dann). Neue `class_name`-Skripte brauchen einmal `godot --headless --path godot --import`.
Entwickler-Optionen für Bilder: `--teleport=kiosk|customer|cop`, `--hands=guard|punch|…`, `--down`, `--pause`, `--shop`, `--trade`, `--nocustomers`, `--nopatrol`, `--new`.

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

## Welt, zweite Runde (Fahrzeuge, Haltestelle, Häuser, Licht, Leistung)

- **Fahrzeuge** (`tools/export_models.py`): Glas ist dunkel und undurchsichtig (vorher halb durchsichtig, die Autos wirkten hohl); Lackpalette wie im Browser (`CAR_PAINTS` in `build_world.py`); jedes Modell hat einen Knoten `Far` (grobe Stufe). Geparkte Autos: je Modell und 64-m-Zelle ein MultiMesh nah (bis 38 m) und ein MultiMesh fern.
- **Haltestelle und Gleise** (`tools/stops.py` → `assets/world/stops.glb`): Bahnsteige als erhöhte Flächen mit Rampen, Wartehäuschen nur auf dem Bahnsteig mit der Rückwand vom Gleis weg, Masten und Fahrdraht, Gleiskörper wie `trackbed.ts`. Straße: Rinne am Bordstein, Parkstreifenkanten, Bordsteinabsenkungen an Zebrastreifen, Rasen mit Einfassung.
- **Prüfung der Aufstellung** (`tools/check_placement.py`, läuft am Ende von `build_world.py`): meldet Autos und Dinge im Gleis, auf Bahnsteigen, in Häusern, übereinander, Laternen in Baumkronen usw. Sollwert: 0 Verstöße. Der „hellbraune Kasten“ war ein 9,9 m² großes Gebäude aus den Kartendaten (im Browser ein grüner Kiosk); es hat jetzt Kioskfarbe und Tür.
- **Häuser** (`tools/facade_geo.py`): echte Geometrie an freien Außenwänden: Fensterrahmen mit Kreuz, Sims und Sturz, Schaufenster mit Schild, Markise und Ladennamen (`Label3D`, erfundene Namen), Türen mit Stufe, Gauben, Sockel, Gesims, Traufrinne, Attika. Die Teile sind kleine Modelle (`assets/world/facade_kit.glb`), ihre Lage steht in `data/facade_instances.bin` (je Teil 6 float32) und wird als MultiMesh je Zelle mit Sichtweite 70 m (Gauben 140 m) aufgebaut. Das Raster der Fenster rechnet wie `shaders/facade.gdshader`. Ein Export in eine Spiel-Datei muss `*.bin` einschließen.
- **Licht** (`scripts/day_night.gd`): Start in der Dämmerung (orange Rest am Horizont, kühles Blau oben), Nacht dunkel aber lesbar, Tag unverändert; `N` wechselt Tag, Abend, Nacht. Laternen: Lichtkegel auf dem Boden und Heiligenschein (`shaders/lampglow.gdshader`) ohne Lichtquelle, echte Omni-Lichter nur bis 32 m.
- **Leistung:** `F3` zeigt FPS, Draw Calls, Dreiecke (Ziel unter 2000 und 3 Mio.); `godot --path godot --script tools/measure.gd` misst vier Standpunkte; Bilder mit `tools/shoot.gd` (`--shots="name:x,y,z,gierGrad,neigung"`).

## Welt, dritte Runde (Flimmern, Fenster, Haltestelle, Bänke, feste Häuser, Ladenfronten)

Rückmeldung nach dem Probespielen: Fußmatten flimmern, Fenster zeigen Punkte, ein knallorangenes Dach, schiefe Haltestellen mit
der Bahn mitten im Bahnsteig, Bänke im Weg, man läuft in die Severinstorburg, wenig Kleinkram an den Läden. Ursachen und Lösungen:

- **Flimmern** (Z-Fighting): Die Fußmatte (Stufe) lag mit ihrer Oberkante genau auf der Gehweghöhe (0,14 m), die Bodenschichten
  (Rinne, Spur, Markierung, Gleiskörper, Rillen) nur 4 bis 13 mm übereinander, bei Tiefe 0,06 bis 900 m (umgekehrtes Z) löst das
  das Bild nicht auf. Jetzt: Schichten mit Abstand von mindestens 1,5 cm (`GUTTER_H`, `TRACK_H`, `MARK_H`, `GROOVE_H`, `RAIL_H`,
  `INLAY_H` in `build_world.py`), Stufe 5 cm über dem Gehweg, Bodenmuster blenden mit der Pixelgröße zu ihrem Mittel aus
  (`ground.gdshader`), Kit und Autos blenden an der Sichtgrenze über. **Prüfung:** `tools/check_flicker.py` liest die fertigen GLB
  und sucht Flächen, die in einer Ebene (Winkel unter 1°, Abstand unter 1 cm) überlappen, auch Teile am Boden und in der Wand;
  `Writer.write(..., separate=…)` hebt in den Daten selbst nach (`tools/coplanar.py`). Vorher 14 843 Funde, jetzt 0.
- **Fenster-Punkte:** Die Würfelung „Fenster an oder aus“ (`hash21` im Shader) kippt schon bei 1e-6 Unterschied der interpolierten
  Zufallszahl; jedes Pixel würfelte selbst. Der Wert wird jetzt in Raster von 1/1024 gerundet (in Python und im Shader).
  Dächer (`roof.gdshader`) und Giebel sind gedämpft und bleiben abends dunkel (sechs Ziegelfarben, kein ungeschattetes Orange).
  Die orange Fläche auf dem Bild war ein Giebeldreieck über der Traufe in der tiefen Sonne.
- **Haltestelle:** Die Gleise der Daten knicken alle 17 m um 1 bis 2°, die Bahn ist starr. `stops.straighten_stop` zieht die
  Gleise im Umkreis von 46 m gerade; der Bahnsteig liegt 1,62 m von der Gleismitte (Bahn 3,07 m breit, 8,5 cm Spalt), Lage und
  Richtung kommen aus dem Gleis. **Prüfung** (`check_placement.check_tram`): Umriss der Bahn entlang beider Gleise schneidet
  keinen Bahnsteig, kein Häuschen, keinen Mast, kein Haus; Spalt der stehenden Bahn 5 bis 10 cm; Kante gegen Gleis unter 1°.
- **Möbel** (`tools/zones.py`, `clutter.py`): Bänke stehen an der Wand und schauen zur Straße (statt 8 zufälliger am Bordstein).
  Türzonen (1,2 × 2,6 m vor jeder Tür und jedem Ladeneingang, Regel wie `doorZones.ts`) bleiben frei von Möbeln, Bäumen, Büschen
  und geparkten Autos; neben jedem Ding bleiben 1,5 m Gehweg frei. Beides steht als Regel in `check_placement.py`.
- **Feste Häuser** (`scripts/solids.gd`, `tools/burg.py`, `scripts/gate.gd`): Der Grundriss der Burg war nur zum Teil gebaut (62 m²
  begehbar), und die Kapsel rutschte an Ecken durch das Dreiecksnetz der Wände. Jetzt konvexe Prismen unter allen Häusern, ein
  Mauerblock für den Rest der Burg, Kollision des Tors aus Quadern mit offener Durchfahrt (innen Stein mit Gewölbe).
  **Prüfung:** `godot --headless --path godot --script tools/check_collision.gd` läuft an jedem Grundrissrand alle 2 m Strahlen und
  alle 4 m eine Kapsel in kleinen Schritten hinein (`GAPS=1` listet die Stellen). Vorher 114 und 18 Lücken, jetzt 0 und 0.
- **Ladenfronten** (`tools/shopfront.py`, `scripts/shopfront.gd`, `assets/props/shopfront.glb`): Aufsteller, Obst- und
  Getränkekisten, Zeitungsständer, Müllsäcke, Kartons, Stehtische mit Stühlen, Fußmatten, Klingelschilder, Hausnummern,
  Kellerfenster, Lüftungsgitter, Stromkästen, Plakate, Ausleger-Schilder (alles erfunden). Fest ausgewürfelt je Wand; MultiMesh
  je Art und 48-m-Zelle, sichtbar bis 55 m; abends scheint warmes Licht vom Schaufenster darauf. Bewegliche Dinge (Aufsteller,
  Kisten, Säcke, Kartons) sind je ein `StaticBody3D` in der Gruppe `movable` mit `mass`, `kind` und `instance`; die Physik kann
  sie später zu `RigidBody3D` machen. Neues Teil: Modell in `build_models`, Eintrag in `GROUND` oder `WALL`, Regel in `place`.

Prüfungen auf einen Blick: `python3 tools/build_world.py` (Aufstellung, 0 Verstöße), `python3 tools/check_flicker.py` (0 Funde),
`godot --headless --script tools/check_game.gd`, `godot --headless --path godot --script tools/check_collision.gd`.

## Aktualisieren unter Windows

Godot schreibt `project.godot` und `*.import` beim Öffnen um, danach bricht `git pull` ab. Godot schließen, dann `aktualisieren.bat` (bzw. `aktualisieren.sh`) im Ordner `godot/` ausführen; sie setzen die Änderungen in `godot/` zurück und holen den neuen Stand. `.gitattributes` erzwingt LF, damit Windows die Zeilenenden nicht verändert.
