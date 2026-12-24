# Details an Autos und Zweirädern

Teil von Auftrag 67. Fünf Dinge, die ein Auto weniger wie eine Kulisse wirken lassen: schwarze Bremsspuren, platte Reifen, Türen und Hauben,
die aufspringen, Autotüren beim Ein- und Aussteigen und brennende Zweiräder. Die Teile hängen im System `details` (Liste `PARTS` in
`scripts/details/details_balance.gd`), jeder darf fehlen (`-- --details=marks,tires` lädt nur diese).

## Bremsspuren (`details/car_marks.gd`)
Blockiert oder rutscht ein Rad (`Vehicle.wheel_slip`), zieht es einen dunklen Streifen auf den Boden, dazu weicher Rauch. Ein einziges
Netz mit 3200 Vierecken läuft im Kreis: Die ältesten verschwinden. Auf Gras entsteht nichts (`LawnMap`, einmal im Hintergrund gerechnet).

## Platte Reifen (`details/tires.gd`)
Ein Schuss oder Stich in ein Rad lässt die Luft heraus, bei fahrbaren Autos, geparkten und im Verkehr (auch Streifen). Das Auto sackt über
dem Rad ab (`CarSag`), der Reifen liegt breit auf, das fahrbare zieht zur Seite und wird langsamer (`TIRE_FLAT_*` in `physics_balance.gd`),
Verkehr fährt langsamer weiter (`PACE`). Die nackte Felge sprüht Funken.

## Türen, Haube, Klappe (`scripts/panels/`, `details/car_panels.gd`)
- **Fugen:** `tools/build_car_panels.py` liest sie aus denselben Maßen, mit denen `build_cars.py` die Modelle baut, und schreibt
  `data/car_panels.json`. **Nach einem neuen oder geänderten Automodell dieses Skript laufen lassen.** Kein Eintrag heißt: keine beweglichen Teile
  (Löschfahrzeug, Mannschaftswagen). Die hintere Seitentür des Kastenwagens ist eine Schiebetür und bleibt zu.
- `PanelCut` sortiert damit jedes Dreieck der Karosserie einem Teil zu, `PanelBay` baut, was dahinter zu sehen ist (Sitze und Armaturen,
  Motorraum, Kofferraum), `PanelRig` bewegt die Teile. Am heilen Auto gibt es nichts davon: Das Netz bleibt ein Stück.
- **Regeln** stehen in `RULES` (`car_panels.gd`): ab welchem Stoß in m/s an welcher Stelle etwas aufspringt (`spring`), abreißt, wenn es schon
  lose ist (`tear`), oder sofort (`tear_new`). Lose Teile sind Pendel am Scharnier: Trägheit, Schwerkraft, Fahrtwind, Anschläge.
  Eine offene Haube reißt der Wind ab 24 m/s nach 1,6 s ab. Abgerissen fliegt das echte Blech mit seinen Beulen.
- Flächen erkennt der Code an ihrem Namen (`paint`, `glass`, …), nie an der Art des Materials; UV2 bleibt stehen. Werte am Karosserie-Netz
  (`schmutz`, `wischen`) bekommen die Teile mit (`PanelRig.SHARED`, neue Werte dort eintragen).
- `Vehicle.show_body()` ist nach jeder Änderung an `car_damage` zu rufen, nie `body_mi.mesh = …` von Hand: Sonst behalten lose Teile ihr altes Netz.
  Innen läuft das über `CarDamage.show_on` (verteilt mehrere kaputte Autos auf Bilder); `show_body(true)` zeigt es sofort, für Türen, die gerade auf- oder zugehen.

## Türen beim Ein- und Aussteigen
Ereignis `car_door {node, kinds, hold}`: `node` ist ein fahrbares Auto oder ein Körper des Verkehrs, `kinds` sind `door_l`, `door_r`, `door_rl`,
`door_rr`, nach `hold` Sekunden fällt die Tür zu. Es kommt von der Streife (Aus- und Einsteigen), vom Autoraub und von geräumten Wagen; der
Spieler läuft über `vehicle_entered` und `vehicle_exited`. Streifen und Aufschrift eines Einsatzwagens (`TrafficEmergency.coat`) gehen mit der
Tür mit. Weiter weg als die nahe Ansicht des Verkehrs bewegt sich nichts.

## Brennende Zweiräder (`details/bike_fire.gd`, Werte `bike_fire_data.gd`)
- **Zünden:** Schüsse in den Tank (Moped 4, Motorrad 5 mit der Pistole), ein Feuer daneben (Rad nach rund 5 s), eine Explosion. Einen Molotow gibt
  es im Spiel nicht; käme einer, reicht ein `Blaze` am Boden. Auch Räder am Straßenrand, die nur ein Bild sind, fangen Feuer.
- Das Feuer ist ein gewöhnliches `Blaze`: Leute verbrennen sich daran, gelöscht wird nur über `fire_douse`. Rechtzeitig gelöscht verpufft nichts.
- Der Fahrer springt ab; geht der Tank unter ihm hoch, brennt er mit 45 % selbst. Der Spieler steigt sofort ab.
- Moped und Motorrad verpuffen nach rund 8 s (angeschossen schneller) mit einer Druckwelle von rund 0,4 eines Autos. Danach fehlen die Reifen,
  Kunststoff und Sattel sind herabgesackt, das Gerippe fällt um und bleibt wie andere Wracks liegen (`RunOver`).
- **Neue Art:** eine Zeile in `KINDS`. Höchstens fünf brennen zugleich.

## Prüfen und ansehen
```bash
godot --headless --path godot --fixed-fps 60 --script tools/check_car_details.gd -- [--nur=spuren,reifen,teile,streife,rad]
… --script tools/shot_car_details.gd -- --out=/abs --mode=marks|flat|doors|police|bike --modell=klein,van      # ohne Stadt
… --script tools/shot_car_details_live.gd -- --aus=/abs --was=spur,platt,teile,streife,rad                      # in der Stadt
```

Die Prüfung (85 Punkte) rechnet gut 60 s, auf der geteilten Maschine dauert sie rund 90 s. Gesehen: alle fünf Szenen als Standbilder in der Stadt
(15 Uhr), dazu die Bögen ohne Stadt.

## Kosten
Rechenzeit der Teile je Bild (Hauptfaden, gemessen in der Prüfung auf einer stark belegten Maschine, Mittel / Spitze in µs):
Spuren 120 / 4421, Reifen 38 / 4037, Türen 4 / 1168, Zweiradbrand 78 / 6026. Einzeln gelaufen lagen die Mittelwerte bei 30–50, 7–11, 2–5 und
rund 35. Die Spitze beim Zweirad ist das Umhängen der Netze beim Schmelzen (gerechnet wird im Hintergrund). Nicht gemessen: das
Zerlegen einer Karosserie beim ersten Aufspringen und die Bildrate.

## Offen
- Klänge (Knall, Zischen, Felge, Klappern, Schloss, Verpuffen) sind gerechnet und gemessen, gehört hat sie niemand. Bewegung nur als Standbilder gesehen.
- Löschfahrzeug, Mannschaftswagen und die Schiebetür des Kastenwagens haben keine beweglichen Teile.
- Brennende Zweiräder stehen nicht im Spielstand: Nach dem Laden ist das Wrack weg.
- Steht ein ganzer Fahrradständer beisammen, brennt nach und nach jedes Rad ab.
