# Auftrag 66 (Godot): vierte Rückmeldung vom Probespielen (23.12.2026)

Der Spieler hat den neuen Stand gespielt („Das Game ist top!“). Sein Leitsatz für diese Runde: *„Bitte versuche die Probleme immer im Kern zu beheben, damit die
Logik (wen oder was man anfahren kann, was nicht, wie die Physik ist) von Grund auf immer schon bei neuen Sachen eingebaut wird, und wir mehr Animationen haben.
Suche dafür immer nach freien Animationen oder Grundlagen.“*

## Regeln für alle

- **Zuerst lesen:** `CLAUDE.md` (Abschnitte Godot), `godot/README.md`, diesen Plan, die Beschreibungen des eigenen Themas unter `godot/docs/`.
- **Im Kern beheben:** erst nachstellen (Film oder Messung), die Ursache finden, dann an der gemeinsamen Stelle ändern, nicht je Einzelfall flicken. Neue Dinge bekommen ihr
  Verhalten aus Daten und Regeln, und eine Prüfung schlägt an, wenn etwas Neues ohne Regel dazukommt.
- **Animationen:** zuerst freie Aufnahmen suchen (CC0 oder CC BY; vorhanden sind 100STYLE, EMM, Quaternius UAL 2, siehe `godot/docs/animation.md`; CMU-Datenbank und Zenodo sind erreichbar).
  Eigene Haltungen nur, wo es nichts gibt. Nennung in `scripts/credits.gd` und `assets/LIZENZ.md`. Bewegung immer als Bildfolge ansehen, bei 30, 45 und 60 Bildern messen.
- Höchstens zwei Subagents je Session (Opus, mittlerer Aufwand). Höchstens drei Läufe ohne Bild nebeneinander, mit Stadt im Bild höchstens zwei.
- Dateien anderer Sessions (Tabelle) nur klein anfassen und im PR nennen. Schnittstellen über `Events`, Gruppen und Daten.
- Nur Session B baut die Weltdateien neu und committet sie. H ändert nur Bau-Skripte und zeigt Proben.
- Namen und Marken erfunden, keine echten Logos, keine echten Personen, keine Kinderfiguren. Low-Poly-Stil bleibt. Blut-Schalter in allen Stufen beachten.
- Rechenzeit vorher und nachher (`tools/census.gd`, `perf_stress.gd`), nie eine Bildrate behaupten. Keine Prüfung lockern.
- Prüfungen am Ende: `load_all -d`, `check_systems`, `check_together`, die des Themas und eine neue für den eigenen Fall. Bekannt wacklig: siehe Plan 65.
- **Abschluss:** Beschreibung unter `godot/docs/`, kurzer Absatz in `CLAUDE.md`, Bericht hier unten, Push auf den eigenen Zweig, Draft-PR gegen `main`, dem Spieler Bildfolgen schicken,
  Meldung an die Hauptsession: behoben, offen, was gesehen und was nur gemessen ist. Nicht selbst mergen.

## Aufteilung

| Session | Thema | Zweig | Hauptdateien |
|---|---|---|---|
| A (läuft) | Ausrauben mit Animationen | `claude/f66-ueberfall` | `robbery.gd`, `action_rob.gd`, `hands_up.gd`, Mitarbeiter |
| B (läuft) | Straßen nach echten Fotos, einziger Weltbau | `claude/f66-strassenfotos` | `build_*.py`, `data/`, `assets/world/` |
| C (läuft, erweitert) | Zweiräder: Wheelies, Angefahrenwerden, Sturz, Aufheben, Tempo, Akku, Leute umfahren | `claude/f66-wheelie-sturz` | `two_wheeler.gd`, `riding.gd`, `scripts/riders/`, `scripts/impact/` |
| D | Feuer und Explosionen | `claude/f66-feuer` | `scripts/carfire/`, `car_fx.gd`, Brandteil in `vehicle.gd` |
| E | Rettungsdienst und Feuerwehr | `claude/f66-rettung` | Rettungsteil in `scripts/wanted/`, neue Dateien `scripts/rescue/`, Fahrzeugmodelle dazu |
| F | Trefferflächen der Fahrzeuge, Räder kaputtfahren, Kontaktregeln | `claude/f66-kontakt` | Kollision in `vehicle.gd`, `scripts/obstacles/`, neue Regeltabelle |
| G | Messer, Werfen, Ego-Arme | `claude/f66-messer-arme` | `scripts/hand*.gd`, `scripts/weapons/`, `action_melee.gd`, `action_throw.gd`, `build_hands.py` |
| H | Bordsteine, Straßenoberfläche, Fahrdienst-Autos | `claude/f66-bordstein` | Bordstein und Rinne in `build_world.py`, Bodenmaterialien, `scripts/life/traffic/` (Lack), `litter.gd` |

## Rückmeldungen im Wortlaut und Auftrag

**C, zusätzlich.** *„Fahrräder müssen bis zu 25 km/h fahren können, E-Scooter 21 km/h. E-Scooter können leer gehen und bleiben stehen.“* *„Wenn ein Fahrrad oder ein Scooter auf dem Boden
liegt oder ein Mofa und man will damit fahren, muss man es nicht aufheben, bitte ändere das mit Animation.“* *„Wenn man mit dem Mofa crasht, verlässt man es einfach, wie als ob man E drückt,
fliegt nicht gegen die Wand oder auf die Straße und purzelt weiter.“* *„Mit dem Mofa kann man keine Personen überfahren.“* Sturz gegen Wand, Bordstein, Auto und Mast mit derselben Physik wie
beim Angefahrenwerden. Akku je E-Roller als fester Startwert, Anzeige, wird langsamer und rollt aus, danach nur noch schieben; Rad erreicht 25 km/h wirklich (messen, auch bergauf und aus dem Stand).

**D.** *„Wenn man in der Flamme eines brennenden Autos steht, kriegt man keinen Schaden, und dieses Auto ist auch nicht explodiert.“* *„Fahrzeuge explodieren nicht mehr richtig, man muss auch
sterben, wenn man in ihrer Nähe ist.“* Bild: ausgebranntes schwarzes Auto mit großen Flammen, der Spieler steht darin, Hinweis „Einsteigen“ ist noch da.
Feuer ist eine eigene Gefahr mit Ort und Größe (Auto, Bus, Wrack, später auch anderes): Schaden je Sekunde nach Abstand für Spieler und alle Personen, Kleidung fängt Feuer, Leute rennen brennend weg, wälzen sich,
Beamte und Passanten halten Abstand. Explosion: jedes brennende Auto explodiert zuverlässig (auch geparkte, Verkehr, Einsatzwagen), nah dran tödlich, weiter weg wirft die Druckwelle um und schadet, Deckung
hinter Wand zählt, Scheiben und leichte Dinge in der Nähe gehen mit. Wracks lassen sich nicht betreten. Flammen sehen im Bild wie leuchtende Kugeln aus: überarbeiten (Form, Rauch, Funken, Hitze), auch aus der Nähe.
Dazu ein Ereignis, mit dem Löschen (Session E) Feuer verkleinert und beendet; diese Schnittstelle zuerst festlegen und E mitteilen.

**E.** *„Die Animationen vom Rettungsdienst und der Feuerwehr sind auch noch schlecht, weil weder der Rettungsdienst die Person ins Auto lädt, noch die Feuerwehr Schläuche herausholt und mit Wasser
löscht oder den Feuerlöscher benutzt. Dafür brauchen wir eine ganze Session mit Animationen für unterschiedlichste Aufgaben.“*
Rettungsdienst: aussteigen, Hecktüren auf, Trage und Rucksack holen, hinknien, untersuchen, verbinden, Wiederbelebung, auf die Trage heben, zu zweit schieben, einladen, Türen zu, mit Blaulicht abfahren. Tote: abdecken, später abholen.
Feuerwehr: aussteigen, Rollladen auf, Schlauch herausziehen (sichtbarer Schlauch vom Wagen zum Strahlrohr), zu zweit löschen, Wasserstrahl und Dampf, kleine Brände mit Feuerlöscher, Absperrkegel, Schlauch einrollen, abfahren. Rollen
und Handgriffe als Daten (Aufgabe = Folge von Schritten mit Ort, Bewegung, Requisite), damit weitere Aufgaben nur Daten sind. Abbruch sauber: Schüsse, Spieler klaut den Wagen, Opfer stirbt, Platz fehlt.

**F.** *„Die Hitbox von Fahrzeugen ist beim Fahren zu groß, oft werden Fahrräder umgefahren, die ich gar nicht berühre.“* *„Wenn man Fahrräder umfährt, ist schon besser, aber noch nicht gut genug: Es passiert immer das Gleiche,
das Fahrrad wird immer nur in zwei Teile geteilt.“* Trefferfläche je Modell aus dem gezeichneten Umriss (gerundete Ecken, Spiegel zählen nicht), gemessen gegen das Bild, für Spielerautos, Verkehr, Einsatzwagen und Bus.
Schaden am Rad je nach Tempo, Stelle und Richtung: Laufrad verbiegt (Achter), Gabel knickt, Rahmen verzieht, Laufrad löst sich und rollt weg, Lenker verdreht, Sattel, Kette und Klingel fliegen, bei Schritttempo fällt es nur um; ebenso E-Roller, Mofa, Motorrad.
**Kontaktregeln:** eine Tabelle in `scripts/contact/` (Art × Art: Spieler, Person, Zweirad mit und ohne Fahrer, Auto, Bus, Bahn, leichtes und schweres Ding, Fest), aus der alle Systeme lesen, was bei welchem Tempo geschieht, mit
sinnvollem Standard für Unbekanntes, und `check_contacts`, das jede Paarung durchspielt und bei neuen Arten ohne Regel rot wird. Mit C absprechen, C bleibt Besitzer von `scripts/impact/`.

**G.** *„Mit dem Messer muss man, wenn man nah genug an einer Person ist, wirklich zustechen können, und von weitem das Messer werfen.“* *„Die Arme gefallen mir noch nicht in First Person.“*
Nah dran ein echter Stich in den Körperteil, auf den man schaut (Klinge dringt ein, Widerstand, Herausziehen, Opfer reagiert dort), mehrere Stiche, von hinten leise. Zielen und werfen aus der Ferne: Flug mit Drehung, bleibt in Körper, Holz und Reifen stecken, prallt von
Stein und Blech ab, lässt sich wieder aufheben. Arme neu: Bild im Anhang zeigt eckige, zu glatte Hand mit rotem Bündchen und dickem grünem Ärmel. Glaubhafte Form von Unterarm, Handgelenk, Fingern und Nägeln, bessere Haut und Stoff mit Falten, passende
Proportion und Licht, dazu alle Griffe prüfen (`check_hands`). Erst zwei bis drei Varianten als Bilder zeigen und den Spieler wählen lassen, Messer läuft unabhängig davon weiter.

**H.** *„Bordsteine sind zu gerade, haben keine Abstufungen, sind nicht abgerundet, haben keine fehlenden, bröckelnden Stellen, die Texturen sind noch nicht so gut.“* Einzelne Steine mit Fugen, gerundete Kante, leicht verschiedene Höhe, Kurvensteine,
abgesenkte Stellen an Einfahrten und Übergängen, ausgebrochene Ecken, Moos und Schmutz in der Fuge, Rinne mit Übergang statt aufgesetztem Pflasterfleck, Inseln mit Radius. Risse im Asphalt feiner und seltener. Kollision und Wegenetz bleiben gleich (Höhe 0,14 m).
Erst Proben an zwei Stellen zeigen, dann über die Bau-Skripte für die ganze Karte vorbereiten; gebaut wird mit B zusammen.
*„Es soll Uber/Bolt-Autos geben, die durch die Stadt fahren, wenn notwendig mit leicht anderem Namen.“* Echte Marken und Nachbauten davon kommen nicht ins Spiel (Repo ist öffentlich): zwei erfundene Fahrdienste **„Rüber“** (schwarz, weiße Schrift) und **„Flitz“** (hellgrün),
mit eigenem Zeichen, Aufkleber und Leuchtschild in der Scheibe, die mit Verkehr fahren, am Rand halten und Fahrgäste ein- und aussteigen lassen.
*„Hier fliegt so eine rote Tüte rum, was ist das?“* Das ist die rot-weiß gestreifte Kiosktüte im Wind (`finds`, `BAGS`): Sie soll als dünne, flatternde Tüte erkennbar sein und nur selten bei Wind auftauchen.

## Berichte

### Session G „Messer und Arme“ (23.12.2026, Zweig `claude/f66-messer-arme`)

**Fertig: Messer.** Nah dran sticht die linke Maustaste in den Körperteil im Blick (Klinge dringt ein, bleibt kurz, kommt heraus, Opfer reagiert dort), mehrere Stiche hintereinander, von hinten leise. Rechts halten zielt mit Bogen, links wirft: Drehung im Flug,
steckt in Körper, Holz, Erde und Reifen, prallt von Stein und Blech ab, E hebt es auf. Fahndung und Zeugen laufen wie bei anderen Waffen.

**Arme, erster Anlauf (dem Spieler gefiel keiner, siehe Nachtrag unten).** Drei Vorschläge (`glatt`, `natur`, `kante`) neben dem heutigen Stand, Tag und Nacht, in `godot/docs/bilder/arme-vorschlaege-*.jpg`. Im Spiel ist nichts umgestellt. Was vor dem Einbau noch fehlt, steht in `godot/docs/haende.md`.

**Gesehen:** Bildfolgen von Stich (Tag, Nacht, Bauch, von hinten) und Wurf auf Person, Holz, Stein und Reifen, ohne die Stadt; Standbilder der Arme. **Nur gemessen:** Verhalten bei 30, 45 und 60 Bildern, Fahndung, Zeugen, Spielstand, Blutstufe „aus“.
**Nicht geprüft:** Klang, Bildrate, Gefühl im laufenden Spiel.

**Prüfungen ohne Fehler:** `check_knife`, `check_hands` und `check_ego` in beiden Bewegungsstilen, `check_arms`, `check_arms_all`, `check_arms_edge`, `check_actions`, `check_crime`, `check_gore`, `check_body_hits`, `check_items`, `check_melee_feel`, `check_melee_game`,
`check_gunfeel`, `check_systems`, `check_together`, `load_all`. Mit den Vorschlägen meldet `check_hands` bei `natur` drei Fehler (falsch herum liegende Dreiecke, zu viele Dreiecke je Hand) und bei `kante` einen; `glatt` ist fehlerfrei.

**Fertig: Joint rauchen** (Nachtrag, Rückmeldung *„Die Animation vom Joint rauchen ist noch schlecht und muss auch überarbeitet werden.“*). Beide Hände, Feuerzeug mit Funken und Flamme, drei Züge mit auflodernder Glut, Ausatmen, Asche, Wegschnippen; der Joint wird
kürzer. Im Stehen 7,35 s, am Boden 3,4 s mit einem Zug. Gehen geht dabei, Waffe, Schlag, Deckung oder Treffer brechen ab. Die Heilung ist zusammen gleich groß und kommt Zug für Zug. Leichter Rausch im Bild, im Pausenmenü abschaltbar. Die Kippe (U) nutzt denselben Ablauf.
Freie Aufnahmen: Aus der Ego-Sicht fand sich nichts unter CC0 oder CC BY, die Bewegung ist selbst gebaut. **Passanten sind unverändert**, sie rauchen schon mit eigenen Haltungen, Glut und Wölkchen.
**Gesehen:** Bildfolgen ohne die Stadt, Tag und Nacht, im Stehen und mit dem Ablauf für den Boden (dort aber mit aufrechter Kamera). **Nur gemessen:** Mundstück am Mund, Flamme an der Spitze, Finger am Joint, Heilung, Abbruch. **Nicht geprüft:** Klang, Bildrate, Rausch im Bild.

**Fertig, Standard seit dem Ja des Spielers (24.12.2026): echte Hände** (Nachtrag, Rückmeldung *„Weil die sind mir noch zu abstrakt, die sehen irgendwie nicht aus wie Hände.“*). Neuer Stil `echt` (`-- --haende=echt`): Hand und Unterarm in einem Stück aus einem von Hand geformten Körper (Blender Studio, CC0),
eigenes Skelett in echten Maßen, gemalte Haut mit Falten, Adern und Nägeln, Jacke mit Gewebe und Strickbündchen, Uhr mit Zeigern. Alle Griffe neu gesucht. Bild: `godot/docs/bilder/haende-echt.jpg`. Zurück geht es mit `-- --haende=modell`
(`HandStyle.id`). Preis: 31.478 statt rund 1.000 Dreiecke je Arm und drei Texturen. **Gesehen:** Standbilder aller Haltungen, Bildfolgen von Nachladen, Joint und Stich, Pistole bei Tag am Platz. **Nicht geprüft:** Bildrate, Gefühl im laufenden Spiel.
In `check_hands` neu und nur für diesen Stil: höheres Dreiecks-Budget.

**Echte Hände, zweite Runde** (Rückmeldungen: „einen Ticken dicker“, „überlagern sich die Daumen“, „sitzen nicht menschlich um die Waffe“, „packen in das Modell rein“, „jeder hält die gerade“). Hände dicker, Waffen auf echte Größe, alle Waffengriffe
neu gerechnet (`tools/fit_grips.py`), Unterarm in Verlängerung der Waffe, Arm weiter gestreckt. `check_hands` misst jetzt gegen die sichtbare Waffe, höchstens 5 mm; die Ausnahme von 21 mm ist weg, dafür neu: Daumen dürfen sich nicht schneiden.

**Fertig: Stich- und Schusswunden** (Nachträge: „Und die bluten dann die ganze Zeit.“, „Bitte auch Schusswunden hinzufügen“). Schnitt am Einstich, Loch am Einschuss (Schrot blutet in einen gemeinsamen Fleck), Fleck läuft nach unten, Tropfen und Spur, bis jemand hilft (`godot/docs/blut.md`). Die Überlebenschance ist unverändert.
**Fertig: Blut neu** („das Blut sieht noch zu schlecht aus“): neue Bilder mit Dicke und Glanz für Flecken, Lachen, Wände, Tropfen, Spuren und Kleidung, Tropfen im Flug statt eckiger Splitter (`godot/docs/blut.md`, „Bilder und Material“).
**Fertig: mehr Spuren und Schrot** („noch mehr so Fußspuren und Schmierer und Flecken und dass es so mehr spritzt bei der Shotgun“): `godot/docs/blut.md`, „Durch Blut laufen und Schrot“.
Fremde Dateien klein berührt: `gore.gd`, `pedestrian.gd`, `shot.gd`, `hand_smoke.gd` (Handgelenk beim Rauchen gerader, gilt für alle Stile).
**Gesehen:** Standbilder und Bildfolgen ohne die Stadt. **Nicht geprüft:** Bildrate, Klang, Gefühl im laufenden Spiel.

### Session H „Bordsteine, Straßen, Fahrdienste“ (23.12.2026)

**Gemacht:** Bordsteine in der Nähe aus einzelnen Steinen mit Fugen, Rundung, Höhenunterschieden, Abplatzern, Rissen, Moos, Gras und Laub, dazu eine zweireihige Rinne mit Teernaht; Ecken und Inseln haben einen Radius, kleine Inseln keine
Rinne mehr; Asphaltrisse feiner und seltener (`godot/docs/bordsteine.md`). Fahrdienste „Rüber“ und „Flitz“ mit Folie, Leuchtschild, Halt am Rand und Fahrgästen, die durch die aufschwingende Tür ein- und aussteigen
(`godot/docs/fahrdienste.md`). Tüte im Wind als dünne Folie, höchstens eine, nur bei trockenem Wind (`godot/docs/kleinleben.md`).

**Meinung des Spielers zu den ersten Bildern:** „schon besser, aber denen fehlt noch ein bisschen das Detail.“ Daraufhin Körnung, Dellen, Haarrisse, Gummiabrieb, Flechten, Kaugummi, Gras und Laub ergänzt. Danach hat er die
Bordsteine freigegeben, die Texturen an der Seitenfläche aber noch beanstandet. Die Steine haben jetzt echten Granit (freies Feld 15 im Sammelbild der Materialien); **damit hat er sie am 23.12.2026 für die ganze Karte freigegeben.** Zu sehen sind sie nach dem nächsten Weltbau (Session B).

**Für Session B (Welt bauen):** `tools/build_world.py` rundet jetzt selbst. Danach, vor dem `--import`: `python3 godot/tools/curbs.py` (braucht scipy) und `data/curbs.bin` mit `ground.glb` zusammen einchecken. Ohne die Datei sieht alles aus wie bisher.

**Offen:** Die 130 Absenkungen aus `build_world.py` liegen fast alle unsichtbar im Gehweg, die wenigen sichtbaren wirken aufgesetzt; richtig abgesenkte Stellen ändern Kollision und Wegenetz und sind deshalb nicht gebaut. Der Grundriss an Ecken
ändert sich durch die Rundung um wenige Zentimeter bis Dezimeter (Höhe und Machart der Kollision bleiben). Gesehen wurden nur Standbilder, Klang und Bildrate hat niemand geprüft.
**Gesehen:** Bildfolgen ohne die Stadt bei Tag und Nacht, dazu Standbilder am Platz im Stehen, mit Rausch im Bild und vom Boden aus. **Nur gemessen:** Mundstück am Mund, Flamme an der Spitze, Finger am Joint, Heilung, Abbruch. **Nicht geprüft:** Klang, Bildrate.
Beobachtet, nicht geändert: `tools/check_extra.gd` lässt sich schon länger nicht mehr übersetzen (`GameState` in `safety_net.gd` fehlt dort); beim Aufstehen bläst die Unschärfe helle Lampen zu weißen Bällen auf.

**Geprüft** (mit neu gebautem Boden, der nicht eingecheckt ist): `check_world`, `check_streets.py`, `check_crossing`, `check_driving`, `check_finds`, `check_riders`, `check_buses`, `check_carfire`, `check_saves`, `check_systems`, `check_together`, neu
`check_curbs` (22) und `check_ride_hail` (40) ohne Fehler. `check_traffic` hat einen Fehler in der Zeitprüfung (unter 1,5 ms je Bild), der alte Stand auf demselben Rechner auch. `check_life` schwankt bei „Knoten nach zehn Wechseln“: zuletzt
fehlerfrei, in früheren Läufen verfehlt, auch vom alten Stand. Auf dem eingecheckten Stand (alter Boden, ohne `curbs.bin`) liefen `check_together`, `check_buses`, `check_riders`, `check_systems` und `check_ride_hail` noch einmal ohne Fehler.

**Rechenzeit** (`perf_stress.gd`, alt gegen neu zugleich gemessen, Mittel je Bild): ruhig 12,1 → 11,7 ms, Menge 17,7 → 18,4 ms, Fahrt 11,5 → 11,3 ms, also im Rahmen der Streuung. Dreiecke im Bild plus 1 bis 9 % (`census.gd`). Das sagt nichts über die Bildrate.
### F „Kontakt“ (Zweig `claude/f66-kontakt`, 23.12.2026)

**Behoben**
- *Räder fallen ohne Berührung um:* Vorher in 64 von 64 Vorbeifahrten. Jetzt zählt nur das gezeichnete Blech (ohne Spiegel). 724 Vorbeifahrten mit elf Spielerautos, Bus, Löschfahrzeug und Verkehr: keins fällt unberührt, keins bleibt
  trotz Berührung stehen.
- *Immer der gleiche Schaden:* Je Stelle, Richtung und Tempo eine eigene Folge (Lenker schief, Achter, geknickte Gabel, krummer Rahmen, Laufrad ab und rollt weg, in zwei Teilen), dazu Sattel, Klingel, Kette. Beim Rad 23 deutlich
  verschiedene Ergebnisse aus 30 Treffern. Gilt auch für E-Roller, Mofa und Motorrad.
- *Räder steckten im Boden* (auf den Bildern gefunden, alter Fehler beim Hinfallen und neuer beim Verbiegen): werden herausgehoben, die Prüfung misst es jetzt mit.
- *Dach im Hof Elsaßstraße* (Rückmeldung zwischendurch): Das weiße Haus hinter den Tonnen trägt jetzt, dazu Vordach, Garagendach und ein Mauerstück.
- *Schirme vor den Läden* (Nachtrag): Alle 33 Sonnenschirme sind jetzt umfahrbar. Sie wackeln beim Anrempeln, kippen, knicken, reißen vom Fuß ab oder verlieren das Dach, je nach Tempo; auch bei einer Explosion und mit dem Zweirad.
  Dazu alle Auslagen (Tafeln, Kleider, Blumen, Obst, Zeitungen, Grabbelkisten), Müllsäcke und Kartons, die bisher feste Mauern waren. `check_contacts` meldet jetzt jedes Ding vor einem Laden ohne Körper und ohne Grund.
- *Tische als Mauer:* Kam ein Wagen sehr plötzlich oder war das Körper-Budget voll, blieb der erste Tisch fest (`check_terrace` war deshalb auch auf dem alten Stand rot). Behoben.
- *Einfrieren beim Warten auf Threads* (beim Prüfen gefunden): Der Hauptthread konnte beim Beenden oder Neuladen ewig warten. Die Haupt-Session hat es gleichzeitig behoben (`PoolWait`), deren Fassung gilt.
- *Leute und Hindernisse* (zweiter Nachtrag): Wer um ein Rad oder einen Kasten herumgeht, wählt nicht mehr die Seite, auf der eine Hauswand steht. Vorher lief er in die Ecke und dann durch das Rad. Die übrigen roten Fälle in
  `check_obstacles` lagen an den Messorten (Kübel schon verrückt, Nachbarrad näher, Leute von angehaltenen Geisterwagen überfahren, Gasse wirklich zu) und sind dort behoben, ohne eine Grenze zu ändern.
- Kontaktregeln als eine Tabelle, `check_contacts` wird bei neuen Dingen ohne Regel rot. Beschreibung: `godot/docs/kontakt.md`.

**Offen**
- Personen trifft noch das alte Rechteck in `scripts/impact/` (Session C); die Umrisse liegen bereit.
- `check_poles --teil=verkehr` ist rot, auf `main` ebenfalls (dort 6 Stellen, hier 4): Verkehr und Streifen fahren an einigen Stellen über Poller, ein Bus durch einen Baum bei (24,9, 98,6).
- `check_traffic` „unter 1,5 ms je Bild“ ist hier und auf `main` rot (Rechner).
- Im Hof bleiben 33 von 2147 kleinen Trittflächen ohne Körper (Grenze der Prüfung: 2 %).
- Der Aufprall selbst kostet einmalig 9 bis 25 ms im Hauptfaden.

**Gesehen:** Schäden an Rad, E-Roller und Motorrad als Standbilder, der Aufprall bei 45 km/h als Bildfolge, beides auf leerer Fläche. **Nur gemessen:** Vorbeifahrten, Mofa, Hof, Verkehr. Niemand hat es live gespielt, keine Bildrate, Klang nicht gehört.
Rechenzeit vorher und nachher gleich (`perf_stress`, ruhig 9,2 und 10,2 ms vorher, 9,9 und 9,6 ms nachher).

**Nachtrag: `check_crossing` (24.12.2026)**
- Vorher auf `main` drei von drei Läufen rot. Ursachen: Das Ausweichen drängte Schlendernde vom Gehweg auf Fahrbahn und Gleis (an der Inselecke -11 / 95 und an anderen Ecken), und dort blieben sie stehen. Busse und Autos zwischen
  45 und 90 m Abstand kannten die Leute nicht, konnten sie aber anfahren. Fahrer rechneten nur mit dem Ort, nicht mit dem Weg. Autos und Wartende warteten am Übergang aufeinander.
- Behoben an der Ursache für die ganze Karte, keine Grenze geändert; neuer Prüfteil `--only=stay`. Beschreibung: `godot/docs/karte.md`, `godot/docs/verkehr.md`.
- Danach fanden die Zehnerreihen noch: Leute liefen minutenlang auf der Stelle gegen Dinge, die dem Wegenetz fehlen (Bänke, Kästen); jetzt gehen sie daran entlang (`_along_wall`). Wer eine Bank nicht erreichte, glitt aus der
  Ferne quer durch die Stadt auf sie, einmal durch eine Bahn. Bus und Wartender blockierten sich gegenseitig. Wer beim Queren versetzt wird, bricht ab. Wer auf der Fahrbahn stehen bleibt, geht nach 2 s weg. Hupen zielt auf den, der im Weg steht.
- Im `check_crossing` läuft `stay` jetzt nach `walk`: Er stellt absichtlich Leute auf die Fahrbahn, das verfälschte die Staumessung. In `check_horn` (Session D) tragen absichtlich auf die Straße gestellte Leute `keep_live`.
- **Ergebnis:** zehn volle Läufe hintereinander grün (31 bis 56 Querungen, Grenze 24; höchstens 1,0 % der Autos im Stau). Eine Garantie für jeden Lauf ist das nicht, der Ablauf ist zufällig.
- **Offen:** `check_traffic` reißt auf diesem Rechner nur die Zeitgrenze 1,5 ms, ohne diese Änderungen genauso. Die Bahn trifft vereinzelt Sanitäter im Gleis. Nichts davon wurde live gesehen.

### D. Feuer und Explosionen (Zweig `claude/f66-feuer`)

**Behoben**
- Feuer ist jetzt eine eigene Gefahr mit Ort und Größe: Spieler und Leute nehmen Schaden nach Abstand (mitten drin 24 je Sekunde, ab 1,9 m neben dem Rand nichts). Kleidung fängt Feuer, Leute rennen brennend los und wälzen sich.
- Jedes brennende Auto explodiert, ob geparkt, im Verkehr, nach einem Unfall oder im Einsatz. Vorher rauchten Unfallwagen manchmal nur, und ab vier Bränden zündete das nächste nie.
- Direkt daneben ist der Knall tödlich, weiter weg wirft er um und verletzt, eine Wand hält neun Zehntel ab. Ins brennende Auto und ins Wrack kann niemand einsteigen. Beamte treten vorher zurück.
- Das Auto brennt sichtbar ab: Der Lack verkohlt vom Motorraum nach hinten, Scheiben und Reifen platzen nacheinander, die Haube springt auf, das Dach sackt ein.
- Es kracht viermal in rund vier Sekunden, und das Modell zerfällt dabei in Haube, Türen, Dach, Klappe, Stoßstangen, Räder, Motor und Sitz. Übrig bleibt ein Gerippe. Beim Bus reißen Dach- und Seitenfelder ab.
- Flammen, Feuerball und Qualm kommen aus einer eigenen Gassimulation statt aus leuchtenden Kugeln.
- Nebenbei: abgerissene Teile lösten beim Wechsel von Tag und Nacht Skriptfehler aus (`main.gd`).

**Gesehen** (nur Bildfolgen, keine laufende Bewegung, keine Bildrate): Brand bei Tag und Nacht, von nah und oben, Knall mit Leuten und Wand, Zerfall, Gerippe von allen Seiten, Bus, brennende Person, Bildrand, Brand in der Stadt.
**Nur gemessen:** Schaden, Deckung, Löschen, Abstand der Beamten, alle Automodelle zerlegt (`check_fire`), Rechenzeit (drei Brände mit Knall: rund 1,5 ms je Bild mehr als die ruhige Lage, vorher rund 1 ms; längstes Bild beim Knall 72 ms, vorher 98 ms). Klänge hat niemand gehört.

**Prüfungen:** `check_fire` (neu), `check_carfire`, `check_physics_plus`, `check_riders`, `check_carjack`, `check_koerper`, `check_car_looks`, `check_body_hits`, `check_mocap`, `check_steps`, `check_saves`, `check_systems`, `check_together` ohne Fehler.
Rot, aber auf dem alten Stand genauso: `check_obstacles` (Leihrad steht 0,62 m daneben), `check_wanted` (Streife sucht am letzten Ort), zeitweise `check_impact` („er ist tot“) und `check_emergency` (Sirene, Linie der Beamten je nach Standort).

**Offen:** Schaufenster und Hausfenster halten der Druckwelle stand, Autos des fahrenden Verkehrs bekommen keine kaputten Scheiben. Zweiräder brennen nicht. Echte Fotos brennender Autos konnte ich nicht ansehen (Bildseiten gesperrt), das Aussehen kommt aus der Simulation.

**Für andere Sessions:** Löschen nur über `fire_douse` (Beschreibung in `godot/docs/autobrand.md`), weitere Druckwellen eines Autos heißen `vehicle_blast`. Kinder von `main.vehicles` sind nicht nur `Vehicle`.

### Session E „Rettungsdienst und Feuerwehr“ (Zweig `claude/f66-rettung`, 24.12.2026)

**Gebaut** (Beschreibung: `godot/docs/rettung.md`)
- **Rettungsdienst:** Hecktüren auf, Rucksack und Defibrillator holen, hinknien, untersuchen, verbinden. Schwer Verletzte kommen zu zweit auf die Trage, werden zugedeckt und eingeladen; wer sonst stürbe, wird wiederbelebt. Tote werden
  untersucht, mit einem Tuch zugedeckt und von einem zweiten Wagen abgeholt.
- **Feuerwehr:** Rollläden auf, Schlauch vom Wagen ziehen, zu zweit löschen, Kegel stellen, Schlauch einrollen, alles zu, abfahren. Kleine Brände mit dem Feuerlöscher. Kommt noch ein Knall, bleibt die Mannschaft so lange im Wagen.
- Sieben Aufgaben, alle als Daten: Aufgabe, Phasen, Schritte je Rolle, Griffe, Plätze. Neuer Rettungswagen mit echtem Innenraum; Geräteräume am Löschfahrzeug. Bewegungen aus freien Aufnahmen (AndyData, 100STYLE, CC BY 4.0, genannt).
  Für Druckmassage und Türgriff gab es keine freie Aufnahme, dort rechnet die Haltung selbst.
- Abbruch bei Angriff, geklautem Wagen, weggelaufenem Verletzten oder fehlendem Weg: Alle sind sofort frei.

**Dabei behoben:** Sanitäter blieben an Bordsteinen und zwischen Terrassenstühlen hängen; angefangene Gesten (kratzen, telefonieren) liefen im Einsatz weiter; der Tritt am Rettungswagen stand über die Flanke hinaus und warf Roller um. Der Wagen zum Abholen eines Toten verlor seinen
Fall, sobald der erste Wagen aus dem Bild fuhr. Während einer Fahndung kam ein zweiter Rettungswagen und nahm der Polizei den Platz für Ersatz weg. Füße rutschen beim Gehen jetzt höchstens 12 % des Wegs (vorher bis 16 %), auch bei 45 Bildern:
Die Schrittlänge richtet sich nach der Körpergröße, und `PedFeet` misst selbst, welcher Fuß trägt.

**Prüfungen auf dem Stand mit eingemischtem `main`, ohne Fehler:** neu `check_rescue` (alle Teile, auch in der Stadt, `ablauf` auch mit 45 Bildern), `check_wanted` (dazu `ems`, `ems2`), `check_wanted_stages`, `check_carfire`, `check_fire`, `check_steps`,
`check_contacts`, `check_traffic`, `check_systems`, `check_together`, `load_all`. In `check_wanted` wartet `ems2` jetzt erst die Abfahrt ab und misst dann das Abräumen.
**Rot:** `check_emergency` mit „Sirene an und zu hören“ (auf `main` in zwei von drei Läufen auch) und „sie stehen in einer Linie“. Letzteres kommt hier jedes Mal, auf `main` in einem von drei Läufen: An einer Stelle am Platz (Spieler bei 46, 72) bleiben Beamte vor ihrem
Platz stehen, auch auf `main`; der neue Rettungswagen setzt den Spieler in der Prüfung nur immer dort ab. In einem von sieben Läufen fuhr dazu ein Mannschaftswagen nicht hinterher. Beides ist Sache der Polizei und hier nicht behoben.

**Offen**
- Auf einem Bahnsteig, hinter Zäunen oder weit weg vom Spieler läuft nur der kurze alte Ablauf.
- Der Wagen hält manchmal weit weg (gemessen: 65 m am Platz), dann laufen die Sanitäter die ganze Strecke. Den Halteplatz wählt der Verkehr.
- Ein ganzer Transport dauert rund zwei Minuten. Ob das im Spiel zu lang wirkt, muss der Spieler sagen.

**Gesehen:** Bildfolgen ohne die Stadt, dazu am Platz der Transport und der Löscheinsatz (dort verdeckte eine Hausecke den Strahl). **Nur gemessen:** Griffe (Hand am Griff unter 3 cm), Füße, Abbrüche, enge Straße, mehrere Opfer. **Nicht geprüft:** Klang, Bildrate, Gefühl im laufenden Spiel.
**Rechenzeit** je laufendem Einsatz, ohne Grafik: im Mittel 45 bis 65 µs je Schritt, einzelne Spitzen 2 bis 3 ms.
