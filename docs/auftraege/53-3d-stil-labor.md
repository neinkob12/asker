# Auftrag 53: Köln Tycoon 3D – Konzept und Stil-Labor

Grundlage ist der Wunsch des Spielers vom 12.12.2026 (sinngemäß):

> Das Spiel als 3D-Spiel in Ego-Sicht: wie eine echte Person herumlaufen, die Abchecks selbst machen, die Leute
> wirklich sehen. Low Poly, gut aussehend, flüssig, für den PC im Browser. Erst Fragen, dann das Design klären, dann
> umsetzen.

Die Fragerunde (30 Fragen als Pop-ups in der Session, acht Runden) und alle Entscheidungen stehen in
[`docs/3d/konzept.md`](../3d/konzept.md). Kurz: eigenes Spiel im selben Repo mit der Welt des 2D-Spiels, Straße zuerst
und Boss später, Start am Chlodwigplatz aus echten Grundrissen, Look „Nachtschicht in Low Poly“ mit Pixel-Texturen,
stilisierte Menschen, Gaming-PC. Dieser Auftrag baut noch kein Spiel, sondern klärt das Design.

Branch `claude/brave-feynman-y4b4fx`, eine Session.

## A. Konzept

- [x] Fragerunde mit 30 Fragen, Antworten als Tabelle in `docs/3d/konzept.md`.
- [x] Eckpfeiler, Bestandsaufnahme (was aus dem 2D-Spiel kommt), Machbarkeit mit Budget, Fahrplan, offene Punkte.

## B. Stil-Labor

Ein eigener Einstieg neben dem 2D-Spiel (`3d/index.html`, Code unter `src/game3d/`, Beschreibung in
[`src/game3d/README.md`](../../src/game3d/README.md)). Das 2D-Spiel wird nicht berührt; `vite.config.ts` bekommt nur
den zweiten Einstieg, `package.json` das Skript `screenshot:3d`.

- [x] Kiez-Daten: `src/game3d/tools/build-kiez.py` holt Gebäude-Grundrisse, Straßen, Grün und Bäume aus Overture Maps
  für einen Ausschnitt (erster Kiez: Chlodwigplatz, 440 × 440 m) nach `src/game3d/world/data/` (798 Häuser, 176
  Straßen, 104 Bäume; nur Wahrzeichen behalten ihren Namen, Test `chlodwigplatz.test.ts`).
- [x] Pixel-Texturen im Code (Asphalt, Gehweg, Pflaster, Klinker, Putz, Fenster, Rollläden, Schilder), ein Atlas mit
  Leucht-Textur für die Nacht, Pixelgröße umschaltbar (16 oder 32 pro Meter).
- [x] Welt aus den Daten: Fahrbahnen, Gehwege mit Bordstein, Häuser mit Erdgeschoss (Läden, Hauseingänge) und
  Geschossen, Dächer, Severinstorburg als Wahrzeichen von Hand, Laternen, Bäume, parkende Autos. Kleinkram (Bänke,
  Mülltonnen, Fahrräder, Poller) fehlt noch und kommt mit „Kiez begehbar“.
- [x] Licht und Stimmung: Nacht, Dämmerung, Tag; Nebel, Laternen in Bernstein, Neon, nasser Asphalt, Regen.
- [x] Figuren zum Vergleich: im Code gebaut (aus dem Look-System, `people/figure.ts`) und aus einem freien Paket
  (Quaternius, CC0, `people/packFigure.ts`), beide stehend und gehend, dazu Nahaufnahmen.
- [x] Durchlaufen in Ego-Sicht (WASD, Maus, Sprint, Kollision mit den Grundrissen), Anzeige für Bilder pro Sekunde,
  Draw Calls und Dreiecke.
- [x] Bilder nach `docs/3d/stil/` (`npm run screenshot:3d`; die Bilder dort sind als JPEG aus dem Lauf mit 1600 × 900).
- [x] Tests: `world/geo.test.ts`, `world/data/chlodwigplatz.test.ts`, `people/figure.test.ts` (400 Looks, gültige
  Geometrie, gleiche Eingabe gleiche Figur).

### Zweite Runde (Bewegung, Gesichter, Ego-Sicht)

Nach „Mach weiter“ mit den empfohlenen Vorgaben (Nacht und Dämmerung als Hauptlook, 16 Pixel pro Meter als Standard mit
32 wählbar, Code-Figuren als Basis); alles bleibt im Labor umschaltbar.

- [x] Bessere Bewegung der Code-Figuren: 13 Knochen mit Füßen, Gang mit abrollendem Fuß und Gewichtsverlagerung, Becken
  und Schultern gegeneinander, Gesten (Winken, Handy, Übergabe, Reden), das Handy als Requisite (`people/motion.ts`,
  `people/props.ts`, Tests `motion.test.ts`); die Paket-Figuren spielen gehaltene Gesten als Schleife.
- [x] Gesichter bei Nacht lesbar: Gesichtslicht in der Leucht-Schicht (`setNightLift`), Bilder vorher und nachher.
- [x] Ego-Sicht mit Händen (`ego/`): Handy mit Bildschirm, Übergabe mit Tütchen und Geld, Fäuste mit Schlag; Tab, G, F;
  Arm-Rechner und Posen mit Tests (`arm.test.ts`, `poses.test.ts`); zweite Ebene der Bühne für die Hände
  (`stage.addOverlay`).
- [x] Ruhige Anzeige im Stil „Glas“ (`ego/hud.ts`, Test `hud.test.ts`): Uhr, Termin, Geld, Ort mit Aufmerksamkeit,
  Fadenkreuz mit Hinweis.
- [x] Bilder 22 bis 31 in `docs/3d/stil/` (`npm run screenshot:3d`, neue Bilder: `gang-phasen-*`, `geste-*`, `nacht-*`,
  `haende-*`, `anzeige-*`); die Bilder 1 bis 21 sind mit dem neuen Code neu gerechnet.

### Dritte Runde (Details an den Figuren aus dem Code)

Nach „Mach Code Figuren und füge Details hinzu, was brauchst du noch“: Die Figuren aus dem Code sind entschieden (das
Paket bleibt Reserve für Passanten im Hintergrund), jetzt bekommen sie Gesicht, Körper und Ausstattung. Weiter ein Netz,
ein Draw Call und ein Bogen von 256 × 256 Pixeln je Figur; nichts wird geladen.

- [x] Gesicht: Nase und Ohren als Quader, vier Augenbilder (Blinzeln, Reden), der Kopf folgt einem Ziel
  (`people/face.ts`, `people/gaze.ts`, `people/paintFace.ts`; Tests `face.test.ts`, `gaze.test.ts`); Brille rund, eckig
  oder als Sonnenbrille, Bart, Brauen, Narbe, Veilchen, Tattoo, Goldzahn, Maske, Sturmhaube.
- [x] Körper und Kleidung: Körperbau schmal bis kräftig mit Bauch und Haltung nach Alter (`people/rig.ts`, Test
  `rig.test.ts`), Kragen, Gürtel mit Schnalle, Taschen, Kapuze, Schuhdetails (`people/paint.ts`); sehr dunkle Farben werden
  aufgehellt und bekommen Kanten (`people/paintKit.ts`, Test `paintKit.test.ts`).
- [x] Zubehör und Dienst: Rucksack, Bauchtasche, Kopfhörer, Schal, Tüte, Uhr; Polizei und Zoll mit Abzeichen,
  Schulterklappen, Gürtel und Funkgerät, **ohne Waffen** (Frage 16) (`people/details.ts`, Test `details.test.ts`).
- [x] Bogen mit Packer (MaxRects, `people/sheet.ts`, Test `sheet.test.ts`): im Schnitt zu 25 %, höchstens zu 34 % belegt;
  im Mittel 390 Dreiecke je Figur, höchstens 564 (`people/figure.test.ts`).
- [x] Labor: Ansicht „Vielfalt“ mit 20 erfundenen Figuren in vier Gruppen (`lab/gallery.ts`, Test `gallery.test.ts`;
  `&gruppe=1..4`, `&rueck=1`, `&blick=0`), neue Bilder 32 bis 39 in `docs/3d/stil/`; die Bilder 12 bis 23 sind mit dem neuen
  Code neu gerechnet.
- [x] Entscheidung „Figuren aus dem Code“ in `docs/3d/konzept.md`, `CLAUDE.md` und `src/game3d/README.md` festgehalten.

### Vierte Runde (Antworten des Spielers vom 12.12.2026)

Antworten: zuerst Kunden, Dealer und Läufer; Vorbild Schedule 1, aber dunkler (mehr Kölner Street, Regen, dunkler Abend,
Gasse, nicht pixeliger); Gesichter zeigen Stimmung; es regnet nur manchmal.

- [x] Stimmung im Gesicht: fünf Ausdrücke (`Mood`), je vier Bilder, `Figure.setMood`, Labor `&stimmung=` und Auswahl im Bedienfeld, Tests.
- [x] Rollen: Gruppe 5 der Vielfalt mit zwei Kunden, zwei Dealern und einem Läufer, je mit eigener Stimmung.
- [x] Regen nur manchmal: `world/weather.ts` (fester Plan, getestet), Labor `&regen=auto` als Standard.
- [ ] Offen: kantig oder leicht abgeschrägt (Vorbild Schedule 1) und Pixelgröße; weicher Übergang zwischen trocken und Regen.

## Fertig, wenn

- Der Spieler an Bildern und im Browser entscheiden kann: Stimmung bei Nacht und Tag, Pixelgröße, Figuren aus dem Code
  oder aus dem Paket (Figuren: am 12.12.2026 entschieden, Code).
- `npm run check` und `npm run build` grün sind und das 2D-Spiel unverändert läuft.

## Ergebnis

Die Vorschläge zu Stimmung und Pixelgröße stehen mit Bildern in `docs/3d/konzept.md`, Abschnitt „Ergebnis des
Stil-Labors (zur Entscheidung)“, dazu der Abschnitt „Hände und Anzeige in der Ego-Sicht“. **Entschieden ist: Figuren aus
dem Code.** Entschieden in der vierten Runde: Rollen zuerst Kunden, Dealer, Läufer; Vorbild Schedule 1 nur dunkler; Gesichter zeigen
Stimmung; Regen nur manchmal. Offen für den Spieler: kantig oder leicht abgeschrägt, und die Pixelgröße („Offene
Punkte“ 9 in `docs/3d/konzept.md`).

## Danach

Die Entscheidungen aus dem Stil-Labor kommen in `docs/3d/konzept.md` (Tabelle „Eckpfeiler“). Dann beginnt der Fahrplan
dort mit „Kiez begehbar“.
