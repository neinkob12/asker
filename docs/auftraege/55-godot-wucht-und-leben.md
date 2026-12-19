# Auftrag 55: Godot – Wucht, Leben und Tempo (Arbeitsblatt)

Stand 18.12.2026. Fünf Stunden Arbeit am Godot-Spiel (`godot/`, Beschreibung `godot/README.md`, Vorläufer
`docs/auftraege/54-godot-leben-und-spiel.md` – **dort stehen die Andockstellen der Systeme, Ereignisse und Prüfregeln; lies das
zuerst**). Der Spieler ist nicht da und beantwortet keine Fragen: Entscheidungen trifft jeder Strang selbst, Unfertiges wird
abgeschaltet (Schalter in der eigenen `*_balance.gd`) statt halb fertig stehen zu lassen.

## Ziele des Spielers (Wunschliste vom 18.12.2026)

1. Radfahrer und E-Roller-Fahrer vom Rad holen und vom Rad schießen.
2. Fahrer wehren sich, wenn man ihr Auto klaut (zerren dich raus).
3. Geschäfte ausbauen. 4. Grafik der Personen, Hände und Waffen. 5. Mehr Blut.
6. Autos und die Bahn fahren über Personen. 7. Bessere Physik. 8. Echteres Gameplay, mehr Möglichkeiten, mehr Leben.
9. Bessere Leistung, indem nur geladen wird, was gerade wichtig ist.

## Wellen und Besitz

| Welle | Strang (Kurzname) | Besitzt (darf umbauen) | Neu |
|---|---|---|---|
| 1 | `impact` Überfahren | `scripts/impact/`, `scripts/life/tram/*` (nur Treffer-Teil) | System `impact` |
| 1 | `physics` Fahrzeugphysik | `vehicle.gd`, `car_damage.gd`, `phys_props.gd`, `solids.gd`, `glass.gd`, `ragdoll.gd` | – |
| 1 | `riders` Zweiradfahrer | `two_wheeler.gd`, `riding.gd`, `life/traffic/traffic_body.gd`, `scripts/riders/` | System `riders` |
| 1 | `carjack` Autoraub | `scripts/carjack/`, `life/traffic/traffic_car_body.gd`, Diebstahl in `traffic_system.gd` | System `carjack` |
| 2 | `hands` Hände, Waffen, Figuren | `hands.gd`, `person_*.gd`, `scripts/weapons/`, `tools/build_people.py`, Zapp | – |
| 2 | `gore` Blut und Wunden | `scripts/crime/gore.gd`, `pedestrian.gd` (Trefferreaktionen) | – |
| 3 | `shops2` Läden | `scripts/shops/`, `data/shop_kinds.json`, `tools/build_shops.py` | – |
| 3 | `wanted` Fahndung und Leben | `patrol.gd`, `scripts/wanted/`, `idle_acts.gd`, `ped_manager.gd` | System `wanted` |
| 4 | `stream` Leistung | `world_builder.gd`, `ped_manager.gd`, Streaming-Hilfen, Lichter | – |

Geteilte heiße Dateien (`main.gd`, `pedestrian.gd`, `traffic_system.gd`, `crime_balance.gd`, `balance.gd`, `cheat_system.gd`):
**nur kleine, örtliche Eingriffe**, möglichst neue Dateien statt Umbau; sie werden von mehreren Strängen angefasst, der
Zusammenführer löst Konflikte. Wer ein neues System anlegt, trägt es in `SYSTEMS` in `main.gd` ein (eine Zeile).

## Regeln (gelten für jeden Strang)

* **Systeme kennen einander nicht.** Nur über Ereignisse (`Events.on/send`), Gruppen, `has_method`/`call`, `game.systems.get("x")`
  mit Null-Prüfung, Spielstand-Abschnitt (`GameState.register_section`). Jedes System läuft auch, wenn andere fehlen
  (`-- --systems=all|none|a,b`). Nie `load`/`preload` oder Klassennamen eines fremden Systems.
* Sprache: Bezeichner Englisch, Kommentare und Spieltexte Deutsch. GDScript mit Tabs, getypt wie der Bestand.
* Alle Zahlen in einer eigenen `*_balance.gd` des Strangs (Konstanten mit Kommentar). Ein Schalter `ENABLED` je Neuerung.
* Namen von Läden, Waffen, Personen, Linien **erfunden**; keine echten Marken, Familien, Clubs, Labels. Keine Kinderfiguren,
  keine abgetrennten Körperteile, kein Nachtreten als Spielziel. Blut hängt am Schalter `Gore.blood_on`.
* Zufall deterministisch (eigener `RandomNumberGenerator` mit festem Samen oder Schlüssel), nie `randf()` global in Logik, die
  Spielstände oder Prüfungen verschiebt.
* Neue Dinge zum Ausprobieren im Testmenü (F2): im **eigenen System** mit dem Ereignis `cheats_collect` einhängen
  (siehe `godot/docs/testmenue.md`), z. B. „Radfahrer vor dir erzeugen“.
* Neue Systeme speichern, was gespeichert werden muss, über `GameState.register_section`; Neuerungen ohne Spielstand brauchen nichts.
* Jeder Strang liefert: Code, `godot/docs/<kurzname>.md` (Aufbau, Bedienung, Stellwerte, Ereignisse), eine Prüfung
  `godot/tools/check_<kurzname>.gd` (ohne Bild, Zahlen statt Augenmaß), Einträge im Testmenü.

## Arbeiten im Strang

* **Eigener Git-Worktree** (gleiche Dateien, eigener Godot-Zwischenspeicher): Der Zusammenführer legt ihn an unter
  `/tmp/claude-0/s/262423697252/scratchpad/ws/<kurzname>` auf dem Zweig `ws/<kurzname>`. Dort arbeiten, **nie im Hauptordner
  `/home/user/asker`**. Beim ersten Mal und nach neuen `class_name`-Skripten: `godot --headless --path <ws>/godot --import` (7 s).
* Godot: `godot` im Pfad (4.8). Vor jedem Aufruf `export XDG_DATA_HOME=/tmp/godot-xdg-<kurzname>`. Immer mit `timeout`
  (Prüfung 250 s). Prüfungen: `check_game` (135 Prüfungen, 0 Fehler), `check_systems` (24), `check_together` (39), `load_all.gd -d`
  (keine WARNING/SCRIPT ERROR außer den bekannten Meldungen beim Beenden), dazu die eigene. **Alle müssen am Ende grün sein.**
  Meldungen „RID allocations … leaked at exit“, „Leaked instance dependency“, „ObjectDB instances were leaked“ sind harmlos.
* Bilder: Software-Renderer, 2,5 Minuten je Bild, **höchstens ein Bild** am Ende, nur wenn es etwas Unsichtbares beweist
  (Befehl in Auftrag 54). Sonst Zahlen: Prüfskripte mit Werten (Tempo, Gesundheit, Abstände, Anzahl Flecken …).
* **Committen im eigenen Worktree** (`git add` mit genauen Pfaden, inklusive `.gd.uid`; nie `godot/.godot/`), Nachricht Deutsch,
  endet mit den zwei Zeilen
  `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>` und `Claude-Session: https://claude.ai/code/session_01AJXXnDMK5hwiZyrGSXCu4y`.
  **Nie pushen**, nie in den Hauptordner schreiben, nie auf fremde Zweige wechseln. Mehrere kleine Commits sind gut (Zwischenstand sichern).
* **Frist** steht im Auftrag (UTC, prüfe mit `date -u`). Zehn Minuten vorher aufhören, Stand committen, melden.
  Was nicht läuft: abschalten, melden. Lieber weniger, aber grün und prüfbar.
* Das Spiel läuft headless ohne Bild; „fühlt sich gut an“ kann der Spieler erst später prüfen. Darum: Stellwerte oben im Balance-File
  mit Kommentar, was größer/kleiner bewirkt, und realistische Anfangswerte (Meter, Sekunden, m/s, kg).

## Koordinaten und Ebenen (Kurzfassung)

Daten x nach Osten, y nach Norden; Godot x gleich, **z = −y**, y = Höhe. Karte −220 bis +220 m. Physik-Ebenen: 1 Welt, 2 Spieler,
4 Fahrzeuge, 8 Passanten, 16 Ragdoll-Knochen, 32 Gegenstände. Eine Spielstunde = 80 s echte Zeit.

## Ablauf der Wellen (Stand wird hier nachgetragen)

* Start 18:51 UTC, harte Grenze 23:51 UTC. Wellenende 1: 20:31, 2: 21:41, 3: 22:41, 4: 23:21, Abnahme bis 23:41.

## Ergebnis (Stand 19.12.2026, 01:20 UTC)

* **Zusammengeführt:** impact, physics, riders, carjack, hands, arms, figures, shops2, stream (Teil A und B), life, gore, wanted, actions, qa, fixes.
* **Das 5-Stunden-Limit des Kontos** wurde am 18.12. gegen 21:25 UTC erreicht (Antwort „resets 11:20pm UTC“): Alle laufenden Agenten brachen ab.
  Nach dem Zurücksetzen lief ein zweiter, kleinerer Anlauf (vier Stränge: fixes, qa, actions, stream2, je Bauer und Prüfer) bis 01:10 UTC.
* **Prüflauf auf dem fertigen Stand (19.12., 01:10 bis 01:19 UTC, vier Gruppen parallel):** check_game 135/0, check_systems 24/0,
  check_together 46/0, check_crime 69/0, check_gore 103/0, check_cheats 49/0, check_missions 168/0, check_traffic 40/0, check_wanted 73/0,
  check_life 182/0, check_riders 123/0, check_carjack 100/0, check_impact 81/0, check_actions 133/0 (im parallelen Lauf 131/2: zwei E-Taste-Prüfungen
  schlugen unter Last an, die Wiederholung war 133/0), check_actions_edge 44/0, check_fixes 58/0, check_hands 211/0, check_figures 76/0,
  check_arms 190/0, check_physics 41/0, check_shops 219/0, check_stream 55/0, check_stream2 93/0, check_stream2_edge 34/0, check_tram 99/0 (129 s),
  `load_all.gd -d` 193 Skripte ohne Warnung (außer den bekannten Meldungen beim Beenden).
* **Nur Zahlen, kein Gefühl:** Die Stellwerte (Wucht, Fahrphysik, Waffen, Würfe, Schläge, Haut-Licht der Hände) sind nur durch Prüfskripte belegt,
  nicht gespielt; echte Bildrate nicht gemessen (nur Software-Renderer). Der weiße Fleck an der Faust ist gerechnet behoben (`HAND_SUN_CAP`), nicht gesehen.
* **Lastabhängig:** Zeitprüfungen (`check_traffic` unter 1,5 ms, `check_shops` Bauzeit) und die langen Läufe (`check_stream` etwa 6 Minuten allein,
  `check_long`) fallen bei Rechnerlast über 10 aus; `check_impact` (Bahn erfasst Passanten im Gleis) und `check_actions` (E-Taste) waren je einmal
  unter Last rot und in der Wiederholung grün.
* **Szenarien und Zufallsläufe (19.12., 02:25 UTC, nach dem Zusammenführen von `streamfix`):** `check_scenarios` 158/160, `check_monkey` Samen 2
  (8/0), 5 (8/0), 7 (9/0) sauber, Samen 11: 5/1. Gefunden und behoben: Stadtbahn-Fahrgäste liefen gegen Masten und die Wand des Wartehäuschens und
  wurden vom Fahrgast-System endlos neu geschickt (hingen über 60 s im Zustand ORDER); sie erkennen jetzt, dass sie festsitzen, und werden umgesetzt
  (`tram_passengers.gd`, `check_streamfix` 17/0, `docs/fixes.md`). Das Laden nach Bedarf war nicht die Ursache (das Blockieren trat mit `--stream=0`
  ebenso auf, der Zufallslauf war dort nur zufällig sauber).
  **Offen:** (1) Szenario „Bahn erfasst den Passanten“ schlägt nur im Gesamtlauf fehl (nach den früheren Szenarien; allein mit `--nur=bahn` 24/0, auch
  mit `--stream=0` und `--akteure=0`): vermutlich Zustand, den ein früheres Szenario hinterlässt; nicht untersucht. (2) Zufallslauf Samen 11:
  ein per Testmenü erzeugtes Auto liegt bei x −115, z −191 unter dem Boden (y −3,2). (3) Passanten unter dem Boden (y −16869 bei x 37, z −220; y −799
  bei x 221, z −4) im Zufallslauf früherer Stände, nicht wieder aufgetreten und nicht erklärt (am Kartenrand, vermutlich außerhalb der Welt-Kollision).
  (4) Die Streifen-Änderung in `patrol.gd` (Begleiter, der nicht zum Leiter kommt) ist durch keine eigene Prüfung belegt.
  Wiederholen: `SKRIPT=check_monkey tools/check_scenarios.sh -- --sekunden=90 --seed=11`, Teile mit `tools/check_scenarios.sh -- --nur=bahn`.
* **Offen laut Strängen:** keine eigenen Klänge für Splittern und Treffer, keine Übergabe-Animation beim Ausrauben, keine eigene Handpose für das
  Ding in der Hand, Schießen aus dem Auto ohne Hand und offenes Fenster, Wurfdinge stoßen nicht an den Spieler; Fall durch den Boden im Zufallslauf
  nicht reproduziert, aber nicht geklärt; Café-Gäste nach 22 Uhr im echten Spiel nicht angesehen.

### Nacharbeiten (Strang `fixes`, 19.12.2026, `godot/docs/fixes.md`)

Die fünf Prüffehler (wanted, life, riders, stream, tram) sind an der Ursache behoben, nicht durch Lockern: Anzeige der Fahndung folgt der Stufe
sofort und der Pfeil rechnet in der Größe der Zeichenfläche; die Knotenzählung des Straßenlebens zählt nur, was das Wetter anlegt;
rutschende Räder verlieren an der Wand nicht mehr bei jedem Bild die Hälfte; die Laternenprüfung legt das Wetter fest (Gewitterhimmel schaltet
Lampen absichtlich an); die Bahn-Prüfung wartet auf Ziele statt auf feste Bilderzahlen (headless 60 Bilder je Sekunde Echtzeit). Dazu: Schirme
gehören dem Straßenleben, F3 zeigt „Figuren n/90“ (im Spiel 53), Obergrenze `HAND_SUN_CAP` für das direkte Licht auf der Haut der Hände (gerechnet, nicht gesehen).
Neue Prüfung `tools/check_fixes.gd` (50, mit Randfällen des Prüfers).


### Dritter Anlauf (19.12.2026, 14:20 bis 16:15 UTC): Fehlerliste des Spielers und Ausbau

Zwei Wellen mit je fünf Sonnet-5.5-Agents (Medium), wenige Prüfungen. **Welle 1:** `riders2` (Doppel-Fahrer, fünf Gänge, Entklemmen, Klingel), `buses`
(Bremsmodell, echte Türen, Fahrgäste), `police2` (Lichtbalken, Sirene, stärkere Fahndung), `hands2` (Hände komplett neu), `carjack2` (Flucht über den Bordstein).
**Welle 2:** `police3` (Sichtprüfung der Lichter, Rammen, Deckung, Funkruf), `hands3` (Bilder aller Haltungen, Durchdringungsprüfung), `buses2` (Dauerwartende,
Haltezeit), `riders3` (Absteigen am Mast, Testmenü, KI-Radler, Quietschen, Tastenliste), `review3` (Review und Härtung: drei echte Fehler in `pedestrian.gd`
und `riding.gd` behoben). Einzelheiten je Bereich in den Dokumenten `zweiraeder.md`, `verkehr.md`, `fahndung.md`, `haende.md`, `autoraub.md`.

* **Prüfstand auf dem Endstand:** `load_all -d` 194 Skripte, `check_game` 135/0, `check_systems` 24/0, `check_together` 46/0, `check_cheats` 49/0, `check_riders` 181/0,
  `check_buses` 27/0, `check_police2` 46/0, `check_wanted` 73/0, `check_hands` 221/0, `check_carjack` 100/0, `check_impact` 81/0, `check_life` 182/0, `check_traffic` 40/0,
  `check_tram` 99/0, `check_stream` 55/0, `check_stream2` 93/0.
* **Lastabhängig rot:** `check_actions` ist allein auf dem Endstand 133/0 (E-Taste: Taschendiebstahl und Ausrauben), bei drei bis sechs parallelen Prüfläufen 133/2
  („E im Rücken einer Figur beginnt den Taschendiebstahl“, „E mit Waffe auf eine bedrohte Figur beginnt das Ausrauben“; in den Einzelzweigen `buses` und `police2` rot, `riders2`, `hands2`,
  `carjack2` grün, alle gleichzeitig gelaufen). Die Ursache liegt vermutlich in der Zusammensetzung der Figuren um den Spieler (`_victim`), nicht an der Taste. `check_carjack_curb`
  (neu, echtes Navmesh, acht Orte) schwankt: ein Fahrer bleibt gelegentlich 3 bis 5 s stehen, nicht immer alle 30 m in 12 s.
* **Nie gesehen oder gehört:** Sirene, Klingel, Quietschen, Bus-Chime; das rote Band an den Bustüren (auf dem Bild nicht zu erkennen); Lenkrad, Durchsuchen, Schubsen
  und linke Hand der Hände in Nahaufnahme; Rammen und Deckung der Polizei im laufenden Spiel; Kombi und Kastenwagen als Streifenwagen. Dreiecke je Hand rund 2000 (Ziel war 400 bis 900).
* **Nicht gebaut:** Fahrgäste als Silhouetten im Bus, Freilauf bergab, zivile Verfolger und Hubschrauber, Straßensperren an Brücken, Handschuhe und Tattoos an den Händen,
  Beifahrer beim Autoraub.

### Vierter Anlauf (19.12.2026, 17:50 bis 19:00 UTC): Rückmeldung nach dem Probespielen

Der Spieler hat den dritten Anlauf ausprobiert. Ich habe zwei Fehler selbst behoben, drei Haiku-5.5-Agents (`police4`, `rob2`, `police5`, je ein Zweig `ws/<name>`) und ich das Übrige.

* **Fenster werden durchsichtig nach einem Unfall** (dritte Meldung des Spielers): `CarDamage.set_glass_state` setzte Stufe 1 auf milchig-weiß (Alpha 0,78) und Stufe 2 auf
  Alpha 0. Jetzt bleibt das Glas immer deckend und dunkel; gesprungene und zerstörte Scheiben bekommen eine Rissstruktur (`_crack_texture`, ein Bild für beide Stufen, dichter
  bei „zerstört“). Beide Stufen im Bild geprüft (`tools/shot_damage.gd --glass=1`).
* **Passanten schieben stehende Autos weg:** Die Maske von `Vehicle` enthielt die Passanten-Ebene (8), eine Kapsel als `CharacterBody3D` schob das Auto wie einen unendlich
  schweren Körper. Ebene 8 ist raus, Treffer, Schubsen und Überfahren rechnet weiter das System `impact` aus Tempo und Masse. Ohne `impact` fährt das Auto durch Passanten.
* **Polizei und Einsatzfahrzeuge** (`police4`, `police5`): Streifenwagen, Rettungswagen und Löschfahrzeug lassen sich klauen (`TrafficCarBody` für Einsatzwagen,
  `hold_vehicle`, `EMERGENCY_THEFT_*`), Fahndung danach; die Beamten steigen nacheinander aus (`EXIT_STAGGERED`, je `EXIT_STAGGER` 0,45 s), jeder bekommt seinen eigenen
  Deckungs- und Vorrückpunkt (vorher alle denselben), feindliche Beamte ohne Sichtlinie halten 8 m Abstand und zielen (`KEEP_DISTANCE`, `SPREAD_*`). Unbelegt: Aussteigen
  und Verhalten im Bild, die Tür schwingt nicht auf (die Beamten starten in der Wagenmitte), kein Blaulicht im geklauten Wagen.
* **Löschfahrzeug neu** (`tools/build_firetruck.py` → `assets/vehicles/firetruck.glb`, Bild `tools/shot_firetruck.gd`): 7,5 m lang, hohes Fahrerhaus mit schräger Scheibe,
  Rollläden in drei Fächern je Seite, Radkästen, Dachleiter und Dachkästen, weißer Streifen im Modell (`MODEL_HAS_STRIPE`), Aufschrift über den Rollläden (`LABEL_HEIGHT`).
  Eingetragen in `CarModels` (7,5 t, träge), `DIMS`, `HEIGHTS`, `EM_MODEL`; Fahrversuch als Spielerauto: 100 km/h Endtempo, Bremsen in 2,9 s.
* **Laden-Überfall** (`rob2`): Die Kassenkraft geht an die Kasse, öffnet sie (`TILL_OPEN_TIME` 1,4 s) und legt 300 bis 1000 € auf den Tresen (fest aus Laden und Tag, Spanne je
  Art in `CrimeBalance.LOOT`); der Spieler steckt sie ein, wenn er höchstens 2,5 m davor steht (`TILL_PICK_RANGE`), nach 60 s ist sie weg. Bricht er vorher ab, gibt es nichts.
  **Ausrauben auf der Straße:** Die Figur greift in die Jacke (Pose `pocket`) und hält eine Geldbörse hin (`begin_wallet`, nur ein Quader vor der Brust, nicht an der Hand).
* **Wege der Personen** (nur geraten, keine genaue Meldung): Spaziergänger gehen jetzt ungefähr in ihrer bisherigen Richtung weiter und wählen unter fünf Richtungen
  die mit dem weitesten Ziel auf dem Netz (`Pedestrian._wander_angle`, Schalter `Balance.WANDER_PURPOSE`), statt jedes Mal in einer völlig zufälligen Richtung zu starten.
* **Prüfstand auf dem Endstand:** `load_all -d` 194 Skripte ohne Warnungen, `check_game` 135/0, `check_systems` 24/0, `check_together` 47/0, `check_police2` 46/0,
  `check_wanted` 79/0, `check_actions` 134/0 (allein), `check_shops` 219/0, `check_till` 21/0, `check_physics` 41/0, `check_physics_plus` 91/0, `check_impact` 81/0 (allein;
  unter Last fällt „die Bahn erfasst den Passanten im Gleis“ gelegentlich), `check_carjack` 100/0, `check_riders` 181/0.
* **Nie gesehen oder gehört:** Aussteigen der Beamten und ihr Verhalten im Spiel, Kasse und Geldbörse im Bild, Wirkung der neuen Spaziergänge, Löschfahrzeug im Verkehr
  (nur als Einzelbild und im Fahrversuch).
