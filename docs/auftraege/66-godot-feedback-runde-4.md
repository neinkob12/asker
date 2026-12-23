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
