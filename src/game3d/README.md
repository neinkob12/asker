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

Steuerung: Klick ins Bild und mit der Maus umsehen, WASD laufen, Umschalt rennen, Esc gibt die Maus frei. Das Bedienfeld
links schaltet Tageszeit, Regen, Pixelgröße und Blickpunkt um und zeigt Bilder pro Sekunde, Draw Calls und Dreiecke.

Adressparameter (für Bilder und zum Teilen eines Blicks): `?ansicht=platz|torburg|buedchen|figuren|kreisel|ring|gasse|ueberblick`,
`&zeit=nacht|daemmerung|tag`, `&regen=0|1`, `&pixel=16|32`, `&ui=0` (ohne Bedienfeld), `&namen=0` (ohne Schilder über den
Figuren), `&fokus=0..6` (Nahaufnahme einer Figur der Reihe) mit `&seite=1`, `&solo=1`, `&abstand=`, `&hoehe=`, `&gehen=1`
(die Reihe geht auf der Stelle). In der Konsole: `window.kiezLab` (Bühne, Welt, Spieler, `set({ mood, rain, density, view })`).

## Aufbau

```
3d/index.html          Einstieg des Labors (zweite Seite neben index.html, siehe vite.config.ts)
src/game3d/
  engine/              Bühne (Renderer, Nachbearbeitung, Messwerte) und Spieler (Ego-Sicht, Kollision)
  textures/            Pixel-Leinwand, Fassaden-Atlas mit Leucht-Schicht, Kacheln und Läden (alles im Code gemalt)
  world/               Kiez aus Daten: Boden, Häuser, Wahrzeichen, Laternen und Zubehör, Himmel und Wetter
    data/              Kiez-Daten (erzeugt, nicht von Hand ändern)
  people/              Figuren: aus dem Code (Look-System) und aus einem freien Paket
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

- **Aus dem Code** (`people/figure.ts`, `paint.ts`, `parts.ts`, `sheet.ts`): kantiger Mensch aus Quadern, ein Netz mit elf
  Knochen, eigener Pixel-Bogen von 64 Pixeln pro Meter, gemalt aus dem Look-System (`lookFor`/`personLook`: Hautton,
  Gesicht, Frisur, Bart, Brille, Mütze, Oberteil, Kette, Narbe …). Gang und Ruhehaltung sind von Hand gerechnet.
  Ein Draw Call und rund 700 Dreiecke pro Figur.
- **Aus dem Paket** (`people/packFigure.ts`): Quaternius „Ultimate Modular Men/Women“, CC0, mit fertigen Bewegungen
  (Idle, Walk). Haut, Haar und Oberteil lassen sich nach dem Look umfärben, das Gesicht nicht.
- Beide folgen der Schnittstelle `Figure` (`people/types.ts`), das Labor stellt sie in `lab/people.ts` nebeneinander.

## Messwerte

Mit Figuren und Läden rechnet jede Ansicht etwa 180 bis 195 Draw Calls und 310 bis 340 Tausend Dreiecke (Budget im
Konzept: 400 und 1,5 Millionen). Die Bilder entstehen ohne Grafikkarte; **Bilder pro Sekunde sind dort nicht
aussagekräftig**, die zeigt das Bedienfeld im Browser auf dem eigenen Rechner.

## Lizenzen

Overture Maps Foundation (Gebäude, Straßen, Grün) unter ODbL 1.0, © OpenStreetMap-Mitwirkende; Esri Community Maps
(CC-BY-4.0) und Microsoft ML Buildings (ODbL) für einzelne Grundrisse; Quaternius-Figuren CC0 1.0. Einzelheiten:
Kopf von `world/data/chlodwigplatz.ts` und `public/game3d/models/LIZENZ.md`.
