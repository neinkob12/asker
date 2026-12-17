# Auftrag 54: Godot – Leben auf der Straße und Spiel-Gerüst

Stand 16.12.2026. Das 3D-Spiel in Godot (`godot/`, Beschreibung `godot/README.md`) hat eine Welt, Passanten, Kunden, Hein, eine
Streife, Autos zum Fahren und Räder zum Aufsteigen. Es fehlt das Leben auf der Straße (nichts fährt von selbst), die Läden sind
nur Schilder mit ausgedachten Namen, und es gibt kein Gerüst für Missionen. Ziel des Spielers: ein Spiel, das sich anfühlt wie
„GTA in Köln“, und zuerst ein Aufbau, der sich ausbauen lässt.

Fünf Teile laufen gleichzeitig, je einer pro Sitzung. Damit sie sich nicht in die Quere kommen, gilt dieses Blatt.

## Entscheidungen des Spielers (16.12.2026)

- Karte bleibt 440 × 440 m (erst beleben, größer kommt später).
- Läden: echte Art an echter Lage, **Namen erfunden** (Markenrecht, und `HEIKEL` aus `docs/recherche/README.md`: keine echten
  Personen, Familien, Clubs, Labels). Nur Straßennamen und Wahrzeichen sind echt. Läden am Platz lassen sich betreten (Taste E an
  der Tür, kurze Blende, Innenraum mit Verkäufer und Theke).
- Gewalt: Fäuste **und Schusswaffen**, **mit Blut** (abschaltbar im Pause-Menü). Die Polizei schießt zurück.
- Missionen: Jetzt nur das **System** und eine Probe-Mission. Die echten Missionen überlegt der Spieler mit.
- Nicht in dieser Runde: Zeugen und Fahndungsstufen, Immobilien und Geldwäsche, größere Karte, Mitfahren in der Bahn.
- Das Browserspiel `src/game3d/` bleibt unangetastet. Es ist das Vorbild: Dort steht geprüfte Logik für Verkehr, Bahn, Bus und
  Läden (`src/game3d/README.md`, Abschnitte „Leben auf der Straße“, „Bahn und Bus“, „Läden von innen“).

## Arbeiten im Projekt

- Godot 4.8: `godot` liegt im Pfad (`/usr/local/bin/godot`). Nach dem Auschecken einmal `godot --headless --path godot --import`.
- **Eigener Speicherort je Teil**, sonst überschreiben sich gleichzeitig laufende Prüfungen den Spielstand (`user://`):
  vor jedem Godot-Aufruf `export XDG_DATA_HOME=/tmp/godot-xdg-<bereich>` (z. B. `/tmp/godot-xdg-traffic`).
- Neue Skripte bekommen beim Import eine `.gd.uid`-Datei: mit committen. Den Ordner `godot/.godot/` nie committen.
- Python-Werkzeuge in `godot/tools/` brauchen `numpy`, `shapely`, `mapbox-earcut` (installiert); weitere Pakete mit `pip install`.
- Koordinaten: Daten haben x nach Osten, y nach Norden. Godot: x gleich, **z = −y**, y ist die Höhe. `WorldBuilder.at(x, y, h)`
  rechnet um. Die Karte reicht von −220 bis +220 m; Gehwege liegen `WorldBuilder.CURB` über der Fahrbahn.
- Physik-Ebenen: 1 Welt, 2 Spieler, 4 Fahrzeuge, 8 Passanten, 16 Ragdoll-Knochen, 32 Gegenstände.
- Prüfen ohne Bild (immer mit `timeout`, sonst hängt ein Skript mit Fehler ewig):
  - `timeout 200 godot --headless --path godot --script tools/check_game.gd` → muss `135 Prüfungen, 0 Fehler` zeigen (oder mehr Prüfungen).
  - `timeout 200 godot --headless --path godot --script tools/check_systems.gd` → `24 Prüfungen, 0 Fehler`. Zugleich das Beispiel für alle Andockstellen.
  - `timeout 120 godot --headless --path godot --script tools/load_all.gd -d` → keine `WARNING`/`SCRIPT ERROR` außer den bekannten Meldungen beim Beenden.
  - Bekannt und harmlos beim Beenden ohne Bild: „Leaked instance dependency“, „ObjectDB instances were leaked“, „resources still in use“, „Pages in use“.
- Ein Bild kostet hier etwa 2,5 Minuten (Software-Renderer). **Höchstens drei Bilder je Teil**, erst am Ende:
  `export VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json; xvfb-run -a -s "-screen 0 960x540x24" godot --path godot --rendering-driver vulkan --resolution 960x540 -- --new --shot=/absoluter/pfad.png --hour=18.7 --frames=30 --pos=x,y,z --yaw=Grad`
  (`--systems=traffic,tram` lädt nur einzelne Systeme, `--systems=none` keines.) Bild danach mit dem Lese-Werkzeug ansehen.
- Sprache: Bezeichner Englisch, Kommentare und Texte im Spiel Deutsch. GDScript mit Tabs, getypt wie der Bestand.

## So dockt ein System an

`godot/scripts/main.gd` lädt in `_setup_game` (nach Welt, Spieler, Passanten, Büdchen, Kunden, Streife; **vor** dem Spielstand)
die Skripte aus `SYSTEMS`, wenn die Datei existiert, hängt sie als Kind `System_<kurzname>` ein und ruft `await setup(game)`:

| Kurzname | Datei | Teil |
| --- | --- | --- |
| `game` | `res://scripts/game/game_system.gd` | Gerüst: Missionen, Marker, Karte |
| `traffic` | `res://scripts/life/traffic/traffic_system.gd` | Verkehr: Autos, Busse, Räder, Roller |
| `tram` | `res://scripts/life/tram/tram_system.gd` | Stadtbahn |
| `shops` | `res://scripts/shops/shop_system.gd` | Läden: Lage, Türen, Innenräume |
| `crime` | `res://scripts/crime/crime_system.gd` | Waffen, Überfälle, Polizei |
| `soundtest` | `res://scripts/soundtest/sound_test_system.gd` | Klangprobe im Pausenmenü |
| `cheats` | `res://scripts/cheats/cheat_system.gd` | Testmenü im Pausenmenü: Geld, Ware, Waffen, Orte per Klick |

Ein System ist ein `extends Node` (oder `Node3D`) mit `func setup(game: Node) -> void`. Es bekommt `game` (die Hauptszene) und
liest daraus: `game.world` (`WorldBuilder`, `world.placement` = `data/placement.json`), `game.player`, `game.hud`, `game.menus`,
`game.peds`, `game.patrol`, `game.customers`, `game.day_night`, `game.kiosk`, `game.hein`, `game.vehicles`, `game.safety`,
`game.riding`, `game.args` (Argumente nach `--`), `game.systems` (die anderen Systeme, kann leer sein), `game.player_pos()`,
`game.player_mode()` (`""`, `"car"`, `"bike"`), `game.busy_scene`, `game.current_vehicle`.
**Jedes System muss allein laufen**: Fehlt ein anderes System (`game.systems.get("tram") == null`), läuft es ohne dessen Dienste.
Andere Systeme nie mit `load`/`preload`/Klassennamen ansprechen, nur über Ereignisse, Gruppen und `has_method`/`call`.

### Ereignisse (Autoload `Events`, `scripts/events.gd`)

`Events.on("name", callable)`, `Events.send("name", {…})`, `Events.count("name")` (für Prüfskripte). Liste:

| Ereignis | Daten | Sender |
| --- | --- | --- |
| `game_ready` | `{}` | Kern, nach dem Laden des Spielstands |
| `sale_made` | `total`, `grams`, `pos` | Kern |
| `punch_hit` | `target`, `dir`, `pos` | Kern |
| `vehicle_entered` | `vehicle`, `source` (`"parked"`, `"traffic"`, `"own"`), `first_time`, `info` | Kern |
| `vehicle_exited` | `vehicle`, `pos` | Kern |
| `marker_add` | `id`, `pos` (Vector3) **oder** `node` (Node3D), `label`, `kind` (`"mission"`, `"shop"`, `"police"`, `"info"`) | jeder; das Gerüst zeigt sie auf Karte und im Bild |
| `marker_remove` | `id` | jeder |
| `mission_started`, `mission_step`, `mission_finished` | `id`, dazu `step` bzw. `success` | Gerüst |
| `shop_entered`, `shop_left` | `shop` (Knoten) | Läden |
| `tram_arrived`, `tram_departed` | `track`, `pos` | Bahn |
| `traffic_driver_out` | `driver` (Pedestrian), `pos`, `model` | Verkehr, wenn der Spieler ein fahrendes Auto nimmt |
| `weapon_fired` | `pos`, `dir`, `weapon`, `by` (`"player"`, `"police"`) | Überfälle |
| `crime` | `kind` (`"shot"`, `"robbery"`, `"car_theft"`, `"assault"`, `"kill"`), `pos`, `severity` (0–100) | Überfälle |
| `robbery_started`, `robbery_finished` | `shop`, dazu `loot`, `success` | Überfälle |
| `alarm` | `pos`, `shop` | Überfälle |
| `cheats_collect` | `add` (Callable: Gruppe, Text, Aktion, bei „Alles holen“ dabei), `place` (Callable: Text, Vector3 oder Node3D) | Testmenü, beim Öffnen der Seite: Jedes System hängt dort seine Dinge ein (`godot/docs/testmenue.md`) |
| `cheat_teleported` | `label`, `pos` | Testmenü, nach dem Versetzen des Spielers |

Dazu die Signale von `GameState` (`died`, `revived`, `gave_up`, `arrested`, `new_game_started`, `changed`, `toast`).
Neue Ereignisse darf jeder Teil senden; sie stehen dann in seinem Bericht.

### Gruppen und Methoden (Absprachen zwischen den Teilen)

- **`traffic_vehicles`** (Verkehr): jedes fahrende Fahrzeug, Körper auf Ebene 4. Autos haben
  `hijack() -> Dictionary` (`{model, paint, transform, velocity}`; nimmt das Fahrzeug aus dem Verkehr, der Kern setzt ein
  fahrbares `Vehicle` an dieselbe Stelle). Busse haben kein `hijack`. Alle haben `speed: float` (m/s).
- **`trams`** (Bahn): jeder Zug, Körper auf Ebene 4, mit `speed: float`. Das System `tram` hat
  `blocked_in(point: Vector3, radius: float, horizon: float) -> bool` (steht oder kommt in `horizon` Sekunden ein Zug näher als
  `radius` an `point`?) und `tracks() -> Array` (je Gleis ein `PackedVector3Array` der Mittellinie in Godot-Koordinaten).
  Gleise für beide Teile: `placement["stops"]["wires"]` (je Gleis x, Höhe, z als Dreier, von Rand zu Rand, begradigt wie die Haltestelle).
- **`shops`** (Läden): je betretbarem Laden ein Knoten mit `shop_id: String`, `kind: String`, `title: String`,
  `door_pos: Vector3` (draußen vor der Tür), `counter_pos: Vector3` (Kasse im Innenraum), `clerk` (Pedestrian oder null),
  `is_open() -> bool`. Das System `shops` hat `current_shop() -> Node` (null, wenn der Spieler draußen ist),
  `shop_by_id(id) -> Node`, `all_shops() -> Array`. Verkäufer sind in der Gruppe **`clerks`** und tragen Meta `shop`.
- **`Pedestrian`** (gehört dem Teil Überfälle) bekommt zusätzlich: `confront(target_pos: Vector3, fight: bool)` (wütend auf
  jemanden losgehen oder schimpfend weglaufen), `threaten(from_pos: Vector3)` (bedroht: Hände hoch bzw. ducken),
  `take_shot(direction: Vector3, damage: float, shooter_pos: Vector3, hit_pos: Vector3)`. Andere Teile rufen das nur mit
  `if ped.has_method("confront")` und haben einen einfachen Ersatz mit dem, was es heute gibt (`take_hit`, `temper`, `state`).
- **Ansprechbar mit E**: ein Knoten (oder ein Elternteil bis vier Stufen) mit `interact_hint(player) -> String` und
  `interact(player)`, oder Meta `interactable` mit einem Objekt, das beide hat. Der Körper muss vom Blickstrahl des Spielers
  getroffen werden (Ebene 1 oder 8, siehe `Player._update_focus`). Beispiel in `tools/check_systems.gd`.

### Speichern

`GameState.register_section(id, save_cb, load_cb, reset_cb)`: `save_cb() -> Dictionary` (nur JSON-Werte), `load_cb(d)`,
`reset_cb()` bei „Neues Spiel“. Im `setup` anmelden; dann kommt der gespeicherte Stand beim Laden von selbst.
Abschnitts-Kennungen: `game`, `traffic`, `tram`, `shops`, `crime`.

### Tasten, Menüs, Anzeige

- Tasten: `Controls.add_key("aktion", KEY_X, "X  Erklärung")` (lehnt belegte Tasten ab und gibt false zurück),
  `Controls.add_mouse(…)`, `Controls.add_help("Zeile")`. Belegt: W A S D, Umschalt, Leertaste, E, Esc, F3, F5, F9, H, N, T, J,
  Enter, V, linke und rechte Maustaste. Vergeben für diese Runde: **M** große Karte und **Tab** Missionen (Gerüst),
  **Q** Waffe ziehen/wegstecken, **R** nachladen (Überfälle). `project.godot` fasst niemand an.
- Fenster: `game.menus.open_custom(kind, content, width, anchor)` (hält das Spiel an, Esc schließt), `game.menus.button(text, cb)`,
  `game.menus.add_pause_toggle("Blut", getter, setter)`.
  Eine eigene Seite im Pausenmenü (Knopf, Überschrift, Inhalt, „Zurück“): `game.menus.add_pause_page("Klangprobe", builder)`;
  `builder` liefert ein `Control`. Das Spiel ist dort angehalten: Was abspielen soll, braucht `PROCESS_MODE_ALWAYS`.
- Anzeige: `game.hud.toast(text, kind)` (`"gain"`, `"loss"`, `"info"`, `"warn"`), `game.hud.fade_to(alpha, sekunden, text)`.
  Eigene Anzeigen sind eigene `CanvasLayer`-Knoten im Glas-Look (`Glass.panel`, `Glass.label`, `Glass.bar`). Feste Plätze:
  oben links Missions-Ziele (Gerüst), oben rechts Minikarte (Gerüst), oben Mitte Uhr und Tipp (Bestand), unten links Geld, Ware,
  Gesundheit (Bestand), unten rechts Ort und Aufmerksamkeit (Bestand), **darüber** Waffe und Munition (Überfälle),
  unten Mitte Hinweis (Bestand), darüber Balken für laufende Aktionen (Überfälle).

## Wem welche Dateien gehören

Jeder Teil ändert nur seine Dateien. Alles andere wird gelesen, nicht geändert.

| Teil | Besitz |
| --- | --- |
| Kern (Hauptsitzung) | `scripts/main.gd`, `game_state.gd`, `events.gd`, `controls.gd`, `menus.gd`, `balance.gd`, `project.godot`, `README.md`, `tools/check_game.gd`, `tools/check_systems.gd` |
| Gerüst | `scripts/game/**`, `scripts/hud.gd`, `docs/missionen.md`, `tools/check_missions.gd`, optional `tools/build_map.py`, `assets/ui/**` |
| Verkehr | `scripts/life/traffic/**`, `scripts/world_bounds.gd`, `tools/build_lanes.py`, `data/lanes.json`, `tools/check_traffic.gd`, `docs/verkehr.md` |
| Bahn | `scripts/life/tram/**`, `tools/build_tram.py`, `data/tram.json`, `tools/check_tram.gd`, `docs/bahn.md` |
| Läden | `scripts/shops/**`, `scripts/shopfront.gd`, `scripts/world_builder.gd`, `tools/build_world.py`, `tools/shopfront.py`, `tools/facade_geo.py`, `tools/fetch_places.py`, `tools/build_shops.py`, `data/shops.json`, `data/placement.json` und alles, was `build_world.py` schreibt, `tools/check_shops.gd`, `docs/laeden.md`, `docs/recherche/laeden-chlodwigplatz.md` (im Hauptordner `docs/`) |
| Überfälle | `scripts/crime/**`, `scripts/weapons/**`, `scripts/player.gd`, `scripts/hands.gd`, `scripts/patrol.gd`, `scripts/pedestrian.gd`, `scripts/ragdoll.gd`, `tools/check_crime.gd`, `docs/ueberfaelle.md` |

(Pfade ohne Angabe liegen unter `godot/`.) `scripts/sfx.gd` und `tools/build_audio.py` ändert niemand: Vorhandene Klänge
spielt man mit `Sfx.play(name)` bzw. `Sfx.play_at(name, ort)`. Neue Klänge erzeugt jeder Teil mit einem eigenen kleinen Skript
(`tools/build_<bereich>_audio.py`, Vorbild `tools/build_audio.py`) nach `assets/audio/<bereich>/` und spielt sie über eigene
`AudioStreamPlayer3D`-Knoten auf den Tonkanälen, die `sfx.gd` anlegt (Namen dort in `_setup_buses`).

## Regeln für alle

1. Eigene Stellwerte in eigener Datei (`scripts/<bereich>/…_balance.gd` o. ä.), nicht in `balance.gd`.
2. Braucht ein Teil eine Änderung in einer fremden Datei: **nicht ändern**, im Bericht unter „Wünsche an den Kern“ aufschreiben
   (Datei, Stelle, was, warum) und bis dahin mit einem eigenen Knoten drum herum arbeiten.
3. Kein `Math`-Zufall ohne Samen dort, wo ein Prüfskript es nachstellen muss: eigener `RandomNumberGenerator` mit festem Samen.
4. Leistung: Das Spiel zielt auf 60 Bilder am Gaming-PC. Jedes System bleibt im Mittel unter 1,5 ms je Bild; viele gleiche
   Dinge als `MultiMesh` oder mit geteilten Meshes und Materialien, Logik in festen Schritten statt in jedem Bild.
5. Eigenes Prüfskript `tools/check_<bereich>.gd` nach dem Muster von `tools/check_systems.gd` (zählt Prüfungen, endet immer
   mit `quit()`, auch im Fehlerfall). Es muss ohne die anderen vier Systeme grün sein.
6. Eigene Beschreibung in `godot/docs/<bereich>.md` (was es gibt, wie man es erweitert, Stellwerte, bekannte Grenzen).
7. Am Ende im eigenen Arbeitsbaum **lokal committen** (deutsche Nachricht), nicht pushen, keinen Pull Request öffnen.
8. Abschlussbericht: was fertig ist, was nicht, Ergebnis der Prüfungen im Wortlaut, neue Ereignisse/Gruppen/Methoden,
   „Wünsche an den Kern“, offene Fragen an den Spieler. Ehrlich: Was nicht geprüft ist, steht als ungeprüft da.
