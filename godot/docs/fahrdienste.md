# Fahrdienste „Rüber“ und „Flitz“ (Auftrag 66, Session H)

Zwei erfundene Fahrdienste fahren im Verkehr mit: **Rüber** (schwarz, weiße Schrift, Pfeil im Bogen über einen Strich) und **Flitz** (hellgrün, Rad mit Fahrtstrichen). Es sind gewöhnliche Autos des
Verkehrs mit Lack, Folie und einem leuchtenden Schild in der Frontscheibe. Echte Marken oder Nachbauten davon kommen nicht ins Spiel.

## Aufbau

| Datei | Aufgabe |
|---|---|
| `tools/build_hail.py` | malt die Folien `assets/vehicles/folie_<marke>.png` (Schrift für die Tür, Zeichen für die Haube, Schild) |
| `scripts/life/traffic/hail_brand.gd` | `HailBrand`: Marken als Daten (`BRANDS`: Name, Lack, Anteil, Folie), Auswahl fest aus dem Samen des Fahrzeugs, Folie, Schild, `apply_to` für das Auto des Spielers |
| `shaders/paint.gdshader` | Folie sitzt im Lack (`folie`, `folie_feld`, `folie_haube`): kein weiterer Zeichenaufruf, und sie biegt sich mit den Beulen |
| `scripts/life/traffic/ride_hail.gd` | `RideHail`: welcher Wagen wo hält, der Weg des Fahrgasts |
| `scripts/life/traffic/car_door.gd` | `CarDoor`: hintere rechte Tür, aus der Karosserie geschnitten und an der Vorderkante angeschlagen; nur da, solange jemand ein- oder aussteigt |

**Neue Marke:** ein Eintrag in `HailBrand.BRANDS` und eine Folie aus `build_hail.py`. Mehr nicht.

## Ablauf eines Halts

Rund 7 % der geeigneten Autos (`HailBrand.MODELS`: vier Türen, Rückbank) sind Fahrdienste. Alle 0,7 s wird höchstens einer in der Nähe des Betrachters (75 m) gesucht, höchstens zwei halten zugleich, und
jeder pausiert danach 35 bis 90 s. Der Platz wird an der Welt gemessen: 9 m Abstand zu Kreuzungen, keine Haltestelle, freier Streifen von der Tür bis zum Bordstein (kein geparktes Auto, kein Mast). Dann
setzt `RideHail` die Marke `TrafficVeh.hail_stop`; Bremsen, Heranfahren, Warnblinker und Weiterfahren macht der Verkehr (`HAIL_*` in `traffic_balance.gd`), andere fahren vorbei.

- **Einsteigen:** Der Gast wartet mit dem Handy am Bordstein (er taucht nie vor den Augen des Spielers auf), geht zur Tür, setzt sich seitlich hinein, dreht die Beine nach, Tür zu.
- **Aussteigen:** dasselbe andersherum; danach ist er ein gewöhnlicher Passant und verschwindet erst außer Sicht.
- Wird der Wagen geklaut oder gerammt oder flieht der Gast, bricht die Fahrt ab, niemand wird festgehalten.

Geklaut bleibt der Wagen ein Fahrdienst (Folie, Schild), auch im Spielstand und auf dem Hof; ausgebrannt ist das Schild weg. `-- --passengers=0` schaltet die Halte ab, die Autos fahren weiter.

## Prüfen und ansehen

`tools/check_ride_hail.gd` (`--fixed-fps 60`), Bilder ohne Stadt `tools/shot_cars.gd -- --marke=rueber --tuer=1 --blick=rechts,schild`, Bildfolge im Spiel `tools/film_ride_hail.gd`.

## Grenzen

Der Innenraum hinter der offenen Tür ist nur eine dunkle Fläche. Fahrer und Fahrgast sprechen nicht, der Spieler kann nicht mitfahren. Auf Straßen mit durchgehend geparkten Autos hält niemand in zweiter Reihe.
