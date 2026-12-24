# Zweiradfahrer (Auftrag 55, Strang „riders“)

Rad- und Rollerfahrer im Verkehr sind keine Kulisse mehr: Man kann sie vom Rad holen, schlagen und erschießen, das Auto des
Spielers wirft sie ab. Das Rad bleibt danach als echtes Physikobjekt liegen und lässt sich wieder aufheben; der Fahrer fällt
als Ragdoll, steht auf und reagiert. Ein Auto, das den Spieler auf dem Rad trifft, wirft ihn ab.

## Bedienung

| Was | Wie | Folge |
| --- | --- | --- |
| Vom Rad holen | in seine Richtung stehen (bis 3,8 m), **E** („E  Runterziehen“) | Fahrer fällt, Rad rutscht und kippt; Verbrechen `assault` |
| Schlagen | linke Maustaste auf den Fahrer | 70 % werfen ihn ab (`PUNCH_KNOCKDOWN_CHANCE`), sonst wackelt er und wird langsamer |
| Erschießen | Pistole auf den Fahrer | Kopf ×2,6, Rumpf ×1, Rad unten: fällt zu 80 %, kaum Schaden; Blut wie bei Passanten; Tod = Verbrechen `kill` |
| Rammen | Spielerauto trifft ein Zweirad (ab `RAM_SPEED` des Verkehrs) | Fahrer fliegt mit dem Schwung des Autos; ab 16 m/s Annäherung tot |
| Aufheben | zu einer liegenden Maschine gehen, **E** („E  Moped aufheben“) | hinhocken, greifen, hochdrücken, aufsteigen; siehe „Aufheben“ |
| Selbst vom Auto getroffen | auf dem Rad, ein Auto rammt (ab 4 m/s) | Spieler fliegt wie ein Fußgänger, liegt, steht auf (`impact.md`, „Der Spieler fliegt“) |
| Wheelie | **Strg** halten, Gas dosieren, A und D | siehe unten |

Testmenü (F2), Gruppe „Zweiräder“: „Radfahrer vor dir erzeugen“, „Roller-Fahrer vor dir erzeugen“, „Nächsten Fahrer vom Rad werfen“
und der Ort „Zum nächsten Radfahrer“. Start ohne das System: `-- --riders=0` oder `-- --systems=…` ohne `riders`.

Abgestellte Räder, E-Roller, Mopeds und Motorräder klauen („E  … klauen“, Auftrag 63): `docs/hindernisse.md`.

## Motorrad und neue Modelle (22.12.2026)

* **Motorrad** (`TwoWheeler`, Art `motorbike`): bis 115 km/h, Umschalt zieht stärker, legt sich tief in die Kurve, kein Treten, keine Gänge zum Schalten. Bis zu drei stehen
  nahe den Rädern am Start (`Riding.MOTORBIKES`, nur wo Platz ist), im Verkehr fahren einige mit (`TrafficBalance.MOTORBIKE_SHARE`), dort wie Rad und Roller abzuwerfen.
  Ton: die Motorschleife der Autos mit gedachten Gängen (`Riding._motor_loop`). Testmenü, „Zweiräder“: „Motorrad vor dich stellen“, „Motorradfahrer vor dir erzeugen“.
* **Modelle:** `python3 tools/build_motorbike.py` und `python3 tools/build_two_wheelers.py` (Fahrrad, E-Roller), gemeinsame Teile in `tools/bike_kit.py`; danach `--import`.
  Achsen, Lenkachse, Griffe, Rasten und Sitz stehen auch in `TwoWheeler.SPECS`: beides zusammen ändern. `export_two_wheelers.py` ist überholt.
* **Lack:** Material `paint`, Farbe über `setup(kind, color)`; der Spielstand merkt sie sich (`paint`). Ältere Stände ohne Lackfarbe behalten die Motorräder am Start.

## Handbremse: Drift und Burnout (Auftrag 65)

**Leertaste** auf dem Zweirad blockiert das Hinterrad (im Auto die Handbremse, zu Fuß springen und klettern; die drei schließen sich aus).

| Art | Was passiert |
| --- | --- |
| Motorrad | Das Heck bricht aus: bis 46° bei vollem Lenker, 57° mit Gas. Gas hält den Drift am Leben, ohne Gas bremst er stark. Gegenlenken schwenkt das Heck um, Loslassen fängt es in 0,8 s (mit Gas in rund 1,2 s). Im Stand mit W: Burnout, mit A oder D dreht es sich im Kreis |
| Moped | dasselbe schwächer (rund 28°) |
| Fahrrad | das Hinterrad blockiert, kurze Bremsspur, das Heck kommt nur leicht |
| E-Roller | bremst nur |

* **Rechnung:** `scripts/riders/bike_drift.gd` (`BikeDrift`, Werte je Art in `KINDS`). Der Winkel zwischen Nase und Weg ist eine gedämpfte Feder, der Lenker gibt ihr Ziel vor; der
  Weg biegt sich zur Nase hin. `TwoWheeler.travel_dir()` ist die Fahrtrichtung (im Drift nicht die Nase). Bei 30, 60 und 144 Schritten je Sekunde gleich.
* **Sturz** nur bei Übertreibung: voller Lenker **und** Vollgas länger als `GREED_AFTER`; der Winkel wächst dann sichtbar weiter, nach rund 2,7 s liegt man (`fall`). Lenker auf rettet.
* **Bild:** Vorderrad zeigt in Fahrtrichtung (Lenker gegen die Kurve), der innere Fuß geht von der Raste zum Boden (`_animate_foot`), beim Burnout stehen beide Füße.
* **Spur, Rauch, Quietschen:** `scripts/skid_fx.gd` (`SkidFx`, liegt an `Riding`). `mark(Ort, Breite, Stärke)` nimmt jeden Reifen, das Auto nutzt es noch nicht. Ton aus `build_wreck_audio.py` (`skid_loop`).
* KI-Fahrer setzen `input_hand` nie und fahren wie vorher.
* **Prüfen:** `tools/check_drift.gd` (ohne Stadt, gut eine Minute; `-- --spiel=1` im ganzen Spiel mit echten Tasten), ansehen mit `tools/film_drift.gd`.

## Auf dem Hinterrad (Auftrag 66)

**Strg halten** hebt das Vorderrad, Gas zieht höher, Loslassen oder Bremsen holt es herunter, **A und D** halten die Balance zur Seite. Beim ersten Mal steht ein Hinweis da.

| Art | Gefühl |
| --- | --- |
| Fahrrad | braucht Schwung und Treten, oben gutmütig. Kurzer Tipp auf Strg: kleiner Hüpfer (0,3 m, reicht für den Bordstein) |
| E-Roller | kurz und kippelig, steigt leicht, rutscht schnell weg |
| Moped | wie das Motorrad, schwächer |
| Motorrad | steigt fast allein mit dem Gas, schwer und träge |

* **Stürze:** Vollgas halten kippt nach 1,3 bis 1,6 s nach hinten, freihändig rutscht man nach 2,5 bis 7 s zur Seite. Dann fliegt man wie bei jedem Sturz, mit Schaden.
* **Stoppie:** Strg und S bei Tempo hebt das Hinterrad; zu lange geht es über den Lenker.
* **Lenkung und Halt** sind auf einem Rad kleiner, hartes Aufsetzen lässt die Maschine schlingern. Drift und Burnout (Leertaste) laufen nur mit beiden Rädern am Boden.
* **Rechnung:** `scripts/riders/bike_wheelie.gd` (Werte je Art in `KINDS`, feste kleine Schritte: 30 bis 144 Hz gleich). Gedreht wird um die Hinterachse (`TwoWheeler._pose_model`).
* **Anzeige und Bestwerte:** `wheelie_show.gd`, `ui/hud_wheelie.gd` (Zeit, Strecke, Winkel mit Marke des Gleichgewichts), je Art im Spielstand (`wheelie`).
* **Prüfen:** `tools/check_wheelie.gd`, ansehen mit `tools/film_wheelie.gd` (`--art=`, `--was=gut|sturz|stoppie|seite`, `--sicht=spiel|seite`).

## Tempo und Akku (Auftrag 66)

| Art | Spitze, nur mit W | bei 5 % Steigung |
| --- | --- | --- |
| Fahrrad | 25,0 km/h (24,5 nach 6,2 s) | 25,0 |
| E-Roller | 21,0 km/h | 21,0 |
| Moped | 44,9 km/h | 44,9 |
| Motorrad | 114,7 km/h | 114,7 |

* **Gänge:** Wer aufs Fahrrad steigt, fährt mit Automatik (`auto_gear`); vorher blieb es im dritten Gang bei 19 km/h hängen. Wer selbst schaltet (C und X, Mausrad), behält seinen Gang bis zum nächsten Aufsteigen.
* **Akku:** Jeder E-Roller hat eine feste Ladung aus seinem Standort (20 bis 95 %, `BATTERY_START`), voll reicht er 2,6 km (`BATTERY_RANGE`). Unter 15 % wird er langsamer, leer rollt er aus. Danach
  schiebt ihn nur noch der Fuß mit 4 km/h. Anzeige links neben dem Tacho, zwei Meldungen (fast leer, leer), Ladung im Spielstand (`charge`). Aufladen gibt es nicht: anderen Roller nehmen.

## Aufheben (Auftrag 66)

Eine liegende Maschine besteigt man nicht mehr direkt. `scripts/riders/bike_lift.gd` (`BikeLift`, Kind von `Riding`) führt den Spieler: Er tritt an die Seite mit Lenker und Sattel (von hinten geht er
herum), hockt sich hin, greift (Hände über `Hands.pin`), drückt sie hoch und steigt auf.

* **E-Roller mit einer Hand:** Liegend ragt ein Lenkerende nach oben, dort fasst er zu (`_one_hand`), zieht den Roller im Bogen hoch, dreht sich dabei mit (`_turned`) und steht am Ende neben dem
  Trittbrett hinter dem Lenker, bereit zum Aufsteigen. Liegt er andersherum, ist es die linke Hand. Die Hand bleibt die ganze Zeit an derselben Stelle des Griffs.
* **Dauer** mit Hinhocken, ohne den Weg dorthin: E-Roller 1,4 s, Fahrrad 1,5 s, Moped 2,1 s, Motorrad 2,9 s (`KINDS`). Moped und Motorrad sacken unterwegs einmal nach.
* **Abbruch** mit S oder durch einen Treffer: Sie fällt zurück. Eine gezogene Waffe kommt vorher weg. Wen man eben vom Rad geholt hat, der schlägt zurück: erst wehren, dann aufheben. Ist an der Seite kein Platz (Wand), hebt er sie von da auf, wo er steht, ohne sichtbare Hände.
* **Gilt überall von selbst:** `Riding._take` ist der einzige Weg zum Aufsteigen mit E, auch für abgestellte und gestürzte Maschinen. `Riding.mount` (Prüfungen, Spielstand, Testmenü) steigt weiter sofort auf.
* **Prüfen:** `tools/check_bikes.gd` (`--teil=tempo|akku|sturz|leute|heben`, auch bei 30 und 45 Bildern), messen `measure_bikes.gd`, ansehen `film_lift.gd` und `film_crash.gd`.

## Ausführungen des Fahrrads

Abgestellte Räder behalten beim Klauen ihr Aussehen (Rückmeldung des Spielers): `TwoWheeler.LOOKS` mit `korb` (Drahtkorb), `weide` (Weidenkorb), `miet` (weiß, rote Kiste,
rote Schutzbleche) und `sport` (ohne Bleche und Gepäckträger). Im Modell haben sie eigenen Rahmen und eigene Gabel (Wurzel `bike_<look>`), Räder und Kurbel kommen von `bike`.
Welches abgestellte Rad welche Ausführung ist, steht in `FindsChunks.TWO`. Sie fahren auch im Verkehr (`TrafficBody.BIKE_LOOKS`), der Spielstand merkt sie sich (`look`).
Bild: `tools/shot_bikes.gd`. **Eine neue Art abgestelltes Rad braucht hier immer auch ihr fahrbares Gegenstück.**

## Aufbau

```
scripts/riders/riders_balance.gd   alle Stellwerte (Schalter ENABLED, PUNCH_ON, SHOT_ON, RAM_ON, PLAYER_THROWN_ON)
scripts/riders/riders_system.gd    das System: Fragen des Verkehrs (hint_for, pull_rider, punch_rider, shoot_rider), knock_off, Takt, Aufräumen
scripts/riders/fallen_bike.gd      das Rad ohne Fahrer als RigidBody3D
tools/check_riders.gd              Prüfung mit Zahlen (ohne Bild)
```

Eingriffe in andere Dateien (klein, örtlich, alle mit „Auftrag 55“ kommentiert):

* `traffic_body.gd`: `has_rider`, `take_two`, `interact_hint`/`interact` (E), `take_punch`, `take_shot`; fragen die Gruppe `riders_handler`.
  Fehlt das System, sind sie leer: kein Hinweis, Schläge und Schüsse gehen wie vorher an das Fahrzeug.
* `traffic_system.gd`: `detach_two_wheeler(body, reason)` nimmt das Fahrzeug sauber aus der Rechnung (Reservierungen, Körper, Zuordnung);
  Gruppe `road_obstacles` (Dinge mit `obstacle_info()`) wird in `_refresh_obstacles` zu Hindernissen für Autos; `_check_rams` fragt bei
  Zweirädern das Ereignis `rider_rammed`; `_check_contacts` ruft `riding.throw_rider`, wenn der Spieler auf dem Rad getroffen wird.
* `traffic_sim.gd`: `spawn_at(kind, pos, dir, speed)` setzt ein Fahrzeug auf die nächste Spur (Prüfskripte, Testmenü).
* `two_wheeler.gd`: `skid` (rutscht ohne Fahrer aus, Räder drehen), `lay_down`, `clear_rider`, `obstacle_info`, Gruppe `road_obstacles`, solange es liegt.
* `riding.gd`: `adopt` (nimmt ein Rad aus dem Verkehr auf), `release`, `throw_rider`; `_on_crashed` lässt das Rad weiterrutschen.
* `player.gd` (`_resolve_punch`) und `weapons/shot.gd` (`apply`): ein Körper mit `take_punch` bzw. `take_shot` bekommt Schlag und Schuss.
* `main.gd`: eine Zeile in `SYSTEMS`.

## Ablauf eines Abwurfs (`RidersSystem.knock_off`)

1. Lage, Tempo und Seed des Fahrzeugs merken; das Modell (`TwoWheeler`) mit `TrafficBody.take_two()` herausnehmen.
2. `TrafficSystem.detach_two_wheeler`: Fahrzeug aus `TrafficSim` (`remove_vehicle`, Reservierungen weg), Eintrag aus `bodies`, leerer Körper wird freigegeben.
3. `FallenBike` (RigidBody3D, Ebene 32, Gruppen `physprops`, `road_obstacles`) übernimmt das Modell: Form = dünne hohe Platte (Rahmen und Räder)
   plus Lenker und Sattel oben, Reibung 0,85, Dämpfung `BIKE_*`. Es startet mit 80 % des Tempos, einer Drehung zur Seite und dem Stoß.
   Die Räder drehen noch kurz (`WHEEL_SPIN_DECAY`). Autos halten vor ihm (Hindernis). Es stößt nur an die Welt (Maske 1): Der Fahrer
   (Ragdoll-Knochen) sitzt beim Abwurf noch auf dem Rad, und Autos des Verkehrs sind bewegte Körper ohne Masse, die es sonst wie
   ein Schneepflug vor sich herschieben würden; Geschwindigkeit und Drehung sind zusätzlich begrenzt (`MAX_SPEED`, `MAX_SPIN`).
4. Der Fahrer wird ein `Pedestrian` mit dem Aussehen des Fahrers (gleicher Seed), `health` = 55 minus Schaden und Sturz; zwei Physikbilder
   später beginnt die Ragdoll mit dem Schwung des Rades (`LAUNCH_KEEP_SPEED`) und dem Stoß. Tot (`kill`): bleibt liegen. Schwer verletzt
   (`stay_down`): bleibt liegen. Sonst steht er auf (`can_get_up_always`).
5. Liegt das Rad ruhig (0,7 s unter 0,12 m/s) oder ist es 9 s unterwegs, wird es ein ganz normales `TwoWheeler` auf der Seite
   (`Riding.adopt`, `lay_down`): aufsteigbar, ohne Fahrer. Der Starrkörper verschwindet; der Wechsel springt nicht (gleiche Neigung 1,35 rad).
   Ein liegendes Rad hat nur noch die flache Kapsel am Boden (die stehende Kapsel des Fahrers ist aus), sonst finge sie Schüsse, Fäuste und
   Schritte in 1,25 m Höhe ab.
6. Nach dem Aufstehen würfelt der Fahrer (fester Samen `SEED`): flieht 50 %, pöbelt 25 % (4,5 s, dann flieht er), ruft die Polizei 13 %
   (5 s am Telefon, dann `crime` `assault` mit `witness`), geht auf den Spieler los 12 % (geschlagene 32 %).
7. Aufräumen: Räder nach 50 s, wenn der Spieler weiter als 14 m weg ist (oder weiter als 80 m); Fahrer nach der Flucht; Tote nach 40 s
   außer Sicht; wer weiter als 80 m vom Spieler weg ist, geht in jeder Phase. Höchstens 8 Fahrer und 8 Räder zugleich.

## Ereignisse

| Ereignis | Daten | Sender |
| --- | --- | --- |
| `rider_rammed` | `body`, `velocity`, `speed`, `handled` (Antwort) | Verkehr, wenn das Spielerauto ein Zweirad rammt |
| `rider_knocked_off` | `rider` (Pedestrian), `bike` (FallenBike), `cause` (`pull`, `punch`, `shot`, `ram`, `test`), `dead`, `pos` | riders |
| `rider_bike_landed` | `bike` (TwoWheeler), `pos` | riders, wenn das Rad liegt und aufsteigbar ist |
| `player_thrown_from_bike` | `pos`, `speed` | Riding, wenn ein Auto den Spieler abwirft |
| `crime` | `assault` beim Ziehen und Schlagen und beim Anruf des Fahrers; `kill` durch die Waffe | riders, Waffe |

Spielstand: Abschnitt `riders` mit den Zählern (`pulled`, `punched`, `shot`, `killed`, `rammed`, `stood_up`, `bikes_down`, `bikes_landed`).

## Stellwerte (`riders_balance.gd`)

Alle Zahlen stehen dort mit Kommentar: Reichweite zum Ziehen (3,4 m), Schlagwirkung, Trefferzonen (Kopf ab 1,38 m, Rad unter 0,85 m),
Sturzschaden (1,6 je m/s, höchstens 22), Masse und Dämpfung des Rades, Wartezeit bis „liegt“, Reaktionsanteile, Aufräumzeiten,
Wurf des Spielers (rechnet seit Auftrag 66 `impact`). Jede Neuerung hat einen Schalter; `ENABLED := false` schaltet das ganze System ab.

## Prüfen

`godot --headless --path godot --script tools/check_riders.gd` (Spiel mit `--systems=traffic,crime,riders,cheats`): Hinweis und Fokus, Ziehen
(Verkehrsrechnung ohne Fahrzeug, Körper, Starrkörper, Ragdoll), Rutschen und Liegenbleiben, Rad aufsteigbar, Fahrer steht auf und reagiert,
Reichweite, Schläge, Kopf-, Rumpf- und Radtreffer, zwei Tote mit `kill`, Rammen, Spieler vom Auto abgeworfen (Rutschweg), Testmenü,
Physik von zehn Abwürfen (Liegezeit, Höhe, Lage), Aufräumen ohne hängende Verweise. Endet mit `N Prüfungen, M Fehler`.
Randfälle (Prüfer-Runde): derselbe Fahrer zweimal abgeworfen, Schlag und Schuss auf den leeren Körper, Treffer mitten im Abwurf, Spieler
weit weg (alles wird aufgeräumt), Spielstand hin und zurück (auch kaputte Werte), Neues Spiel (F9) mitten im Abwurf, kein Abwurf des
Spielers ohne das System. Weitere Aufrufe: `-- --only=physics` (Räder), `-- --only=soak` (Dauerprobe, 120 Abwürfe) und
`-- --only=lonely --systems=<Liste>` (mit fehlenden Systemen: `riders`, `traffic`, `none`, `traffic,riders` …; nichts bricht, ohne
`riders` bleibt der Verkehr wie vorher, auch der Spieler auf dem Rad wird dann nicht abgeworfen).

## Grenzen

* Fahrer und Rad unter ein Auto geraten lassen: nicht gebaut (das Überfahren von Passanten ist Sache des Strangs `impact`; die
  Fahrer sind danach normale Passanten und im Verkehr als Hindernis (`road_obstacles`) sichtbar).
* Die Stadtbahn und Busse behandeln liegende Räder nur über die Hindernisliste der Autos.
* Bild: Wie das Rad fällt und wie der Fahrer fliegt, ist headless nur in Zahlen geprüft; „fühlt sich gut an“ muss der Spieler ansehen
  (Stellwerte `BIKE_TUMBLE`, `BIKE_KEEP_SPEED`, `LAUNCH_UP`).

## Zweite Runde (riders2, 19.12.2026)

Nach dem Probespielen: drei Fehler behoben, zwei Dinge dazu. Alles mit Schalter in `riders_balance.gd`; Prüfung `tools/check_riders.gd --only=riders2`
(läuft auch im Gesamtlauf).

* **Kein Doppel-Fahrer mehr:** `knock_off` nimmt den sitzenden Fahrer im selben Bild vom Rad (`TwoWheeler.clear_rider`, jetzt auch sofort aus dem
  Baum). Der Passant ist für die zwei Bilder bis zum Start der Ragdoll unsichtbar. Es gibt immer genau eine Figur.
* **Gänge (nur Fahrrad, Schalter `GEARS_ON`):** `TwoWheeler.GEARS`, fünf Gänge mit Weg je Kurbelumdrehung (`dev`), Höchsttempo (`kmh`) und
  Anzugskraft (`accel`); Standard Gang 2 (19 km/h), Gang 3 25 km/h, Gang 5 37 km/h. Bei Höchsttempo sind es in jedem Gang etwa 1,2 Tritte
  pro Sekunde, hoher Gang tritt bei gleichem Tempo viel langsamer, zieht aber träge an. Die Kurbel dreht nach Gang und Tempo, im Auslauf
  (kein Gas) steht sie (Freilauf). Umschalten: **C** höher, **X** tiefer, Bild hoch/runter, Mausrad. Die Anzeige im HUD
  („Gang 2/5   17 km/h“) kommt aus `Riding.speed_text`. Der E-Roller hat weiter keine Gänge. `GEARS_ON := false` = ein Gang wie früher.
* **Festgefahren (Schalter `UNSTICK_ON`):** Früher stand das Rad an einer Laterne fest, weil Lenken ohne Tempo nichts dreht. Jetzt: **S** im Stand
  schiebt das Rad rückwärts (`BACK_SPEED`); drückt es mit Gas gegen ein Hindernis (`STUCK_AFTER`), dreht es sich im Stand weg (Lenkeingabe,
  `PIVOT_RATE`) und ohne Lenkeingabe ebenso von selbst an der Wand entlang. Absteigen sucht schon vorher einen freien Platz (`find_free_spot`).
* **Klingel (Schalter `BELL_ON`):** **B** auf dem Fahrrad, heller Doppelton aus dem Code, Passanten vor dir (`BELL_RANGE`, `BELL_CONE`) zucken
  zusammen (`startle_now`), Ereignis `bike_bell { pos, heard }`.

Offen: Bremslicht und Quietschen, weicheres Umkippen beim harten Lenken, KI-Radfahrer mit Gängen; das Gefühl der Gänge ist nur durch Zahlen belegt.

## Dritte Runde (riders3)

**Tastenbelegung geprüft** (alle `add_key`, `KEYS` in `controls.gd`, `KEY_*` in allen Skripten, `project.godot` ohne eigene Tasten): B, C und X
sind in keinem anderen System belegt; `Controls.add_key` verweigert ohnehin jede doppelte Taste. Belegt sind: W A S D, Shift, Leertaste, E,
N, T, H, J, Enter, Esc, M, L, Tab (Auswahlrad), Z (alle Anzeigen), Q, R, 1 bis 6, Y (Autoradio), F (Schubsen), G (ablegen), Alt (Ausweichen), F2 (Testmenü), F3, F5, F9. Die Tasten
des Fahrrads (wirken nur, solange man darauf sitzt, `Riding._unhandled_input`):

| Taste | Folge |
| --- | --- |
| W / S | Gas / Bremsen (im Stand zurückschieben) |
| A / D | Lenken |
| Shift | Turbo |
| C, Bild hoch, Mausrad hoch | Gang höher (nur Fahrrad) |
| X, Bild runter, Mausrad runter | Gang tiefer (nur Fahrrad) |
| B | Klingeln (nur Fahrrad) |
| E | Absteigen |

Die Zeilen stehen in der Tastenhilfe im Pausenmenü (`Controls.add_help`).

**Absteigen:** `Riding.find_free_spot` prüft zwölf Richtungen (Seiten zuerst) in fünf Abständen bis 3,8 m mit der Spielerkapsel (Mast,
Pfosten, Baum, Auto); `check_riders` (`--only=mast`) stellt einen Mast links, rechts, vor, hinter und alle vier zugleich ans Rad und an den Roller.

**Testmenü F2, Gruppe „Zweiräder“:** „Gang höher (Fahrrad)“, „Gang tiefer (Fahrrad)“ (Menü bleibt offen) und „Rad mit Gängen testen (Anzeige)“
(steigt aufs nächste Fahrrad und zeigt „Gang n/5 …“).

**Radler im Verkehr** (`TrafficBalance.BIKE_GEARS_ON`): fester Gang 2 bis 4 aus dem Samen des Fahrzeugs (`TrafficVeh.gear`, kein Wurf aus dem
Strom), Reisetempo 20 / 25 / 30 km/h (`BIKE_AI_KMH`); die Kurbel dreht im Takt von Tempo und Gang, steht im Stand (unter `BIKE_PEDAL_MIN_SPEED`),
beim Bremsen und beim Ausrollen (Freilauf).

**Gefühl:** Bremsquietschen beim Fahrrad (`RidersBalance.SQUEAL_ON`, ab 25 km/h beim kräftigen Bremsen, 0,42 s, im Code erzeugt, leise); kein
Bremslicht an Fahrrädern. Der Lenkeinschlag nimmt mit dem Tempo ab (1 + 0,035 v²); ein Sturz kommt nur bei Zusammenstoß (`CRASH_SPEED`), nie vom
Lenken allein (geprüft).

## Loskommen und leere Räder (24.12.2026)

Zwei Fehler im Spiel, gefunden an roten Fällen von `check_riders`:

- **Zwischen Laterne und Nachbar gefangen.** Das festgefahrene Rad wählte seine Drehrichtung in jedem Bild neu aus der letzten Berührung. Stand neben der Laterne noch ein Wagen, kehrte sich die Richtung ständig um, und das Rad
  zitterte auf der Stelle. Jetzt wählt `_open_side` die Seite einmal: Es probiert die gedrehte Lage links und rechts aus und nimmt die mit weniger Hindernissen. Kommt es in `TURN_BACK` nicht frei, dreht es andersherum.
- **Unsichtbarer Mensch über leeren Rädern.** Die obere Kapsel reichte auch ohne Fahrer bis 1,7 m und fing Schüsse ab. Jetzt endet sie ohne Fahrer am Lenker (`UPPER_EMPTY`), mit Fahrer bleibt sie, wie sie war.

`check_riders` prüft beides mit: Wand links und rechts neben der Laterne, Schüsse in vier Höhen quer über ein leeres Rad.
