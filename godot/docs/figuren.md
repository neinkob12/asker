# Figuren im Godot-Spiel (Auftrag 55, Strang `figures`)

Dieses Blatt beschreibt, wie die Leute im Spiel aussehen und sich bewegen: Vielfalt der Körper, Gesichter und Kleidung, den
Shader für Haut und Stoff, die persönliche Haltung, Augen und Begegnungen, die drei Detailstufen und die Prüfung. Alle Namen
(Kleidung, Linien, Läden) sind erfunden und ohne Marken oder Logos. Kinder und abgetrennte Körperteile gibt es nicht. Blut
hängt allein an `Gore.blood_on` und kommt nicht aus diesem Strang.

## Überblick

| Teil | Datei | Aufgabe |
|---|---|---|
| Aussehen würfeln | `scripts/person_look.gd` (`PersonLook`) | Aus Seed und Rolle ein Aussehen (Körperbau, Gesicht, Haar, Kleidung, Farben) |
| Teile bauen | `tools/build_people.py` | Blender (`bpy`) schreibt alle Teile nach `assets/characters/people/parts.bin` und `parts.json` |
| Modell zusammensetzen | `scripts/person_model.gd` (`PersonModel`) | Teile zu einem Mesh pro Detailstufe, Palette, Material, Nacht und Nässe, Augen |
| Shader | `assets/characters/people/person.gdshader` | Haut, Augen, Stoff, Schmutz, Nässe, Wunden (Platz für `gore`) |
| Gangart | `scripts/person_style.gd` (`PersonStyle`) | Persönliche Gangart, Tempo, Schrittlänge, Haltung, Atemrhythmus (reine Daten) |
| Haltung | `scripts/person_pose.gd` (`PersonPose`) | Skelett-Modifier: Wirbelsäule, Schultern, Kopf, Atmung, Schreck, Nicken |
| Leben | `scripts/person_life.gd` (`PersonLife`) | Augen und Lidschlag, Begegnungen, Schreck, Tüte, Kaffeebecher, Schirm |
| Ruhehaltungen | `scripts/idle_acts.gd` | Neue Handlungen im Stehen (Hände in die Hüften, Kratzen, Uhr, Kaffee, Reden) |
| System | `scripts/figures/figure_system.gd` | Nacht und Nässe, Schüsse, Regen, Testmenü |
| Stellwerte | `scripts/figures/figures_balance.gd` (`FiguresBalance`) | Alle Zahlen und ein Schalter je Neuheit |
| Prüfung | `tools/check_figures.gd` | 74 Prüfungen ohne Bild |
| Bild | `tools/shot_people.gd` | `--gallery` zeigt zwanzig Leute und die Berufe |

Der Pedestrian (`scripts/pedestrian.gd`) ruft nur zwei Dinge: `PersonLife.attach(self)` am Ende von `setup` und
`figure_life.step(delta)` in `_physics_process`. Dazu liest er `gait_stride` (Schrittlänge) und `_caps()` kennt `coffee`.
Ohne das System `figures` laufen die Figuren weiter; schaltet man `FiguresBalance.ENABLED` aus, gibt es kein `PersonLife` mehr
(`attach` liefert null) und der Pedestrian verhält sich wie vorher.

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
  mit Schürze), `driver` (Bahnfahrer mit Dienstmütze), `worker` (Müllwerker mit Warnweste und Schmutz). Der Laden ruft Verkäufer
  mit der Rolle `dealer` und `{"outfit": "clerk"}` (`Pedestrian.setup(seed, {"outfit": "<rolle>"}, rolle)` bestimmt das Aussehen
  unabhängig von der Rolle; so auch die Galerie im Testmenü). Es gibt keine Seed-Bereiche mehr: Eine Figur mit der Rolle `dealer`
  ohne `outfit` sieht immer aus wie Hein.

Gemessen an 200 gewürfelten Leuten: 200 verschiedene Teile-Kombinationen, 200 verschiedene Aussehen mit Farben, alle sechs Gesichter,
alle acht Körperbauten, 21 von 20+ Frisuren, alle drei Alter, beide Geschlechter.

### Teile neu bauen

`tools/build_people.py` braucht das Python-Paket `bpy` (`pip install bpy numpy`). Es läuft in etwa zwei Sekunden und ist
deterministisch (zweimal bauen gibt dieselben Bytes):

```
python3 godot/tools/build_people.py
godot --headless --path godot --import
```

Neue Teile stehen nach `parts.json`, die Palette (`SLOTS`) in `PersonLook.SLOTS` muss mit `parts.json["slots"]` übereinstimmen
(die Prüfung vergleicht beide). **Neue Farbplätze nur hinten anhängen**, damit alte Teile gültig bleiben. Die Datei `parts.bin`
ist rund 5,7 MB groß (439 Teile in drei Detailstufen).

## Haut und Stoff (Shader `person.gdshader`)

Pro Figur ein `ShaderMaterial` mit einer Palettentextur (`pal`, Breite = Zahl der Farbplätze, aktuell 23). Der Farbplatz steckt
im Rot-Kanal der Scheitelpunktfarbe (`r = Platz/255`), die Schattierung im Grün-Kanal. Die Ruhelage-Position der Scheitelpunkte
liegt in UV und UV2, weil der Scheitelpunkt nach dem Skinning schon bewegt ist.

- **Haut:** weiche Poren, Stirn-, Augen- und Mundfalten (nach `wrinkle` skaliert), Altersflecken, Streiflicht an den Rändern.
- **Augen:** Augapfel als Mandel mit Lidschatten, runde Iris mit Pupille und Lichtpunkt (aus einer örtlichen Koordinate in Blau
  und Alpha der Eckpunktfarbe, die nur die Augen-Kästchen tragen; außerhalb der Form wird nichts gezeichnet), Glanz,
  Lidschlag (Mischung zur Hautfarbe), Iris verschiebt sich mit dem Blick (Instanz-Wert `gaze`), Linsen und Metall bei Brillen.
- **Stoff:** feines Gewebe (mit `fwidth` ausgeblendet, damit nichts flimmert), Falten-Rauschen, Schmutz an Knien, Ellbogen und
  Saum (`grime`), Nässe (`wet`: dunkler und glänzender), Nacht-Aufheller (`lift`).
- **Normalen:** weich im GDScript berechnet (`PersonModel._smooth_normals`), je Farbplatz gemischt mit der flachen Normale
  (Haut 0,9, Augen 1, Haar 0,7, Stoff 0,68, Rest 0,5; `smooth_amount` regelt alles zusammen).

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
`set_bone_global_pose`: Schulterwiegen im Takt der Schritte, Hüftschwung, Neigen und Hängen, Gewichtsverlagerung im Stehen,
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
`LOD_MARGIN` 2 m); die ferne Stufe wirft keinen Schatten. Ein Material und ein Draw Call je Stufe. Die fernen Teile
(`<teil>@2`) bauen sich mit halben Seitenzahlen, ausgedünnten Ringen und ohne kleine Kästchen, Sohlen, Daumen, Bart, Brille und
Schal; die mittlere Stufe nimmt die vollen Teile mit einfacheren Körperteilen.

| Stufe | Grenze | Mittel (200 Leute) | schlimmster Fall |
|---|---|---|---|
| nah | 12 000 | 3 169 | 4 108 |
| mittel | 4 000 | 2 297 | 3 236 |
| fern | 1 200 | 769 | 1 033 |

Kosten (gemessen im Prüfskript, ohne Grafikkarte): eine neue Figur zusammensetzen etwa 7 ms (aus dem Zwischenspeicher der
Teile), ein Schritt von `PersonLife` etwa 13 µs je Figur (40 Figuren im Nahbereich), die Haltungs-Schicht rechnet nur nah und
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

## Härtung (Gegenprobe)

Beim Gegenprüfen gefunden und behoben: eine Hand blieb nach einem Gruß oben, wenn die Figur dabei fiel oder starb (der Gruß lief
nur im Nahbereich weiter); Verkäufer wurden an einem Seed-Bereich erkannt, jetzt sagt der Laden `{"outfit": "clerk"}`; die Liste
der Materialien wuchs ohne das System `figures` mit jeder Figur; Schirme (vier von fünf Figuren) wurden immer gebaut und kosteten
unsichtbar Knoten, jetzt erst beim ersten Regen; leise Waffen ließen trotzdem alle in 14 m zusammenzucken; Neues Spiel ließ die
Galerie stehen; freigegebene Galerie-Figuren zählten gegen den Deckel; die Haltungs-Schicht drehte beim Sturz noch 0,3 s lang
Knochen der Ragdoll.

## Bekannte Grenzen

- Schirme: entschieden (Auftrag 55, fixes): `life` besitzt sie, die der Figuren sind nur Ersatz ohne `life` (siehe oben).
- Einkaufstüte, Becher und Schirm sind einfache Formen an einem Handknochen, keine eigenen Modelle.
- Augen folgen nur im Nahbereich (9 m); die ferne Stufe hat keine Augen im Shader.
- Kinder, Tiere und Waffen an Figuren gibt es hier nicht (Waffen gehören zu `arms`).
