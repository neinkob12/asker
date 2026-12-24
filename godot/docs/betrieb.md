# Stadtbetrieb: Müllabfuhr, Lieferverkehr, Himmel, Klang und Wochentage (Auftrag 69 I)

System `betrieb` (`scripts/betrieb/betrieb_system.gd`). Es lässt die Stadt arbeiten: Dienstwagen, Anwohner mit Autos, Baustellen, Ordnungsamt, Laternen,
Himmel, Klang und den Unterschied zwischen Dienstag und Sonntag. Abschalten mit `-- --betrieb=0`, einzelne Teile mit `-- --betrieb=service,sky`.
**Neues ist eine Zeile in `betrieb_balance.gd`**; Prüfung `tools/check_betrieb.gd`, Bilder `tools/film_betrieb.gd` (im Spiel) und `shot_betrieb.gd` (ohne Stadt).

## Teile (`BetriebBalance.PARTS`)

| Teil | Datei | Was es tut | Daten |
|---|---|---|---|
| `service` | `service.gd`, `service_round.gd`, `round_*.gd` | Fahrten: Müllwagen, Paketbote, Lieferlaster, Kehrmaschine, Abschleppwagen, Anwohner | `ROUNDS`, `STAFF` |
| `works` | `works.gd`, `work_site.gd` | drei Baustellen mit Bagger, Schaufel, blinkenden Baulampen | `works_balance.gd` |
| `wardens` | `wardens.gd` | Ordnungsamt zu Fuß: Falschparker, Knöllchen, ruft den Abschleppwagen | `betrieb_balance.gd` |
| `cars` | `car_life.gd` | Bass hinter Scheiben, Lichthupe, freies Taxi mit leuchtendem Schild | Konstanten oben in der Datei |
| `tram` | `tram_life.gd` | Funken am Fahrdraht, summende Schienen, auffliegende Tauben, Fahrtwind | `SPARK_*`, `HUM_*` |
| `lamps` | `lamps.gd` | Laternen zünden nacheinander, jede sechzigste ist kaputt, Motten | `shaders/zuendung.gdshaderinc` |
| `sky` | `sky.gd` | Flugzeug mit Kondensstreifen, Gänse, Stare, Hubschrauber, Heißluftballon | `SKY` |
| `cellars` | `cellars.gd` | Licht in den 1503 Kellerfenstern des Weltbaus, eins von zwölf ist ein Partykeller | Konstanten oben in der Datei |
| `sound` | `city_sound.gd` | Hall in Durchfahrten, Bass vor Kneipen, ferne Klänge, Stimmen und Klavier aus Fenstern | `SOUNDS` |
| `rhythm` | `rhythm.gd` | Wochentag und Uhrzeit für Verkehr und Leute, Feste, Sonntagsgeläut | `DAYS`, `FESTIVALS` |

**Kosten** (`check_betrieb -- --nur=kosten`, allein laufen lassen): zusammen rund 0,25 bis 0,36 ms je Bild. Was eine Fahrt zum ersten Mal braucht, kommt auf der Ladeseite
(`service._warm`, `static func warm()` einer Fahrt, `StaffReserve.fill_all`). **Nie `world.parked` oder alle Haustüren durchgehen**, sondern `ParkedRows.near` und
`service.doors_near`: Die ganze Liste kostet bis 9 ms. Wer im Dienst ist, zählt beim Vorrat mit und wird nicht nachgebaut. Vögel rechnet der Shader (`schwarm`).

Ein Teil darf fehlen und kann `setup(sys)`, `tick(delta)`, `clear()`, `cheats(add, place)`, `save()` und `load_state(d)` haben. `cost` und `peak` messen in µs.

## Eine Fahrt

Der Wagen ist ein normales Fahrzeug des Verkehrs (`TrafficVeh.service`), das an einem Halt `dwell` steht. Eine Runde (`ServiceRound`) sucht mit `find_target`
einen Halt, fährt hin (`to`), arbeitet (`work`) und fährt weiter. Die Arbeit sind Schritte als Daten für `WorkJob` (`go, move, hold, act, take, put, call`), die Hände
hält eine IK am Griff.

- **Nichts verstopft dauerhaft:** Hinter dem Wagen wird vorbeigefahren, wenn Platz ist. Steht jemand länger als `BEHIND_MAX` dahinter, wird die Arbeit abgekürzt.
- Fahrten tauchen nie im Blick auf, höchstens `ROUNDS_MAX` Dienstwagen und `PRIVATE_MAX` Anwohner zugleich.
- **Aus- und Einparken** rechnet `park_track.gd` (Verkehr): echte Lenkradien, Zurücksetzen bis zum Hintermann, 7 cm Luft. Die Lenkspur steht in `TrafficVeh.track`,
  solange sie läuft, hat das Auto keinen Vordermann. Kommt keine saubere Spur heraus, bleibt das Auto stehen.
- Neuer Dienstwagen: Modell nach `assets/vehicles/`, Maße in `TrafficBalance.DIMS`, Zeile in `SERVICE_MODEL`, dann **`tools/build_outlines.gd`** laufen lassen.

- Wege führt `RescueActor`. Er weicht im Bogen aus (`WalkBlocks`, `WalkDetour`), aber nur bis `STEER_PATIENCE` über der geplanten Gehzeit, danach geht er geradewegs durch:
  Zwischen parkenden Autos und Tonnen lief sonst mancher ewig hin und her. Wer eine Figur selbst führt, gibt `walk_end` an, sonst sucht der Umweg ein altes Ziel.

## Laternen

Schein und Lichtkegel rechnet `zuendung()` im Shader, das echte Licht `lamps.gate()`. **Beide Rechnungen immer zusammen ändern**, sonst brennt der Schein ohne Licht.

## Himmel

Alles hängt am Betrachter und ist kleiner und näher gebaut, als es scheint (Sichtweite 900 m). Der Shader `betrieb_himmel` kennt keinen Dunst der Straße, die Farben
setzt `_colors` nach Sonne und Nacht. Neu: Zeile in `SKY`, Aussehen in `send`, Bewegung in `_fly_<name>` (gibt `false` zurück, wenn es vorbei ist).

## Woche und Feste

`DAYS` sagt je Tag, wie voll Straßen und Gehwege sind (Autos: `TrafficSim.day_factor`, Leute: `PedManager.crowd`); die Übergänge dauern eine Dreiviertelstunde. Das Wetter
wirkt weiter getrennt über `enabled_density`. `FESTIVALS` sind Datenzeilen: Der **Spieltag** (jeder zweite Samstag, erfundener SV Südtor in Petrol und Gold) bringt
Schals, Fähnchen, Jubel und Hupen; **Karneval** steht als Zeile mit `on = false` da. Ein neues Fest braucht nur eine Zeile.

## Ereignisse

Hinaus: `service_started {kind, at, vehicle_id}`, `parcel_delivered {at, taken_in}`, `parcel_stolen {at, cash}`, `shop_delivery {shop, at}`, `ticket_written {at, own}`,
`car_towed {at, pos}`, `car_backfire {at}`, `match_goal {ours, score}`; dazu das vorhandene `car_door`.
Herein: `cheats_collect`. Geld geht über `GameState`, Straftaten über die vorhandenen Ereignisse.

## Testmenü

Gruppe „Stadtbetrieb“: jede Fahrt direkt vor sich losschicken, jede Himmelserscheinung, Funken, kaputte Laterne, Partykeller, Spieltag, Tor, Geläut.

## Grenzen

- Klänge hat niemand gehört, sie sind gerechnet (`tools/build_betrieb_audio.py`).
- Gesehen wurden nur Standbilder und Bildfolgen mit Software-Grafik, keine Bildrate.
