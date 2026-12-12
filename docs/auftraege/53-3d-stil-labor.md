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

Ein eigener Einstieg neben dem 2D-Spiel (`3d/index.html`, Code unter `src/game3d/`). Das 2D-Spiel wird nicht berührt.

- [ ] Kiez-Daten: `src/game3d/tools/build-kiez.py` holt Gebäude-Grundrisse, Straßen, Grün und Bäume aus Overture Maps
  für einen Ausschnitt (erster Kiez: Chlodwigplatz, 440 × 440 m) nach `src/game3d/world/data/`.
- [ ] Pixel-Texturen im Code (Asphalt, Gehweg, Pflaster, Klinker, Putz, Fenster, Rollläden, Schilder), ein Atlas mit
  Leucht-Textur für die Nacht, Pixelgröße umschaltbar.
- [ ] Welt aus den Daten: Fahrbahnen, Gehwege mit Bordstein, Häuser mit Erdgeschoss (Läden, Hauseingänge) und
  Geschossen, Dächer, Severinstorburg als Wahrzeichen von Hand, Laternen, Bäume, Kleinkram.
- [ ] Licht und Stimmung: Nacht, Dämmerung, Tag; Nebel, Laternen in Bernstein, Neon, nasser Asphalt, Regen.
- [ ] Figuren zum Vergleich: im Code gebaut (aus dem Look-System) und aus einem freien Paket, beide stehend und gehend.
- [ ] Durchlaufen in Ego-Sicht (WASD, Maus, Sprint, Kollision mit den Grundrissen), Anzeige für Bilder pro Sekunde,
  Draw Calls und Dreiecke.
- [ ] Bilder nach `docs/3d/stil/` (`npm run screenshot:3d`).

## Fertig, wenn

- Der Spieler an Bildern und im Browser entscheiden kann: Stimmung bei Nacht und Tag, Pixelgröße, Figuren aus dem Code
  oder aus dem Paket.
- `npm run check` und `npm run build` grün sind und das 2D-Spiel unverändert läuft.

## Danach

Die Entscheidungen aus dem Stil-Labor kommen in `docs/3d/konzept.md`. Dann beginnt der Fahrplan dort mit „Kiez
begehbar“.
