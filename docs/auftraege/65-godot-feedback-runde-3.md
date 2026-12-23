# Auftrag 65 (Godot): dritte Rückmeldung vom Probespielen, fünf Sessions (23.12.2026)

Der Spieler hat den Stand vom 23.12.2026 gespielt. Lob: „Gefällt mir wirklich alles, was du gekocht hast.“ Seine Worte stehen kursiv. Beschleunigung der
Autos bleibt ausdrücklich, wie sie ist (*„Beschleunigen ist gut“*).

## Regeln für alle fünf

- **Zuerst lesen:** `CLAUDE.md` (Abschnitte Godot), `godot/README.md`, diesen Plan und die genannten Beschreibungen unter `godot/docs/`.
- **Höchstens zwei Subagents je Session**, nur wenn sie Zeit sparen; Opus, mittlerer Aufwand.
- **Erst nachstellen und messen oder filmen**, dann ändern, dann dasselbe noch einmal zeigen. Bewegung immer als Film oder Bildfolge ansehen, nie nur Zahlen.
- Beim eigenen Thema bleiben. Dateien anderer Sessions (Tabelle) nur anfassen, wenn es nicht anders geht, dann klein, und im PR nennen.
- **Nur Session D baut die Welt neu** (`placement.json`, `assets/world/`, Wegenetz, Fassaden). `tools/check_placement.py` baut ebenfalls die Welt: nur D.
- Läuft auf „hoch“ genauso flüssig wie vorher: `tools/census.gd` und `tools/perf_stress.gd` vorher und nachher. Nie eine Bildrate behaupten.
- Namen und Marken erfunden, keine Logos, keine echten Personen. Low-Poly-Stil bleibt. Fremdes Material in `scripts/credits.gd` und `assets/LIZENZ.md`.
- Prüfungen: `load_all -d`, `check_systems`, `check_together`, die des eigenen Systems und eine neue für den eigenen Fall. Keine Prüfung lockern.
  Höchstens drei bis vier Läufe ohne Bild nebeneinander, mit der ganzen Stadt im Bild höchstens zwei (je rund 5 GB).
- Schwankt schon länger: `check_obstacles` (bike_*), `check_crossing`, `check_shops` (Bauzeit), `check_emergency`, `check_carjack_curb`, `check_scenarios`,
  `check_rest`, `check_chase`, `check_monkey`, `check_riders`, `check_traffic` (Zeitgrenze). Rot auf `main` ist nicht dein Fehler, aber vergleichen.
- Am Ende: Beschreibung unter `godot/docs/` nachziehen, kurzer Absatz in `CLAUDE.md`, Bericht unten, Commit, Push auf den eigenen Zweig, Draft-PR gegen `main`,
  Meldung an die Hauptsession: was behoben ist, was offen ist, was nur gemessen und nicht gesehen wurde. **Nicht selbst mergen.**

## Aufteilung

| Session | Themen | Zweig | Hauptdateien |
|---|---|---|---|
| A „Körper“ | 1 Tote reagieren, 2 Anfahren, 3 Trefferflächen | `claude/f65-koerper` | `ragdoll.gd`, `pedestrian.gd`, `scripts/impact/`, `scripts/crime/gore*.gd`, `wound_site.gd` |
| B „Waffen“ | 4 Schießgefühl, 5 Handy-Hintergrund | `claude/f65-waffen` | `scripts/hand*.gd`, `scripts/weapons/`, Schützenseite in `crime_system.gd`, `player.gd` (Kamera), Waffentöne |
| C „Polizei“ | 6 interne Stufen, 7 Nachschub, 8 Minikarte | `claude/f65-polizei` | `scripts/wanted/`, `patrol.gd`, `scripts/game/minimap.gd` |
| D „Stadt“ | 9 Müll, 10 ganze Karte wie der Platz, 11 zwei Bildfehler | `claude/f65-stadt` | Welt-Werkzeuge in `tools/`, `clutter.py`, `scripts/finds/`, `data/`, `assets/world/` |
| E „Bahn und Straßendinge“ | 12 Bahn innen, 13 E-Roller, 14 Laternen | `claude/f65-bahn-dinge` | `tools/build_transit.py`, `transit_kit.py`, `scripts/life/transit/`, `scripts/obstacles/`, `two_wheeler.gd` |

Nachtrag am selben Tag: Session F „Läden ohne Ladebild“ (die Session aus Auftrag 62 B) baut alle betretbaren Läden um den Platz so um wie Kiosk, Bäckerei und Café
(*„Bitte macht das schon mal für alle Läden in der Umgebung vom Chlodwigplatz“*): zuerst 33 bis 100 m, dann die übrigen (110 insgesamt). Ihr Zweig kommt nach D auf `main` und baut die Welt dann einmal neu.

## A „Körper“

**1 Tote reagieren.** *„Sobald die einmal tot sind, kann man nicht mehr wirklich auf die einschießen oder einstechen. Die liegen da ein bisschen dumm rum.“* Ein liegender Körper (tot,
bewusstlos, gestürzt) nimmt Schüsse, Stiche, Hiebe, Tritte und Würfe an: Stoß am getroffenen Körperteil in Trefferrichtung, Wunde an der richtigen Stelle, Blut nach der eingestellten
Stufe (auch „aus“ muss gut aussehen), Ton. Autos, Bahn und Räder rollen spürbar darüber und verschieben ihn. Er liegt natürlich: folgt Bordstein und Treppe, keine starren oder
durchgestreckten Haltungen, nichts steckt im Boden. Kein zweiter Kill und keine zweite Meldung für einen Toten. Körper schlafen in Ruhe und kosten dann nichts.
**2 Anfahren.** *„Wie man Leute anfährt, macht von der Physik noch keinen Sinn. Die fliegen einfach so weg.“* Tempo, Höhe und Bauform des Autos entscheiden: langsam = stolpern oder umgestoßen, mittel = Beine weg, auf
die Haube, seitlich oder nach vorn herunter, schnell = über Dach oder nach vorn, dann rollen und rutschen mit Reibung. Hohe Wagen (Bus, Van) stoßen um statt aufzuladen. Streifschuss
dreht. Richtwerte: Der Körper wird nie schneller als das Auto, fliegt nicht wie ein Ball hoch, Wurfweite passt grob zu bekannten Unfallwerten (30 km/h rund 5 bis 8 m, 50 km/h rund 13 bis 18 m,
Quelle selbst prüfen). Das Auto spürt es (kleiner Ruck, Delle, Scheibe). Gemessen als Tabelle über Tempo × Wagenart × Trefferpunkt und als Film angesehen.
**3 Trefferflächen.** *„Auch Hitboxen musst du nochmal überarbeiten.“* Trefferflächen je Körperteil hängen an den Knochen und passen in jeder Haltung (stehen, rennen, sitzen, ducken, klettern, liegen) und
jeder Statur zum gezeichneten Körper; Kopf, Rumpf, Arme, Beine zählen verschieden. Schüsse neben dem Körper treffen nicht, Schüsse auf sichtbare Haut treffen immer. Nahkampf ebenso.
Auch Fahrer hinter der Scheibe und Leute auf Rädern. Prüfung: Strahlenraster gegen das gezeichnete Netz, Abweichung als Zahl vorher und nachher, dazu ein Bild mit sichtbaren Flächen.

## B „Waffen“

**4 Schießgefühl.** *„Die Schießanimationen, besonders bei der Minigun, sehen noch nicht realistisch genug aus. Da müsste man Feedback bekommen, dass die Waffe auch schießt. Ich brauche irgendeinen Pushback.“* Mit
„Minigun“ ist die MP gemeint (eine Minigun gibt es nicht). Für jede Schusswaffe eigene Wucht: Waffe stößt in die Hand zurück und steigt, Arme federn, Kamera bekommt einen kurzen Ruck und wandert bei
Dauerfeuer nach oben und leicht seitlich, erholt sich danach; Streuung wächst und fällt. Verschluss läuft sichtbar, Hülsen fliegen und klingen, Mündungsfeuer je Schuss anders mit Licht auf Umgebung
und Händen, Rauch nach langem Feuer, Leerklick. Einschläge je Material (Putz, Blech, Glas, Holz, Asphalt) mit Staub oder Funken. Ton mit Wumms, kein gleicher Klang zweimal, Hall in Gasse und Innenraum anders. Fadenkreuz geht auf,
klares Trefferzeichen. Stärke des Wackelns im Pausenmenü einstellbar. Auch beim Schießen aus dem Auto. Bei 30, 60 und 144 Bildern je Sekunde gleich. Zuerst die MP, als Film vorher und nachher, dann die übrigen.
Nachlade-Zeiten und Töne nur zusammen ändern (`haende.md`), `check_hands` und `check_ego` laufen lassen. Was der Treffer am Körper macht, gehört A.
**5 Handy.** Das Handy in der Hand (`assets/items/`, `build_item_textures.py`) zeigt noch ein lila-pinkes Bild: auf Petrol mit Messing wie `ui_style.gd`.

## C „Polizei“

**6 Interne Stufen.** *„Es kommen schon bei 2 Sternen manchmal 5, 6 Wägen. Mach ein Subsystem mit mehr internen Stufen als 5. Der Spieler kriegt nur 1 bis 5 angezeigt, aber intern wird je nachdem, wie schlimm es ist, mehr Polizei
geschickt.“* Zuerst herausfinden, woher die vielen Wagen bei 2 Sternen kommen (`CARS_BY_LEVEL` sagt 1; also Funkruf, Meldungen, normale Streifen, Sperren, abziehende Wagen?). Dann eine feine Lagestufe (Vorschlag 12 bis 15,
als Datentabelle) aus Tat, Opfern, toten Beamten, Dauer und Waffe; daraus die Sterne und genau **eine** Obergrenze für alle Einsatzwagen in der Nähe. Richtwerte: 1 Stern Fußstreife, höchstens 1 Wagen; 2 Sterne 1 bis 2; 3 Sterne 3 bis 4; 4 Sterne 5 bis 6
mit einem Mannschaftswagen; 5 Sterne 7 bis 9 mit zwei bis drei. Anfahrt gestaffelt, aus verschiedenen Richtungen, ohne Stau.
**7 Nachschub.** *„Wenn man Polizei umbringt, müssen neue Mannschaftswägen kommen, das darf nicht sofort aufhören. Dann muss das zu einem noch höheren Fall werden.“* Jeder tote Beamte hebt die Lage deutlich; ausgefallene Beamte und Wagen werden ersetzt, in Wellen
mit kurzer Atempause, solange du gesehen wirst. Leere und zerstörte Wagen zählen nicht mehr als Einsatz, sonst kommt kein Nachschub. Entkommen bleibt möglich und fühlt sich verdient an. Obergrenze der Figuren wegen der Leistung halten: alte Wagen und Tote weit weg räumen.
**8 Minikarte.** *„Tote Cops sind noch auf der Minimap verzeichnet.“* Tote und bewusstlose Beamte, zerstörte und verlassene Wagen verschwinden sofort von Minikarte und großer Karte. Auch andere Punkte (Kunden, Kontakte) darauf prüfen.

## D „Stadt“

**9 Müll.** *„Die Stadt ist ein bisschen zu sehr zugemüllt an manchen Stellen. Dann eher eine Mülltonne, in der Müllsäcke drin sind, die man umfahren kann. Das ist noch ein bisschen übertrieben.“* Loser Müll auf rund ein Viertel, nur noch an glaubwürdigen Stellen (Büdchen, Haltestelle,
Container), nie als Teppich an Ecken. Stattdessen einzelne Tonnen und Rollcontainer mit sichtbaren Säcken darin, die beim Anfahren kippen und Säcke verlieren (Körper und Bruch über `obstacles`, mit E absprechen). Münzen und Fundstücke aus `finds` bleiben erreichbar. Zählung vorher und nachher.
**10 Ganze Karte wie der Platz.** *„Ich würde mir wünschen, dass du die gesamte Map nochmal so aufbaust wie Richtung Chlodwigplatz … damit es wirklich so aussieht, ohne dass ich das händisch abfotografieren muss.“* Zuerst messen, was der Platz und die Severinstraße haben und der Rest nicht (Fronten, Möbel, Bäume,
Beläge, Markierungen, Schilder, Eckhäuser, Grün, Höfe), je Straße als Tabelle und Bild. Dann Straße für Straße angleichen, die wichtigsten zuerst: Bonner Straße, Karolingerring und Ubierring, Merowinger- und Elsaßstraße, Alteburger Straße, Rheinufer, danach die Nebenstraßen. Alles als Daten und Regeln, nicht von Hand
verstreut. Nach jedem Abschnitt Vorher-nachher-Bild auf Augenhöhe.
Quellen: Overture und OpenStreetMap wie bisher. **Google Street View nicht:** Googles Bedingungen verbieten nach unserem Stand, daraus Daten oder 3D-Modelle abzuleiten. Freie Alternativen (Straßenfotos von Panoramax, Mapillary, Wikimedia Commons;
Gebäude und Luftbilder von Geobasis NRW) nur, wenn das Netz sie zulässt, und nur mit geprüfter Lizenz. Fotos sind reine Vorlage: nie als Textur, nie ins Repo, keine Personen, Kennzeichen oder echten Ladennamen übernehmen. Ist eine Quelle gesperrt, nicht umgehen, sondern melden und mit den vorhandenen Daten weitermachen.
Reihenfolge beim Bauen steht in `CLAUDE.md`. Dateigröße im Blick behalten: erzeugte Dateien nur am Ende eines Abschnitts committen.
**11 Zwei Bildfehler.** Aufstelltafeln vor Kneipen („Hück“) zeigen auf einer Seite Spiegelschrift. In der Severinstraße (Bild `haus_tag` aus `shot_grafik.gd`) ist neben einem Erker ein schmaler Spalt, durch den man den Himmel sieht: Ursache suchen, alle Erker prüfen.

## E „Bahn und Straßendinge“

**12 Bahn innen.** *„Das Model von innen von der Bahn muss nochmal überarbeitet werden, das sieht noch ein bisschen schlecht aus im Gegensatz zu all unseren anderen 3D-Models.“* Innenraum neu auf dem Stand der Läden (`laeden-innen.md`): Sitze mit Schale und Polster, Stangen mit Rundung und Schellen, Halteschlaufen, Türen mit Dichtung und Taster,
Decke mit Lichtband und Klappen, Boden mit Struktur und Kanten, Gelenk mit Balg, Anzeigen, Entwerter, Mülleimer, Aushänge (erfunden), Fahrerkabine. Echte Materialien, benutzt, aber geputzt. Der Bus bekommt dieselben Teile. Sitzplätze, Türmaße, Einstiegshöhe und Fahrgäste müssen weiter passen (`check_transit`,
`check_transit_ride`, `check_stops`, `check_sit`). Bilder aus Sicht eines Stehenden und Sitzenden.
**13 E-Roller.** *„Man buggt, wenn man gegen zum Beispiel einen E-Scooter fährt auf der Straße, der müsste kaputt gehen, da müsste man drüber fahren können.“* Nachstellen bei 10 bis 120 km/h, frontal, seitlich, liegend. Leichte Dinge (E-Roller, Rad, Mofa, Schild, Eimer, Stuhl) dürfen ein Auto nie aufhalten, anheben oder einklemmen:
Sie gehen kaputt (Teile, Funken, verbogen), das Auto fährt mit kleinem Ruck darüber oder schiebt sie weg. Auch für Verkehr, Polizei und Bus. Der Wagen darf dabei nicht springen, sich nicht drehen und nicht hängen: als Prüfung.
**14 Laternen.** *„Straßenlaternen dürfen nicht einfach aus dem Boden rauskommen, sondern müssen wirklich demoliert werden.“* Je nach Tempo: angestoßen = Delle und schief, mittel = Mast knickt am Fuß und hängt am Stumpf, schnell = reißt über dem Fuß ab. Immer bleiben Fuß und gezackter Stumpf mit Kabeln stehen, das Licht flackert und
geht aus, Lampenglas splittert, Funken, Metallgeräusch, das Auto bekommt eine passende Delle. Umgestürzte Masten liegen als Hindernis da und man kommt mit dem Auto drüber oder dran vorbei. Schilder, Briefkästen und Eimer nach demselben Muster (verbiegen, reißen, Inhalt fällt heraus).

## Berichte

(Jede Session trägt hier einen kurzen Absatz ein.)

### B „Waffen“ (Themen 4 und 5)

**Stand:** Schießen drückt jetzt. MP, Pistole, Revolver und Schrotflinte haben eigenen Rückstoß in Hand, Arm und Blick (Pausenmenü „Rückstoß“: sanft,
normal, stark), ein Mündungsfeuer, das jedes Mal anders aussieht, Rauch, fallende und liegende Hülsen, Einschläge je Material mit Staub, Splittern oder Funken,
neue Knalle (fünf bis sechs Fassungen) mit Hall für Straße, Gasse, Raum und Station, ein stoßendes Fadenkreuz und ein klares Trefferzeichen; auch aus dem Auto.
Das Handy-Bild ist Petrol mit Messing. Beschreibung: `godot/docs/waffen.md`, „Schussgefühl“.

**Beim Prüfen gefunden und behoben:** Der erste Entwurf der MP wanderte bis 10° hoch und schoss im Dauerfeuer über alle Köpfe (`check_arms_all`), jetzt höchstens 4,4°.
Das Mündungslicht ließ bei Tag ganze Fassaden flackern, jetzt weniger als halb so stark.

**Prüfungen:** neu `check_gunfeel` (42/0: gleich bei 30, 60 und 144 Bildern, Gegenhalten, Feuer, Hülsen, Materialien, Hall, Klänge). In `check_soundtest` stehen die Maße des neuen
Pistolenknalls (0,42 s, −1,6 dB, enger gefasst als vorher). `check_climb` braucht `--fixed-fps 60`, sonst meldet es 23 Fehler, auch im alten Stand.
Ohne Fehler: `load_all` (356 Skripte), `hands` 449, `ego` 158, `arms` 192, `arms_edge` 75, `arms_all` 15, `crime` 72, `gore` 103, `carfire` 31, `items`, `actions` 133, `actions_edge` 44, `systems` 24,
`together` 60, `figures` 76, `impact` 81, `wanted` 79, `police2` 52, `cheats` 49, `hud` 72, `look` 32, `graphics` 24, `feel` 73, `saves` 126, `soundtest` 28, `events` 5, `freed`, `climb` 149, `brawl` in vier Teilen (20).
Tonmessung: 71 Waffenklänge ohne Mangel. `check_hands` misst auch Zeit und riss unter voller Last einmal 1 ms, allein ist es sauber.

**Last (alt gegen neu, Rechenzeit je Bild ohne Grafikkarte):** ruhig 13,0 / 12,6 ms, Schüsse in die Menge 20,4 / 20,3 ms; Zeichenaufrufe am Platz geschätzt 1592 / 1591. Alle Teilchen zugleich kosten 0,3 ms.

**Zweite Runde (Rückmeldung des Spielers: „zu sehr Game-artig“, „deutlich weniger“):** Freie Animationen gesucht und eine ausgemessen (DJMaesen, CC BY 4.0):
13° nach unten, federt über eine Sekunde nach, Schlitten 130 ms; nicht übernommen. Stattdessen nach echten Verhältnissen gebaut: Stoß in 30 ms, ruhig zurück, Feuer ein
Bild lang als kleiner Gasblitz statt Stern, Kamera fast ruhig, kein Zoom, weniger Rauch, Staub und Funken. Die Grenzen in `check_gunfeel` sind dafür neu gesetzt
(früher Mindestwege, jetzt Unter- und Obergrenzen).

**Fremde Dateien, klein:** `scripts/main.gd` (eine Zeile für das Pausenmenü), `scripts/actions/action_driveby.gd` und `actions_balance.gd` (Schießen aus dem Auto).

**Offen, nur gemessen:** Aus dem Auto verdeckt beim Blick nach vorn die Karosserie einen Teil des Feuers. Die Klänge hat niemand gehört (nur Lautstärke, Höhen und Bass, Unterschied der Fassungen). Bewegung nur als Bildfolge gesehen, keine Bildrate gemessen.
Die Körper der Getroffenen gehören Session A.
**A „Körper“ (23.12.2026).** Themen 1 bis 3 sind gebaut.
- *Tote reagieren:* Schuss, Stich, Hieb, Tritt und Wurf bewegen den getroffenen Körperteil in Trefferrichtung, Wunde und Blut sitzen dort, danach ruht der Körper wieder. Überfahren zieht und dreht ihn. Kein zweiter Kill. Tote bleiben so liegen, wie sie fallen (24 von 24 statt 21), Schuhe stecken nicht mehr im Boden.
- *Anfahren:* Der Körper prallt vom Wagen in dessen echter Form ab. Mit Vollbremsung: 30 km/h 4,7 bis 7,0 m, 50 km/h SUV und Van 14,7 bis 16,2 m, Kleinwagen 11,7 bis 12,5 m (etwas unter dem Ziel von 13 m, er fährt länger auf der Haube mit).
- *Trefferflächen:* Treffer neben der Haut 55,4 % → 13,2 % (höchstens 6 cm daneben), Schüsse durch sichtbare Haut 42,3 % → 0,4 %.
- *Leistung* (`perf_stress`, je dreimal im Wechsel, Rechenzeit des Hauptfadens im Mittel): ruhig 15,1 → 13,8 ms, Menge 24,7 → 23,3, Schüsse 26,1 → 23,0, Unfall 22,8 → 20,3. Das ist keine Bildrate, Unterschiede dieser Größe können Schwankung sein; langsamer wurde nichts.
- *Gesehen* (Bildfolgen): 30 km/h seitlich, 50 km/h Van und Kleinwagen, 60 km/h übers Dach, Überrollen, Treppe, Schüsse auf Tote mit und ohne Blut, Trefferflächen in vier Haltungen. *Nur gemessen:* Bus, Bahn, Verkehr, Stich, Tritt, Wurf, Ton.
- *Offen:* In Autos sitzt keine gezeichnete Figur, also auch keine Trefferfläche hinter der Scheibe. Einmal stürzte ein Prüflauf mit Signal 11 ab, in allen späteren Läufen nicht wieder; Ursache unbekannt.
- *Kleine Eingriffe in fremde Dateien:* `weapons/shot.gd` und `weapons/armory.gd`, `player.gd` (nur Faustschlag), `main.gd`, `riders_system.gd`.
**Session C „Polizei“ (23.12.2026, Themen 6 bis 8):** Fertig. Ursache der Wagen bei 2 Sternen: Sie fuhren erst ab, wenn die neue Stufe gar keine Wagen mehr
kannte. Jetzt 14 Lagestufen als Tabelle, eine Obergrenze für alle Einsatzwagen, Abfahren bei sinkender Lage, Ersatz in Wellen, Tote und Wracks sofort von beiden
Karten. Werte vorher und nachher in `godot/docs/fahndung.md`, „Lagestufen“. Neu: `check_wanted_stages`, `measure_wanted`, `film_wanted`. Fremde Dateien,
klein: `life/traffic/traffic_sim.gd` (Anfahrt aus anderer Richtung), `game/markers.gd` und `game/big_map.gd` (Tote). Gesehen nur als Standbilder.
### Session E: Bahn und Straßendinge (Themen 12 bis 15), 23.12.2026

- **E-Roller und Leichtes (13):** Räder, Roller, Mopeds, Stühle, Tonnen halten kein Auto mehr auf: Sie klappen um, werden zum Wrack und überrollt (`obstacles/run_over.gd`). Ursache des Hängens: Unter Jolt reicht
  eine passende Maske, der Roller stieß das Auto. Auch der Verkehr wartet nur 5 s vor einem liegenden Rad und fährt dann darüber.
- **Laternen, Schilder, Eimer, Briefkästen (14):** Delle, Knick oder Abriss je Tempo, immer mit Stumpf (Laterne: Kabel, Funken, Licht flackert aus), Inhalt fällt heraus, Delle am Auto (`poles.gd`, `wreck_mesh.gd`, `wreck_fx.gd`).
- **Handbremse am Motorrad (15, Nachtrag des Spielers):** Leertaste = Drift, Gegenlenken, Burnout, Spur, Rauch, Quietschen (`riders/bike_drift.gd`, `skid_fx.gd`). Moped schwächer, Fahrrad kurze Spur, E-Roller bremst nur.
- **Bahn und Bus innen (12):** neuer Innenraum aus gemeinsamen Teilen in drei Stufen nach Abstand (`tools/transit_inside.py`, `godot/docs/bahn.md`).
- **Für D:** neue Arten (Tonnen, Rollcontainer) nur in `BREAK`, `FLAT`, `SPILL` (`obstacles_balance.gd`) eintragen.
- **Neue Prüfungen:** `check_run_over`, `check_drift` (auch `--spiel=1`), `check_transit_inside`; `check_sit` nur mit `--fixed-fps 60`. `check_traffic` überschreitet die Zeitgrenze von 1,5 ms hier auch im alten Stand
  (1,9 ms neu, 2,1 ms alt). Im Verkehrsteil von `check_poles` stand in einem von zwei Läufen ein Streifenwagen in einem E-Roller, in zwei Läufen des alten Stands nicht.
- `check_obstacles`: Das Rad `veh_bike` lehnt 0,5 m vor einer Hauswand, die den Wagen hält; die Grenze „Ding hat sich bewegt“ richtet sich dort jetzt nach dem Platz bis zur Wand (sonst unverändert 0,3 m).
- `check_drive`: 190 Strecken, 0 Fehler. An 61 Stellen bleibt das Testauto stehen, im alten Stand an denselben: meist geparkte Autos am Fahrbahnrand, sonst Hauswände und Kartenrand (die Prüfung nennt sie jetzt).
- **Leistung** (`census`, `perf_stress`, ohne Grafikkarte): Dreiecke und Zeichenaufrufe an den Standorten gleich (Elsaßstraße 0,74 statt 0,75 Mio., 1042 statt 1045), Rechenzeit je Bild im Rahmen der Schwankung
  (ruhig 17,1 statt 17,7 ms, Stau 16,4 statt 18,0), rund 12 MB mehr Speicher. An Bord der Bahn mehr: im Gang 161 000 statt 47 000 Dreiecke, 43 statt 38 Aufrufe.
- **Nur gemessen, nicht gesehen:** alles im laufenden Spiel und in der Stadt, Bildrate, Klang (Quietschen, Bruch), der Wechsel der Innenraum-Stufen in Bewegung.
- **Offen:** Stehende Fahrgäste greifen nicht an die Stange. Das Auto hat selbst noch keine Bremsspur (`SkidFx.mark` ginge).

**D „Stadt“ (Themen 9 bis 11, 23.12.2026).** *Müll:* loser Müll auf rund ein Viertel, dafür Tonnen und Container mit Säcken, die sich umfahren lassen; Müllhaufen an Hauswänden von 259 auf 57.
*Bildfehler:* Spiegelschrift auf Aufstelltafeln und Spalt am Erker behoben. *Ganze Karte:* Straße für Straße vermessen (`measure_streets.py`), danach nach Regeln eingerichtet (`street_dress.py`,
`verges.py`): Parkbuchten, Bügel, Bänke, Pflanzkästen, Schilder, Markierungen, Bäume, Allee und Grünstreifen am Rheinufer. *Quellen:* Overture und OpenStreetMap für Lage und Breite; neun Fotos von
Panoramax (CC BY-SA 4.0), nur für das Ufer angesehen, nichts übernommen. Was auf den Straßen steht, ist erfunden nach Regeln, kein Abbild.
*Offen:* nur Standbilder gesehen, keine Bildrate (Rechenzeit je Bild liegt im Rauschen des alten Stands, Speicher rund 3 % mehr). Kartäuserwall wirkt an der großen Hoffläche weiter kahl. Echte Fotos
brächten am meisten für Bonner Straße und Karolingerring (dort gab es keine) sowie Kartäuserwall und Merowingerstraße. Begrünte Fassaden und die grüne Mittelpromenade südlich der Mainzer Straße (am Kartenrand) fehlen noch.
Der Karolingerring sieht auf Augenhöhe fast aus wie vorher (dort lassen Gleise, Terrassen und vorhandene Bäume wenig Platz).
*Prüfungen:* 215 Übergänge, einer verstellt (vorher 15 von 217; prüft jetzt `check_streets`). `check_crossing` bleibt wacklig: alter Stand und Stadt-Zweig je sechs Läufe unter gleicher Last mit je einem
Angefahrenen, „kein Stau“ aber dreimal statt einmal rot; auf `main` (mit allen Sessions) in drei Läufen drei Angefahrene am Platz. Ob das Zufall ist, ist nicht geklärt. `check_traffic` „unter 1,5 ms je Bild“ ist alt wie neu rot.
Nicht geprüft: Pflanzkasten bei Tempo 60 und Litfaßsäule mit Auto (der Prüfwagen kam nicht an).
