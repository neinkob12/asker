# Fahrphysik und Unfallfolgen (Auftrag 55, Strang `physics`)

Alles, was Autos, Gegenstände und Körper beim Fahren, Anstoßen und Stürzen tun, ohne dass ein anderes System davon wissen muss.
Alle Zahlen stehen in `scripts/physics_balance.gd` (Klasse `PhysicsBalance`, Einheiten Meter, Sekunden, m/s, Kilogramm). **Jede Neuerung
hat einen Schalter `*_ENABLED`**; steht er auf `false`, gilt das Verhalten von vor Auftrag 55. Die alten Auto-Werte (Schaden, Rauch,
Beulen) bleiben in `Balance.CAR_*`.

## Dateien

| Datei | Was |
| --- | --- |
| `scripts/vehicle.gd` | Fahrmodell, Getriebe, Haftung, Stabilisator, Unfall (`take_hit`), Brand und Explosion (Zustand des Autos) |
| `scripts/contact/car_outline.gd` | Körper der Karosserie aus dem gezeichneten Umriss, ohne Spiegel (`docs/kontakt.md`); nach neuen Modellen `tools/build_outlines.gd` |
| `scripts/car_fx.gd` | Unfallfolgen als statische Helfer: Teile (Pool), Glas, Reifen, Feuer, Druckwelle, Tunnelblick |
| `scripts/car_damage.gd` | Karosserie: Beulen, Haube, Kennzeichen, Lücken für Teile (`lose_part`), Verkohlen (`char_all`) |
| `scripts/car_glass.gd`, `shaders/autoglas.gdshader` | Scheiben eines Autos, jede für sich: Risse, Löcher, Bröckeln, Splitter im Rahmen, Innenraum |
| `scripts/car_wheel.gd`, `shaders/felge.gdshader` | ein gezeichnetes Rad: lenken, drehen, platt, verwischte Felge bei Tempo (Spielerauto und Verkehr) |
| `scripts/phys_props.gd` | Gegenstände: Schlaf, Tempogrenze, Rückholen aus dem Boden, parkende Autos ruckeln |
| `scripts/ragdoll.gd` | Gelenke, Ruhe, Boden, **`apply_impact`** |
| `scripts/fall_damage.gd` | Sturzschaden des Spielers (Aufruf in `Player` beim Landen) |
| `scripts/phys_budget.gd` | zählt alle aktiven Zusatzkörper (`PHYS_BUDGET`), F3 zeigt „Physik n/150“ |
| `scripts/physics_cheats.gd` | Testmenü-Gruppe „Physik“ |
| `tools/check_car_looks.gd` | Prüfung Räder, Verkehr, Blech, Scheiben (`--nur=raeder,verkehr,blech,scheiben`), Bilder und Film: `tools/film_car.gd` |
| `tools/check_physics_plus.gd` | Prüfung (ohne Bild, ohne Welt-Aufbau, etwa 80 s) |

Das `glass.gd` aus der Aufgabe ist die Glas-**Oberfläche** (Look „Glas“ der Anzeige), nicht das Autoglas; das Autoglas sitzt in
`car_glass.gd` (Zustand und Netz) und `car_fx.gd` (`glass_crash`, `glass_shot`, `glass_thrown`: wer wann was abbekommt).

## Räder (Auftrag 63)

* **Warum sie eierten:** Das gezeichnete Rad hing am `VehicleWheel3D`, das sich selbst dreht, und war um den Federweg nach oben verschoben. Die Verschiebung drehte sich
  mit: Die Nabe lief im Kreis (gemessen 34 bis 56 mm bei allen elf Modellen). Die Netze selbst sitzen auf der Nabe (0,00 mm). Jetzt hängt das Bild (`CarWheel`) am Auto, das
  Physikrad liefert nur Lage und Drehzahl. Wandern der Nabe längs: 0,1 bis 0,4 mm.
* Aufbau `CarWheel`: Nabe → `steer_node` → `spin_node` (Netz) und `disc` (Scheibe mit den gemittelten Farben der Felge, je Ring einmal aus dem Netz gerechnet). Ab mittlerem
  Tempo blendet die Scheibe ein; ein Bild dreht das Netz nie um mehr als einen Bruchteil der Speichenteilung, sonst liefe das Rad scheinbar rückwärts.
* Die Wagen des Verkehrs nehmen dasselbe Rad und lenken vorn mit (`TrafficBody._steer_from_path`). Ab 30 m sind die Räder ins Modell gebacken und stehen.

## Fahrverhalten

* **Haftung mit Schräglauf:** Aus Längs- und Quertempo, Gierrate und Radeinschlag wird für Vorder- und Hinterachse der Schräglaufwinkel
  gerechnet. Bis `SLIP_PEAK` (≈ 7°) voll Haftung, ab `SLIP_FULL` (≈ 26°) nur noch `GRIP_SLIDING`. Die Haftung läuft geglättet
  (`grip_front`, `grip_rear`) und wird jeden Schritt als `wheel_friction_slip` je Rad gesetzt. Unter `SLIP_MIN_SPEED` zählt sie nicht (Rangieren).
* **Gewichtsverlagerung:** `a_long` verschiebt die Haftung: Bremsen lädt die Vorderachse, Gasgeben die Hinterachse (`TRANSFER_LONG`).
  Die Federung der Räder verlagert das Gewicht schon von selbst, das hier verstärkt es; das Nicken des Aufbaus im Bild bleibt wie vorher.
* **Stabilisator:** Rückstellmoment gegen Wanken (`ANTI_ROLL_K`), das ab ≈ 20° nachlässt und bei ≈ 46° ganz weg ist. Nach einem Seitenstoß
  ab `ROLLOVER_IMPACT` ist er `ROLLOVER_FREE_TIME` aus und das Auto bekommt einen Drehstoß: Ein Überschlag ist dann möglich.
  Der Schwerpunkt liegt tief (`COM_HEIGHT`), bei normaler Fahrt kippt nichts (Prüfung: Kreis bei 50 km/h, Wanken unter 1°).
* **Lenkung nach Tempo:** Der Einschlag ist so begrenzt, dass die Querbeschleunigung `STEER_LAT_G` nicht überschritten wird
  (0,55 rad bei 5 m/s, 0,04 bei 30 m/s); die Lenkgeschwindigkeit sinkt mit dem Tempo.
* **Handbremse:** Hinterachse verliert Haftung (`HAND_REAR_GRIP`), Hinterräder bremsen, mit gezogener Handbremse darf auch bei Tempo
  voll eingeschlagen werden (`HAND_STEER`): Das Heck bricht aus, das Auto driftet (`slip_angle` im Auto zeigt den Winkel). Nach dem Lösen kommt
  die Haftung in `HAND_RECOVER` Sekunden zurück.
* **Getriebe:** fünf Gänge (`GEAR_TOP`), Drehzahl `engine_rpm` 0..1 (für einen Motorton), Drehmomentkurve `TORQUE_CURVE`, Schaltpause
  `SHIFT_TIME`, Rückwärtsgang mit eigener Tempogrenze. `ENGINE_GAIN` gleicht Kurve und Pausen aus (Van: 0–100 km/h in 8,7 s).
* **Bremsen:** vorn 1,22-fach, hinten 0,78-fach. Drehen die Räder deutlich langsamer als das Auto fährt (`LOCK_SLIP`), greift das ABS (Bremskraft
  × `ABS_RELEASE`, `abs_active`). Modelle ohne ABS (`ABS_MODELS`, hier der Kleinwagen) treten fester (`NOABS_BRAKE_GAIN`) und blockieren: Haftung
  × `LOCKED_GRIP`, `skidding`. Hinweis: Mit der Haftung 3,2 der Reifen blockiert bei normalem Bremsen nichts (größter Radschlupf in
  der Prüfung 0,06); das Blockieren zeigt sich bei der Handbremse und beim Rutschen.
* **Widerstände:** Rollwiderstand (`ROLL_RESIST`), Luftwiderstand aus Fläche und `AIR_DRAG_CD`, Schubbremse beim Gaswegnehmen. Die
  Dämpfung der Projekteinstellungen (0,1 je s) ist für Autos abgestellt (`DAMP_MODE_REPLACE`), sonst bremste sie doppelt.
  Hangabtrieb macht die Engine selbst: ohne Gas und ohne Bremse rollt das Auto bergab, das geparkte Auto steht auf der Parkbremse.

### Auftrag 56: Ruhelage, Bordstein, sportlicher

* **Kein Wackeln beim Einsteigen.** Früher fiel ein neu erzeugtes Auto aus rund 25 cm Höhe in seine viel zu weich gedämpften Federn und schwang
  zwei Sekunden nach. `Vehicle.place(xf)` sucht jetzt den Boden unter jedem Rad und setzt das Auto genau in die Ruhelage der Federn, auch schräg
  oder halb auf dem Bordstein. Zwei Eigenheiten der Engine sind eingerechnet: Sie zählt vom Einfedern nur den Anteil (r + Feder) / (2r + Feder)
  (`_ray_gain`), und im ersten Schritt trägt noch keine Feder (kleiner Gegenschwung). `main.spawn_vehicle(model, paint, xf, velocity, ignore)` ist der
  eine Weg, ein Auto in die Welt zu stellen. Gemessen: vorher 342 bis 462 mm Schwingung, jetzt höchstens 2,3 mm.
* **Dämpfung** (`SUSP_COMPRESSION`, `SUSP_RELAXATION`): rund die Hälfte bis drei Viertel der kritischen, vorher ein Zehntel.
* **Bordstein trifft nur Räder und Federn.** Das Bremsen und Kippen kam daher, dass der Radstrahl die senkrechte Seite der Kante traf und die Engine
  das als Boden nahm. `_skip_curb_face` erkennt solche Kontakte (Normale flacher als `CURB_FACE_NORMAL`) und nimmt ihren Stoß zurück; die Feder hebt
  das Auto dann über die Kante. Die Kollisionsform der Karosserie beginnt erst 30 cm über dem Boden. Gemessen über alle Modelle bei 10 bis 80 km/h, frontal, schräg
  und streifend: Tempoverlust bis 13 % → höchstens 1 %, Ruck bis 2,3 g → höchstens 0,6 g, Neigung höchstens 4,9°, kein Schaden, kein Ereignis.
* **Drift bleibt fangbar** (`DRIFT_CATCH_*`): Ab 20° Schwimmwinkel hilft ein Gegendrehmoment. Ein Zug an der Handbremse bei 60 km/h gibt 41 bis 46°
  und ist nach 0,7 s gefangen (vorher drehte sich das Auto auf 87°).
* **Schaltstufen** (`GEAR_PULL`): unten kräftig, oben ruhiger, dazu ein Motorton aus der Drehzahl (`ENGINE_SOUND_*`) und Bremslicht.
* **Kamera** (`CAM_*`): Sichtfeld wächst mit dem Tempo, die Kamera fällt beim Beschleunigen zurück, schaut in den Drift und legt sich leicht in die Kurve.
* **Jedes Modell fährt anders** (`CarModels.SPECS`: Kraft, Höchsttempo, Querbeschleunigung, Lenkung, Härte, Neigung). 0 auf 100 km/h: Coupé 4,3 s,
  Kompakt 5,6, Limousine 6,9, SUV 7,9, Taxi 8,3, Kombi 8,7, Van 10,1, Klein 13,0, Löschfahrzeug 16,7.

Prüfung: `godot --headless --path godot --fixed-fps 60 --script tools/check_autos.gd -- [--nur=modelle|ruhe|fahren|bordstein|welt]`.

## Unfall

`Vehicle._integrate_forces` misst beim ersten Kontakt mit Hartem den Aufprall (Geschwindigkeitssprung am Auto, m/s) und ruft verzögert
`take_hit(impact, world_point, collider)`. Bewegte Gegenüber zählen mit ihrem Massenanteil und ihrer Relativgeschwindigkeit.

| Stufe (`Vehicle.Severity`) | Aufprall | Folgen |
| --- | --- | --- |
| `SCRATCH` | ab 2,5 m/s | Kratzer, Beule (altes Verhalten) |
| `DENT` | 5 | Ereignis `vehicle_crashed` |
| `HEAVY` | 10 | Glas bricht (ab 7 gesprungen, ab 12 heraus), Stoßstange (ab 7,5), Tür (Seitenstoß ab 12) fallen ab |
| `SEVERE` | 16 | Reifen kann platzen (ab 14, Seite des Aufpralls) |
| `TOTAL` | 24 | meist 100 Schaden: Wrack |

* **Beulen** wie bisher (`CarDamage.dent`), dazu Lücken, wo Teile fehlen (`lose_part`).
* **Teile:** `CarFx.drop_part` erzeugt einen `RigidBody3D` (Ebene 32, Gruppe `car_parts`); höchstens `PARTS_MAX`, das älteste verschwindet zuerst,
  jedes nach `PART_LIFE` Sekunden (schrumpft weg). Ereignis `car_part_lost`.
* **Haube** (Auftrag 63): `_buckle` knickt sie wie ein Zelt, fest an Scharnier, Vorderkante und Kotflügeln. Vorher drehte sich alles oberhalb der halben Höhe mit hoch, auch
  Grill und Scheinwerfer: schwarze Rechtecke über der Haube. **Kennzeichen** folgen als Ganzes (ihre Lagen liegen 1 mm übereinander) und gehen mit der Stoßstange ab.
* **Glas** (Auftrag 63, `CarGlass`): Jede Scheibe hat ihren Stand (`WHOLE`, `CRAZED`, `OPEN`). Die Frontscheibe ist Verbundglas: Spinnennetz vom Treffer aus, bei schwerem Aufprall ein
  Loch mit milchigem Rand; ein Schuss macht ein rundes Loch mit kurzen Rissen, erst mehrere brechen sie auf. Seiten- und Heckscheiben krümeln und fallen heraus, es bleiben Splitter im
  Rahmen und Krümel auf der Straße (höchstens 14 Haufen). **Die Fläche bleibt immer deckend:** Wo Glas fehlt, rechnet der Shader den Innenraum selbst (Armaturenbrett, Lenkrad, Sitze,
  gegenüberliegende Fenster). `glass_level` (0 bis 2) ist weiter der gröbste Stand; Spielstände merken sich jede Scheibe (`panes`), alte laden über die Stufe.
  Schwellen in `physics_balance.gd` (`GLASS_*`). Grenze: Nur echte `Vehicle` haben das, parkende Autos und der Verkehr zeigen bei Schüssen keine Risse.
* **Reifen:** `wheel_flat[i]`: Haftung × `TIRE_FLAT_GRIP`, zusätzliche Bremse, niedrigeres Rad im Bild, ein platter Vorderreifen zieht
  das Lenkrad zur Seite (Prüfung: 9 m Abweichung nach 3 s bei 40 km/h gegen 0). Ereignis `tire_burst`. Deterministisch gewürfelt (`_rng` je Auto).
* **Brand und Explosion** (`FIRE_*`, `EXPLODE_*`): Bei 100 Schaden ist das Auto ein Wrack (`wrecked`, Motor tot). Nach `FIRE_DELAY` brennt es
  (Flammen, Licht, schwarzer Rauch, Ereignis `vehicle_burning`; sitzt der Spieler drin, nimmt er Schaden je Sekunde). Nach `EXPLODE_DELAY` explodiert
  es mit Wahrscheinlichkeit `EXPLODE_CHANCE` (Ereignis `vehicle_exploded`, Signal `exploded`): Passanten im Radius nehmen Schaden (`take_hit`), weiter
  weg erschrecken sie (`panic`), leichte Körper und Autos fliegen, der Spieler zu Fuß nahebei nimmt Schaden (`take_damage`), der Fahrer nimmt
  `EXPLODE_DRIVER_DAMAGE` und wird ausgeworfen (Ereignis `vehicle_exit_request`, `main.gd` steigt aus). Das **Wrack bleibt**, Lack schwarz, brennt
  `FIRE_BURN_TIME` weiter.
  Zerschossene Motoren, Vorwarnung, Kettenreaktion und Wracks: `autobrand.md`.
* **Fahrer:** Ab `DRIVER_HURT_MIN` verliert der Spieler im Auto Gesundheit (`GameState.hurt`), die Kamera ruckt nach oben (`CAM_KICK`), ab `TUNNEL_MIN_IMPACT`
  dunkelt ein Tunnelblick das Bild ab (`TUNNEL_TIME`).
* Signale am Auto: `damaged(amount, total)`, **`crashed(impact, collider)`**, `exploded(vehicle)`, `burning_started(vehicle)`.

## Gegenstände und Budget

* Jeder Körper schläft nach `PROP_REST_TIME` Ruhe von selbst ein (`PROP_REST_SPEED`, `PROP_REST_SPIN`), Geschwindigkeit gedeckelt auf `PROP_MAX_SPEED`,
  unter `PROP_KILL_Y` kehrt ein durchgefallener Gegenstand an seinen Platz zurück. Schwere Autos schieben wie bisher (Massen in `Balance.PROP_SPECS`).
* **Fehlt eine Art in der Karte**, gibt es keinen Absturz: Stuhl, Tisch und Obstkiste kommen aus dem Code (`front_models.gd`), der Kasten aus `beer_crate.gd`,
  alles andere wird ein Klotz mit Warnung (`PhysProps.has_model`).
* **Parkende Autos ruckeln:** Rammt ein Fahrzeug ein geparktes Auto, kommt das Ereignis `parked_car_hit`; `PhysProps` lässt das Bild des Autos
  (Instanz im MultiMesh) kurz in Stoßrichtung schwingen und sich ein wenig drehen. Die Kollisionsform bleibt fest.
* **`PHYS_BUDGET`** (150): `PhysBudget.total()` = aktive Gegenstände + abgefallene Teile + 11 je laufende Ragdoll. Über dem Budget aktiviert `PhysProps`
  nichts Neues und `CarFx` streicht die ältesten Teile. F3 zeigt die Zahl.

## Ragdoll und Körper

```gdscript
# Aufprall von außen (Auto, Bahn, Explosion). `impulse` ist die GESCHWINDIGKEITSÄNDERUNG in m/s (nicht N·s),
# etwa 0,8 × das Tempo des Autos; `point` der Treffpunkt in Weltkoordinaten. Gibt true zurück, wenn der Stoß angekommen ist.
Ragdoll.apply_impact(ped: Variant, impulse: Vector3, point: Vector3) -> bool     # ped ohne Typ: null, freigegeben oder NaN-Stoß ergibt false
```

Läuft die Figur nicht als Ragdoll, wird sie dazu gemacht (`start_ragdoll`). Teile nahe am Treffpunkt bekommen den vollen Stoß, entferntere weniger
plus einen Drehstoß; gedeckelt auf `RAGDOLL_IMPACT_MAX` (12,5 m/s, **unter `Pedestrian.BLOWN_SPEED` 14**, sonst legt sich die Figur sofort glatt hin).
Die Tempogrenze der Gelenke ist nach einem Aufprall `RAGDOLL_IMPACT_CAP_TIME` lang erhöht. Außerdem: ganz langsame Körper stehen still (kein Zittern
beim Liegen), Körperteile im Boden bekommen Auftrieb (`RAGDOLL_GROUND_PUSH`, alle `RAGDOLL_GROUND_CHECK` Sekunden), `PhysBudget.ragdolls` zählt mit.

**Sturzschaden** (`FallDamage`): aus der Aufprallgeschwindigkeit wird die Fallhöhe; bis `FALL_SAFE_HEIGHT` (3 m) passiert nichts, jeder Meter darüber
kostet `FALL_DAMAGE_PER_M` Gesundheit (6 m ≈ 33, 12 m tödlich), ab `FALL_DIZZY_FROM` danach benommen. Ereignis `player_fell`.

## Absicherung (Prüfer-Durchgang)

* **Freigegebene Gegenüber:** `Vehicle` ruft den verzögerten Schaden mit der Instanz-ID des getroffenen Dings auf (`_deferred_hit`), nicht mit dem Objekt;
  ein bis zum Ende des Bildes freigegebenes Gegenüber ließ sonst `call_deferred` scheitern und der Schaden ging verloren. Freigegebene Objekte nie mit `as` umwandeln.
* **NaN und unendlich:** `take_hit`, `apply_damage`, `Ragdoll.apply_impact` und `FallDamage.landed` ignorieren sie (sonst stirbt der Spieler durch `GameState.hurt(NaN)`).
* **`parked_car_hit`** kommt verzögert (`call_deferred`), nicht mitten in der Physik-Abfrage des Autos: Zuhörer dürfen dort Körper ändern.
* **Zähler der Ragdolls** im Budget (`PhysBudget.ragdolls`): jede Simulation zählt genau einmal (Meta `phys_counted` an der Simulation), auch das Freigeben der Figur
  mitten in der Simulation zählt ab (`tree_exiting`). Vorher wäre der Zähler bei jedem verlorenen Passanten gewachsen, bis `over_budget()` dauerhaft wahr gewesen wäre.
* **Sturzschaden und Versetzen:** Springt die Spielerposition in einem Bild um mehr als 4 m (Cheat, Neues Spiel, Zurücksetzen, Laden, Aussteigen), setzt `Player` den Fallwert zurück.
* **Auf einem anderen Auto festgefahren** (`PERCH_*`, `Vehicle._slide_off`): Hängt das Auto schräg auf einem anderen und der Fahrer gibt eine halbe
  Sekunde Gas, rutscht es in Fahrtrichtung herunter. Prüfung: `check_perched`.
* **Durch den Boden gefallen** (`Vehicle._catch_fall`): Das Auto merkt sich alle halbe Sekunde, wo es fest auf den Rädern steht. Fällt es unter
  `WorldDepth.fall_limit` und mehr als `FIRM_DROP` darunter, steht es dort wieder; nach `place` merkt es sich die Stelle neu. `SafetyNet` kennt nur den Spieler zu Fuß. Prüfung in `check_physics_plus`.
* **Neues Spiel im Wrack:** `main` steigt vor dem Neustart aus dem Auto aus (sonst brannte das alte Wrack im neuen Spiel weiter am Spieler).
* **Boden-Probe der Ragdoll:** Der Strahl beginnt nur 0,5 m über dem Körperteil, ein Vordach darüber gilt nicht als Boden.
* **Abhängigkeiten in Prüfskripten:** `Ragdoll` hängt an `PhysBudget`; das zählt die Autoteile über die Gruppe `car_parts` und kennt `CarFx` nicht. Hinge es an `CarFx`
  (das `Sfx` braucht, einen Autoload), ließe sich `Ragdoll` in einem `--script`-Prüfskript nicht mehr übersetzen (`check_falls` meldete SCRIPT ERROR). Neue Helfer, die
  `Ragdoll`, `PhysProps` oder `PhysBudget` brauchen, bleiben frei von Autoload-Namen im Kopf der Datei.
* **Testmenü-Gruppe „Physik“:** erzeugt nichts im Ladeninnenraum (jenseits ±225 m) und nicht während einer Blende.

## Ereignisse (für andere Systeme)

`vehicle_crashed {vehicle, impact, severity, pos}` · `car_part_lost {vehicle, kind, pos}` · `tire_burst {vehicle, wheel, pos}` ·
`vehicle_burning {vehicle, pos}` · `vehicle_exploded {vehicle, pos}` · `vehicle_exit_request {vehicle}` (vom Auto an den Kern) ·
`parked_car_hit {body, impact, dir, pos}` · `player_fell {height, damage}`.

## Für die anderen Stränge

* **impact (Überfahren):** `Vehicle.linear_velocity`, `size`, `forward_speed()`, `mass`; Passanten wegschleudern mit `Ragdoll.apply_impact`; Bahn genauso.
  Autos nehmen Körper (Layer 8, 16) nicht als Aufprall (`_integrate_forces` überspringt `Pedestrian` und `PhysicalBone3D`).
* **riders / carjack:** `take_hit(impact, point, collider := null)` und `apply_damage(amount, local_point)` sind unverändert aufrufbar; `crashed` ist das Signal.
  `Vehicle.setup(model, paint)` und `driven` wie bisher.

## Prüfen

`godot --headless --path godot --script tools/check_physics_plus.gd` (ohne Bild, etwa 80 s): 0–100 km/h, Gänge und Drehzahl, Ausrollen, Bremsweg aus 50 km/h
(mit und ohne ABS), Kreisfahrt (kein Umkippen), Handbremse-Drift (Schwimmwinkel), Wandstoß (Aufprall, Stufe, Schaden, Glas, Teil), platter Reifen
(Seitenabweichung), Teile-Pool, Totalschaden bis Explosion (Druckwelle auf Kiste und Passanten), Schlaf der Gegenstände, schweres Auto schiebt,
Ragdoll-Aufprall, Sturzschaden, Fahrer nimmt Schaden und Tunnelblick, 15-cm-Bordstein (aus dem Stand und mit Anlauf), Anfahren mit vollem
Lenkeinschlag. Mit `-- --nur=curb` laufen nur die letzten beiden (etwa 40 s), mit `-- --nur=edges` nur die Randfälle (freigegebenes Gegenüber, NaN, Zähler, Wrack und Reparatur, Tunnelblick, Versetzen im Fall, etwa 30 s). Dazu bleiben `check_vehicle`, `check_physics`, `check_collision`, `check_falls`, `check_drive` grün.
`check_drive` (Fahrprobe über alle Straßen): Strecken, die außerhalb der Randwand (±217 m) beginnen, zählen am Start nur als Hinweis, nicht als
Bodenfehler (dort liegt kein Spielboden, wo das Auto stehen bleibt, hängt vom Fahrverhalten ab; im Ausgangsstand war es dieselbe Strecke, nur an
anderer Stelle).
Alle Stellwerte oben in `physics_balance.gd`; das Gefühl kann erst der Spieler am Steuer beurteilen: Drehen an `GRIP_*`, `SLIP_*`, `STEER_*`,
`HAND_*`, `ENGINE_GAIN`.

## Testmenü (F2, Gruppe „Physik“)

Auto vor dir erzeugen (reihum alle Modelle) · Auto schwer beschädigen · Totalschaden-Test (Brand, Explosion) · Reifen platzen lassen · Kistenstapel vor dir ·
Nächsten Passanten wegschleudern · Sturz-Test (aus 6 m).

## Ein Rad genau an der Bordsteinkante (24.12.2026)

Der Strahl eines Rades kann die senkrechte Seite des Steins treffen statt des Bodens. `_skip_curb_face` verwirft dann den Stoß und setzt das Tempo auf den
Stand davor zurück. Das ist für einzelne Bilder gedacht: Rollt das Rad länger an der Kante entlang, ging so auch jedes Gasgeben verloren, das Auto sackte ein und
kroch mit 0,6 m/s. Es rückt deshalb zusätzlich `CURB_FACE_STEP` (3 cm) zur Seite: hinauf, wenn es auf die Kante zurollt, sonst weg von ihr.
Prüfung: `check_physics_plus -- --nur=curb` („Schräg an der Bordsteinkante entlang“, vorher 0,2 bis 3,3 m in 2,5 s, jetzt über 10 m).
