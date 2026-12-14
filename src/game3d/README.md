# Köln Tycoon 3D – Stil-Labor (Auftrag 53)

Hier entsteht der 3D-Ableger von Köln Tycoon (Ego-Sicht, stilisierter Realismus mit glatten, feinen Texturen und viel Kleinzeug, für den PC im Browser; den Pixel-Look gibt es seit dem 13.12.2026 nicht mehr). Noch gibt
es kein Spiel, nur das **Stil-Labor**: eine Ecke am Chlodwigplatz aus echten Grundrissen zum Durchlaufen, in der das
Design festgelegt wird. Was entschieden ist und was noch offen steht, steht in [`docs/3d/konzept.md`](../../docs/3d/konzept.md),
der Auftrag in [`docs/auftraege/53-3d-stil-labor.md`](../../docs/auftraege/53-3d-stil-labor.md). Das 2D-Spiel wird nicht berührt.

## Ausprobieren

```bash
npm run dev            # dann http://localhost:5173/3d/ öffnen
npm run screenshot:3d  # Bilder nach docs/3d/stil/ (ohne Grafikkarte, einige Sekunden pro Bild)
npm run screenshot:3d -- --nur=platz-nacht,torburg --groesse=1920x1080 --out=/tmp/bilder
```

Steuerung: Klick ins Bild und mit der Maus umsehen, WASD laufen, Umschalt rennen, Esc gibt die Maus frei. **Hände:** Tab
zieht das Handy, G streckt die Hände zur Übergabe aus (Ware und Geld), F ballt die Fäuste (Linksklick schlägt zu); dieselbe
Taste noch einmal legt die Hände weg. Das Bedienfeld links schaltet Tageszeit, Regen, Texturqualität, Geste der Figurenreihe,
Hände, Anzeige und Blickpunkt um und zeigt Bilder pro Sekunde, Draw Calls und Dreiecke.

Adressparameter (für Bilder und zum Teilen eines Blicks): `?ansicht=platz|torburg|buedchen|figuren|vielfalt|kreisel|ring|gasse|ueberblick`,
`&zeit=nacht|daemmerung|tag`, `&regen=auto|0|1` (Standard auto: Regen nur manchmal nach festem Plan, 1 dauernd, 0 nie), `&stimmung=neutral|froh|wuetend|aengstlich|traurig` (Gesichtsausdruck aller Figuren), `&textur=mittel|hoch` (32 oder 64 Pixel pro Meter, Standard hoch), `&ui=0` (ohne Bedienfeld), `&namen=0` (ohne Schilder über den
Figuren), `&fokus=0..6` (Nahaufnahme einer Figur der Reihe) mit `&seite=1`, `&solo=1`, `&abstand=`, `&hoehe=`, `&gehen=1`
(die Reihe geht auf der Stelle), `&geste=winken|handy|uebergabe|reden` (die Reihe zeigt eine Geste),
`&haende=handy|uebergabe|faeuste` (Ego-Hände sofort in dieser Haltung), `&anzeige=0` (ohne Uhr, Geld, Ort und Fadenkreuz),
`&hinweis=1` (Anzeige mit dem Hinweis „E Ansprechen“), `&gruppe=1..5` und `&rueck=1` (Ansicht „Vielfalt“: welche fünf
Figuren, von hinten), `&blick=0` (die Figuren sehen den Spieler nicht an), `&leben=0` (ohne Passanten, Verkehr, Bahn und
Tauben), `&zeitpunkt=<Sekunden>` (das Leben so weit vorspulen und dann anhalten, für gleiche Bilder). In der Konsole:
`window.kiezLab` (Bühne, Welt, Spieler, Hände, Leben, `set({ mood, rain, density, view })`).

## Aufbau

```
3d/index.html          Einstieg des Labors (zweite Seite neben index.html, siehe vite.config.ts)
src/game3d/
  engine/              Bühne (Renderer, Nachbearbeitung, zweite Ebene für die Hände, Messwerte) und Spieler (Ego-Sicht, Kollision)
  textures/            Malkasten in Metern (`canvas.ts`), Fassaden-Atlas mit Leucht-, Normalen- und Rauheitsschicht, Kacheln
                       und Läden, Böden, Drucke und Flecken der Straßenmöbel (alles im Code gemalt; `pixels.ts` nur noch für Figuren und Hände)
  world/               Kiez aus Daten: Boden, Häuser, Wahrzeichen, Laternen, Bäume, Autos, Straßenmöbel, Flecken, Himmel und Wetter
    data/              Kiez-Daten (erzeugt, nicht von Hand ändern)
  people/              Figuren: aus dem Code (Look-System, Knochen, Gang, Gesten, Gesicht, Zubehör, Requisiten) und aus einem freien Paket
  ego/                 Ego-Sicht: Hände mit Handy, Übergabe und Fäusten (Arm-Berechnung, Posen) und die ruhige Anzeige
  tools/build-trees.py modelliert die Bäume in Blender (`pip install bpy`, Python 3.13) und schreibt `world/data/trees.json`
                       und `tools/trees.blend` (zum Nachbearbeiten); fest gewürfelt, neu erzeugen ergibt dieselben Bäume
  tools/build-kiez.py  holt Grundrisse, Straßen, Grün und Bäume aus Overture Maps (Anleitung im Kopf der Datei)
  life/                Leben auf der Straße: Passanten, Szenen, Verkehr, Stadtbahn, Tauben (Logik ohne three.js plus *View.ts)
  lab/                 Seite des Labors: Bedienfeld, Blickpunkte, Figurenreihe, Vielfalt (`gallery.ts`: 20 erfundene Figuren)
public/game3d/models/  freie Modelle mit Herkunft und Lizenz (LIZENZ.md)
```

`src/game3d` darf den Kern (`src/core/index.ts`) benutzen, aber keine Module und keine Oberfläche des 2D-Spiels.
Code-Bezeichner sind Englisch, Kommentare und Texte Deutsch. Koordinaten: Daten in Metern, x nach Osten, y nach Norden;
in der Szene ist X = x, Y nach oben, Z = −y.

## Wie die Welt entsteht

1. **Daten.** `build-kiez.py --kiez chlodwigplatz` schreibt `world/data/chlodwigplatz.ts` (Format `KiezData` in
   `world/types.ts`): 798 Gebäude-Grundrisse mit Höhe oder Geschosszahl, wo Overture sie kennt, 176 Straßen, Wege und
   Schienen, Gehweg- und Platzflächen, Grün, 104 Bäume. Quelle: Overture Maps (OpenStreetMap, ODbL), Quellen und Lizenzen
   stehen im Kopf der Datei. **Nur Wahrzeichen behalten ihren Namen** (Severinstorburg, St. Severin): Hotels, Firmen und
   Vereine aus den Daten fallen weg, Läden und Kneipen im Spiel sind erfunden (Regel HEIKEL).
2. **Texturen.** Alles wird im Code gemalt, aber glatt statt in Pixeln: `textures/canvas.ts` ist ein Malkasten in Metern
   (Rechtecke mit Rundung, Verläufe, weiche Flecken, Risse, Schrift über die Leinwand mit echten Schriftarten, nahtloses
   Rauschen für Korn, Wolken und Sprenkel) auf vier Schichten: Farbe, Leuchten, Höhe (daraus die Normalenkarte) und
   Rauheit. Texturen sind linear gefiltert, mit Mipmaps und Anisotropie. `textures/tiles.ts` malt alle Fassadenkacheln
   (Putz, Klinker, Beton, Fenster mit Gardinen, Jalousien, Rollläden halb unten, Zimmer mit warmem Licht oder bläulichem
   Fernseher, Gesimse, Faschen, Klingelschilder, Hausnummern, Plakate, Tags, Läden mit Leuchtkasten oder Neon) in einen
   Atlas (`atlas.ts`, 64 × 64 Meter, **Texturqualität** mittel 32 oder hoch 64 Pixel pro Meter, umschaltbar).
   `textures/surfaces.ts` malt die Böden als Kacheln, die sich wiederholen (Asphalt mit Flicken und Rissen, Gehwegplatten,
   Pflaster, Bordstein, Rinne, Rasen, Dach, Tuff), mit Pfützen, großflächiger Helligkeit und Nässe im Shader
   (`world/materials.ts`). `textures/props.ts` malt die Drucke der Straßenmöbel (Litfaßsäule, Werbevitrine, Schilder,
   Zeitungen, Kisten, Tafeln), die Flecken am Boden und die Blätter der Bäume. Alle Inhalte sind erfunden.
3. **Häuser.** `world/buildings.ts` stellt je Grundrissseite eine Wand aus Feldern (Geschosse, Fensterachsen, Erdgeschoss
   mit Laden oder Tür), erkennt Brandwände zum Nachbarn, setzt Dach (Mansarde, Satteldach, flach), Gesims, Balkone,
   Markisen und leuchtende Schilder. Fenster und Türen sitzen **zurückgesetzt in der Wand** (Laibungen, Fensterbank,
   Sturz), dazu Gesimse zwischen den Geschossen, Dachrinne, Fallrohre, Blumenkästen, Klimageräte und Satellitenschüsseln
   als Geometrie. Jedes Fenster hat sein eigenes Licht (Farbton warm bis kalt, Fernseher flackern, `glowTint`). Stil,
   Variante und Geschosse kommen fest aus einem Schlüssel (`keyedRandom`).
4. **Boden und Zubehör.** `world/ground.ts` (Asphalt, Gehweg, Bordstein mit Stein oben, Rinne, Pflaster, Gleise,
   Mittelstriche), `world/props.ts` (Laternen: Peitschenmast an Hauptstraßen, Laterne in Wohnstraßen und auf Plätzen,
   mit echten Lichtern, Lichtschein am Boden und Hof im Dunst), `world/trees.ts` (fünf Low-Poly-Bäume aus Blender: Linde,
   Pappel, Platane, Ahorn, Birke, je 500 bis 700 Dreiecke, Modelle in `world/data/trees.json`, instanziert, Wind), `world/cars.ts` (fünf Automodelle aus einem Seitenprofil mit
   Radkästen und runden Kanten, Lack mit Klarlack), `world/street.ts` (Mülltonnen an den Haustüren, Papierkörbe,
   Altglas, Fahrräder an Laternen und Bügeln, E-Roller, Poller, Litfaßsäulen, Außengastro mit Schirmen und
   Lichterketten, Auslagen der Büdchen, Bänke, Wartehäuschen an den Gleisen, Verkehrsschilder, Ampelmasten mit dunklen
   Lichtern; deren Lage liefert `props.signals`), `world/decals.ts` (Gullys, Kanaldeckel, Laub, Müll, Ölflecken),
   `world/landmark.ts` (Severinstorburg von Hand). Was wo steht, würfeln Schlüssel; `placement.ts` hält fest, wo schon
   etwas steht, und baut jedes Möbel einmal als Vorlage, die dann nur kopiert und je Material und Kachel verschmolzen wird.
5. **Stimmung.** `world/atmosphere.ts`: Nacht, Dämmerung, Tag mit weichem Himmel und Lichtglocke, Sternen, Mond, Nebel,
   Hemisphärenlicht, Mond oder Sonne mit weichen Schatten, zwölf echte Lichter, die alle 0,2 Sekunden den nächsten
   Quellen zugeteilt werden, Regen und nasser Boden mit Pfützen und Spiegelung. Nachbearbeitung (`engine/stage.ts`):
   Bloom, Tonemapping, Farbkorrektur mit leichter Teiltönung (Schatten kühl, Lichter Bernstein), Vignette und feinem Korn.

## Figuren

- **Weiche Figuren** (`people/soft/`, seit 13.12.2026 die Figur hinter `createFigure`): runde Körper aus dem Code statt
  Quadern, weiter aus dem Look-System, mit demselben Skelett, Gang, Gesten und Würfelströmen wie vorher.
  - **Netz** (`soft/mesh.ts`, `SoftMesh`): Röhren aus Ringen (`loft`, Ringe mit Superellipse und Auswölbung), Ellipsoide,
    runde Quader und Röhren entlang eines Pfades (`tube`, parallel mitgeführte Achsen). Jeder Punkt trägt Farbe,
    Knochengewichte (weich an Schulter, Ellbogen, Hüfte, Knie, Hals) und `surface` (Rauheit, Nachtlicht). Gerechnet wird
    in Pixeln zu 1/64 m, `geometry()` macht Meter daraus.
  - **Körper** (`soft/body.ts`): Rumpf aus einem Profil mit Brust, Bauch und Po, Hals, Arme mit Ärmelsaum und Bündchen,
    Hände mit vier gekrümmten Fingern und Daumen, Beine mit Hosensaum, Schuhe. Oberteile färben den Rumpf (offene Jacke,
    Anzug mit V, Tanktop, Steppnähte der Daunenjacke, Streifen der Trainingsjacke).
  - **Kopf und Gesicht** (`soft/head.ts`): Kopf als Gitter über (θ, φ), vorn dichter, mit Nase, Wangen, Kinn,
    Augenhöhlen und einem Mundspalt; Mundhöhle, Zähne (Goldzahn, Grill), Augäpfel mit Iris und Pupille, Lider als Schalen.
    Acht Morph-Ziele (`MORPHS`: Mundwinkel links/rechts hoch, runter, Lippen pressen, spitzen, Brauen innen/außen hoch,
    Brauen runter) und Knochen für Kiefer, Augen und Lider (`soft/rig.ts`, `FACE_BONES`).
  - **Haut** (`soft/paintHead.ts`, Malbrett `soft/raster.ts`): eine Textur von 512 × 256 Pixeln je Kopf mit Schattierung,
    Röte, Falten nach Alter, Bartschatten, Brauen aus Härchen, Lippen, Narben, Veilchen, Tattoos und Haaransatz.
  - **Mimik** (`soft/expression.ts`): Stimmungen (`MOOD_SHAPES`) gleiten weich ineinander, dazu Blinzeln, kleine
    Blicksprünge (ängstlich unruhiger), Reden mit Kiefer und Lippen und die Grundzüge aus dem Look (`lookFace`). Der Körper
    spielt mit (`MOOD_POSTURE`, `Motion.setPosture`: traurig sinkt, wütend macht breit, ängstlich zieht die Arme an).
  - **Haar, Mützen, Zubehör** (`soft/wear.ts`): Frisuren als Schalen über dem Kopf (Fade, Cornrows, Dreads, Zopf …),
    Kopfbedeckungen, Brille, Ohrringe, Bart, Maske, Zigarette, Kragen, Kapuze, Reißverschluss, Krawatte, Ketten, Rucksack,
    Bauchtasche, Kopfhörer, Schal, Tüte, Uhr, Dienstkleidung **ohne Waffen**.
  - **Zwei Stufen** (`FAR_DISTANCE` 10 m, `FAR_LEVEL`, fern ohne Schatten): nah im Mittel rund 29.000 Dreiecke, fern rund 8.300 (weniger
    Teilungen, jeder zweite Ring, keine Zähne); die ferne Stufe wird erst gebaut, wenn die Figur weit weg ist, und tauscht
    nur die Geometrie. Zwei Draw Calls je Figur (Körper, Kopf mit Morphs). Tests in `soft/soft.test.ts`.
- **Quader-Figur** (alt, `createBlockFigure`, Daten `buildFigureData`): bleibt als Vergleich und für die bestehenden
  Tests der Bausteine darunter.
- **Aus dem Code, Quader** (`people/figure.ts`, `paint.ts`, `paintFace.ts`, `paintKit.ts`, `details.ts`, `parts.ts`, `rig.ts`,
  `motion.ts`, `sheet.ts`): kantiger Mensch aus Quadern, ein Netz mit dreizehn Knochen (mit Füßen), eigener Pixel-Bogen
  von 256 × 256 Pixeln bei 64 Pixeln pro Meter, gemalt aus dem Look-System (`lookFor`/`personLook`: Hautton, Gesicht,
  Frisur, Bart, Brille, Mütze, Oberteil, Kette, Narbe …). **Entschieden (12.12.2026): So sind die Figuren im Spiel**, das
  Paket bleibt Reserve für Passanten. Ein Draw Call und im Mittel rund 390 Dreiecke pro Figur (höchstens 564; im Mittel
  33 Quader, höchstens 47).
  - **Aufbau** (`parts.ts`, `sheet.ts`): `Parts.box(bone, at, size)` legt einen Quader an und malt seine fünf Flächen auf
    den Bogen (`Sheet`, ein MaxRects-Packer mit einem Pixel Rand, wirft bei Überlauf; `usage` zeigt die Belegung: im
    Mittel 25 %, höchstens 34 %); `parts.geometry()` führt alle Quader zu einem Netz zusammen. Der Kopf ist immer der
    erste Quader, seine Vorderseite tauscht die Augenbilder.
  - **Gesicht** (`paintFace.ts`, `face.ts`, `gaze.ts`): Nase und Ohren sind eigene Quader (mit Ohrstecker und Creolen),
    die Augen gibt es in vier Bildern (offen, zu, halb, weit). Der `FaceDriver` tauscht sie zum Blinzeln (alle 2 bis 7
    Sekunden, manchmal doppelt) und für die Mundbewegung beim Reden, indem er vier UV-Werte der Kopf-Vorderseite
    umschreibt (kein neues Netz). `Figure.lookAt(Ziel)` dreht den Kopf zum Ziel (reine Rechnung `gazeAt` mit Grenzen für
    Drehen und Nicken, getestet in `gaze.test.ts`); das Labor lässt Figuren in 7 m Nähe den Spieler ansehen. Brille (rund,
    eckig, Sonne), Bart, Brauen, Narbe, Veilchen, Tattoo, Goldzahn, Maske und Sturmhaube sind eigene Zeichnungen.
  - **Körper und Zubehör** (`rig.ts`, `paint.ts`, `details.ts`): `Build` (schmal, normal, kräftig) mit Bauch und
    gebeugter Haltung nach Alter; Kragen, Gürtel mit Schnalle, Taschen, Reißverschlüsse, Kapuze mit Schnüren,
    Schuhkappen, Uhr. Zubehör (`ACCESSORIES`: Rucksack, Bauchtasche, Kopfhörer, Schal, Tüte) würfelt aus einem eigenen
    Strom (`keyedRandom('figure:<Schlüssel>:details')`, `planDetails`, `FigureOptions`), damit ein neues Stück bestehende
    Gesichter nicht verschiebt, und bekommt eine Farbe, die sich von der Jacke absetzt (`contrasting`). Polizei und Zoll
    tragen Abzeichen, Schulterklappen, Gürtel und Funkgerät, **ohne Waffen** (Frage 16). Sehr dunkle Farben hellt
    `liftDark` leicht auf, `edge` setzt helle Kanten (`paintKit.ts`), damit eine schwarze Jacke nicht als Loch im Bild steht.
  - **Bewegung** (`motion.ts`, reine Mathematik, getestet in `motion.test.ts`): Gang mit Knie und Fuß (zwei Gelenke
    je Bein, der Fuß rollt ab und bleibt am Boden), Becken und Schultern drehen gegeneinander, Gewicht wandert über das
    Standbein, Atmen und Umsehen im Stand. Gesten (`GestureKind`): Winken, Handy, Übergabe, Reden; sie liegen über dem
    Gang, der Arm löst sich mit einem weichen Übergang.
  - **Gesichter bei Nacht** (`setNightLift`): Das Gesicht liegt in der Leucht-Schicht des Bogens und wird nachts ein wenig
    angehoben, damit man Augen, Brauen und Mund auch abseits der Laternen liest; das Licht der Welt bleibt unverändert.
  - **Requisiten** (`people/props.ts`): Handy, Tütchen und Geldbündel aus Quadern mit Pixel-Textur (Scheine sind
    erfunden, keine Nachbildung echter Banknoten). Die Figur hält in der Geste „Handy“ das Handy, die Ego-Hände halten
    alle drei.
- **Aus dem Paket** (`people/packFigure.ts`): Quaternius „Ultimate Modular Men/Women“, CC0, mit fertigen Bewegungen
  (Idle, Walk, Gesten als Schleife). Haut, Haar und Oberteil lassen sich nach dem Look umfärben, das Gesicht nicht.
- Beide folgen der Schnittstelle `Figure` (`people/types.ts`), das Labor stellt sie in `lab/people.ts` nebeneinander.

## Ego-Sicht: Hände und Anzeige

- **Hände** (`ego/hands.ts`, `arm.ts`, `poses.ts`, `phoneScreen.ts`): Zwei Arme aus Quadern, deren Gelenke ein
  Zwei-Knochen-Rechner aus Schulter und Handposition ableitet (`solveArm`, getestet in `arm.test.ts`); Haut und Ärmel
  kommen aus dem Look des Spielers. Haltungen als Daten (`POSES`): **Handy** in der rechten Hand (Bildschirm mit Uhr,
  Nachricht und Dock, gemalt in `phoneScreen.ts`; nachts wirft er einen bläulichen Schein auf die Hand), **Übergabe** mit zwei offenen Händen
  (Tütchen in der rechten, Geld in der linken Hand), **Fäuste** mit Schlag (`PUNCH`). Die Haltung wechselt weich, Gehen wippt, Mausbewegung
  lässt die Hände leicht nachschwingen, Atmen hebt sie. Die Posen prüft `poses.test.ts` (liegen im Bild, links und
  rechts stimmen, nichts rutscht aus der Hand).
- **Zweite Ebene** (`engine/stage.ts`, `addOverlay`): Die Hände haben eigene Kamera und eigenes Licht und werden nach der
  Welt gezeichnet, vor dem Bloom, mit gelöschtem Tiefenpuffer. So ragen sie nie in Wände und der Bloom erfasst sie
  trotzdem. Das Licht der Hände (`HAND_LIGHT`) folgt Nacht, Dämmerung und Tag; die Zahl der Lichter bleibt gleich, damit
  nichts neu übersetzt wird (`hands.warm` übersetzt die Shader schon beim Laden vor).
- **Anzeige** (`ego/hud.ts`, Stil „Glas“ wie im 2D-Spiel, Klassen `hud-*` in `lab/lab.css`): oben die Uhr mit Wochentag
  und Wetter, darunter der nächste Termin; links unten sauberes Geld und Schwarzgeld als zwei Chips; rechts unten Ort,
  Veedel und fünfstufige „Aufmerksamkeit“ (Heat); in der Mitte ein Punkt, der bei einem Ziel zum Ring wird und den Hinweis
  „E Ansprechen <Name>“ zeigt. Die Werte im Labor sind Platzhalter.

## Leben auf der Straße

`life/` belebt den Kiez: `createLife(scene, kiez, { key, places, keepClear })` gibt `update(dt, camera)`, `setMood(mood,
rain)`, `stats`, `advance(sekunden)` und `dispose` zurück. Was wo los ist (Plätze, Haltestelle, Ampeln, Taubenplätze,
Szenen), steht als Daten in `places.ts` (`CHLODWIGPLATZ_LIFE`). Die Rechnung ist reine Logik ohne three.js und DOM und
getestet; gezeichnet wird in den `*View.ts`. Zufall nur fest aus Schlüsseln (`keyedRandom('life:…')`).

- **Passanten** (`paths.ts`, `crowd.ts`): Wegnetz auf den Gehwegen (Linien neben den Fahrbahnen, Fußwege, Raster auf den
  Plätzen, Überwege an Kreuzungen), nur wo man stehen kann (Block, kein Haus, nicht auf den Gleisen) und ohne Kante durch
  eine Wand. Jeder hat ein Ziel 40 bis 150 m weit (ein gutes Drittel auf einem Platz) und läuft es mit A* ab: bummeln,
  einkaufen mit Tüten, Hund Gassi führen, joggen, Kinderwagen schieben, aufs Handy schauen, Pärchen, ältere Leute. Man
  hält sich rechts, weicht einander und dem Spieler aus (persönlicher Raum gut ein Meter) und bleibt ab und zu stehen.
  Nachts weniger und andere Leute, bei Regen ein Teil mit Schirm.
- **Szenen** (`scenes.ts`): Schlange am Büdchen, Raucher vor der Kneipe (Glut, nachts mit Licht), Grüppchen, die reden
  (`talk`, Blick zueinander), ein Streit (`angry`/`scared`), ein Straßenmusiker mit Gitarre und Zuhörern, jemand, der beim
  Telefonieren auf und ab geht, ein Pärchen vor dem Schaufenster, Wartende an der Haltestelle, die einsteigen.
- **Verkehr** (`lanes.ts`, `traffic.ts`): Spuren aus `data.roads` mit Rechtsverkehr und Einbahnstraßen, Bögen über die
  Kreuzungen, Ampeln an einigen Kreuzungen (zwei Gruppen, nicht im Kreisel). Autos, Taxis, Lieferwagen, Radfahrer und
  E-Roller halten Abstand entlang der Spur, warten an einer Haltelinie, die nicht in fremde Spuren ragt, und fahren nur in
  eine Kreuzung, wenn kein kreuzender oder einmündender Weg belegt ist (`junctionConflicts`); in den Kreisel fädelt nur ein,
  wer ihn halb leer findet. Nachts Scheinwerfer mit Lichtkegel auf der Straße und Rücklichter, die beim Bremsen heller werden.
- **Stadtbahn und Bus**: siehe Abschnitt "Bahn und Bus".
- **Tauben** (`flock.ts`): Schwärme picken auf dem Platz, fliegen vor dem Spieler, Hunden und Radfahrern auf und landen
  an einem anderen Platz.

Figuren kommen nur über `createFigure` aus `people/` (Looks aus `personLook` mit eigenen Schlüsseln, Gruppen in
`cast.ts`), eigene Modelle (Fahrzeuge, Bahn, Hund, Tauben, Kinderwagen, Rad, Schirm, Gitarre) sind weiche Low-Poly-Formen
aus dem Code (`models.ts`, Farbe je Ecke, gleiche Teile instanziert). Sparen: Figuren über 40 m rechnen nur jedes dritte
Bild, über 90 m sind sie aus; Passanten leben im Umkreis von 95 m, Fahrzeuge von 170 m, neue kommen außer Sicht am Rand.

## Bahn und Bus

Stadtbahn und Busse am Chlodwigplatz, mit Fahrplan, Halt und Zielanzeigen. **Ohne Logo, Schriftzug oder Wappen**: nur Farben
(Weiß, Rot, dunkles Fensterband), Formen, Liniennummern und Ziele. Was von der Kölner Linienführung stimmt und was nicht
nachgeprüft ist, steht in `docs/recherche/kvb-chlodwigplatz.md`.

- **Modelle** (`tools/build-vehicles.py`, Ausgabe `world/data/transit.json`, getrennt von `vehicles.json`; ein Lauf mit
  `--write` und Modellnamen ersetzt nur diese Modelle in den Dateien): `tram_head` (mit Stromabnehmer am Fahrdraht, 5,5 m) und
  `tram_tail` (je ein Wagenteil, 14,4 m, 2,67 m breit, Führerstand bei +X), `tram_door` (ein Türflügel, eigene Instanzen, damit
  er aufgehen kann), `bus_solo` (12 m), `bus_front` und `bus_rear` (Gelenkbus, 9,5 + 8,6 m mit Faltenbalg-Stummeln).
  Bahn: Querschnitts-Loft mit Subsurf, Hülle als dünne Schale mit **offenen** Fenster- und Türöffnungen (Boolean), dahinter
  Innenraum mit Sitzen, Haltestangen, Deckenlicht (nachts leuchtend, Art `window_lit`) und Fahrgast-Silhouetten; große
  gewölbte Frontscheibe, Scheinwerfer und Rücklichter, Zielanzeige als Vertiefung, Türtaster (grün), Kupplung, Drehgestelle mit
  Schürzen, Dachklimageräte, Faltenbalg. Bus: Loft, Frontscheibe, Zielanzeige vorn und seitlich, Türen als Aufdruck, Radhäuser,
  Spiegel, Dachanlagen. Nah rund 13 Tausend Dreiecke je Bahnteil (ein Zug nah: höchstens zwei Teile), fern rund 1 Tausend;
  Bus nah 4 bis 5,5 Tausend. Die Zielanzeigen sind **Vierecke aus einem Schildatlas** (`life/signs.ts`: LED-Punktraster
  orange auf Schwarz, Abfahrtstafel, Haltestellenschild; ein Draw Call), nicht im Modell; das Modell liefert nur Ort und
  Richtung (`signs` in `transit.json`).
- **Daten** (`life/transit.ts`, reine Daten): Linien 15 (Chorweiler / Ubierring) und 16 (Niehl / Bonn-Bad Godesberg),
  Takt (`TRAM_HEADWAY`: tags 105 s, nachts 270 s je Richtung, mit kleinem Schlüssel-Jitter; im Spiel dichter als in
  Wirklichkeit), Aufenthalt `TRAM_DWELL` 20 s, Buslinien 132, 133, 106, 142 mit Strecke (Wegpunkte), Haltestellen
  (`world/data/transitStops.ts`) und Takt.
- **Bahn** (`life/tramPlan.ts`): Bewegung als ruckbegrenzte S-Kurve (`accelCurve`: Beschleunigung steigt und fällt weich,
  Ort und Tempo geschlossen berechnet, Bremsen ist dieselbe Kurve rückwärts), Tür-Ablauf (öffnen 1,2 s nach dem Stillstand, schließen
  4,4 s vor der Abfahrt; die Klingel ist nur ein Kommentar, kein Ton), Fahrplan `createTimetable` (Linien im Wechsel, Gleis für
  Gleis, Nachttakt; Abfahrten fest aus `keyedRandom`). Die Anzeige an der Haltestelle (`Abfahrtstafel`) liest denselben Plan
  (`upcoming`) und zeichnet nur bei geändertem Text neu. `life/tramView.ts` setzt je Zug vier Wagenteile (zwei gekuppelte
  Wagen, hintere Teile gedreht), Lichter je Teil (`setVehicleLamps`: vorn weiß, hinten rot, Mitte aus), Türflügel auf der
  Bahnsteigseite (Stöpsel-Tür), Zielanzeige vorn und hinten, und hält an, wenn der Spieler im Gleis steht oder der Zug davor
  zu nah ist.
- **Bus** (`life/busPlan.ts`, `life/busView.ts`): eigene Simulation, die den Verkehr nur liest. Der Weg einer Linie wird
  aus Wegpunkten über die Fahrspuren (`life/lanes.ts`) und Bögen der Kreuzungen berechnet (`buildRoute`, kürzester Weg), die
  Haltestelle ist ein Bogenpunkt auf der Spur. Der Bus bremst vor dem Vordermann (Auto, Bus, Fußgänger auf der Fahrbahn),
  hält an roten Ampeln (`lightColor`) und fährt nur in eine Kreuzung, wenn dort nichts im Weg ist; dann steht er 10 bis 18 s an der
  Haltestelle und fährt weiter. Die Busse zählen für den Verkehr als Hindernis (`movers()`), damit Autos dahinter bremsen. Gelenkbusse
  werden als zwei Teile gezeichnet, die auf dem Weg nachlaufen.
- **Haltestellen**: Häuschen und Schild der Bahn in `tramView.ts` (Bahnsteig, Wartehäuschen, Schild mit Name und Linien,
  Abfahrtstafel), Häuschen und Schild der Bushaltestellen in `world/street.ts` (`busShelters`, Möbel `shelter`, `stopsign`).
- **Stöße**: `Life.footprints()` liefert (aus `TramView.footprints()` und `BusSim.footprints()`) die aktuellen
  Rechtecke (`Footprint`: Mitte, Richtung, halbe Länge und Breite) für `engine/player.ts`.
- **Messwerte** (Labor, Ring, Tag, vorher gegen nachher): siehe unten im Bericht der Änderung; Budget war +20 Draw Calls und
  +120 Tausend Dreiecke. Tests: `life/tramPlan.test.ts`, `life/busPlan.test.ts`, `world/vehicles.test.ts`.

## Häuser aus Blender

Die Fassaden bleiben aus Kacheln des Atlas gelegt, dazu kommt eine **Bauteil-Bibliothek aus Blender**:
`tools/build-facade-parts.py` (Python-Paket `bpy`, Python 3.13) baut 75 Teile und 13 Profile, schreibt
`world/data/facade-parts.json` (rund 440 KB: Millimeter als ganze Zahlen, Normalen und Farben als Indizes in Tabellen,
Dreiecksindizes je Material) und `tools/facade-parts.blend` (alle Teile nebeneinander zum Weiterbauen). Alles ist fest
gebaut, neu erzeugen ergibt dieselben Teile.

- **Teile** (`world/facadeParts.ts`, `PartSink.add`): Fenster je Stil in zwei Varianten mit Rahmen, Flügeln und Sprossen,
  Stuck-Faschen mit Verdachung, Schlussstein und Konsolen, Werkstein-Stürze, Fensterbänke, Fensterläden, Rollladenkästen,
  französische Balkone, Kellerfenster mit Gitter, Gründerzeit-Türen mit Portal und Stufen, Haustüren, Tore, Balkone aus
  Gusseisen und Beton, Erker, Schaufenster-Rahmen, Markisen-Arme, Ausleger, Eckquader, Gauben (Mansarde und Ziegeldach),
  Dachfenster, Schornsteine, Fallrohr-Teile, Klimageräte, Schüsseln, Blumenkästen, Lampen, Klingeltafeln.
- **Profile** (`PartSink.sweep`): Hauptgesims, Stockwerksgesims, Sockel, Attika-Abdeckung, Windbrett, Ortgang, First,
  Dachrinne; sie werden mit Gehrung entlang der Hauskanten gezogen.
- **Material-Klassen** (`stone`, `wood`, `accent`, `metal`, `glass`, `tile`, `roofing`, `plant`): Jedes Teil hat Farbe je
  Ecke; der Browser tönt je Haus ein (Stein und Stuck mit der Zierfarbe des Hauses, Holz mit der Rahmenfarbe, Türen
  mit der Türfarbe, Firstziegel mit der Dachfarbe). Metall und Glas laufen im Material `props`, damit jede Kachel einen
  Draw Call weniger braucht.
- **Dächer** (`world/roofs.ts`, reine Rechnung mit Test): Satteldach und Walmdach über dem kleinsten Rechteck um den
  Grundriss (First parallel zur langen Seite, Neigung 34 Grad, Überstand nur, wo kein Nachbar steht, Walm nur an freien
  Enden), Mansarde mit echten Gauben, abgestumpftes Dach für Grundrisse, die kein Rechteck sind. Brandwände sind eigene
  Kacheln (`firewall:0..3` in `textures/tiles.ts`: Flecken, Risse, abgeplatzter Putz, Umriss eines Nachbarhauses).
  Häuser ohne Höhe in den Daten haben je Haus leicht andere Geschosshöhen, so stehen die Traufen einer Zeile versetzt.

**Stufen** (`world/buildings.ts`, `update(Kamera)` aus `kiez.update`; neu gerechnet wird nach 3 m Weg oder alle 30
Bilder, mit Spielraum an den Grenzen): Die Häuser sind in Kacheln von 160 m und 80 m geordnet. Stufe 3 (weit, ab
rund 220 m): Wandflächen und Dach. Stufe 2 (fern, ab rund 70 m): glatte Wände mit den gemalten Fenstern. Stufe 1 (mittel):
Nischen mit einfachen Bänken, Türen, Tore, Schaufenster-Rahmen, Balkone, Erker, Gesimse, Dachränder, Schornsteine. Stufe 0
(nah, etwa 20 m) ist eine Auflage in Kacheln von 40 m aus Bauteilen: Fenster mit Faschen, Läden, Gauben, Eckquader,
Klingeln, Lampen, Rohrschellen. Fehlende Kacheln entstehen beim ersten Bedarf, alle Häuser einmal in Stufe 2 beim Laden
(so entstehen Läden und Türen wie zuvor). Bauteile und Entscheidungen fallen mit festen Würfen (`hash01`, `keyedRandom`) auf
jeder Stufe gleich; die Würfelfolge der alten Fassaden bleibt unverändert.

**Messwerte** (Bilder ohne Grafikkarte, Tag, trocken, Leben an; Draw Calls / Tausend Dreiecke, vorher → nachher):
Platz 467 / 2516 → 466 / 1882, Büdchen 419 / 2434 → 419 / 1806, Ubierring 390 / 2369 → 392 / 1786, Kreisel 541 / 3002 →
533 / 2284, Seitenstraße 336 / 1903 → 335 / 1717, Überblick 513 / 3031 → 470 / 1408. Die Häuser kosten also trotz der
Bauteile weniger Dreiecke als vorher (die fernen Stufen sparen mehr, als die Nähe kostet) bei gleich vielen Draw Calls.
Spielraum zum Feinstellen: `DETAIL_CUT` (Abstand der Auflage, 20 m; 30 m kostet in der Seitenstraße rund 300 Tausend
Dreiecke mehr), `LEAF_CUTS` und `BIG_CUTS`. Messen: `node scripts/game3d-shots.mjs`, `lodStats()` am `BuildingsResult`.

## Messwerte

Alles zusammen (glatte Welt, weiche Figuren, Leben auf der Straße) rechnet auf Augenhöhe rund 400 bis 460 Draw Calls und 2,5 bis 2,9 Millionen Dreiecke (gezählt wird alles, was
die Grafikkarte in einem Bild zeichnet, auch das Schattenbild der Sonne; Budget im Konzept seit dem 13.12.2026: 600
Draw Calls und 3 Millionen Dreiecke; mit dem Pixel-Look und Quader-Figuren waren es 150 bis 200 Draw Calls und 275 bis
342 Tausend Dreiecke). Den größten Teil tragen die Fassaden mit ihren zurückgesetzten Fenstern (rund 1,3 Millionen
Dreiecke im ganzen Kiez), dann die Straßenmöbel (rund 0,8 Millionen), die Figuren (nah rund 29 Tausend, ab 10 m rund
8 Tausend je Figur, zwei Draw Calls), Autos und Bäume. Wird es eng, lassen sich Fenster in der Ferne flach zeichnen und
kleine Möbel ohne Schatten. Die Hände sind aus
einzelnen Quadern und kosten je nach Haltung 11 (Handy), 28 (Fäuste)
bis 42 (Übergabe) Draw Calls, aber nur 120 bis 500 Dreiecke; die Anzeige ist HTML und kostet keinen Draw Call. Wird es
eng, lassen sich die Quader der Hände zu einem Netz zusammenfassen. Die Bilder entstehen ohne Grafikkarte; **Bilder pro
Sekunde sind dort nicht aussagekräftig**, die zeigt das Bedienfeld im Browser auf dem eigenen Rechner.

## Fahrzeuge aus Blender

Alle Fahrzeuge sind in Blender modelliert (`tools/build-vehicles.py`, Python-Paket `bpy`; ohne Argumente alle Modelle, mit
Modellnamen ein Teillauf nach `/tmp/vehicles-partial.json`). Ausgabe: `world/data/vehicles.json` (rund 1,2 MB: Lagen in
Tausendstel als Int16, Normalen Int8, Verdeckung Uint8, Indizes Uint16, Base64) und `tools/vehicles.blend`. Modelle: `klein`,
`kombi`, `limousine`, `suv`, `van` (auch parkender Transporter), `taxi` (Dachschild mit dem einzigen erlaubten Text "TAXI"),
`bike`, `escooter`, `stroller`. Bahn und Busse stehen in `world/data/transit.json` (siehe "Bahn und Bus").
Karosserie als Querschnitts-Loft mit Subsurf, Radhäuser per Boolean, Scheiben, Lampen, Kühlergrill und Türfugen als auf die
Hülle projizierte Flächen, Felgen mit Speichen, Reifen mit Profilkante; Kennzeichen und Schriftzüge sind erfunden, keine Marke.

Jedes Teil trägt eine Art (`paint`, `glass`, `rubber`, `chrome`, `plastic`, `interior`, `light_front`, `light_rear`, `metal`,
`plate`, `body`, `window_lit`, `sign`); `world/vehicles.ts` vereint die Teile einer Stufe zu einer Geometrie (Attribut
`aSurf` = Art und Verdeckung) und `createVehicleMaterial` liest daraus Rauheit, Metall, Klarlack und Leuchten. Der Lack ist je
Instanz tönbar (`setVehiclePaint`, Farbe weiter fest aus dem Schlüssel), Bremslichter je Instanz (`setVehicleBrake`),
Scheinwerfer und Rücklichter leuchten nachts (`setNight`). **Zwei Stufen je Modell**: nah rund 7 Tausend Dreiecke je Auto
(Fahrrad 3,4 Tausend, Bahnwagen 5,2 Tausend), fern 500 bis 900; nah bis `NEAR_DISTANCE` (26 m), fern bis `HIDE_DISTANCE`
(120 m), dahinter fehlen Autos. Ein Draw Call je Modell und Stufe; die parkenden Autos sortiert `ParkedField` in
`world/cars.ts` nur nach 3 m Kamerabewegung oder 0,5 s neu, der Verkehr (`life/trafficView.ts`) je Bild, die Bahn
(`life/tramView.ts`) und der Kinderwagen (`life/walkersView.ts`) schalten die Stufe nach Abstand.

Messung (Labor, Tag, ohne Regen, Draw Calls / Tausend Dreiecke), vorher gegen nachher: Platz 467 / 2516 gegen 433 / 2390,
Bädchen 419 / 2434 gegen 396 / 2309, Ring 390 / 2369 gegen 361 / 2178, Kreisel 541 / 3039 gegen 516 / 2972 (Nacht Kreisel
483 / 2848). Die Fahrzeuge kosten also weniger als die Quader-Modelle vorher. Test: `world/vehicles.test.ts`.

## Straßenmöbel aus Blender

Alle Möbel und Kleinteile der Straße sind echte Modelle aus Blender (Fasen, Schrauben, Rippen, Griffe, Scharniere,
Räder): Mülltonne, Papierkorb, Altglascontainer, Fahrräder (zwei Rahmen und ein Wrack), E-Roller, Poller, Litfaßsäule,
Bistro-Tische und -Stühle, Schirm, Bank, Fahrradbügel, Wartehäuschen, Haltestellenschild, Verkehrsschilder, Ampel,
Kistenstapel, Zeitungsständer, Aufsteller, Kübel, Peitschenmast und Laterne, dazu Hydrant, Briefkasten (gelb, ohne
Zeichen), Abfallstation, Absperrgitter, Bauzaun, Leitkegel, Fahrkartenautomat, Paketstation (grau), Verteilerkasten,
Gullydeckel und Straßenablauf.

- **Skript:** `tools/build-furniture.py` (Bibliothek `furniture_geo.py`, Modelle in `furniture_models*.py`), gestartet
  im Ordner `tools` mit dem Python-Paket `bpy`: `python build-furniture.py [Namen]`. Es schreibt
  `world/data/furniture.json` (ca. 0,8 MB) und `tools/furniture.blend` (Objekte je Modell und Stufe).
- **Format:** je Modell vier Detailstufen; je Stufe Teile nach Material (Metall, Lack, Glas, Holz, Kunststoff, Gummi,
  Licht, Stoff, Stein, Druck). Positionen in Millimetern, weiche Normalen aus Blender (`mesh.corner_normals`),
  Palettenfarbe je Ecke, bei bedruckten Flächen UVs; ein zlib-Block je Teil. `t: 1` heißt tönbar (Lack der Tonne, Stoff des
  Schirms), `slot` ist der Platz im Druck-Atlas (`ad`, `face`, `crate`, `papers` füllt das Exemplar über `prints`).
- **Laufzeit:** `world/furniture.ts` (`FurnitureLayer.add(id, x, y, h, heading, { tint, rotX, scale, prints })`)
  entpackt einmal und verschmilzt je Kachel, Stufe und Material zu einem Netz. Stufe 0 nah, ab 25 m ohne Kleinteile,
  ab 60 m grobe Form, ab 120 m Silhouette (nur hohe Dinge), ab 260 m nichts. Ab Stufe 1 fallen Metall und Glas ins feste
  Material, ab Stufe 2 alles (weniger Zeichenaufrufe); für Stufe 2 und 3 gibt es zusätzlich Kacheln von 80 und 160 m,
  die ihre feinen Kacheln ersetzen, sobald sie ganz in der Ferne liegen. Neu sortiert wird nur alle 0,5 s oder nach 3 m.
  Orte und Würfe bleiben in `street.ts`, `props.ts` (Lampen mit Licht und Hof) und `decals.ts` (Gully, Ablauf).
- **Ansehen:** Labor mit `?moebel=alle` oder `?moebel=bin240,bench` (dazu `dreh`, `abstand`, `hoehe`, `oben`).
- **Messwerte** (Tag, ohne Leben, Zeichenaufrufe / Dreiecke, vorher → nachher): Platz 373 / 2204k → 402 / 2223k,
  Büdchen 341 / 2125k → 363 / 2140k, Ring 322 / 2201k → 348 / 2150k, Kreisel 399 / 2561k → 396 / 2368k,
  Gasse 270 / 1729k → 302 / 1724k; Platz nachts 421 / 2602k. Die Möbel kosten höchstens etwa 30 Zeichenaufrufe.
- **Grenzen:** Rauheit und Glanz gibt es nur je Sammler (fest, Lack, Metall, Glas, Licht, Druck), nicht je Material.

## Lizenzen

Overture Maps Foundation (Gebäude, Straßen, Grün) unter ODbL 1.0, © OpenStreetMap-Mitwirkende; Esri Community Maps
(CC-BY-4.0) und Microsoft ML Buildings (ODbL) für einzelne Grundrisse; Quaternius-Figuren CC0 1.0. Einzelheiten:
Kopf von `world/data/chlodwigplatz.ts` und `public/game3d/models/LIZENZ.md`.
