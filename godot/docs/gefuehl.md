# Spielgefühl (Auftrag 56, System `feel`)

Verbindet, was es im Spiel schon gibt, zu einer Stadt, die mitspielt. Code: `scripts/feel/`, Zahlen `feel_balance.gd`, Texte
`feel_lines.gd`, Prüfung `tools/check_feel.gd` (rund eine Minute), Mängelliste `docs/auftraege/56-gefuehl.md`. Jeder Teil ist ein
Kindknoten mit eigenem Schalter in `FeelBalance`; `-- --feel=0` schaltet alle ab, `-- --feel=remarks,sound` lässt nur die genannten.

| Teil | Datei | Was er tut |
|---|---|---|
| `first_day` | `first_day.gd` | Mission „Erster Tag“ im neuen Spiel, Nachrichten und Funk zu den Schritten |
| `remarks` | `remarks.gd` | Passanten kommentieren, filmen, laufen vor Waffen weg |
| `happenings` | `happenings.gd`, Daten `happen_defs.gd` | Zufallsereignisse, in die man eingreifen kann |
| `touch` | `touch.gd` | Dinge zum Anfassen |
| `camera` | `feel_camera.gd` | Kamerafahrt beim Ein- und Aussteigen, Nähe beim Verhandeln und am Handy, Festnahme, Tod, Aufwachen |
| `company` | `company.gd` | leere Straßen und der Hof bekommen Gesellschaft, wer im Weg steht, macht Platz |
| `sound` | `soundbed.gd` | Klangbett, Glocke, Musik bei Fahndung, Herzschlag, Radio-Moderationen |

## Erster Tag

Elf Schritte, `FirstDay.MISSION` im Format von `docs/missionen.md`: aus der Wohnung, zum Büdchen, bei Hein kaufen, verkaufen, ein Kölsch,
Bahn oder Bus, aussteigen, ein Auto nehmen, die Polizei abhängen, nach Hause, hoch in die Wohnung. Sie beginnt 4,5 s nach dem Aufwachen und
nur, wenn das Spiel neu ist (Tag 0, kein Verkauf) und zu Hause anfängt. Prüfskripte starten am Platz und bekommen sie nicht. Scheitern
geht nicht; abbrechen unter L. Solange sie läuft, schweigen die alten drei Hinweise (`TIPS` in `main.gd`).

Zusätzliches Feld je Schritt: `on_start` = Liste aus `["phone", Text]` (Handynachricht von Hein), `["say", Wer, Text]` (Untertitel) und
`["alarm"]` (Fahndung knapp unter zwei Sternen).

**Ohne Sackgassen:** Die Schritte haben den eigenen Typ `story` mit `what` (`leave`, `buy`, `sell`, `drink`, `board`, `ride`, `car`,
`stars`, `home`). Er wartet auf sein Ereignis und sieht zusätzlich am Zustand nach, ob der Schritt schon erledigt ist; was man vorgezogen hat,
wird übersprungen (`StepType.skip`). Dazu:

* Wer ohne Ware und fast ohne Geld dasteht (gestorben, verhaftet, alles ausgegeben), bekommt von Hein 5 g, höchstens dreimal (`HELP_*`).
* Beim Verkaufen wartet immer jemand am nächsten Platz, und die Streife belässt es beim allerersten Deal bei einer Ansage (`patrol.mercy`).
* „Fahr mit“ zählt erst ab 90 m Strecke; steigt man vorher aus, sagt das Ziel, dass man wieder einsteigen soll.
* Kein Auto zu klauen ist erlaubt: Wer weit genug heimgelaufen ist, ist mit dem Schritt fertig, die Flucht vor der Polizei fällt dann weg.
* Der Marker zeigt auf den wartenden Menschen, den nächsten Bahnsteig, den Zapfhahn, das nächste Auto; am Bahnsteig zählt „Bahn in 0:42“.

`tools/play_feel.gd -- --weg=erstertag` spielt alles mit echten Tasten und Klicks durch und nennt die Zeit je Schritt; Fälle:
`--fall=tot|haft|laden|pleite|vorher|ohneauto`, `--bis=<abschnitt>` hört früher auf.

## Nie allein

Ist 2,5 s niemand in 22 m, übernimmt `company` einen fernen Passanten, den gerade keiner sieht, setzt ihn außer Sicht um die Ecke und
schickt ihn vorbei. Im Hof der Wohnung steht auf demselben Weg jemand aus der Nachbarschaft und grüßt. Die Zahl der Figuren ändert sich
nicht. Läuft der Spieler eine Sekunde gegen einen Passanten an (Tor, Haustür, enger Gehweg), geht der zur Seite.

## Sprüche und Filmen

`occasion_now()` sucht, was gerade am meisten auffällt: Fahndung, Auto (Streife, Taxi, Schrott, normal), Rad, blutige Hände, etwas
Schweres in der Hand, dann nach Zufall Geruch (über 60 g dabei), Ruf (ab 25), Regen, Tageszeit. Alle 16 bis 30 s sagt die nächste freie
Figur im Bild und in Sicht einen Satz: Untertitel und Gemurmel am Kopf, keine echte Sprache. Dieselbe Person schweigt danach 75 s, und
niemand redet in einen anderen Untertitel hinein (`sys.quiet()`). Auf Schläge, Unfälle, Anfahren und Autodiebstahl kommt der Satz nach
0,35 bis 1,1 s. Bis zu zwei Umstehende filmen. Wer in 9 m eine gezogene Waffe sieht, läuft (einer je Sekunde).

Besitz: Übernommen wird nur, wer `sys.can_take()` besteht (frei, keine gestellte Szene, kein Fahrgast), danach gehört die Figur wieder dem
Passanten-Manager.

## Zufallsereignisse

Neun Einträge in `HappenDefs.DEFS`: Streit um den Parkplatz, Taschendieb, Panne, umgekippte Person, Kontrolle bei anderen, fremder Deal,
Straßenmusik, Tourist auf Domsuche, jemand findet nicht heim. Eins entsteht frühestens 35 s nach dem Start, danach alle 70 bis 130 s, 20
bis 48 m entfernt (unter 30 m nur hinter dem Rücken), höchstens eins zur Zeit, nie bei Fahndung, drinnen oder am Steuer. Auf der Karte
steht „Da ist was los“. Ab 15 m hört man die Leute, E öffnet die Auswahl. Ohne dich geht die Sache nach der Zeit in `after` aus.

Ein neues Ereignis ist ein Eintrag mit `hours`, `weight`, `cast`, `lines`, `after`, `choices`; die Folgen sind kleine Befehle (`say`,
`dirty`, `clean`, `grams`, `rep`, `crime`, `star`, `fight`, `brawl`, `run`, `go`, `rescue`, `chance`, `end` …, Liste im Kopf der Datei).
`HappenDefs.problems()` prüft die Daten, `check_feel` spielt jede Antwort jedes Ereignisses durch.

## Dinge zum Anfassen

| Ding | Wirkung |
|---|---|
| Zigarettenautomat (9) | Schachtel für 8,50 €; **U** raucht eine: die Streife achtet weniger auf dich |
| Bank | Hinsetzen: Uhr neunmal so schnell, Gesundheit steigt, eine Bewegungstaste steht auf (Aufstehen auf einer Kurve, `RISE_TIME`, Auftrag 63) |
| Klingel (1331) | Gegensprechanlage antwortet, nachts anders; manchmal wird eine Bestellung daraus |
| Papierkorb | einmal am Tag je Korb nach Pfand suchen; die Flasche kommt in die Pfandtüte von `finds` |
| Mülltonne (30) | Versteck für 60 g, dasselbe Fenster wie der Schrank zu Hause |
| Hydrant (27) | Hände waschen: Blut geht ab |
| Kölsch am Büdchen | 1,80 €, heilt 8; ab dem fünften in einer Stunde dreht sich alles |
| Radio am Büdchen | Sender wechseln |
| Taxi-Rufsäule (3) | Fahrt für sauberes Geld: Büdchen, Wohnung, Bonner Straße, Alteburger Straße; nicht bei Fahndung |
| Bahn, Bus, Rad | gab es schon (`bahn.md`, `zweiraeder.md`) |

Die Modelle (Automat, Rufsäule, Radio, Fässchen mit Kranz, Fronten der Automaten an den Haltestellen) baut `feel_models.gd` aus
Grundformen, je Ding ein Netz im Licht und eins, das leuchtet. Steht jemand zum Reden dichter am Fadenkreuz als ein Ding, geht der Mensch
vor (`_people_first`).

Fünf Körper aus einem Vorrat wandern alle 0,35 s auf die nächsten Punkte. Sie liegen auf der Ebene `1 << 6`, die nur der Blickstrahl des
Spielers sieht, und stehen deshalb niemandem im Weg. Ein neues Ding: `add_point(art, ort, kennung)`, Eintrag in `RADII`, `hint_of`, `use`.

## Übergänge, Klang, Licht

* Die Zwischenkamera übernimmt beim Einsteigen 0,62 s, beim Aussteigen 0,5 s und gibt sofort ab, wenn jemand eine andere Kamera setzt.
* Festnahme (1,1 s): Der Blick geht zum Beamten, dann auf die Hände, danach blendet der Kern ab. Am Boden zieht sich das Bild über 5 s
  zusammen. Aufwachen: Lider auf, zu, auf, der Blick kommt von der Decke, man steht auf (2,6 s). Handy: Das Bild rückt etwas näher,
  das Gerät kommt gekippt aus der Hand. Aufgerufen werden `arrest_shot` und `wake_shot` von `main.gd` (`_feel_shot`).
* Panne: Beim Anschieben rollt der geparkte Wagen in vier Schüben bis zu 2,4 m dorthin, wo mehr Platz ist, dann springt er an.
* Klangbett: Stimmen nach Zahl der Leute in 24 m, Kneipe am Ort der nächsten Tür (abends), Vögel am Morgen, Rhein ab 190 m vor dem Ufer,
  Nacht. Was nicht zu hören ist, läuft nicht. Dazu schlägt von 7 bis 22 Uhr eine Glocke.
* Musik bei Fahndung: drei gleich lange Spuren in einem `AudioStreamSynchronized`, Bass ab Stern 1, Schlagzeug ab 2, Fläche ab 3.
  Abschalten im Pausenmenü („Musik bei Fahndung“).
* Am Boden: Effekte und Umgebung dumpf (Tiefpass 520 Hz), Herzschlag; unter 30 Gesundheit leiser Herzschlag. Verhaftung: Handschellen.
* Radio: Moderation 3 s nach dem Einschalten, dann alle 34 bis 60 s, nach Lage (Fahndung, Unfall, Regen, Nacht, Ruf).
* Licht (`day_night.gd`): kräftige warme Sonne vor dem Untergang (`GOLD_SUN`), Nacht heller und kaum noch blau (`AMBIENT_NIGHT`, `MOON`).

## Ereignisse

Hinaus: `feel_remark {kind, ped, text}`, `feel_filmed {ped, pos}`, `happening_started {id, pos}`, `happening_ended {id, pos, outcome}`,
`feel_used {what}`. Hinein: `punch_hit`, `melee_hit`, `vehicle_hit_ped`, `vehicle_crashed`, `vehicle_entered`, `vehicle_exited`,
`player_bloody`, `player_washed`, `home_entered`, `mission_step`, `game_ready`, `cheats_collect` (Gruppe „Gefühl“ im Testmenü).
