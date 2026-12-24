# Realistische Leute (Auftrag 68, Teil „figuren“)

Alle Leute auf der Karte bekommen einen echten Körper: 54 erfundene Personen, davon 29 Passanten, dazu Polizei, Rettungsdienst, Feuerwehr, Bauhof, Fahrer und
Ladenleute. Sie entstehen aus acht Grundmenschen, jede Person mit eigener Kopf- und Körperform, eigenem Haar und eigener Kleidung. Schalter: Pausenmenü
„Vorzeige-Platz“ oder `-- --platz=0`; nur dieser Teil: `-- --platz=figuren`. Aus und Stufe „niedrig“ zeigen die alten Figuren; `check_platz` vergleicht Netz, Haut
und Material nach dem Ausziehen mit dem Stand davor.

| | |
| --- | --- |
| Zwölf Leute am Platz, neues Licht | ![Gruppe](bilder/leute_neues_licht.jpg) |
| Polizei, Rettung, Feuerwehr, Fahrerin | ![Uniformen](bilder/leute_uniformen.jpg) |
| Gesichter | ![neu](bilder/gesichter_neu.jpg) |
| Mimik: ruhig, Blinzeln, Lächeln, Ärger, Schreck, Reden | ![Mimik](bilder/leute_mimik.jpg) |
| Alle Rollen | ![alle](bilder/leute_alle.jpg) |
| Oben alt, unten neu (Stand Runde 1) | ![Platz](bilder/leute_platz.jpg) |
| Gesichter alt | ![alt](bilder/gesichter_alt.jpg) |
| Wunden am neuen Körper | ![Wunden](bilder/leute_wunden.jpg) |

## Aufbau

- **Bauen:** `tools/build_people_echt.py` (Teile in `tools/platz_leute/`: `leute.py` wer und was er trägt, `mh.py` Körper aus MakeHuman-Daten auf unser
  Skelett, `haut.py` Bilder, `haar.py` Haar und Bart, `zeug.py` Mützen, Westen, Schürzen, Taschen, `netz.py` Lagen, Stufen, Ausgabe), dann `tools/build_people_echt.gd`,
  `build_people_echt.py --packen` (je Person eine Datei `<name>.netz` mit allen Stufen) und **immer** `tools/build_hit_hulls.gd -- --leute` (Trefferhüllen `assets/platz/leute/huellen.bin`). Die Vorlagen liegen nicht im Repo, die Ordner stehen im Kopf des Skripts.
- **Im Spiel:** `scripts/platz/figuren.gd` schaltet, `scripts/platz/figuren/leute_modell.gd` zieht um. Jede Figur zieht sich beim Betreten der Welt selbst um
  (`LeuteModell.sync`), das Alte liegt solange als Marke `leute_alt` an den Netzen. Skelett, Bewegungen und Körperphysik sind dieselben.
- **Wer bin ich:** `role_of(look)` liest die Rolle aus dem alten Aussehen (Uniform, Schürze, Kittel …), `id_of` nimmt daraus eine Person. Kunden und Personal
  stehen fest. Passanten bekommen, wer rund um die Kamera gerade am seltensten herumläuft, erst mit passendem Alter und Hautton, sonst irgendwen vom selben
  Geschlecht. Treffen sich trotzdem zwei Gleiche, zieht einer um, solange ihn niemand sieht (`figuren.gd`, `TWINS_*`). In 200 ausgelosten Zwölfergruppen
  kam kein Zwilling vor.
- **Neue Person:** eine Zeile in `leute.py` (Mensch, Kleidung, Zubehör, Kopfform) und eine in `leute_daten.gd` (Rolle, Farben), dann bauen.
- **Farben:** Stoffe übernehmen die alte Farbe, gedämpft (`MUTE`); blaues, grünes und pinkes Haar gibt es hier nicht.
- **Uniformen** sind erfunden: Aufschrift ja, Wappen, Stern oder Landesabzeichen nein. Was die alte Figur als Extra trägt (Schrift, Schutzweste, Namensschild), trägt
  die Marke `leute_deckt` und verschwindet, solange das neue Netz es selbst hat.
- **Mimik:** 15 Verschiebungen je Punkt (Blinzeln, Blick, Lider, Mund, Brauen), gesteuert von `leute_mimik.gd`: Lidschlag, Blickwechsel, Lippen beim Reden, Ärger, Angst.
- **Trefferflächen** gelten für Haut und Kleidung. Haar, Hutkrempe, Schal und Rucksack fangen keine Kugel ab.
- **Stufen:** drei Netze und ein eigenes für den Schatten: rund 53.000, 17.000, 4.500 und 16.000 Dreiecke. Keine Übergangszonen: darin wäre eine frisch umgezogene
  Figur unsichtbar. Das Ende der fernen Stufe gehört dem Streamer.
- **Handy:** `LeuteHandy` hält es in der Handfläche, die alte Haltung legte es auf die Faust.

## Prüfen und ansehen

- `check_platz` (mit diesem Teil), dazu jede Figurenprüfung mit den neuen Leuten: `-- --leute`, etwa `check_body_hits`, `check_gore`, `check_steps`, `check_koerper`.
  Zwei Meldungen sind dabei erwartet: `check_figures` „Sichtweiten der Stufen“ (hier gelten eigene Abstände) und `check_knife` „das Messer geht mit dem Körper mit“ (die
  Figur liegt dort schon, die Prüfung verschiebt nur den Knoten).
- Bilder ohne Stadt: `tools/shot_leute.gd` (`--wer=m1_1,f1_1 --blick=gesicht|gang|huefte|handy …`), im Spiel alt gegen neu: `tools/shot_leute_stadt.gd`.

## Zahlen (derselbe Blick mit neun Leuten, 960 × 540, „hoch“, Mittag)

| | alt | Runde 1 | jetzt |
| --- | --- | --- | --- |
| Dreiecke im Bild | 1,17 Mio. | 2,13 Mio. | 1,56 Mio. |
| Zeichenaufrufe | 1408 | 1770 | 1649 |

Zwölf Leute: 1,75 Mio. Dreiecke, 1683 Aufrufe. Im Grafikspeicher kommen 196 MB Bilder und 262 MB Netze dazu (alle 54 Personen liegen bereit, unterwegs lädt nichts nach), im
Repo sind es 79 MB. Laden einmal beim Start: 0,9 s auf diesem Rechner. **Eine Bildrate ist nicht gemessen**, das ging nur mit einem Software-Treiber.

HAENGER

## Was noch nach Spiel aussieht

- Haar besteht aus Strähnen-Karten: Von ganz nah sieht man bei mittellangem Haar einzelne Büschel, helles und graues Haar wirkt im Sonnenlicht zu hell.
- Dunkle Haut glänzt etwas zu stark, Grübchen und Falten bewegen sich bei der Mimik nicht mit.
- Kapuze, Schürze und Kittel sind steif, Stoff schwingt nicht. Eine Jeans hat eine gestickte Blume aus der Vorlage.
- Uniform und Personal haben wenige Gesichter (Polizei sechs, Rettung, Feuerwehr, Bauhof, Fahrer je zwei): Dort kommen Doppelte vor.
- Schirme und einige Gesten waren für die alten Hände gemacht, der Schirmstock liegt (wie vorher) nicht in der Hand.
- Nur Standbilder und Bildfolgen gesehen, nie flüssig in Bewegung.
