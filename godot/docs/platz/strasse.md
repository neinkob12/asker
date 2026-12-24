# Vorzeige-Platz: Straße und Häuser

Auftrag 68, Teil D. Gilt nur im Kreis um den Platz (`PlatzLook`, 95 m und 25 m Übergang), nur auf „mittel“ und „hoch“. Aus heißt: genau das alte Bild,
hin und her ohne Neustart. Teildatei `scripts/platz/strasse.gd` (Liste `PIECES`), Stücke unter `scripts/platz/strasse/`, Shader unter `shaders/platz/`,
Bilder unter `assets/platz/strasse/`, Bauskripte unter `tools/platz/`.

## Was es gibt

| Stück | Wo | Wie |
|---|---|---|
| Ladenfronten | `fronten.gd`, `build_fronten.py` | 90 Fronten mit denselben Läden, Namen, Maßen, Türen und Fenstern wie bisher, aber mit Profilen, Fasen, Sockel, Klinker, Buchstaben mit Tiefe, Leuchtkästen, Markisen mit Falten |
| Schaufenster | `schaufenster.gdshader`, `build_auslagen.py`, `ladenszene.py` | 16 Ladenräume in Cycles gerechnet (Farbe und Tiefe); der Shader läuft durch Auslage und Raum, beim Vorbeigehen verschiebt sich alles richtig |
| Spiegelbild | `spiegel.gdshaderinc`, `build_rundum.py` | Je ein Rundbild vom Platz und aus der Severinstraße, Tag und Nacht, in Schaufenstern und Wohnungsfenstern |
| Boden | `boden.gdshaderinc` (in `ground.gdshaderinc`), `build_materialien.py`, `build_spuren.py` | 2K-Karten mit Höhe: Asphalt mit Rissen und Flicken, Pflaster und Platten mit Fugen; Rollspuren, Öl, Bremsspuren, Dreck an Hauswänden |
| Hauswände | `wand.gdshaderinc` (in `fassade`, `fassade_teil`) | Putz und Klinker in 2K, Haarrisse, ausgebesserte Stellen, Rußfahnen, feuchter Sockel, Ruß und Moos auf Gesimsen |
| Torburg | `stone.gdshader` | Bruchstein mit Tiefe, Regenläufe, Moos |
| Rollgitter, Auslagen | `shop_front.gdshader` (`platz_teil`) | Alte Netze, neue Oberfläche: Blechlamellen, Griffspuren, Dreck unten |
| Straßenmöbel | `prop.gdshader` | Regenläufe, abgeplatzter Lack mit Rost, Kratzer; alles gerechnet, keine neuen Netze |
| Hauskanten | `kante.gdshaderinc`, `build_kanten.py`, `fassaden.gd` | Ecken, Gesimse, Laibungen und Bauteile haben am Platz eine gerundete Normale, hellen Abrieb und Schmutz an der Kante. Jede Ecke trägt den Abstand zu ihren Kanten (`CUSTOM0`), Hausecken stehen je Wand in der Karte `ecken`; die Form selbst bleibt |
| Brandwände | `wand.gdshaderinc` (`platz_brandwand`), `waende.gd`, `wandbild.gdshader`, `build_waende.py` | Abdruck des alten Nachbarhauses, abgeplatzter Putz mit Ziegeln, Flicken, Wasserläufe, Algen; dazu Fallrohre, Kabel, Lüfter, Klimageräte, Efeu und vier verblasste, erfundene Wandwerbungen dort, wo man sie vom Gehweg sieht |
| Möbel, Auslagen | `moebel.gd`, `moebel.gdshader`, `build_moebel.py` | Tafeln, Wühltische, Socken- und Kleiderständer, Zeitungen, Obstkisten, Blumen, Tische und Stühle mit neuer Form; Lage, Kollision und Umfallen bleiben die alten |
| Poller, Bügel, Bänke, Hütchen | `fest.gd`, `build_moebel.py` (`fest_*`) | Neue Form in den alten Maßen: Gusspoller mit Kehlen und Knauf, gebogener Bügel mit Schweißnaht, Gussbank mit Latten, durchgehend gebogene Bänke unter den Platanen, Leitkegel mit Reflexfolie. Knick, Abriss und Stumpf entstehen aus dem neuen Netz |
| Kleinkram | `kleinkram.gd`, `build_kleinkram.py` | Laub unter Bäumen und an Kanten, Unkraut an Wänden, Kippen, Papier, Aufkleber an Masten, Pappplakate an Laternen, Schmierereien am Sockel, Drahtseile über schmalen Straßen. Ohne Kollision, nicht im Wegenetz |

## Regeln

- **Der echte Raum gewinnt.** Steht der begehbare Laden und ist der Spieler näher als 9 m (oder geht die Tür auf), blendet das gerechnete Bild in 0,7 s
  in den echten Raum über (`NEAR_ROOM`, `FADE_TIME`). Die Auslage dicht am Glas bleibt.
- **Die alten Fronten verschwinden im Shader** (`front_weg.gdshaderinc`): Eine Karte (`fronten_nr.png`) sagt, zu welcher Front ein Punkt gehört. Auslagen auf
  dem Gehweg, Schirme, Rollgitter, Tische und die Kollision bleiben die alten. Wer Fronten ändert, baut `build_fronten.py` neu.
- **Reihenfolge nach einem Neubau der Welt:** `build_fronten.py`, `build_spuren.py`, `build_kleinkram.py`, `build_kanten.py`, `build_waende.py`, danach
  `--import`. Nach `build_facades.py` genügen `build_kanten.py` und `build_waende.py`.
- **Netze legt der Hauptfaden an** (`PlatzFronten.step`, höchstens 3 ms je Bild und Stück), der Auftrag im Hintergrund liest nur die Datei. Vorher
  konnte das Spiel beim Start mit vier Kernen für immer stehen bleiben: Der Auftrag wartete auf den Hauptfaden, der gerade selbst auf Shader wartete.
- **Eine Ecke, die ein Shader ausblendet, bekommt keine Zahl (NaN) statt einer Lage weit weg.** Bleibt eine Ecke des Dreiecks stehen, spannt es
  sich sonst als schwarze Bahn quer durchs Bild (war bei elf Markisen so).
- **Was abbricht, trägt sein Kartenfeld im Alpha der Eckfarbe** (Netze `fest_*`, `moebel.gdshader`): `WreckMesh` behält beim Zerschneiden nur Lage, Normale, UV und
  Farbe. `PlatzFest` tauscht das Netz im MultiMesh der Welt, `ObstaclePoles` liest es dort und merkt sich die Teile unter eigenem Schlüssel (Marke `platz` am Netz). Die
  Bruchstücke rechnet ein Auftrag im Hintergrund, im Hauptfaden dauerte die Bank rund 0,2 s. Maße nie ändern: Kollision und Fall kommen aus dem Kasten des Netzes, `check_platz` vergleicht ihn.
- **Helligkeit von Putz vor dem Schmutz begrenzen** (`platz_wand`): Eine Grenze danach bügelte Flecken und Fahnen auf hellen Wänden wieder weg.
- Rundbilder neu aufnehmen: 24 quadratische Bilder mit 90° (Orte im Kopf von `build_rundum.py`), dann das Skript, dann `--import`. Nötig nach großen Änderungen an Licht, Häusern, Bäumen.
- `build_moebel.py` und `build_waende.py` brauchen `bpy` und einen Ordner mit den Poly-Haven-Modellen (`--cache=`).
- Pflasterfugen kommen aus dem vierten Kanal von `mat_flaeche` (`stones()` in `build_materialien.py`): Fugenmaske und Ton je Stein, damit sie auch in den
  kleinen Mipmaps dunkel bleiben.
- Eine neue Raumart: Szene in `build_auslagen.py`, Eintrag in `ROOMS` und `ROOM_OF` (`build_fronten.py`), Reihenfolge gleich halten.
- Materialfelder heißen `P_*` in `strasse_mat.gdshaderinc` und stehen in derselben Reihenfolge in `build_materialien.py`.
- `build_auslagen.py` braucht das Python-Paket `bpy` und rund vier Minuten je Raum; `--nur=<art>` rechnet einen, `--packen` baut nur die Bilder.
- **Shader immer auch mit Bild prüfen.** Die Prüfungen ohne Bildschirm übersetzen keine Shader: Ein fehlendes `#include` fiel nur im gerenderten Lauf auf.
- Helle Flächen sind gedeckelt (Putz gestaucht auf 0,54, Stuck und Fronten 0,65), weil das neue Licht (Teil A) sie sonst ausbrennt.

## Vorher und nachher

Oben der alte Stand, unten der neue zusammen mit dem Licht aus Teil A (`claude/f68-licht`, Stand 55ff876). Der Sprung kommt also aus beiden Teilen.

![Severinstraße am Tag](bilder/strasse_severin_tag.jpg)
![Platz am Tag](bilder/strasse_platz_tag.jpg)
![Severinstraße, oben Nacht, unten Abend](bilder/strasse_severin_abend.jpg)
![Platz in der Nacht](bilder/strasse_platz_nacht.jpg)

Zweite Runde. Auslagen, oben vorher, unten nachher; darunter Giebel mit alter Werbung und die Severinstraße von Süden (nur neu):

![Auslagen vorher und nachher](bilder/strasse_auslagen.jpg)
![Giebel und Severinstraße](bilder/strasse_runde2.jpg)

Stuck, Fensterrahmen und Gesimse mit weichen Kanten:

![Severinstraße, weiche Kanten](bilder/strasse_runde2_kanten.jpg)

Scheiben von nah (Tag) und die Zeile am Abend, beide neu:

![Scheiben und Abend](bilder/strasse_scheiben.jpg)

Dritte Runde, alles neu: Bank unter der Platane, Poller am Tor, Platz bei Nacht:

![Bänke, Poller, Nacht](bilder/strasse_runde3.jpg)

## Zahlen

Im eigenen Zweig ohne Teil A gemessen, gleicher Blick, einmal mit `platz 0` und einmal mit dem neuen Bild (Software-Grafikkarte, 960 x 540):

| Blick | Dreiecke aus | Dreiecke an | Aufrufe aus | Aufrufe an |
|---|---|---|---|---|
| Platz zur Torburg, 13 Uhr | 1,10 Mio. | 1,68 Mio. | 1704 | 1801 |
| Severinstraße, 13 Uhr | 1,30 Mio. | 1,73 Mio. | 1295 | 1350 |

Texturspeicher: 347 MB vor diesem Teil, 554 MB danach. Ist das neue Bild einmal geladen, bleibt der Speicher auch nach dem Ausschalten belegt.
Neue Dateien: rund 52 MB, die größte 24 MB. Zusammen mit dem Licht aus Teil A (Stand b5d5b7d2) sind es
880 MB, am Platz 1,64 Mio. Dreiecke, in der Severinstraße 1,80 Mio.

Zweite Runde, mit Licht, Bäumen und Autos (Stand 02c9e88b plus diese Änderungen). „Ohne“ heißt: neue Möbel und Wanddinge ausgeblendet:

| Blick, 13 Uhr | Dreiecke | ohne | Aufrufe | ohne |
|---|---|---|---|---|
| Platz zur Torburg | 3,06 Mio. | 2,87 Mio. | 2360 | 2062 |
| Severinstraße | 1,69 Mio. | 1,66 Mio. | 1498 | 1463 |

Texturspeicher in beiden 1034 MB, für alle Teile zusammen. Neue Dateien dieses Teils jetzt rund 65 MB. Möbel und Wanddinge haben Detailstufen, die ein Auftrag im
Hintergrund rechnet (`PlatzMoebel._read`); Stühle und Tische sind Pakete von 12 m, ab 20 m mit einfacher Form.

Dritte Runde, nur System `platz`, 13 Uhr, neue Poller, Bügel, Bänke und Hütchen gegen die alten im selben Lauf:

| Blick | Dreiecke neu | alt | Aufrufe neu | alt |
|---|---|---|---|---|
| Platz zur Torburg | 2,66 Mio. | 2,64 Mio. | 1875 | 1884 |
| Poller am Tor | 1,64 Mio. | 1,66 Mio. | 1625 | 1648 |

Texturspeicher aller Teile zusammen 1156 MB.

**Kantennetze** (`platz_kanten.bin`): Die Dreiecke müssen wie in Godot gewickelt sein (glTF ist andersherum) und Normalen tragen, sonst sieht man Gesimse von
innen, auch im alten Bild. Die Flächen eines Netzes erst ersetzen, wenn alle ihr Material haben. `check_platz` prüft beides (`Fassaden.edges_ok`).

## Was noch nach Spiel aussieht

- Die Umrisse der Häuser sind weiter gerade Linien: Die weichen Kanten sind nur Licht und Farbe, keine echte Fase.
- Laternen, Mülleimer und Briefkästen haben nur eine neue Oberfläche, die Formen sind die alten. Der Efeu besteht aus Karten, von der Seite sieht man das.
- Sockel und glatte Straßenfassaden ohne Fenster bleiben schlicht; die neuen Spuren gibt es nur an Hof- und Brandwänden.
- Die Ware in den Schaufenstern ist aus einfachen Modellen gerechnet; bei Mode und Schuhen sieht man das von nah.
- Im Rundbild der Spiegelung stehen weder Autos noch Bahn: Es ist ohne Verkehr aufgenommen. Scheiben spiegeln immer dieses feste Bild, nie Leute, die vorbeigehen.
- An den Kanten der runden Tortürme ist der Schatten leicht als Naht zu sehen.

## Ungeprüft

- Bildrate: nie gemessen, es gab nur eine Software-Grafikkarte. Der Schaufenster-Shader geht je Bildpunkt viele Schritte durch das Tiefenbild
  und ist der teuerste neue Shader.
- Bewegung: nur Standbilder gesehen. Ob beim Gehen etwas flimmert oder das Überblenden in den echten Raum auffällt, ist offen.
- Runde zwei und drei sind am Tag und in der Nacht angesehen, nicht bei Regen. Geknickte und abgerissene Poller, Bügel und Bänke sind im Prüfraum
  gesehen, nicht in der Stadt; platte Hütchen gar nicht. Umfallende neue Ständer und Tische
  sind geprüft (`check_front_things`), aber nie im Bild gesehen.
- Ein Absturz in der Software-Grafikkarte (Lavapipe, beim Übersetzen eines Shaders) trat dreimal auf, sonst in keinem Lauf.
- „Aus“ gegen den Stand ohne die neuen Netze verglichen (Severinstraße, Tag): 0,09 % der Bildpunkte weichen sichtbar ab. Der Blick auf den Platz ist nicht so verglichen; Leute, Laub, Dunst und gestreamte Laden-Räume
  wechseln von Lauf zu Lauf.
