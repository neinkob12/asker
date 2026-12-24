# Realistische Leute (Auftrag 68, Teil „figuren“)

Alltagsleute auf der ganzen Karte bekommen einen echten Körper: acht erfundene Menschen (vier Männer, vier Frauen, Mitte zwanzig bis etwa siebzig,
helle, mittlere und dunkle Haut), je zwei Kleidungen. Schalter: Pausenmenü „Vorzeige-Platz“ oder `-- --platz=0`; nur dieser Teil: `-- --platz=figuren`.
Aus und Stufe „niedrig“ zeigen die alten Figuren; `check_platz` vergleicht Netz, Haut und Material nach dem Ausziehen mit dem Stand davor.

| | |
| --- | --- |
| Am Platz, oben alt, unten neu | ![Platz](bilder/leute_platz.jpg) |
| Neu, mit dem Licht aus `claude/f68-licht` | ![Licht](bilder/leute_neues_licht.jpg) |
| Abend und Regen, oben alt, unten neu | ![Regen](bilder/leute_regen.jpg) |
| Gesichter alt | ![alt](bilder/gesichter_alt.jpg) |
| Gesichter neu (andere Personen) | ![neu](bilder/gesichter_neu.jpg) |
| Alle sechzehn | ![alle](bilder/leute_alle.jpg) |
| Wunden am neuen Körper | ![Wunden](bilder/leute_wunden.jpg) |

## Aufbau

- **Bauen:** `tools/build_people_echt.py` (Teile in `tools/platz_leute/`: `leute.py` wer und was er trägt, `mh.py` Körper aus MakeHuman-Daten auf unser
  Skelett, `haut.py` Bilder, `haar.py` Haar und Bart, `netz.py` Lagen, Stufen, Ausgabe), dann `tools/build_people_echt.gd` (macht `.res`), `--import` und
  **immer** `tools/build_hit_hulls.gd -- --leute` (Trefferhüllen `assets/platz/leute/huellen.bin`). Die Vorlagen liegen nicht im Repo, die Ordner stehen im Kopf des Skripts.
- **Im Spiel:** `scripts/platz/figuren.gd` schaltet, `scripts/platz/figuren/leute_modell.gd` zieht um. Jede Figur zieht sich beim Betreten der Welt selbst um
  (`LeuteModell.sync`), das Alte liegt solange als Marke `leute_alt` an den Netzen. Skelett, Bewegungen und Körperphysik sind dieselben.
- **Wer bin ich:** `id_of(look)` nimmt nach Geschlecht, Alter und Hautton den nächsten Menschen, fest aus dem Aussehen. Haar und Stoffe übernehmen die alte
  Farbe, gedämpft (`MUTE`); blaues, grünes und pinkes Haar gibt es hier nicht.
- **Wer nicht:** Alles mit Uniform, Schürze oder Warnweste (Polizei, Rettung, Verkäufer) bleibt alt. Hüte, Taschen, Brillen und Schals der alten Figur fehlen am neuen Körper.
- **Stufen:** drei Netze je Person, rund 60.000, 17.000 und 3.000 Dreiecke. „hoch“ wechselt bei 5 und 18 m, „mittel“ bei 2,5 und 9 m (`RANGES`). Keine Übergangszonen:
  darin wäre eine frisch umgezogene Figur unsichtbar. Das Ende der fernen Stufe gehört dem Streamer.
- **Handy:** `LeuteHandy` hält es in der Handfläche, die alte Haltung legte es auf die Faust.

## Prüfen und ansehen

- `check_platz` (mit diesem Teil), dazu jede Figurenprüfung mit den neuen Leuten: `-- --leute`, etwa `check_body_hits`, `check_gore`, `check_steps`, `check_koerper`.
  Zwei Meldungen sind dabei erwartet: `check_figures` „Sichtweiten der Stufen“ (hier gelten eigene Abstände) und `check_knife` „das Messer geht mit dem Körper mit“ (die
  Figur liegt dort schon, die Prüfung verschiebt nur den Knoten).
- Bilder ohne Stadt: `tools/shot_leute.gd` (`--wer=m1_1,f1_1 --blick=gesicht|gang|huefte|handy …`), im Spiel alt gegen neu: `tools/shot_leute_stadt.gd`.

## Zahlen (derselbe Blick mit neun Leuten, 960 × 540, „hoch“, Mittag)

| | alt | neu |
| --- | --- | --- |
| Dreiecke im Bild | 1,14 Mio. | 2,13 Mio. |
| Zeichenaufrufe | 1406 | 1770 |

Bilder der Leute im Grafikspeicher: rund 157 MB (verpackt, mit Stufen), Netze 35 MB, im Repo 56 MB. Laden einmal beim Start: rund 0,2 s ohne Grafikkarte
gemessen. **Eine Bildrate ist nicht gemessen**, das ging nur mit einem Software-Treiber.

## Was noch nach Spiel aussieht

- Haar: Scheitel etwas breit, langes Haar steht wie eine Perücke, schwarzes Haar und der schwarze Vollbart sind zu dunkel und klumpig.
- Haut ist sehr glatt, die Gesichter zeigen keine Regung; der Mund bewegt sich nicht. Blinzeln gibt es.
- Nur acht Gesichter: In einer Menge sieht man dieselben wieder.
- Kapuze und Mantel sind steif, Stoff schwingt nicht. Hosen im Schritt teils kantig, eine Jeans hat eine gestickte Blume aus der Vorlage.
- Neue Leute neben alten Uniformen: Der Unterschied fällt auf.
- Schirme und einige Gesten waren für die alten Hände gemacht, der Schirmstock liegt (wie vorher) nicht in der Hand.
- Nur Standbilder und Bildfolgen gesehen, nie flüssig in Bewegung.
