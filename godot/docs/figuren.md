# Figuren im Godot-Spiel (Auftrag 55, Strang `figures`; Körper und Bewegung neu in Auftrag 56, Strang `figuren`)

Dieses Blatt beschreibt, wie die Leute im Spiel aussehen und sich bewegen: Vielfalt der Körper, Gesichter und Kleidung, den
Shader für Haut und Stoff, die persönliche Haltung, Augen und Begegnungen, die drei Detailstufen und die Prüfung. Alle Namen
(Kleidung, Linien, Läden) sind erfunden und ohne Marken oder Logos. Kinder und abgetrennte Körperteile gibt es nicht. Blut
hängt allein an `Gore.blood_on` und kommt nicht aus diesem Strang.

## Überblick

| Teil | Datei | Aufgabe |
|---|---|---|
| Aussehen würfeln | `scripts/person_look.gd` (`PersonLook`) | Aus Seed und Rolle ein Aussehen (Körperbau, Gesicht, Haar, Kleidung, Farben) |
| Teile bauen | `tools/build_people.py` (Ablauf, Stufen, Datei), `people_body.py` (Schnitt von Körper und Kleidung), `people_refine.py` (Rundung, Falten, Hals), `people_head.py` (Köpfe), `people_hair.py` (Haare, Bärte, Hüte, Brillen), `people_hand.py` (Hände, Schuhe), `people_sculpt.py` (Werkzeug) | Python mit Blender (`bpy`) schreibt alle Teile nach `assets/characters/people/parts.bin` und `parts.json` |
| Modell zusammensetzen | `scripts/person_model.gd` (`PersonModel`) | Teile zu einem Mesh pro Detailstufe, Palette, Material, Nacht und Nässe, Augen |
| Shader | `assets/characters/people/person.gdshader` | Haut, Augen, Stoff, Schmutz, Nässe, Wunden (Platz für `gore`) |
| Bewegungen bauen | `tools/build_gaits.gd` | rechnet Stand, Gehen, Joggen, Rennen und die Fluchthaltungen nach `assets/characters/people/gaits.res` |
| Bewegung wählen | `scripts/figures/ped_motion.gd` (`PedMotion`) | Clips je Person, Takt aus dem Tempo, Flucht mit Varianten, Stolpern, Verschnaufen |
| Gangart | `scripts/person_style.gd` (`PersonStyle`) | Persönliche Gangart, Tempo, Schrittlänge, Haltung, Atemrhythmus (reine Daten) |
| Haltung | `scripts/person_pose.gd` (`PersonPose`) | Skelett-Modifier: Wirbelsäule, Schultern, Kopf, Atmung, Schreck, Nicken |
| Schritte | `scripts/figures/ped_steps.gd` (`PedSteps`) | Loslaufen, Anhalten, Drehen, Kurven aus Aufnahmen (`animation.md`) |
| Füße | `scripts/figures/ped_feet.gd` (`PedFeet`) | Skelett-Modifier: Der tragende Fuß bleibt stehen, nur nah an der Kamera |
| Leben | `scripts/person_life.gd` (`PersonLife`) | Augen und Lidschlag, Begegnungen, Schreck, Tüte, Kaffeebecher, Schirm |
| Ruhehaltungen | `scripts/idle_acts.gd` | Neue Handlungen im Stehen (Hände in die Hüften, Kratzen, Uhr, Kaffee, Reden) |
| System | `scripts/figures/figure_system.gd` | Nacht und Nässe, Schüsse, Regen, Testmenü |
| Stellwerte | `scripts/figures/figures_balance.gd` (`FiguresBalance`) | Alle Zahlen und ein Schalter je Neuheit |
| Prüfung | `tools/check_figures.gd`, `tools/check_body.gd` | 76 und 55 Prüfungen ohne Bild |
| Bild | `tools/shot_people.gd` | `--gallery` zeigt zwanzig Leute und die Berufe |

Der Pedestrian (`scripts/pedestrian.gd`) ruft nur zwei Dinge: `PersonLife.attach(self)` am Ende von `setup` und
`figure_life.step(delta)` in `_physics_process`. Dazu liest er `gait_stride` (Schrittlänge) und `_caps()` kennt `coffee`.
Ohne das System `figures` laufen die Figuren weiter; schaltet man `FiguresBalance.ENABLED` aus, gibt es kein `PersonLife` mehr
(`attach` liefert null) und der Pedestrian verhält sich wie vorher.

## Körper (Auftrag 56)

Vorher standen die Figuren aus Röhren und Kästen da: 6,2 Köpfe hoch, Arme seitlich angesetzt, offene Schultern, kein Übergang vom
Hals. Jetzt ist jedes Kleidungsstück und jeder Rumpf **ein zusammenhängendes Netz** (`Shell` in `people_body.py`): Ringe vom Hals über
Trapezmuskel, Schulterdach und Achsel bis zum Saum, Ärmel und Beine wachsen aus denselben Punkten heraus.

- **Modelliert wird mit hängenden Armen** (Haltung aus dem Gehen der Bibliothek), `Part.finish` rechnet in die T-Ruhelage des
  Skeletts zurück. Darum stimmt die Schulter genau dort, wo man sie sieht. Die T-Haltung sieht dafür unschön aus; das ist so gewollt.
- **Körperbauten** sind Zahlen in `BUILDS` (Schulter `sh`, Deltamuskel `delt`, Taille, Hüfte, Bauch, Brust, Trapez `trap` …).
- **Abstände der Schichten** (`off`): Haut 0, Hose 0,008 bis 0,017, Oberteil 0,013 bis 0,02, Jacke darüber, Warnweste 0,040. Mantel und
  Schürze halten vorn mit `coat_grow` Abstand zum Oberschenkel, Säume fallen locker über den Hosenbund. Kommt irgendwo Stoff durch, ist
  meist einer dieser Werte zu klein.
- **Körperhöhe** 7,4 Köpfe.

### Natürlichere Figuren (22.12.2026)

- **Köpfe** (`people_head.py`): aus weichen Körpern modelliert (Abstandsfunktion, `people_sculpt.sculpt`) in Millimetern (Kinn 0, Augen 114,
  Scheitel 230): Augenhöhle, Lider mit Dicke, Augapfel als Kugel, Jochbein, Nasenflügel und Nasenlöcher, Philtrum, Lippen, Kieferwinkel,
  Ohrmuschel. Sechs Gesichter sind Zahlen in `FACES`, dazu eine leichte Asymmetrie. Danach dünnt `decimate` aus: Augen und Mund behalten viele
  Dreiecke, der Scheitel wenige; die Normalen kommen vom feinen Netz.
- **Haare** (`people_hair.py`): Kappe über der Kopfhaut mit Haaransatz (`hairline`), Fülle (`vol`), darüber Strähnen (`tiers`, `flowing`, `lock`).
  Der Rand taucht in die Haut, der Shader franst ihn aus. Unter einem Hut gilt die flache Fassung `_h`.
- **Kleidung** (`people_refine.py`): Das grobe Netz aus `people_body.py` wird zweimal gewölbt geteilt, bekommt Falten als Verschiebung (Ellbogen,
  Achsel, Bund, Schritt, Kniekehle, Saum; Stärke je Stoff in `CLOTH`) und wird je Stufe ausgedünnt (`NEAR`, `MID` in `build_people.py`).
- **Hände** (`people_hand.py`): auf den Fingerknochen des Skeletts modelliert, drei Glieder, Ballen, Nägel. Sie liegen je Körperbau einmal in der
  Datei, die Haut bringt sie über `"with"` im Verzeichnis mit.

| Maß im entspannten Stand | vorher | jetzt | Mensch |
|---|---|---|---|
| Körperhöhe in Köpfen | 6,2 | 7,4 | 7 bis 7,5 |
| Schulterhöhe | 81 % | 83 % | 81 bis 83 % |
| Schulterbreite in Kopfhöhen | 1,73 bis 1,81 | 1,95 bis 2,08 | rund 2 |
| Ellbogen / Handgelenk | 64 / 50 % | 65 / 50 % | 63 / 48 % |
| Hüftgelenk / Knie | 50 / 29 % | 52 / 30 % | 52 / 28 % |

Bilder: `docs/bilder/figuren/` (`vorher_reihe.jpg`, `nachher_reihe.jpg`, `vorher_gang.jpg`, `nachher_gang.jpg`, `flucht_seite.jpg`,
`flucht_vorn.jpg`, `berufe.jpg`, `stufen.jpg` (die drei Detailstufen)).

## Bewegung und Flucht (Auftrag 56)

`tools/build_gaits.gd` rechnet die Clips aus Zahlen (`GAITS`): Bahn der Füße, Hüfte, Oberkörper, Arme; die Beine folgen per IK. Jede
Gangart ist **ein Doppelschritt in genau einer Sekunde und beginnt mit dem linken Fuß am Boden**, so lassen sich Gehen, Joggen und Rennen
mischen, ohne dass die Beine gegeneinander laufen. Die Schrittlänge steht als Meta `stride` an der Bibliothek.

| Clip | Schritt | wofür |
|---|---|---|
| `Walk`, `Walk_Old` | 1,32 / 0,86 m | Gehen, Alte mit kurzen Schritten |
| `Jog`, `Run`, `Run_Old` | 2,05 / 2,95 / 1,75 m | Joggen, Rennen (Arme um 90°, Knie hoch, Flugphase, Vorlage) |
| `Run_Cover`, `Run_Flail` | 2,55 / 2,75 m | Flucht geduckt mit den Händen über dem Kopf, mit rudernden Armen |
| `Stand`, `Stand_R`, `Stand_Even`, `Stand_Heavy`, `Stand_Old`, `Talk` | – | entspannter Stand (links, rechts, fast gleich verteilt; fest aus dem Seed), Schwere mit Abstand zum Bauch, Reden |
| `Stumble` | – | Straucheln (1 s) |

`PedMotion.drive` stellt je Bild den Takt: Tempo / (Schrittlänge × Körpergröße). **Wer das Tempo einer Figur ändert, muss nichts an der
Animation tun.** Auf der Flucht (`begin_flee`, `flee_step`) würfelt die Figur aus ihrem eigenen Generator: geduckt, rudernd oder schlicht
rennend (bei Schüssen öfter geduckt), Blick über die Schulter, Stolpern (manchmal bis zum Sturz). Danach dreht sie sich um und
verschnauft (`spent`: vorgebeugt, schneller Atem). Alte und Schwere sind langsamer. Kinder gibt es im Spiel nicht.
Der alte Clip `Idle` der Bibliothek dient nur noch als Kampfstellung (`P_READY`).

Clips neu bauen: `godot --headless --path godot --script res://tools/build_gaits.gd` (meldet Schrittlänge und wie weit ein Bein
überstreckt; über 3 % sieht man es).

| Fuß am Boden rutscht mit … des Tempos | 0,9 m/s | 1,3 | 1,7 | 2,6 | 4,6 |
|---|---|---|---|---|---|
| vorher | 33 % | 25 % | 11 % | 64 % | 11 % |
| jetzt | 17 % | 3 % | 3 % | 4 % | 5 % |

## Vielfalt

`PersonLook.roll(seed, rolle)` würfelt fest aus dem Seed (eigener Generator, nie `randf()`): gleicher Seed, gleiche Person.
Jedes Merkmal hängt von Alter, Geschlecht und Rolle ab.

- **Körperbau (8):** männlich `m_slim`, `m_norm`, `m_broad`, `m_heavy`; weiblich `f_slim`, `f_norm`, `f_pear`, `f_heavy`. Dazu
  eine Größe von 0,86 bis 1,09.
- **Gesichter (6):** `m`, `m2`, `m3`, `f`, `f2`, `f3`, mit Nase, Kinn und Augenabstand (`head_<gesicht>`).
- **Alter (3):** jung, mittel, alt. Alte haben graues Haar, mehr Falten (`wrinkle` im Shader) und bleiben eher bei ruhigen Bauten.
- **Haare (20):** `afro, balding, bob, braids, bun, buzz, crop, curly, curly_long, long, manbun, medium, pigtails, ponytail,
  quiff, short, sidepart, slick, undercut, wavy`.
- **Kopfbedeckung (12):** `beanie, beret, bucket, cap, capback, driver_cap, flatcap, hardhat, headphones, hood_up, police_cap,
  scarf`.
- **Bärte (8) und Brillen (6):** `beard, chinstrap, goatee, long, mustache, sideburns, stubble, vandyke`; `aviator, cateye,
  round, shades, square, thick`.
- **Oberteile (10):** `bomber, coat, hoodie, police, shirt, sweater, tank, tee, vest` (je Körperbau eigenes Teil), dazu eine
  **Schicht darüber** (`layer`): `jacket, puffer, apron, hivis`.
- **Hosen (7):** `cargo, jeans, joggers, leggings, shorts, skirt, trousers`. **Schuhe (4):** `boots, dress, hightop, sneakers`.
- **Zubehör:** Schal (`acc_scarf`), Rucksack, Umhängetasche; in der Hand ein Einkaufsbeutel oder ein Kaffeebecher
  (`look["carry"]`), ein Schirm (`look["umbrella"]`, nur bei Regen sichtbar), Handy in der Hand, Kopfhörer.
- **Rollen:** `civil`, `customer`, `officer` (Polizei in Uniform mit Mütze, keine Waffen), `dealer` (Hein), `clerk` (Verkäufer
  mit Schürze), `driver` (Bahnfahrer mit Dienstmütze), `worker` (Müllwerker mit Warnweste und Schmutz), `crew_ems` und `crew_fire` (Rettung und Feuerwehr, Schrift aus `team_kit.gd`). Der Laden ruft Verkäufer
  mit der Rolle `dealer` und `{"outfit": "clerk"}` (`Pedestrian.setup(seed, {"outfit": "<rolle>"}, rolle)` bestimmt das Aussehen
  unabhängig von der Rolle; so auch die Galerie im Testmenü). Es gibt keine Seed-Bereiche mehr: Eine Figur mit der Rolle `dealer`
  ohne `outfit` sieht immer aus wie Hein.

Gemessen an 200 gewürfelten Leuten: 200 verschiedene Teile-Kombinationen, 200 verschiedene Aussehen mit Farben, alle sechs Gesichter,
alle acht Körperbauten, 21 von 20+ Frisuren, alle drei Alter, beide Geschlechter.

### Teile neu bauen

`tools/build_people.py` braucht das Python-Paket `bpy` (`pip install bpy numpy`). Es läuft auf vier Kernen in etwa vier Minuten und ist
deterministisch (zweimal bauen gibt dieselben Bytes):

```
python3 godot/tools/build_people.py
godot --headless --path godot --import
```

**Nur die Arbeitskleidung der Mitarbeiter** baut `build_people.py --arbeit` neu (rund 40 s, `people_work.py`, siehe `laeden-mitarbeiter.md`); alle anderen
Teile bleiben dabei Byte für Byte gleich.

Neue Teile stehen nach `parts.json`, die Palette (`SLOTS`) in `PersonLook.SLOTS` muss mit `parts.json["slots"]` übereinstimmen
(die Prüfung vergleicht beide). **Neue Farbplätze nur hinten anhängen**, damit alte Teile gültig bleiben. Die Datei `parts.bin`
ist ausgepackt rund 37 MB groß (1371 Teile, gepackt etwa 9 MB). Reihenfolge je Teil (`pack`, `PersonModel._part`): Ort, Normale, Gewichte, Knochen, Farbe,
UV, UV2, Dreiecke.

## Haut und Stoff (Shader `person.gdshader`)

Pro Figur ein `ShaderMaterial` mit einer Palettentextur (`pal`, Breite = Zahl der Farbplätze, aktuell 25). Der Farbplatz steckt
im Rot-Kanal der Scheitelpunktfarbe (`r = Platz/255`), die Schattierung im Grün-Kanal. Die Ruhelage-Position der Scheitelpunkte
liegt in UV und UV2, weil der Scheitelpunkt nach dem Skinning schon bewegt ist.

- **Haut:** Poren, Rötung an Wangen, Nase, Ohren, Knöcheln (Alpha = 1 minus Rötung), Lippen (Blau), Falten an Stirn, Augen, Nase und
  Mund nach `wrinkle`, Streiflicht an den Rändern.
- **Augen:** Augapfel und Iris hinter der Lidöffnung (Blau und Alpha = Ort in der Lidspalte bzw. auf der Iris), Schatten des Oberlids; beim
  Lidschlag kommt die Haut mit dem Wimpernrand von oben. Die Iris verschiebt sich mit `gaze`.
- **Haar, Brauen, Bart:** Strähnen längs, quer gemessen mit `UV2.y`; Alpha ist die Dichte (unter 0,97 franst es aus), Blau 1 = Locken (matt).
- **Stoff:** Gewebe und kleine Falten als Relief aus der Ruhelage (mit `fwidth` ausgeblendet), Blau 0,5 = Jeans (Köper, ausgewaschen), 1 = Rippstrick
  (Rippen über `UV2.y`), Schmutz (`grime`), Nässe (`wet`), Nacht-Aufheller (`lift`).
- **Normalen** stehen fertig in der Datei; `smooth_amount` mischt mit der flachen Normale.

Uniforms am Material: `pal, lift, wet, wrinkle, grime, smooth_amount`. Instanz-Uniforms (je Figur, nur an der nahen Stufe):
`gaze` (vec2), `blink`, `head_r`, `head_u`.

**Für den Strang `gore` (Wunden):** frei sind `uniform vec4 wounds[8]` (xyz = Ort in der Ruhelage des Skeletts, w = Radius,
0 = aus), `wound_color` und `wound_amount`. Der Shader zeichnet sie schon (Schleife über acht Einträge); gesetzt wird noch nichts.

## Haltung, Gangart und Atmung

`PersonStyle.of(look)` gibt ein Dictionary zurück (fest aus dem Seed): `gait` (`normal, swagger, brisk, stroll, shuffle, stiff,
hunched`), `speed` (0,82 bis 1,12), `stride` (0,88 bis 1,14), `shoulder_roll`, `hip_sway`, `head_pitch`, `slouch`, `hunch`,
`breath_rate`, `breath_amount`, `phase`, `blink_first`, `lean_side`. Ältere gehen eher `shuffle` oder `hunched`, Polizisten
`stiff`, Fahrer und Verkäufer `normal`.

`PersonPose` (SkeletonModifier3D am Skelett) dreht Wirbelsäule (`spine.001–.003`), Schultern, Hals und Kopf mit
`set_bone_global_pose`: Schulterwiegen und Hüftschwung (aus der Lage der Füße gelesen), Neigen und Hängen, Gewichtsverlagerung im Stehen,
Atmung (Brust und Schultern), Schreck (Schultern hoch, Kopf zurück) und Nicken. Das Gewicht der Schicht geht auf null, wenn die
Figur fällt, k.o. ist, stirbt oder weit weg ist (`Balance.ANIM_FAR_DISTANCE`). Der Pedestrian teilt die Gehgeschwindigkeit durch
`gait_stride`, damit längere Schritte nicht schneller wirken.

## Leben (`PersonLife`)

- **Augen:** folgen dem Spieler, wenn der Kopf zu ihm schaut (Blickpunkt aus der aktuellen Kamera), springen sonst in kleinen
  Rucken (Sakkaden) umher; Lidschlag alle 2,2 bis 6,5 s; nur innerhalb von `EYE_RANGE` (9 m).
- **Begegnungen:** Läuft jemand in `ENCOUNTER_RANGE` (3,2 m) auf einen anderen oder den Spieler zu, grüßt die Figur mit einer
  Chance (`GREET_CHANCE`, Kunden und Verkäufer öfter): Kopf zum Gegenüber, Nicken, bei Bekannten die Hand heben (`wave`). Der
  Andere nickt zurück. Die Hand geht nach `GREET_TIME` wieder runter.
- **Schreck:** `startle_now()` (aus dem System bei `weapon_fired` in `STARTLE_RANGE`): Schultern hoch, Kopf zurück, Lidschlag.
- **Gegenstände:** Einkaufstüte an der freien Hand, Kaffeebecher in der Haupthand (Handlung `coffee` mit Schluck-Pose), Schirm
  an der Hand bei Regen (nur Figuren mit `look["umbrella"]`, `UMBRELLA_RAIN_SHARE`); gebaut wird er erst beim ersten Regen,
  vorher hat die Figur dafür keine Knoten.
- **Neue Ruhehaltungen** in `idle_acts.gd`: `hips`, `scratch`, `watch`, `coffee`, `talk` (mit zwei Gesten) und Armhaltungen
  `wave, hips_main, hips_off, scratch, watch, coffee_hold, coffee_sip, umbrella, gesture_a, gesture_b`. Polizisten haben für die
  neuen Handlungen das Gewicht 0 (sie stehen nur und schauen).

## Detailstufen und Leistung

Drei Meshes pro Figur als Geschwister (`Body`, `BodyL1`, `BodyL2`) mit `visibility_range` (`LOD1_DIST` 18 m, `LOD2_DIST` 36 m,
`LOD_MARGIN` 2 m); die ferne Stufe wirft keinen Schatten. Ein Material und ein Draw Call je Stufe. Jede Stufe hat
eigene Teile: nah ohne Zusatz, mittel `<teil>@1` (aus denselben Formen ausgedünnt), fern `<teil>@2` (einfacher, ohne Bart, Brille und Schal).

| Stufe | Grenze | Mittel | schlimmster Fall |
|---|---|---|---|
| nah | 12 000 | 9 018 (vorher 3 434) | 10 795 |
| mittel | 4 000 | 1 860 (vorher 2 605) | 2 391 |
| fern | 1 200 | 945 (vorher 866) | 1 186 |

(Geschätzt mit 3000 nachgewürfelten Aussehen in Python; `check_figures` misst die echten.)

Kosten (gemessen im Prüfskript, ohne Grafikkarte): ein Mesh aus Teilen zusammensetzen etwa 2 ms, ein ganzer Passant rund 4 ms, der
Animationsbaum 20 bis 42 µs je Figur und Bild (`tools/bench_figures.gd`), ein Schritt von `PersonLife` etwa 13 µs je Figur (40 Figuren im Nahbereich), die Haltungs-Schicht rechnet nur nah und
bei lebenden Figuren. Wer zielt, droht, befiehlt oder kämpft, hat die Schicht nur schwach (`POSE_WEIGHT_ARMED`), damit Hände und
Waffe nicht wandern.

Weitere Hebel: `MAX_FIGURES` (90 Figuren zugleich; `PersonModel.at_cap()` zeigt es an, erzwungen wird es nur von der Galerie im Testmenü, die Zähler stehen in `PersonModel.live_count`; **im Spiel ist keine harte Grenze nötig**: Gemessen mit `tools/check_fixes.gd` leben mit allen Systemen 53 Figuren (41 Passanten, dazu Kunden, Polizei, Verkäufer, Fahrer), also unter 90; die Leistungsanzeige F3 zeigt „Figuren n/90“, `PerfMonitor.figures_text()`, und meldet „Grenze erreicht“, falls es je so weit kommt), `MESH_CACHE_MAX` (180 fertige Meshes, älteste
fliegen raus, gleiche Aussehen teilen ein Mesh). Ferne Figuren rechnen ihre Animation seltener (`Pedestrian._update_lod`, schon
vorher) und `PersonLife` rechnet nur im Nahbereich (`ped.cam_dist`).

## System `figures`

`scripts/figures/figure_system.gd`, in `main.gd` in `SYSTEMS` eingetragen (`-- --systems=…` ohne `figures` lässt es weg):

- hört auf `day_night.night_changed` und gibt Nacht und Nässe an `PersonModel.set_environment`;
- hört auf `weather_changed` (Feld `wet`, aus dem Strang `life`) und macht die Figuren nass;
- hört auf `weapon_fired`: Figuren in `STARTLE_RANGE` zucken zusammen, bei leisen Waffen nur bis zur Hörweite `loudness`
  (`Panic` lässt sie danach rennen);
- hört auf `GameState.new_game_started` (F9): Galerie weg, Regen der Figuren aus;
- hört auf `rain_changed {on}`: Regen für die Schirme der Figuren (und volle Nässe). **Schirme besitzt das Straßenleben**
  (`life`, Gruppe `umbrella_owner`): Solange es geladen ist, bauen und zeigen die Figuren keine eigenen (`PersonLife._tick_props`),
  nie zwei Schirme an einer Figur; ohne das Straßenleben sind die Schirme der Figuren der Ersatz (Prüfung `tools/check_fixes.gd`).
- Testmenü (Gruppe **Figuren**, Ereignis `cheats_collect`): „Zwanzig Leute vor mir“, „Verkäufer, Fahrer,
  Arbeiter, Polizist“, „Regen für die Figuren an/aus“, „Galerie wegräumen“, „Alle zusammenzucken lassen“.

## Stellschrauben (`figures_balance.gd`)

Schalter: `ENABLED` (alles), `LOD_ENABLED`, `STYLE_ENABLED` (Gangart und Haltung), `EYES_ENABLED`, `ENCOUNTERS_ENABLED`,
`CARRY_ENABLED`, `WET_NIGHT_ENABLED`. Zahlen für Detailstufen, Dreiecksgrenzen, Gangart, Atmung, Augen, Begegnungen,
Schreck, Gegenstände und die Galerie stehen mit Erklärung in der Datei.

## Prüfen

```
export XDG_DATA_HOME=/tmp/godot-xdg-figures
godot --headless --path godot --script tools/check_figures.gd      # 76 Prüfungen
godot --headless --path godot --script tools/check_body.gd         # Maße des Körpers, rutschende Füße, Arme, Flugphase, Flucht (`-- --measure` nur messen)
godot --headless --path godot --script tools/bench_figures.gd      # Bauzeit und Kosten des Animationsbaums, zum Vergleichen zweier Stände
godot --headless --path godot --script tools/check_anim.gd         # Haltungen, jede Rolle erreicht alle ihre Handlungen
godot --headless --path godot --script tools/check_figures_edge.gd # Randfälle: alle Rollen und viele Seeds, Fall und Tod, leise Waffen, Neues Spiel
FIG_SYSTEMS=none godot --headless --path godot --script tools/check_figures_solo.gd   # ohne andere Systeme (auch figures | crime,figures | cheats,figures)
```

`check_figures` prüft: Teile für 200 Aussehen und alle Rollen vorhanden, Dreiecksgrenzen je Stufe, Vielfalt, feste Würfel,
Gangarten und ihre Grenzen, drei Stufen am Modell mit Sichtweiten, echte Passanten (Haltungsschicht, Atmung, Lidschlag, Blick beim
Gruß, Gehen und Anhalten, Schreck, Gruß mit Nicken, Nacht und Nässe im Material, Kaffee, Schirm), das System mit Testmenü, Galerie
mit zwanzig verschiedenen Leuten und Deckel. Ein Bild der Galerie:

```
export VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json
xvfb-run -a -s "-screen 0 1600x900x24" godot --path godot --rendering-driver vulkan --resolution 1600x900 \
  --script tools/shot_people.gd -- /pfad/zur/datei.png --gallery --dist=11 --fov=40
```

Reihen und Bildfolgen ohne Welt: `tools/shot_body.gd` (`--row=12 --yaws=0,45,90,180 --anim=gait/Stand`, `--strip=gait/Run --phases=10`,
`--set=hair:bob|long,layer:jacket` erzwingt Teile) und `tools/shot_flee.gd` (echte Passanten gehen und fliehen dann, `--shots`, `--yaw`).

## Härtung (Gegenprobe)

Beim Gegenprüfen gefunden und behoben: eine Hand blieb nach einem Gruß oben, wenn die Figur dabei fiel oder starb (der Gruß lief
nur im Nahbereich weiter); Verkäufer wurden an einem Seed-Bereich erkannt, jetzt sagt der Laden `{"outfit": "clerk"}`; die Liste
der Materialien wuchs ohne das System `figures` mit jeder Figur; Schirme (vier von fünf Figuren) wurden immer gebaut und kosteten
unsichtbar Knoten, jetzt erst beim ersten Regen; leise Waffen ließen trotzdem alle in 14 m zusammenzucken; Neues Spiel ließ die
Galerie stehen; freigegebene Galerie-Figuren zählten gegen den Deckel; die Haltungs-Schicht drehte beim Sturz noch 0,3 s lang
Knochen der Ragdoll.

## Absturz mit Signal 11: Zugriff auf freigegebene Figuren (Auftrag 56)

Ein **Methodenaufruf** auf ein freigegebenes Objekt ist ohne angehängten Debugger kein Skriptfehler, Godot stürzt mit Signal 11 ab. `x != null`
hilft nicht (das gilt auch für freigegebene Objekte). Passanten werden im laufenden Spiel freigegeben, sobald sie jenseits von `POOL_OUT` liegen, auch
nach einem K. o. (sie kommen erst woanders neu und fallen dort in den Pool). Wer eine Figur über mehrere Bilder festhält, prüft vor jedem
Zugriff `is_instance_valid(x)` oder setzt die Marke `keep_live` (Prüfskripte, die mit `peds.peds[0]` arbeiten).

`tools/check_freed.gd` sucht solche Stellen: alle Systeme an, Figuren werden geschlagen, erschossen, überfahren und in jedem Zustand
freigegeben. Mit Debugger gibt es eine Meldung mit Ort: `yes c | godot -d --headless --path godot --fixed-fps 60 --script res://tools/check_freed.gd`.

## Bekannte Grenzen

- Schirme: entschieden (Auftrag 55, fixes): `life` besitzt sie, die der Figuren sind nur Ersatz ohne `life` (siehe oben).
- Einkaufstüte, Becher und Schirm sind einfache Formen an einem Handknochen, keine eigenen Modelle.
- Augen folgen nur im Nahbereich (9 m); die ferne Stufe hat keine Augen im Shader.
- Kinder, Tiere und Waffen an Figuren gibt es hier nicht (Waffen gehören zu `arms`).
