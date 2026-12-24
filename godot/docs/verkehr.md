# Straßenverkehr (Auftrag 54, Teil „traffic“)

Autos, Busse, Fahrräder und E-Roller fahren von allein durch den Kiez (1320 × 770 m, Südstadt vom Sachsenring bis zum Rhein, `karte.md`). Sie bleiben in
ihrer Spur, kommen am Kartenrand herein und gehen am Kartenrand hinaus, halten Vorfahrt, bleiben nie im Gleis oder mitten
in der Kreuzung stehen und bremsen für den Spieler, Passanten und die Stadtbahn. Der Spieler kann ein fahrendes Auto
nehmen („E  Auto nehmen“), der Fahrer steigt aus und ist sauer.

## Aufbau

```
tools/build_lanes.py        Python, einmal laufen lassen → data/lanes.json (Spuren, Bögen, Vorrang, Buslinien, Gleiszonen)
data/lanes.json             das Spurnetz (Godot-Koordinaten, x und z = −y der Daten), erzeugt, nicht von Hand ändern
scripts/life/traffic/
  traffic_balance.gd        alle Stellwerte (Dichte, Abstände, Zeiten, Maße, Lackfarben)
  traffic_net.gd            lädt das Netz in flache Felder; Wegsuche (route), Lage und Richtung auf einer Spur
  traffic_veh.gd            ein Fahrzeug der Rechnung (nur Daten)
  traffic_sim.gd            die Simulation: feste Schritte, reine Daten, kein Szenenbaum (auch ohne Spiel prüfbar)
  traffic_body.gd           Darstellung: AnimatableBody3D (Ebene 4) mit Detailstufen, Rädern, Lichtern, Fahrer auf dem Rad
  traffic_car_body.gd       dasselbe für Autos, dazu hijack()
  traffic_system.gd         das System: Takt, Körper verwalten, Hindernisse, Bahn, Zusammenstöße, Diebstahl, Klang
scripts/world_bounds.gd     sichtbarer Zaun mit Lücken an den Straßen und Gleisen (Kollisionswand bleibt dicht)
tools/build_traffic_audio.py  erzeugt assets/audio/traffic/ (Motorbrummen als Schleife, drei Hupen)
tools/check_traffic.gd      Prüfung ohne Bild (siehe unten)
```

`main.gd` hängt das System über `SYSTEMS` ein (`System_traffic`, `game.systems["traffic"]`). Start-Argumente:
`--traffic=0` schaltet den Verkehr aus, `--traffic_seed=7` ändert den Zufall (gleicher Seed = gleicher Verkehr, solange
der Spieler nicht eingreift). `--systems=traffic,tram` lädt nur einzelne Systeme.

### Spurnetz (`tools/build_lanes.py`)

Portiert aus dem Browser-Ableger (`src/game3d/life/lanes.ts`, `curves.ts`, `roadSpace.ts`, `clearance.ts`, `railZones.ts`):

* Jede Straße wird in Fahrspuren zerlegt, die mittig in der **freien** Fahrbahn liegen (Breite minus Parkstreifen). Geprüft
  wird gegen die echten parkenden Autos (`placement["cars"]`); die Ausgabe nennt die Zahl der Verstöße (soll 0 sein).
* Kreuzungen sind **Bögen** (`kind: "junction"`) mit weicher Krümmung (Auftrag 63, `tools/lane_curves.py`, siehe unten „Fahrweise“). Jeder Bogen kennt `conflicts` (Bögen, die sich
  kreuzen, im Maß eines Pkw), `conflicts_big` (dasselbe mit der Standfläche eines Busses, 12 m × 2,9 m), `yield_to`
  (wer Vorfahrt hat) und `prio` (Kreisel 10, Einfahrt in den Kreisel 1, sonst nach Straßenklasse).
* Vorrang: Kreisel vor Einfahrt, Hauptstraße vor Nebenstraße, sonst rechts vor links; Linksabbieger weicht dem Gegenverkehr.
  **Ampeln gibt es in der Godot-Welt nicht** (keine „signal“-Props), also baut das Netz auch keine.
* Je Spur ein Tempolimit entlang der Strecke (`limit`, aus der Krümmung), Haltelinie (`hold`), `bus_hold` (Busse halten
  weiter hinten, wo ihr langer Körper sonst fremde Bögen streifen würde), Gleiszonen (`zones`).
* Einfahrten (`sources`) und Ausfahrten (`sinks`) liegen am Kartenrand; vier Buslinien (31, 33, 36, 42; die Nummern sind erfunden) mit je einer
  Haltestelle (Ring, Bonner Straße, Ubierring) als Wege über Spuren.

Neu erzeugen: `python3 godot/tools/build_lanes.py` (deterministisch, gibt Zahlen aus). Danach `check_traffic.gd` laufen lassen.

### Simulation (`traffic_sim.gd`)

* Fester Schritt `STEP` = 1/25 s. Das System holt je Bild höchstens `MAX_FRAME_STEPS` Schritte nach und blendet zwischen dem
  vorigen und dem jetzigen Schritt über (`prev_pos`/`pos`), die Körper bewegen sich mit der Physik (60 Hz).
* Fahren: Abstandsmodell (Krauss) zum Vordermann, Kurventempo aus `limit`, Tempo nach Vorschrift der Spur, persönliches Tempo
  (`pace`).
* **Kreuzungen sind reservierte Bögen.** Wer an die Haltelinie kommt, fragt den Bogen an (`_try_grant`): er wird verweigert,
  wenn ein kreuzender Bogen belegt ist (mit Bus: die lange Standfläche), jemand Vorfahrt hat, hinter dem Bogen nicht das ganze
  Fahrzeug Platz hat (nie mitten in der Kreuzung stehen) oder ein wartendes Fahrzeug mit seinem Körper im Weg steht. Wer lange
  wartet, darf in eine knappere Lücke (`ROOM_PATIENCE`), damit sich kein Ring festfährt. Im Kreisel ist die Einfahrt begrenzt
  (`RING_FILL`).
* Letzte Sicherung: Vor jedem Schritt wird die neue Standfläche gegen alle anderen geprüft (`_move`); wer sich dabei einem
  anderen nähern würde, bleibt stehen. Daher entstehen keine Überlappungen, nur im schlimmsten Fall ein Stillstand, der nach
  `STUCK_REMOVE` Sekunden außer Sicht aufgelöst wird (das Fahrzeug verschwindet, wo es keiner sieht).
* **Gleise:** Vor jeder Gleiszone fragt das System `game.systems["tram"].blocked_in(point, radius, horizon)`; ist die Bahn
  da oder kommt sie, bleibt man davor stehen, auch zwischen zwei sich anschließenden Zonen. Ohne Bahn-System sind Zonen nur
  „nicht darauf stehen bleiben“ (hinter der Zone muss Platz für das ganze Fahrzeug sein).
* **Hindernisse:** `sim.obstacles` (Spieler zu Fuß, Spielerauto, Spieler auf Rad oder Roller, Passanten) bilden einen
  Korridor vor dem Fahrzeug; es bremst weich und hält mit Abstand. Blockiert der Spieler länger als `HORN_AFTER`, hupt es.
* **Leute vor dem Wagen** (Auftrag 66): Fahrer sehen Menschen bis `PED_RANGE` (100 m). Das muss weiter sein als `ImpactBalance.TRAFFIC_RANGE` (90 m), sonst fährt ein ferner Bus jemanden an, den er nicht kennt. Wer auf
  der Fahrbahn geht, zählt mit dem Weg seiner nächsten Sekunde (`PED_AHEAD`). Zuletzt fragt jeder Wagen, ob jemand vor der gezeichneten Nase steht (`_person_ahead`): Beim Ausscheren und in Buskurven liegt sie nicht auf der Spur.
* **Knapp vorbei:** Rührt sich jemand am Bordstein `SQUEEZE_AFTER` Sekunden nicht, rollt der Wagen mit 1,4 m/s und 12 cm Luft vorbei, statt für immer zu stehen. Fahrräder klingeln jetzt auch.
* Dichte nach Uhrzeit aus `TrafficBalance.DENSITY` (tags 18 bis 28 Autos, nachts 6 bis 10, 6 bis 10 Räder und Roller),
  Spawn am Rand (nie näher als `SPAWN_AWAY` am Spieler), Busse nach Fahrplan (`BUS_LINES` in `build_lanes.py`: Takt tags und nachts).

### Darstellung (`traffic_body.gd`)

* Ein `AnimatableBody3D` je Fahrzeug, Ebene 4, Maske 0, Gruppe `traffic_vehicles`, Eigenschaft `speed`, Box als Form.
* Autos: bis 30 m Karosserie mit einzelnen, drehenden Rädern (`CarModels.parts`), bis 75 m das zusammengebackene Modell,
  dahinter die grobe Stufe (`CarModels.far`). Lack je Fahrzeug über ein geteiltes Material je Farbe.
* Bus: begehbares Fahrzeug (`scripts/life/transit/transit_vehicle.gd`, siehe `bahn.md`, „Mitfahren“) mit grober Stufe. Rad und Roller: das `TwoWheeler`-Modell nur als Darstellung
  (ohne Kollision, nicht aufsteigbar), Fahrer aus `PersonLook.roll(seed)`; Fahrer und Lack stehen fest im Seed des Fahrzeugs.
* Bremslichter (rote Kästchen hinten) und Warnblinker (orange, blinkend) je Fahrzeug; Scheinwerfer und Rücklichter leuchten
  über die gemeinsamen Nachtmaterialien (`Mats.set_night`). **Keine** echten Lichter je Wagen (zu teuer).
* Motorbrummen: vier Spieler (`AudioStreamPlayer3D`, Bus „Effects“) folgen den nächsten Autos, Tonhöhe nach Tempo. Hupe:
  zwei Spieler, Pkw- und Bus-Hupe.

### Zusammenstöße und Diebstahl (`traffic_system.gd`)

* `TrafficCarBody.hijack() -> {model, paint, transform, velocity}`: nimmt das Auto aus dem Verkehr, der Fahrer steigt an der
  Fahrertür aus (neuer `Pedestrian` in `game.peds`). Ereignis `traffic_driver_out {driver, pos, model, …}` (mit dem System `carjack` entscheidet dieses, siehe `autoraub.md`; die folgende Regel gilt ohne). Der Fahrer geht auf den Dieb los
  (`DRIVER_ATTACK_SHARE`, über `driver.confront(player_pos, fights)`, wenn es die Methode gibt, sonst `temper`/`State.FIGHT`)
  oder flucht und rennt weg. Busse, Räder und Roller haben kein `hijack`.
* Die Körper der Autos, Busse und Einsatzwagen folgen dem gezeichneten Umriss, Radfahrer haben zwei schmale Kästen (Rad und Person). Ob ein Radfahrer getroffen ist, entscheidet
  `_touches_rider` mit demselben Umriss; die Tempi stehen in `ContactRules` (`docs/kontakt.md`).
* Rammt das Spielerauto ein Fahrzeug hart (`RAM_SPEED`), bleibt es mit Warnblinker stehen (`sim.wreck`) und der Fahrer steigt
  aus (`traffic_rammed`). Nach `WRECK_REMOVE` Sekunden außer Sicht verschwindet es.
* Wird der Spieler zu Fuß oder auf dem Rad von einem Fahrzeug über `HIT_SPEED` getroffen: `player.take_damage(amount, from_pos)`,
  das Fahrzeug steht (`traffic_hit_player`).

### Ereignisse, Gruppen, Abschnitt im Spielstand

| Name | Bedeutung |
|---|---|
| `traffic_driver_out` | Fahrer ist ausgestiegen: `{driver, pos, model, vehicle_id, seed, rammed, held, claimed, xf}`; setzt ein Zuhörer `claimed`, entscheidet er über das Verhalten (System `carjack`, `autoraub.md`) |
| `traffic_rammed` | Spielerauto hat Verkehr gerammt: `{vehicle_kind, speed}` |
| `traffic_hit_player` | Fahrzeug hat den Spieler getroffen: `{vehicle_kind, speed, damage}` |
| `traffic_honk` | ein Fahrzeug im Verkehr hupt: `{vehicle_kind}` |
| `horn` | irgendjemand hupt, auch der Spieler: `{pos, dir, hl, hw, speed, who: "player"/"traffic"/"bus", id}`; wer es selbst sendet, bekommt dieselbe Wirkung (Auftrag 63) |
| Gruppe `traffic_vehicles` | alle Körper (Ebene 4), Eigenschaft `speed` |
| Abschnitt `traffic` | nur Zähler (`driver_out`, `rammed`, `run_over`, `honks`); der Verkehr selbst ergibt sich neu |

### Weltrand

`WorldBounds.build_edge` lässt im **sichtbaren** Zaun Lücken (11 m für Straßen, 6,5 m für Gleise) an allen Stellen, an denen
Einfahrten, Ausfahrten und Gleisenden aus `data/lanes.json` den Rand erreichen, und stellt Leitkegel daneben
(`edge_gaps`, `GAP_ROAD`, `GAP_TRACK`). Die Kollisionswand (`RandWand`) bleibt lückenlos: Der Spieler läuft nicht hinaus.

## Stellwerte (alle in `traffic_balance.gd`)

| Wert | Standard | Wirkung |
|---|---|---|
| `STEP` | 1/25 s | Schritt der Rechnung |
| `DENSITY` | Tabelle | Stunde → Autos, Räder und Roller (tags 18–28, nachts 6–10) |
| `SPAWN_EVERY`, `SPAWN_CLEAR`, `SPAWN_AWAY` | 1,4 s, 14 m, 32 m | Neue Fahrzeuge am Rand |
| `ACCEL`, `BRAKE`, `COMFORT`, `MIN_GAP` | 2,2; 6; 3,2; 1,6 | Fahrverhalten |
| `YIELD_HORIZON`, `YIELD_PATIENCE` | 3,2 s; 5 s | Vorfahrt |
| `ROOM_PATIENCE` | 6 s | wer so lange wartet, darf in eine knappere Lücke |
| `RING_FILL` | 0,34 | Kreisel: Einfahrt nur bis zu diesem Füllgrad |
| `RAIL_RADIUS`, `RAIL_EXTRA_HORIZON` | 7 m, 1,5 s | Frage an das Bahn-System |
| `HORN_AFTER`, `HORN_EVERY` | 3 s, 4 s | Hupen, wenn der Spieler blockiert |
| `STUCK_REMOVE`, `STUCK_REMOVE_NEAR` | 40 s, 120 s | Festgefahrene herausnehmen (außer Sicht / in Sicht) |
| `WRECK_REMOVE` | 75 s | Unfallauto verschwindet (außer Sicht) |
| `DIMS`, `CAR_WEIGHTS`, `PAINTS` | Tabellen | Maße, Häufigkeit der Modelle, Lackfarben |

Im System (`traffic_system.gd`): `HIT_SPEED`, `HIT_DAMAGE_PER_MS`, `RAM_SPEED`, `DRIVER_ATTACK_SHARE`, `ENGINE_VOICES`.

## So geht es weiter

**Neue Buslinie:** In `tools/build_lanes.py` unter `BUS_LINES` einen Eintrag mit Nummer, Ziel, Halt (`BUS_STOPS`),
Takt `[tags, nachts]` und Versatz ergänzen, Skript laufen lassen. `check_traffic.gd` verlangt, dass jede Linie ihre
Haltestelle bedient.

**Neue Haltestelle:** `BUS_STOPS` (Lage und Richtung) ergänzen und einer Linie zuordnen. Die Haltestelle muss an einer Straße
liegen, die die Linie befährt.

**Neues Fahrzeugmodell (Auto):** Name in `CarModels.NAMES` (die GLB im Auftrag „Fahrzeuge“), Maße in `TrafficBalance.DIMS`
(halbe Länge, halbe Breite), Häufigkeit in `CAR_WEIGHTS`, Höhe in `TrafficBody.HEIGHTS`. Sonst nichts.

**Neue Fahrzeugart (z. B. Lieferwagen mit eigenem Verhalten):** Art in `TrafficSim._make_vehicle` anlegen (Maße, Beschleunigung,
Komfortbremsung), Körper in `TrafficSystem._sync_bodies` wählen, Darstellung in `TrafficBody.build`.

**Anderer Takt, mehr Verkehr:** `DENSITY` anheben; die Rechenzeit wächst etwa linear mit der Zahl der Fahrzeuge
(jetzt rund 0,5 ms je Bild im Mittel bei etwa 35 Fahrzeugen).

## Prüfung

```bash
export XDG_DATA_HOME=/tmp/godot-xdg-traffic
timeout 500 godot --headless --path godot --script tools/check_traffic.gd
```

Sie prüft: Netz geladen und verbunden (jede Einfahrt erreicht eine Ausfahrt, Buslinien hängen aneinander); zehn Minuten Verkehr
im Zeitraffer mit einer Bahn, die alle 45 s durchfährt (keine Überlappung, niemand länger als 60 s festgefahren, niemand länger
als 3 s im Gleis, mindestens 40 Fahrzeuge quer über die Karte, kein Kontakt mit parkenden Autos, jede Buslinie bedient ihren
Halt); Dichte tags und nachts; Bremsen vor einem Hindernis auf der Spur mit Abstand und Wiederanfahren; im Spiel (`--systems=traffic`):
Bus weg, Körper auf Ebene 4 in der Gruppe, `hijack()` mit vier Feldern, Auto danach weg, Ereignis, Fahrer in der Welt;
Rechenzeit je Simulationsschritt und je Bild.

Zum Fehlersuchen in der Simulation: ein kleines Skript, das `TrafficSim` direkt treibt (siehe `_run_day` in `check_traffic.gd`),
und die Zähler in `sim.stats` (`removed_stuck`, `blocked_by_check`, `refused`, `forced`, `max_stuck`, `max_rail_still`).

## Bekannte Grenzen

* **Gelegentlich verklemmt sich der Kreisel** (vor allem tagsüber mit vielen Bussen): Die Fahrzeuge warten, bis die
  Sicherung sie nach `STUCK_REMOVE` Sekunden außer Sicht herausnimmt. In den Prüfläufen kam das in einzelnen Seeds ein bis
  neun Mal in zehn Minuten vor, nie länger als 40 s sichtbar.
* Die Simulation ist eine Ebene: Fahrzeuge fahren nur auf dem Straßenboden (y = 0); Brücken, Rampen und Hänge gibt es nicht.
* Überholen, Spurwechsel, Parken und Ausparken, Einsatzfahrzeuge fehlen. Räder halten sich rechts in der Spur, überholen
  nicht und werden auch nicht überholt.
* Busse halten an einer Haltestelle je Linie; die Haltebucht ist keine eigene Spur.
* Scheinwerfer sind nur Leuchtflächen, keine Lichtkegel auf der Straße.
* Passanten bremsen den Verkehr nur, wenn sie in der Fahrspur stehen; Verkehr überfährt Passanten nicht, verletzt sie aber auch
  nicht (nur den Spieler).
* Die Rammprüfung benutzt die Standfläche des Spielerautos (`size`); an Ecken kann sie großzügig oder knapp ausfallen.
* Hupe und Motor sind synthetisiert (siehe `build_traffic_audio.py`); sie klingen einfach.
* Ungeprüft im Bild: Aussehen der Leitkegel an den Randlücken und der Fahrer auf dem Rad aus der Nähe.


## Busse: Bremsweg, Türen, Fahrgäste (Auftrag 56)

* **Bremsweg.** Jedes Fahrzeug hat eine größte Verzögerung (`TrafficVeh.brake`: Pkw `BRAKE` 7,5, Bus `BRAKE_BUS` 4,5 m/s²) und
  eine bequeme (`comfort`: Pkw `COMFORT` 2,6, Bus `BUS_COMFORT` 1,6). Solange das Tempo nur knapp über dem Sollwert liegt,
  bremst es höchstens mit `comfort × COMFORT_CAP` (Bus rund 2,2 m/s²); erst ein großer Rückstand (`URGENT_EXCESS`) ruft die volle
  Bremse. Die Vorausschau wächst mit dem Bremsweg (`stopping_distance()` + `OBSTACLE_PLAN_EXTRA`, mindestens `LOOK_AHEAD` bzw.
  `OBSTACLE_REACH`). Taucht ein Hindernis (Spieler, Passant) plötzlich im Korridor auf, vergeht die Reaktionszeit des Fahrers
  (`react`, 0,3 bis 0,8 s, fest aus dem Seed), bevor er bremst; bei kurzer Distanz reicht der Weg dann nicht mehr, und der
  Spieler wird getroffen (`impact`). Ein Bus bei 11 m/s braucht rund 50 m bis zum Stand. Die Bahn bremst mit 1 m/s² (`tram`).
* **Türen.** Drei Doppeltüren rechts, im Modell ausgeschnitten, mit eigenen Türblättern (`transit_leaf_bus`), die herausschwenken und
  zur Seite gleiten. `TrafficVeh.door_target()` ist 1, solange der Bus an der Haltestelle steht (`DOOR_OPEN_DELAY` nach dem Halt bis
  `DOOR_CLOSE_LEAD` vor der Abfahrt), `DOOR_TIME` für eine Bewegung. Wer in der Tür steht, hält sie auf (`ride_hold`, bis `BUS_HOLD_MAX`).
* **An den Bordstein.** Die Haltepunkte liegen auf der Fahrspur, der Gehweg ist oft über 2 m weg. `TrafficBusPax._measure_kerb`
  misst einmal je Haltestelle, wie weit der Bus nach rechts muss (Bordstein, geparkte Autos neben Anfahrt und Ausfahrt), und
  `TrafficSim._kerb` zieht ihn auf `BUS_KERB_RAMP` Metern weich hinüber und auf `BUS_KERB_OUT` zurück. Gemessen: Türen 0,12 bis
  0,51 m neben dem Gehweg.
* **Mitfahren:** wie in der Bahn (`bahn.md`). Am Ende der Linie wendet der Bus mit dem Spieler auf die Linie, die dort am nächsten
  beginnt. Ziele und Haltnamen auf den Anzeigen stehen erfunden in `transit_balance.gd` (`BUS_DESTS`), nicht in `lanes.json`.
* **Haltebucht.** `build_lanes.py` (`clear_bus_bays`, `BUS_BAY`) nimmt Parker neben Anfahrt und Halt weg; der Bus zieht bis 4,2 m
  (`BUS_KERB_MAX`) nach rechts. Am Bordstein zählt im Hindernis-Korridor nur `BUS_KERB_MARGIN`: Wer auf dem Gehweg wartet, hält ihn
  nicht auf.
* **Gleis und Haltelinie.** Liegt hinter einer Gleiszone gleich eine Haltelinie, fährt niemand ins Gleis, bevor die Kreuzung für ihn frei
  gegeben ist (`_zone_closed`, Schritt 3). Messhilfe: `tools/probe_rail.gd` (`-- --seed=3 --s=600 --hour=8.5`).
* **Fahrgäste** (`traffic_bus_pax.gd`, `System_traffic.bus_pax`): Kommt ein Bus an eine Haltestelle (`APPROACH` Meter davor),
  stellen sich 0 bis 3 Wartende an den Bordstein (nur nahe am Betrachter, `NEAR`). Bei offenen Türen steigen 0 bis 3
  Fahrgäste aus (erscheinen an der Tür, gehen als Passanten weiter) und die Wartenden gehen zur vorderen Tür und steigen ein (Aussteigende nehmen die vordere und die mittlere Tür)
  (durch die Tür an einen Platz, `transit_riders.gd`). Der Bus zählt seine Fahrgäste (`pax_aboard`, höchstens `CAPACITY`). Jede Figur hat eine
  Frist (`LIFE_MAX`); wer festhängt, verschwindet, nach Panik oder Treffer übernehmen die anderen Systeme. `--passengers=0`
  schaltet es ab.
* **Haltestelle lebt (zweite Welle).** Jede Haltestelle (aus den Haltepunkten der Buslinien, nahe Punkte zählen als eine, `SITE_MERGE`)
  hat eine feste Gruppe von 1 bis 3 Dauerwartenden (`TrafficBusPax.sites`, Zufall aus Haltestellen-Index und Durchgang), solange
  der Betrachter näher als `SITE_NEAR` (60 m) ist; ab `SITE_FAR` (90 m) werden sie entfernt, nach dem Einsteigen bleibt die
  Haltestelle `SITE_RESPAWN` leer. Sie sind normale `Pedestrian` (Modus `idle`): stehen am Bordstein, blicken zur Straße, nach
  einer Pause wieder Stehen/Telefon, nie Hinsetzen. Kommt der Bus, werden sie zu Einsteigenden (kein zusätzliches Würfeln, wenn
  welche da sind). Solange jemand zur Tür geht, wartet der Bus ab `BUS_HOLD_AT` Restzeit bis zu `BUS_HOLD_MAX` zusätzlich
  (`TrafficVeh.pax_hold`, zusammen rund 50 s). Schreck und Treffer übernehmen wie bei allen Passanten die anderen Systeme.
  `--passengers=0` schaltet auch die Dauerwartenden ab.
* **Prüfung:** `tools/check_buses.gd` (Bremsweg Bus und Pkw, Türen, Ein- und Aussteigen, keine hängende Figur);
  Bild: `tools/shot_bus.gd` (Türen zu, auf, Abfahrt; braucht xvfb und lavapipe).

## Löschfahrzeug (19.12.2026)

Das Löschfahrzeug (`TrafficBalance.EM_MODEL["fire"] = "firetruck"`) hat ein eigenes Modell statt des roten Kastenwagens: `tools/build_firetruck.py` baut es (seit Runde 2 mit den Bausteinen aus `car_kit.py`)
(hohes Fahrerhaus mit schräger Scheibe, Rollläden, Radkästen, Dachleiter, Dachkästen) nach `assets/vehicles/firetruck.glb` (Knoten `Body`, `Far`, `Wheel_*` wie bei den
anderen Fahrzeugen). `TrafficEmergency` setzt für dieses Modell keinen Seitenstreifen (`MODEL_HAS_STRIPE`) und hängt die Aufschrift höher (`LABEL_HEIGHT`); das Lichtbalken-Maß
kommt wie sonst aus `roof_of` (das Fahrerhaus ist der höchste Punkt). Maße: 7,5 m lang, 2,5 m breit, Fahrerhaus 3,0 m hoch; `DIMS` 3,95 × 1,26. Als Spielerauto 7,5 t, `power` 5400.
Bild: `tools/shot_firetruck.gd`.

## Neue Autos und Brand (Auftrag 56, Strang `autos`)

* Alle Modelle sind neu (`tools/build_cars.py`, Maße und Linien in `tools/car_specs.py`), dazu `kompakt` (tiefergelegter Kompaktsportler, 4,28 × 1,94 m)
  und `coupe` (Sportcoupé, 4,54 × 2,04 m). Maße für den Verkehr in `DIMS`, Häufigkeit in `CAR_WEIGHTS` (`traffic_balance.gd`).
* **Runde 2 (22.12.2026), alle Autos neu gezeichnet:** Blech ist eine glatte Flächenfunktion, Leuchten, Grill, Fugen und Radläufe sind Vielecke darin; die
  Normalen werden aus der Funktion gerechnet und stehen im Modell (`tools/car_kit.py`, `build_cars.py`, Räder `car_wheels.py`, Maße und Gesichter `car_specs.py`,
  Mannschaftswagen `build_teamvan.py`). Neu bauen: `python3 tools/build_cars.py [modell …] [--ziel=Ordner]`, danach `--import`. Knoten und Materialnamen sind geblieben.
  `paint.gdshader` nimmt die Normale des Modells; das Alpha der Vertex-Farbe sagt, wie heil das Blech ist (`CarDamage` senkt es an Beulen, dort gilt die
  Dreiecksfläche).
* **`minivan`** (Familien-Van, 4,80 m, Schiebetür mit Laufschiene, drei Sitzreihen, Dachreling): im Verkehr (`CAR_WEIGHTS`) und geparkt anstelle mancher
  Kombis und Limousinen (`CarModels.PARKED_RARE`). `van` ist weiter der Lieferwagen.
* **Motorrad** im Verkehr: `kind = "motorbike"`, `MOTORBIKE_SHARE` von 100 Zweirädern, fährt mittig im Tempo der Autos. `B.TWO_WHEELERS` nennt alle drei Arten.
* `burn_out(body)` nimmt ein Auto aus dem Verkehr und gibt seine Lage, Farbe und sein Tempo zurück; `evacuate(body, count, from)` lässt Fahrer und Fahrgäste
  aussteigen und von `from` weglaufen. Beides ruft nur `carfire` (`autobrand.md`). Wracks stehen in der Gruppe `road_obstacles`.

## Rettungsgasse und Verfolgung (Auftrag 56, Strang `verfolgung`)

- **Zivilverkehr** (`_em_prepass`, `_yield_to`, `_lat_aim`): Wer Blaulicht hinter oder vor sich hat, zieht nach rechts an den Rand und rollt langsam
  weiter, der Bus bis zur nächsten Lücke; danach geht es normal weiter. Gleiches gilt für den Spieler im geklauten Einsatzwagen (`sim.player_siren`).
- **Einsatzwagen** (`traffic_pursuit.gd`): Ein Seitenplan sucht Platz neben Stehenden, auch auf der Gegenspur, dem Gleis und dem Bordstein. Kommt er
  nicht durch, setzt er zurück, sucht einen neuen Weg oder die Besatzung steigt aus und läuft. Vor den Augen des Spielers verschwindet nichts.
  Der neue Weg endet am selben Einsatzort (`_other_way`; früher nahm er das Ende des ganzen Weges und fuhr bis zum Kartenrand) und ist höchstens
  `EM_DETOUR` länger. Prüfung `check_emergency -- --only=detour`.
- **Wer Platz macht und nicht überholt wird**, schleicht höchstens `EM_YIELD_PATIENCE`, fährt dann `EM_YIELD_RUN` normal voraus und versucht es wieder.
  Vorher kroch der ganze Zug minutenlang mit 1,3 m/s. Gemessen an 160 Fahrten eines Mannschaftswagens: alle kommen an, im Mittel 24 s, längstens 70 s.
- **Aussteigen im Gleisbereich:** Vor den Haltelinien am Platz durfte die Besatzung nie aussteigen; der Wagen stand dort zwei Minuten und verschwand
  (`STUCK_REMOVE_NEAR`). Nach zwei vergeblichen Runden steigen sie jetzt auch dort aus (`_may_leave`). Weit weg und ungesehen (mehr als 130 m, 25 s Stillstand)
  wird ein Wagen weiterhin entfernt, dafür schickt die Fahndung Ersatz.
- **Übernommene Wagen in Pfosten oder Bügeln** (`CarSpot.nudge` in `main.spawn_vehicle`): Der Verkehr kennt keine festen Dinge am Rand und parkt manchmal darin. Wer so
  einen Wagen klaut, hing obendrauf fest; jetzt rückt er höchstens 1,6 m ab, zuerst zur Fahrbahn. Offen: `check_poles --teil=verkehr` ist deshalb weiter rot.
- **Seitenlage:** `home_lat(v)` ist die Ruhelage in der Spur (Räder rechts, Busse nach `_kerb` an den Bordstein), `_lat_aim(v)` das Ziel mit Ausweichen.
- **Stehen gelassene Autos** des Spielers sind Hindernisse (`CAR_RANGE`), der Verkehr fährt vorbei.
- **Kreuzungen:** `EM_PATIENCE` und `EM_DEFER_STILL` verhindern, dass Streife und Querverkehr aufeinander warten.

## Fahrweise (Auftrag 63)

Rückmeldung nach dem Probespielen: eckige Kurven, Autos springen rechts auf die Spur, zu langsam in Kurven. Nachgestellt mit
`tools/check_driving.gd`, das jede Lage im Bild misst (`--seed=7`, `--messen` nur Zahlen, `--top=5` die schlimmsten Stellen):

| Pkw, 99,9 % aller Schritte | vorher | jetzt |
|---|---|---|
| Gierruck (Änderung der Drehgeschwindigkeit, rad/s²) | rund 32 | 4,3 bis 4,6 |
| Querbeschleunigung (m/s²) | rund 5,2 | rund 2,7 |
| Hinterachse rutscht seitlich weg (Schräglauf, 99 %) | 21 bis 23° | 0,9° |
| seitliche Sprünge über 4 cm je Schritt (drei Läufe) | 8, 0, 0 | 0, 0, 0 |
| Tempo beim Abbiegen (Mitte) | 12 km/h | 16 km/h |

* **Bögen** (`lane_curves.py`): Ausgleichsrechnung mit möglichst gleichmäßiger Krümmung, die Karosserie bleibt von Bordstein und parkenden
  Autos weg. Mehr als 3 bis 5 m Radius gibt es an vielen Ecken nicht, dafür sind die Straßen zu schmal. Fünf spitze Abzweige, an deren
  Ende ein Lieferwagen in einem Parker gestanden hätte, fallen weg (`drop_tight`).
* **Hinterachse** (`TrafficSim._roll`): Die Mitte folgt der Spur, die Hinterachse läuft nach. Im Stand dreht sich nichts mehr.
* **Seitlich** (`_shift`): Der Versatz zur Spurmitte hat eine eigene Geschwindigkeit mit Grenze (`LAT_SLOPE`, `LAT_ACCEL`). Der Sprung
  nach rechts kam vom Entklemmen, das Wagen um 15 cm auf einmal versetzte; jetzt sind es 1,2 cm je Schritt (`EASE_OFF`).
* **Tempo** (`TrafficNet.profile_at`): Aus der Querbeschleunigung (`LATERAL_ACCEL` 2,5) und dem Bremsweg ist je Spur ein Tempoprofil
  vorgerechnet (Bus, Auto, Einsatzwagen). Die Wagen bremsen spät und gleichmäßig und beschleunigen im Bogen schon wieder.
* **Reihum** (`_someone_waits_longer`): Wer an einer kreuzenden Linie länger als `TURN_PATIENCE` steht, kommt zuerst dran.

Grenzen: Klemmen sich mehrere Busse, löst das wie bisher erst das Aufräumen außer Sicht. In `check_chase` (`--only=stand`) steht eine Streife am
Stück bis zu 105 s (vorher bis 120 s, erlaubt sind 75), diese eine Prüfung war schon vorher rot.

## Hupe (Auftrag 63)

**B** hupt im eigenen Auto, auf dem Motorrad und dem Moped (auf dem Fahrrad klingelt dieselbe Taste), gehalten wiederholt es sich. `TrafficHorn`
(`traffic_horn.gd`) hört auf das Ereignis `horn` und wirkt bei Spieler, Verkehr und Bus gleich:

* Leute im Weg des Wagens zucken zusammen und gehen nach 0,1 bis 0,5 s zur näheren freien Seite, möglichst auf den Gehweg und nicht gegen
  ein parkendes Auto (`Pedestrian.make_way`), danach gehen sie weiter. Wer schon quert oder ein Ziel hat, geht schneller. Wer daneben
  steht, erschrickt nur; Beamte, Händler und Verkäufer bleiben stehen.
* Autos davor (`TrafficSim.hear_horn`) reagieren nach 0,3 bis 0,9 s: aufrücken, rechts halten, etwas schneller, früher in die Lücke,
  nach einem Schreck wieder losfahren. Wer dem Hupenden entgegen steht, setzt bis zu 3,5 m zurück. An einem Bus an der Haltestelle ändert es nichts.
* Beim Spieler schimpft manchmal jemand (`FeelLines.REMARKS["horn"]`, `FeelBalance.HORN_SCOLD`).

Prüfung `check_horn` (mit `-- --stumm` dieselben Szenen ohne Hupe: alle bleiben stehen). Bilder: `tools/film_traffic.gd`
(`--szene=kurve`, `--szene=hupe`).

## Fahrdienste (Auftrag 66)

Manche Autos sind „Rüber“ oder „Flitz“ (`TrafficVeh.hail`), halten am Rand (`hail_stop`, `HAIL_*`) und lassen Fahrgäste ein- und aussteigen: `fahrdienste.md`.

## Leute im Auto (Auftrag 67)

In jedem Auto des Verkehrs sitzt jemand, und man kann ihn treffen: durch die Scheibe mit vollem Schaden, durch Tür und Heck mit 60 %
(`Shot.THROUGH_METAL`). Das gilt auch für Taxis, Fahrdienste und Einsatzwagen. Der Bus hat eigene Figuren (`SeatedPerson`).

* **Wer** (`car_people.gd`, `TrafficVeh.people`): Ein Mensch ist eine Handvoll Kapseln im Raum des Wagens, keine Figur. Dieselben Kapseln trifft
  der Schuss und zeichnet die Scheibe (`autoglas.gdshader`, Uniform `cap_a`/`cap_b`), man trifft also genau das, was man sieht. Fahrer immer,
  Beifahrer in jedem vierten Auto, Fahrgast in jedem zweiten Taxi, beim Fahrdienst nach `RideHail.aboard`, in Einsatzwagen `TrafficVeh.crew`
  (gezeichnet höchstens vier). Aussehen und Farben kommen aus demselben Samen wie der Passant, der später aussteigt. Die Plätze misst
  `CarGlass` je Modell aus den Scheiben (`layout.seat`, `layout.rear`). Geparkte Autos und das Auto des Spielers sind leer.
* **Treffen** (`car_occupant.gd`): je Platz ein Knoten in der Gruppe `seated_people` für `BodyHit.cast`. Schlag und Stich kommen nur durch
  eine offene Scheibe (`TrafficCarBody.take_punch`), ein geworfenes Messer durch jede, an Blech prallt es ab. Ein Fahrgast, der sich gerade
  als echte Figur in der Tür dreht, ist über `SeatGhost` treffbar.
* **Glas** (`TrafficCarBody.glass_hit`, `glass_at`): Loch und Risse wie beim eigenen Auto, nach drei Schüssen fällt eine Seitenscheibe heraus.
  Blut innen an der Scheibe (`CarGlass.splash`) und Wunden gibt es nur mit Blut-Stufe über 0. Nimmt der Spieler das Auto, gehen Einschüsse
  und Blut mit (`info["glass"]`).
* **Tot**: Er sackt in gut einer halben Sekunde zusammen, je nach Schussrichtung aufs Lenkrad, zur Mitte oder gegen die Tür. Der Wagen rollt
  aus (`TrafficSim.let_roll`, `LIMP_*`), zieht dabei zur Seite, schleppt sich noch von Gleisen und Kreuzungen und bleibt liegen wie ein Unfall:
  Der Verkehr fährt vorbei, nach `WRECK_REMOVE` ist er außer Sicht weg. Mit E zieht man den Toten heraus und steigt ein, ohne dass der Autoraub
  anläuft.
* **Verletzt**: Er bremst voll, steigt mit seiner Wunde aus und rennt, Mitfahrer ebenso (`TrafficSystem.person_struck`, `_bail_out`). In
  Einsatzwagen steigt die Besatzung aus und wehrt sich (`crew_alarm`). Geht der Schuss nur ins Glas, gibt der Fahrer Gas.
* `TrafficVeh.vacant` = alle Lebenden sind draußen, `limp` = niemand lenkt mehr. Wer Fahrer aussteigen lässt, fragt vorher
  `TrafficSystem.driver_alive(v)`.

Grenzen: Die Leute sind einfache Formen (Kopf mit Gesicht, Nase und Haar, keine Finger). Ab rund 27 m sieht man nicht mehr hinein, treffbar sind
sie trotzdem. Brennt ein Auto mit einem Toten darin aus, liegt danach keine Leiche im Gerippe.

Prüfung `check_car_people` (`-- --nur=treffer|rollen|raub|flucht|polizei|gast|messer`), Bilder ohne Stadt `shot_car_people.gd`
(`--tot=seite --zeit=0.25,0.5,1.7`).

## Bus klauen und fahren (Auftrag 67)

**Alarm im Linienbus** (`traffic_bus_alarm.gd`, ein Knoten „Alarm“ je Buskörper). Auslöser: ein Treffer auf Fahrgast oder Fahrer, ein Schuss im Wagen
oder ein Loch in seinem Blech. Der Bus bremst, macht den Warnblinker an und öffnet die Türen, auch mitten auf der Strecke; alle Lebenden rennen hinaus
und fliehen draußen als gewöhnliche Passanten (`traffic_bus_pax.fled`, höchstens `MAX_FLED`).

| Fahrer | Was dann kommt |
|---|---|
| lebt | wartet `BUS_ALARM_WAIT` (25 s), schließt die Türen, fährt weiter; Tote bleiben an Bord |
| verletzt | hält an, steigt aus und flieht (`driver_state.gone`, `TrafficVeh.no_driver`) |
| tot | der Bus rollt mit `BUS_ROLL_OUT` aus, Türen auf, Zustand `wreck`; er wird geräumt, aber nie mit dem Spieler an Bord |

**Übernehmen.** Von draußen an der vorderen Tür des stehenden Busses: „E  Bus übernehmen“ ohne Fahrer, „E  Fahrer herausziehen“, wenn einer darin
sitzt (nur bei geschlossenen Türen oder mit der Waffe in der Hand, sonst ist E das gewöhnliche Einsteigen); ob er flieht oder sich wehrt, entscheidet
`carjack`. Vom Gang aus vorn: „E  Fahrer hinauswerfen“, danach „E  Bus übernehmen“. Beides endet in `TrafficSystem.take_bus(body)`, gemeldet wird
`vehicle_entered` mit `source: "traffic"` (Autodiebstahl wie bei jedem Auto).

**Der fahrbare Bus** (`bus_vehicle.gd`, Modell `bus_solo` in `CarModels.SPECS`) ist ein `Vehicle`. Gezeichnet wird das begehbare Fahrzeug aus dem
Verkehr: Es zieht mit Innenraum, Türen, Fahrgästen und Toten um. Karosserie und Glas kommen aus `body_mi` (`transit_vehicle.set_body`), deshalb sieht
man Beulen und zerschossene Scheiben (`bus_damage.gd`, `bus_glass.gd`, Shader `busglas`). Abfallen kann nichts.

- **O** öffnet und schließt die Türen, am Steuer und im Gang. Ab `DOOR_SHUT_SPEED` schließen sie von selbst.
- Aussteigen neben der vorderen Tür (`exit_spots`), wieder hinein mit E am Bus oder zu Fuß durch die offenen Türen und vorn „E  Ans Steuer“.
- Brennt der Bus oder stirbt der Heckmotor, nimmt `BurningBus` seine Stelle ein (`become_fire`), der Spieler steht dann draußen.
- Der Spielstand merkt sich Lage, Schaden, Scheiben und Türen. Wer tot darin lag, ist nach dem Laden weg.

Prüfung: `check_bus_drive` (`--fixed-fps 60`, `--nur=fahrgast,fahrer,raeumen,aussen,innen,fahren,folgen`), Bilder `shot_bus_drive.gd`.
