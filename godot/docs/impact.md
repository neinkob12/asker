# Wucht: Autos und Bahn fahren über Personen (Auftrag 55, Strang „impact“)

Das System `impact` (`scripts/impact/impact_system.gd`, von `main.gd` über `SYSTEMS` geladen) sorgt dafür, dass Fahrzeuge Menschen
treffen, wenn sie nicht mehr bremsen können: das **Auto des Spielers**, **Verkehrsautos und Busse**, die **Stadtbahn** und der
**Spieler zu Fuß im Gleis**. Es kennt andere Systeme nur über Gruppen, Ereignisse und `has_method`; fehlt eines, läuft es ohne dessen
Dienst. Alle Zahlen stehen in `scripts/impact/impact_balance.gd`.

## Was passiert bei einem Treffer

Das **Annäherungstempo** (m/s, Bus mal 1,35, Bahn mal 2,4, weil schwerer) bestimmt die Stufe:

| Stufe | Tempo | Wirkung auf den Passanten | Wirkung auf das Fahrzeug |
|---|---|---|---|
| `shove` schieben | unter 2,2 | nichts, er erschrickt und weicht aus | keine |
| `stumble` Stoß | 2,2 bis 4 | wenig Schaden (5 je m/s), taumelt kurz und fällt (steht meist wieder auf) | Tempo sinkt etwas |
| `hard` Wurf | 4 bis 9 | schwerer Schaden (20 + 8 je m/s über 4), Beine weg, Aufschlag auf Haube oder Front (siehe „Anfahren“); ab 50 % Schaden bleibt er liegen | Tempo sinkt nach Massenverhältnis (80 kg), Delle vorn ab 4 m/s, Kamerawackeln |
| `lethal` tödlich | ab 9 | Schaden 120, immer tot (Gesundheit eines Passanten: 55) | wie Wurf |

Der Schaden streut um ±15 % (fester Samen, `SEED`); bei 9 m/s liegt er bei etwa 60 von 55, also meist tödlich. Die Kapsel des
Getroffenen verschwindet sofort (`collision_layer = 0`), damit das Auto nicht an ihr abprallt.

**Überrollen:** Wer liegt (Ragdoll, K.O., tot) und im Fußabdruck des Autos ist, wird von **Vorder- und Hinterachse nacheinander**
überrollt (Achsen bei ± 0,3 Autolängen von der Mitte, Vorzeichenwechsel des Abstands). Je Achse: Schaden (14 + 2,5 je m/s), ein
`blood_burst`, ein Stoß nach unten (Ragdoll) bzw. die Leiche wird geweckt, ein Stück mitgezogen und gedreht (`OVERRUN_DRAG`), ein Stoß nach oben auf das Auto an der Achse
(`apply_impulse`, das Auto holpert), Kamerawackeln. **Tote werden auch überrollt** (ohne weiteren Schaden, aber mit Blut und
Rutschen); es gibt keine abgetrennten Teile. Damit das Auto nicht an den (stehengebliebenen) Knochenkörpern anstößt, nimmt das
System beim ersten Gebrauch die Ebene 16 aus der Kollisionsmaske des Spielerautos (`_let_car_pass_bodies`); die Wirkung rechnet es
selbst.

**Aufstehende unter dem Auto:** Wer nach dem Überrollen (oder einem Wurf) vor oder unter dem Auto aufsteht, bekommt seine Kapsel
(Ebene 8) von `Pedestrian` sofort zurück; die Physik warf das Auto dabei in der Prüfung 1,3 m hoch. Darum nimmt `impact` jedem
Taumelnden oder Aufstehenden im Fußabdruck des Autos (plus `GHOST_MARGIN` und ein Stück nach vorn, je nach Tempo) die Kapsel
(`_ghost_rising`), bis das Auto weg ist (`GHOST_RELEASE_EXTRA` gegen Flackern); steigt der Spieler aus, kommen alle Kapseln zurück
(`_release_ghosts`). Damit das vor dem Schritt der Physik geschieht, läuft das System mit `process_physics_priority = 100` nach den
Passanten. Schalter: `GHOST_ENABLED`.

**Verkehr:** Verkehrsautos (`car`, `bus`) bremsen normalerweise vor Passanten (Hindernis-Abfrage der Rechnung). Springt jemand in
den Bremsweg, prüft `impact` alle 0,05 s jedes fahrende Fahrzeug (`traffic.sim.vehicles`, Kasten in Fahrtrichtung plus Vorausschau)
gegen die Passanten, wendet dieselbe Wirkung mit dem Tempo des Fahrzeugs an und ruft `traffic.hit_stop(fahrzeug, 6, true)`: Tempo 0,
Warnblinker, Hupe, der Fahrer bleibt sitzen, nach 6 s fährt es weiter. Räder und Roller behandelt der Strang `riders`.

**Bahn:** Alle Wagenteile der Gruppe `trams` (`parts`, `speed`) werden als Kästen gegen Passanten und den Spieler zu Fuß geprüft.
Die Bahn bremst sonst früh (Klingel, Hindernis-Abfrage, `docs/bahn.md`); wer erst im letzten Moment ins Gleis tritt, wird erfasst:
Wurf zur Seite und nach vorn (Faktor 2,4, also meist tödlich). `impact` sendet `tram_crash`; `tram_system` setzt den Zug auf **Notbremse
4 m/s²** (bis er steht, kein Auskriechen) und hält ihn **10 s** (`TRAM_HOLD`), danach fährt der Takt weiter. Die Fahrgäste am
Bahnsteig laufen weg (`tram_hit`, `tram_passengers.gd`). Eine Leiche unter dem Zug hält die Bahn nicht noch einmal an. **Der Spieler
zu Fuß im Gleis:** Schaden 10 + 9 je m/s (bei 2 m/s etwa 30, bei 8 m/s etwa 80, kein Sofort-Tod bei kleinem Tempo), Wurf zur Seite
(7 m/s) und nach oben; der alte Stoß in `tram_system._push_player` ruht, solange `impact` läuft (Gruppe `impact_tram_player`).

## Anfahren (Auftrag 65)

Früher bekam jeder Getroffene einen festen Schubs nach vorn und oben („die fliegen einfach so weg“). Jetzt entscheidet die Form des Wagens:

1. **Kontakt:** Getroffen ist erst, wen das Blech berührt (Kasten mit runder Ecke, vorausgerechnet um einen Physikschritt).
2. **Stoß (`_fling`):** Was unter der Stoßkante liegt, bekommt fast das Tempo des Wagens (`LEG_FOLLOW`), der Rumpf darüber nur die Hälfte
   (`TORSO_FOLLOW`). Darum zieht es die Beine weg und der Oberkörper kippt auf die Haube. Eine hohe Front (Bus, Bahn, `FLAT_FOLLOW`) trifft den
   ganzen Körper: Er wird umgestoßen, nicht aufgeladen. Kein Körperteil wird schneller als `CAP_FACTOR` mal das Tempo des Wagens.
3. **Blech (`impact_plate.gd`):** Für höchstens 3 s fährt ein unsichtbarer Stoßkörper in der echten Form mit (Rumpf, Haube, Scheibe, Dach aus
   `CarProfile`). Nur Ragdolls sehen ihn (Ebene 64), er wirkt auf niemanden zurück. Auf ihm rollt und rutscht der Körper ab: beim Bremsen vorn
   herunter, bei hohem Tempo übers Dach. Nach 0,45 s auf dem Wagen rutscht er zur Seite.
4. **Ausrollen:** Der Körper ist schlaff (`mode` = `flung`) und rutscht mit Reibung aus. Er friert erst ein, wenn er wirklich liegt.

Streifschüsse mit der Ecke drehen (`GRAZE_SPIN`). Unter `NUDGE_MAX` wird man nur zur Seite geschoben. Die Scheibe reißt nur, wo jemand
aufschlägt, die Delle sitzt an der Trefferstelle.

Gemessen mit Vollbremsung ab dem Treffer (`check_koerper.gd`, drei Zufallsfolgen, 0,0 und 0,7 neben der Mitte):

| Wagen | 30 km/h | 50 km/h | höchste Hüfte bei 50 |
|---|---|---|---|
| Kleinwagen | 4,7 bis 5,1 m | 11,7 bis 12,5 m | 1,3 m |
| SUV | 5,9 bis 6,8 m | 14,9 bis 16,2 m | 1,5 m |
| Van | 5,9 bis 7,0 m | 14,7 bis 15,8 m | 1,6 m |
| Bus (hält sofort) | 2,6 m bei 20 km/h | 7,5 m bei 40 km/h | 0,8 m |

Zum Vergleich: Ein einfaches Rechenmodell (arXiv 0803.2402) ergibt bei 50 km/h rund 16 m und bei 30 km/h 5 bis 6 m.

## Der Spieler fliegt (Auftrag 66)

Früher blieb der Angefahrene stehen („man fliegt nicht, man fällt nicht auf den Boden“). Jetzt gilt für alle **ein** Ablauf: Wer steht, geht oder auf Rad,
E-Roller, Moped oder Motorrad sitzt, bekommt denselben Stoß in Wagenform (`_fling`, `impact_plate.gd`), ob Spieler oder Passant.

* **Einziger Eingang:** `ImpactSystem`, Gruppe `impact_player`: `vehicle_hits_player` (Verkehr, Bus, Bahn, Einsatzwagen), `player_crashes` (Sturz vom Zweirad),
  `bike_hits` (der Spieler fährt jemanden mit dem Zweirad an), `car_hits_rider` (das Spielerauto trifft einen Fahrer). `traffic` und `riders` rechnen nicht mehr selbst.
* **Körper:** `player_fall.gd` (`impact.you`) lässt eine unsichtbar vorbereitete Figur mit derselben Ragdoll wie die Passanten fliegen, im Sitzen mit der Sitzhaltung
  (`riders/seat_pose.gd`). Der echte Spieler ist so lange ruhig gestellt und läuft unter dem Körper mit: Spielstand, Karte und Polizei sehen ihn dort, wo er liegt.
* **Ablauf:** Flug → Liegen (je nach Wucht) → Aufstehen an einem freien Platz → Blick zurück in die eigenen Augen. Ab 80 km/h ist man tot, dann erscheint die übliche Wahl.
* **Kamera:** zieht sich ruhig hinter den Körper, dreht mit der Maus, folgt gedämpft; „Bewegung der Hände“ auf ruhig nimmt auch hier Schwung weg.
* **Unterbrechen:** Festnahme, Versetzen, Laden, ein geklautes Fahrzeug beenden den Sturz sauber (`_interrupted`, `cancel`).
* **Langsam** (unter `PLAYER_FALL_FROM`, 4 m/s) wird man nur geschoben. **Schaden** 5 + 0,37 · v², genau einmal je Treffer; wer liegt, kann überrollt werden, unter der Bahn ist das tödlich.
* **Der Wagen** bremst mit 8,5 m/s², hält kurz und fährt weiter (`traffic.brake_hit`), statt im selben Bild zu stehen.
* **Zweirad:** fliegt getrennt weg, lässt sich danach wieder aufheben. Nach dem Treffer auf einen Fahrer bekommt das Spielerauto nur eine kleine Delle (`RIDER_DENT`).

Gemessen mit demselben Kleinwagen, frontal, ein Lauf je Zelle (`measure_hits.gd`): Weite in m, Schaden, steht wieder nach s. „bleibt“ = steht nicht mehr von selbst auf.

| Getroffen | 15 km/h | 30 km/h | 50 km/h | 80 km/h |
|---|---|---|---|---|
| **Spieler zu Fuß**, vorher | 0 m, 25, 0,1 s | 0 m, 50, 0,1 s | 0 m, 80, 0,1 s | 0 m, 80, 0,1 s |
| nachher | 1,9 m, 11, 3,9 s | 4,8 m, 31, 5,1 s | 15,2 m, 76, 6,3 s | 30,6 m, tot |
| **Spieler auf dem Rad**, vorher (rutscht stehend) | 2,0 m, 25, 2,6 s | 6,0 m, 50, 2,6 s | 15,4 m, 80, 2,6 s | 32,8 m, 80, 2,6 s |
| nachher: Fahrrad | 1,6 m, 11, 3,5 s | 5,7 m, 31, 5,0 s | 16,5 m, 76, 6,5 s | 21,2 m, tot |
| nachher: E-Roller | 1,2 m, 11, 4,3 s | 5,8 m, 31, 4,8 s | 16,4 m, 76, 6,8 s | 21,6 m, tot |
| nachher: Moped | 1,8 m, 11, 4,2 s | 5,5 m, 31, 4,5 s | 16,3 m, 76, 6,4 s | 24,9 m, tot |
| nachher: Motorrad | 1,6 m, 11, 4,0 s | 5,3 m, 31, 5,5 s | 16,0 m, 76, 6,3 s | 26,7 m, tot |
| **Passant, steht** (unverändert) | 2,1 m, 24, bleibt | 6,1 m, 47, bleibt | 15,2 m, tot | 28,2 m, tot |
| **Passant auf dem Rad**, vorher | 2,0 m, 14, 2,0 s | 3,8 m, 28, 2,4 s | 5,0 m, tot | 4,6 m, tot |
| nachher | 1,5 m, 19, 1,7 s | 4,8 m, tot | 14,0 m, tot | 31,8 m, tot |

Höhe der Hüfte im Flug: 0,9 bis 1,1 m bei 15 und 30 km/h, 1,2 bis 1,4 m bei 50, 1,8 bis 2,2 m bei 80. Der Schaden der Passanten streut um 15 %: 30 km/h liegt nahe an der
Grenze (55), darum stirbt mal einer und mal nicht.

### Eigener Sturz und Leute umfahren

* **Sturz vom Zweirad** (`player_crashes` → `_tumble`): Vorher blieb der Fahrer stehen, als wäre er abgestiegen. Jetzt bleibt die Maschine am Hindernis hängen und fällt um, der Fahrer fliegt mit seinem
  Tempo weiter und dreht sich dabei als ganzer Körper um die Hüfte (`TUMBLE_*`): gegen die Wand, auf oder über das Auto (Stoßkörper in Wagenform), über die Stufe und dann über die Straße.
  Entscheidend ist das Tempo **vor** dem Aufprall (`TwoWheeler.hit_velocity`), nicht der Rest danach. Moped mit 45 km/h über eine Stufe: 13,5 m, Motorrad mit 60: 22 m.
* **Leute umfahren** (`_check_player_bike` → `bike_meets`): Der Spieler auf dem Zweirad wird wie das Auto in jedem Schritt mit der ganzen Breite des Lenkers geprüft. Vorher zählte nur ein Zusammenstoß der
  Körper, darum fuhr das Moped durch Leute hindurch. Schaden nach Masse (`KIND_FACTOR`); wer liegt, wird überrollt (`_roll_over`, `BIKE_OVERRUN_*`).
* **Bleibt der Fahrer oben?** `BIKE_UPRIGHT` je Art (m/s): Fahrrad und E-Roller stürzen bei einem schnellen Treffer mitten auf die Person, Moped und Motorrad fahren weiter und schlingern.

**Prüfen:** `check_bikes.gd` (`--teil=sturz|leute`), `check_player_hit.gd` (mit `--fixed-fps 60`, auch 30 und 45), messen `measure_hits.gd`, ansehen `film_hits.gd`, Prüfstand ohne Stadt `hit_lab.gd`.

## Folgen

- `vehicle_hit_ped` `{ped, by ("player" | "traffic" | "tram"), speed, damage, killed, pos, overrun?}` bei jedem Treffer und jeder Achse.
- `blood_burst` `{pos, dir, amount, stain?}`: ein Hörer im Überfall-System (`crime_system.gd`) ruft `Gore.spurt` und `Gore.stain_at`.
  Ohne Blut (`Gore.blood_on = false`) oder ohne das System `crime` bleibt alles ohne Rot.
- `crime` `{kind, pos, severity}` nur beim Spielerauto: `run_over` (angefahren, 60 Aufmerksamkeit, wenn eine Streife es sieht,
  neuer Eintrag in `CrimeBalance.CRIMES`), bei Tod `kill` (Text jetzt „Jemand wurde getötet!“).
- `tram_hit` `{target, speed, …}` (Bahn trifft jemanden), `tram_crash` `{train, hold, brake}` (an die Bahn).
- Umstehende im Umkreis von 16 m rennen nach einer kurzen Reaktionszeit weg (`FRIGHT_DELAY`: Grundzeit, Abstand, Person; `Pedestrian.panic`), Polizisten, die getroffen werden, melden `provoked`.
- Ton: eigene Klänge aus `assets/audio/impact/` (siehe „Klänge“), fehlt eine Datei, nimmt das System `hit`/`thud` des Kerns als Ersatz.

## Bedienung und Testmenü

Taste F2 (Testmenü), Gruppe **Wucht**: „Passant vor dir erzeugen“, „Fünf Passanten in einer Reihe“ (zum Durchfahren), „Bahn losschicken
(8 m/s)“ (nur wenn `tram` da ist). Es bleiben höchstens `TEST_PEDS_MAX` (20) so erzeugte Passanten, der älteste verschwindet. Nur dann fährt man mit dem Auto (E am Auto) in die Passanten. Mit `ImpactBalance.ENABLED = false`
(oder einem der Schalter `PLAYER_CAR_ENABLED`, `OVERRUN_ENABLED`, `TRAFFIC_ENABLED`, `TRAM_ENABLED`, `TRAM_PLAYER_ENABLED`) ist die
jeweilige Neuerung aus.

## Klänge

Selbst erzeugt mit `tools/build_impact_audio.py` (numpy, feste Zufallsfolge, keine Aufnahmen), danach einmal `godot --import`:
`body_hit_0..3` (leichter Aufprall: dumpfer Schlag und kurzes Blechticken), `body_hit_hard_0..1` (Stufen hart und tödlich: tiefer
Schlag, Knacken, Blech), `overrun_0..2` (zwei Stöße kurz hintereinander, Vorder- und Hinterachse), `tram_hit_0..1` (die Bahn erfasst
jemanden: sehr tief, langer Nachhall). Abgespielt von `impact_audio.gd` (eigener Vorrat räumlicher Player auf dem Kanal „Effects“, so
wie `CrimeAudio`); die Klangprobe im Pausenmenü findet den Ordner von selbst. Lautstärken: `SOUND_*_DB` in der Balance-Datei.

## Stellwerte (Auswahl, alle in `impact_balance.gd`)

`NUDGE_MAX` 2,2 · `STUMBLE_MAX` 4 · `HARD_MAX` 9 (Stufen) · `KIND_FACTOR` (Bus 1,35, Bahn 2,4) · `HARD_DAMAGE_BASE/PER_MS` ·
`LEG_FOLLOW`, `TORSO_FOLLOW`, `FLAT_FOLLOW`, `HIP_LIFT`, `CAP_FACTOR` (Stoß) · `SLIDE_OFF`, `PLATE_TIME` (auf dem Wagen) · `CAR_DRAG_FACTOR` (wie stark ein Aufprall
bremst) · `AXLE_FRAC`, `OVERRUN_*` (Überrollen) · `TRAFFIC_HOLD`, `TRAM_HOLD`, `TRAM_BRAKE` · `TRAM_PLAYER_*`.

## Grenzen und bekannte Mängel

- Kleinwagen werfen bei 50 km/h etwas kürzer (rund 12 m) als das Rechenmodell, weil der Körper erst auf der Haube mitfährt.
- Räder rollen nicht über den Körper hinweg: Sie ziehen und drehen ihn, das Auto holpert. Er wird nicht eingedrückt.
- Verkehrsautos überrollen niemanden; nach dem Treffer stehen sie. Zweiradfahrer: Strang `riders`.
- Das Anfahren ist als Bildfolge angesehen (30, 50, 60 km/h; Kleinwagen, Van), nicht live gespielt. Bus und Bahn sind nur gemessen.
- Wer gerade taumelt oder aufsteht (`STAGGER`, `GETUP`), wird von Bahn und Verkehr nicht noch einmal getroffen (er ist für die Rechnung
  „beschäftigt“); die Bahn fährt dann ohne Wirkung durch ihn. Das Spielerauto schiebt ihn nicht an, er ist durchlässig (siehe oben).
- Eine Wand zwischen Auto und Passant wird nicht geprüft (nur der Kasten in der Draufsicht): wer unmittelbar hinter einer dünnen
  Wand an der Flanke des Autos steht, könnte getroffen werden. In der Stadt sind die Wände dafür zu weit von der Fahrbahn.

## Prüfen

`godot --headless --path godot --fixed-fps 60 --script tools/check_koerper.gd` (Auftrag 65): Wurf-Tabelle je Wagen, Tempo und Trefferpunkt,
Bus, Schüsse, Tritte, Hiebe und Überrollen an Liegenden; `-- --nur=wurf|liegen`. Als Film: `tools/film_koerper.gd`.

`godot --headless --path godot --script tools/check_impact_edge.gd` (Randfälle, 29 Prüfungen, gut drei Minuten): Wurf über die
Haube zählt nicht als Überrollen, das Auto springt nicht hoch, wenn jemand darunter aufsteht, Passanten, die mitten im Mitnehmen
verschwinden, Neues Spiel (F9) und Aussteigen mitten im Treffer, Lauf mit nur `impact`, Schutzfiguren, Deckel der Testmenü-Passanten,
ein echtes Verkehrsauto trifft einen Passanten dicht vor sich (`hit_stop`, keine Überlappung), Dauerlauf mit allen Systemen.

`godot --headless --path godot --script tools/check_impact.gd` (Spielerauto bei 3 / 7 / 12 m/s, Überrollen eines K.O.-Liegenden und
eines Toten, Verkehrsauto und Bus an einer Attrappe der Verkehrsrechnung, `hit_stop` im echten Verkehr, Bahn gegen Passant
(Haltezeit, Notbremse, Fahrgäste), Spieler im Gleis bei kleinem und großem Tempo, Lauf ohne andere Systeme, Testmenü, Stufen, die
Klänge und die Kosten der Rechnung im Stadtbild: im Mittel unter 0,1 ms pro Bild, schlimmster Aufruf unter 1 ms, mit 43 Passanten).
