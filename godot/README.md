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
| Leertaste | Springen, vor einem Hindernis klettern (im Auto: Handbremse; auf dem Zweirad: Hinterrad blockieren, driften; im Stand mit W: Burnout) |
| Strg | Auf dem Zweirad: halten für das Hinterrad (Wheelie), mit S das Vorderrad; auf dem Fahrrad kurz tippen: Hüpfer |
| Linke Maustaste | Schlagen (Fäuste, abwechselnd); getroffene Passanten fallen als Ragdoll, stehen nach einigen Sekunden wieder auf oder bleiben liegen. Mit gezogener Pistole: ein Schuss |
| Rechte Maustaste (halten) | Blocken (nimmt 75 % vom Schlag, wenn du dem Angreifer zugewandt bist). Mit gezogener Pistole: zielen |
| Q, R | Waffe ziehen und wegstecken, nachladen (die Waffen gibt es beim Händler „Zapp“ gegen Schwarzgeld) |
| P | Handy: Chats, Leute, Ware, Jobs, Karte; das Spiel läuft weiter (`docs/handel.md`) |
| 1 bis 6, Mausrad | Waffe wählen: Pistole, Revolver, Schrotflinte, Maschinenpistole, Schläger, Messer (`docs/waffen.md`) |
| M, L | Große Karte (Klick setzt einen Wegpunkt), Missionen und Kontakte |
| Tab | Halten: Auswahlrad für Waffen, Wurfdinge und Joints; kurz: letzte Waffe |
| Z | Halten: alle Anzeigen zeigen (Geld, Ware, Ort) |
| E | Das Anvisierte: Kunde ansprechen, bei Hein einkaufen, Laden betreten und verlassen, Verkäufer und Auftraggeber ansprechen, Auto nehmen (geparkt oder aus dem Verkehr), einsteigen/aussteigen (nur das Nächste im Blick) |
| Esc | Pausemenü (Weiter, Tasten, Spielstände, Hinweise und Ton an/aus, Neues Spiel, Beenden); Menüs geben die Maus frei |
| F9 | Neues Spiel (mit Nachfrage) |
| F2 | Testmenü: Geld, Ware, Waffen, Orte per Klick (auch über Esc › Testmenü) |
| J | Am Boden: Joint rauchen (35 % Gesundheit) |
| Enter | Am Boden: aufgeben (nach 20 s von selbst) |
| W / S, A / D im Auto | Gas / Bremse und Rückwärts, Lenken |
| E an Rad oder E-Roller | Auf- und Absteigen (W treten, S bremsen, A D lenken) |
| N | Tageszeit weiter: Abend, Nacht, Tag |
| T | Uhr laufen lassen |
| H | Tastenhilfe ein/aus, F3 Bilder pro Sekunde, F5 zurück zum Start |

## Was der Prototyp zeigt

- Den Kiez um den Chlodwigplatz aus den Daten des Browser-Spiels: Häuser mit Fassaden, Fenstern und Dächern, Fahrbahn, Gehweg, Bordstein, Rasen, Gleisbett, Platz mit Platanen und dem Severinstor; seit Auftrag 56 die ganze Südstadt vom Sachsenring bis zum Rhein (`docs/karte.md`).
- Geparkte Autos, Laternen, Bänke, Bäume (Modelle aus Blender als GLB), eine abgestellte Stadtbahn und ein Bus als Kulisse.
- Fahren mit `VehicleBody3D` (echte Federung), Verfolgerkamera, Räder drehen und lenken.
- Rund 36 Passanten mit Skelett und `AnimationTree`, die über ein `NavigationRegion3D` auf den Gehwegen laufen.
- Ragdoll mit `PhysicalBoneSimulator3D`.
- Stimmung: Abenddämmerung zum Start, Sonne mit Schatten, Dunst, leichtes SSAO und Glow; nachts leuchten Laternen (echte Lichter) und Fenster. Formen flächig und kantig (Low Poly), Farben gedämpft.

Seit Auftrag 54 dazu: Verkehr, fahrende Stadtbahn, Läden zum Betreten, Missionen mit Karte, Pistole und Überfälle (Abschnitt „Systeme“ unten). Seit Auftrag 55 und 56 außerdem: Fahndung mit Zeugen und Sternen, Handy und Handel, eigene Wohnung, Mitfahren in Bahn und Bus, Spielstände. Nicht dabei: Läden kaufen.

## Systeme (Auftrag 54)

Das Spiel besteht aus dem Kern (`scripts/main.gd` und die Dateien daneben) und den Systemen, die sich andocken. Jedes liegt in
einem eigenen Ordner, hat eine Beschreibung und eine eigene Prüfung. `main.gd` lädt sie aus der Liste `SYSTEMS`; fehlt eines,
läuft der Rest weiter. Wie sie miteinander reden (Ereignisse, Gruppen, Spielstand, Tasten, Anzeige), steht in
`docs/auftraege/54-godot-leben-und-spiel.md`.

| System | Ordner | Was es tut | Beschreibung | Prüfung |
|---|---|---|---|---|
| `game` | `scripts/game/` | Missionen aus Daten, Kontakte mit Beziehung, Marker, Minikarte, große Karte | `docs/missionen.md` | `check_missions` |
| `traffic` | `scripts/life/traffic/` | Autos, Busse, Räder und E-Roller auf Fahrspuren; Autos aus dem Verkehr lassen sich klauen; Fahrdienste mit Fahrgästen | `docs/verkehr.md`, `docs/fahrdienste.md` | `check_traffic`, `check_driving`, `check_horn`, `check_ride_hail` |
| `tram` | `scripts/life/tram/` | Stadtbahn fährt nach Takt, hält, klingelt, hat Vorrang | `docs/bahn.md` | `check_tram`, `check_stops` |
| `shops` | `scripts/shops/` | Läden nach echter Lage mit erfundenen Namen, 24 davon zum Betreten mit Verkäufer | `docs/laeden.md` | `check_shops` |
| `crime` | `scripts/crime/`, `scripts/weapons/` | sechs Waffen (Pistole, Revolver, Schrot, MP, Schläger, Messer), Treffer, Blut in drei Stufen (aus/wenig/viel, `docs/blut.md`), Ladenüberfall, bewaffnete Polizei, Waffenhändler | `docs/ueberfaelle.md`, `docs/waffen.md` | `check_crime`, `check_arms` |
| `soundtest` | `scripts/soundtest/` | Klangprobe: Seite im Pausenmenü, auf der man jeden Ton des Spiels anhören kann | `docs/klangprobe.md` | `check_soundtest` |
| `messfahrt` | `scripts/messfahrt/` | Messfahrt im Pausenmenü: misst an vier Orten die Bildrate auf dem eigenen Rechner und schreibt eine kurze Auswertung | `docs/leistung.md`, Teil G | `check_messfahrt` |
| `impact` | `scripts/impact/` | Wucht: Auto, Verkehr und Bahn fahren Passanten um und über sie (Stufen nach Tempo, Wurf, Überrollen, Blut, Fahndung) | `docs/impact.md` | `check_impact`, `check_player_hit` |
| `cheats` | `scripts/cheats/` | Testmenü: Seite im Pausenmenü, auf der man sich Geld, Ware, Joints, Waffen und Munition holt, sich heilt, die Polizei beruhigt, die Uhrzeit stellt und sich an Orte versetzt | `docs/testmenue.md` | `check_cheats` |
| `figures` | `scripts/figures/` | Figuren: Nacht und Nässe im Shader aller Leute, Schreck bei Schüssen, Regen für die Schirme, Galerie der Vielfalt im Testmenü (Körper, Gesichter, Kleidung, Gangart, Augen, Detailstufen liegen in `scripts/person_*.gd`) | `docs/figuren.md` | `check_figures` |
| `life` | `scripts/life/ambient/` | Wetter (Regen, nasse Straße, Gewitter, Nebel), Schirme, Menschen am Platz, Tauben, Fensterlichter, Wind, Autoradio | `docs/leben.md` | `check_life` |
| `riders` | `scripts/riders/` | Rad- und Rollerfahrer abwerfen (Schlag, Rammen) und vom Rad abschießen; Fahrer laufen weg oder wehren sich | `docs/zweiraeder.md` | `check_riders`, `check_drift`, `check_wheelie` |
| `carjack` | `scripts/carjack/` | Fahrer wehren sich beim Autoraub, ziehen dich heraus, flüchten oder rufen um Hilfe | `docs/autoraub.md` | `check_carjack` |
| `wanted` | `scripts/wanted/` | Fahndung: Zeugen, Sterne, Streifenwagen mit Sonderrecht, Rettungsdienst (Anzeige im HUD) | `docs/fahndung.md`, Einsätze von Rettung und Feuerwehr (`scripts/rescue/`): `docs/rettung.md` | `check_wanted`, `check_chase`, `check_emergency`, `check_police_bus`, `check_rescue` |
| `brawl` | `scripts/brawl/` | Schlägerei: Umstehende mischen sich ein, Leute suchen Streit (der Kampf selbst steckt in `pedestrian.gd`) | `docs/schlaegerei.md` | `check_brawl` |
| `deal` | `scripts/deal/` | Handel: acht Sorten, sechs Lieferanten, Verhandeln, Handy mit Bestellungen, Ecken mit eigenem Preis, Ablagen, kleine Aufträge, Lager-Schnittstelle | `docs/handel.md` | `check_deal` |
| `actions` | `scripts/actions/` | Ausrauben (Hände hoch, E), Taschendiebstahl (E im Rücken), Schießen aus dem Auto, Werfen (Flaschen), schwerer Schlag, Schubsen, Ausweichen (Alt, F, G) | `docs/aktionen.md` | `check_actions`, `check_actions_edge` |
| `carfire` | `scripts/carfire/` | Zerschossene Autos und Busse rauchen, brennen und explodieren; Kettenreaktion, Warnung, Wracks | `docs/autobrand.md` | `check_carfire` |
| `finds` | `scripts/finds/` | Kleinleben: Müll, Säcke, Kartons, abgestellte Räder und Roller, Graffiti, dazu Münzen, Scheine, Pfand und Geldbörsen zum Aufheben | `docs/kleinleben.md` | `check_finds` |
| (Kern) | `scripts/contact/` | Wer trifft wen: Umrisse der Fahrzeuge, Kontaktregeln, Schäden an Zweirädern | `docs/kontakt.md` | `check_contacts`, `check_bike_wrecks` |
| `obstacles` | `scripts/obstacles/` | Nichts ist Luft: Räder, Roller und Mopeds klauen, Autos werfen sie um, Laternen brechen ab, Leute gehen außen herum | `docs/hindernisse.md` | `check_obstacles` |
| `climb` | `scripts/climb/` | Klettern: über Geländer schwingen, auf Bahnsteige und Autos hochdrücken, an Mauern hochziehen; Verfolger und Fliehende klettern hinterher | `docs/klettern.md` | `check_climb`, `check_climb_people` |
| `feel` | `scripts/feel/` | Spielgefühl: Mission „Erster Tag“, Sprüche und Filmen, Zufallsereignisse mit Eingriff, Dinge zum Anfassen, Kamerafahrt, Klangbett, Musik bei Fahndung | `docs/gefuehl.md` | `check_feel` |
| `transit` | `scripts/life/transit/` | In Bahn und Bus einsteigen, mitfahren, sitzen, aussteigen | `docs/bahn.md` | `check_transit`, `check_transit_ride` |
| `home` | `scripts/home/` | Eigene Wohnung mit Tor, Hof, Lager, Küche, Bad und Bett | `docs/wohnung.md` | `check_home` |
| `wheel` | `scripts/ui/` | Auswahlrad auf Tab für Waffen, Wurfdinge und Joints | `docs/hud.md` | `check_hud`, `check_ui_input` |
| `underground` | `scripts/underground/` | U-Bahn-Station am Platz: Treppen, Halle, Rolltreppen, Aufzug, Bahnsteig, Leute; „unten“ als Ort für alle | `docs/ubahn.md` | `check_underground` |
| `details` | `scripts/details/` | Was die Stadt lebendig macht: brechende Scheiben, Hydranten und Strom, Bremsspuren, Türen, Reifen, Wasser, Himmel, Dampf, Regen an Autos, Fahnen, Schiffe | `docs/details.md`, `docs/wasser.md`, `docs/details-autos.md` | `check_details` |
| `hausleben` | `scripts/hausleben/` | Häuser und Läden leben: Markisen, Rollgitter, Auslagen, Türschilder, Leute beim Fegen und Putzen, Fenster, Bewohner auf Balkonen, Haustüren, Klimageräte, Leuchtreklame | `docs/hausleben.md` | `check_hausleben` |
| `anprall` | `scripts/anprall/` | Gegenfahren: Spuren an Wänden, fallende Bäume, Alarmanlagen, Wartehäuschen, Absperrung und Bautrupp | `docs/anprall.md` | `check_anprall` |
| `saves` | `scripts/saves/` | Spielstände, Ladeseite, Hauptmenü, Testspielstände; lädt immer zuletzt | `docs/spielstaende.md` | `check_saves` |

- **Auswählen:** `-- --systems=all` (Standard), `none` oder eine Liste wie `game,shops`. Die Prüfungen der stillen Welt laufen mit `none`.
- **Zusammenspiel prüfen:** `godot --headless --path godot --script tools/check_together.gd` (alle zusammen: Überfall in einem echten
  Laden, Marker der Läden, Anzeige ohne Überlappung, Verkehr neben der Bahn). `tools/load_all.gd -d` lädt jedes Skript und zeigt Warnungen.
- **Zusammenspiel der neuen Systeme:** `docs/zusammenspiel.md` (wer wen steuert, Reihenfolge der Ereignisse, Grenzen). Szenarien über alle Systeme: `tools/check_scenarios.sh` (10 bis 15 Minuten), Zufallslauf `SKRIPT=check_monkey tools/check_scenarios.sh -- --sekunden=90 --seed=2`.
- **Neue Grafik (Auftrag 57):** Echte Oberflächen, Spiegelungen, Schmutz und Dunst auf der ganzen Karte; Pausenmenü „Neue Grafik“, `-- --probe=0` zeigt das alte Bild (`docs/grafik.md`).
- **Neue Gegenstände (Auftrag 58):** alle Waffen, Flasche, Handy, Ware, Geld, Tasche und Wurfdinge neu; Pausenmenü „Neue Gegenstände“, `-- --gegenstaende=0` zeigt die alten (`docs/waffen.md`).
- **Modelle (Auftrag 59):** Fahrzeuge, Personen und Gegenstände neu gezeichnet, dazu Van und Motorrad; die Normalen kommen aus den Modellen (`../docs/auftraege/59-godot-modelle.md`).
- **Leistung:** Läden, Lichter und Figuren laden nach Entfernung (`docs/leistung.md`; `-- --stream=0` schaltet alles ab, `-- --akteure=0` nur die Figuren-Stufen). F3 zeigt Zellen, Lichter, Figuren je Stufe.
- **Dauerlauf:** `tools/check_long.gd` lässt das ganze Spiel vier Spielminuten laufen (`-- --sekunden=240 --stunde=13`) und zählt, was nie
  passieren darf (Fahrzeuge ineinander oder in der Bahn, Passanten unter dem Boden); in der Mitte steht der Spieler auf der Fahrspur,
  das Auto muss halten und hupen. `check_game` startet ohne fahrenden Verkehr, weil seine Fahrproben eine freie Strecke brauchen.
- **Szenarien und Zufallslauf (Auftrag 55, qa):** `tools/check_scenarios.sh` fährt feste Abläufe über alle Systeme (Autoraub, Überfahren, Bahn,
  Zweirad, Waffen, Läden, Tod, Neues Spiel, Speichern, Lecks) und zählt Skriptfehler im Protokoll; `SKRIPT=check_monkey tools/check_scenarios.sh
  -- --sekunden=90 --seed=2` lässt einen Affen zufällig spielen (Samen und Schritt stehen im Bericht). Wer steuert wen, Ereignisketten,
  gefundene Fehler: `docs/zusammenspiel.md`.
- **Startangaben für Bilder:** `--mission=<id>`, `--offer=<id>`, `--bigmap`, `--missions` (Gerüst); `--tram_now=1`, `--tram_at=gleis,s`
  (Bahn); `--laden=<kennung>` (gleich im Laden stehen); `--pistol`, `--pistol=draw`, `--waffe=revolver,bat|all`, `--crimeshot=ped|cop` (Überfälle; Waffen wählen mit 1–6 oder Mausrad); `--traffic=0`, `--traffic_seed=7` (Verkehr); `--passengers=0` (keine Fahrgäste am Bahnsteig); `--soundtest` (gleich in die Klangprobe); `--cheats` (gleich ins Testmenü).
- **Raum-Vorschau:** `tools/shot_room.gd` rendert einen Laden-Innenraum ohne die Stadt in Sekunden
  (`-- --raum=kneipe --bild=/pfad.png`, dazu `--tag=1`, `--blick=tuer|theke|oben`).
- **Bilder vom Verkehr:** `tools/shot_traffic.gd` stellt eine Kamera vor fahrende Fahrzeuge (Auto, Rad, Roller, Bus), über den
  Kreisel und an den Kartenrand (`-- --bild=/pfad/verkehr`, dazu `--stunde=22`, `--nur=auto,bus`).
- **Bilder von Figuren im Spiel:** `tools/shot_scene.gd` zeigt einen Streifenbeamten, der mit der Dienstpistole zielt, die Waffe ganz
  nah und die Fahrgäste am Bahnsteig (`-- --bild=/pfad/szene`, dazu `--stunde=22`, `--nur=beamter,bahnsteig`).
- **Töne messen:** `python3 godot/tools/audit_audio.py` misst jede WAV-Datei (Spitze, Mittel, Knackgefahr, Naht bei Schleifen). Anhören
  geht nur im Spiel: Esc › Klangprobe (`docs/klangprobe.md`).
- **Licht:** Die flach geschatteten Shader (`flat`, `paint`, `shopfront`, `hand`) richten die Normale am Blickvektor aus. Vorher
  zeigte sie unter Vulkan von der Kamera weg, Sonne und Lampen kamen auf diesen Flächen nicht an.

## Das Spiel (spielbarer Kern)

Start am Chlodwigplatz am Abend mit 350 € Schwarzgeld, 120 € sauber, 20 g Gras und 2 Joints.

- **Einkaufen:** Hein am Büdchen (E) verkauft mehrere Sorten für Schwarzgeld, mit Mengenrabatt, Tagespreisen und Feilschen; weitere Lieferanten, Handy (P), Bestellungen, Ecken und kleine Aufträge beschreibt `docs/handel.md`.
- **Verkaufen:** 3 bis 6 Kunden warten an festen Orten (`scripts/spots_data.gd`), mit Handy oder Umsehen. E öffnet das Handelsfenster: Kunde nennt Menge und Preis, du stellst Preis und Menge ein und verhandelst über mehrere Runden (Probe, hart bleiben, weggehen). Zu teuer: Ablehnung oder Gegenangebot, je nach Laune und verdeckter Schmerzgrenze. Abends und nachts kommen mehr Kunden. Stammkunden merken sich Fairness (kommen öfter, zahlen mehr). Ohne Ware heißt es „Hast du nichts?“.
- **Polizei:** Zwei Streifen (dunkelblau) laufen eine Runde; sie schießen nur, wenn du geschossen hast, die Waffe in ihrer Sicht ziehst oder ein Alarm läuft (`docs/ueberfaelle.md`). Ein Verkauf oder Kampf in ihrem Sichtkegel hebt die Aufmerksamkeit (Balken unten rechts); ab 70 rufen sie und jagen dich. Gefasst: Ware am Körper weg, 25 % vom Schwarzgeld weg, Aufwachen am Büdchen. Abseits der Sicht sinkt die Aufmerksamkeit.
- **Kampf:** Passanten haben Gesundheit; manche wehren sich, manche fliehen, manche gaffen. Bei 0 sinkt die Kamera, das Bild wird grau: J (Joint) oder Enter (aufgeben): 6 Stunden später am Büdchen, volle Gesundheit, 30 % weniger Schwarzgeld (mindestens 100 €). Blut gibt es nur bei Schüssen und lässt sich im Pausemenü abschalten.
- **Speichern:** von selbst an sicheren Stellen (`user://savegame.json`), dazu sechs eigene Plätze und elf Testspielstände für jeden Abschnitt des
  Spiels: Pausenmenü › Spielstände oder Hauptmenü › Laden. Der Zufall läuft mit gespeichertem Seed. Alles dazu: `docs/spielstaende.md`.
- **Tipps:** Drei kurze Hinweise in der ersten Minute, im Pausemenü abschaltbar.
- **Töne:** Dateien in `assets/audio/` (Herkunft je Datei: `assets/LIZENZ.md`). Schritte je Untergrund (Pflaster, Asphalt, Gras; gelesen aus den Bodenkacheln), sechs Varianten mit kleiner Zufallsabweichung, Sprint schneller; weiche Schläge, Luftzug beim Verfehlen, Block, Landung, Stoffrascheln. Passanten haben leise, räumliche Schritte (nur nahe an der Kamera). Busse `Effects` und `Ambience`, Begrenzer auf Master. Leise Straßenkulisse (abends ruhiger), im Pausemenü abschaltbar (Ton und Straßenkulisse). Erzeugen: `python3 godot/tools/build_audio.py`; messen: `python3 godot/tools/analyze_audio.py` (Spitze, Gleichanteil, Spektralschwerpunkt, Abklingzeit, Klingeln). **Nichts davon ist gehört worden**, nur gemessen.
- **Passanten:** Baukasten mit Kleidung, Frisuren und Gesichtern (`tools/build_people.py` → `assets/characters/people/`, `scripts/person_look.gd`, `person_model.gd`), je Passant ein fester Look aus dem Seed. Fallen und Liegen: Ragdoll mit Gelenkgrenzen (`scripts/ragdoll.gd`), Stolpern vor dem Fall, Aufstehen aus Schlüsselhaltungen (`pose_lib.gd`, `pose_blend.gd`), Prüfung der Liegehaltung (`lying_check.gd`).

Alle Stellschrauben stehen in `scripts/balance.gd` (Preise, Kundenzahl, Polizei, Kampf, Sterben, Spielzeit: eine Spielstunde = 80 s).

### Prüfen

```
godot --headless --path godot --script tools/check_falls.gd -- --n=40   # 40 Stürze: Ruhe, Tempo, Gelenke, Aufstehen
xvfb-run godot --path godot --script tools/shot_peds.gd -- --mode=fall      # Bilder der Passanten (Modi: look, fall, getup, keys …), tools/shot_people.gd zeigt die Vielfalt
godot --headless --path godot --fixed-fps 60 --script res://tools/check_saves.gd   # Spielstände: kaputte Dateien, jeder Testspielstand
godot --headless --path godot --script tools/check_game.gd     # Ablauf: Kauf, Verkauf, Polizei, Kampf, Sterben, Speichern, Menüs
xvfb-run godot --path godot --script tools/shot_hands.gd -- <ordner>   # Bilder der Hände
```

Skripte mit `--script` nutzen `_initialize()` statt `_init()` (die Autoloads `GameState`, `Sfx`, `Controls` existieren erst dann). Neue `class_name`-Skripte brauchen einmal `godot --headless --path godot --import`.
Entwickler-Optionen für Bilder: `--teleport=kiosk|customer|cop`, `--hands=guard|punch|…`, `--down`, `--pause`, `--shop`, `--trade`, `--nocustomers`, `--nopatrol`, `--new`.

## Modelle neu erzeugen

Die GLB-Dateien entstehen aus den Daten des Browser-Spiels, ohne Blender. Python 3 mit `pip install numpy shapely mapbox-earcut`, dann aus der Repo-Wurzel:

```
python3 godot/tools/export_models.py     # Bus, Bahn, Straßenmöbel, Bäume nach godot/assets/
python3 godot/tools/build_cars.py        # Autos (Auftrag 56), braucht nur numpy
python3 godot/tools/build_world.py       # Boden, Häuser, begehbare Fläche, data/placement.json
godot --headless --path godot --import   # Godot neu importieren
python3 godot/tools/build_street_net.py                         # Wegenetz für Leute: Gehweg, Übergänge, Fahrbahn, Gleise (nach build_world.py)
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

- **Fahrzeuge** (Autos seit Auftrag 56 aus `tools/build_cars.py`, danach `--import`; Bus und Bahn aus `tools/export_models.py`): Glas ist dunkel und undurchsichtig (vorher halb durchsichtig, die Autos wirkten hohl); Lackpalette wie im Browser (`CAR_PAINTS` in `build_world.py`); jedes Modell hat einen Knoten `Far` (grobe Stufe). Geparkte Autos: je Modell und 64-m-Zelle ein MultiMesh nah (bis 38 m) und ein MultiMesh fern.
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

### Festhängen, zweite Runde (nach der Welt-Runde 3)

Nach dem Zusammenführen mit den höheren Bodenschichten und den Ladenteilen meldete `check_bounds.gd` wieder Fallen (64 von 2400 Läufen).
Ursachen und Lösung:

- **Optische Auflagen in der Kollision.** Die Schichten liegen jetzt 1,5 bis 4,5 cm hoch (Rinne, Gleiskörper, Markierung, Rille,
  Schienenkopf, Granit-Einlage); die Schwelle 6 bis 22 mm aus der ersten Runde erfasste sie nicht mehr. `WorldBounds.clean_ground`
  nimmt jetzt alle Dreiecke heraus, die ganz in den Höhenbändern `DECAL_BANDS` liegen (über dem Asphalt 4 bis 60 mm, über dem Gehweg
  144 bis 175 mm). Sichtbar bleibt alles, nur die Kollision verliert die Auflagen (10406 Dreiecke).
- **Lange Dreiecke.** Der Boden besteht aus Fächern bis 100 m langer, schmaler Dreiecke; an ihren Kanten blieb der Körper stehen,
  obwohl der Weg frei war (`move_and_collide` frei, `move_and_slide` bewegt 0 m, sechs Gleitkontakte mit Tiefe 0,5 mm). Die Kollision teilt
  jetzt jedes Dreieck an der längsten Kante, bis keine Kante länger als `MAX_EDGE` (4 m) ist.
- **Keil zwischen zwei Wänden** (Bank und Stadtbahn an der Haltestelle (62, 68,5), Spalt unter 0,7 m): Der Körper klemmt, auch wenn
  der Weg zurück frei ist. Hier sowie bei den restlichen Geisterkontakten hilft das Sicherheitsnetz in zwei Stufen:
  `unghost` (nach 0,2 s Stillstand bei freiem Weg ein Schritt von 12 cm mit 3 cm Hub) und `nudge` (nach 0,25 s in einem Keil mit höchstens
  zwei freien Richtungen 5 cm hoch und bis zu 25 cm in die freieste Richtung); erst nach 1,5 s folgt das Zurücksetzen.
- `Player.safe_margin` ist 0,01 (vorher 0,001).
- `check_bounds.gd` nutzt jetzt das Sicherheitsnetz ohne Zurücksetzen (`allow_rescue = false`), zählt also nur, was auch Hub und Schritt
  nicht lösen. `--props` lässt die beweglichen Gegenstände (`PhysProps`) wach laufen (Zeitraffer 16, der Spieler schiebt sie weg).
  `--verbose` zeigt zu jeder Falle Kontakte, Dreiecke und Proben. `--at=x,z,Grad,1` wiederholt einen einzelnen Lauf (letzter Wert 1 =
  springend).
- Gegenstände (`phys_props.gd`): `PUSH_TORQUE` 0,5 auf 0,35; Gehen schiebt die Tonne (1,1 m) ohne Kippen, Rennen wirft sie um. Der
  neue Mülltonnen-Körper der Welt-Runde 3 war 2 % höher und kippte beim Gehen auf 0,69.

## Arme beim Schlagen

Ursache: Der Ärmel war ein offener Zylinder, der beim Schlag nach vorn mitten im Bild endete. Jetzt hat jeder Arm eine Ellenbogenkugel
und einen langen Oberarm (0,95 m, in Kamerarichtung nach unten, zur Kamera hin und leicht nach außen ausgerichtet), dessen Wurzel nie
im Bild liegt, auch nicht bei Blick nach oben oder unten, Sprint, Block, 16:9 und 21:9. Der Shader `shaders/hand.gdshader` hellt
Hände und Ärmel am Abend leicht auf (Eigenleuchten 0,06 plus Randlicht, gedämpfte Farben), sodass sie erkennbar, aber nicht heller als die Szene sind. `Hands.visible_cuts()` prüft rechnerisch,
ob ein Endstück oder der Nahbereich im Bild liegt (in `check_game.gd`, 54 Haltungen und Schlagphasen in zwei Seitenverhältnissen).
Bilder: `tools/shot_arms.gd` (`--states=rest,punchr,punchl,block,sprint`; je Zustand Blick geradeaus, 45° unten, 45° oben).

## Fahrrad und E-Roller

Mit E aufsteigen (Hinweis „E  Aufsteigen“, erneut E zum Absteigen), Verfolgerkamera hinter dem Fahrer (Maus kreist um ihn).
Das Rad tritt man mit W (bis etwa 25 km/h, rollt aus, lehnt sich in Kurven, S bremst), der Roller hat einen Motor (bis etwa
20 km/h, leises Summen). Eigenes Fahrmodell in `scripts/two_wheeler.gd` (Fahrradmodell mit Radstand und Lenkeinschlag), Bordsteine bis
20 cm werden überfahren. Wände, Autos und Leute sind Hindernisse; ein harter Aufprall wirft den Fahrer kurz ab, ohne Schaden. Der Fahrer
sitzt in einer festen Haltung (`scripts/ride_pose.gd`, IK: Hände am Lenker, Füße auf Pedalen oder Trittbrett); Räder, Lenker und Pedale
bewegen sich. Abgestellte Fahrzeuge bleiben stehen (`scripts/riding.gd`: ersetzt die sechs Rad-Kulissen am nächsten zum Start und
stellt bis zu vier Roller daneben). Modelle: `tools/build_two_wheelers.py` schreibt `assets/vehicles/two_wheelers.glb`, `tools/build_motorbike.py` das Motorrad (`docs/zweiraeder.md`).
Bilder: `tools/shot_ride.gd` (`--kind=bike|scooter`). Prüfungen in `tools/check_extra.gd` (von `check_game.gd` geladen): Aufsteigen,
Haltung, Strecke und Tempo, Ausrollen, Neigung, Wandfahrt, Absteigen.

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

## Physik

Bewegliche Dinge sind echte Starrkörper (`scripts/phys_props.gd`): Mülltonnen, Kisten, Flaschen, Hütchen, Stühle, Aufsteller. Sie liegen schlafend und werden nur im Umkreis von 45 m um den Spieler lebendig. Autos haben Schaden (`scripts/car_damage.gd`: Beulen, Scheinwerfer, Lack). Ebenen: 1 Welt, 2 Spieler, 4 Fahrzeuge, 8 Passanten, 16 Ragdoll-Knochen, 32 Dinge. Fahrzeuge stoßen mit 1, 4, 8 und 16 zusammen, also auch mit liegenden Ragdolls. Prüfung: `tools/check_physics.gd` (41 Prüfungen), Bild `tools/shot_damage.gd`. Die frühere Engine-Meldung `p_elem->_root` (self_list.h) ist behoben: Das Pausenmenü hob die Pause mitten im Physikschritt auf (aus dem Signal `physics_frame`); `menus.close()` wartet jetzt bis zum nächsten Prozessbild.

## Animationen

Das Paket (Quaternius, 46 Clips) liefert Idle, Idle_Talking, Walk, Jog_Fwd, Sitting_Enter/Idle/Talking/Exit, Hit_Chest/Head, Punch_Jab/Cross, Interact. Telefonieren, Rauchen, Anlehnen, Nervosität und Umsehen gibt es im Paket nicht; sie sind eigene Arbeit als Knochen-Ebene über Idle (`scripts/act_layers.gd`, Zwei-Knochen-IK in `scripts/limb_ik.gd`).

- `scripts/ped_anim.gd` baut den einen AnimationTree: Haltung als Zustandsmaschine (Stehen = Blendspace Idle/Walk/Jog, SitEnter, Sit, SitExit, Überblendung 0,15 bis 0,3 s), dann Tempo, Oberkörper-Einmalschuss mit Maske (Schlag, Interact) und Ganzkörper-Einmalschuss (Treffer).
- Verhalten als Daten: `scripts/idle_acts.gd` (`ACTS` mit Gewichten je Rolle, Dauern, Blick, Armhaltungen `ARM_POSES`). Neue Handlung: Eintrag in `ACTS`, bei Bedarf Armhaltung in `ARM_POSES`. Zufall fest aus dem Schlüssel der Figur.
- Sitzplätze aus den Bänken (`scripts/seats.gd`, zwei je Bank), Anlehnen über Strahlen zur nächsten Wand (`_find_wall`), Werte in `scripts/balance.gd`, Abschnitt "Animationen".
- Treffer, Flucht, Taumeln und Ragdoll räumen Handlungen ab (`_stop_all`); weiter als `ANIM_FAR_DISTANCE` (65 m) laufen keine Ebenen.
- Prüfung `tools/check_anim.gd` (38 Prüfungen, rund 100 s), Nahaufnahmen `tools/shot_anim.gd -- --out=<Ordner> --shots=sit=sit@35,...`.

## Fehlerrunde (Dezember 2026)

Auftrag: einmal alles bereinigen, nichts Neues. In diesem Zweig gibt es **keine fahrende Stadtbahn und keinen Verkehr**; Bahn (drei Meshes) und Bus
sind feste Kulisse (`world_builder._add_transit`). Geprüft wurde deshalb, ob sie in der Welt stecken (`check_transit.gd`), nicht, ob sie fahren.

| Fehler | Ursache | Behebung |
|---|---|---|
| 27 Warnungen `owner 'two_wheelers'`, `p_elem->_root`, alle GDScript-Warnungen | Knoten ohne Besitzer nach `remove_child`; Pause im Physikschritt aufgehoben; unbenutzte Parameter, überdeckte Namen, Ganzzahldivision | `owner = null`; `menus.close()` über `process_frame`; sauber behoben (nichts abgeschaltet), `tools/load_all.gd -d` zeigt 0 |
| Mülleimer an der Säule lag umgekippt, zwei hingen schief an der Laterne | Modell `litter` stand in `PhysProps.FROM_WORLD`, die Säule war ein freier Starrkörper | fest wie die Laterne |
| Flaschen schwarz, halb im Boden | dunkle Farben ohne Licht, Zweiflächen-Netz fehlte | helle Farben mit Etikett und leichtem Eigenleuchten |
| Asphalt-Zungen im Platzpflaster, sinnlose Bordsteinbögen | Puffer der Fußgängerstraßen mit runden Enden ragten in die Fahrbahnen | flache Enden, Fahrbahnen abgezogen, Flächen geschlossen und geglättet (`build_ground`) |
| Auto im Tor, Büdchen versperrt den Ausgang | Büdchen stand bei (-16, 4) vor der südlichen Mündung | nach (-6,5; 2,2) versetzt |
| Ladenfronten passten nicht zur Art, Schaufenster flache Flächen | Zufallswahl ohne Ladenart | `FRONT_RULES` je Ladenart, Blumeneimer; Fassadenshader zeigt Regale und Ware |
| Bahn im Wartehäuschen | `stops.py` drehte Boxen um das falsche Vorzeichen (`atan2(-dy, dx)`), Dach ragte bis 4,8 m seitlich | `atan2(dy, dx)` an vier Stellen |
| Bus auf Auto und Gehweg | Ursprung des Busses ist die Mitte, Platz und Prüfung nahmen das Heck an | Platzsuche an der Bonner Straße, Prüfregeln in `check_placement.py` |
| Fenster, Anzeigen, Haltestellenschild, Werbetafel weiß | Material `window_lit` und `sign` mit Leuchtstärke 1 aus der GLB, Bloom ab 0,85 | gedämpfte Leuchtwerte, Tafeln mit Text (`Label3D`), Bloom-Schwelle 1,0 |
| Tisch und Stühle fielen aus der Welt | Sonnenschirm hatte einen Kollisionskasten über die ganze Höhe, Tisch und Stühle entstanden darin | Schirm ohne Kollision (steht im Tisch) |
| Fahrräder am Start flogen 40 m hoch | `Riding` macht sie fahrbar, `PhysProps` setzte am selben Ort einen zweiten Körper in deren Kollisionskasten | `WorldBuilder.claimed`; `PhysProps` lässt sie aus |

Neue Prüfungen (alle `godot --headless --path godot --script tools/<name>.gd`):
- `check_rest.gd`: je Zelle 10 s Physik; kein Ding bewegt sich mehr als 5 cm, dreht sich mehr als 5 Grad oder steckt am Start in fester Kollision (Passanten und Kunden sind dabei ausgeschaltet).
- `check_drive.gd` (Strecken aus `drive_routes.json`, neu mit `python3 tools/export_routes.py`): Testauto fährt alle Straßen und das Tor; Fehler nur, wenn es an Boden oder Bordstein hängen bleibt; Poller vor dem Tor müssen sperren. Hinweise sind Hindernisse (Streife, Weltrand).
- `check_transit.gd`: Bahn und Bus gegen die feste Welt.
- `check_log.sh`: zählt WARNING/ERROR/SCRIPT ERROR bei `load_all -d`, fünf Minuten `session_run.gd` und `check_game.gd`. Ausgenommen (nur kopflos beim Beenden): `RID allocations ... leaked at exit`, `Leaked instance dependency`, `ObjectDB instances were leaked`, `resources still in use at exit`, `Pages in use exist at exit`.
- `tools/plot_ground.py out.png x0 y0 x1 y1` zeichnet Boden, Häuser, Autos und Dinge von oben (Datenkoordinaten).
- Hinweis zu Skripten mit `extends SceneTree`: Typen wie `Vehicle` oder `Pedestrian` nicht annotieren, sie ziehen Skripte vor dem Laden der Autoloads (`Sfx`) und scheitern; so war `check_peds.gd` kaputt.

Offen: Der Straßenrand des Platzes hat noch kleine Knicke (Bild `bugs/blob`); Straßenstücke am Weltrand enden an der Randwand.

## Aktualisieren unter Windows

Godot schreibt `project.godot` und `*.import` beim Öffnen um, danach bricht `git pull` ab. Godot schließen, dann `aktualisieren.bat` (bzw. `aktualisieren.sh`) im Ordner `godot/` ausführen; sie setzen die Änderungen in `godot/` zurück und holen den neuen Stand. `.gitattributes` erzwingt LF, damit Windows die Zeilenenden nicht verändert.
