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

## Ergebnis (Stand 18.12.2026, 23:40 UTC)

* Zusammengeführt und geprüft: impact, physics, riders, carjack, hands, arms, figures, shops2, stream (Teil A), life, gore, wanted.
* Am Ende grün: check_game 135/0, check_systems 24/0, check_together 45/0, check_crime 69/0, check_cheats 49/0, check_gore 103/0,
  check_traffic 40/0, `load_all.gd -d` 181 Skripte ohne Warnung (außer den bekannten Meldungen beim Beenden).
* `check_wanted` 65/68: die Prüfungen der HUD-Anzeige (Sterne, Pfeil am Rand) fallen je Lauf unterschiedlich aus, vermutlich Ablauf der
  Einblendung im Headless-Lauf; Anzeige nicht von Hand geprüft.
* **Das 5-Stunden-Limit des Kontos** wurde gegen 21:25 UTC erreicht (Antwort „resets 11:20pm UTC“): Alle laufenden Agenten brachen ab,
  danach gab es keine weiteren Stränge mehr.
* Nicht eingespielt: `ws/qa` (Szenen- und Monkey-Prüfung), `ws/stream2` (Streaming der Figuren), `ws/actions` (Ausrauben, Taschendiebstahl,
  Drive-by, Werfen). Zweige liegen nur lokal.
* Nur Zahlen, kein Gefühl: Die Spielgefühl-Werte (Wucht, Fahrphysik, Waffen) sind nur durch Prüfskripte belegt, nicht gespielt; echte Bildrate
  nicht gemessen (nur Software-Renderer).

### Letzter Prüflauf (23:45 UTC, nach den Zusammenführungen von gore und wanted)

Grün: check_arms 190/0, check_carjack 100/0, check_figures 76/0, check_hands 211/0, check_impact 81/0, check_missions 168/0, check_physics 41/0,
check_shops 219/0. **Je ein Fehler, nicht mehr untersucht:** `check_life` („Knoten nach zehn Wechseln unverändert“, Unterschied 29),
`check_riders` („Rad ist ein Stück weiter gerutscht“, 0,7 m), `check_stream` („am Tag brennt keine Laterne“, 18). `check_wanted` 3 Fehler (HUD).
`check_tram` lieferte im parallelen Lauf keine Zusammenfassung (Zeitgrenze unter Last), vorher 99/0.
Behoben in letzter Minute: veralteter Testmenü-Eintrag der Physik in `physics_cheats.gd` (Skriptfehler, wenn mehrere Spiele nacheinander starten).

### Nacharbeiten (Strang `fixes`, 19.12.2026, `godot/docs/fixes.md`)

Die fünf Prüffehler (wanted, life, riders, stream, tram) sind an der Ursache behoben, nicht durch Lockern: Anzeige der Fahndung folgt der Stufe
sofort und der Pfeil rechnet in der Größe der Zeichenfläche; die Knotenzählung des Straßenlebens zählt nur, was das Wetter anlegt;
rutschende Räder verlieren an der Wand nicht mehr bei jedem Bild die Hälfte; die Laternenprüfung legt das Wetter fest (Gewitterhimmel schaltet
Lampen absichtlich an); die Bahn-Prüfung wartet auf Ziele statt auf feste Bilderzahlen (headless 60 Bilder je Sekunde Echtzeit). Dazu: Schirme
gehören dem Straßenleben, F3 zeigt „Figuren n/90“ (im Spiel 53), Obergrenze `HAND_SUN_CAP` für das direkte Licht auf der Haut der Hände (gerechnet, nicht gesehen).
Neue Prüfung `tools/check_fixes.gd` (50, mit Randfällen des Prüfers).

