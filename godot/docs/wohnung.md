# Die eigene Wohnung (Auftrag 56, Strang `wohnung`)

Der Spieler hat von Anfang an eine Wohnung in der Elsaßstraße: Altbau mit Erker und Laden an der Straße, blaues Tor, gelbe Durchfahrt,
Hinterhof zwischen Ziegelhäusern, Treppenhaus hinten links, darin im Erdgeschoss rechts die Wohnung (Zimmer, Küche, Bad). Seit dem 23.12.2026
ist der ganze Block nach einem Video des Spielers gebaut. Man läuft hinein, es gibt kein Ladebild und keinen Teleport. Das Video ist nur
Vorlage: Personen, Namen, Nummern und Ladenname daraus stehen nirgends, der Laden im Vorderhaus ist erfunden.
Die Hausnummer ist erfunden und steht nur in `HomeBalance.HOUSE_NUMBER`.

## Dateien

| Datei | Inhalt |
| --- | --- |
| `scripts/home/home_system.gd` | System `home`: Laden nach Bedarf, Türen und Tor, alles Benutzbare, Schlafen, Spielstart, Autos im Hof, Spielstand, Testmenü |
| `scripts/home/home_balance.gd` | alle Stellwerte (Maße, Abstände, Schlaf, Kleidung, Lager) |
| `scripts/home/home_builder.gd` | Tor, Körper und Türen (`outside`, steht immer), Hülle der Räume (`shell`, `trim`, `windows`) |
| `scripts/home/home_block.gd`, `shaders/home_block.gdshader`, `data/home_block.bin` | der Häuserblock (Vorderhaus, Hof, Räder, Garagen), gebaut mit `tools/build_home_block.py` |
| `scripts/home/home_rooms.gd` | Einrichtung; `SPOTS` = benutzbare Dinge mit Größe und Ort |
| `scripts/home/home_shell.gd`, `shaders/home_surface.gdshader` | Wände, Böden, Decken mit Mustern (Schachbrett, Dielen, Fliesen, Ölsockel, Pflaster) in einem Netz |
| `scripts/home/home_door.gd`, `home_spot.gd` | Drehtür, benutzbares Ding |
| `scripts/home/home_nav.gd` | Wegenetz von Hof und Wohnung mit Übergang durchs Tor |
| `scripts/home/home_pc.gd`, `home_audio.gd` | Computer-Fenster, Klänge |
| `tools/home_yard.py` | der Teil im Weltbau: Baulücke, Einfahrt, Öffnungen in der Hofwand |
| `tools/build_home_audio.py` | baut die Klänge in `assets/audio/home` |
| `tools/check_home.gd`, `perf_home.gd`, `shot_home.gd` | Prüfung (`--nur=weg,tuer,auto,…`), Messung, Bilder im Spiel |
| `tools/shot_block.gd` | Bilder von Block und Wohnung ohne Stadt (schnell) |

## Maße

Alles rechnet in **lokalen Metern** des Hauses: Ursprung an der Hofecke, x am Haus entlang vom Tor weg, z in den Hof (Haus bei z < 0).
Die Lage schreibt `home_yard.clear` als `placement["home"]`. Das Tor liegt bei x −16,85, die Durchfahrt reicht bis x −5,6, der Hof bis
x 21, die Haustür liegt bei x 19,25; vom Tor läuft man rund 36 m. Räume stehen in `home_balance.gd`, Öffnungen in `home_yard.OPENINGS`, beides muss
zueinander passen.

**Alles im Hof trägt** (Auftrag 66): Das weiße Haus hinter den Tonnen hatte nur einen 35 cm tiefen Körper, vom Dach fiel man hindurch. Körper stehen in `HomeBuilder._solids`; wer am Hof baut,
lässt `tools/check_yard_solid.gd` laufen (sucht gezeichnete Flächen ohne Körper).

**Grundriss der Wohnung** (Angabe des Spielers nach seinem Video, im Uhrzeigersinn, wenn man zur Wohnungstür hereinkommt): gegenüber die
Schrankwand mit Spiegel und Kommode, rechts daneben die **Küchentür**, dann eine **Schräge mit dem Fenster zum Hof**, dann die Wand mit der
**Wohnungstür**, links neben ihr der **Schreibtisch**, dahinter in der Ecke das **Bett**, neben dem Bett wieder der Schrank. Küchentür und
Badtür liegen sich parallel gegenüber: in der Küche links die Zeile, rechts Kühlschrank, Fenster und Tisch, geradeaus das Bad. Von außen sind
Schräge und Küche ein Rücksprung in der Ecke des Hofs (`home_yard.WING`).

Die Wohnung ist in eigenen Maßen gezeichnet und steht um 90° gedreht im Haus: `HomeBalance.FLAT * punkt` rechnet um (auch für `SPOTS` und
`BOTTLES`), die Schräge hat ihre eigene Lage (`HomeBuilder.slant_frame`), die Küche innerhalb der Wohnung `HomeRooms.at_kitchen`. Zwischen offener Tür, Tisch und
Zeile bleiben überall mindestens 80 cm frei, sonst bleibt der Spieler (68 cm breit) hängen; `check_home --nur=weg` läuft alles ab.

## Weltbau

`build_world.py` rechnet weiter alle Häuser (gleiche Würfe, gleiche Nummern) und lässt die Hausteile aus `home_yard.BLOCK` erst beim Schreiben weg
(`home_yard.is_removed`, auch für `build_facades.py`); ihr Grundriss für Kollision und Karte wird um Durchfahrt, Hof und Wohnung beschnitten
(`footprint`). **Fehlt ein Hausteil in `BLOCK`, steht im Hof eine unsichtbare Wand.** `clear` räumt Einfahrt, Hof und die alte Front (Autos, Bäume,
Türen, Schilder), am Bordstein entsteht eine Absenkung. Kleinkram und Kritzeleien hält `FindsGround.closed` aus Einfahrt und Hof heraus. Nach
Änderungen gilt die Reihenfolge aus `karte.md`.

## Türen und Tor

- **E** an der Türe im Tor öffnet nur sie; **E** am breiten Flügel öffnet das ganze Tor.
- Im Auto öffnet ein Funköffner das Tor, wenn du langsam darauf zufährst (`GATE_AUTO_DIST`), und schließt es nach der Durchfahrt.
- Türen haben keine Kollision, solange sie schwingen, und fallen nicht zu, solange jemand im Weg steht. Sie sperren niemanden ein.
- Beamte, die dich verfolgen oder suchen, öffnen die Türen selbst.

## Was man benutzen kann

| Ding | Wirkung |
| --- | --- |
| Bett | schlafen bis morgens, bis abends oder zwei Stunden; speichern. Heilt, die Fahndung klingt ab. Nicht während einer Verfolgung und nicht kurz nach einer Sichtung (`SLEEP_BLOCK_SEEN`) |
| Computer | Übersicht (Geld, Ware, Hof), Kontakte, Aufträge, Musik (die Radiosender), speichern |
| Schrank | Warenlager (Kennung `home`, 1500 g, Fenster vom System `deal`) |
| Waffenkiste | Waffen ablegen und mitnehmen (Magazin und Abnutzung bleiben; die Reserve trägst du) |
| Klamottenhaufen | fünf Outfits, die Ärmel ändern sich. Zeugen suchen nach dem alten Aussehen |
| Dusche | Blut ab, ohne Sichtkontakt sinken Fahndung und Aufmerksamkeit etwas |
| Kühlschrank | dreimal essen, am nächsten Tag wieder voll |
| Pfandflaschen | wandern in die Pfandtüte (System `finds`), nach drei Tagen stehen neue da |
| Lichtschalter | je einer für Zimmer, Küche, Bad |

Drinnen lädt das Handy. Ein Auto, das im Hof steht, kommt mit in den Spielstand; seit Auftrag 56 gilt das
für alle Fahrzeuge und Räder in der Stadt (`docs/spielstaende.md`).

## Spielstart und Aufwachen

Ein echtes neues Spiel beginnt um 8 Uhr im Bett. Nach dem Aufgeben und nach einer Festnahme wacht man ebenfalls hier auf (`main.wake_point`).
Prüfskripte und Bilder starten weiter am Platz: Der Schalter `-- --home=1` oder `--home=0` erzwingt das eine oder andere, ohne ihn gilt der
Start zu Hause nur, wenn das Spiel als Hauptszene läuft und weder `--shot` noch `--pos` angegeben ist. Die Taste R führt weiter ans Büdchen.

## Ereignisse

Hinaus: `home_entered`, `home_left`, `home_slept {hours}`, `player_outfit {id, name, text, first}`, `player_washed`, `wanted_cool {amount}`,
dazu `stash_register`, `stash_open`, `phone_charger`, `phone_charge`, `marker_add` (Art `home`).
Hinein: `game_ready`, `player_bloody`, `wanted_level`, `cheats_collect`. Abschnitt im Spielstand: `home`.

## Leistung

Weit weg stehen nur Block, Tor und drei Türen. Ab `BUILD_DIST` füllt ein Thread die Zahlenlisten der Räume, danach entsteht je Bild ein
Netz. Die Räume sind nur nahe sichtbar, Lampen brennen erst ab `LIGHT_DIST`, zwei davon werfen Schatten (Zimmer, Küche). Gemessen mit
`tools/perf_home.gd`:

| Lage | Mittel je Bild | schlimmstes Bild |
| --- | --- | --- |
| Stadt, weit weg | 0,02 ms | 0,5 ms |
| Anmarsch, Räume entstehen | 0,04 ms | 1,1 ms |
| im Zimmer | 0,03 ms | 0,4 ms |

Der Block hat rund 102 000 Dreiecke in drei Netzen. Das ist die Rechenzeit des Systems ohne Grafikkarte, gemessen auf einem Rechner,
auf dem andere Läufe mitliefen.

## Grenzen

- Das Wegenetz der Stadt endet am Bordstein (auch ohne die Wohnung): Beamte finden vom eigenen Häuserblock in den Hof, von der anderen
  Straßenseite nur über die Übergänge.
- Über Bildrate und Spielgefühl sagen die Messungen nichts; geprüft sind Rechenzeit, Wege und Standbilder.
