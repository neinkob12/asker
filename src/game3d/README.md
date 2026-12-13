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
Figuren, von hinten), `&blick=0` (die Figuren sehen den Spieler nicht an). In der Konsole: `window.kiezLab` (Bühne, Welt,
Spieler, Hände, `set({ mood, rain, density, view })`).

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
  tools/build-kiez.py  holt Grundrisse, Straßen, Grün und Bäume aus Overture Maps (Anleitung im Kopf der Datei)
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
   mit echten Lichtern, Lichtschein am Boden und Hof im Dunst), `world/trees.ts` (Bäume aus Stamm, Ästen und vielen
   Blätterbüscheln, drei Wuchsformen instanziert, Wind), `world/cars.ts` (fünf Automodelle aus einem Seitenprofil mit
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

- **Aus dem Code** (`people/figure.ts`, `paint.ts`, `paintFace.ts`, `paintKit.ts`, `details.ts`, `parts.ts`, `rig.ts`,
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

## Messwerte

Mit Figuren, Läden und Straßenmöbeln rechnet jede Ansicht auf Augenhöhe etwa 270 bis 410 Draw Calls und 1,6 bis 2,7
Millionen Dreiecke, der Überblick von oben bis 460 Draw Calls und 2,9 Millionen (gezählt wird alles, was die Grafikkarte
in einem Bild zeichnet, auch das Schattenbild der Sonne; Budget im Konzept seit dem 13.12.2026: 600 und 3 Millionen,
mit dem Pixel-Look waren es 150 bis 200 Draw Calls und 275 bis 342 Tausend Dreiecke). Den größten Teil tragen die
Fassaden mit ihren zurückgesetzten Fenstern (rund 1,3 Millionen Dreiecke im ganzen Kiez), dann die Straßenmöbel (rund
0,8 Millionen), die Autos und die Bäume. Wird es eng, lassen sich Fenster in der Ferne flach zeichnen und kleine Möbel
ohne Schatten. Eine Figur aus dem Code kostet einen Draw Call und im Mittel 390 Dreiecke; die Ansicht
„Vielfalt“ (fünf Figuren samt Welt) brauchte vor der glatten Welt 88 bis 101 Draw Calls und rund 260 Tausend Dreiecke. Die Hände sind aus
einzelnen Quadern und kosten je nach Haltung 11 (Handy), 28 (Fäuste)
bis 42 (Übergabe) Draw Calls, aber nur 120 bis 500 Dreiecke; die Anzeige ist HTML und kostet keinen Draw Call. Wird es
eng, lassen sich die Quader der Hände zu einem Netz zusammenfassen. Die Bilder entstehen ohne Grafikkarte; **Bilder pro
Sekunde sind dort nicht aussagekräftig**, die zeigt das Bedienfeld im Browser auf dem eigenen Rechner.

## Lizenzen

Overture Maps Foundation (Gebäude, Straßen, Grün) unter ODbL 1.0, © OpenStreetMap-Mitwirkende; Esri Community Maps
(CC-BY-4.0) und Microsoft ML Buildings (ODbL) für einzelne Grundrisse; Quaternius-Figuren CC0 1.0. Einzelheiten:
Kopf von `world/data/chlodwigplatz.ts` und `public/game3d/models/LIZENZ.md`.
