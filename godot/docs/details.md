# Details: Scheiben, Hydranten, Strom, Himmel (Auftrag 67)

System `details` (`scripts/details/`), in `SYSTEMS` vor `saves`. Es besteht aus Teilen, jeder mit eigener Datei und Kurzname in
`DetailsBalance.PARTS`: **Ein neuer Teil ist eine Zeile dort und eine Datei daneben.** Ein Teil darf fehlen; er kann `setup(sys)`, `tick(delta)`,
`clear()`, `cheats(add, place)`, `save()` und `load_state(d)` haben. `DetailsSystem.level()` sagt die Grafikstufe (1 hoch, 2 mittel, 3 niedrig),
`cost` und `peak` messen jeden Teil in µs. Abschalten: `-- --details=0` oder nur einzelne mit `-- --details=glass,street`.

## Scheiben (`panes.gd`, Kurzname `glass`)

Schaufenster (Bild und echter Ladenraum) und die Fenster der Häuser gehen kaputt. Es gibt dafür **keine neuen Netze**: `panes.gd` rechnet aus
den Daten der Ladenfronten und der Wandtafel, wo eine Scheibe sitzt, und schreibt die höchstens 32 nächsten kaputten in die Shader, die das Glas
ohnehin zeichnen (`shaders/bruch.gdshaderinc` in `shop_glass`, `shop_front`, `fassade`).

- Wer etwas gegen Glas wirft, schießt oder schlägt, schickt das Ereignis `glass_hit {pos, dir, source, claimed}`. `source` ist eine Zeile in
  `GlassBalance.SOURCES` (Schuss, Schrot, Wurf, Schlag, Stich, Auto, Explosion) mit der Chance, dass die Scheibe gleich ganz fällt.
  `claimed` ist danach `true`, wenn eine Scheibe getroffen wurde (dann setzt der Schuss kein eigenes Loch).
- Erst Loch mit Rissen, beim nächsten Treffer oder bei Wucht fällt sie heraus: Splitter fliegen (`glass_bits.gd`), Scherben bleiben liegen,
  im Rahmen stehen Zacken. Durch ein Loch geht der nächste Schuss durch, der Körper der echten Ladenscheibe verschwindet.
- Läden haben eine Alarmanlage: Ton und Blinklicht, Ereignis `alarm` und Straftat `vandalism` (`WantedBalance.CRIMES`).
- Nach drei Stunden sind Platten davor, am nächsten Morgen um sieben ist repariert, beides nur, wenn man nicht danebensteht.

**Der Shader rollt seine Schleifen absichtlich nicht aus** (`bruch_drei`): Mit festen Zahlen brauchte allein die Hausfassade Minuten zum Bauen.

## Hydrant und Strom (`street_power.gd`, Kurzname `street`)

- Hydranten stehen seitdem in `ObstaclesBalance.BREAK` und reißen ab 27 km/h ab. Aus `pole_broken` wird eine Fontäne (`fountain.gd`): Das Wasser
  rechnet `fontaene.gdshader` allein, dazu eine Lache mit Ringen (`lache.gdshader`), die wächst und trocknet. Der Strahl macht Autos leichter,
  wirft Kleines hoch, löscht Feuer (`fire_douse`) und wäscht (`player_washed`, `got_wet`). Nach 70 s dreht jemand den Schieber zu.
- Laternen lassen sich ausschießen (gerechnet wird der Abstand des Strahls zur Lampe, oben hat der Mast keinen Körper). Reißt eine ab, zuckt das
  Licht der nächsten fünf. Stößt ein Auto hart an einen Schaltkasten, sprüht er, und die Laternen im Umkreis gehen nacheinander aus.
  Das Dunkelschalten macht `ObstaclePoles.smash_lamp`; repariert wird wie bei Masten.

## Himmel

`sky_dome.gd` mit `himmel.gdshader`: eine eigene Kuppel mit ziehenden Wolken, Sonnenscheibe (steht dort, wo das Licht herkommt), Mond mit Phase
und Sternen. Bewölkung kommt vom Wetter, bei schönem Wetter wechselt sie von Tag zu Tag (`fair_cover`). Sonnenauf- und -untergang färben die
Wolken von unten. Unter der Erde ist die Kuppel aus. Eigene Kuppel statt Himmelsmaterial, weil sonst jede Wolkenbewegung die Spiegelungen der
ganzen Stadt neu rechnen ließe.

## Luft

`air.gd`, Werte in `air_balance.gd`: Atem und Auspuff bei Kälte (nachts, morgens und bei Regen), Dampf aus einem Teil der Gullys, Küchenabluft
über Lokalen, Laub und Papier hinter fahrenden Autos. **Eine neue Quelle ist eine Zeile in `PUFFS` und eine Stelle, die `puff` ruft.** Zwei
Ringpuffer, den Weg rechnet der Shader (`dampf.gdshader`, `laub.gdshader`); Dampf wird vom Licht der Laternen getroffen. `beams.gd` zeichnet
nachts die Lichtkegel vor den Scheinwerfern, in Regen und Nebel deutlicher.

Achtung beim Bauen solcher Shader: Wer Punkte im Vertex-Teil selbst in den Kameraraum rechnet, braucht `skip_vertex_transform`. Nur `POSITION` zu
setzen genügt nicht: Im Bild steht alles richtig, aber Licht und Abstand im Fragment-Teil rechnen mit falschen Orten.

## Autos im Regen

`car_screen.gd` kleidet jedes Automodell beim Laden ein: Es misst die Frontscheibe, tauscht die festen Wischer gegen zwei drehbare und setzt Glas
(`autoscheibe.gdshader`) und Kunststoff (`autoplastik.gdshader`). `car_weather.gd` schreibt Nässe und Regen als Werte für alle Shader, treibt die
Uhr der Wischer und führt je Auto in der Nähe zwei Werte: `schmutz` und `wischen`. Wischer laufen nur an fahrenden Autos und halten nur in der
Ruhelage an. Schmutz wächst mit den Kilometern (schneller auf nasser Straße), Regen und Wasser waschen ihn ab; geparkte Autos haben ihren festen
Stand aus dem Ort. Ein neues Automodell bekommt alles von selbst; `check_details --nur=autos` prüft, ob die Wischer gefunden wurden.
Regen, Schmutz und Wischerbogen stehen in
`nassglas.gdshaderinc` und gelten für die heile Scheibe (`autoscheibe`) wie für die mit Einschüssen und Leuten (`autoglas`); die Uhr der Wischer
ist der globale Wert `wischer_uhr`. Ansehen ohne Stadt: `tools/shot_wet_cars.gd`, mit Leuten `tools/shot_car_people.gd -- --regen=1 --tot=vorn`. Busse und Bahnen haben noch die festen Wischer.

## Stoff im Wind

`cloth.gd` hängt Fahnen und morgens Decken an Fenster, fest gewürfelt aus der Lage des Fensters. **Eine neue Art ist eine Zeile in `KINDS`.**

## Rhein

`river_life.gd`: Containerschiff und Ausflugsschiff (Daten in `SHIPS`) neben dem Frachter der Welt, mit Positionslichtern, Fensterlicht und
Kielwasser; Nebelbänke von halb vier bis zehn Uhr morgens und bei Nebelwetter. Schwimmen und Versinken stehen in `wasser.md`.

## Prüfen und ansehen

- `tools/check_details.gd -- --nur=glas,strom,luft,autos` (`--headless --fixed-fps 60`)
- `tools/shot_details.gd -- --aus=/abs/ordner --szene=laden|haus|fontaene|laterne|tuch|luft|autos|rhein --stunde=15 --wetter=rain` (mit Stadt, im Fenster)
- Testmenü, Gruppe „Details“.
