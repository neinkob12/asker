# Auftrag 63 (Godot): Rückmeldung vom Probespielen, fünf Sessions (23.12.2026)

Der Spieler hat den Stand vom 22.12.2026 am PC gespielt (RTX 5070, 95 bis 163 Bilder je Sekunde auf „hoch“) und elf Dinge genannt. Fünf
Sessions mit eigenem Zweig (Wunsch des Spielers, mehr wären ihm zu viele), alle vom selben Stand auf `main`. Seine Worte stehen kursiv.

## Regeln für alle fünf

- **Zuerst lesen:** `CLAUDE.md` (Abschnitt Godot), `godot/README.md`, diesen Plan und die genannte Beschreibung unter `godot/docs/`.
- **Höchstens zwei Subagents je Session** (Vorgabe des Spielers), nur wenn sie Zeit sparen; Opus, mittlerer Aufwand.
- **Erst den Fehler nachstellen** und messen oder filmen, dann beheben, dann dasselbe noch einmal zeigen. Bewegung immer als Film oder Bildfolge ansehen.
- Beim eigenen Thema bleiben. Fällt etwas anderes auf: in den Bericht schreiben, nicht mit ändern. Dateien anderer Sessions (Tabelle) nur anfassen,
  wenn es nicht anders geht, dann klein, und im PR nennen.
- **Nur Session A baut die Welt neu.** `placement.json`, `assets/world/`, Wegenetz und Fassaden gehören ihr. Session D baut nur `lanes`.
- Läuft auf Stufe „hoch“ genauso flüssig wie vorher: Zeichenaufrufe (`tools/census.gd`) und `tools/perf_stress.gd` vorher und nachher. Nie eine Bildrate behaupten.
- Namen, Linien und Ziele erfunden, keine Logos. Low-Poly-Stil bleibt. Fremdes Material in `credits.gd` und `assets/LIZENZ.md`.
- Prüfungen: `load_all -d`, `check_systems`, `check_together`, die des eigenen Systems und eine neue für den eigenen Fall. Langsame in Teile
  aufteilen und nebeneinander laufen lassen. `tools/check_placement.py` nie nebenher starten (baut die Welt neu).
- Schwankt schon länger: `check_emergency` (Polizeikette), `check_scenarios`, `check_rest`, `check_carjack`. Rot auf `main` ist nicht dein Fehler, aber nachsehen.
- Am Ende: Beschreibung unter `godot/docs/` und ein kurzer Absatz in diesem Plan unter „Berichte“, Commit, Push, Draft-PR, Meldung an die Hauptsession
  (was behoben ist, was offen ist, was nur gemessen und nicht gesehen wurde). **Nicht selbst mergen.**

## Die elf Themen

| Session | Themen | Zweig | Hauptdateien |
|---|---|---|---|
| A „Haltestellen“ | 1 Gleisbett, 2 Anzeigetafeln | `claude/f63-haltestellen` | `tools/stops.py`, `build_world.py`, `build_tram.py`, Weltdateien, `scripts/life/tram/` |
| B „Zweiräder und Hindernisse“ | 3 Fahrrad, E-Roller, Moped klauen und fahren, 10 nichts ist mehr Luft | `claude/f63-zweiraeder` | `two_wheeler.gd`, `riding.gd`, `scripts/riders/`, Kollision der Straßendinge (`world_builder.gd`, `scripts/phys/`, `scripts/stream/`) |
| C „Autos“ | 4 Räder, 8 Scheiben | `claude/f63-autos` | `vehicle.gd` (Räder), `traffic_body.gd`, `car_models.gd`, `car_damage.gd`, `tools/build_cars.py` |
| D „Verkehr“ | 9 Fahrweise, 5 Hupe | `claude/f63-verkehr` | `scripts/life/traffic/` (Rechnung), `tools/build_lanes.py`, `pedestrian.gd` klein |
| E „Polizei und Leute“ | 6 Polizei blockiert den Bus, 7 Kamera nach dem Sitzen, 11 Leute schlagen zurück | `claude/f63-polizei-bus` | `scripts/wanted/`, `transit_ride.gd`, `player.gd`, `pedestrian.gd` (Kampf) |

### 1 Gleisbett
*„Das Gleisbett muss weiter niedrig liegen als die Bahnstation … locker ein halber Meter oder ein 3/4 Meter und das sind hier eher ein paar Zentimeter.“*
Heute liegt der Bahnsteig 0,28 m über der Fahrbahn (`PLATFORM_TOP` in `stops.py`), der Gehweg 0,14 m. Ziel: sichtbar 0,5 bis 0,75 m zwischen Schiene und
Bahnsteigkante. Zwei Wege: Bahnsteig höher (mit Rampe und Stufen) oder Gleise im eigenen Bett tiefer; am Kreisel und an Übergängen queren Autos und Leute
die Gleise, dort muss es eben bleiben. Mitziehen: Türschwelle und Boden der Bahn (`transit_balance.gd`, ebener Einstieg), Leute, die warten und einsteigen,
Wegenetz, Übergänge, Überfahren, Spieler kommt vom Gleis wieder hoch, U-Bahn-Zugänge. Danach alles in der Reihenfolge aus `CLAUDE.md` neu bauen.

### 2 Anzeigetafeln
*„Es gibt noch keine Anzeigetafeln bei den Bahnen.“* Je Bahnsteig eine Tafel mit Linie, Ziel und Minuten der nächsten Bahnen aus der echten Rechnung
(`tram_sim.gd`, `LINES`), „Sofort“, wenn sie einfährt; gelbe Schrift auf Schwarz, beidseitig lesbar, nachts leuchtend. `docs/bahn.md` spricht schon von einer
Tafel: erst nachsehen, was es gibt und warum man es nicht sieht. Als Knoten zur Laufzeit setzen (kein Neubau der Welt), Höhe an der Oberkante des
Bahnsteigs messen, denn Thema 1 ändert sie. Ferne Tafeln rechnen nicht.

### 3 Zweiräder klauen
*„Ich kann E-Roller, Fahrräder und Mopeds nicht klauen und damit fahren.“* Laut `docs/zweiraeder.md` geht das zum Teil. Herausfinden, warum nicht: abgestellte
(Kulisse in `placement.json`?), fahrende mit Fahrer, geparkte Mopeds und Motorrad. Alle müssen mit E zu nehmen und zu fahren sein, mit klarem Hinweis am Bild; Fahrer
wird vom Rad geholt; Zeugen melden den Diebstahl.

### 4 Räder
*„Als ob die Räder … nicht nur um eine Achse spinnen, sondern selber in einem Kreis nochmal gedreht werden. Das sieht nicht ganz flüssig aus.“* Verdacht: Die Drehachse liegt
nicht in der Mitte des Rades, oder Lenken, Sturz und Drehen werden in falscher Reihenfolge gerechnet, oder das Drehen flackert bei bestimmtem Tempo (Speichen gegen Bildrate). Alle
Modelle prüfen (Mitte des Netzes gegen Nabe, in mm), eigene Autos und Verkehr, dazu Bus und Zweiräder. Bei hohem Tempo ein weiches Bild der Felge.

### 5 Hupe
*„Wenn man hupt bei NPCs, dass die dann weitergehen.“* Hupen im eigenen Auto (freie Taste, in der Hilfe zeigen; Klingel auf B gibt es): Leute vor dem Wagen
erschrecken und gehen zur Seite, stehende Autos fahren vor oder weichen, wenn Platz ist, manche schimpfen. Beamte im Einsatz weichen nicht. Auch der
Verkehr und der Bus hupen, und das wirkt genauso. Über ein Ereignis (`horn`), damit andere Systeme sich anhängen können.

### 6 Polizei und Bus
*„Die Polizei hat den Bus blockiert, weil sie mich gesucht haben. Aber ich war im Bus: Dann müssen sie den anhalten und mich rausnehmen können, oder der Bus muss weiterfahren.“* Beides:
Wissen sie, dass du drin bist, halten sie Bus oder Bahn an der nächsten sinnvollen Stelle an, Türen auf, zwei Beamte steigen ein und holen dich heraus (oder du flüchtest
durch eine andere Tür). Wissen sie es nicht, machen sie den Weg frei und suchen draußen. Nie länger als etwa 20 s Stillstand ohne Handlung.

### 7 Sitzen
*„Wenn man sich in der Bahn hinsetzt und danach wieder aufsteht, ist man kurz zu klein.“* Augenhöhe beim Hinsetzen und Aufstehen über die Zeit messen, weich und ohne
Unterschwinger. Dasselbe für Bänke, Wohnung, Auto und Bus ansehen. Dazu: Auf den Bildern steckt die Kamera im Führerstand im Pult, und beim Fahrer hängt ein Ärmel neben dem Körper.

### 8 Scheiben
*„Wenn Scheiben kaputtgehen, das muss verbessert werden. Diese Textur ist noch ganz schlimm.“* Heute: dunkle, eckige Flecken. Ziel: gerissenes Sicherheitsglas (Spinnennetz vom Treffer aus,
milchige Bruchkanten, Loch beim Schuss), danach Bröckelglas und offener Rahmen mit Splittern am Rand und Krümeln auf der Straße. Der Innenraum darf nicht schwarz oder leer wirken. Auf dem
Bild steht ein rotes Auto mit schwarzen Rechtecken auf Haube und Front: Ursache finden. **Nie wieder durchsichtige Karosserie** (Rückmeldung vom 19.12.2026).

### 9 Fahrweise
*„Sie biegen noch nicht perfekt ab, machen ein bisschen eckige Kurven, glitschen manchmal rechts auf die Spur, sind sehr langsam in der Kurve. Autorouten müssen überarbeitet werden.“*
Kurven als Bögen mit stetiger Krümmung, Tempo aus der Querbeschleunigung (etwa 2 bis 2,5 m/s²), Wagen folgt der Hinterachse statt sich auf der Stelle zu drehen, kein seitlicher Sprung
beim Wechsel der Spur oder beim Ausweichen. Messen: größter Gierruck, größter seitlicher Versatz je Bild, Tempo in Kurven, Durchsatz am Kreisel; keine neuen Staus und Überlappungen (`check_traffic`).

### 10 Nichts ist mehr Luft
*„NPCs können noch durch Mülltonnen laufen. Man kann durch Fahrräder fahren mit dem Auto. Man kann durch Straßenlaternen fahren.“* Eine Liste aller Straßendinge anlegen
(Tonnen, Container, Räder, Laternen, Schilder, Poller, Bänke, Automaten, Bäume): hat es eine Kollision, auf welcher Ebene, wer stößt dagegen (Leute, Spieler, Auto des Spielers,
Verkehr), ist es auch beim Laden nach Entfernung da (`stream/`)? Dann beheben: Leute gehen herum (Ausweichen oder Loch im Wegenetz, kein Neubau: das wäre Session A), Räder
fallen um und fliegen weg, Laternen und Masten halten ein langsames Auto auf und knicken bei hohem Tempo um. Prüfung fährt und läuft gegen jede Art.

### 11 Leute schlagen zurück
*„Wenn man Personen schlägt, greifen die eigentlich nie zurück an. Die laufen immer nur weg oder bleiben stehen, aber die fangen nie eine Schlägerei mit dir an.“* Im Code gibt es den
Anteil `TEMPER_FIGHT`: messen, was nach einem Schlag wirklich passiert (100 Leute, Faust und Waffe), und warum aus „fight“ nichts wird. Ziel: Etwa jeder Dritte wehrt sich gegen Fäuste,
kommt heran, schlägt mit Vorwarnung, trifft und nimmt Leben; Freunde und manche Umstehende mischen sich ein, ein paar legen von sich aus Streit an (anrempeln, pöbeln). Gegen
Schusswaffen fliehen fast alle. Wer verliert, gibt auf oder läuft weg. Der Spieler kann blocken und ausweichen wie bisher.

## Dazu gefunden beim Zusammenführen (23.12.2026)
- **Session A:** In der U-Bahn-Station bleibt ab und zu jemand hängen und wird dann freigelassen (`check_underground`, „niemand kommt vom Weg ab“, schwankt).
- **Session B:** Das Prüfauto fährt durch die Poller vor dem Severinstor (`check_drive`, BOLLARD_ROUTE), sie sollen sperren.
- **Session E:** Beamte stehen am Einsatzort manchmal in einer Linie (`check_emergency`, schwankt).

## Zusammenführen

Die Hauptsession führt zusammen: B, C, E, D, zuletzt A (baut die Welt neu). Läden zum Reingehen (Auftrag 62, Teil B) kommt danach, auf das Wort des Spielers.

## Berichte

(je Session ein Absatz)


**D „Verkehr“ (23.12.2026, Themen 9 und 5):** Autos fahren weiche Bögen, die Hinterachse läuft nach, statt dass sich der Wagen auf der Stelle
dreht, und rücken ohne Sprung zur Seite. Gierruck der Autos 32 auf 4,5 rad/s², Querbeschleunigung 5,2 auf 2,7 m/s² (99,9 % aller Schritte),
Abbiegen 12 auf 16 km/h. Bögen aus `tools/lane_curves.py`, fünf spitze Abzweige ohne Platz fallen weg, Tempo aus einem Bremsprofil. B hupt im
Auto (Ereignis `horn`, auch von Verkehr und Bus): Leute im Weg gehen zur Seite und dann weiter, Autos davor rücken auf, fahren los oder setzen
zurück, Beamte bleiben. Neue Prüfungen `check_driving`, `check_horn`, Bilder `film_traffic.gd`, Einzelheiten in `godot/docs/verkehr.md`. Offen:
Mehrere Busse können sich weiter verklemmen, eine Streife steht in `check_chase` bis zu 105 s (vorher bis 120 s, erlaubt sind 75). Klang und
Spielgefühl hat niemand live erlebt.

**Session E, Polizei und Leute (23.12.2026).** *Bus und Bahn:* nachgestellt (Bus stand 87 s vor 14 zielenden Beamten, dazu Festnahmen durch die Wagenwand). Wissen sie, wo du sitzt,
hält der Wagen, zwei Beamte steigen ein und führen dich hinaus, durch eine andere Tür kannst du fliehen; wissen sie es nicht, suchen sie draußen und machen Platz. Längster Stillstand in der
Prüfung jetzt 12 s (`check_police_bus`, 49 Prüfungen). *Kamera:* Nach dem Aufstehen in Bahn und Bus blieben die Augen 47 cm zu tief, an der Bank sprang das Bild, beim Aussteigen aus dem Auto
fiel man 55 cm; alles behoben (`check_sit`). Zu Hause gibt es kein Sitzen. „Kamera im Fahrerpult“ ließ sich im Spiel nicht nachstellen (dort kommt man nicht hin). *Schlägerei:* 36 von 100 wehren
sich, vor einer Schusswaffe fliehen 94 bis 97, Freunde helfen, ein paar suchen Streit (`godot/docs/schlaegerei.md`). *Linie:* Ein Passant oder eine Ladenauslage versperrte den Platz; die Linie
weicht jetzt aus. Offen: Bewegung nur an Standbildern beurteilt, Klang und Spielgefühl nicht. Auf main schlagen ohne diese Änderungen ebenfalls fehl: `check_emergency` („K: Sirene“), `check_life`
(Knoten nach Wetterwechseln), `check_obstacles` (Räder fallen nicht immer um), `check_chase` (eine Streife steht 120 s), `check_underground` und die Zeitgrenze in `check_traffic`.

**B „Zweiräder und Hindernisse“** (`godot/docs/hindernisse.md`, Prüfung `check_obstacles`): Neues System `obstacles`.
*Klauen:* Alle abgestellten Räder, E-Roller und Mopeds am Straßenrand waren nur feste Bilder. Jetzt steht „E … klauen“ da, E steigt auf, Zeugen melden den Diebstahl; das Moped ist als neue Art
fahrbar (45 km/h). Fahrer im Verkehr holt E herunter, ohne genaues Zielen. *Nichts ist Luft:* Räder und Mopeds fallen vor dem Auto um und fliegen weg, Container und Gitter werden
weggestoßen, Straßenschilder hatten gar keinen Körper und haben jetzt einen. Laternen, Eimer, Briefkästen und Schilder halten ein langsames Auto auf und brechen bei hohem Tempo ab. Leute gehen um alles herum.
*Poller vor dem Tor:* Die Reihe fehlte in den Daten und steht jetzt. *Laternen (Nacharbeit):* Mit der Ecke
rutschte das Auto bei 100 km/h wirklich hindurch (mittig nie); jetzt rechnet die Physik den ganzen Weg eines Schritts, dazu feste Kerne für die 90 Masten der Oberleitung (`check_poles`).
*Offen:* Im Kampf weichen Leute den Dingen nicht aus; Verkehrsautos werfen nichts um (sie kommen gemessen nicht auf den Gehweg); abgebrochene Masten stehen nach dem Laden wieder.
Gesehen nur als Standbilder, Klang und Fahrgefühl des Mopeds hat niemand gehört oder gefahren.

**A „Haltestellen“ (23.12.2026).** *Gleisbett:* Der Bahnsteig liegt jetzt 0,60 m über der Straße, die Kante gemessen 0,61 bis 0,62 m über dem Boden im
Gleis (vorher 0,28 m). Das Gleis blieb auf Straßenhöhe, Kreisel und Übergänge sind eben. An den Enden Rampen, hinten Stufen, sonst Geländer; der
Wagenkasten der Bahn sitzt 0,30 m höher, der Einstieg ist eben (5 mm). Aus dem Gleis kommt man mit einem Sprung oder über die Rampe, Leute mit Ziel
finden über Rampe und Stufen hinauf. *Tafeln:* je Bahnsteig eine, von beiden Seiten lesbar, gelb auf Schwarz, drei Bahnen aus der laufenden
Simulation, „Sofort“ bei der Einfahrt, nachts heller; ferne Tafeln rechnen nicht. *U-Bahn:* Leute blieben aus zwei Gründen hängen. Oben liegen die
zwei Rolltreppenblöcke nur vier Meter auseinander, jeder Dritte nahm die Rolltreppe des falschen Blocks und wollte durch die Wand; und Wartende
suchten sich eine Bank, auch die auf dem Platz 14 m über ihnen. In drei Läufen zu je 170 Sekunden (je rund 25 Leute) wurde danach niemand mehr
befreit, vorher 7 bis 13. Dazu verkeilte sich der Spieler dort in der Rinne zwischen Bahnsteig und Schiene. *Fremde Dateien, klein:* `player.gd`
(`_try_step`: An einer zu hohen Kante wippte man auf und ab und der Sprung ging verloren), `seats.gd`, `touch.gd`, `first_day.gd`.
*Offen:* An Standbildern ohne die Stadt beurteilt, nicht im laufenden Spiel; wer am Haupthalt quer über beide Gleise will, läuft außen herum
(wie vorher). Neue Prüfung `check_stops`, Beschreibung `godot/docs/bahn.md`, Abschnitt „Bahnsteige und Tafeln“.

**D „Verkehr“ (23.12.2026, Themen 9 und 5):** Autos fahren weiche Bögen, die Hinterachse läuft nach, statt dass sich der Wagen auf der Stelle
dreht, und rücken ohne Sprung zur Seite. Gierruck der Autos 32 auf 4,5 rad/s², Querbeschleunigung 5,2 auf 2,7 m/s² (99,9 % aller Schritte),
Abbiegen 12 auf 16 km/h. Bögen aus `tools/lane_curves.py`, fünf spitze Abzweige ohne Platz fallen weg, Tempo aus einem Bremsprofil. B hupt im
Auto (Ereignis `horn`, auch von Verkehr und Bus): Leute im Weg gehen zur Seite und dann weiter, Autos davor rücken auf, fahren los oder setzen
zurück, Beamte bleiben. Neue Prüfungen `check_driving`, `check_horn`, Bilder `film_traffic.gd`, Einzelheiten in `godot/docs/verkehr.md`. Offen:
Mehrere Busse können sich weiter verklemmen, eine Streife steht in `check_chase` bis zu 105 s (vorher bis 120 s, erlaubt sind 75). Klang und
Spielgefühl hat niemand live erlebt.


**Session C „Autos“ (Themen 4 und 8, 23.12.2026).** *Räder:* Das gezeichnete Rad hing am drehenden Physikrad und war um den Federweg verschoben, die Verschiebung drehte sich mit
(34 bis 56 mm bei allen elf Modellen). Jetzt hängt es am Auto (`car_wheel.gd`), die Nabe wandert noch 0,1 bis 0,4 mm; bei Tempo verwischt die Felge, die Wagen des Verkehrs lenken vorn mit.
Busse und Zweiräder saßen schon mittig, sie haben keine verwischte Felge. *Scheiben:* jede für sich (`car_glass.gd`, `autoglas.gdshader`): Spinnennetz, Schussloch, Bröckeln, Splitter im Rahmen,
Krümel auf der Straße, dahinter ein gerechneter Innenraum; die Fläche bleibt immer deckend. *Schwarze Rechtecke:* Die Haube riss beim Hochbiegen die obere Hälfte von Grill und Scheinwerfern mit,
sie knickt jetzt nur noch selbst; Kennzeichen bleiben in einem Stück. Prüfung `check_car_looks`, Bilder `film_car.gd`. Offen: Parkende Autos und der Verkehr zeigen bei Schüssen keine Risse, Räder des
Verkehrs stehen ab 30 m, nachts ist der Innenraum sehr dunkel, Splitter wirken aus der Nähe etwas regelmäßig. Gesehen nur auf Einzelbildern und Bildfolgen, nicht im laufenden Spiel.

**D „Verkehr“ (23.12.2026, Themen 9 und 5):** Autos fahren weiche Bögen, die Hinterachse läuft nach, statt dass sich der Wagen auf der Stelle
dreht, und rücken ohne Sprung zur Seite. Gierruck der Autos 32 auf 4,5 rad/s², Querbeschleunigung 5,2 auf 2,7 m/s² (99,9 % aller Schritte),
Abbiegen 12 auf 16 km/h. Bögen aus `tools/lane_curves.py`, fünf spitze Abzweige ohne Platz fallen weg, Tempo aus einem Bremsprofil. B hupt im
Auto (Ereignis `horn`, auch von Verkehr und Bus): Leute im Weg gehen zur Seite und dann weiter, Autos davor rücken auf, fahren los oder setzen
zurück, Beamte bleiben. Neue Prüfungen `check_driving`, `check_horn`, Bilder `film_traffic.gd`, Einzelheiten in `godot/docs/verkehr.md`. Offen: Die
Vorderräder im Verkehr lenken im Bild nicht (`traffic_body.gd`, Session C); mehrere Busse können sich weiter verklemmen. Klang und
Spielgefühl hat niemand live erlebt.

