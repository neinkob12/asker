# Blut und Wunden (Auftrag 55, Strang „gore“)

Fiktives Erwachsenen-Spiel. Blut ist **Flüssigkeit und Flecken, nie Fleisch**: keine Kinderfiguren, keine abgetrennten Körperteile,
kein Zerplatzen, kein Nachtreten als Spielziel, der Hilferuf ist kurz. Alles hängt am Schalter `Gore.blood_on`. Aus bedeutet: nichts
Rotes, keine Wundmasken, kein roter Bildrand.

## Stufen

Pausenmenü, Zeile **Blut**: `aus` → `wenig` → `viel` (Standard `viel`), im Spielstand gemerkt (Abschnitt `crime`, Schlüssel
`blood_level`; ältere Stände mit dem Wahrheitswert `blood` laden als `viel`/`aus`). Das Testmenü hat dieselben Stufen als drei Knöpfe.
Wer die Stufe senkt, löscht sofort alles Rote (`Gore.clear_blood()`).

| Stufe | Menge (`LEVEL_SCALE`) | Größe (`SPLASH_SIZE_SCALE`) | was es gibt |
| --- | --- | --- | --- |
| aus | 0 | 0 | nichts: keine Flecken, Tropfen, Lachen, Spuren, Wundmasken, kein Bildrand |
| wenig | 0,45 | 0,7 | Flecken, Tropfen, Lachen, Tropfspur, Wunden, Blut auf Fahrzeugen |
| viel | 1 | 1 | zusätzlich Wandspritzer, Fußabdrücke in Blut, durchnässte Kleidung |

Welche Sorte ab welcher Stufe: `GoreBalance.MIN_LEVEL`.

## Was es gibt (alles in `scripts/crime/gore.gd`, `Gore`)

Jede Sorte hat einen **Ring fester Größe** (`POOL_MAX`, der älteste weicht, nichts wird neu angelegt, die Knoten werden
wiederverwendet), alle Flächen einer Sorte teilen sich ein Material, die Farbe (nass → trocken) und der Glanz kommen über
Instanz-Parameter. **Ein einziger Takt** (`GoreBalance.TICK` = 0,1 s, in `_process`) rechnet Wachsen, Trocknen, Verblassen,
Tropfen im Flug, Spuren und Abdrücke; es gibt keine Tweens je Fleck. Weit entfernte Flächen sind aus (`VIS_RANGE`, Godot blendet
sie weich aus).

| Sorte | Pool (viel) | Wann | Verhalten |
| --- | --- | --- | --- |
| Spritzer (`spurt`) | Teilchen + Tropfen | jeder Treffer (`blood_burst`, `ped_wounded`) | Richtung folgt dem Schuss, 9 Tropfen fliegen ballistisch (höchstens 160 in der Luft, 16 landen je Takt) und landen rund, schnelle als Strich in Flugrichtung; bei „viel“ steht 0,2 s ein feiner Nebel |
| Fleck (`stain`) | 40 | Treffer, Überfahren | wie früher, verblasst nach 70 s in 35 s |
| Tropfen (`drop`) | 200 | gelandete Spritzer, Tropfspur | 0,022 bis 0,14 m, viele kleine, wenige große |
| Lache (`puddle`) | 14 | unter Verletzten und Toten am Boden | wächst in 40 s (Verletzter 0,42 m, Toter 0,85 m Radius), trocknet in 45 s dunkel und matt, verblasst am Ende; **eine Lache je Opfer** |
| Wand (`wall`) | 36 | Treffer mit Fläche bis 2,4 m (Schrot 4,5 m) dahinter (Wand, Auto, Scheibe) | Spritzer mit Strahlen und Tropfspur nach unten, nur bei „viel“ |
| Fahrzeug (`vehicle`) | 24 | Treffer an Autos, `vehicle_hit_ped` (Überfahren) | Kind-Flächen am Fahrzeug (Stoßstange, Haube, Scheibe aus dem Umriss), je Fahrzeug höchstens 6, kein Eingriff in fremde Dateien |
| Abdruck (`print`) | 150 | Tritt in eine frische Lache, Reifen nach dem Überfahren | Sohlen (Spieler und Passanten), nach gut zwanzig Schritten ist das Blut von den Sohlen; Reifenspur ein paar Meter |
| Wunde (`wound`) | 36 (je Figur 8) | Treffer an der Figur | Schnitt oder Einschussloch mit wachsendem Fleck, siehe „Stich- und Schusswunden“ |
| Tropfspur | über `drop` | Blutende laufen | alle 0,9 m ein Tropfen, kriechend alle 0,35 m (Schmierspur) |

**Blut am Spieler:** `Events.send("player_bloody", {amount})` bei Schüssen aus höchstens 5 m, Faustschlägen und Tritt in eine
frische Lache. Den Hörer baut `hands`; ohne ihn passiert nichts.

**Wundort:** `WoundSite.find(ped, trefferpunkt, richtung, zone)` (`wound_site.gd`) sucht das nächste Körperstück (Kopf, Brust, Bauch,
Arm L/R, Bein L/R) im Knochenraum und zieht den Treffer auf den Körper zurück. Die Zone des Schusses (Kopf, Rumpf, Beine) schränkt
die Auswahl ein.

## Stich- und Schusswunden (Auftrag 66)

Wünsche des Spielers: *„Die Charaktere sollen dann auch Stichwunden haben. Und die bluten dann die ganze Zeit.“* und *„Bitte auch Schusswunden hinzufügen.“* `BodyWounds` (`scripts/crime/body_wounds.gd`, gehört `Gore` als `body`),
Bilder `bilder/stichwunden.jpg` und `bilder/schusswunden.jpg`.

* **Was:** Eine Klinge hinterlässt einen schmalen Schnitt, eine Kugel ein rundes Loch (größer mit der Schwere), immer genau an der Trefferstelle. Der Stoff saugt sich in 45 s voll und das Blut läuft nach unten, dazu fallen Tropfen und bilden eine Spur.
  Liegen Löcher dicht beieinander (Schrot, Dauerfeuer, `CLUSTER`), bluten sie in einen gemeinsamen Fleck.
* **Wie lange:** bis jemand hilft (`Pedestrian.treat`, dann bleibt nur der Fleck) oder die Person weg ist. Ein Toter blutet langsam nach, im Liegen geht es in die Lache. `bleeds_on` ist nur das Sichtbare: **Wie viel Gesundheit eine
  Wunde kostet, ist unverändert**.
* **Technik:** zwei Decals am Knochen, sie legen sich um Kleidung und Haut. Wer mit einer Klinge trifft, setzt vorher `ped.blade_hit = true` (bzw. `"blade"` in der Waffe, `Shot.apply`), alles andere gilt als Schuss. Ausgerichtet wird in den
  ersten Takten noch einmal, weil die Haltung im Moment des Treffers noch nicht alle Schichten hat.
* **Grenzen:** 8 je Person, 36 zugleich, 6 davon tropfen sichtbar (die nächsten), ab 30 m tropft nichts mehr. Alle zusammen kosten rund 0,1 ms je Takt.
* **Stufen:** „aus“ zeigt nichts, „wenig“ die Wunde mit kleinem Fleck, „viel“ alles.
* **Prüfen:** `check_knife -- --nur=wunden` und `check_gore`, Bilder ohne Stadt `tools/shot_wounds.gd -- --out=… --zeiten=2,12,45 [--schuss=1|schrot] [--blut=1] [--teile=arm,bein,ruecken]`.

## Bilder und Material (Auftrag 66)

Der Spieler fand das Blut „noch zu schlecht“. Seither kommen alle Bilder aus `tools/build_blood.py` (gerechnet, keine Fotos, Ordner `assets/blood/`, danach einmal `--import`):

- **Flüssigkeit mit Dicke:** R und G sind die Normale, B die Dicke, A die Deckung. Das Material in `gore.gd` macht daraus dünn hellrot, dick fast schwarz, einen gewölbten Rand und Glanz.
- **Trocknen:** vom Rand her matt und braun, mit dunklem Saum. Die Spiegelung ist absichtlich schwach (`SPECULAR` 0,26), sonst wird die Lache unter blauem Himmel lila.
- **Sorten** stehen in `GoreBalance.PICTURES`: vier Flecken, drei Tropfen, zwei Striche, drei Lachen, drei Wandspritzer mit Läufen, sechs Sohlen (links, rechts, drei Abnutzungen), Fächer und Wandschwall für Schrot, Trittkranz, Reifenspur, zwei Schmierspuren (Kriechende).
- **Kleidung:** Decals können kein eigenes Material. Deshalb gibt es drei Flecken in je zwölf Stufen (`lauf_<variante>_<stufe>`): Der Fleck wird voller, die Läufe werden länger, das Bild bleibt gleich groß. „Wenig“ bleibt bei Stufe 4.

## Durch Blut laufen und Schrot (Auftrag 66)

Wunsch des Spielers: mehr Fußspuren, Schmierer und Flecken beim Durchlaufen, mehr Spritzer bei der Schrotflinte. Werte in `gore_balance.gd`.

- **Tritt in eine nasse Lache** (ab 45 cm): Ein Kranz aus Spritzern um den Fuß, Tropfen fliegen nach vorn und zur Seite, beim Rennen doppelt so viele.
- **Schritt hinaus:** Der Fuß rutscht, ein Schmierer in Laufrichtung.
- **Spur:** gut 20 Abdrücke, linke und rechte Sohle, erst satt und teils verwischt, dann klares Profil, zuletzt nur noch Kanten (`PRINT_WEAR`). Am Anfang tropft es vom Schuh. Schmierer und Tropfen zählen nie als Lache, sonst spritzte man in der eigenen Spur weiter.
- **Schleifspur:** Rutscht ein blutender Körper über den Boden, zieht er eine breite Bahn (`_drag`).
- **Schrot** (`Gore.blast`, gerufen von `Armory.try_fire` einmal je getroffener Figur): Sprühstoß und Nebel, Fächer am Boden in Schussrichtung, über 30 Tropfen, großer Schwall mit Nebenspritzern an Wand oder Auto. Die Stärke ist der Anteil der Kugeln, die getroffen haben; unter 30 % bleibt es bei gewöhnlichen Spritzern.

![Schrot und Gang durch die Lache, Tag und Nacht](bilder/blutspuren.jpg)

## Trefferreaktionen (`scripts/pedestrian.gd`, kleine Eingriffe)

| Treffer | Folge |
| --- | --- |
| Kopf | Wirft immer um (Ohnmacht, bleibt liegen), tot bei 0 Gesundheit; ein Kopftreffer ohne Tod blutet nur, wenn die Gesundheit unter 80 % fällt |
| Rumpf | Hand auf die Wunde (`hold_chest`, `hold_belly`), unter 30 % Gesundheit Sturz |
| Arm | Hand auf die Wunde (`hold_arm`), die Figur lässt ihr Handy fallen (`ped_dropped`, liegt 40 s, höchstens 8); Polizisten können 2,4 s nicht zielen |
| Bein | **Humpeln** (42 % Fluchttempo, Schaukeln, Absinken auf der kranken Seite); unter der Schwelle (`LEG_COLLAPSE_HEALTH`) oder beim zweiten Treffer Sturz und danach **Kriechen** (Kopf voran, weg vom Schützen, 0,42 m/s, 28 s, Schmierspur) |
| Nahkampf | wer unter 50 % Gesundheit fällt, meldet `ped_wounded` mit `melee: true` (Blut am Boden, keine Wundmaske) |

**Verbluten:** Wer nach einem Treffer unter 80 % Gesundheit liegt, blutet: 0,45 Gesundheit je Sekunde, jede weitere Wunde +40 %, auf
der Flucht 40 % langsamer. Leichte Wunden gerinnen nach 12 s, wenn der Verletzte bis dahin über 55 % bleibt (Vorhersage in
`_start_bleeding`). Wer blutet, steht aus dem K.o. nicht von selbst auf; er überlebt nur mit Hilfe: `Pedestrian.treat()` (Ereignis
`ped_helped`). Sonst stirbt er (`ped_bled_out`, danach das übliche `die()`). `bleed_time_left()` sagt, wie lange noch.

Kriechen ist **`State.KO` mit `crawling = true`**: Alle anderen Systeme (Aufprall, Autoraub, Rad, Bahn) behandeln den Kriechenden
wie einen Liegenden und müssen nichts über das Kriechen wissen. Die Pose kommt aus `crawl_pose.gd` (`CrawlPose.build`: zwei
Haltungen mit wechselndem Arm und Knie, Wirbelsäule gedreht), die Hände-Haltungen (`hold_*`) aus `hands_up.gd`.

**Hilferuf und Nachbarn:** `Pedestrian._cry(kind)` sendet `ped_cry` (höchstens alle 4 s je Figur, nur bei Schüssen). `Panic`
(`panic.gd`) hört darauf: Passanten im Umkreis von 16 m rennen mit 70 % Chance weg (kleine Verzögerung nach Abstand, feste
Würfel), die Polizei und Verkäufer nicht (das regelt `Pedestrian.panic`); der Zähler `Panic.neighbours` zählt sie, `Panic.scared`
bleibt für Schüsse. Dazu spielt `CryVoice` (`cry_voice.gd`) einen **kurzen Laut ohne Wort** (rund 0,46 s, im Code gerechnet:
Sägezahn durch zwei Formanten, fallende Tonhöhe, drei Stimmen tief/mittel/hoch, reihum; keine Datei). Abschaltbar mit
`GoreBalance.CRY_SOUND = false`, Lautstärke `CRY_VOLUME_DB`.

## Liegende und Tote (Auftrag 65)

- Schuss, Stich, Hieb, Tritt und Wurf treffen auch Liegende (`Pedestrian._hit_lying`): Der Körper wacht auf (`wake_body`), bekommt den Stoß
  am getroffenen Teil in Trefferrichtung (`Ragdoll.nudge`), Wunde und Blut sitzen dort. Danach schläft er wieder ein und kostet nichts.
- Tote sterben kein zweites Mal: keine zweite Meldung, kein zweiter Eintrag.
- Wecken ist unsichtbar (kein Sprung): Dafür rechnet `_bake` ohne die Größe der Figur; vorher schrumpften kleine Leute beim Hinlegen um 6 cm.
- Jeder bleibt so liegen, wie er gefallen ist, auch an eine Wand gelehnt oder in der Ecke zusammengesackt. Nur wer im Boden steckt oder in der
  Luft hängt (`LyingCheck.can_stay`), wird in eine gelegte Haltung geblendet. Prüfung `check_lying` (mit `--fixed-fps 60`). Die Knöchel geben nach (`_lay_feet`), damit die Schuhspitzen nicht im Boden stecken.
- Mit Blut „aus“ bleibt die Bewegung, nur das Rot fehlt.

## Ereignisse (Hänge für andere Systeme)

| Ereignis | Daten | von | Wozu |
| --- | --- | --- | --- |
| `ped_wounded` | `ped, part, side, site, pos, dir, severity, killed, melee?` | `Pedestrian` | Gore: Wundmaske, Lache, Spur |
| `ped_bleeding` | `ped, pos, time_left, rate` | `Pedestrian` | beim Beginn und alle 5 s: **Haken für Fahndung oder Sanitäter** („jemand liegt und verblutet“) |
| `ped_bled_out` | `ped, pos` | `Pedestrian` | verblutet |
| `ped_helped` | `ped, pos` | `Pedestrian.treat()` | Blutung gestillt |
| `ped_dropped` | `ped, kind, pos` | `Pedestrian` | Handy fallen gelassen (`kind` = `phone`) |
| `ped_cry` | `ped, pos, kind, range` | `Pedestrian` | Hilferuf; hört `Panic` und der Ton |
| `ped_wounds_cleared` | `ped` | `Pedestrian` | Figur verschwindet oder kommt neu: Wundmasken weg |
| `player_bloody` | `amount` | `Gore` | Blut an den Händen des Spielers (`hands`) |
| `blood_burst` | `pos, dir, amount` | `impact`, `Shot` | Spritzer (kommt von anderen Strängen, `crime_system` reicht ihn an `Gore.spurt`) |
| `vehicle_hit_ped` | `ped, by, speed, damage, killed, pos, overrun?` | `impact` | Blut vorn am Fahrzeug, Lache, Reifenspur |

## Zahlen

Alles in `scripts/crime/gore_balance.gd` (`GoreBalance`): Stufen, Pools, Lebensdauer, Tropfen, Lachen, Spuren, Wunden, Verbluten,
Humpeln, Kriechen. `ENABLED = false` schaltet alle Neuerungen ab (dann bleibt das Verhalten aus Auftrag 54). Zufall nur über
eigene Würfel mit festem Samen (`SEED`), nie das globale `randf()`.

## Bedienung und Testmenü

* Pausenmenü: **Blut** wechselt aus → wenig → viel (der Text zeigt die Stufe).
* Testmenü (F2), Gruppe **Blut**: „Blut: aus“, „Blut: wenig“, „Blut: viel“, „Passant anschießen (Bein)“, „(Arm)“, „(Rumpf)“ (ein
  Passant steht 6 m vor dir und bekommt einen Treffer, `CrimeSystem.shoot_test_ped`) und „Verletzte versorgen“.
* Ausprobieren: Pistole ziehen (Q), einen Passanten ins Bein schießen: er humpelt weg, hinterlässt Tropfen und eine Lache, beim
  zweiten Treffer kriecht er. Danach „Verletzte versorgen“.

## Leistung

Feste Obergrenzen (siehe Tabelle), keine Knoten je Fleck im Takt, kein Anlegen im Bild: Messung in `tools/check_gore.gd` (Median des
Takts um 0,5 ms mit 240 Flächen und 12 Opfern, die Zahl der Knoten bleibt nach 500 Treffern gleich; einzelne Ausreißer von mehreren
ms stammen von anderen Prozessen auf dem Rechner, deshalb prüft das Skript Median und bestes Drittel). Teure Dinge (Landen von Tropfen,
Abdrücke) sind je Takt gedeckelt (`LAND_PER_TICK`, `PRINTS_PER_TICK`).

## Prüfen

`godot --headless --path godot --script tools/check_gore.gd` (103 Prüfungen, kein Bild): Stufen und Pausenmenü, aus = 0 Flächen und
0 Wunden, Lache wächst, trocknet und verblasst, Pools gedeckelt, „wenig“ hat weniger als „viel“, Wand- und Fahrzeugspritzer,
Fußabdrücke und Tropfspur, Zonen und Reaktionen (Humpeln, Hand auf die Wunde, Gerinnen, zweiter Beintreffer → Kriechen,
Verbluten, Versorgen, Handy, Polizist mit Armtreffer, Kopftreffer), Hilferuf und Nachbarn (Schrei erzeugt, ein Ruf je Treffer, Umstehende rennen), Kriechpose, Spielstand (`blood_level`, alter Schlüssel
`blood`), Einträge im Testmenü, Knotenzahl, Kosten des Takts. `check_crime.gd` (72 Prüfungen) bleibt grün.

## Ein Bild

![Blut am Boden, an der Wand und in der Kleidung](bilder/blut.jpg)

Boden, Wand und Tropfenflug ohne die Stadt in 20 s: `tools/shot_blood.gd` (`--nacht=1`), Wunden: `tools/shot_wounds.gd`.

`tools/shot_gore.gd` macht genau ein Bild (links Verletzter in der Lache vor einer Wand mit Spritzer, rechts nah an Wunde, Lache und
Fußabdrücken), Aufruf im Kopf der Datei (xvfb und lavapipe, rund zwei Minuten). Der einzige Lauf zeigte Lache (Form, Glanz, dunkle
Ränder), Wundmaske auf der Jacke, Tropfen und Abdrücke; der Wandspritzer fehlte, weil die Wand im Skript 0,25 m außerhalb der Reichweite
stand (im Skript behoben, nicht noch einmal gerendert; die Zahlen prüft `check_gore`).

## Bekannte Grenzen

* Wundmasken, Humpeln, Kriechen und Handhaltung sind **nur über Zahlen und Haltungen geprüft, nicht mit dem Auge** (die Sandbox hat
  keine Grafik, höchstens ein Bild am Ende); Größe und Lage der Masken kann Feinarbeit brauchen.
* Das Verbluten gilt für Passanten und Kunden (`BLEED_ROLES`), nicht für Verkäufer, Beamte und geschützte Figuren.
* Die Figuren-Strang (`figures`) ändert vielleicht die Knochen: Die Wundmasken hängen an Namen (`DEF-spine.003` usw.) und
  fallen weich aus, wenn ein Knochen fehlt.
* Ein Sanitäter oder eine Fahndung auf `ped_bleeding` ist nicht gebaut, nur der Haken.
