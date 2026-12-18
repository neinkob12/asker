# Wucht: Autos und Bahn fahren über Personen (Auftrag 55, Strang „impact“)

Das System `impact` (`scripts/impact/impact_system.gd`, von `main.gd` über `SYSTEMS` geladen) sorgt dafür, dass Fahrzeuge Menschen
treffen, wenn sie nicht mehr bremsen können: das **Auto des Spielers**, **Verkehrsautos und Busse**, die **Stadtbahn** und der
**Spieler zu Fuß im Gleis**. Es kennt andere Systeme nur über Gruppen, Ereignisse und `has_method`; fehlt eines, läuft es ohne dessen
Dienst. Alle Zahlen stehen in `scripts/impact/impact_balance.gd`.

## Was passiert bei einem Treffer

Das **Annäherungstempo** (m/s, Bus mal 1,35, Bahn mal 2,4, weil schwerer) bestimmt die Stufe:

| Stufe | Tempo | Wirkung auf den Passanten | Wirkung auf das Fahrzeug |
|---|---|---|---|
| `shove` schieben | unter 1,5 | nichts, er erschrickt und weicht aus | keine |
| `stumble` Stoß | 1,5 bis 4 | wenig Schaden (5 je m/s), taumelt kurz und fällt (steht meist wieder auf) | Tempo sinkt etwas |
| `hard` Wurf | 4 bis 9 | schwerer Schaden (20 + 8 je m/s über 4), Ragdoll mit Wurf nach vorn und oben, rutscht 0,28 s auf der Haube mit; ab 50 % Schaden bleibt er liegen | Tempo sinkt nach Massenverhältnis (80 kg × 1,6), Delle vorn ab 4 m/s, Kamerawackeln |
| `lethal` tödlich | ab 9 | Schaden 120, immer tot (Gesundheit eines Passanten: 55) | wie Wurf |

Der Schaden streut um ±15 % (fester Samen, `SEED`); bei 9 m/s liegt er bei etwa 60 von 55, also meist tödlich. Die Kapsel des
Getroffenen verschwindet sofort (`collision_layer = 0`), damit das Auto nicht an ihr abprallt.

**Überrollen:** Wer liegt (Ragdoll, K.O., tot) und im Fußabdruck des Autos ist, wird von **Vorder- und Hinterachse nacheinander**
überrollt (Achsen bei ± 0,3 Autolängen von der Mitte, Vorzeichenwechsel des Abstands). Je Achse: Schaden (14 + 2,5 je m/s), ein
`blood_burst`, ein Stoß nach unten (Ragdoll) bzw. Rutschen um 0,35 m (K.O. und Tote), ein Stoß nach oben auf das Auto an der Achse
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

## Folgen

- `vehicle_hit_ped` `{ped, by ("player" | "traffic" | "tram"), speed, damage, killed, pos, overrun?}` bei jedem Treffer und jeder Achse.
- `blood_burst` `{pos, dir, amount, stain?}`: ein Hörer im Überfall-System (`crime_system.gd`) ruft `Gore.spurt` und `Gore.stain_at`.
  Ohne Blut (`Gore.blood_on = false`) oder ohne das System `crime` bleibt alles ohne Rot.
- `crime` `{kind, pos, severity}` nur beim Spielerauto: `run_over` (angefahren, 60 Aufmerksamkeit, wenn eine Streife es sieht,
  neuer Eintrag in `CrimeBalance.CRIMES`), bei Tod `kill` (Text jetzt „Jemand wurde getötet!“).
- `tram_hit` `{target, speed, …}` (Bahn trifft jemanden), `tram_crash` `{train, hold, brake}` (an die Bahn).
- Umstehende im Umkreis von 16 m rennen weg (`Pedestrian.panic`), Polizisten, die getroffen werden, melden `provoked`.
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

`SHOVE_MAX` 1,5 · `STUMBLE_MAX` 4 · `HARD_MAX` 9 (Stufen) · `KIND_FACTOR` (Bus 1,35, Bahn 2,4) · `HARD_DAMAGE_BASE/PER_MS` ·
`LAUNCH_*` (Wurf; die Ragdoll-Physik begrenzt Knochen auf 7 m/s) · `CARRY_TIME` (Mitrutschen) · `CAR_DRAG_FACTOR` (wie stark ein Aufprall
bremst) · `AXLE_FRAC`, `OVERRUN_*` (Überrollen) · `TRAFFIC_HOLD`, `TRAM_HOLD`, `TRAM_BRAKE` · `TRAM_PLAYER_*`.

## Grenzen und bekannte Mängel

- Die Ragdoll begrenzt Knochen auf 7 m/s; der Wurf bei hohem Tempo wirkt deshalb schwächer als in Wirklichkeit (`Ragdoll.MAX_LIN`
  gehört dem Strang `physics`). Das Mitrutschen überbrückt die ersten 0,28 s.
- Liegende Körper liegen beim Überrollen unter dem Auto, ohne sich zu verformen (keine Scheibenrisse, kein Einknicken).
- Verkehrsautos überrollen niemanden; nach dem Treffer stehen sie. Zweiradfahrer: Strang `riders`.
- Gefühl (Stärke des Wurfs, Dauer des Haltens) ist nur durch Zahlen geprüft, nicht gesehen.
- Wer gerade taumelt oder aufsteht (`STAGGER`, `GETUP`), wird von Bahn und Verkehr nicht noch einmal getroffen (er ist für die Rechnung
  „beschäftigt“); die Bahn fährt dann ohne Wirkung durch ihn. Das Spielerauto schiebt ihn nicht an, er ist durchlässig (siehe oben).
- Eine Wand zwischen Auto und Passant wird nicht geprüft (nur der Kasten in der Draufsicht): wer unmittelbar hinter einer dünnen
  Wand an der Flanke des Autos steht, könnte getroffen werden. In der Stadt sind die Wände dafür zu weit von der Fahrbahn.

## Prüfen

`godot --headless --path godot --script tools/check_impact_edge.gd` (Randfälle, 29 Prüfungen, gut drei Minuten): Wurf über die
Haube zählt nicht als Überrollen, das Auto springt nicht hoch, wenn jemand darunter aufsteht, Passanten, die mitten im Mitnehmen
verschwinden, Neues Spiel (F9) und Aussteigen mitten im Treffer, Lauf mit nur `impact`, Schutzfiguren, Deckel der Testmenü-Passanten,
ein echtes Verkehrsauto trifft einen Passanten dicht vor sich (`hit_stop`, keine Überlappung), Dauerlauf mit allen Systemen.

`godot --headless --path godot --script tools/check_impact.gd` (Spielerauto bei 3 / 7 / 12 m/s, Überrollen eines K.O.-Liegenden und
eines Toten, Verkehrsauto und Bus an einer Attrappe der Verkehrsrechnung, `hit_stop` im echten Verkehr, Bahn gegen Passant
(Haltezeit, Notbremse, Fahrgäste), Spieler im Gleis bei kleinem und großem Tempo, Lauf ohne andere Systeme, Testmenü, Stufen, die
Klänge und die Kosten der Rechnung im Stadtbild: im Mittel unter 0,1 ms pro Bild, schlimmster Aufruf unter 1 ms, mit 43 Passanten).
