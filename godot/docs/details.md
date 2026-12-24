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

## Prüfen und ansehen

- `tools/check_details.gd -- --nur=glas,strom` (`--headless --fixed-fps 60`)
- `tools/shot_details.gd -- --aus=/abs/ordner --szene=laden|haus|nacht|fontaene|laterne --stunde=15` (mit Stadt, im Fenster)
- Testmenü, Gruppe „Details“.
