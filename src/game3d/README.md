# Köln Tycoon 3D – Stil-Labor (Auftrag 53)

Hier entsteht der 3D-Ableger von Köln Tycoon (Ego-Sicht, Low Poly mit Pixel-Texturen, für den PC im Browser). Noch gibt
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
Taste noch einmal legt die Hände weg. Das Bedienfeld links schaltet Tageszeit, Regen, Pixelgröße, Geste der Figurenreihe,
Hände, Anzeige und Blickpunkt um und zeigt Bilder pro Sekunde, Draw Calls und Dreiecke.

Adressparameter (für Bilder und zum Teilen eines Blicks): `?ansicht=platz|torburg|buedchen|figuren|kreisel|ring|gasse|ueberblick`,
`&zeit=nacht|daemmerung|tag`, `&regen=0|1`, `&pixel=16|32`, `&ui=0` (ohne Bedienfeld), `&namen=0` (ohne Schilder über den
Figuren), `&fokus=0..6` (Nahaufnahme einer Figur der Reihe) mit `&seite=1`, `&solo=1`, `&abstand=`, `&hoehe=`, `&gehen=1`
(die Reihe geht auf der Stelle), `&geste=winken|handy|uebergabe|reden` (die Reihe zeigt eine Geste),
`&haende=handy|uebergabe|faeuste` (Ego-Hände sofort in dieser Haltung), `&anzeige=0` (ohne Uhr, Geld, Ort und Fadenkreuz),
`&hinweis=1` (Anzeige mit dem Hinweis „E Ansprechen“). In der Konsole: `window.kiezLab` (Bühne, Welt, Spieler, Hände,
`set({ mood, rain, density, view })`).

## Aufbau

```
3d/index.html          Einstieg des Labors (zweite Seite neben index.html, siehe vite.config.ts)
src/game3d/
  engine/              Bühne (Renderer, Nachbearbeitung, zweite Ebene für die Hände, Messwerte) und Spieler (Ego-Sicht, Kollision)
  textures/            Pixel-Leinwand, Fassaden-Atlas mit Leucht-Schicht, Kacheln und Läden (alles im Code gemalt)
  world/               Kiez aus Daten: Boden, Häuser, Wahrzeichen, Laternen und Zubehör, Himmel und Wetter
    data/              Kiez-Daten (erzeugt, nicht von Hand ändern)
  people/              Figuren: aus dem Code (Look-System, Knochen, Gang, Gesten, Requisiten) und aus einem freien Paket
  ego/                 Ego-Sicht: Hände mit Handy, Übergabe und Fäusten (Arm-Berechnung, Posen) und die ruhige Anzeige
  tools/build-kiez.py  holt Grundrisse, Straßen, Grün und Bäume aus Overture Maps (Anleitung im Kopf der Datei)
  lab/                 Seite des Labors: Bedienfeld, Blickpunkte, Figurenreihe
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
2. **Atlas.** `textures/tiles.ts` malt alle Fassadenkacheln (Putz, Klinker, Fenster mit Läden, Erdgeschosse mit
   Schaufenstern, Schilder in Pixelschrift) in einen Atlas, dazu eine Leucht-Schicht im selben Aufbau. Tagsüber zeigt das
   Bild die Fassade, nachts leuchten Fenster und Schilder aus der zweiten Schicht. 16 oder 32 Pixel pro Meter, umschaltbar.
3. **Häuser.** `world/buildings.ts` stellt je Grundrissseite eine Wand aus Kacheln (Geschosse, Fensterachsen, Erdgeschoss
   mit Laden oder Tür), erkennt Brandwände zum Nachbarn, setzt Dach (Mansarde, Satteldach, flach), Gesims, Balkone,
   Markisen und leuchtende Schilder. Stil, Variante und Geschosse kommen fest aus einem Schlüssel (`keyedRandom`).
4. **Boden und Zubehör.** `world/ground.ts` (Asphalt, Gehweg mit Bordstein, Pflaster, Gleise, Mittelstriche),
   `world/props.ts` (Laternen mit echten Lichtern, Bäume, parkende Autos, Lichtschein am Boden), `world/landmark.ts`
   (Severinstorburg von Hand).
5. **Stimmung.** `world/atmosphere.ts`: Nacht, Dämmerung, Tag mit Himmel aus Stufen, Sternen, Mond, Nebel, Hemisphärenlicht,
   Mond oder Sonne mit Schatten, zwölf echte Lichter, die alle 0,2 Sekunden den nächsten Quellen zugeteilt werden,
   Regen und nasser Boden mit Spiegelung. Nachbearbeitung: Bloom und Farbkurve.

## Figuren

- **Aus dem Code** (`people/figure.ts`, `paint.ts`, `parts.ts`, `rig.ts`, `motion.ts`, `sheet.ts`): kantiger Mensch aus
  Quadern, ein Netz mit dreizehn Knochen (mit Füßen), eigener Pixel-Bogen von 64 Pixeln pro Meter, gemalt aus dem
  Look-System (`lookFor`/`personLook`: Hautton, Gesicht, Frisur, Bart, Brille, Mütze, Oberteil, Kette, Narbe …). Ein Draw
  Call und rund 700 Dreiecke pro Figur.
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

Mit Figuren und Läden rechnet jede Ansicht etwa 150 bis 200 Draw Calls und 275 bis 342 Tausend Dreiecke (Budget im
Konzept: 400 und 1,5 Millionen). Die Hände sind aus einzelnen Quadern und kosten je nach Haltung 11 (Handy), 28 (Fäuste)
bis 42 (Übergabe) Draw Calls, aber nur 120 bis 500 Dreiecke; die Anzeige ist HTML und kostet keinen Draw Call. Wird es
eng, lassen sich die Quader der Hände zu einem Netz zusammenfassen. Die Bilder entstehen ohne Grafikkarte; **Bilder pro
Sekunde sind dort nicht aussagekräftig**, die zeigt das Bedienfeld im Browser auf dem eigenen Rechner.

## Lizenzen

Overture Maps Foundation (Gebäude, Straßen, Grün) unter ODbL 1.0, © OpenStreetMap-Mitwirkende; Esri Community Maps
(CC-BY-4.0) und Microsoft ML Buildings (ODbL) für einzelne Grundrisse; Quaternius-Figuren CC0 1.0. Einzelheiten:
Kopf von `world/data/chlodwigplatz.ts` und `public/game3d/models/LIZENZ.md`.
