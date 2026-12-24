# Wasser: der Rhein und die Pfützen (Auftrag 67)

Zwei Teile des Systems `details`, beide unter `scripts/details/water/`, alle Werte in `water_balance.gd`. Mit `-- --details=0` steht
wie früher die unsichtbare Wand am Ufer und niemand kommt ins Wasser.

## Was man erlebt
- **Hinein:** übers Geländer klettern (Leertaste), mit dem Auto durchs Geländer brechen (ab `RAIL_BREAK`, darunter hält es), hineingeworfen
  werden oder eine Treppe hinuntergehen. Das Geländer steht in Feldern zu 2,4 m, gebrochene Felder flicken sich, wenn niemand hinsieht.
- **Schwimmen:** Die Augen liegen knapp über dem Wasser, die Hände ziehen Brustzüge, die Strömung trägt nach Norden (−z, am Ufer langsamer).
  Umschalt schwimmt schneller, nach einer Weile wird man träger. Ertrinken gibt es nicht. Waffe, Handy und Getragenes sind weggesteckt.
- **Heraus:** Treppe, Leiter oder Reifen am Kai, spätestens alle 17 m einer. Einfach darauf zuschwimmen oder E.
- **Am Kartenrand** drückt eine Gegenströmung zurück, die Randwand dahinter bleibt als letzte Sicherung.
- **Personen** treiben kurz, schwimmen zum nächsten Ausstieg, klettern hinaus und laufen nass davon. Tote treiben. Beamte bleiben am Kai.
- **Autos** schwimmen einige Sekunden, laufen vorn zuerst voll und gehen mit der Nase voran unter. Motor aus, kurz vor dem Ende steigt der
  Spieler von selbst aus (vorher jederzeit mit E). Zweiräder sinken, Kisten, Flaschen und Stühle treiben.
- **Pfützen:** Reifen spritzen das Wasser nach außen, wer daneben steht, erschrickt und bekommt dunkle, nasse Kleidung. Danach zieht das Auto eine
  nasse Spur. Zu Fuß platscht es.

## Aufbau
| Datei | Aufgabe |
|---|---|
| `water_area.gd` | Umriss (`placement["water"]`), Ufer als Weg in Metern (`frame(s)`, `shore(p)`), Strömung `flow(p)`, Ausstiege `exits` |
| `river_water.gd` | der Teil `water`: bemerkt, was hineinfällt, und reicht es weiter |
| `shore_rail.gd` | Geländer, Kaimauer, Treppen; ersetzt die Wand aus `world_bounds.gd` (Gruppe `shore_wall`) |
| `swim.gd` | der Spieler im Wasser, hängt als `player.ride` am Spieler (`player_mode()` meldet „swim“) |
| `river_swimmer.gd` | Personen, hängt als `Pedestrian.climber` an der Figur |
| `floaters.gd` | Auftrieb an vier Ecken für alles, was ein Starrkörper ist |
| `splash_fx.gd` | Spritzer, Ringe, Schaum und Klang aus festen Vorräten, `SplashFx.current` darf fehlen |
| `shaders/water_fan.gdshader` | Wasserfächer am Reifen: flache Haut, die ausfranst und zerfällt; ein Stück je Radweg (`SplashFx.side`) |
| `puddles.gd` | der Teil `puddles`; `depth_at(x, z, stand)` rechnet dieselbe Pfütze wie `ground.gdshaderinc` |

**Wer die Pfützen im Bodenshader ändert, zieht `depth_at` nach** (Rauschen, Schwelle `edge`), sonst spritzt es neben dem Wasser.

## Erweitern
- **Neue Art, die treibt oder sinkt:** eine Zeile in `FLOAT` (`lift` über 1 schwimmt; `flood` Sekunden bis vollgelaufen, `lift_end` danach).
  Die Art kommt aus `kind` des Körpers oder aus der Marke `water_kind`.
- **Neuer Ausstieg:** Art in `EXITS` (Reichweite, Dauer, Text), Orte liest `WaterArea.setup` aus denselben Maßen wie `world_builder.gd`.
- Ereignisse: `swim_started`, `swim_ended`, `person_in_water`, `vehicle_in_water`, `thing_sunk`, `person_splashed`.
- Nass machen darf jeder: `PersonModel.soak(model, 0..1)`, es trocknet in `WET_TIME`.

## Prüfen und ansehen
```bash
godot --headless --path godot --fixed-fps 60 --script tools/check_water.gd -- --nur=ufer,spieler
#   Teile: ufer, spieler, auto, leute, dinge, pfuetzen; beamte nur allein starten (lädt Fahndung und Wetter mit, die stören die übrigen Teile); --spur druckt den Verlauf
… --rendering-driver vulkan --resolution 640x360 --script tools/shot_water.gd -- --aus=/abs/ordner --was=schwimmen,raus,auto,leute,dinge,pfuetze
```
`tools/shot_puddle.gd -- --aus=…` zeigt den Reifen in der Pfütze ohne Stadt (eine Minute).
Im Spiel: Testmenü, Gruppe „Details“ („Ins Wasser“, „Auto vor dem Geländer“, „Nächste Pfütze“) und der Ort „Rheinufer“.
Klänge neu rechnen: `python3 tools/build_water_audio.py`, danach `--import`.

## Kosten (CPU, headless gemessen, keine Bildrate)
- Fluss: rund 45 µs je Physikschritt mit wenigen Körpern, 320 bis 550 µs mit der Obergrenze von 24 (einmalige Spitze 5 bis 16 ms beim Anlegen).
- Pfützen: 60 bis 90 µs je Schritt bei vollem Regen mit fahrendem Auto, im Trockenen ruht der Teil.
- Feste Vorräte: 28 Wasserfächer in einem Zeichenaufruf, die übrigen Spritzer in `SplashFx.POOLS`. In „Niedrig“ fehlt nur der Dunst.

## Offen
- Alles nur an Standbildern beurteilt: Bewegung, Klang und Bildrate hat niemand live erlebt.
- Der Blick aus dem Auto, während es untergeht, ist nicht als Bild geprüft (die Bildfolge zeigt es von außen).
- Boote anfassen, tauchen und ans andere Ufer schwimmen gibt es nicht; die Strömung kehrt vorher um.
