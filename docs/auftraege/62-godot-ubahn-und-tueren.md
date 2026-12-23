# Auftrag 62: U-Bahn unter der Südstadt und Türen ohne Ladebild (Godot)

Stand 22.12.2026: Teil A (U-Bahn) läuft in einer eigenen Session (`claude/ubahn-chlodwigplatz`). **Teil B (Läden) ist beschlossen und kommt direkt danach dran,
sobald die echten Fassaden (Auftrag 61) und die 3D-Modelle auf main sind** (Zusage des Spielers). Wunsch des Spielers: am Chlodwigplatz in die U-Bahn-Station
laufen, dort in die Bahn steigen, später bis Barbarossaplatz und Neumarkt. Dazu Läden, in die man einfach hineingeht.

## Was es in echt gibt

Netz aus der Suche (Wikipedia, KVB; die Seiten selbst waren von hier gesperrt, vor dem Bau noch einmal prüfen), Lage aus Overture.

| Strecke | Weg |
|---|---|
| Linie 17 | Severinstraße, Kartäuserhof, Chlodwigplatz, Bonner Wall (alle unterirdisch), dann oben: Schönhauser Straße … Rodenkirchen |
| Lücke | Zwischen Severinstraße und Heumarkt fährt nichts (Einsturz 2009), durchgehend geplant zum Jahreswechsel 2031/2032 |
| Linien 15 und 16 | am Chlodwigplatz oben, auf dem Ring. Die haben wir schon als Bahn auf der Straße |
| Linien 3 und 4 | im Tunnel am Neumarkt, dann oben über Severinstraße zur Brücke |
| Linien 16 und 18 | im Tunnel am Neumarkt, am Barbarossaplatz oben |

Bauart der Bahnhöfe: Mittelbahnsteig (Bonner Wall: Seitenbahnsteige). Chlodwigplatz: Bahnsteig rund 17 m tief, darüber eine große ovale
Zwischenebene unter dem Kreisel mit sechs Treppen, einem Aufzug, Oberlichtern und pilzförmigen Stützen. Kartäuserhof: enger Bahnhof, gläserner
Aufzug in der Mitte. Severinstraße: Bahnsteig rund 20 m tief, 18 m breit, sehr lange Rolltreppe.

## Was unsere Karte hergibt

Die Karte ist 1320 × 770 m (x −660 … 660, Daten-y −330 … 440). Daten-y zeigt nach Norden, Godot-z ist −y.

| Ort | Lage (x, Daten-y) | auf der Karte? |
|---|---|---|
| Chlodwigplatz | Mitte Bahnsteig etwa (2, −55) | ja; zwei Treppen und der Glaspavillon stehen schon, sind aber unten zu (`tools/square.py`) |
| Kartäuserhof | etwa (−80 … −90, 360 … 440) | gerade noch, am Nordrand |
| Bonner Wall | etwa (80, −500) | nein, 170 m südlich vom Rand |
| Severinstraße | etwa (−165, 850) | nein, 400 m nördlich |
| Barbarossaplatz | etwa (−1160, 790) | nein, rund 500 m westlich |
| Neumarkt | etwa (−800, 1550) | nein, mehr als 1 km nördlich |

`godot/tools/kiez/ubahn.json` (neu): alle Tunnelgleise der Kölner Innenstadt mit Tiefenstufe, in denselben Metern wie `suedstadt.json`, gefiltert aus
Overture (ODbL). `class: planned` ist noch nicht in Betrieb. Beide Röhren liegen am Chlodwigplatz 15 m auseinander, dazwischen der Bahnsteig.
Tiefen in Metern stehen nicht darin; die Lagen der Bahnhöfe sind aus dem Gleisabstand geschätzt.

Weil man unter der Erde die Stadt nicht sieht, können Barbarossaplatz und Neumarkt **zuerst nur als Bahnhöfe** entstehen. Oben ist dann ein
Rollgitter zu. Wächst die Karte, geht es auf.

## Teil A: U-Bahn (eigene Session)

1. **Probe Chlodwigplatz:** Treppe hinunter, ohne Ladebild und ohne Taste. Zwischenebene, Rolltreppen, Aufzug, Bahnsteig, beide Röhren.
   Der Spieler sagt Ja oder Nein.
2. **Zug:** vorhandene Bahn und vorhandenes Mitfahren (`scripts/life/transit/`), aber erhöhter Bahnsteig passend zur Tür, dunkler Tunnel, Fahrwind, Durchsage.
   Pendelt zunächst Chlodwigplatz – Kartäuserhof. Dort auch Aus- und Aufgang bauen.
3. **Netz:** Severinstraße, Bonner Wall, dann Barbarossaplatz und Neumarkt als Bahnhöfe unter Tage. Der Spieler bleibt im Zug, Strecke wird vor dem Zug gebaut
   und dahinter abgeräumt.
4. **Leben:** Fahrgäste, Kontrolleur, Kiosk, Musiker, Müll, Kunden zum Dealen, Flucht vor der Polizei durch die Bahn (Fahndung folgt oder verliert dich).

Technik: eigene Datei je Bahnhof, Boden nur an den Treppen offen (`stair_holes`), Navigationsnetz mit Treppe verbunden, unten eigenes Licht, Regen und Sonne aus,
oben ausblenden, solange man unten ist (das spart Leistung). `player.gd` holt Gefallene ab y < −15 zurück: Der Bahnsteig liegt darum bei höchstens −12 m
oder die Grenze zieht mit. Karte, Marker, Fahndung und Speichern brauchen „unten“ als Ort.
Namen: Bahnhöfe und Linien im Spiel heißen erfunden wie bisher (Hafenring, Südtor …), kein Logo. Ob echte Straßennamen als Haltnamen kommen, entscheidet der Spieler.

### Ergebnis Schritt 1 (22.12.2026)

Die Station „Südtor“ steht und ist begehbar (`godot/docs/ubahn.md`). Der Spieler schickte während der Arbeit Fotos der echten Station; Form, Material
und Licht richten sich danach (Pilzstützen mit Leuchtring, Lochdecke, Milchglaswände, Röhre aus rohem Beton), Namen, Zeichen und Werbung sind erfunden.

- **Tiefer als geplant:** Bahnsteig auf −14,6 m statt höchstens −12 m, weil die echte Station sehr tief liegt. Die Grenze im Fallnetz zieht nur im
  Grundriss der Station mit (`WorldDepth`), überall sonst bleibt sie bei −3 m.
- **Eingänge:** beide Treppen und der Aufzug im Glaspavillon. Weitere Treppen gibt es nicht, oben ist dafür kein Platz ohne Umbau des Kreisels.
- **Beim Einhängen gefunden:** Autos „überfuhren“ Leute zehn Meter unter der Straße, Schreck und Zeugen reichten durch die Decke. Jetzt getrennt.

**Leistung** (Rechner ohne Grafikkarte, also keine Bildrate; `census.gd` und `perf_stress.gd`, vorher `48033b1`):

| Standort | Dreiecke im Bild vorher → nachher | Zeichenaufrufe vorher → nachher |
|---|---|---|
| Platz am Tor | 0,43 → 0,45 Mio. | 1373 → 1383 |
| Straße mit Läden | 0,51 → 0,54 Mio. | 1251 → 1277 |
| Haltestelle | 0,39 → 0,33 Mio. (schwankt mit den Leuten) | 736 → 697 |
| U-Bahn Halle | neu: 0,11 Mio. | 133 |
| U-Bahn Bahnsteig | neu: 0,08 Mio. | 120 |

Rechenzeit je Bild (Mittel): ruhig 8,2 → 7,5 ms, Menge 15,8 → 12,3 ms, Stau 17,7 → 13,7 ms. Das ist Messstreuung, keine Verbesserung: Es ist nur nichts
langsamer geworden. Speicher 487 → 550 MB.

Nach dem Einmischen von Modellen, Animation und Häusern (`bfbd216a`) neu gezählt: oben 0,56 bis 1,23 Mio. Dreiecke (die neuen Häuser und Modelle, nicht die
Station), Halle 0,14 Mio. mit 148 Aufrufen, Bahnsteig 0,10 Mio. mit 149. Die neuen Häuser sind unten also ebenfalls ausgeblendet.

**Offen und ehrlich:** nur Standbilder und ein gerechneter Film gesehen, keine Bildrate, Klang nur gemessen, nicht gehört. Die Straßentreppen haben
keine Rolltreppe daneben (in echt schon), sie sind dafür mit 2,6 m zu schmal.

### Schritt 2: der Zug (Beschreibung für die nächste Session)

Ein Zug pendelt zwischen „Südtor“ und einer zweiten Station am Kartäuserhof (Lage etwa x −85, Daten-y 400, erfundener Name „Kartäusertor“).

1. **Gleis:** Mittellinien beider Gleise stehen in `data/underground/suedtor.json` (`tracks`, Schienenoberkante −14,9 m), die Fortsetzung in
   `tools/kiez/ubahn.json`. Daraus Gleisdaten wie `data/tram.json` bauen und `TramTrack`/`TramSim` benutzen, mit eigener Liste statt der oberirdischen.
2. **Wagen:** Modell und Türen der Stadtbahn (`scripts/life/transit/`). Der Wagenboden liegt 0,3 m über der Schiene, der Bahnsteig auch: ebener Einstieg,
   Spalt 0,3 m (Kante 1,62 m neben der Gleisachse). `TransitRide` bleibt zuständig, `WorldDepth` braucht den Tunnel als weiteren Grundriss.
3. **Tunnel:** gerade Stücke als MultiMesh, nur rund um den Zug sichtbar; Lampen ziehen als leuchtende Streifen vorbei. Kein Licht mit Schatten.
4. **Kartäusertor:** eigene Datei `tools/underground_kartaeusertor.py` mit demselben Baukasten; Ausgang auf der Karte, enger Bahnhof, Glasaufzug in der Mitte.
5. **Ablauf:** alle 90 s ein Zug, 25 s Halt, Gong und Ansage (Text), Luftzug 6 s vorher (Klang liegt bereit), Lichtkegel in der Röhre.
   Leute steigen ein und aus (`underground_people.gd`: Ziel „Zug“ statt „Straße“). Wer im Gleis steht: Zug bremst wie oben.
6. **Fahndung:** Beamte fahren mit, wenn sie beim Einsteigen auf 10 m dran sind, sonst verlieren sie dich bis zur nächsten Station.
7. **Prüfen:** `check_underground` um einen Teil `zug` erweitern; `check_transit_ride` und `check_tram` müssen gleich bleiben.

Vorher auf main sein müssen die neuen Bahn-Modelle (Session „3D-Modelle“).

## Teil B: Läden ohne Ladebild (eigene Session, nächster Schritt nach den Fassaden)

Der Spieler will: Die Läden sind direkt dort, wo ihre Tür ist, und man geht einfach hinein.

Heute: E drücken, Bild wird schwarz, der Raum entsteht weit weg bei x = 3000 (`shop_system.gd`, `ROOM_ORIGIN`). 110 von 379 Läden sind so betretbar.

Ziel: Tür geht auf, wenn man davorsteht, man läuft hinein, durchs Fenster sieht man den echten Raum und von innen die Straße.

- Raum steht am echten Platz hinter der Front und wird gebaut, wenn man auf etwa 15 m herankommt, auf mehrere Bilder verteilt. Nur ein bis drei sind gleichzeitig da.
- Die Hauswand bekommt an der Front ein Loch, auch in der Kollision. Wände werden nur von außen gezeichnet, darum stört das Haus von innen nicht.
- Räume müssen in den Grundriss passen. Was zu groß ist, wird kleiner gebaut; wo es nicht geht, bleibt die alte Art.
- Alles, was `ROOM_ORIGIN` annimmt (Kunden, Überfall, Klauen, Speichern, Prüfungen), rechnet mit der Lage des Ladens.
- Passanten, Polizei und Kugeln kommen durch die Tür. Nachts ist sie zu.
- Probe: Büdchen und zwei Läden am Platz, dann alle betretbaren. Danach Wohnung und Hausflure.

**Stand 23.12.2026:** Schritt 1 (Probe) ist gebaut: Kiosk Nr. 9, Bäckerei Nr. 14 und Café Nr. 26 am Platz (`godot/docs/laeden.md`, „Läden ohne
Ladebild“, Prüfung `check_shop_doors`). Schritt 2 nach dem Ja des Spielers: 114 von
119 betretbaren Läden stehen im Haus, bis 100 m alle; fünf bleiben bei E (Haus zu klein). Nicht betretbar bleiben bis 100 m zwei Metzger, zwei Reisebüros
und die Bühne, weil keine Raumart passt. Offen: keine Bildrate mit echter Grafikkarte gemessen, alles nur an Standbildern und Zahlen beurteilt.

## Reihenfolge

| Teil | darf anfangen |
|---|---|
| A, Schritt 1 | gestartet am 22.12.2026: fast nur neue Dateien, dazu `square.py`. Zug (Schritt 2) erst, wenn die 3D-Modelle auf main sind |
| B, als Nächstes | sobald 3D-Modelle (Ladenfronten) **und** Häuser (Auftrag 61, Fassaden) auf main sind; vorher würden drei Sessions dieselbe Wand ändern |
