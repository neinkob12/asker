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
  drive/               Autos, Räder und Roller klauen und fahren: Fahrphysik, Federung, Stöße, Verfolgerkamera, Zielsuche (Logik ohne three.js) und `index.ts` als Verbindung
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
   Pappel, Platane, Ahorn, Birke, je 700 bis 860 Dreiecke, Modelle in `world/data/trees.json`, instanziert, Wind). Die Krone ist ein einziger geschlossener Körper: Laubballen werden in Blender per exakter Boolean-Vereinigung verschmolzen, dann eingedampft (jede Kante gehört zu genau zwei Dreiecken, Normalen außen, `world/trees.test.ts` prüft das). Früher wurden innere Flächen einzeln gelöscht; dabei entstanden Löcher, durch die man durch die Krone sah. Hauptäste laufen in die Krone, einzelne Blattbüschel sitzen am Rand, die Unterseite ist dunkler gefärbt als das Dach, `world/cars.ts` (fünf Automodelle aus einem Seitenprofil mit
   Radkästen und runden Kanten, Lack mit Klarlack), `world/street.ts` (Mülltonnen an den Haustüren, Papierkörbe,
   Altglas, Fahrräder an Laternen und Bügeln, E-Roller, Poller, Litfaßsäulen, Außengastro mit Schirmen und
   Lichterketten, Auslagen der Büdchen, Bänke, Wartehäuschen an den Gleisen, Verkehrsschilder, Ampelmasten mit dunklen
   Lichtern; deren Lage liefert `props.signals`), `world/decals.ts` (Gullys, Kanaldeckel, Laub, Müll, Ölflecken),
   `world/landmark.ts` (Severinstorburg von Hand). Was wo steht, würfeln Schlüssel; `placement.ts` hält fest, wo schon
   etwas steht, und baut jedes Möbel einmal als Vorlage, die dann nur kopiert und je Material und Kachel verschmolzen wird.
5. **Stimmung.** `world/atmosphere.ts`: Nacht, Dämmerung, Tag mit weichem Himmel und Lichtglocke, Sternen, Mond, Nebel,
   Hemisphärenlicht, Mond oder Sonne mit weichen Schatten, zwölf echte Lichter (weich ein- und ausgeblendet, siehe „Ruhiges Licht“), die den nächsten
   Quellen zugeteilt werden, Regen und nasser Boden mit Pfützen und Spiegelung. Nachbearbeitung (`engine/stage.ts`):
   Bloom, Tonemapping, Farbkorrektur mit leichter Teiltönung (Schatten kühl, Lichter Bernstein), Vignette und feinem Korn.

## Ruhiges Licht

Rückmeldung des Spielers: Das Licht flackert, die Blendsterne auf Lampen, Scheinwerfern und Autolack sind zu stark. Alle
Stellschrauben stehen an einem Ort: `engine/lightStyle.ts` (`LIGHT_STYLE`).

Ursachen (gemessen mit `scripts/game3d-flicker.mjs`, Nacht, `leben=0`, kleine Kamerabewegung, Kennzahl „Spitze“ = 99,9 %-Quantil
der zweiten Differenz der Kachelhelligkeit, vorher → nachher):

- **Z-Fighting am Wartehäuschen** (Glasscheibe und deckungsgleicher „Sichtstreifen“ im Blender-Modell): größte Einzelquelle,
  Ring 80,6 → 7,9. Behoben mit `polygonOffset` am Glas (`world/materials.ts`).
- **Bloom mit hartem Schwellwert** auf HDR-Funken: eigener Vorfilter (`BLOOM_PREFILTER` in `engine/stage.ts`: vier Taps mit
  Karis-Gewicht, Kappung je Tap, weiches Knie), dazu `hdrMax` im Fragment-Shader. Danach bringt Bloom kein Flimmern mehr.
- **Echte Punktlichter** (Glanz auf Pflaster, Asphalt): `world/lightPicker.ts` blendet Lichter weich über `fadeSeconds` und
  wechselt eine Quelle erst, wenn sie ausgeblendet ist; Schattenkamera rastet in Texelschritten ein.
- **Fensterfernseher**: harter Schnitt mit 2,3 Hz → langsames Wogen und alle 5 s ein Szenenwechsel mit Überblendung.
- **Bremslichter** (`life/trafficView.ts`): glätten statt jedes kleine Bremsen an- und auszuschalten (Wechsel pro Minute −74 %).
- **Glanzlichter auf Lack, Glas und Chrom**: größere Rauheit (`smooth`, `vehicle.clearcoatRoughness`), schwächere
  Scheinwerfer (`vehicle.headNight`, `beamOpacity`), kleinere Höfe (`halo`).

Messung (Ring 80,6 → 7,9; Gasse 15,7 → 10,0; Platz 15,3 → 7,6; zeitabhängig Gasse 2,4 → 0,6): das Ziel „3-mal kleiner“
ist beim Ring und beim Zeitflackern erreicht, bei Gasse und Platz nur etwa 1,6- bis 2,5-fach (Zickzack 1,9- bis 2,5-fach). Rest:
Glitzern auf Kopfsteinpflaster, Baumkronen-Facetten, Fensterkanten. Nicht angefasst: Läden von innen (`world/interiors/layer.ts`),
Bremslichter der Busse. Bildzeit unverändert (Software-Renderer, Platz 1745 → 1760 ms), Draw Calls und Dreiecke gleich.
Die Messung läuft mit SwiftShader; auf einer echten GPU (MSAA, anisotrope Filter) kann es anders aussehen. Regen ist nicht
in den Zahlen (Tropfen dominieren), sondern nur auf Bildern geprüft.

Messen: `node scripts/game3d-flicker.mjs --szenen=gasse,platz --zeit=nacht --leben=0 --bewegung=gehen --laeufe=warm,normal,bloom:bloom,lichter:lichter`
(Schalter bloom, env, lichter, schatten, korn, regen, glas, moebel; Ausgabe `ergebnis.json`, Heatmaps, Bilder).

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
- **Gang und Laufen** (`people/motion.ts`, reine Rechnung, getestet in `motion.test.ts`; Überarbeitung 14.12.2026, Rückmeldung
  „klobig“): Der Kontaktpunkt des Fußes steht in der Standphase fest in der Welt (Ferse, Sohle, Ballen; Bahn aus
  Schrittlänge und Abrollen, `rollOffset`), die Frequenz folgt aus Tempo und Schrittlänge, Test „rutschen“ misst die Eckpunkte
  der Sohle (vorher 24 Prozent des Tempos, jetzt etwa 4 bis 5). Tempo bestimmt Standanteil, Absenkung und Fußhub
  (`STANCE_BY_SPEED`, `DROP_BY_SPEED`, `LIFT_BY_SPEED`); ab etwa 2 m/s Übergang in einen Lauf mit Flugphase, Ellbogen
  rechtwinklig, Vorlage. Das Becken kippt zur Schwungbeinseite (die Beine neigen sich, damit die Füße unter dem Körper
  bleiben), wandert über das Standbein und dreht gegen die Schultern; die Ellbogen laufen den Schultern mit Phasenversatz
  nach. Kleine Schritte beim Anfahren (`stepAmount`). Jede Figur hat einen festen Gangstil (`GaitStyle`, `gaitStyleOf`:
  Schritt, Armschwung, Hüftschwung, Neigung, Hub, Unruhe im Stand; Ältere kürzer und gedämpft) aus einem eigenen
  `keyedRandom`-Strom. **Drehen auf der Stelle:** Die Figuren melden ihre Blickrichtung mit `motion.setHeading(yaw)`; aus der
  Änderung rechnet die Bewegung Tritte auf der Stelle, der Standfuß dreht gegen den Körper (Sprünge über 90 Grad zählen als
  Umsetzen). `MotionOptions.bodyScale` rechnet das Tempo auf die Figur um. Labor: `?ansicht=gang` mit `&gangtempo=<m/s>`,
  `&gangwinkel=<Grad>` (-90 von vorn, 90 von hinten) und `&gangschluessel=<Schlüssel>`. Körper: Daunenjacken weniger
  ballonartig (Kammern wölben sich zwischen den Nähten), Arme etwas schlanker, Kopf 7 Prozent größer (`HEAD_SCALE`).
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
  Nachts weniger und andere Leute, bei Regen ein Teil mit Schirm. Runde Hindernisse (der Brunnen) stehen in
  `LifePlaces.obstacles`: Dort steht niemand, und kein Weg führt hindurch (`SegmentGrid.nearest` überspringt Strecken mit
  `ref` −1, darum zählte der Brunnenring für die Passanten nicht).
  **Verhalten der Passanten (14.12.2026, Neubau der Steuerung):** Der Körper ist die Wahrheit. Jeder Passant hat einen
  `heading`, dreht ihn mit begrenzter Rate (5,2 rad/s auf der Stelle, im Gehen weniger: Bogenradius ab einem halben Meter) auf
  einen Punkt mit Vorausblick (0,7 bis 2,4 m) zu und geht immer dorthin, wohin der Körper zeigt; das Tempo fällt mit dem
  Winkel zum Ziel (bei einer Kehrtwende steht er, dreht sich, geht los). **Ursache des Rückwärtsgehens:** Die Blickrichtung
  wurde als Vektor weichgezogen und wieder normiert; bei genau entgegengesetzter neuer Richtung (neuer Weg beginnt gegen die
  Gehrichtung) ist das ein fester Punkt, der Körper blieb bis zu 25 s verkehrt herum, während die Position schon dem neuen
  Weg folgte. Die Wegsuche nimmt jetzt von zwei Wegen den mit der kleineren Kehrtwende. Weitere Regeln: Ausweichen mit
  Gedächtnis (Seite bleibt 1,4 s, früher bei schneller Begegnung), Abstand 0,5 m (nur wer geht, macht Platz), Stau ist ein
  Zustand (`Walker.wait`: `light`, `traffic`, `queue`, `jam`), festgefahrene gehen kurz durch andere hindurch;
  gegen Festes (`WalkEnv.solid`) schleift er vorbei und hält sich danach eng am Weg (`hug`). Übergänge: `buildWalkGraph`
  nimmt die echten Übergänge der Welt (`crossings`, nur 8 im Kiez) und die Überwege an den Straßenenden; auf die Fahrbahn
  geht er nur dort (`Span`, nach und nach gesucht). An Ampeln wartet er bis zum Rot der Autos (`signals.ts`, parallele Gruppe
  der Spuren), ohne Ampel schaut er auf den Verkehr (`CrowdInput.vehicles`); nach 26 s geht er trotzdem. Türen
  (`CrowdOptions.doors`): Manche erscheinen vor einer Tür, manche gehen hinein und sind weg; nichts erscheint oder verschwindet
  im Blickfeld des Spielers (`CrowdInput.yaw`, Wand dazwischen zählt als unsichtbar). Beim Stehen schaut er ins Schaufenster
  (`fronts`) oder um sich. Tempo als Daten (`WALKER_SPECS`, persönlicher Faktor 0,93 bis 1,07, Eilige 1,15 bis 1,27, Regen +10 %).
  Wegsuche höchstens eine je Schritt. Die Umgebung (`walkEnv.ts`) ist aus `createLife` herausgezogen, damit die Probe dieselbe
  Welt benutzt. **Probe:** `walkHarness.ts` (`runWalkProbe`, Welt ohne Browser, Verkehr mit Ampeln, ein Spieler geht durch die
  Menge) zählt Rückwärts-Gehen, Zappeln, Stehen ohne Grund, Fahrbahn abseits der Übergänge, Wände und Möbel, Abstand, Ampeln,
  Auftauchen im Blick und das Gehtempo; `walkers.test.ts` prüft Grenzwerte.
- **Szenen** (`scenes.ts`): Schlange am Büdchen, Raucher vor der Kneipe (Glut, nachts mit Licht), Grüppchen, die reden
  (`talk`, Blick zueinander), ein Streit (`angry`/`scared`), ein Straßenmusiker mit Gitarre und Zuhörern, jemand, der beim
  Telefonieren auf und ab geht, ein Pärchen vor dem Schaufenster, Wartende an der Haltestelle, die einsteigen.
- **Verkehr** (`lanes.ts`, `traffic.ts`): Spuren aus `data.roads` mit Rechtsverkehr und Einbahnstraßen, Bögen über die
  Kreuzungen, Ampeln an einigen Kreuzungen (zwei Gruppen, nicht im Kreisel). Autos, Taxis, Lieferwagen, Radfahrer und
  E-Roller halten Abstand entlang der Spur, warten an einer Haltelinie, die nicht in fremde Spuren ragt, und fahren nur in
  eine Kreuzung, wenn kein kreuzender oder einmündender Weg belegt ist (`junctionConflicts`); in den Kreisel fädelt nur ein,
  wer ihn halb leer findet. Drei Schichten gegen Ineinanderfahren: Abstand in der Spurkette (auch auf Geschwister-Bögen), Reservierung der
  Kreuzungsbögen samt Platz dahinter und eine Körperprüfung, die nie umgangen wird. Wer lange ohne echten Grund steht, wird
  nach 14 s und mehr als 45 m Abstand zum Spieler oder nach 45 s herausgenommen (`removedStuck`); steht ein Mensch auf der
  Fahrbahn, weicht ein Auto nach 4 s aus, wenn der Gegenverkehr frei ist, sonst wartet es. **Kurven** (`curves.ts`): Ecken werden
  gerundet, Bögen sind quintische Kurven (Richtung und Krümmung stetig, `LanePath`); das Tempo folgt der Krümmung
  (`LATERAL_ACCEL` 2,2 m/s²) und der Verkehr bremst vorher. `trafficView.ts` leitet daraus Vorder- und Hinterachse ab. Messen:
  `life/flowHarness.ts` und `flow.test.ts` (5 Minuten ohne Fenster: Stillstand, Überlappungen, Busstrecken, Querbeschleunigung;
  `FLOW_LOG=1` zeigt die Zahlen). Die Reifen stehen auf dem Boden, weil die Unterseite aus der Geometrie gemessen wird
  (`restOffset` in `world/vehicles.ts`), geparkte Autos rücken von der Bordsteinkante. Nachts Scheinwerfer mit Lichtkegel auf der Straße und Rücklichter, die beim Bremsen heller werden.
  **Spurlage** (`world/roadSpace.ts`, Regel für Parker und Spuren zugleich): Die befahrbare Breite ist die Fahrbahn (Bordstein zu
  Bordstein, `road.width`) minus die Parkstreifen (`PARK_DEPTH` 2,22 m, Parkplätze gibt es nur, wo daneben noch Platz bleibt: zwei
  Richtungen brauchen `LANE_STRIP_MIN` 2,6 m je Spur, eine Einbahnspur `ONEWAY_STRIP_MIN` 3,1 m; kürzer als 24 m gar nicht; Straßen
  mit Buslinie (`BUS_ROAD_NAMES` in `world/data/transitStops.ts`) höchstens eine Seite und 24 m um jede Haltestelle keine, vor
  Einmündungen halten Parker eine halbe Wagenlänge zusätzlich frei). Darin liegt jede Spur mittig: eine Einbahnspur in der Mitte der
  freien Breite, bei zwei Richtungen je eine in der Mitte ihrer Hälfte; passen zwei Richtungen nicht nebeneinander, bleibt eine Spur
  (`squeezed`). Räder und Roller rücken in ihrer Spur an den rechten Rand (`bikeSide`, mehr Abstand zu parkenden Autos wegen der
  Türen), Autos bleiben mittig; Transporter meiden Gassen unter `NARROW_SPARE` Luft (`Lane.strip`). Ein Bus rückt vor und nach der
  Haltestelle an den Bordstein (`BUS_PULL_IN`/`BUS_PULL_OUT`). Die Kreuzungsbögen holen aus, bis die Wagenecken auf der Fahrbahn
  bleiben (`life/clearance.ts`: `bendWithRoom` probiert Tangentenlängen, `relaxBend` schiebt Punkte von der Ecke weg; wenige enge
  Abbieger am Kartenrand und am Alteburger Platz streifen den Rand um bis zu 0,4 m). Prüfen: `life/laneAudit.ts` und
  `laneAudit.test.ts` messen gegen die echten Bordsteine (`blocks`), die geparkten Autos und die Gleise und fahren fünf Minuten
  Verkehr mit Bussen gegen die Parker (`LANE_LOG=1` gibt die Zahlen aus); `roadSpace.test.ts` die Regel. Sehen: Labor `&spuren=1`
  (`lab/laneDebug.ts`) zeichnet die freie Fahrbahn grün, den Parkstreifen rot, die Umrisse der Parker orange, die Spurmitte weiß
  (dunkel am Anfang, hell am Ende), die Bögen cyan und die Gleise blau auf den Boden. Der Fluss am Kreisel hängt an kurzen
  Ringspuren: `LEAVE_CLEAR` 2 m, siehe `life/flow.test.ts`.
- **Verkehr und Bahn (Runde 11)**: Verkehr, Busse und Bahn sind eine Simulation (`life/trafficWorld.ts`, `createTrafficWorld`; das Leben
  und die Probe benutzen genau sie). Die Bahnbewegung steht ohne Bild in `life/tramSim.ts` (`tramView.ts` zeichnet nur noch,
  `options.sim`). **Bahn als Signal, nicht als Verhandlung:** `TramSim.forecast(Gleis, t0, t1)` rechnet aus dem Fahrprofil, wann der
  nächste Zug den Lichtraum erreicht und wann er ihn verlässt (`TramForecast`, gehaltene Züge frühestens in 4 s). `traffic.ts`
  (Schritt 4b) fasst die Gleisbereiche einer Fahrstrecke zusammen (`life/railZones.ts`), rechnet die Zeit, die das Fahrzeug zum
  Räumen braucht, und hält davor, wenn der Zug früher kommt (`railClosed`); wer schon drin ist, fährt hinaus. **Nie im Gleis
  warten:** Ein Fahrzeug fährt nur ein, wenn hinter der Zone Platz für seine ganze Länge ist (`STORAGE`, Ansprüche anderer
  Fahrzeuge und Einfädler zählen mit; an Ausfahrten ohne Weiterführung entfällt es), sonst steht es davor (`rail storage`).
  **Kreisel:** Der Ring hat Vorfahrt (Einfahrer warten nur auf Ringfahrzeuge, die in etwa 3 s kommen, `upstream`), eine Einfahrt
  nimmt nur, wenn der Ring höchstens zu `RING_FILL` (35 %) gefüllt ist, Bögen in dieselbe Spur (89/92 u. a.) fädeln im
  Reißverschluss (`mergers`, `MERGE_GAP`), Ausfahrten haben im Ring mehr Gewicht (`RING_LEAVE`). Wer lange blockiert war, darf
  `FREED_FOR` Sekunden die Sperren übergehen (`freed`, gegen Wackeln). **Busse** sind jetzt alle Solo (12 m; Gelenkbusse der
  Linien 132/133 stauten den Ring). Sichtbare Fahrzeuge im Mittel 26 bis 27 statt 28. Umgekehrt bremst der Zug für alles im
  Gleis (`TramSim.update`; `BODY_SWING`, Notbremsung `PACE_EMERGENCY`). Eine sichtbare Bahn-Ampel gibt es noch nicht, nur die
  Regel. **Feste Körper** (`solids`: Spielerauto, Räder und Roller, Quelle `life/index.ts` `trafficSolids`): ab Bremsweg davor
  langsam (`PASS_SPEED`), vorbei mit `PASS_CLEAR` (1,0 m) Seitenabstand, wenn der Platz in der eigenen Spur reicht oder die
  Gegenspur frei ist, auch Busse; sonst warten. **Strenge Probe** (`flowHarness.ts`, `strict.test.ts`, Messschleife
  `flowTable.test.ts` mit `FLOW_TABLE=1`, Umgebung `FLOW_KEYS`, `FLOW_DUMMIES` …): alle Körper in der Lage, die das Bild
  zeichnet, jeder Schritt, ab 5 cm, nach Paar-Art. Werte (Fluss, 10 min): Stillstand 10 bis 14 %, längster Stillstand 20 bis
  56 s, Bahn nie gehalten, entfernt 0 bis 4, 0 Überlappungen von Autos, Bussen und Bahn. **Offen:** (1) Mit Attrappen (Spielerauto,
  stehende Räder, alle 40 s irgendwo hingesetzt) bleiben flache Berührungen und Staus, besonders wenn die Attrappe in Ring oder
  Gleis landet; das ist mehr eine Eigenschaft der Attrappe als des Verkehrs. (2) Ein 7 m langer Zulauf mit Ampel (Spur 69) lässt
  pro Umlauf nur ein Auto durch (Stillstand bis 100 s in einzelnen Schlüsseln). (3) Von der Welt auf die Fahrbahn oder in die Gleise
  gestellte Räder (`parkedbike/…`) sind Sache der Welt. Die Karosserie der Autos folgt dem Boden nicht (Nicken und Rollen
  auf 0,045 bis 0,06 rad begrenzt): das schräge Auto auf dem Bild des Spielers war die Überlappung in der Kurve, kein Kippen.
- **Stadtbahn und Bus**: siehe Abschnitt "Bahn und Bus".
- **Tauben** (`flock.ts`): Schwärme picken auf dem Platz, fliegen vor dem Spieler, Hunden und Radfahrern auf und landen
  an einem anderen Platz.

Figuren kommen nur über `createFigure` aus `people/` (Looks aus `personLook` mit eigenen Schlüsseln, Gruppen in
`cast.ts`), eigene Modelle (Fahrzeuge, Bahn, Hund, Tauben, Kinderwagen, Rad, Schirm, Gitarre) sind weiche Low-Poly-Formen
aus dem Code (`models.ts`, Farbe je Ecke, gleiche Teile instanziert). Sparen: Figuren über 40 m rechnen nur jedes dritte
Bild, über 90 m sind sie aus; Passanten leben im Umkreis von 95 m, Fahrzeuge von 170 m, neue kommen außer Sicht am Rand.

## Kollision und Schlagen

**Feste Hindernisse** (Hauswände, Laternen, Bäume, Straßenmöbel, parkende Autos, Bahnsteigkante) stehen als Strecken im
`SegmentGrid` der Welt (`kiez.collision`); `world/placement.ts` legt sie mit `postCollider` (Kreuz) und `boxCollider`
(gedrehtes Rechteck) an. **Bewegliches** (fahrende Autos, Räder, Roller, die Bahn, Passanten samt Pärchen, Kinderwagen
und Hund, Leute in Szenen) trägt `life/index.ts` jedes Schritt neu in ein `DynamicColliders` ein (`engine/colliders.ts`).

Die Schnittstelle, auch für alles, was später dazukommt (etwa ein Auto, das der Spieler selbst fährt):

```ts
const dynamic = new DynamicColliders();             // einmal anlegen
createPlayer(camera, dom, { collision, dynamic, groundAt, half });   // der Spieler schiebt sich daran heraus
createLife(scene, kiez, { colliders: dynamic });    // das Leben füllt es
dynamic.clear();                                    // jedes Bild: Bewegliches neu eintragen
dynamic.addCircle(x, y, r, { id, vx, vy });
dynamic.addBox(x, y, heading, halfLength, halfWidth, { id, vx, vy });   // heading wie bei boxCollider
pushOut(x, y, radius, dynamic, skipId?)             // Ort, an dem ein Kreis frei steht (Autos als Kreis: skipId = eigener Körper)
pushFromBox / pushFromCircle                        // die Einzelrechnungen (Kreis gegen gedrehtes Rechteck bzw. Kreis)
```

Der Spieler ist ein Kreis (`PLAYER_RADIUS` 0,38 m) und wird aus jedem Körper entlang der kürzesten Strecke geschoben:
Er gleitet an Flächen entlang, an Ecken rutscht er herum, ein fahrendes Auto schiebt ihn weg (auch im Stand). Erst das
Bewegliche, dann die festen Strecken, damit niemand durch eine Wand gedrückt wird. Positionen in Daten-Koordinaten
(x Osten, y Norden), `heading` = Richtung der Längsachse (0 = Osten, gegen den Uhrzeigersinn). Fahrzeuge bremsen schon
für Spieler auf der Fahrbahn (`life/traffic.ts`, `movers`), die Bahn hält vor ihm, Passanten weichen aus (`life/crowd.ts`).

**Springen und Höhe (Rückmeldung des Spielers: „Man kann nicht springen“):** Die Leertaste springt zu Fuß (im Auto bleibt sie
Handbremse: `engine/player.ts` nimmt den Druck nur an, solange `driving` aus ist, und `setDriving` räumt Tasten und Puffer
ab). Die Rechnung steht in `engine/body.ts` (reine Mathematik, getestet in `body.test.ts`): feste Teilschritte von
höchstens 1/120 s (`advance`, unabhängig von der Bildrate). Werte: Sprunghöhe `JUMP_HEIGHT` 0,95 m, Schwerkraft 22 m/s²
(Anfangsgeschwindigkeit 6,5 m/s), beim Fallen ×1,3 (knackig, Flugzeit gut 0,5 s), kurzer Druck gibt einen niedrigen
Sprung (`CUT_FACTOR`, etwa ein Drittel der Höhe), Coyote-Zeit 0,1 s, Sprungpuffer 0,12 s (zu früh gedrückt springt beim
Aufsetzen sofort), Luftsteuerung `AIR_CONTROL` (das Absprungtempo bleibt, Lenken nur begrenzt), die Hände schwingen mit
(`HandsMotion.vertical`). Sprinten (Umschalt) gab es schon und bleibt, Ducken gibt es nicht.
**Landung (Rückmeldung „sieht ruckelig und zu hart aus“):** Ursache war die Kamera, nicht die Physik: `player.ts` setzte beim
Aufsetzen `landDip` und `kick` in einem Bild um (14 cm und 0,06 rad Stufe, danach `exp(-9 t)`, bei 144 Hz anders als bei 60).
Jetzt rechnet `engine/eye.ts` (reine Rechnung, `eye.test.ts`) das Auge: Die Landung ist ein Stoß in eine kritisch gedämpfte
Feder (`LAND_W` 20, Zielhöhe `LAND_HOLD` 0,09 s tiefer, `LAND_GAIN` rechnet die Spitze auf die gewollte Tiefe), Tiefpunkt nach
gut 0,1 s, zurück in 0,23 s ohne Nachschwingen; Tiefe aus der Fallgeschwindigkeit (`landingDepth`: 3 bis 10 cm, unter
`SOFT_LANDING` nichts), Nicken `NOD_PER_DIP` über dieselbe Feder, Absprung `TAKEOFF_DIP`. Stufen am Boden (Bordstein) hält das
Auge und gleitet hinterher (`lag`, Feder `LAG_W_GROUND`), das Kopfwippen blendet nach der Landung weich ein (`bobAmp`). Das
Tempo bleibt bei der Landung erhalten, nur ein hoher Fall bremst (`landingKeep`, ab `BRAKING_LANDING`) und über 2,5 m tut er
weh (`fallDamage`, `FALL_DAMAGE_SPEED` 12 m/s, im Labor `takeFall`). `player.takeLanding()` und `player.eye` geben Aufprall und
Einfedern weiter; die Hände hängen dem Einfedern hinterher (`HandsMotion.dip`/`nod`). Messung im Browser (60 Hz, Sprung aus
dem Stand): Stufe beim Aufsetzen vorher 10 cm in einem Bild, nachher höchstens 1,6 cm; Tiefpunkt 7,7 cm; bei 144 Hz 0,7 cm.
**Höhenkollision:** Der Spieler hat eine Höhe über Grund (`foot`, Szenen-Höhe der Füße; der Boden kommt aus `groundAt`).
Jede Strecke im `SegmentGrid` kann eine Oberkante `top` haben (`Segment.top`, absolut in der Szene; `kind` nennt die Art),
Körper in `DynamicColliders` ebenso (`BodyOptions.top`, `pushOut(…, feet)`); ohne Angabe sind sie unendlich hoch wie bisher
(Hauswände, Bäume, Laternen, Tonnen, Kästen, Autos). Eine Strecke hält die Füße nur auf, solange sie mehr als eine
Toleranz unter `top` sind (am Boden `STEP_UP` 0,3 m, in der Luft `STEP_TOLERANCE` 0,08 m): Stufen bis 0,3 m geht man
hinauf (Bordstein, Schwelle; die Augenhöhe folgt weich), höhere Dinge nur springend. Niedrige Körper mit Standfläche
(`solids`, `PropsResult.solids`, `kiez.solids`) tragen: man landet und läuft darauf, geht über die Kante hinaus und fällt,
bis `STEP_DOWN` 0,35 m bleibt man am Boden. Die Höhen stehen als Daten in `COLLIDER_TOP` (`world/placement.ts`, über die
`kind`-Angabe von `postCollider`/`boxCollider`/`pushCollider`): Kisten vor dem Büdchen 0,5, Kübel 0,6, Bank 0,45 (die
Sitzfläche), Bistrotisch 0,75, Fahrradbügel 0,8, Poller 0,9, Hydrant 0,75; Tonnen, Kästen, Zäune und Autos sind zu hoch zum
Springen. Hauswände haben nie eine Oberkante: Niemand kommt springend in ein Haus oder aus der Welt (Test mit Dauerspringen
gegen Wand und Rand).
**Schlagen:** Mit F hat man die Fäuste, ein Klick schlägt zu (im Labor: Maus gefangen, `kiezLab.punch()` zum Probieren,
`kiezLab.simulate(dt)` rechnet Schritte ohne Zeichnen). Der Treffer zählt, wenn die Faust vorn ist (`MELEE.impactAt`):
`ego/melee.ts` (`pickTarget`) wählt, wen man vor sich hat (1,15 m bis zur Körperkante, Kegel von 50° plus Körperbreite;
bei mehreren der näher an der Blickrichtung), `life/fights.ts` setzt die Wirkung auf die Figur, `people/reactions.ts`
rechnet den Ablauf (rein, getestet): Rückstoß, Zusammenzucken (Geste `hit`), Taumeln, Deckung (Geste `guard`), nach zwei
oder drei Treffern Sturz um die Hüfte, einige Sekunden liegen, aufstehen, weglaufen. **Wer flieht und wer sich stellt,
steht fest im Schlüssel der Figur** (`temperOf`: Feiglinge rennen nach dem ersten Treffer weg, die anderen werden wütend
und heben die Arme). Das Gesicht zeigt Angst oder Wut (`Figure.setMood`), die Figur dreht sich zum Spieler. Umstehende
im Umkreis von 9 m schauen hin und bleiben stehen oder rennen weg (`alarm`); Leute in Szenen rennen nie, sie stehen
fest. Während einer Reaktion gehört die Figur dem Ablauf: Gesten und Blicke der Straße werden ignoriert
(`take` in `life/fights.ts`). Wer weggerannt ist, verschwindet am Ende seines Wegs (`startFlee` in `life/crowd.ts`).
**Kampf, Fallen, K.O. und Tod (Runde 8):**

- **Steuerung (Labor):** F = Fäuste; Klick = Schlag, die Fäuste wechseln sich ab; Taste halten = ausholen, loslassen =
  schwerer Schlag; rechte Maustaste = Deckung (`Hands.block`, `life.setBlocking`). Beim Treffer: Hit-Stop von 45 bis 70 ms
  (Welt steht, Hände und Blick laufen weiter), Kamera-Ruck zur Schlagseite, Aufmerksamkeit steigt (Schlag 0,07, schwer 0,1,
  Sturz 0,18, K.O. 0,35, Tod 0,6).
- **Treffer mit Kraft und Richtung** (`people/reactions.ts`, `hitPose`): Kopf oder Körper, Seite nach Schlagarm; der Kopf
  schnappt weg, der Oberkörper dreht, bei Körpertreffern klappt er nach vorn. Taumeln geht mit echten Schritten rückwärts
  (der Gang läuft mit negativem Tempo, `Motion.update`), nicht als Gleiten.
- **Fallen** (`people/fall.ts`, `people/clips.ts`, rein, getestet): seit Runde 9 aus von Hand gesetzten Schlüsselhaltungen
  statt aus dem Verlet-Skelett (`ragdoll.ts` liefert nur noch Vorwärtskinematik `fk`, `poseOf`, `groundGap`; `createRagdoll`
  ist nicht mehr in Gebrauch). Fallarten `back`, `side`, `knees`, `forward`, `limp` mit vier Haltungen (Einknicken, Kippen,
  Aufschlag, Ausliegen mit weicher Landung `settle`); Dauer 1,0 s (leicht) bis 0,85 s (hart), danach liegt alles still
  (Test: eine Sekunde nach dem Treffer alle Punkte unter 0,05 m/s, Hüfte springt nie mehr als 0,15 m je Schritt, flach auch
  am Bordstein). Die Hüfte folgt aus dem Bodenkontakt. Liegt die Figur, wandert die Wurzel mit höchstens 0,7 m/s zur Hüfte
  (`reroot` in `life/fights.ts`), die Hüfte bleibt dabei, wo sie ist (vorher sprang die Wurzel um bis zu 0,5 m).
  `Motion.setOverride(pose, weight, upperWeight)` legt Haltungen auf das Skelett (`FightControl`); nur weiche Figuren haben
  es, Block- und Paketfiguren kippen als Ganzes.
- **Aufstehen** (`people/rise.ts`): Aufstützen, Knien, Hocke, Stehen als Schlüsselwinkel; die Hüfte folgt aus dem
  Bodenkontakt der Vorwärtskinematik (nichts steckt im Boden, nichts schwebt), danach geht die Figur benommen in den Gang
  über (`dazed`).
- **Gesundheit, K.O. und Tod:** jede Figur hat Gesundheit aus Wesen und Körperbau (`TOUGHNESS`, fester Schlüssel).
  Wenige Treffer (`KNOCKDOWN_FORCE`) werfen um, genug Schaden macht bewusstlos (`ko`, Augen zu über `Figure.fight`, Arme
  hängen); weitere schwere Treffer auf eine Liegende oder ein schnelles Auto (`KILL_FORCE`) töten (`dead`: regungslos, Augen
  zu, schlaffe Haltung; kein Blut, keine Wunden, keine Waffen). Leichen verschwinden unauffällig, wenn niemand hinsieht
  (über 14 m entfernt und hinter dem Spieler, nach 50 s, oder über 70 m weg). Das Gesicht bleibt nach der Reaktion bei
  Schmerz, Wut oder Angst (nicht mehr sofort „ruhig“).
- **Gegner** (`people/fighter.ts`, rein, `people/duel.test.ts`): Kampfstand, Annähern, Abstand halten (kreisen, rein und raus),
  Kombinationen Jab, Jab-Cross, Jab-Cross-Haken mit sichtbarem Ausholen von 0,3 bis 0,44 s (`PUNCH_TIMING`, Haltungen
  `PUNCH_CLIPS` in `people/clips.ts`), Treffer nur, wenn der Spieler in Reichweite ist und nicht deckt (`PUNCH_REACH`,
  `attackLands`; Deckung lässt 15 % durch), Blocken (`answerPunch`: `block`, `slip`, `hit`; beim Ausholen und Schlagen
  immer `hit`, das ist das Zeitfenster für Gegenschläge). Die Verteilung ist Daten: `FIGHT_SHARES` (30 % fliehen, 25 %
  decken und schubsen, 45 % kämpfen), Stile `STYLES` (Raufbold, Schubser). Höchstens zwei Angreifer, Freunde helfen manchmal.
  Treffer auf den Spieler: Ruck der Kamera zur Schlagseite, Rollen, Hit-Stop, roter Rand. Messwerte der Simulation: ein
  stehender Spieler verliert gegen einen normalen Gegner in etwa 10 s (6 bis 13 s), wer blockt und ausweicht gewinnt meist.
- **Standhaftigkeit** (`poise` in `people/reactions.ts`): Leichte Treffer lassen taumeln (Schritte rückwärts), nur genug
  Schaden oder ein schwerer Treffer wirft um; sie erholt sich nach 0,8 s. Ein Treffer beim Ausholen zuckt nur (Panzer).
  Wer flieht, verschwindet erst über 20 m vom Spieler (`FLEE_VANISH_DISTANCE` in `life/crowd.ts`, vorher sofort am Ende
  eines kurzen Wegs, das war das „Spawnen“ nach dem Schlagen).
- **Zweite Überarbeitung des Kampfs (Runde 10):** Auslöser: Gegner schlugen mit „falschen Händen“, ohne Fäuste, ohne
  Deckung, ohne Flucht, ohne Block, und fielen steif. Ursachen und Neubau:
  - **Fäuste:** Die weichen Figuren hatten nur offene Hände. Jede Hand hat jetzt ein Morph-Ziel „Faust“ (`Ring.fist` in
    `soft/mesh.ts`, gebaut in `soft/body.ts` `buildHand`, Einfluss über `FightControl.setFist`, weich geblendet in
    `soft/figure.ts`).
  - **Haltung und Schläge als Ziele statt Winkelclips** (`people/boxing.ts` + `people/boxingMoves.ts`, rein, getestet in
    `boxing.test.ts`): `solveBox` rechnet aus Zielen (Fuß, Becken, Wirbelsäule, Blick, Hand mit Ellbogenrichtung und
    Drehung) mit Zweigelenk-IK die Haltung; die Füße bleiben fest, die Hüfte sitzt so tief wie nötig. Der Kampfstand ist ein
    echter Boxstand (Fäuste am Kinn, Ellbogen innen, Kinn gesenkt, vorderer Fuß vor), der Jab kommt mit der vorderen Hand, der
    Cross mit der hinteren und mit Hüfte, Schulter und Hinterfuß, der Haken im Bogen, der Schubser mit beiden offenen Händen.
    Die Faust landet im Treffer auf dem Kopf des Spielers (Ziel = Kameraposition minus 0,15 m; Test: unter 10 cm).
    Linkshänder (12 %, fest aus dem Schlüssel) sind die gespiegelte Haltung (`mirrorPose`).
  - **Deckung und Block:** Nach einem Treffer heben Figuren die Arme an Kopf und Körper (`cover` bei Ängstlichen und
    Gelassenen, Deckung bei Mutigen) statt sie auszubreiten; ein Block hält `BLOCK_HOLD` = 0,75 s und wird nicht verlängert
    (`interrupt`), sonst blockte, wer immer nachschlägt, ewig. Die Reichweiten sind kürzer, passend zur Armlänge
    (`PUNCH_REACH` etwa 1,0 m, `FIGHT_RANGE` 0,72 bis 1,0 m).
  - **Flucht:** `FLEE_TEMPO` 3,7 (gemessen etwa 3,9 m/s, vorher 2,3 mal Gehtempo = 2,4 m/s); verschwinden erst ab 20 m.
  - **Fallen:** `createFall` läuft nach der Schwerkraft (Weg wächst mit t^1,55, größtes Tempo beim Aufschlag), danach federt
    der Körper einmal zurück (`BOUNCE_*`) und liegt erst dann still (`settled`).
  - Messung der Verteilung ohne Bild: `stats.mjs` im Arbeitsordner der Runde; im Spiel gelten weiter `FIGHT_SHARES`.
- **Prüfen:** `life.inspectFights()` (`Fights.inspect`) liefert Weltpunkte und Phase je kämpfender Figur; Probe in
  `kiezLab.life.inspectFights()`, Bildfolgen mit `kiezLab.simulate(dt)` und `stage.renderOnce`.
- **Animationen aus dem Netz:** gesucht (Quaternius, Kenney, OpenGameArt, KayKit, three.js-Beispiele): im eingeschränkten
  Netz nicht erreichbar (403), nichts verwendet und nichts ohne Lizenz übernommen. Alle Haltungen sind von Hand als Daten
  gesetzt; kein Eintrag in `public/game3d/models/LIZENZ.md` nötig.
- **Spieler:** `life.takePlayerHits()` liefert Treffer (Schaden, Richtung); `ego/vitals.ts` (rein, getestet) ist der
  kleine Spielerzustand: Gesundheit mit Erholung nach 6 s Pause, **Joints** (Start 2), **Geld** (sauber, schwarz) und der
  Ablauf beim Hinfallen. Anzeige der Leiste nur unter voller Gesundheit (`lab/fightUi.ts`), roter Rand bei Treffern.
- **Sterben** (Wunsch des Spielers: „nicht einfach wieder aufstehen“): Bei Gesundheit 0 (Treffer, hoher Fall, alles läuft
  über `hurt`) liegt der Spieler (`Phase 'down'`): Kamera sackt in 0,9 s zu Boden und kippt zur Seite (`downness`), das Bild
  wird grau, dunkel und leicht unscharf (CSS-Filter auf einer eigenen Fläche in `fightUi.ts`, nicht der Bühnenstapel),
  kein Ton, keine Bewegung (`player.setDown`), im Auto zuerst `driving.exit()`, Angreifer lassen ab und gehen weiter
  (`life.setPlayerDown` → `fights`: sie sehen den Spieler als fern, es kommen keine Schläge mehr). Nach 1,4 s erscheint
  das ruhige Glas-Feld mit zwei Möglichkeiten und einem dünnen Balken für die Frist (`VITALS.downTimeout` 20 s):
  **J oder 1: Joint rauchen** (`reviveWithJoint`, nur mit Vorrat): Hände heben ihn, die linke zündet mit dem Feuerzeug an,
  ein Zug (Glut leuchtet), Rauch kommt als weiche Sprites aus dem Mund (Ablauf als Daten in `ego/joint.ts`, `jointFrame`,
  Haltung `'joint'` in `poses.ts`, `Hands.setJointProgress`); danach rappelt er sich in 2,2 s auf (über die Knie), hat
  `jointHealth` 35 % der Gesundheit und ist 6 s benommen (leichtes Schwanken, Tempo ×0,72 über `speedScale`); ein Joint
  weniger. **Enter oder 2: Aufgeben** (auch automatisch nach der Frist): Schwarzblende (1,2 s), schwarz mit der Zeile
  „Du wachst … auf · 6 Stunden später“ (3,2 s), in dieser Zeit `respawn`: Ort = Ansicht „Büdchen“ (`RESPAWN_VIEW`),
  volle Gesundheit, **Schwarzgeld −30 % (mindestens 100 €, nie mehr als da ist)**, sauberes Geld bleibt, Uhr der Anzeige
  +6 h (`clockPlus`); dann Blende auf, die Anzeige zeigt den neuen Betrag und kurz „−375 €“ (`hud.showLoss`). Ohne Joint
  ist die erste Zeile gedimmt. Werte alle in `VITALS`. Labor: `kiezLab.vitals` (`state`, `kill()`, `joint()`, `giveUp()`),
  `&tot=1` (gleich am Boden), `&joints=n` (Vorrat). Ein hoher Fall (über 2,5 m, `fallDamage`) kostet Gesundheit.
- **Umstehende** (`alarm`): rennen weg, bleiben und schauen, filmen mit dem Handy (Geste `film`) oder knien sich hin.
- **Schnittstelle für andere:** `life.strike({ x, y, dirX, dirY, force, source: 'fist' | 'vehicle' })` (Kraft: Schlag
  `FORCE.jab` 0,3, schwer `FORCE.heavy` 0,62, Auto `VEHICLE_FORCE(speed)`); `life.punch(player, { hand, heavy })` bleibt wie
  bisher aufrufbar; `life.people()`, `life.lying`, `life.attackers`. Labor: `kiezLab.fight` (`people()`, `face(i, abstand,
  von)`) für Bildfolgen.

Noch kein Schaden im Spiel selbst (Polizei, Ruf): Das Labor zeigt nur das Gefühl. Geld und Joints sind im Labor erfunden.
- **Hinfallen, Liegen, Aufstehen, Weglaufen (Runde 11):** Auslöser: „Die fallen nicht natürlich zu Boden … rennen nicht
  weg.“ Der Sturz (`people/fall.ts`) läuft jetzt in Phasen aus Schlüsselhaltungen je Sturzart (`people/fallClips.ts`:
  `back`, `side`, `forward`, `knees`, `limp`, je 7 bis 9 Schlüssel mit Lockerung `ease` 'in' = schwerkraftartig, 'settle'
  und flach aufgesetztem Fuß `plant`). Kopf, Arme, Ellbogen, Knie und Füße hängen an gedämpften Drehfedern
  (`people/spring.ts`, `SPRINGS` in `fall.ts`) und hinken dem Rumpf hinterher; der Aufprall (`def.kicks` zur Zeit
  `contact`) stößt sie an. Der Standfuß bleibt bis zum Abheben (`lift`) fest (Hüfte folgt dem Knöchelanker, höchstens 5 cm
  Rutschen), danach läuft die Haltung ihren Weg plus Rutschen aus dem Schwung (`plan.velocity`, `SLIDE_TAU`). Schwingt ein
  Glied die Hüfte höher als `MAX_LIFT` (3 cm), nimmt der Nachlauf stetig ab (`LAG_STEP_DOWN`), nie in Stufen. Kleine
  Unterschiede je Person kommen aus `keyedRandom('fall:<Schlüssel>:<Art>')` (`variantFrom`, `FallPlan.seed`). Liegt die
  Figur, ist sie gestreckt und flach (Rücken, Seite, Bauch), Hüfte, Schultern und Kopf höchstens 0,3 m über dem Boden
  (`kiez.groundAt`, also auch am Bordstein). `nudge` zuckt Kopf, Arme und Rumpf der Liegenden; `settled` ist erst nach
  dem Abklingen wahr.
  Aufstehen (`people/rise.ts`, `RISE_SECONDS` 2,9 s): aus der Rückenlage Rollen zur Seite (`ROLL`), Ellbogenstütze (`PROP`),
  ein Knie hoch, Hocke, Stehen mit kurzem Benommensein (`DAZED`, Hand am Kopf); aus der Bauchlage über den Vierfüßlerstand.
  Weglaufen (`people/reactions.ts`): Feiglinge zucken 0,3 s (`TIMING.flinch`) und laufen los (`staggerTime`), schauen
  einmal nach 2 bis 4 s über die Schulter (`glanceAt`, `ReactionFrame.glance`; `life/fights.ts` dreht dazu den Blick auf
  den Verfolger); leichte Treffer lassen einen Läufer nur stolpern (`RUNNER_POISE`, kein Niederschlagen unter
  `KNOCKDOWN_FORCE`). Kämpfer unter dem Schwellwert `yields` (`people/fighter.ts`) geben auf, heben die deckende Hand
  (`yielded`, `YIELD_HAND`) und laufen weg. Umstehende bei einer Schlägerei: einzelne filmen, manche weichen einen Schritt
  zurück (`'back'`), andere laufen. Messen: `scripts` liegen nicht im Repo, die Wurfreihe (36 bis 72 Passanten, Jab, Jab,
  schwerer Schlag) steht in `FIGHT_SHARES` (30 % Flucht, 25 % decken, 45 % kämpfen). Tests: `people/fall.test.ts`
  (flache Lage, Körperlänge, Richtung, Standfuß, Sprünge, Aufstehen), `people/reactions.test.ts`.

Noch kein Schaden im Spiel selbst (Polizei, Ruf): Das Labor zeigt nur das Gefühl.

## Fahren

Wunsch des Spielers: „Autos klauen: einsteigen und wegfahren“, in **dritter Person**, mit gutem Fahrgefühl, dazu Fahrräder
und E-Roller. Wer neben einem Fahrzeug steht (Abstand unter 2,2 m, Blick bevorzugt), sieht „E Einsteigen“ bzw. „E Aufsteigen“
(Rad, Roller). Ein geparktes steht (`ParkedCars` in `world/cars.ts`), eines im Verkehr nur, wenn es steht oder langsamer als
3 m/s fährt. E noch einmal steigt aus bzw. ab (Auto unter 2,5 m/s, Zweirad unter 4 m/s), das Fahrzeug bleibt dort stehen.
Läden haben Vorrang: Zeigt der Laden einen Hinweis („Hallo sagen“), gilt E dort. Das Cockpit (flaches Bild mit Lenkrad) ist
ganz weg; die Haubenkamera (V) sitzt ohne Innenraum vorn am Wagen.

**Dateien (`src/game3d/drive/`)**

| Datei | Inhalt |
| --- | --- |
| `model.ts` | Fahrphysik (reine Mathematik, getestet): Fahrradmodell mit Längs-, Quertempo und Gierrate, Gas und Bremse mit Pedalglättung, Rückwärts erst nach Stillstand (`REVERSE_DELAY`), Untersteuern, Tempo-abhängiger Lenkeinschlag, Handbremse (Heck verliert weich Griff und gewinnt ihn zurück), Ausrollen; alle Werte je Modell als Daten in `MODELS`; fester Schritt `DRIVE_STEP` (1/60 s), `carPose`/`bodyPose` fürs Bild |
| `suspension.ts` | gefederter Aufbau (Heben, Rollen, Nicken) aus vier Radhöhen plus Beschleunigung und Querkraft; Zweiräder lehnen sich in die Kurve |
| `collide.ts` | Stöße: gedrehtes Rechteck gegen Strecken, Rechtecke und (optional) Kreise; Antwort mit Federn, Schrammen, Anecken |
| `rig.ts` | Verfolgerkamera als reine Mathematik: gefedert hinter und über dem Wagen, schaut in die Kurve, zieht bei Tempo zurück (Sichtfeld wächst), freie Maus mit Rückkehr nach `LOOK_HOLD` (1,5 s), Wandabstand per Strahl mit weichem Verkürzen, Blick nach hinten erst nach `REVERSE_VIEW_AFTER` Rückwärtsfahrt; Modi `chase`, `far`, `hood` |
| `wheels.ts` | Raddrehen und Lenken: `ackermann` (aus `world/wheelRig.ts`), `wheelLayout`, `wheelAngles`; die Matrizen im Bild stehen in `world/wheelRig.ts` |
| `riderView.ts` | Fahrerfigur auf Rad und Roller (Figur aus `createFigure`, lehnt mit dem Zweirad) |
| `carView.ts` | das gefahrene Fahrzeug im Bild (Karosserie ohne Räder plus ein InstancedMesh für die Räder, bei Zweirädern auch die Gabel; Räder rollen mit `wheelSpin`, Vorderräder schlagen nach Ackermann ein, bei blockierender Handbremse stehen die Hinterräder; Lack, Bremslicht, Scheinwerferkegel bei Nacht, nicht bei Zweirädern) |
| `probe.ts`, `probe.test.ts` | Fahr-Bot (Pure Pursuit) und Messungen: 0 auf 50 km/h, Bremsweg, Wendekreis, Slalom, Kurve mit Vollgas, Handbremsrutsch; die Tests prüfen die Kennzahlen je Modell |
| `target.ts` | Zielsuche beim Einsteigen (`pickCar`), Namen, `isRideModel` |
| `index.ts` | `createDriving`: Ein- und Aussteigen mit weichem Kameraübergang (`TRANSITION_SECONDS` 0,5 s), Eingabe, Kamera, Fahrerfigur, Aufmerksamkeit |

Dazu `world/twoWheelers.ts` (Maße und Hilfen für Rad `bike` und E-Roller `escooter`). Geparkte Räder und aufrechte Roller aus
den Straßenmöbeln werden über `FurnitureLayer.intercept` zu Instanzen in `ParkedCars` (Kapazität 260 bzw. 120), damit man
sie nehmen und wieder abstellen kann; Möbelkacheln, die schon zusammengefasst sind, lassen sich nicht einzeln leeren.

**Tasten:** W Gas, S Bremse und Rückwärts, A D Lenken, Leertaste Handbremse, V Kamera (Verfolger, weit, Haube), E ein- und
aussteigen bzw. auf- und absteigen, Maus: umsehen (der Blick kehrt nach 1,5 s Ruhe weich zurück). Tempo in km/h unten.

**Fahrgefühl (Messwerte der Tests):** 0 auf 50 km/h in 3,3 bis 4,4 s (Van etwa 6 s), Bremsen aus 50 km/h auf 10 bis 12,5 m,
Wendekreis Kleinwagen 9,3 m bis SUV 12,3 m (Van 15,6 m), Ausrollen von 50 auf 36 km/h in etwa 3,3 s. Rad bis 25 km/h
(W = treten, weiches Anfahren), Roller bis 20 km/h, beide wendig (Wendekreis um 3 m), fallen nie um und stehen bei hartem
Aufprall (über 3 m/s).

**Wie es zusammenhängt**

- Der Fahrer eines Autos aus dem Verkehr steigt links aus und rennt auf dem Wegnetz davon (`life.takeTrafficCar`,
  `crowd.spawnRunner`); das Auto ist aus dem Verkehr genommen. Die Aufmerksamkeit steigt beim Klauen (30 % geparkt, 50 %
  Verkehr) und bei harten Stößen (+5 % ab 6 m/s).
- Das Spielerfahrzeug steht jedes Bild als Rechteck in den beweglichen Hindernissen (`PLAYER_CAR_ID`) und als drei Punkte
  unter den Fußgängern der Verkehrssimulation: Der Verkehr bremst davor und wartet.
- **Leute sind nie fest** (`solidCircles: false`). `carAmongPeople` in `life/index.ts` lässt Fußgänger in der Fahrlinie
  ausweichen; ab `RUN_OVER_SPEED` (1,1 m/s) trifft das Fahrzeug, `fights.runOver` wird nur an dieser einen Stelle gerufen,
  `PlayerCar.struck` bremst das Fahrzeug leicht (`PERSON_DRAG`). Kein Blut, keine Toten.
- **Ursache des Schirm-Fehlers:** Leute waren unter 2 m/s feste Kreise, das Auto blieb an ihnen hängen (auch an liegenden),
  und der Schirm war eine Instanz, die vor `fights.apply` gesetzt wurde und beim Hinfallen oder Wegschieben schwebend am
  alten Ort blieb. Beides behoben (nie fest; kein Schirm bei `rooted`). Der Fehler ließ sich im Labor nicht Bild für Bild
  genau nachstellen, die Ursachen stammen aus dem Lesen des Codes.
- Beim Klauen nimmt `ParkedCars.take` das Fahrzeug aus den Instanzen und die Strecken aus dem `SegmentGrid` (Zweiräder haben
  keine); `put` stellt es mit gleichem Modell und Lack wieder hin. Im Fahrzeug zeigt `Player` nichts mehr an
  (`setDriving`), Ego-Hände sind aus.
- Fester Schritt: Physik in 1/60-s-Schritten, Kollision nach jedem Schritt, das Bild interpoliert Lage und Kurs, die Kamera
  rechnet aus dem interpolierten Stand, daher kein Zittern auch bei schwankendem `dt` (Test in `rig.test.ts`).
- Zweiräder: Neigung mit umgekehrtem Vorzeichen wie bei `life/trafficView.ts`, Fahrer sitzt drauf, Kamera näher und tiefer,
  Gehsteige sind befahrbar.

**Stellschrauben:** `MODELS` in `model.ts` (Höchsttempo, Beschleunigung, Bremse, Lenkanschlag, Griff, Federung je Modell),
`DRAG`, `HANDBRAKE_YAW`, `HANDBRAKE_YAW_LIMIT`, `REVERSE_DELAY`; `BOUNCE`, `SCRAPE`, `SPIN` in `collide.ts`;
`EXIT_MAX_SPEED`, `EXIT_MAX_SPEED_RIDE`, `TRANSITION_SECONDS`, `HEAT_*` in `index.ts`; `ENTER_REACH` und `ENTER_MAX_SPEED`
in `target.ts`; `LOOK_HOLD`, `LOOK_RETURN`, `REVERSE_VIEW_AFTER` und `chaseTuning` in `rig.ts`; `RUN_OVER_SPEED` in
`life/index.ts`.

**Labor:** `&auto=1` setzt den Spieler in das nächste geparkte Auto, `&auto=rad` aufs Rad, `&auto=roller` auf den Roller.
Haken: `kiezLab.drive.enter()` (Auto in Reichweite, sonst das nächste im Umkreis von 60 m), `.enterModel(modell, radius)`,
`.exit()`, `.state` (Tempo, Gang, Lage, Kamera, stärkster Stoß), `.hold({ throttle, brake, steer, handbrake })` (Eingabe von
Hand, `null` gibt die Tasten frei), `.place(x, y, heading, speed)`, `.setCamera('chase' | 'far' | 'hood')`;
`kiezLab.simulate(dt)` rechnet das Fahren mit.

**Gemessen** (Chlodwigplatz, Chromium ohne Grafikkarte, Auflösung 1280 × 800): im Auto 320–350 Draw Calls und 1,4–1,8 Mio.
Dreiecke (gleich wie zu Fuß).

**Offen**

- Die Vorderräder sind im Blender-Modell nicht getrennt: Sie schlagen nicht ein und drehen sich nicht (nur das Lenkrad dreht).
  Dafür müsste `tools/build-vehicles.py` die Räder als eigene Teile ausgeben.
- Das gefahrene Fahrzeug ist in der Verfolgerkamera voll sichtbar; kein Innenraum (Haubenkamera ohne Cockpit).
- Bus und Bahn sind Hindernisse, schieben aber nichts; der Verkehr weicht dem Spielerauto nur durch Bremsen aus (kein
  Hupen, kein Ausscheren, keine Unfälle zwischen Verkehrsfahrzeugen).
- Kein Ton (Motor, Reifen, Aufprall), keine Folgen im Spiel (Polizei, Schaden am Auto, Tankfüllung).
- Autos sind vom Typ Klein, Kombi, Limousine, SUV, Van oder Taxi; Rad und Roller fährt der Spieler auch (siehe unten).
- Die Fahrphysik ist nur im Stand der Rechnung geprüft (Tests), nicht mit Lenkrad oder Controller.

### Fahrer auf Rad und E-Roller

Die Haltung kommt aus den **Kontaktpunkten des Fahrzeugs** (`people/ridePose.ts`, reine Mathematik, `ridePose.test.ts`):
Sattel, Griffe (drehen mit dem Lenker um die Lenkachse `vehicleSteer`), Tretlager mit Kurbel und Pedal bzw. Oberkante des
Brettes. `RIDE_SPECS` hält sie als Daten für `bike` und `escooter` (aus `tools/road_vehicles.py`; ein Test vergleicht
Lenkachse und Tretlager mit dem Modell). `solveRide(spec, dims, input)` rechnet daraus die Drehung jedes Knochens (`BodyPose`
der Figur, `dims` von `figure.fight.dims()`): Das Becken sitzt auf dem Sattel; der Oberkörper neigt sich (Becken und Wirbelsäule
teilen die Neigung) so weit, dass die Arme leicht gebeugt an den Griffen ankommen (Suche, `ARM_REACH`); Arme und Beine mit
Zwei-Knochen-IK, Knie vorn und etwas außen, Ellbogen außen unten; die Füße stehen mit dem Ballen auf Pedal oder Brett. Auf dem
Roller stehen die Füße hintereinander (vorn längs, hinten quer), das Becken ist gedreht, die Schultern drehen zum Lenker
zurück, die Hüfte hängt mit gebeugten Knien über dem Brett. Test: Hände und Knöchel höchstens 2 cm von den Zielen, über den
ganzen Kurbelumlauf, mit Lenkeinschlag, Gas und Bremse; keine überstreckten Knie und Ellbogen.

`people/rideAnimator.ts` bewegt die Haltung (`createRideAnimator(figure, kind)`, ein Aufruf `update(frame)` je Bild, setzt die
Haltung als Überschreibung `figure.fight.setPose`): Kurbelwinkel aus der Raddrehung (Übersetzung `GEAR_RATIO`; im Leerlauf
gleiten die Pedale in die Waagerechte, im Stand steht das linke vorn), auf dem Roller stößt sich der hintere Fuß bis
`KICK_SPEED` ab (Phase `KICK_RATE`, hebt ab, schiebt auf dem Boden, kommt zurück), im Stand geht der rechte Fuß auf den Boden und
das Rad neigt sich dazu (`STAND_TILT`, der Spieler neigt das Fahrzeug über `standLean`), Oberkörper nach vorn beim Beschleunigen
und zurück beim Bremsen, Lehnen in die Kurve (Fahrer 35 % mehr als das Fahrzeug), Kopf schaut in die Kurve, Wiegen im Takt der
Pedale, Federung über Stöße (`bob`), Aufsteigen und Absteigen in 0,5 s (`mount`, Versatz `offset` neben dem Fahrzeug mit
Hüpfer, die Figur geht von der Gehhaltung in die Fahrhaltung über). `placeRider` stellt die Figur wie das Fahrzeug (Kurs,
Nicken, Lehnen) mit einer Vierteldrehung. Der Spieler: `drive/riderView.ts`; die Fahrer im Verkehr: `life/trafficView.ts`
(gleicher Animator; Räder im Verkehr treten nicht, ihre Kurbeln sind fest im Modell, und sie setzen im Stand keinen Fuß ab).

**Kurbeln:** Beim Fahrrad sind Kurbeln und Pedale ein eigener Teil des Modells (`crankParts`, Ursprung = Tretlager `crank`,
Ruhelage waagerecht, rechts vorn); `vehicleGeometry` enthält sie in Ruhelage, `vehicleGeometryWithoutCranks` und
`vehicleBodyGeometry` lassen sie weg, `vehicleCrankGeometry` liefert sie zum Drehen (`CarView` zeichnet sie als eigene Instanz,
`CarPlacement.crank`). Wer Rad und Roller aus Körper, Rädern und Gabel zusammensetzt, muss die Kurbel selbst anhängen. Der
Sattel des Rades sitzt auf 0,85 m (vorher 0,93 m: Die Beine der Figur reichten nicht zu den Pedalen).

**Boden unter den Rädern** (`drive/contact.ts`): eine Funktion für alle Fahrzeuge des Spielers, `wheelBottom(ground, x, y,
heading, radius)`: die Unterkante eines Rades (Bogen des Radius) über dem Boden an einer Stufe wie dem Bordstein; das Rad
stützt sich schon vor der Kante darauf ab, die Achse steigt auf dem Bogen. `advanceCar` tastet damit vorn und hinten ab.
Zweiräder haben eine **starre** Aufhängung (`SuspensionSpec.rigid`): Höhe und Nicken folgen den beiden Radunterkanten ohne Feder,
nur das Lehnen federt. Vorher sank das Vorderrad des Rollers am Bordstein ins Pflaster (Feder hinkte, Punktabtastung). Test:
`drive/contact.test.ts` (beide Unterkanten ±1 cm über die Stufe).

**Boden unter den Rädern (15.12.2026):** `wheelBottom` (`drive/contact.ts`) tastet den Bogen des Rades ab und verfeinert Sprünge
(Kanten) per Halbieren, so sinkt auch an Bahnsteigkante und Bordstein nichts mehr ein (höchstens 1 cm, im Test geprüft). Auch die
Räder des Autos (`carView`) nutzen den Bogenkontakt. Der stehende Fuß des Fahrers folgt der Höhe unter ihm (`footGround` in
`RideInput`, geglättet in `rideAnimator`). Die Höhenwahrheit steht unter „Platz und Boden“.

## Bahn und Bus

Stadtbahn und Busse am Chlodwigplatz, mit Fahrplan, Halt und Zielanzeigen. **Ohne Logo, Schriftzug oder Wappen**: nur Farben
(Weiß, Rot, dunkles Fensterband), Formen, Liniennummern und Ziele. Was von der Kölner Linienführung stimmt und was nicht
nachgeprüft ist, steht in `docs/recherche/kvb-chlodwigplatz.md`.

- **Modelle** (`tools/build-transit.py`, Ausgabe `world/data/transit.json` und `tools/transit.blend`; das Skript nutzt die Helfer
  von `build-vehicles.py`, Aufruf mit Modellnamen und `--write` ersetzt nur diese Modelle, ohne `--write` Zwischenstand nach
  `/tmp`). **Vorbild** ist die Kölner Niederflur-Stadtbahn K4500 (dreiteilig, 28,5 m, 2,65 m breit) und der Kölner Linienbus;
  Belege und Unbelegtes: `docs/recherche/kvb-chlodwigplatz.md`, Abschnitt "Fahrzeuge: Form und Farben". **Kein Logo, kein
  Schriftzug, kein Wappen, keine Herstellernamen.** Es gibt **zwei Bahn-Typen** (Dezember 2026, nach Fotobeschreibungen des
  Spielers, Wagentypen frei nach Kölner Vorbild, nicht belegt): **Niederflur `nf`** (Linie 15: rundes rotes Gesicht, große
  Scheibe, Zielanzeige in der Scheibe, Scheinwerfer in dunklen, schrägen Taschen, rote Schürze, Spiegel an Armen, Boden 0,46 m)
  aus **`tram_nf_cab`** (Kopfteil 9,4 m mit Führerstand, Drehgestell, Stromabnehmer nur am Mittelteil), **`tram_nf_mid`** (8,6 m,
  Stromabnehmer, zwei Türen) und **`tram_nf_door`**; und **Hochflur `hf`** (Linie 16: roter Kopf mit schräger Kante zum weißen
  Kasten, große Einzelfenster mit schwarzem Rahmen, hellgraue Schürze, schwarzes Band unter der Scheibe, Boden 1,0 m mit
  Trittstufen, Gelenk mit dunklem Balg) aus **`tram_hf_cab`** (Kopf mit Stromabnehmer, 13,975 m), **`tram_hf_cabb`** (zweiter Teil
  ohne Stromabnehmer, gedreht gekuppelt) und **`tram_hf_door`**. Ein Zug sind je zwei gekuppelte Einheiten (`TRAM_TYPES` in
  `life/transit.ts`, Teile, Versätze, Bodenhöhe, Türmodell; `TRAIN_LENGTH` rund 57,5 m für beide), Abstand der Teile
  `TRAM_JOINT`, der Köpfe `TRAM_COUPLER`. Die Linie wählt den Typ (`TRAM_LINES[].kind`): 15 Niederflur, 16 Hochflur; als
  Zuordnung ist das erfunden (die Kölner Ring-Linien sind Niederflur, die Nord-Süd-Linien hochflurig). Rot `#D8232A`, Weiß
  `#F0EEE8`, Maske und Spiegel schwarz, Schürze/Dach grau; die rote Fläche ist per Ebenenschnitt gegen das Weiß abgesetzt
  (`paint_red_zone`). Das Innere ist Teil des nahen Modells (weiße Wände, Lichtbänder, rote Sitze mit Schale, Haltestangen,
  Führerstandswand mit Tür, Gelenkpfeiler mit Durchgang, gebackene sitzende Fahrgäste, rund 40 % der Plätze besetzt) und liefert
  seine Maße für das Mitfahren (`ride` in `transit.json`: Boden, Halbbreite, Gelenke, Sitze, Hindernisse). Dreiecke nah: nf
  Kopf 9,7 Tsd., nf Mitte 9,5 Tsd. (Zug rund 58 Tsd.), hf Kopf 14,7 Tsd., hf Teil 16,6 Tsd. (Zug rund 63 Tsd.); fern 1,2 bis
  2,4 Tsd. Das Fenster ist eine echte Öffnung, es gibt keine eigene Glasscheibe (siehe "Offen"). `transit.json` ist damit
  rund 2 MB groß. **Wichtig beim Neubauen:** Ein voller Lauf von `build-transit.py` verändert die Busmodelle (nicht
  reproduzierbar zum eingecheckten Stand); darum nur die Bahn-Modelle mit Namen und `--write` bauen:
  `python3 tools/build-transit.py tram_nf_cab tram_nf_mid tram_nf_door tram_hf_cab tram_hf_cabb tram_hf_door --write` auf
  dem eingecheckten JSON (die Datei wird beim Schreiben nur an diesen Modellen ersetzt, wenn sie vorher geladen wird; ein
  Lauf ohne Namen schreibt alles neu).
  Busse: **`bus_solo`** (12 m, drei
  Türen), **`bus_front`** (9 m, zwei Türen) und **`bus_rear`** (8,1 m, zwei Türen) mit 1 m Faltenbalg dazwischen (`BUS_SECTIONS`),
  **`bus_door`** (ein Türflügel). Alle Maße, die die Logik braucht, stehen als Daten in `life/transit.ts`; Zahl und Lage der
  Türen steht im Modell (`doors`, Mitten im Modell, `doorWidth`) und wird von den Ansichten gelesen.
  **Aufbau**: Die Hülle ist ein Querschnitts-Loft (Reihen mit Höhe und halber Breite, Schienenoberkante und Straße bei y = 0)
  mit **echten Öffnungen**: Fenster, Türen und Radausschnitte sind fehlende Flächen, die Hülle bekommt per Solidify
  Wandstärke, dahinter liegt der Innenraum (Boden, Sitze, Haltestangen, Deckenlicht, Fahrgäste, Stirnwände an den Gelenken).
  Die Front ist eine geneigte, ebene **Platte** mit Viertelellipsen als Rundung zur Hülle; Scheibe (mit Rahmen und Wischern),
  Zielanzeige-Vertiefung, Scheinwerfer, Schlusslichter und Kupplung liegen mit mindestens 8 mm Abstand auf der Platte, nie
  deckungsgleich mit dem Blech. Das Fensterband ist dunkel (Pfosten), die Räder haben Unterkante bei y = 0 und stehen im
  Radausschnitt der Schürze. Bahn: rote Schürze und Türen, weißer Kasten, helles Dach mit Dachgeräten, Einholm-Stromabnehmer
  bis zum Fahrdraht (5,5 m), grüne Türtaster, Trittplatten. Bus: weiß mit rotem Band unter den Fenstern, dunkle Schürze,
  Zielanzeige vorn oben und seitlich, Spiegel, Klimaanlage auf dem Dach, Zwillingsreifen an der Hinterachse. Dreiecke nah:
  `tram_cab` rund 7,3 Tsd., `tram_mid` 6,9 Tsd., `bus_solo` 11 Tsd., `bus_front` 8,5 Tsd., `bus_rear` 7,5 Tsd.; fern 1,2 bis
  2,4 Tsd. (ein durchgehendes Fensterband statt Pfosten). Die Zielanzeigen sind **Vierecke aus einem Schildatlas**
  (`life/signs.ts`: LED-Punktraster orange auf Schwarz, Abfahrtstafel, Haltestellenschild; ein Draw Call), nicht im Modell; das
  Modell liefert nur Ort und Richtung (`signs` in `transit.json`).
- **Daten** (`life/transit.ts`, reine Daten): Linien 15 (Chorweiler / Ubierring) und 16 (Niehl / Bonn-Bad Godesberg),
  Takt (`TRAM_HEADWAY`: tags 105 s, nachts 270 s je Richtung, mit kleinem Schlüssel-Jitter; im Spiel dichter als in
  Wirklichkeit), Aufenthalt `TRAM_DWELL` 26 s, Buslinien 132, 133, 106, 142 mit Strecke (Wegpunkte), Haltestellen
  (`world/data/transitStops.ts`) und Takt.
- **Bahn** (`life/tramPlan.ts`): Bewegung als ruckbegrenzte S-Kurve (`accelCurve`: Beschleunigung steigt und fällt weich,
  Ort und Tempo geschlossen berechnet, Bremsen ist dieselbe Kurve rückwärts), Tür-Ablauf (öffnen 1,2 s nach dem Stillstand, schließen
  4,4 s vor der Abfahrt; die Klingel ist nur ein Kommentar, kein Ton), Fahrplan `createTimetable` (Linien im Wechsel, Gleis für
  Gleis, Nachttakt; Abfahrten fest aus `keyedRandom`). Die Anzeige an der Haltestelle (`Abfahrtstafel`) liest denselben Plan
  (`upcoming`) und zeichnet nur bei geändertem Text neu. `life/tramView.ts` setzt je Zug sechs Wagenteile (zwei gekuppelte
  dreiteilige Wagen, hintere Köpfe gedreht), Lichter je Teil (`setVehicleLamps`: vorn weiß, hinten rot, Mitte aus), Türflügel auf der
  Bahnsteigseite (Stöpsel-Tür), Zielanzeige vorn und hinten, und hält an, wenn der Spieler im Gleis steht oder der Zug davor
  zu nah ist. Die Wagen stehen mit der Schienenoberkante (`RAIL_TOP`, 1,4 cm über dem Boden) auf den Schienen.
- **Bus** (`life/busPlan.ts`, `life/busView.ts`): Busse sind Fahrzeuge in `traffic.ts` (`traffic.buses`, `Vehicle.bus`) mit
  denselben Regeln wie Autos und demselben festen Schritt; `busPlan.ts` baut nur Linienwege (`buildRoute`, kürzester Weg über
  Spuren und Bögen), den Fahrplan (Abstand der Busse je Linie) und die Sicht fürs Bild (`Bus`, `footprints()`). Der Bus hält
  10 bis 18 s an der Haltestelle und fährt weiter. Das Bild überblendet zwischen zwei Schritten (`update(camera, alpha)`).
  Gelenkbusse werden als zwei Teile gezeichnet, die auf dem Weg nachlaufen.
  **Türen**: `busView.ts` öffnet die Flügel (`bus_door`, rechte Seite) kurz nach dem Anhalten (`bus.dwell > 0`) und schließt sie vor der Abfahrt.
- **Mitfahren** (`life/tramRide.ts`, Mathematik und Tests in `life/tramRideMath.ts`): Echtes Hineingehen im **bewegten
  Bezugssystem**. Der Spieler hat im Zug die Koordinaten `t` (Meter hinter der Zugspitze) und `w` (seitlich, Türen rechts,
  w < 0); `worldToTrain`/`trainToWorld` rechnen über die Abschnitts-Posen des Zuges (`TramView.trains()`: `SectionPose`
  je Wagenteil, mit Kurven) um. Wer bei offener Tür (Türen ≥ 90 %, Zug steht) in den Türbereich geht, steigt nach 0,2 s Zugehen
  ein, oder mit **E** („Einsteigen“); im Wagen gibt es Kollision mit Wänden, Sitzen, Führerstandswand und geschlossenen Türen
  (`resolveRide`, Rechteck-Hindernisse aus `ride.solids`), Durchgänge an den Gelenken, **E** setzt (nächster freier Sitz bis
  1,1 m) und steht wieder auf, **E** an der offenen Tür steigt aus (der Spieler läuft selbst hinaus). Während `player.setDriving`
  schreibt der Spieler-Code nur noch den relativen Blickwinkel; Kamera und `player.x/y` setzt `tramRide` jeden Schritt nach dem
  Leben (`life.update`, dann `tramRide.update`). Der Zug hält an, solange der Spieler in der Tür steht (`TramView.setRide`:
  `run.delay`), und fährt nie mit offenen Türen ab. Gefühl: weiches Nicken bei Anfahren und Bremsen, Neigen in Kurven,
  Schienenschaukeln, Bodenrampe an der Tür (Hochflur: Stufe), Warnblinken der Türen (`DOOR_LAMP`, über `glows`), nachts
  leuchtendes Innenlicht (`window_lit`). **Ende der Strecke**: Fährt der Spieler mit, bremst der Zug am Rand des Ausschnitts
  auf `line.length - TERMINAL_GAP`, steht `TERMINAL_STAND` 3,5 s (Abblenden „Endstation. Der Zug wendet.“) und kommt über
  `timetable.insert`/`remove` auf dem anderen Gleis wieder herein; der Spieler wird dabei gespiegelt (`mirrorBody`, Blick + π)
  und bleibt im Wagen (`TramView.onTurn`, `tramRide` wartet ein paar Bilder auf den neuen Zug). Der Lab-Aufruf
  `window.kiezLab.ride` (`boardNow`, `info`, `prompt`, `interact`) dient den Proben; Tests: `tramRideMath.test.ts` (Umrechnung,
  Hindernisse, Durchgang, Boden, Sitze), `tramPlan.test.ts` (Wenden im Fahrplan). Ein Dauerlauf im Browser (Einsteigen,
  Hinsetzen, über zehn Wendungen) blieb im Ausschnitt.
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

## Platz und Boden

- **Eine Wahrheit für die Bodenhöhe (15.12.2026, Rad „buggt im Boden“):** `world/raised.ts` (`GroundField`, `Kiez.ground`) kennt
  Pflaster, Fahrbahn und Wiese als Grundhöhe und alles Erhöhte als eingetragene Fläche (`poly` konvex, mit `heights` als schiefe
  Ebene, oder `disc` mit `r0` als Ring; Art `platform`, `ramp`, `edging`, `bed`, `bedKerb`, `pit`, `pitRim`). `kiez.groundAt` ist
  `field.heightAt`. **Wer etwas Sichtbares über den Boden hebt, trägt Fläche und Oberkante dort ein** (Bahnsteig in `life/tramView.ts`,
  Rampen und Einfassung in `ground.ts`, Beete und Baumscheiben in `plaza.ts`), sonst sinken Räder und Füße ein. Kanten, die höher sind
  als `RIDE_STEP` (0,18 m), bekommen eine Stufenwand (`Segment.kind 'step'`, `top` = Höhe oben); niedrigere rollt man hinauf
  (`wheelBottom` stützt sich an der Kante ab), zu Fuß steigt man mit `STEP_UP`. Passanten behandeln Stufenwände als begehbar
  (`walkEnv`). Bahnsteige haben an beiden Enden Auffahrten. Geparkte Räder und Roller stehen auf der Höhe unter ihren Rädern
  (`ParkedField.liftOf`). Tests: `life/groundHeight.test.ts` (Inventar auf dem echten Chlodwigplatz, sichtbare Oberkante gegen
  Höhenfeld unter 2 cm), `world/raised.test.ts`, `drive/raisedDrive.test.ts`.

- **Gleiskörper (Rückmeldung 16.12.2026, „Die Schienen liegen falsch im Boden“):** Die Gleislinien laufen im Kiez durch die Insel des
  Platzes und über lange Strecken durch Gehwegflächen (Mittelstreifen der Severinstraße). Die Schienen waren flache Bänder in der Höhe der
  Unterlage und stiegen an jedem Bordstein als Stufe auf, im Rasen wuchs Gras neben ihnen. **Regel** (`world/trackbed.ts`,
  `applyTrackBeds`, läuft in `buildKiez` und `buildHeadlessWorld` gleich nach `normalize`): Entlang jeder Gleislinie liegt ein Streifen
  `BED_HALF` = 1,45 m je Seite (Lichtraum der Bahn, zugleich die Bahnsteigkante `PLATFORM_FROM`) auf Höhe der Fahrbahn 0. Er wird aus den
  Gehweg- und Rasenflächen **herausgeschnitten** (Polygon-Differenz `subtractPolygon`, reine Geometrie), der Rasen mit `GREEN_MARGIN` 0,6 m
  mehr (Gehwegrand statt doppeltem Stein). Weil die Flächen einfache Ringe bleiben, entstehen Bordstein, Einfassung, Höhenfeld, Wegsuche,
  Möbel, Rasenfeld und Halme am Rand des Streifens von selbst und kennen ihn alle (eine Wahrheit, nichts muss einzeln ausgespart werden).
  Doppelgleise (Abstand 2,9 bis 3,5 m) werden über `gapRuns` zu einem Streifen vereint (kein Steg zwischen den Gleisen). Reste, die dabei
  schmaler als 1 m würden, entfallen ganz: Liegt die Kante einer Fläche weniger als `SNAP_REACH` hinter dem Streifen, rückt dessen Kante
  über sie hinaus (`bedOutlineSnapped`), sonst bliebe eine lange dünne Spitze mit Bordstein. Bäume näher als `TREE_MIN` rücken seitlich weg
  (die Baumscheibe lag im Lichtraum). `KiezData.trackBeds` hält Linie, Breite und das Pflaster.
  **Belag:** In der Fahrbahn Asphalt; wo der Streifen vorher Gehweg oder Rasen war, Kleinpflaster (`materials.trackFloor`, Schicht
  `LAYERS.trackFloor` 2 mm über der Fahrbahn, Rinne am Rand frei). **Schienen:** Rillenschiene mit 6,5 cm Kopf (`RAIL_HEAD_WIDTH`) und
  12,5 cm Rille (`RAIL_GROOVE_WIDTH`), Spurweite 1,435 m, Oberkante `LAYERS.rail.h` = 1,4 cm; `RAIL_TOP` in `life/tramView.ts` liest
  denselben Wert. Prüfung: `world/trackbed.test.ts` (Lichtraum alle 0,5 m längs, quer an fünf Stellen: Höhe unter 2 cm, keine Stufe,
  kein Gehweg, Rasen oder Erhöhung; Zuschnitt verändert weit weg nichts), `world/ground.test.ts` und `life/groundHeight.test.ts` laufen mit
  den zugeschnittenen Daten. Wer neue Daten mit Gleisen anlegt, ruft `applyTrackBeds` vor dem Bauen (beide Einstiege tun es).

Ebenen und Übergänge (Feedback 14.12.2026: Z-Fighting im Tor, schlechte Wiese, sinnlose Bänke):

- **Ebenenordnung** steht in `world/layers.ts` (`CURB`, `LAYERS`, `layerOffset`): jede Bodenschicht hat eine feste Höhe und ein
  `polygonOffset`. Neue Flächen am Boden nehmen eine Ebene von dort, nie eine eigene Höhe.
- **Ursache im Tor:** Der Bogen der Severinstorburg war ein Loch im Umriss, dessen Unterkante mit dem Umriss zusammenfiel;
  die Extrusion legte einen Tuff-Boden auf Höhe 0 genau auf das Pflaster. Jetzt ist der Bogen eine Kerbe im Umriss (`landmark.ts`).
- **Boden** (`world/ground.ts`): Rasen mit Bordstein-Einfassung (`EDGING`), Wege als Pflaster-Einlage mit Bordsteinnaht,
  Gleise bündig mit Rillen, Absenkungen und Rampen an Übergängen (aus den Fußwegen erkannt), Zebrastreifen (Straßen ohne Ampel)
  oder gestrichelte Furten, Haltelinien. `buildGround` liefert `crossings`.
- **Wiese (14.12.2026, überarbeitet):** Das Rasenfeld (`world/lawn.ts`: trocken, saftig, Erde, Trampelpfade) steht identisch in TS
  und GLSL (`LAWN_GLSL`, ganzzahlige Hashes); Boden-Shader und Halme lesen dasselbe Feld, darum gibt es keinen Ring bei der
  Grenze der Halme. `world/grass.ts`: nahe Büschel (9 Halme, 5 je Quadratmeter-Raster 0,2 m, bis 12 m), ferne (3 Dreiecke, bis 40 m),
  Blumen (Gänseblümchen, Löwenzahn, Klee, bis 10 m), Laub unter Bäumen, dichter Rand an der Einfassung. Jede Instanz trägt Ton und
  Rang in `instanceColor`; der Shader schrumpft sie, wenn die Dichte der Entfernung unter ihren Rang fällt (weiches Ausblenden),
  dazu Wind und dunkler Fuß. Pfade (`setLawnPaths`) schneiden spitze Ecken ab. Kein Schatten von Halmen. Nasser Boden dunkler (`wetUniform`).
- **Übergänge (14.12.2026):** `world/clip.ts` (Zerlegen und Beschneiden von Flächen), `world/crossings.ts` (reine Geometrie: Übergänge
  senkrecht von Bordstein zu Bordstein, Absenkungen `Drop`, Zebra, Furt, Haltelinie, Rillenplatten), `world/ground.ts` (Bordstein
  und Rinne mit Gehrung durchgehend, Rampen mit Flanken, Pflaster nur auf Flächen mit Nahtstein, Gullys und Schächte). Die Prüfung
  ohne Browser steht in `world/ground.test.ts`. Die grüne Kiste am Platz war ein freistehendes OSM-Häuschen ohne Merkmale: ersetzt durch
  eine Trafostation (`world/substation.ts`).
- **Platz von Hand** (`world/plaza.ts`, Daten `world/data/chlodwigplatz-plaza.ts` in Achsenkoordinaten: `s` zum Platz, `t` nach
  Osten): Vorplatz mit Fächer aus Steinbändern zum Tor, Brunnen, Sitzinseln, Beete mit Hecke, Fahrradbügel, Poller, Laternenraster,
  Lichterketten für den Abend. Baumscheiben für jeden Baum auf Pflaster (`treeSpots`). Bänke allgemein (`street.ts`): neben einem
  Baum, Blick dorthin, wo Platz ist, nicht im Laufweg, nicht an der Kante, nicht vor Türen, Papierkorb daneben.
- **Ansehen:** Labor `?ansicht=platz&frei=1&ort=x,y,z&ziel=x,y,z` (freie Kamera, von oben: `ziel` y +0,1 über `ort`).

## Läden von innen

Sechs Raumarten sind begehbar (Café und Eis nutzen die Backstube, Spielhalle und Shisha die Kneipe) (`world/interiors/`): Büdchen und Eckkiosk (`kiosk`), Kneipe (`pub`), Waschsalon
(`laundromat`), Döner/Grill/Imbiss/Pizza (`snack`), Backstube (`bakery`), Trinkhalle/Späti/Getränkemarkt (`spaeti`).
Zuordnung Laden → Art in `INTERIOR_KIND` (`plan.ts`). Pro Haus bekommt nur der erste passende Laden einen Raum, und
nur, wenn der Raum (Tiefe je Art in `KIND_DEPTH`, 5 bis 9,5 m, Höhe 3 m) ins Haus passt (`planInterior`, reine Rechnung).

- **Fassade:** `buildings.ts` fragt beim Bauen eines Ladenfelds `interiorOf` und lässt dann in den Stufen 0 und 1 die
  Rückwand der Öffnung weg (`CellStyle.hollow`), das Feld mit der Tür bekommt die höhere Öffnung `SHOP_DOOR_OPENING`.
  Die Stufen 2 und 3 bleiben die gemalte Wand. Aus der Ferne ersetzt `layer.ts` den Raum durch zwei gemalte Flächen
  (offen und dunkel), so entsteht nie ein Loch.
- **Raum:** `RoomBuilder` (`kit.ts`) baut in Raumkoordinaten (u entlang der Front, v ins Haus, h hoch) Quader,
  Zylinder, Wände und Böden mit eingebranntem Licht (Lampen mit Abfall, kein Schatten, Leuchtwerte über 1 für den Bloom).
  Ein Mesh je Laden (ein Bogen `atlas.ts` mit allen Texturen im Code, erfundene Aufschriften), dazu eine Glasfläche.
  Hülle in `shell.ts`, Bausteine in `props.ts`, die Einrichtung je Art in `kinds/<art>.ts` (Daten und Bauplan, dazu die
  Leute mit Aussehen und Stimmung). Gebaut wird erst unter 40 m (gehalten bis 46 m), Leute einzeln pro Bild unter
  28 m, Animation unter etwa 22 m.
- **Leben:** Tür öffnet sich bei Annäherung (nur bei offenem Laden), Trommeln drehen sich (`spin<Tempo>`-Gruppen),
  Spielautomat und Leuchtschild flackern (`blink`). Die Leute sehen den Spieler an (`Figure.lookAt`), Hinweis im
  Fadenkreuz „Hallo sagen (E)“ (`Interiors.prompt()`, Taste E: `interact()` winkt). Ohne Spielregeln, kein Kauf.
- **Öffnungszeiten** als Daten (`hours.ts`): Kiosk 6 bis 3 Uhr, Kneipe 15 bis 4 Uhr, Waschsalon 7 bis 22 Uhr,
  Imbiss 11 bis 3 Uhr, Backstube 5:30 bis 18 Uhr, Späti 8 bis 2 Uhr. Zu: Raum dunkel, Tür mit Kollision verschlossen,
  Tafel aus. Der Waschsalon hat `night: false` (kein Schein auf dem Gehweg nach 22 Uhr).
- **Kollision:** Der Raum bringt seine Wände und Möbel als Strecken in das vorhandene `SegmentGrid` (`remove` nimmt
  die Fassadenkante des Ladens heraus, davor Wandstücke links und rechts der Tür, 1,2 m Lücke). `engine/player.ts`
  und `life/paths.ts` blieben unberührt.
- **Regen:** `Atmosphere.indoor` (aus `Interiors.inside`) schaltet die Regenlinien im Raum ab.
- **Labor:** `?ansicht=kiosk|kneipe|waschsalon|imbiss|spaeti|baecker|trinkhalle|grill|eckkiosk`, `&richtung=hinein|zurueck|seite|aussen|fenster`
  und `&uhr=<Stunde>` (erzwingt die Uhrzeit, etwa für geschlossene Läden).
- **Messwerte:** Auf Augenhöhe im Raum 276 bis 361 Draw Calls und 1,2 bis 1,8 Mio. Dreiecke; ein Raum kostet im
  Schnitt unter 40 000 Dreiecke und einen Draw Call für Raum und Glas.
- **Neue Ladenart:** Eintrag in `INTERIOR_KIND` und `KIND_DEPTH`, `hours.ts`, eine Datei in `kinds/`, Eintrag in
  `KINDS` (`layer.ts`); `kinds.test.ts` prüft Hindernisse, Tür frei, Plätze der Leute und das Dreiecksbudget.

- **Zugang (Rückmeldung: „ich kann nicht rein, weil irgendwas davor steht“):** Vor jeder Ladentür bleibt ein Streifen frei
  (`world/doorZones.ts`, `DOOR_APPROACH` 2,6 m, Tür 1,2 m breit plus Rand `DOOR_MARGIN` 0,9 m für Stühle und Schirme): Straßenmöbel
  (`onSidewalk`), Plätze (`onPavement`), Laternen, Bäume (`treeSpots`) und geparkte Autos halten Abstand. Das ist eine Regel
  der Platzierung, keine Einzelfälle. Vorher standen bei 17 von 25 Läden Zeitungsständer (9), Schirme (4) oder Tische (4) im
  Streifen, bei 4 von 25 kam ein Körper mit Spielerradius nicht hinein; jetzt 0 von 32. Die Kisten vor dem Büdchen halten nur
  dort auf, wo wirklich welche stehen. `access.test.ts` baut die echte Welt ohne Browser (`world/testing/headless.ts`: Leinwand-
  Attrappe, kein Renderer) und prüft für jeden Laden: Gehweg vor der Tür, Streifen 1,2 × 2,5 m (bis 1,6 m in den Raum) ohne
  Strecke, Körper vom Gehweg bis einen Meter hinein und wieder hinaus (mit der echten Bewegung aus `engine/body.ts`), dazu
  ohne die Regel mindestens fünf zugestellte Läden (der Test hat Zähne).
- **Erkennbar:** Fußmatte in der Farbe des Ladens vor der Tür, über der Tür bei offenem Laden das Neonschild „GEÖFFNET“, bei
  geschlossenem ein Rollgitter über der ganzen Front mit Pappschild „GESCHLOSSEN“ (Kachel `shutter` in `textures/tiles.ts`,
  Textur `signClosed`); Matten, Schilder und Rollgitter sind je ein Netz für alle Läden (drei Draw Calls, bei Stunden- und
  Stimmungswechsel neu gebaut). Blickt man aus 6 m zur Tür, zeigt die Anzeige „Büdchen am Tor · offen bis 3 Uhr“ bzw.
  „· geschlossen, öffnet um 15 Uhr“ (`Interiors.prompt()` gibt `key: ''` und `after`; `doorPrompt`). Die Tür geht von selbst auf
  (3,4 m), das Türblatt hat keine Kollision. Mehr Läden: neben Büdchen, Kneipe, Waschsalon, Imbiss, Backstube und Späti haben
  jetzt auch Café und Eisdiele (Art Backstube) sowie Spielhalle und Shisha-Bar (Art Kneipe) einen Raum: 32 statt 25 Läden am
  Chlodwigplatz (126 Läden insgesamt; Friseur, Apotheke, Tattoo … brauchen eigene Räume, offen).

## Flüssigkeit

Zwei Arten von Rucklern, getrennt behandelt (Messen: `node scripts/game3d-frames.mjs`, siehe Kopf der Datei; `&fps=1` im Labor
zeigt Bilder pro Sekunde und das längste Bild der letzten Sekunde).

**Fahrzeuge.** Der Verkehr rechnet in festen Schritten (`TRAFFIC_STEP`, 30 Hz, Zähler `tick` in `life/index.ts`); das Bild
interpoliert zwischen dem letzten und dem jetzigen Schritt (`trafficView.ts`, Anteil `alpha`), die Bildrate spielt keine Rolle
mehr. Die Fahrtrichtung kommt nicht mehr als Tangente des Segments (Knick an jedem Wegpunkt), sondern aus einem Fahrgestell
(`life/chassis.ts`, reine Mathematik, getestet): Die Simulation liefert die Vorderachse, die Hinterachse folgt im Abstand der
halben Länge, die Richtung ist die Verbindung und dreht sich höchstens um Strecke / `MIN_TURN_RADIUS`. Aus Drehrate und Tempo
folgt die Neigung (Autos neigen sich leicht nach außen, Räder und Roller legen sich nach innen), aus der Beschleunigung das
Nicken beim Bremsen. Räder und Roller fahren in Kreuzungsbögen mittig (`Vehicle.side` wechselt stetig, vorher sprang der
Versatz und schob sie auf den Bordstein), die Höhe folgt dem Boden unter beiden Rädern (`groundAt`, weich nachgeführt).
Nicht umgesetzt: sichtbar einschlagende Vorderräder (die Räder sind Teil der Karosserie-Geometrie im Blender-Modell).

**Hänger.** Hauskacheln werden nicht mehr beim Überschreiten einer Stufengrenze auf einmal gebaut: `buildings.update` legt
Aufträge an (Haus für Haus, Zeitbudget `BUILD_BUDGET_MS` je Bild über `buildings.build()`), baut Nachbarkacheln im Voraus
(`PRELOAD_AHEAD`) und zeigt bis dahin die grobe Stufe; Kamerasprünge und der erste Aufruf bauen sofort fertig. Figuren des
Vorrats und der Szenen entstehen eine pro Bild, das Labor übersetzt nach dem Start alle Shader einmal (`warmShaders`, auch von
versteckten Objekten).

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
**Straßenfahrzeuge neu (14.12.2026, `tools/road_vehicles.py`):** Autos, Fahrrad und E-Roller sind sauber gebaut statt aus
aufgelegten Flächen. Ein geschlossener Körper (Querschnitts-Loft mit Subsurf), alle Einzelheiten sind **Mulden** darin:
Ein Schneidkörper folgt der Hülle (Boden `depth` darunter, Kappe darüber) und wird per Boolean abgezogen, sein Boden ist
das Glas, die Linse oder das Schild (eigenes Material), die Wände sind dunkle Dichtung. Glas liegt 11 mm unter dem Blech
(nie bündig, kein Flimmern), Fugen (Türen, Haube, Heckklappe) sind 6 mm tiefe Rillen im Blech, Radkästen sind echte
Ausschnitte (Reifen plus 8,5 cm Luft). Spiegel, Griffe, Auspuff, Dachreling, Antennenflosse, Taxi-Schild und Stoßfänger
des Vans werden mit dem Körper vereinigt; Grillstäbe und die Schrift "TAXI" liegen davor. Jeder Schnitt läuft einzeln
(`safe_cut`: verwirft das Ergebnis, wenn das Netz offen wird oder zusammenfällt), die Liste `SKIPPED` bleibt leer.
**Innenraum fehlt bewusst:** Das Glas ist nicht durchsichtig, Sitze wären nie zu sehen. **Ferne Stufe:** der nahe Körper
mit Blender-Decimate (Collapse, spiegelsymmetrisch) auf etwa 520 Dreiecke, dazu einfache Räder (rund 670 Dreiecke je Auto).
Bahn, Busse und Kinderwagen entstehen weiter in `build-vehicles.py`.

**Reifen und Fenster (14.12.2026, Überarbeitung nach dem Probespielen):** Reifen haben echte Breiten (`tire` je Auto in
`CARS`: Kleinwagen 195 mm, Kombi, Limousine und Taxi 215, SUV 245, Lieferwagen 225; vorher 137 bzw. 156 mm, weil das Profil nur
von -0,3 bis 1,0 der halben Breite reichte). `wheel_geometry` baut einen geschlossenen Reifen (Flanke, Fase, Lauffläche mit einer
Längsrille, Innenseite zu), eine Felge mit Horn und zurückgesetztem Bett, Speichen und Nabe dahinter und zwei Teller, die den
Raum schließen. Die Spur folgt aus der Breite (`FENDER_GAP`: Außenflanke 25 mm hinter der breitesten Stelle), die Radkästen
lassen `ARCH_CLEAR` = 6,5 cm Luft; `wheels[].x/y/z/r` und `wheelRadius` bleiben die Maße fürs Fahrmodell (Radius unverändert,
`tireWidth` steht zusätzlich im Eintrag). Der Test prüft Breite je Klasse, Außenflanke 1 bis 4 cm hinter dem Kotflügel und
dass der Reifen bei vollem Einschlag (32 Grad) im Radkasten bleibt. **Lack in Fenstern:** Eine Fensterschnittform (`pocket`) hatte
eine Kappe, die über einer Wölbung als Sehne unter das Blech tauchte; dann blieb beim Boolean eine Insel Lack im Fenster stehen
(Kombi vorne, Lieferwagen hinten). `pocket` tastet jetzt je Dreieck mehrere Stellen ab und hebt Kappe und senkt Boden dort, wo
Abstand fehlt. Der Test `kein Lack vor dem Glas` schießt von jedem Glasdreieck einen Strahl nach außen und meldet jeden Lack
innerhalb von 12 cm (Spiegel stehen als `mirrors` im Eintrag und sind ausgenommen).

**Räder sind eigene Teile** (nur nah; fern sind sie im Körper): `wheelParts.near[id]` mit Ursprung in der Radmitte (Achse =
z, außen nach `side`), `wheels` (`id`, Lage `x`/`y`/`z` in Szenenkoordinaten, `r`, `steer`, `side`), dazu `wheelbase`,
`track`, `wheelRadius`. Autos haben `fl`, `fr`, `rl`, `rr` (vorn schlagen ein), Zweiräder `front`, `rear` (`side: 'c'`) und
`forkParts.near` (Gabel mit Lenker und Frontlicht) samt `steer: { pivot, axis }`. **Die Radunterkante liegt bei y = 0**
(Prüfwert `wheelBottom`, höchstens 2 mm), der Ursprung des Fahrzeugs ist die Mitte am Boden.

API in `world/vehicles.ts`: `vehicleGeometry(model, lod)` wie bisher (Körper und Räder in Ruhelage, ein Draw Call);
wer Räder dreht, nimmt `vehicleBodyGeometry`, `vehicleWheelGeometry(model, wheelId)`, `vehicleForkGeometry(model)`,
`vehicleWheels(model)`, `vehicleSteer(model)` und rechnet die Lage mit `wheelMatrix(wheel, spin, steer, out)`
(vorwärts rollen = `spin` negativ, `steer` positiv nach links) und `steerMatrix(spec, angle, out)` (Zweirad: Gabel, Lenker
und Vorderrad zusammen). `world/wheelRig.ts` (reine Mathematik, getestet) rechnet daraus die Matrizen im Bild: `axleMatrix` hängt ein Autorad an die
Achse auf dem Boden (Gierung des Fahrzeugs, Höhe = Boden + Radmitte; die Karosserie darf darüber federn, nicken und rollen,
die Radunterkante bleibt auf dem Boden, Prüfung im Test), `bikeMatrices` lässt beim Zweirad Hinterrad und Rahmen zusammen
lehnen und Gabel, Lenker und Vorderrad um das Steuerrohr lenken; `rollAngle` (Strecke / Radius), `steerFromCurvature`.
Angeschlossen: das Fahrzeug des Spielers (`drive/carView.ts`, Einschlag aus dem Lenkwinkel, Rollen aus `wheelSpin`) und die
nahe Stufe im Verkehr (`life/trafficView.ts`: Karosserie ohne Räder plus ein InstancedMesh für alle Räder und bei
Rad/Roller eines für die Gabel; Einschlag aus der Krümmung der Bahn, weich nachgeführt, Rollen aus der Strecke der
Vorderachse; ferne Stufe bleibt zusammengesetzt). Das kostet je Fahrzeugart höchstens zwei Draw Calls mehr (Räder, Gabel),
sichtbar nur, wenn nahe Fahrzeuge der Art da sind. Starr und zusammengesetzt bleiben parkende Autos (`world/cars.ts`)
und die Busse (`life/busView.ts`: ihre Räder liegen in `transit.json` nicht als eigene Teile vor). Parkende
Autos stehen 12 mm über der Fahrbahn (`REST_LIFT` in `world/cars.ts`), damit die Reifen nicht in Rinne und Markierungen
stecken.

**Prüfungen** (`Built.checks` im JSON, Test `world/roadVehicles.test.ts`): offene Kanten 0, entartete Flächen 0, doppelte
Flächen 0, Volumen positiv, Glas mindestens 8 mm unter der Hülle (gemessen 9,8 bis 10,8 mm), Radunterkante höchstens 2 mm
von 0; je Teil keine doppelten oder entarteten Dreiecke und ein Dreiecksbudget je Stufe. Das Fahrrad hat Rohre aus offenen
Stücken (60 offene Kanten), seine Prüfung gilt nur der Radunterkante.

**Galerie im Labor:** `?ansicht=ueberblick&fahrzeuge=alle` (oder `fahrzeuge=klein,van`) stellt die Fahrzeuge in eine Reihe
(`world/vehicleGallery.ts`, 6,4 m Abstand, Nase nach Osten, `&dreh=`, `&stufe=far`, `&fokus=<n>`, `&abstand=`, `&hoehe=`,
`&oben=`, `&zeit=tag|nacht`), gleiche Kamera-Parameter wie bei den Möbeln. Neu erzeugen:
`python3 tools/build-vehicles.py klein kombi limousine suv van taxi bike escooter --write` (Bahn und Busse bleiben unberührt).

Jedes Teil trägt eine Art (`paint`, `glass`, `rubber`, `chrome`, `plastic`, `interior`, `light_front`, `light_rear`, `metal`,
`plate`, `body`, `window_lit`, `sign`); `world/vehicles.ts` vereint die Teile einer Stufe zu einer Geometrie (Attribut
`aSurf` = Art und Verdeckung) und `createVehicleMaterial` liest daraus Rauheit, Metall, Klarlack und Leuchten. Der Lack ist je
Instanz tönbar (`setVehiclePaint`, Farbe weiter fest aus dem Schlüssel), Bremslichter je Instanz (`setVehicleBrake`),
Scheinwerfer und Rücklichter leuchten nachts (`setNight`). **Zwei Stufen je Modell**: nah rund 8 Tausend Dreiecke je Auto
(Fahrrad 2,5 Tausend, Bahnwagen 5,2 Tausend), fern 500 bis 900; nah bis `NEAR_DISTANCE` (26 m), fern bis `HIDE_DISTANCE`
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
