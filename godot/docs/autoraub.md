# Autoraub: Fahrer wehren sich (Auftrag 55, Strang „carjack“)

Fiktives Erwachsenen-Spiel. Der bewaffnete Fahrer trägt einen erfundenen Revolver („Schreckschuss-Revolver „Domspatz““), keine
echten Marken. Keine Kinderfiguren, keine abgetrennten Körperteile, kein Nachtreten als Spielziel. Blut hängt nur am Schalter
`Gore.blood_on` des Überfall-Systems; dieses System erzeugt keines selbst.

## Aufbau

`scripts/carjack/carjack_system.gd` ist das System (Eintrag `carjack` in `SYSTEMS` von `main.gd`, direkt nach `crime`).
Es braucht `traffic` (dort steigt der Fahrer aus), alles andere ist freiwillig: Ohne `crime` gibt es keine Schüsse aus dem Auto
und keine Waffen zum Bedrohen, ohne `carjack` verhält sich der Verkehr wie vorher.

| Teil | Datei | Aufgabe |
| --- | --- | --- |
| Stellwerte | `scripts/carjack/carjack_balance.gd` (`CarjackBalance`) | alle Zahlen, Schalter `ENABLED` |
| Typen | `scripts/carjack/carjack_types.gd` (`CarjackTypes`) | Fahrer-Typ fest aus dem Samen des Fahrzeugs |
| Ringkampf | `scripts/carjack/carjack_grab.gd` (`CarjackGrab`) | reine Rechnung des Balkens (ohne Knoten, getestet) |
| Fall | `scripts/carjack/carjack_case.gd` (`CarjackCase`) | ein Fahrer mit Phase, Zeiten und Ergebnis |
| Anzeige | `scripts/carjack/carjack_hud.gd` (`CarjackHud`) | eigene Ebene im Glas-Look: Balken und Hinweis am Fadenkreuz |
| Ablauf | `scripts/carjack/carjack_system.gd` (`CarjackSystem`) | Phasen, Zeugen, Bedrohen, Ereignisse, Testmenü |
| Haken im Verkehr | `scripts/life/traffic/traffic_system.gd`, `traffic_car_body.gd` | Fahrer-Ereignis mit `claimed`, Auto anhalten und freigeben |

Prüfung: `godot --headless --path godot --script tools/check_carjack.gd` (97 Prüfungen: Verteilung und Balkenrechnung, dann das
Spiel mit `--systems=traffic,crime,carjack`). Läuft ohne Bild und endet immer mit `quit()`.

## Was der Spieler erlebt

**Auto klauen (E am fahrenden Auto des Verkehrs).** Der Fahrer steigt an der Fahrertür aus, und was dann passiert, hängt von seinem
Typ ab. Der Typ steht fest im Samen des Fahrzeugs (gleiche Welt = gleicher Fahrer), nur das Testmenü kann ihn erzwingen.

| Typ | Anteil | Verhalten |
| --- | --- | --- |
| Ängstlich (`scared`) | 30 % | rennt weg, ruft nach 3 s die Polizei (+18 Aufmerksamkeit) |
| Wütend (`angry`) | 30 % | starrt 0,9 s hinterher, rennt zur Fahrertür, packt zu: **Ringkampf** |
| Kämpfer (`fighter`) | 15 % | wie wütend, zieht stärker (×1,25) und schlägt alle 1,3 s durch das Fenster (8 Schaden) |
| Bewaffnet (`armed`) | 5 % | zieht den Revolver, warnt 1 s, schießt alle 1,3 s auf höchstens 24 m, gibt ab 34 m auf |
| Erstarrt (`frozen`) | 20 % | Hände hoch, rührt sich 6 s nicht, rennt dann weg, ruft mit 70 % die Polizei |

**Ringkampf.** Packt ein Angreifer zu (er muss höchstens 1,9 m von der Tür sein, das Auto höchstens 3,8 m/s schnell), zeigt
das HUD einen Balken „Der Fahrer zerrt dich raus!“. Der Balken startet bei 0,40; der Fahrer zieht ihn mit 0,20 je Sekunde nach
unten (wird mit der Zeit stärker). Dagegen:

* **Leertaste oder E hämmern:** +0,075 je Druck (E steigt im Ringkampf nicht aus, die Taste wird verbraucht).
* **Linke Maustaste:** ein Faustschlag auf den Fahrer (+0,20, Schaden wie ein normaler Schlag); mit geladener Waffe im
  Magazin ist es stattdessen ein **Schuss** (+0,50, Schaden 28, kostet eine Patrone, zählt als Schuss und als Verbrechen).
* Wer gewinnt (Balken voll), bleibt im Auto, der Fahrer taumelt und rennt weg (Ergebnis `escaped`). Wer verliert (Balken leer
  oder nach 14 s), wird aus dem Auto gezerrt: 12 Schaden, 1,1 s Taumeln, roter Blitz, der Fahrer steigt wieder ein und fährt
  davon (Ergebnis `pulled_out`). Steigt der Spieler vorher wieder ein, startet der Balken tiefer (0,30).
* Stirbt oder fällt der Fahrer vorher um, ist es `driver_down`.
* Wer sofort Gas gibt, ist weg: Der Wütende braucht erst 0,9 s, und über 3,8 m/s kann er sich nicht festhalten. Ist der Dieb 3,5 s
  weiter als 20 m weg, gibt der Fahrer auf (`escaped`).

**Bedrohen vor dem Klau.** Mit gezogener Waffe (Q) und Zielen (rechte Maustaste) auf ein fahrendes Auto des Verkehrs zeigen
(bis 16 m): Nach 0,5 s hält es an, der Fahrer steigt mit erhobenen Händen aus. Der Hinweis am Fadenkreuz lautet „Fahrer bedroht: E
Auto nehmen, er wehrt sich nicht“. Wer dann E drückt, nimmt das Auto ohne Ringkampf, der Fahrer rennt weg. Senkt der Spieler die
Waffe (oder schaut länger als 2,5 s weg), kippt die Lage: Wütende und Kämpfer greifen an, Ängstliche und Erstarrte steigen
wieder ein und das Auto fährt weiter. Spätestens nach 20 s lassen sie die Hände sinken. Der Bewaffnete lässt sich nicht bedrohen:
Er steigt aus und zielt zurück.

**Geparkte Autos.** Wer ein geparktes Auto klaut, hat Zeugen: Zivilisten im Umkreis von 25 m mit freier Sichtlinie, höchstens
drei. Ihr Typ wird aus einem festen Samen gewürfelt. Wütende Zeugen rennen zum Auto und versuchen dasselbe wie ein Fahrer,
die anderen rufen die Polizei oder rennen weg. Ohne Zeugen (nachts, leere Straße) passiert nichts und es gibt keinen Alarm.

**Nach dem Klau.** Der Fahrer folgt zu Fuß, solange er den Dieb sieht (20 m), und gibt dann auf. Jeder Anruf bringt
Aufmerksamkeit bei der Polizei (nicht öfter als alle 8 s). Gerammte Fahrer (Auto des Spielers rammt den Verkehr) führt das
System ebenfalls, der Typ kommt aus dem Samen.

## Flucht über den Bordstein (Strang carjack2)

**Fehler vorher:** Ein Fahrer, der auf der Fahrbahn aussteigt und flieht, blieb am Bordstein hängen. Die Passanten-Kapsel kann keine
Stufen steigen, die 14 cm hohe Kante war für sie eine Wand; dazu wählte die Flucht Ziele ohne Wegprüfung (liegt das Ziel auf einer
abgeschnittenen Gehweg-Insel, endete der Weg davor und die Figur blieb stehen), und nach `FLEE_TIME` (10 s) wurde aus der Flucht eine Pause.

**Jetzt (alles in `scripts/pedestrian.gd`, für jeden Passanten):**

* **Bordsteinhilfe** (`_curb_help`, `CURB_STEP` 0,22 m): Läuft eine Figur gegen eine Wand und ist deutlich langsamer als gewollt, prüft sie,
  ob sie `CURB_STEP` höher frei weitergehen kann, und steigt hinauf. Eine echte Wand bleibt eine Wand.
* **Fluchtziel mit Wegprüfung** (`_flee_goal`, `FLEE_CANDIDATES` 7 Richtungen um „weg vom Auslöser“): Es zählt der wirklich erreichbare
  Endpunkt des Wegs, gewertet wird der Gewinn an Abstand gegen den Umweg.
* **Mindestabstand `flee_min`:** Wer ihn gesetzt hat, wählt ein neues Ziel, statt nach Ablauf der Zeit oder am Wegende stehen zu bleiben,
  bis er weit genug weg ist. Gesetzt wird er für Fahrer (`CarjackBalance.FLEE_KEEP_AWAY` 60 m, auch im alten Verkehrs-Verhalten ohne
  `carjack`) und für jeden, der auf der Fahrbahn (außerhalb des Gehweg-Netzes) erschrickt (30 m); am Ende der Flucht wird er zurückgesetzt.
* **Fortschrittswache** (`_watch_flee`, `FLEE_PROGRESS_MIN` 1,2 m/s): 0,5 s ohne Fortschritt: neues Ziel und Ausweichen aus; 1,5 s: ein kurzer
  Satz (1,5 m) entlang des Wegs auf einen Punkt des Netzes. Das Ausweichen bremst einen Fliehenden mit `flee_min` nie auf null.
* Das Streaming (`actor_lod.gd`) friert Figuren im Zustand FLEE nicht ein (stand schon in `ACTING`).

**Neu im Autoraub (Schalter `GAWK_ENABLED`):** Wer ein fahrendes Auto klaut, wird von bis zu `GAWK_MAX` (3) Passanten im Umkreis
`GAWK_RADIUS` (15 m) angestarrt (`GAWK_CHANCE` 0,6, fester Würfelstrom der Zeugen); sie bleiben stehen und schauen dem Dieb nach.

**Prüfung:** `tools/check_carjack_curb.gd` (echtes Spiel, echtes Navigationsnetz, acht Orte an der Straße): Jeder Fahrer ist binnen 8 s auf dem
Gehweg, nach 12 s mindestens 30 m weg und steht nie länger als 3 s; dazu erschreckte Passanten auf der Fahrbahn.
Nicht belegt: der Blick auf eine echte Szene (nur Zahlen); Fahrer, deren Fahrerseite an einer Wand steht, und Beifahrer gibt es im Spiel nicht.

## Ergebnis-Ereignis

`carjack_resolved { result: "escaped" | "pulled_out" | "driver_down", driver, vehicle, type }`, genau einmal je Fall.
`driver` und `vehicle` können schon weg sein (`null`).

Weitere Ereignisse (nur zur Information für andere Systeme, etwa Blut oder Missionen):

| Name | Bedeutung |
| --- | --- |
| `carjack_grab` | Ringkampf beginnt: `{driver, vehicle, type}` |
| `carjack_held` | Fahrer wird bedroht: `{driver, vehicle, type}` |
| `carjack_shot` | ein Schuss fiel: `{pos, dir, ped, by: "player" \| "driver", killed \| hit}` |
| `carjack_police_called` | jemand ruft die Polizei: `{pos, type}` |

Der Spieler-Schuss im Ringkampf sendet zusätzlich `weapon_fired` und `crime` (wie ein normaler Schuss). Schüsse des bewaffneten
Fahrers senden **kein** `weapon_fired`, sonst würden Missionen sie als Schüsse des Spielers zählen; die Passanten in 55 m
fliehen trotzdem (eigener Ruf). Ein Blut-System kann `carjack_shot` abonnieren.

## Haken im Verkehr

* `traffic_driver_out` trägt jetzt `{driver, pos, model, vehicle_id, seed, rammed, held, claimed, xf}`. Setzt ein Zuhörer
  `claimed = true`, tut der Verkehr nichts weiter (sonst gilt das alte Verhalten: `DRIVER_ATTACK_SHARE`, Angriff oder Flucht).
* Neue Methoden des Verkehrs (nur über `has_method`/`call` genutzt): `hold_vehicle(body)` hält ein Auto an,
  `keep_held(body)` hält es weiter, `release_vehicle(body)` lässt es weiterfahren, `exit_driver(body)` setzt den Fahrer
  heraus, `take_back_driver(body)` lässt ihn wieder einsteigen, `spawn_standing_car(near)` stellt ein stehendes Auto hin
  (Testmenü). Das Auto-Objekt hat dazu `hold()`, `keep_held()`, `release()`, `exit_driver()`, `driver_back()`, `driver_seed()`,
  `vehicle_id()` und die Eigenschaft `held`.
* Im Überfall-System (`crime_system.gd`) schickt `_on_vehicle_entered` den Besitzer nur noch los, wenn `carjack` nicht geladen
  oder abgeschaltet ist (`enabled`; sonst gäbe es zwei Angreifer, und mit `--carjack=0` fehlte der alte Besitzer).
* Verschwindet das Auto eines bedrohten Fahrers aus dem Verkehr (Ereignis `removed`), streicht der Verkehr den Eintrag in
  `held_drivers`.

## Stellwerte

Alle in `scripts/carjack/carjack_balance.gd`, mit Einheit im Kommentar. Die wichtigsten:

| Wert | Standard | Bedeutung |
| --- | --- | --- |
| `ENABLED` | `true` | Hauptschalter; Startargument `--carjack=0` schaltet nur für diesen Lauf ab |
| `TYPE_SHARES` | 30/30/15/5/20 % | Anteile der Typen |
| `REACT_TIME` | 0,9 s | Wütender starrt erst nach |
| `RUN_SPEED` | 5,6 m/s | Tempo des Verfolgers (Spieler sprintet 7,4) |
| `GRAB_START`, `GRAB_PULL_RATE`, `GRAB_ESCALATE` | 0,40 / 0,20 / 0,06 | Balken des Ringkampfs |
| `GRAB_PRESS`, `GRAB_PUNCH`, `GRAB_SHOT` | 0,075 / 0,20 / 0,50 | Gewinn je Druck, Schlag, Schuss |
| `GRAB_PULL_BY_TYPE` | wütend 1,0, Kämpfer 1,25 | Stärke des Fahrers |
| `PULL_DAMAGE`, `PULL_STUN` | 12, 1,1 s | Folgen des Verlierens |
| `ARMED_DAMAGE`, `ARMED_INTERVAL`, `ARMED_RANGE` | 10, 1,3 s, 24 m | bewaffneter Fahrer |
| `THREAT_RANGE`, `THREAT_HOLD`, `THREAT_LOST` | 16 m, 0,5 s, 2,5 s | Bedrohen |
| `WITNESS_RADIUS`, `WITNESS_MAX` | 25 m, 3 | Zeugen am geparkten Auto |
| `CALL_DELAY`, `CALL_ATTENTION`, `CALL_CHANCE` | 3 s, 18, je Typ | Anruf bei der Polizei |
| `CULL_DISTANCE`, `CULL_NEAR`, `RETIRED_MAX` | 60 m, 25 m, 6 | entkommene Fahrer (vom Verkehr erzeugt) werden weit weg entfernt |

## Testmenü (Pause › Testmenü, Gruppe „Autoraub“)

Fünf Einträge „Auto mit wütendem / ängstlichem / kämpferischem / bewaffnetem / erstarrtem Fahrer erzeugen“: Ein stehendes
Auto mit dem gewählten Typ vor dem Spieler. Dann E zum Klauen, oder Waffe ziehen und zielen zum Bedrohen. Eingehängt über das Ereignis
`cheats_collect` (siehe `testmenue.md`).

## Für Prüfskripte

`cj.forced_type`/`forced_types` erzwingen den Typ, `cj.test_aim` ersetzt Waffe und Zielen beim Bedrohen, `cj.press()` ist
ein Tastendruck im Ringkampf, `cj.strike()` ein Schlag oder Schuss, `cj.hold_up(body)` bedroht ein Auto, `cj.case_of(driver)`,
`cj.cases_in(phase)`, `cj.active_grab()` und `cj.counts` (`escaped`, `pulled_out`, `driver_down`, `held_up`, `witnesses`,
`police_calls`, `shots`) zeigen den Stand.

## Abbruch und Aufräumen

* Tod, Aufgeben, Festnahme und neues Spiel (F9) brechen jeden Fall ab (`_abort_all` → `_restore`): Wer bedroht, zielend oder
  laufend stehen bleibt, wird ein normaler Passant (`_calm`); ein unter Waffengewalt ausgestiegener Fahrer sitzt wieder im
  Auto, das weiterfährt; ein Besitzer-Auto, das gerade davonfährt, wird aus der Welt genommen.
* Abgebrochene Fälle melden kein `carjack_resolved` (nach einem neuen Spiel soll nichts mehr ankommen, was zum alten gehörte).
* Verschwindet das Auto eines bedrohten Fahrers, rennt dieser weg (keine Hände hoch ohne Ende).
* Es läuft immer nur ein Ringkampf (der Balken im HUD gehört ihm); weitere Fahrer warten an der Tür.
* Ein Zeuge hat nie zwei Fälle zugleich. Entkommene Fahrer, die der Verkehr neu erzeugt hat, werden entfernt, sobald sie
  `CULL_DISTANCE` vom Spieler weg sind (oder bei mehr als `RETIRED_MAX` die ältesten, nie näher als `CULL_NEAR`); Passanten des
  Passanten-Verwalters (Zeugen) bleiben immer.

Prüfung der Randfälle: `check_carjack_edge.gd` (Verkehr, Überfälle und Autoraub), mit `-- --nur=autoraub` (System allein),
`-- --nur=ohnecrime` (ohne Überfälle) und `-- --nur=keins` (ohne Systeme).

## Grenzen

* Der Fahrer, der ein Auto zurückholt, fährt es nach 5 s weg und das Auto verschwindet aus der Welt (keine Verfolgung mehr).
* Keine eigenen Blutflecken für Schüsse auf den Fahrer: Das Gore-System des Überfall-Systems kann `carjack_shot` abonnieren
  (noch nicht angeschlossen).
* Räder und E-Roller haben kein Fahrer-Verhalten aus diesem System (Fahrrad-Strang).
* Auf dem Rad oder Roller rennt der Angreifer hinterher, packt aber nicht zu (es gibt nur den Ringkampf im Auto).
