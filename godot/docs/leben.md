# Straßenleben (Auftrag 55, Strang „life“, System `life`)

Das System macht den Platz lebendig, ohne dass ein anderes System davon wissen muss: **Wetter** (klar, bewölkt, leichter Regen,
Schauer, Gewitter, Morgennebel; weiche Übergänge, nasse Straße mit Pfützen, Regen, Donner), **Menschen am Platz** (Café-Gäste,
Gesprächsgruppen, Raucher vor Kneipen, Straßenmusiker, Betrunkene, Lieferanten), **Tauben und Krähen**, **Fensterlichter und
Fernseherflackern**, **Wind** (Papier weht, Rauschen, Laternenbrummen) und ein **Autoradio** mit drei Sendern. Alles ist erfunden
und selbst gebaut (Klänge: `tools/build_life_audio.py`, Herkunft in `assets/LIZENZ.md`).

## Aufbau

```
scripts/life/ambient/
  life_balance.gd    alle Stellwerte und je Teil ein Schalter (…_ENABLED)
  life_system.gd     das System: lädt die Teile, Takt, Ereignis weather_changed, Testmenü, Spielstand (Abschnitt „life“)
  weather_model.gd   reine Rechnung (RefCounted): Tagesplan aus Welt-Seed und Tag, weiche Übergänge, Nässe, Blitz und Donner
  rain_fx.gd         Regen: ein festes Netz um die Kamera, bewegt in shaders/rain.gdshader (RAIN_MAX_PARTICLES Striche)
  life_sound.gd      Regen-, Wind-, Donner-Töne, play_at() für Einzelklänge (Tauben, Krähen), alles auf den Bussen Ambience/Effects
  umbrellas.gd       Schirme, schneller gehen, Unterstellen an Ladeneingängen
  street_people.gd   Café-Gäste, Gruppen, Raucher, Musiker, Betrunkene, Lieferanten (echte Pedestrian-Figuren)
  pigeons.gd         Tauben und Krähen (drei MultiMeshes, Boids light)
  car_radio.gd       Autoradio (Taste Y)
  litter.gd          Papier im Wind (CPU-Teilchen)
  lanterns.gd        Laternen brummen nachts (3D-Klang an den nächsten Laternen)
tools/build_life_audio.py   erzeugt assets/audio/life/*.wav (numpy)
tools/check_life.gd         Prüfung (siehe unten)
```

`main.gd` hängt das System über `SYSTEMS` ein (`game.systems["life"]`, nach `cheats`). Jeder Teil darf fehlen: `life_system`
lädt `pigeons`, `street_people`, `car_radio`, `litter`, `lanterns` nur, wenn Datei und Schalter da sind (`parts` verrät, was läuft).

Start-Angaben (hinter `--`):

| Angabe | Wirkung |
|---|---|
| `--life=0` | ganzes System aus (Kern läuft wie vorher) |
| `--weather=klar\|bewoelkt\|nieselregen\|schauer\|gewitter\|nebel\|auto` | Wetter festhalten (`auto` = Tagesplan, Standard) |
| `--leute=0` | keine Menschen am Platz (`--leute=zeigen`: für Bilder, Musiker und Gruppe stehen gleich am Start) |
| `--tauben=0` | keine Tauben und Krähen |
| `--systems=life`, `none`, `all` | wie bei den anderen Systemen; `life` läuft auch allein (ohne Verkehr, ohne Spiel) |

## Wetter

* **Tagesplan:** Aus Welt-Seed und Tag würfelt `weather_model.gd` eine Folge von Abschnitten (2 bis 7 Spielstunden, `NEXT_WEIGHTS`).
  Gleicher Tag = gleiches Wetter, auch nach dem Laden (nichts davon steht im Spielstand). Nebel gibt es nur am Morgen
  (`FOG_HOURS`, `FOG_CHANCE_DAY`). Das Wetter hält sich über die Mitternacht: In 60 % der Fälle beginnt ein Tag mit dem Zustand,
  mit dem der Vortag (sein wirklicher Plan) aufgehört hat. **Neues Spiel (F9)** nimmt ein erzwungenes Wetter (Testmenü, `--weather=`)
  zurück, danach gilt wieder der Plan.
* **Übergänge:** Alle Werte (`cloud`, `rain`, `fog`, `wind`, `dark`, `storm`) laufen weich auf den Zielwert des Zustands
  (`TRANSITION_SECONDS` 55 s echte Zeit; der Regen setzt in `RAIN_RISE_SECONDS` ein). Böen schwanken um den Wind (`WIND_GUST_PERIOD`).
* **Nässe:** `wet` steigt im Regen in `WET_UP_SECONDS` (45 s) und trocknet in `WET_DOWN_SECONDS` (260 s); Pfützen (`puddle`) folgen verzögert.
* **Himmel und Licht:** `DayNight` bekommt nur über den Setter `day_night.set_weather(sky_values())` ein Wörterbuch `weather`. Es
  dämpft Sonne und Umgebungslicht, färbt den Himmel grau, macht Nebel dichter und hebt Lampen und Fenster an (`night_floor`),
  bei Blitz hellt es kurz auf. Ohne `weather` ist `DayNight` unverändert.
* **Boden und Wände:** `Mats.set_puddles(puddle, ripples)` (Pfützen als dunklere, glatte Flecken aus Rauschen, Ringe im Regen) und
  `Mats.set_facade_life(lit_share, tv_flicker, wet)` (Fenster, Fernseher, nasse Wände) setzen nur Shader-Parameter.
* **Regen (Auftrag 56):** ein einziges Netz aus `RAIN_MAX_PARTICLES` (2200) Strichen, das der Vertex-Shader um die Kamera fallen lässt: ein
  Zeichenaufruf, keine Simulation, kein Schatten. `rain_fx.gd` setzt nur Stärke, Wind, Helligkeit und die nächsten sechs Laternen
  (`RAIN_LAMP_*`, dort leuchten die Tropfen warm), und nur bei Änderung. Im Laden und ohne Regen aus (`visible_particles()` = 0). Wer die
  Kamera unter ein Dach stellt (Bahn, Bus), sendet `rain_shelter` mit `{on = true}` und danach `{on = false}`.
* **Gewitter:** Blitze (`LIGHTNING_ENABLED`) mit Flackern, Donner danach mit Verzögerung nach Entfernung (drei erzeugte Donner).
* **Ton:** zwei Regenschleifen (leicht, kräftig) werden nach Stärke übergeblendet, dazu die Windschleife. Im Laden und im Auto
  dumpfer (`MUFFLE_INDOOR_DB`, `MUFFLE_CAR_DB`).
* **Passanten:** Schirme (`UMBRELLA_SHARE` 60 % der Passanten in 70 m, höchstens `UMBRELLA_MAX` 14, Knoten `Regenschirm` an der
  Figur, Gruppe `life_umbrellas`), schnelleres Gehen (`HURRY_FACTOR`, vorher gemerkt und danach wiederhergestellt), bei kräftigem
  Regen stellen sich bis zu 6 an Ladeneingängen unter. Schirme gibt es für alle Figuren der Gruppe `pedestrians`, auch die der
  anderen Systeme. Weniger Leute: Die Menschen am Platz kommen bei Regen nicht und gehen weg.
* **Verkehr:** `traffic_sim.speed_scale` und `enabled_density` (kleine Schnittstelle, ohne `traffic` passiert nichts); beim
  Abschalten des Systems stehen beide wieder auf 1.

### Ereignis `weather_changed`

Wird gesendet, wenn sich Zustand, Regen, Nebel oder Bewölkung merklich ändern (höchstens alle 0,4 s):

```gdscript
Events.on("weather_changed", func(d: Dictionary) -> void:
    # d: state ("clear"|"cloudy"|"drizzle"|"shower"|"storm"|"fog"), name (deutsch), rain, cloud, fog, wind (Böe), storm, wet, puddle (0 bis 1)
    pass)
```

Wer das Wetter braucht (ein Händler, der bei Regen weniger verkauft, ein Spielstand, der Regen merkt), hört darauf und
liest `game.systems.get("life")` höchstens mit Nullprüfung: `weather_state()`, `rain_amount()`, `wind_amount()`.

## Menschen am Platz (`street_people.gd`)

Echte `Pedestrian`-Figuren (eigene Instanzen, Gruppe `life_people`, Namen `Leben<n>`), keine Doppelgänger. Das System plant alle
`PEOPLE_TICK` (2 s) höchstens **eine** neue Szene und hält alle zusammen unter `PEOPLE_BUDGET` (14). Nichts entsteht bei Regen
(`> 0,3`), vor der Nase des Spielers (unter 16 m) oder jenseits von `PEOPLE_RANGE` (90 m); wer weiter als 1,6 × Reichweite weg ist,
wird verabschiedet. Wer geht, geht erst weit weg (45 m) und wird erst unsichtbar entfernt.

| Szene | Wann | Was |
|---|---|---|
| Café-Gäste | 10 bis 22 Uhr | setzen sich an die Tische draußen (aus der Platzierung: `table` mit `chair` in 1,3 m), mit dem Sitzablauf der Figuren |
| Gesprächsgruppen | 9 bis 1 Uhr | 2 bis 4 im Kreis, Blick zur Mitte, Gesten und Lachen im Takt (`GROUP_LAUGH_EVERY`) |
| Raucher | 18 bis 3 Uhr | vor Kneipen, Bars, Clubs (Eingang aus `data/shops.json`), Rauchhaltung |
| Wartende | 8 bis 23 Uhr | stehen am Ladeneingang und sehen aufs Handy oder telefonieren (höchstens 3 gleichzeitig, selten) |
| Straßenmusiker | 17 bis 22:30 Uhr, in 75 % der Abende | Gitarre am Körper, Hut mit Münzen, Gitarrenschleife als 3D-Ton, **E am Hut** gibt 0,5 bis 2 € (sauber, sonst Schwarzgeld) |
| Betrunkene | 23 bis 4 Uhr | langsam, schwankend (`DRUNK_SWAY`) |
| Lieferanten | 6 bis 11 Uhr | Kisten in den Händen, bleiben kurz vor einem Laden |

Die Figuren gehören dem Teil; übernimmt das Spiel sie (Kampf, Verkauf, Flucht), gibt er sie frei (sie bleiben als gewöhnliche
Passanten, ohne Gitarre und Hut) und plant neu. Beim Abschalten des Systems werden alle entfernt (Gruppe leer, kein Knoten übrig).
Keinen Hund: dafür gibt es kein freies Modell.

## Tauben und Krähen (`pigeons.gd`)

14 Tauben und 2 Krähen, **ein** Schwarm mit einer Futterstelle (eine von bis zu fünf Stellen auf dem Gehnetz, die erste am Platz).
Gezeichnet mit drei `MultiMeshInstance3D` (Körper, zwei Flügel); keine Physik, keine Szenenknoten je Vogel, nichts wird gerechnet,
solange der Spieler weit weg ist (`PIGEON_ACTIVE_RANGE`).

* Am Boden: laufen, picken, gurren (3D-Ton, nur in Hörweite).
* Scheuchen: Spieler näher als 4,2 m (läuft er, 7 m), Fahrzeug unter 12 m und schneller als 3,5 m/s (Gruppe `traffic_vehicles`),
  Schuss (`weapon_fired`) und Verbrechen (`crime`, Stärke ab 20). Aufgescheuchte scheuchen Nachbarn mit.
* Flug: Boids light (Zusammenhalt, Abstand, Rückkehr zur Futterstelle), 3 bis 7,5 s, dann Landeanflug, oft an anderer Stelle.
* Bei kräftigem Regen (ab `PIGEON_RAIN_LEAVE` 0,6) suchen alle Schutz (sie fliegen ab und sind weg), unter 0,35 kommen sie wieder.
* Nachts (22 bis 5 Uhr) schlafen die Tauben (sie fliegen noch 5 s, dann unsichtbar); Krähen sind nur in manchen Nächten da
  (55 % der Tage, aus dem Tag gewürfelt) und krächzen selten. Alle Würfe aus einem eigenen Generator mit festem Samen.

## Fenster, Wind, Laternen

* **Fenster:** `WINDOW_LIT_BY_HOUR` (Anteil beleuchteter Fenster nach Stunde, bei Regen mehr), `TV_FLICKER_BY_HOUR` (blaues
  Flackern hinter einzelnen Fenstern am Abend): nur Shader-Parameter (`lit_share`, `tv_flicker`, `wet`) in `facade.gdshader`.
* **Wind:** `wind_amount()` ist die Böe aus dem Modell (0 bis 1). Daran hängen das Rauschen (`wind.wav`), das Papier und die Neigung
  des Regens.
* **Papier (`litter.gd`):** höchstens `LITTER_MAX` (24) Zettel als CPU-Teilchen um den Spieler, nur bei Böen ab `LITTER_WIND_MIN`,
  nicht bei Regen über `LITTER_RAIN_MAX` und nicht im Laden; Richtung dreht mit der Tageszeit.
* **Laternen (`lanterns.gd`):** nachts (18:30 bis 6:30) brummen die nächsten drei Laternen in 16 m leise (100 Hz mit Obertönen).

## Autoradio (`car_radio.gd`)

Im Auto spielt ein Sender (drei Schleifen, je unter 90 s, 22 kHz mono, erfunden: **Radio Rheinblick** ruhiger Beat, **Stadtfunk
Nachrichten** Gemurmel ohne Wörter, **Kammerklang** Klassik-ähnlich). **Y** wechselt: Sender 1, 2, 3, „Radio aus“, wieder von vorn
(Hinweis im Bild). Bei Schaden am Auto (`vehicle.damage`) ab 35 dumpfer (Tiefpass), ab 70 fällt das Radio aus. Ausgestiegen ist es
still. Der gewählte Sender liegt im Spielstand (Abschnitt `life`, Schlüssel `radio`). Eigener Bus „Radio“ (wird mit dem Teil entfernt).

## Testmenü (F2)

Gruppe **Wetter**: ein Knopf je Zustand (klar, bewölkt, leichter Regen, Schauer, Gewitter, Nebel), „automatisch“ (zurück zum
Tagesplan), „Blitz und Donner“. Gruppe **Leben**: Gesprächsgruppe, Raucher, Wartender, Straßenmusiker, Betrunkener, Lieferant, Café-Gäste
(je „vor dir“), „Leute wegschicken“, „Tauben auffliegen lassen“, „Radiosender wechseln“; Orte „Zu den Tauben“ und „Zum Straßenmusiker“.

## Kosten

Gemessen ohne Bild (Dummy-Renderer, Gewitter am Platz, 8 Figuren des Teils): zusammen etwa 0,2 ms je Bild für alle Teile
(Wetter und Himmel 0,06 ms, Tauben 0,12 ms, Menschen 0,003 ms; Schirme alle halbe Sekunde 0,3 ms, Planung alle 2 s unter 0,01 ms).
Der Regen kostet einen Zeichenaufruf mit 2200 schmalen Strichen, nur bei Regen und draußen. Tauben und Menschen
rechnen nur in der Nähe des Spielers (`PIGEON_ACTIVE_RANGE`, `PEOPLE_RANGE`), nichts wird dauernd neu angelegt.

## Prüfen

`godot --headless --path godot --script tools/check_life.gd` (Teile): Wetter als Rechnung (Tagesplan fest, Übergänge weich, Nässe,
Blitz und Donner); Wetter im Spiel (Regenteilchen unter der Obergrenze, Himmel, Boden-Shader, Schirme nur bei Regen und höchstens
`UMBRELLA_MAX`, schneller gehen und danach wieder normal, Verkehr, Ereignis, Abschalten ohne Reste, **Speicher stabil nach zehn
Wetterwechseln**); Tauben (Zahl, Aufscheuchen, Landen, Schuss, Nachtschlaf, Krähen nicht jede Nacht, Abschalten); Menschen (jede
Szene, Sitzen, Gruppe, Musiker mit Trinkgeld, Obergrenze, nichts bei Regen, Abschalten); Radio; Fenster, Papier, Wind, Laternen;
Testmenü; Lauf allein, mit `--systems=none`, mit `--life=0`; Randfälle (freigegebene Figuren in Listen, Fahrzeug ohne `speed`,
kaputte Radio-Werte im Spielstand, unbekannte Wetternamen, Neues Spiel mitten im Gewitter) und ein Dauerlauf mit allen Systemen
(Wetter springt durch alle Zustände, Leute entstehen und werden entfernt, der Spieler springt über die Karte). Außerdem `check_game`, `check_systems`, `check_together`, `load_all.gd -d`.

## Was nicht gebaut ist (Grenzen)

* **Bäume wiegen sich nicht:** Der Baum-Shader hat keinen Haken für Wind; das wäre ein Eingriff in `world`/`mats` außerhalb dieses Strangs.
* **Keine Tropfen auf der Kamera**, kein Spritzen am Boden (nur Pfützenringe im Shader), kein Hund (kein freies Modell).
* **Keine zusätzlichen Müllcontainer:** In der Welt stehen schon `bin240`, `glasscont` und `litter` aus der Platzierung.
* Der Verkehr wird bei Regen nur langsamer und dünner, nicht anders gesteuert (kein Aquaplaning, keine Scheibenwischer).
* Gesprächsgruppen und Gäste reden nicht (kein Ton, nur Gesten); der Betrunkene ruft nichts.
* Die Windschleife kennt keine Richtung (Mono, überall gleich laut).

## Spaziergänger mit Richtung (19.12.2026)

`Pedestrian._pick_target` wählt die Richtung eines Spaziergangs nicht mehr völlig zufällig: `_wander_angle` nimmt die bisherige Richtung (`_walk_heading`) und vergleicht
`Balance.WANDER_CANDIDATES` Richtungen darum (± `WANDER_TURN`); gewinnt die, deren Ziel auf dem Netz am weitesten liegt, mit Abzug fürs Abbiegen (`WANDER_TURN_COST` m je rad),
selten (`WANDER_UTURN_CHANCE`) mit Kehrtwende. So gehen Passanten Straßen entlang und enden nicht ständig an Wand oder Kante. Aus mit `Balance.WANDER_PURPOSE := false`.
Gemessen nur grob (zehn Figuren, 120 s, nicht aussagekräftig); die Wirkung im Spiel ist ungesehen.

