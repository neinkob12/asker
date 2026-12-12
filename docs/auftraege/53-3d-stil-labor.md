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

## Fertig, wenn

- Der Spieler an Bildern und im Browser entscheiden kann: Stimmung bei Nacht und Tag, Pixelgröße, Figuren aus dem Code
  oder aus dem Paket.
- `npm run check` und `npm run build` grün sind und das 2D-Spiel unverändert läuft.

## Ergebnis

Die Vorschläge zu Stimmung, Pixelgröße und Figuren stehen mit Bildern in `docs/3d/konzept.md`, Abschnitt „Ergebnis des
Stil-Labors (zur Entscheidung)“. Entscheiden muss der Spieler; offen ist außerdem die Ego-Sicht mit Händen und Anzeige,
die das Labor noch nicht zeigt.

## Danach

Die Entscheidungen aus dem Stil-Labor kommen in `docs/3d/konzept.md` (Tabelle „Eckpfeiler“). Dann beginnt der Fahrplan
dort mit „Kiez begehbar“.
