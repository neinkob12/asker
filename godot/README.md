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
| E an Rad oder E-Roller | Auf- und Absteigen (W treten, S bremsen, A D lenken) |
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

## Weltrand und Festhängen

Zwei Ursachen, beide behoben:

- **Mitten in der Welt:** Farbstriche der Straße (Markierungen, Rinnstein, Schienen, 6 bis 22 mm über dem Asphalt) und haarfeine
  Splitter-Dreiecke lagen in der Bodenkollision. Ihre Kanten blockieren `move_and_slide` ganz: Der Spieler steht still, die
  Kontakte zeigen nur den Boden, ein Anheben um 5 cm löst es. `WorldBounds.clean_ground` (`scripts/world_bounds.gd`) ersetzt die
  Kollision jeder Bodenkachel durch eine ohne diese Dreiecke (10235 entfernt); sichtbar ändert sich nichts.
- **Am Rand:** Der Boden endet bei ±220 m, die alten unsichtbaren Wände begannen erst bei 221 m. Durch den Meter dazwischen fiel man
  bis zum Absturz bei y < -15. `WorldBounds.build_edge` setzt vier sich überlappende Wände bei ±217 m (12 m hoch) mit einem
  sichtbaren Bauzaun (`shaders/fence.gdshader`: Pfosten, Gitter, Betonfuß, rot-weißer Balken).
- **Sicherheitsnetz** (`scripts/safety_net.gd`): merkt sich sichere Punkte (auf dem Boden, in mindestens 6 von 8 Richtungen frei).
  Hängt der Spieler trotz Eingabe länger als 1,5 s fest (nicht beim bloßen Laufen gegen eine Wand) oder fällt unter den Boden,
  blendet es kurz ab und setzt ihn zum letzten sicheren Punkt (mindestens 3 m entfernt). R bleibt.
- **Prüfung** `tools/check_bounds.gd` (headless): echter Weltbau und echter Spieler, Startpunkte per Flutfüllung auf dem
  1-m-Raster ab dem Start (nur zu Fuß erreichbare Stellen), 7 s Sprinten in 8 Richtungen (jede zweite springend), danach muss er
  sich in mindestens einer Richtung 2 m bewegen können. Aufruf: `godot --headless --path . --script tools/check_bounds.gd -- --n=250 --seed=7`
  (`--raw` ohne Bereinigung, `--noedge`, `--verbose`, `--at=x,z,Grad` für einen einzelnen Lauf mit Kontakten). Ergebnis Seed 7,
  2000 Läufe: roh 45 Fallen, nur bereinigt 20 (alle am Rand), mit Zaun **0**.

## Arme beim Schlagen

Ursache: Der Ärmel war ein offener Zylinder, der beim Schlag nach vorn mitten im Bild endete. Jetzt hat jeder Arm eine Ellenbogenkugel
und einen langen Oberarm (0,95 m, in Kamerarichtung nach unten, zur Kamera hin und leicht nach außen ausgerichtet), dessen Wurzel nie
im Bild liegt, auch nicht bei Blick nach oben oder unten, Sprint, Block, 16:9 und 21:9. Der Shader `shaders/hand.gdshader` hellt
Hände und Ärmel am Abend auf (Eigenleuchten plus Randlicht), sodass sie nicht schwarz sind. `Hands.visible_cuts()` prüft rechnerisch,
ob ein Endstück oder der Nahbereich im Bild liegt (in `check_game.gd`, 54 Haltungen und Schlagphasen in zwei Seitenverhältnissen).
Bilder: `tools/shot_arms.gd` (`--states=rest,punchr,punchl,block,sprint`; je Zustand Blick geradeaus, 45° unten, 45° oben).

## Fahrrad und E-Roller

Mit E aufsteigen (Hinweis „E  Aufsteigen“, erneut E zum Absteigen), Verfolgerkamera hinter dem Fahrer (Maus kreist um ihn).
Das Rad tritt man mit W (bis etwa 25 km/h, rollt aus, lehnt sich in Kurven, S bremst), der Roller hat einen Motor (bis etwa
20 km/h, leises Summen). Eigenes Fahrmodell in `scripts/two_wheeler.gd` (Fahrradmodell mit Radstand und Lenkeinschlag), Bordsteine bis
20 cm werden überfahren. Wände, Autos und Leute sind Hindernisse; ein harter Aufprall wirft den Fahrer kurz ab, ohne Schaden. Der Fahrer
sitzt in einer festen Haltung (`scripts/ride_pose.gd`, IK: Hände am Lenker, Füße auf Pedalen oder Trittbrett); Räder, Lenker und Pedale
bewegen sich. Abgestellte Fahrzeuge bleiben stehen (`scripts/riding.gd`: ersetzt die sechs Rad-Kulissen am nächsten zum Start und
stellt bis zu vier Roller daneben). Modelle: `tools/export_two_wheelers.py` schreibt `assets/vehicles/two_wheelers.glb`.
Bilder: `tools/shot_ride.gd` (`--kind=bike|scooter`). Prüfungen in `tools/check_extra.gd` (von `check_game.gd` geladen): Aufsteigen,
Haltung, Strecke und Tempo, Ausrollen, Neigung, Wandfahrt, Absteigen.

## Aktualisieren unter Windows

Godot schreibt `project.godot` und `*.import` beim Öffnen um, danach bricht `git pull` ab. Godot schließen, dann `aktualisieren.bat` (bzw. `aktualisieren.sh`) im Ordner `godot/` ausführen; sie setzen die Änderungen in `godot/` zurück und holen den neuen Stand. `.gitattributes` erzwingt LF, damit Windows die Zeilenenden nicht verändert.
