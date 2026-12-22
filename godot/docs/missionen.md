# Missionen im Godot-Spiel (Gerüst, Auftrag 54)

Dieses Blatt ist für alle, die eine Mission schreiben wollen, ohne den Code zu kennen. Eine Mission ist ein **Eintrag in einer
Liste**, kein Programm. Das Gerüst (`godot/scripts/game/`) kümmert sich um Anzeige, Marker, Karte, Beziehungen, Zähler und
Speichern.

## Was der Spieler sieht

- **Oben links** steht Titel und aktuelles Ziel (ein Satz), daneben Zähler („2 von 3“) oder Restzeit. Ein neues Ziel blendet auf,
  ein erledigtes steht kurz mit Haken da.
- **In der Welt** steht über jedem Ziel ein kleines Zeichen mit Entfernung (auch durch Häuser sichtbar), am Boden ein dünner Ring (`hud.md`). Liegt das Ziel nicht im Bild, zeigt
  ein Pfeil am Bildrand die Richtung, daneben die Entfernung in Metern.
- **Oben rechts** die Minikarte (dreht sich mit dem Blick, im Auto etwas weiter herausgezoomt). **M** öffnet die große Karte mit
  Legende, **L** die Missions-Übersicht (laufende Mission mit allen Schritten, Angebote, Erledigtes, Kontakte mit Beziehung).
  Beide halten das Spiel an, Esc oder dieselbe Taste schließt.
- **Auftraggeber** sind Figuren in der Welt. Wer einen Auftrag hat, trägt eine goldene Raute auf der Karte. E öffnet das Angebot
  (wer, worum, Lohn, „Annehmen“ oder „Später“).

## Ein vollständiges Beispiel

Alle Missionen stehen in `godot/scripts/game/mission_defs.gd` in der Konstante `MISSIONS`. Das ist die Probe-Mission:

```gdscript
"demo_paket": {
	"id": "demo_paket",                      # eindeutige Kennung
	"title": "Paket für die Ecke",           # Überschrift
	"demo": true,                            # Vorführung: lässt sich abschalten (--nodemo)
	"giver": "kalle",                        # Auftraggeber (Kennung eines Kontakts)
	"offer_text": "Im Hinterhof liegt ein Paket. Hol es ab ...",
	"steps": [
		{"type": "deliver", "pickup": "hinterhof", "drop": "ecke", "time": 150,
				"item": "Paket", "pickup_text": "Hol das Paket im Hinterhof ab", "text": "Bring das Paket zur Nordostecke"},
		{"type": "sell", "count": 2, "text": "Verkaufe Ware an Kunden"},
		{"type": "talk", "target": "kalle", "text": "Geh zurück zu Kalle", "line": "Na also. Hier, dein Anteil."},
	],
	"reward": {"dirty": 150, "relation": {"kalle": 10}},
	"penalty": {"relation": {"kalle": -5}},  # beim Scheitern
	"fail_on": ["died", "arrested"],
	"repeatable": false,
},
```

### Felder einer Mission

| Feld | Pflicht | Bedeutung |
| --- | --- | --- |
| `id` | ja | Kennung, Kleinbuchstaben und Unterstriche. |
| `title` | ja | Überschrift in Anzeige, Angebot und Übersicht. |
| `steps` | ja | Liste der Schritte (siehe unten), mindestens einer. |
| `giver` | nein | Kontakt, der die Mission anbietet. Ohne Auftraggeber gibt es kein Angebot; man startet sie im Code mit `start_mission`. |
| `offer_text` | nein | Der Text im Angebot. |
| `reward` | nein | `dirty` (Schwarzgeld), `clean` (sauberes Geld), `relation` (`{kontakt: +Punkte}`). |
| `penalty` | nein | `relation` (`{kontakt: -Punkte}`) beim Scheitern. |
| `fail_on` | nein | Wann sie scheitert: `"died"` (Zusammenbruch), `"arrested"` (Festnahme). Standard: beides. |
| `time_limit` | nein | Zeit in Sekunden für die ganze Mission; läuft sie ab, scheitert sie (Grund `"time"`). |
| `requires` | nein | Voraussetzungen fürs Angebot: `missions` (Liste erledigter Missionen), `relation` (`{kontakt: Mindestwert}`), `hours` (`[von, bis]` Spielstunden, über Mitternacht erlaubt, etwa `[22, 5]`). |
| `repeatable` | nein | `true`: nach dem Erfolg wieder anbietbar. Sonst nur einmal (gescheiterte kann man immer neu holen). |
| `demo` | nein | `true`: gehört zur Vorführung und verschwindet mit ihr. |

### Felder, die jeder Schritt haben darf

| Feld | Bedeutung |
| --- | --- |
| `type` | Die Art des Ziels (Pflicht, siehe nächster Abschnitt). |
| `text` | Der Satz oben links. Fehlt er, nimmt die Art einen eigenen Standardsatz. |
| `time` | Zeitgrenze in Sekunden für diesen Schritt (ab seinem Beginn); danach scheitert die Mission. Bei `deliver` zählt die Zeit erst ab der Aufnahme. |
| `label` | Name des Markers in der Welt (Standard: Titel der Mission). |

## Arten von Zielen

Orte werden entweder mit `at` (Name aus `PLACES` in `mission_defs.gd`) oder mit `pos: [x, z]` angegeben (Godot-Koordinaten in
Metern; jeder Ort rastet beim Start auf den nächsten Gehweg ein). `radius` ist der Abstand in Metern (Standard 4).
`mode` begrenzt, wie man dort sein muss: `"foot"` (zu Fuß), `"vehicle"` (Auto oder Rad), `"car"`, `"bike"`, `"any"` (Standard).

| `type` | Felder | Erledigt, wenn … |
| --- | --- | --- |
| `goto` | `at` oder `pos`, `radius`, `mode` | der Spieler am Ort ist. Marker am Ort. |
| `hold` | `at` oder `pos`, `seconds`, `radius`, `mode` | der Spieler zusammengerechnet `seconds` im Bereich war (verlassen pausiert die Uhr). |
| `wait` | `seconds` | die Zeit um ist. |
| `talk` | `target` (Kontakt) | der Spieler die Figur angesprochen und das Gespräch geschlossen hat. Optional `line`: was die Figur sagt. Marker an der Figur. |
| `event` | `event` (Name aus `Events`), `where`, `count` | das Ereignis `count` mal (Standard 1) mit passenden Feldern kam (siehe „Ereignisse“). Optional `at`/`pos` für einen Marker. |
| `sell` | `grams` (Menge) **oder** `count` (Anzahl Verkäufe) | genug verkauft ist (Ereignis `sale_made`). Zählt ab Beginn des Schritts. |
| `enter_vehicle` | `source`, `count` | der Spieler in ein Fahrzeug steigt. `source`: `"parked"` (geparkt geklaut), `"traffic"` (aus dem Verkehr), `"own"`, `"stolen"` (parked oder traffic), `"any"`, oder eine Liste davon. |
| `deliver` | `pickup`, `drop` (Namen aus `PLACES`), `item`, `pickup_text`, `time`, `radius` | der Spieler das Paket am Abholort mit E aufgenommen und am Ablieferort abgegeben hat. Das Paket ist ein ansprechbarer Gegenstand. `time`: Sekunden ab der Aufnahme. |
| `escape` | `below` (Standard 20), `seconds` (Standard 10) | die Aufmerksamkeit der Polizei (`GameState.attention`) so lange unter `below` bleibt; steigt sie wieder, beginnt die Uhr von vorn. |

### Der Filter `where` bei `event`

`where` ist ein Dictionary aus Feldnamen und Bedingungen. Ein Wert heißt „gleich“, eine Liste „einer davon“, ein Dictionary
vergleicht Zahlen (`">="`, `"<="`, `">"`, `"<"`, `"!="`):

```gdscript
{"type": "event", "event": "robbery_finished", "count": 2, "where": {"success": true, "loot": {">=": 100}},
		"text": "Überfalle zwei Läden"}
{"type": "event", "event": "crime", "where": {"kind": ["robbery", "assault"], "severity": {">": 40}}, "text": "Mach Ärger"}
```

### Ereignisse der anderen Systeme (für `event`)

| Ereignis | Felder | Von |
| --- | --- | --- |
| `sale_made` | `total`, `grams`, `pos` | Kern |
| `punch_hit` | `target`, `dir`, `pos` | Kern |
| `vehicle_entered` | `vehicle`, `source` (`parked`/`traffic`/`own`), `first_time`, `info` | Kern |
| `vehicle_exited` | `vehicle`, `pos` | Kern |
| `shop_entered`, `shop_left` | `shop` | Läden |
| `tram_arrived`, `tram_departed` | `track`, `pos` | Bahn |
| `traffic_driver_out` | `driver`, `pos`, `model` | Verkehr |
| `weapon_fired` | `pos`, `dir`, `weapon`, `by` | Überfälle |
| `crime` | `kind` (`shot`, `robbery`, `car_theft`, `assault`, `kill`), `pos`, `severity` | Überfälle |
| `robbery_started`, `robbery_finished` | `shop`, `loot`, `success` | Überfälle |
| `alarm` | `pos`, `shop` | Überfälle |
| `contact_talked` | `contact` | Gerüst (Gespräch mit einer Figur beendet) |
| `mission_started` | `id` | Gerüst |
| `mission_step` | `id`, `step` (Nummer ab 0) | Gerüst |
| `mission_finished` | `id`, `success`, `reason` (`""`, `died`, `arrested`, `time`, `abort`) | Gerüst |

Felder, die Knoten sind (`shop`, `vehicle`), lassen sich nicht vergleichen; filtere nach Zahlen, Texten und Wahrheitswerten.
Beispiele: „Klau ein Auto“ ist `{"type": "enter_vehicle", "source": "stolen"}` oder
`{"type": "event", "event": "vehicle_entered", "where": {"source": ["parked", "traffic"]}}`; „Überfalle einen Laden“ ist
`{"type": "event", "event": "robbery_finished", "where": {"success": true}}`.

## Kontakte

Leute der Spielwelt stehen in `Contacts.DEFS` (`godot/scripts/game/contacts.gd`):

```gdscript
"kalle": {"name": "Kalle Brandt", "role": "Hehler am Platz", "seed": 7741, "x": -1.0, "z": 26.0, "yaw": 200.0,
		"text": "Ich kenne hier jeden, und jeder kennt mich.", "demo": true},
```

`seed` bestimmt das Aussehen (wie bei den Passanten), `x`/`z` den Platz (rastet auf den Gehweg ein), `yaw` die Blickrichtung in Grad,
`text` den Satz, wenn kein Auftrag da ist. **Namen müssen erfunden sein**, keine echten Personen, keine Marken.
Zur Laufzeit geht `sys.contacts.add_contact({...})`. Eine Figur ist ein `Pedestrian` in der Rolle `dealer`: Sie steht still, geht
nach einem Stoß zurück an ihren Platz und kommt neu, wenn sie verschwindet. Sie ist **nicht** Hein.

**Beziehung** von −100 bis 100: `relation(id)`, `add_relation(id, wert)`. Worte dazu: Feind, Abgeneigt, Kühl, Neutral, Bekannt,
Vertraut, Freund. Eine Mission kann die Beziehung über `reward.relation`, `penalty.relation` ändern und über
`requires.relation` davon abhängen. Die Übersicht (L) zeigt sie als Balken.

## Orte

`PLACES` in `mission_defs.gd`: `"hinterhof": {"name": "dem Hinterhof an der Westseite", "x": -26.0, "z": 50.0}`. Der Name steht im
Dativ, damit „Geh zu dem Hinterhof …“ stimmt. Zur Laufzeit: `sys.add_place(id, name, x, z)`. Die Koordinaten sind Godot-Koordinaten
(x nach Osten, z nach Süden, der Kiez reicht von −220 bis 220). Das Prüfskript meldet Orte, die weit vom Gehweg liegen.

## Marker für alle Systeme

Jedes System kann etwas auf Karte und Minikarte zeigen, ohne das Gerüst zu kennen:

```gdscript
Events.send("marker_add", {"id": "laden:rewe", "pos": Vector3(12, 0, 30), "label": "Spätkauf", "kind": "shop"})
Events.send("marker_add", {"id": "streife:1", "node": streifen_knoten, "label": "Streife", "kind": "police"})
Events.send("marker_remove", {"id": "laden:rewe"})
```

- `kind`: `mission` (goldene Raute, bekommt zusätzlich Zeichen in der Welt und Bildrand-Pfeil), `shop` (grünes Quadrat), `police` (rotes
  Dreieck), `info` (blauer Punkt). Unbekannte Arten werden `info`.
- Mit `node` folgt der Marker dem Knoten und **verschwindet von selbst**, wenn der Knoten nicht mehr im Baum steht.
- Dieselbe `id` ersetzt den Marker. Die Polizisten der Gruppe `officers` zeigt die Karte ohnehin.
- Das Gerüst benutzt selbst die Kennungen `mission:target` (Ziel der laufenden Mission), `contact:<id>` und `shop:kiosk`.

## Zähler

`stat(name)` liefert eine Zahl, die das Gerüst aus Ereignissen mitzählt und im Spielstand speichert:

| Zähler | zählt |
| --- | --- |
| `sales`, `sale_grams`, `sale_total` | Verkäufe, verkaufte Gramm, Umsatz in € |
| `vehicles_entered`, `vehicles_exited`, `cars_stolen` | Einstiege, Ausstiege, geklaute Autos (`parked` oder `traffic`) |
| `punches`, `shots`, `crimes` | Schläge, Schüsse, gemeldete Straftaten |
| `shops_entered`, `robberies_started`, `robberies`, `robberies_failed` | Läden betreten, Überfälle begonnen, geglückt, misslungen |
| `arrests` | Festnahmen |
| `missions_done`, `missions_failed` | Missionen geschafft, gescheitert |

Neue Zähler braucht man selten: Ein `event`-Schritt mit `count` und `where` leistet dasselbe für eine einzelne Mission. Für Nebenaufgaben
über die ganze Spielzeit kommt ein Eintrag in `COUNTED` in `game_system.gd` dazu (Ereignis → Zählername).

## Ablauf und Spielstand

- Es läuft höchstens **eine** Mission. `start_mission(id)` meldet `false` mit `last_error`, wenn schon eine läuft, die Voraussetzungen
  fehlen oder die Mission fehlerhaft ist.
- Schritte laufen der Reihe nach. Beim Wechsel kommt `mission_step`, am Ende `mission_finished`.
- **Erfolg:** Lohn kommt an (`add_dirty` zeigt „+150 €“), die Beziehung steigt, eine Einblendung zeigt „Mission geschafft“.
  **Scheitern:** Festnahme, Zusammenbruch, Zeit (am Schritt, an der Mission oder beim Paket) oder `abort_mission()`. Die Mission lässt
  sich danach neu holen.
- **Speichern:** Der Abschnitt `game` im Spielstand hält laufende Mission und Schrittnummer, Erledigtes, Beziehungen und Zähler.
  Beim Laden beginnt der aktuelle Schritt **von vorn** (Zähler eines Schritts, Paket und Haltezeit gehen verloren). „Neues Spiel“ löscht alles.

## Neue Art von Ziel

Eine Art ist eine kleine Klasse (`extends StepType`, Datei `step_type.gd`), die nur überschreibt, was sie braucht. Als Beispiel
„Steh still“ (der Spieler soll sich eine Weile nicht bewegen), in 12 Zeilen:

```gdscript
class StandStillStep extends StepType:
	func required() -> Array:
		return ["seconds"]                                      # Pflichtfelder (fehlen sie, meldet die Prüfung es)

	func tick(sys: Node, step: Dictionary, st: Dictionary, dt: float) -> bool:
		if sys.game.player.velocity.length() < 0.1:
			st["t"] = float(st.get("t", 0.0)) + dt             # st ist der Zustand dieses Schritts (nur Zahlen und Texte)
		else:
			st["t"] = 0.0
		return float(st["t"]) >= float(step["seconds"])         # true = erledigt

	func text(_sys: Node, step: Dictionary, _st: Dictionary) -> String:
		return String(step.get("text", "Bleib stehen"))
```

Angemeldet wird sie einmal: `StepTypes.register("stand_still", StandStillStep.new())` (in `_ensure` in `step_types.gd` bei den
eingebauten, oder von einem anderen Teil beim Start). Was man überschreiben kann:

| Methode | Zweck |
| --- | --- |
| `required()` | Liste der Pflichtfelder. |
| `validate(sys, step)` | Weitere Prüfung; gibt eine Fehlermeldung zurück oder `""`. |
| `events_for(step)` | Namen von `Events`, auf die der Schritt wartet; sie kommen in `on_event(sys, step, st, name, data)` (true = erledigt). |
| `start(sys, step, st)` / `finish(sys, step, st)` | Beginn und Ende (auch bei Scheitern): Dinge in der Welt anlegen und wieder wegräumen. |
| `tick(sys, step, st, dt)` | Jedes Bild, solange das Spiel läuft. true = erledigt. |
| `skip(sys, step)` | true, wenn der Schritt beim Erreichen schon erledigt ist: er wird übersprungen (Standard: false). |
| `text(sys, step, st)` / `counter(sys, step, st)` | Satz und Zähler oben links („2 von 3“, `StepTypes.clock(sekunden)`). |
| `target(sys, step, st)` | Wohin der Marker kommt: `Vector3`, `Node3D` (Marker folgt) oder `null`. |
| `handles_time()` | `true`, wenn die Art die Zeitgrenze `time` selbst verwaltet. |

Aus einem Schritt kann man `sys.runner.fail("grund")` rufen, `sys.player_pos()`, `sys.player_mode()`, `sys.resolve(step)` (Ort des
Schritts), `sys.stat(name)` und `sys.contacts` benutzen. **Andere Systeme spricht man nicht direkt an**, nur über `Events`,
Gruppen und `has_method`/`call`.

## Aufrufe für Skripte

`start_mission(id) -> bool`, `abort_mission()`, `active_mission() -> Dictionary` (`id`, `title`, `step`, `steps`, `text`,
`counter`, `type`), `is_done(id)`, `offers() -> Array`, `stat(name) -> int`, `relation(id) -> int`, `add_relation(id, wert)`,
`add_mission(def) -> Array` (meldet Fehler, leer = angemeldet), `add_place(...)`. Das System hängt an der Hauptszene als
`main.systems["game"]`.

## Argumente zum Ausprobieren und für Bilder

Nach `--` übergeben: `--nodemo` (ohne Vorführung: keine Figuren, keine Probe-Mission), `--mission=<id>` (Mission sofort starten),
`--offer=<id>` (Angebot öffnen), `--missions` (Übersicht öffnen), `--bigmap` (große Karte öffnen), `--near=<kontakt|ort>` (Spieler
dorthin stellen). Mit `GameBalance.DEMO_ENABLED = false` in `scripts/game/game_balance.gd` schaltet man die Vorführung dauerhaft ab.
Das Kartenbild (`assets/ui/kiez_map.png`) entsteht mit `python3 godot/tools/build_map.py` (braucht `pillow`).

## Prüfen

```
export XDG_DATA_HOME=/tmp/godot-xdg-game
timeout 290 godot --headless --path godot --script tools/check_missions.gd
```

## Bekannte Grenzen

- Nur eine Mission gleichzeitig; bietet ein Kontakt mehrere an, zeigt das Fenster die erste.
- Ein Spielstand setzt eine laufende Mission am **Anfang des Schritts** fort, nicht mittendrin.
- Das Paket ist ein Kasten mit Beschriftung im Hinweis, kein getragener Gegenstand (der Spieler hält es nicht in der Hand).
- Die Zeit läuft nur im laufenden Spiel (nicht in Fenstern); Zeitgrenzen sind Sekunden Spielzeit, nicht Spielstunden.
- Die Minikarte ist ein Quadrat (kein Kreis). Das Kartenbild ist ein fester Plan des Kiez (Häuser, Straßen, Gleise, Grün); neue Straßen
  erscheinen erst nach `build_map.py`.
- Missions-Marker, die sehr weit weg sind, kleben am Rand der Minikarte; das Zeichen in
  der Welt sieht man auch durch Häuser.
- Orte, die nicht in der Nähe einer begehbaren Fläche liegen, rasten auf die nächste Stelle ein (kann weit weg sein).
