# Zusammenspiel der Systeme (Auftrag 55, Strang „qa“)

Mehrere Stränge haben parallel gebaut. Diese Seite sagt, **wer wen steuert**, in welcher Reihenfolge Ereignisse laufen, was die
Prüfläufe über das Zusammenspiel gefunden haben und wo die Grenzen liegen. Wer ein System anfasst, das andere berührt, liest sie.

## Prüfen

| Befehl (im Ordner `godot`) | Was |
|---|---|
| `tools/check_scenarios.sh` | feste Szenarien über alle Systeme (Autoraub, Überfahren, Bahn, Zweirad, Waffen, Läden, Tod, Neues Spiel, Speichern, Lecks), danach 70 Spielsekunden Ruhe |
| `tools/check_scenarios.sh -- --nur=autoraub,bahn` | nur Teile: `autoraub, ueberfahren, bahn, zweirad, waffen, laeden, tod, neuesspiel, speichern, lecks`; `--wiederholungen=6` für den Lecktest |
| `SKRIPT=check_monkey tools/check_scenarios.sh -- --sekunden=90 --seed=2` | Zufallslauf: ein Affe tut zufällig, was ein Spieler tut (siehe unten) |
| `LOGDATEI=/tmp/x.log` | kopiert das ganze Protokoll dorthin |

Der Wrapper `tools/check_scenarios.sh` zählt, was das Godot-Skript selbst nicht sieht: `SCRIPT ERROR`, `Parse Error`, `ERROR:`,
`WARNING:` im Protokoll (außer den bekannten Meldungen beim Beenden). Ausgang 1, wenn eine Prüfung oder eine Meldung fehlschlägt.
`XDG_DATA_HOME` je Lauf getrennt setzen, die Läufe sind schwer (ein Szenarienlauf braucht auf einem belasteten Rechner 10 bis 15 Minuten).

Die **Prüfer** (`tools/qa_audit.gd`) laufen in beiden Skripten alle 20 Bilder bzw. nach jedem Schritt und schauen sich die ganze Welt an:

* keine NaN/INF in Lagen und Geschwindigkeiten (Spieler, Passanten, Fahrzeuge, Bahnen, Zweiräder, Gegenstände, Ragdoll-Knochen),
* kein Passant unter dem Boden (y < −3) oder im Himmel (y > 90), nur nahe am Spieler (weiter weg gibt es keinen Boden),
* keine Figur länger als 60 Spielsekunden im selben **Zwischenzustand** (Ragdoll, Aufstehen, Taumeln, Kampf, Bedrohen, Zielen, Flucht,
  Befehl); Flucht und Befehl zählen nur, wenn die Figur sich dabei nicht bewegt (Systeme geben sie ständig neu),
* Gesundheit, Geld, Aufmerksamkeit endlich und im Bereich,
* der Spieler sitzt nie zugleich im Auto und auf dem Rad und ist nie ohne Grund ausgeschaltet,
* keine toten Verweise in den Listen der Systeme (`dead_references`; ausgenommen sind Zwischenspeicher, `DEAD_OK` in `qa_audit.gd`).

### Der Zufallslauf

`tools/check_monkey.gd` wählt aus einem festen Samen (`--seed=S`) Aktionen mit Gewichten: gehen, springen, E drücken, alles aus dem
Testmenü holen, an Orte versetzen, Waffen ziehen/wechseln/nachladen, schießen, schlagen, Autos besteigen/verlassen/fahren,
Rad besteigen, Läden betreten und verlassen, Pausenmenü, Uhr stellen, verletzen/sterben/aufgeben, Festnahme, Passanten erzeugen,
speichern und laden, **Neues Spiel**. Nach jedem Schritt prüfen die Prüfer, dazu: Blende (`busy_scene`) endet, der Spieler
reagiert wieder. Am Ende 70 Spielsekunden Ruhe, tote Verweise, Knotenzahl (höchstens +35 %). Jeder Fund steht mit **Samen und
Schritt** im Bericht: `Samen 2 Schritt 31 (speichern): …`. Die Aktionsfolge ist aus dem Samen fest, die Welt würfelt ihren eigenen
Zufall (Verkehr, Passanten), darum ist der Verlauf nicht bis ins Letzte derselbe; `--nur=waffe,schiessen` begrenzt die Aktionen.

## Wer wen steuert

Eine Figur hat **einen** Besitzer zur Zeit. Die Systeme kennen einander nicht; Besitz steht an der Figur (Zustand `Pedestrian.State`,
Meta-Marken) und wird über Ereignisse abgegeben.

| Figur / Ding | Besitzer | Marke / Ort | Abgabe |
|---|---|---|---|
| Passant im Alltag | `PedManager` (Spawn, Cull) | Gruppe `pedestrians` | stirbt, wird gerufen, fällt weit zurück: Manager räumt ab |
| Fahrer eines Verkehrsautos nach dem Autoraub | `carjack` (`CarjackCase`) | `case_of(ped)`, Phase des Falls | `carjack_resolved`, danach `_retire` (weit weg wird er freigegeben) |
| Verkehrsauto unter Waffengewalt | `carjack` (Phase `held`) | `body.held` | `release`/`keep_held`, Waffe weg: Fahrer greift an oder steigt wieder ein |
| Rad- und Rollerfahrer, gestürztes Rad | `riders` | Meta `rider`, Gruppe `fallen_bikes` | Neues Spiel räumt alles ab (`_reset_section` → `_clear_all`), sonst `_cleanup` nach Abstand |
| Fahrgäste am Bahnsteig | `tram` (`TramPassengers`) | Name `Fahrgast<n>`, Befehl `walk_path` | Schuss/Treffer: `panic`, danach Flucht; Zug fährt ein: einsteigen |
| Zeugen eines Verbrechens | `wanted` (`witnesses`) | Eintrag `{ped, kind, pos, left}` | Anruf zu Ende, Zeuge getroffen/weg: Eintrag fällt weg (`witness_aborted`) |
| Besatzung von Streife, Rettung, Feuerwehr | `wanted` (`units`) | Meta `crew`, `ems_done` | Wagen weg: `_unit_gone` |
| Verkäufer, Kunden im Laden | `shops` | Gruppen `clerks`, `shoppers`; Meta `shop` | Laden verlassen/Neues Spiel |
| Treffer, Stoß, Ragdoll nach Fahrzeugtreffer | `impact` | Ereignis `vehicle_hit_ped`; Meta `impact_free` | `Pedestrian.start_ragdoll`, danach liegt/steht die Figur wieder dem Manager |
| Zufallsereignis auf der Straße | `feel` (`Happenings`) | Meta `feel`, `interactable` | Flucht, Kampf, Bedrohen: gehört ab da dem Spiel; vorbei: geht weg und verschwindet außer Sicht |
| Blut, Wunden | `gore` (in `crime`) | `gore.body` (`BodyWounds`) | `ped_wounds_cleared` |

**Regel bei Streit:** Wer eine Figur übernimmt, setzt ihren Zustand selbst (`go_to`, `walk_path`, `stand_still`, `panic`,
`start_ragdoll`) und macht es nur, wenn sie ihm gehört (Marke) oder frei ist (`WANDER`, `PAUSE`, `STAND`). Das stärkere Ereignis
gewinnt: **Treffer/Ragdoll > Flucht (`panic`) > Bedrohen (`THREAT`) > eigener Auftrag (`ORDER`) > Alltag**. Wer eine Figur nicht
mehr braucht, ruft `stand_still(false)` (zurück in den Alltag), er lässt sie nie in `THREAT`, `AIM` oder `FIGHT` stehen
(`CarjackSystem._calm`).

## Reihenfolge der Ereignisse (die wichtigsten Ketten)

Ereignisse werden sofort zugestellt (`Events.send`), innerhalb eines Bildes in der Reihenfolge der Anmeldung.

* **Auto fährt Passanten um:** `vehicle_hit_ped` (impact) → `blood_burst` (impact, wenn Blut an) → `crime` `run_over`/`kill` (impact) →
  `crime` hört: `wanted` (Zeugen, Aufmerksamkeit), `crime`-System (Verbrechensliste), `gore` (Wunden). Zeugen telefonieren `left`
  Sekunden, dann `wanted_reported` und die Streife sucht.
* **Bahn erfasst Passanten:** `tram_hit` + `vehicle_hit_ped` → `tram_crash` (die Bahn bremst; die Leiche unter dem Zug löst kein zweites
  `tram_crash` aus) → wartende Fahrgäste erschrecken (`panic`).
* **Autoraub:** `traffic_driver_out` (Verkehr) → `carjack` übernimmt den Fahrer → `carjack_grab` (Ringkampf) / `carjack_held` (Waffe) →
  `carjack_police_called` → `wanted` hört mit → `carjack_resolved`. Neues Spiel: `GameState.new_game_started` → `_abort_all`.
* **Rad vom Rad geschossen:** `armory` trifft (`kind rider`) → `riders.shoot_rider` → `rider_knocked_off` → `crime` `assault` →
  `rider_bike_landed`, wenn das Rad liegt (der Spieler kann es aufheben).
* **Laden mit Waffe:** `weapon_fired` → `shops` (Verkäufer hebt die Hände, Kunden fliehen, `shop_panic`) → `robbery_started` (crime) →
  `robbery_finished` → `crime` und Aufmerksamkeit.
* **Neues Spiel (F9):** `GameState.new_game()` ruft die Rücksetz-Funktion jedes Abschnitts (`register_section`); Systeme ohne Abschnitt
  hängen sich an `new_game_started` (`carjack`). **Ein System, das Knoten in der Welt hält, muss beim Neuen Spiel selbst aufräumen.**

## Gefunden und behoben

| Fund | Wo | Behoben |
|---|---|---|
| ~14 000 `SCRIPT ERROR: Trying to assign invalid previously freed instance` im Szenarienlauf | `wanted_system.gd` `_tick_witnesses`: ein freigegebener Zeuge wurde einer getypten Variable zugewiesen | geprüft, bevor getypt (kleiner Hunk, fremde Datei) |
| Gestürztes Rad und Fahrer blieben nach Neuem Spiel (F9) in der Welt und in den Listen | `riders_system.gd` `_reset_section` setzte nur die Zähler zurück | `_clear_all` (kleiner Hunk, fremde Datei) |
| Fahrgast lief über 100 Spielsekunden gegen eine Wand und kam nie an (Zustand ORDER, vier Meter vor seinem Warteplatz; der Platz hatte y 2,8) | `life/tram/tram_passengers.gd` `_ground_y`: der Strahl begann 3 m über dem Bahnsteig und traf das **Dach des Wartehäuschens** | Strahl beginnt 1,5 m darüber (kleiner Hunk, fremde Datei); gefunden vom Zufallslauf, in jedem Szenarienlauf wieder aufgetaucht |
| `ERROR: Signal 'tree_exiting' is already connected … _uncount` beim zweiten Ragdoll-Start einer Figur | `ragdoll.gd` `_count`: `stop` lässt die Verbindung stehen | nur verbinden, wenn noch nicht verbunden (kleiner Hunk, fremde Datei) |
| Neues Spiel (F9) auf dem Rad: Der Spieler wurde zum Startpunkt gesetzt, das Rad holte ihn im nächsten Bild zurück (alter Ort, neuer Spielstand) | `main.gd` `_on_new_game_state` stieg nur aus dem Auto aus | `riding.force_dismount()` vor dem Versetzen (kleiner Hunk, Prüfung `neuesspiel` b); gefunden im Gegenprüfen |
| Prüfer meldete Streife, Fahrgäste, Wachen als „hängend im Zustand ORDER“ (zum Teil zu Recht, siehe oben) | Systeme geben `go_to` ständig neu; der Zustand sieht dann nie wechseln | Bewegung zählt (`MOVE_MIN`), nicht nur die Zeit |
| Passanten aus dem Prüfskript unter dem Boden (y −3 bis −6) | Prüfskript: Figuren neben dem Navigationsnetz (Wasser, Haus) und weit vom Spieler auf der Teststrecke | Figuren auf das Netz gestellt, Höhe nur nahe am Spieler geprüft |
| Prüfskript: Nahkampfwaffen „nicht gezogen“, Bahn traf zuerst einen Fahrgast, Fall dauert bis 60 s | Fehler im Prüfskript, nicht im Spiel | Erwartungen angepasst |

## Offene Funde (nicht behoben)

* **Fall durch den Boden nach Speichern und Laden?** `check_monkey --seed=5 --sekunden=60` (Schritt 32 Speichern und Laden, ab Schritt 37):
  Ein Auto, der Spieler im Auto und ein Passant liegen bei x 32, z 92 bis 99 auf y −4 bis −10. Am Spielstart gibt es dort Boden (Strahl
  trifft y 0,0 bis 0,1, gemessen), die Ursache ist also nicht geklärt. Gemessen: Speichern und Laden sowie Neues Spiel lassen kein Loch im Boden
  (1681 Strahlen über die Karte, vor und nach dem Laden je 0 Löcher); Verdacht bleibt das Versetzen mit „Orte“ oder das Einsteigen kurz davor. Wiederholen: `SKRIPT=check_monkey tools/check_scenarios.sh -- --seed=5 --sekunden=60`; die Welt würfelt
  selbst, es kann ein Mal ausbleiben. Wer das Laden anfasst (`stream`, `GameState`), prüft damit.

## Bekannte Grenzen

* Die Aktionsfolge des Affen ist fest, die Welt nicht (Verkehr und Passanten würfeln mit globalem Zufall): Ein Fund lässt sich meist,
  aber nicht immer mit demselben Samen wiederholen; im Zweifel `--sekunden` und `--seed` aus dem Bericht verwenden und zwei Mal laufen lassen.
* Läufe unter Last sind langsam (10 bis 15 Minuten für die Szenarien, 2 bis 4 Minuten für 60 Spielsekunden des Affen); Zeitprüfungen
  anderer Skripte („unter 1,5 ms“, Bauzeit) schlagen unter Last an, das ist kein Fehler.
* Bilder gibt es keine: Was sich nur im Bild zeigt (Aussehen, Gefühl, echte Bildrate) prüft nur ein Spieler.
