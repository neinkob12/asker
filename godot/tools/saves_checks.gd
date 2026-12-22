extends Node
## Rumpf von `check_saves.gd`. Vier Teile:
##   dateien  schreiben über die Zwischendatei, kaputte, alte, neuere und fremde Dateien, verdrehte Abschnitte
##   laeufe   ein Testspielstand überschreibt nie den eigenen, der vorige Lauf bleibt, automatisch nur an sicheren Stellen, Hauptmenü
##   stande   jeder mitgelieferte Stand lädt, zeigt seinen Moment, kommt gleich wieder heraus und läuft 20 Sekunden ohne Fehler
##   seite    Ladeseite: Zeilen, speichern, laden, löschen mit Rückfrage

const OWN := "user://check_saves/eigener.json"

## Sammelt Fehler der Engine und der Skripte, während ein Stand läuft.
class Ears extends Logger:
	var heard: Array = []
	var on := false
	var lock := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _notify: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if on and type != ERROR_TYPE_WARNING:
			lock.lock()
			heard.append("%s:%d %s %s %s" % [file.get_file(), line, function, code, rationale])
			lock.unlock()

var main: Node
var saves: Node
var checks := 0
var bad := 0
var ears := Ears.new()


func arg(key: String, fallback := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return fallback


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		bad += 1
		print("  FEHLER ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func seconds(s: float) -> void:
	await frames(int(s * 60.0))


func loaded() -> void:
	var n := 0
	while saves.loading and n < 1800:
		await get_tree().process_frame
		n += 1
	await frames(3)


func run() -> int:
	OS.add_logger(ears)
	SaveStore.dir = "user://check_saves/slots/"
	_clean()
	GameState.save_path = OWN
	GameState.autosave_enabled = false
	Sfx.enabled = false
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "hour": "13", "home": "0"}
	add_child(main)
	while not main.game_ready:
		await get_tree().process_frame
	saves = main.systems["saves"]
	var only := arg("only").split(",", false)
	for part in ["dateien", "laeufe", "stande", "seite"]:
		if only.is_empty() or only.has(part):
			print("== ", part)
			await call("_" + part)
	SaveStore.finish()
	_clean()
	OS.remove_logger(ears)
	print("%d Prüfungen, %d Fehler" % [checks, bad])
	return bad


func _clean() -> void:
	for d: String in [SaveStore.dir, "user://check_saves/"]:
		if DirAccess.dir_exists_absolute(d):
			for f in DirAccess.get_files_at(d):
				DirAccess.remove_absolute(d + f)


func put(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


# ====================================================================================================== Dateien

func _dateien() -> void:
	var p := SaveStore.slot_path(1)
	GameState.dirty = 1234.0
	ok(saves.save_slot(1) == "", "Ein Platz lässt sich speichern")
	ok(not FileAccess.file_exists(p + ".tmp"), "die Zwischendatei ist danach weg")
	var good := FileAccess.get_file_as_string(p)
	GameState.dirty = 2345.0
	saves.save_slot(1)
	ok(FileAccess.file_exists(p + ".bak") and is_equal_approx(float(SaveStore.head(p)["dirty"]), 2345.0), "die Fassung davor liegt als .bak daneben")
	put(p, good.left(good.length() / 2))
	var r := SaveStore.read(p)
	ok(r["ok"] and r["backup"] and is_equal_approx(float(r["data"]["dirty"]), 1234.0) and String(r["error"]) != "", "halbe Datei: die Fassung davor lädt, mit Meldung („%s“)" % r["error"])
	DirAccess.remove_absolute(p + ".bak")
	for e: Array in [["halb", good.left(300)], ["leer", ""], ["Text", "hallo"], ["Liste", "[1,2]"], ["fremd", "{\"a\": 1}"], ["Fassung verdreht", "{\"version\": \"zwei\", \"dirty\": 1, \"hour\": 2}"],
			["neuer", "{\"version\": 99, \"dirty\": 1, \"hour\": 2}"], ["Nullbytes", "\\0"]]:
		put(p, e[1])
		if e[0] == "Nullbytes":
			var f := FileAccess.open(p, FileAccess.WRITE)
			f.store_buffer(PackedByteArray([0, 0, 1, 2, 255, 0, 9]))
			f.close()
		var before: float = GameState.dirty
		var err: String = saves.load_path(p)
		ok(err.length() > 10 and not saves.loading and is_equal_approx(GameState.dirty, before), "%s: Meldung statt Absturz („%s“)" % [e[0], err])
	ok(String(SaveStore.read(SaveStore.slot_path(6))["error"]) != "", "eine Datei, die es nicht gibt, sagt es")
	SaveStore.delete(p)

	# ein Stand der ersten Fassung: ohne Lauf, ohne Abschnitt „world“, ohne Kopf
	GameState.new_game()
	await frames(5)
	GameState.dirty = 555.0
	var old: Dictionary = GameState.to_dict().duplicate(true)
	old["version"] = 1
	old.erase("run")
	old.erase("test")
	(old["sections"] as Dictionary).erase("world")
	old["sections"]["wanted"]["description"] = {"key": "veh:123", "text": "Kombi, rot", "on_foot": false}
	put(SaveStore.slot_path(2), JSON.stringify(old))
	ok(saves.load_path(SaveStore.slot_path(2)) == "", "ein Stand der ersten Fassung lädt")
	await loaded()
	ok(is_equal_approx(GameState.dirty, 555.0) and GameState.run_id != "", "sein Geld stimmt, und er hat jetzt eine Kennung")
	ok(String(SaveStore.read(SaveStore.slot_path(2))["data"]["sections"]["wanted"]["description"]["key"]) == "gone", "die alte Autonummer der Fahndung zählt nicht mehr")

	# jeden Abschnitt einzeln verdrehen: fehlend, falscher Typ, falsche Felder
	var base: Dictionary = SaveStore.read("res://data/saves/verfolgung.json")["data"]
	ears.heard.clear()
	ears.on = true
	var dice := RandomNumberGenerator.new()
	dice.seed = 56
	for id: String in (base["sections"] as Dictionary).keys():
		for how in ["fehlt", "Typ", "Felder", "leer"]:
			var d: Dictionary = base.duplicate(true)
			match how:
				"fehlt": (d["sections"] as Dictionary).erase(id)
				"Typ": d["sections"][id] = "kaputt"
				"leer": d["sections"][id] = {}
				"Felder": d["sections"][id] = _twist(d["sections"][id], dice)
			await saves.put_state(d)
			await frames(2)
	for k: String in base.keys():
		if k in ["version", "sections"]:
			continue
		var d: Dictionary = base.duplicate(true)
		d[k] = _wrong(d[k], dice)
		await saves.put_state(d)
		await frames(2)
	ears.on = false
	ok(ears.heard.is_empty(), "verdrehte Abschnitte und Felder laden ohne Fehler %s" % [ears.heard.slice(0, 6)])
	ok(is_finite(GameState.dirty) and is_finite(main.player.global_position.x), "Geld und Ort bleiben gültige Zahlen")
	GameState.new_game()
	await seconds(1.0)
	SaveStore.delete(SaveStore.slot_path(2))


## Etwa jedes dritte Feld bekommt einen Wert vom falschen Typ, auch eine Ebene tiefer.
func _twist(v: Variant, dice: RandomNumberGenerator, depth := 0) -> Variant:
	if not v is Dictionary:
		return v
	var out := {}
	for k: Variant in v:
		if dice.randf() < 0.34:
			out[k] = _wrong(v[k], dice)
		else:
			out[k] = _twist(v[k], dice, depth + 1) if depth < 2 else v[k]
	return out


func _wrong(v: Variant, dice: RandomNumberGenerator) -> Variant:
	var list: Array = ["x", 1.0, [], {}, null, true, INF]
	var w: Variant = list[dice.randi() % list.size()]
	return "y" if typeof(w) == typeof(v) else w


# ====================================================================================================== Läufe

func _laeufe() -> void:
	SaveStore.finish()
	GameState.new_game()
	await frames(5)
	GameState.dirty = 4321.0
	ok(GameState.save(), "der eigene Lauf ist gespeichert")
	var mine := GameState.run()
	ok(saves.load_path("res://data/saves/boss.json") == "", "aus dem eigenen Lauf einen Testspielstand laden")
	await loaded()
	ok(GameState.test_run == "boss" and GameState.dirty > 40000.0, "der Testlauf läuft")
	GameState.save()
	var own := SaveStore.read(OWN)
	ok(is_equal_approx(float(own["data"]["dirty"]), 4321.0) and String(own["data"]["run"]) == mine, "der eigene Stand ist unberührt")
	ok(FileAccess.file_exists(SaveStore.test_path()), "der Testlauf hat seine eigene Datei")
	GameState.autosave_enabled = true
	GameState.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	GameState.autosave_enabled = false
	ok(is_equal_approx(float(SaveStore.head(OWN)["dirty"]), 4321.0), "auch beim Beenden")
	ok(saves.load_path(OWN) == "", "zurück zum eigenen Stand")
	await loaded()
	ok(is_equal_approx(GameState.dirty, 4321.0) and GameState.test_run == "" and GameState.run_id == mine, "er ist wieder da")

	# neues Spiel: der alte Lauf bleibt als „Vorheriger Stand“
	GameState.new_game()
	await frames(5)
	GameState.save()
	var prev := SaveStore.head(SaveStore.previous_path(OWN))
	ok(prev["ok"] and is_equal_approx(float(prev["dirty"]), 4321.0), "nach „Neues Spiel“ liegt der alte Lauf als „Vorheriger Stand“ da")
	GameState.dirty = 99.0
	GameState.save()
	saves.load_path(SaveStore.previous_path(OWN))
	await loaded()
	ok(is_equal_approx(GameState.dirty, 4321.0) and is_equal_approx(float(SaveStore.head(SaveStore.previous_path(OWN))["dirty"]), 99.0), "den vorigen laden tauscht die beiden, keiner geht verloren")

	# automatisch
	GameState.autosave_enabled = true
	await seconds(1.0)
	var n: int = saves.stats["autosaves"]
	GameState.dirty = 777.0
	saves.request(0.0)
	await seconds(0.5)
	SaveStore.finish()
	ok(int(saves.stats["autosaves"]) == n + 1 and is_equal_approx(float(SaveStore.head(OWN)["dirty"]), 777.0), "an einer ruhigen Stelle speichert es von selbst (%.1f ms im Hauptfaden) %s" % [saves.stats["snapshot_ms"], saves.last_block])
	var wanted: Node = main.systems["wanted"]
	main.patrol.enabled = false                         # niemand soll hier wirklich kommen und verhaften
	wanted.set_level(2)
	GameState.dirty = 888.0
	saves.request(0.0)
	await seconds(4.0)
	SaveStore.finish()
	ok(is_equal_approx(float(SaveStore.head(OWN)["dirty"]), 777.0) and saves.last_block == "Fahndung", "in der Fahndung nicht (%s)" % saves.last_block)
	wanted.set_level(0)
	main.patrol.reset()
	main.patrol.enabled = true
	main.menus.open_pause()
	await get_tree().process_frame
	ok(saves.unsafe() == "Szene", "bei offenem Menü auch nicht")
	main.menus.close()
	await seconds(3.0)
	SaveStore.finish()
	ok(is_equal_approx(float(SaveStore.head(OWN)["dirty"]), 888.0), "danach holt es das nach (%s)" % saves.last_block)
	GameState.autosave_enabled = false

	# Hauptmenü
	main.menus.kind = ""
	var stamp := FileAccess.get_file_as_string(OWN)
	saves.main_menu = MainMenu.new(saves)
	saves.add_child(saves.main_menu)
	saves.main_menu.open()
	await seconds(1.0)
	ok(main.menus.kind == "main" and not get_tree().paused and not main.hud.visible and GameState.hold_saves, "Hauptmenü: die Kulisse lebt, das HUD ist weg, nichts wird gespeichert")
	ok(saves.save_slot(3) != "", "aus dem Hauptmenü lässt sich nichts speichern")
	ok(FileAccess.get_file_as_string(OWN) == stamp, "der Stand ist unberührt")
	saves.load_path(OWN)
	await loaded()
	ok(not saves.in_menu and main.hud.visible and is_equal_approx(GameState.dirty, 888.0) and not GameState.hold_saves and not GameState.invulnerable, "„Weiterspielen“ bringt einen zurück ins Spiel")


# ====================================================================================================== Mitgelieferte Stände

func _stande() -> void:
	var list := SaveStore.shipped()
	ok(list.size() >= 10, "%d Testspielstände liegen bei" % list.size())
	var nur := arg("nur").split(",", false)
	var secs := float(arg("sekunden", "20"))
	for e: Dictionary in list:
		var id: String = e["id"]
		if not nur.is_empty() and not nur.has(id):
			continue
		print("-- %s" % e["title"])
		var h := SaveStore.head(e["path"])
		ok(h["ok"] and String(e["text"]).length() > 20 and String(h["place"]) != "" and SaveStore.image(e["path"]) != null, "Satz, Ort und Bild sind da")
		ears.heard.clear()
		ears.on = true
		ok(saves.load_path(e["path"]) == "", "lädt")
		await loaded()
		ok(call("_moment_" + id), "zeigt den Moment: %s" % _facts())
		var problems := _round(SaveStore.read(e["path"])["data"])
		ok(problems.is_empty(), "was in der Datei steht, steht im Spiel %s" % [problems.slice(0, 5)])
		# noch einmal durch Speichern und Laden: gleich heraus wie hinein
		var a: Dictionary = JSON.parse_string(JSON.stringify(GameState.snapshot(), "", true, true))
		await saves.put_state(a.duplicate(true))
		var diff: Array = []
		_compare(a, JSON.parse_string(JSON.stringify(GameState.snapshot(), "", true, true)), "", diff)
		ok(diff.is_empty(), "Speichern und Laden ergibt denselben Zustand %s" % [diff.slice(0, 5)])
		await seconds(secs)
		if main.player_mode() == "car" and id != "":          # und man kommt vom Fleck
			await saves.put_state(a.duplicate(true))
			await frames(20)
			var from: Vector3 = main.player_pos()
			main.current_vehicle.test_input = Vector2(1.0, 0.0)
			await seconds(4.0)
			var way: float = from.distance_to(main.player_pos())
			ok(way > 25.0, "mit Vollgas kommt man in 4 Sekunden %d m weit" % int(way))
		ears.on = false
		ok(ears.heard.is_empty(), "läuft %d Sekunden ohne Fehler %s" % [int(secs), ears.heard.slice(0, 4)])
		ok(main.player_pos().y > -3.0 and _cars_ok(), "niemand fällt durch die Welt")


func _facts() -> String:
	return "%s, %02d:%02d Uhr, %s, %d g, Ruf %d, Stufe %d, %s" % [saves.place_name(), int(GameState.hour), int(fposmod(GameState.hour, 1.0) * 60.0), Glass.euro(GameState.dirty), GameState.total_grams(),
			int(GameState.reputation), main.systems["wanted"].level, main.player_mode() if main.player_mode() != "" else "zu Fuß"]


func _cars_ok() -> bool:
	for v: Node3D in main.vehicles.get_children():
		if v.global_position.y < -2.0:
			return false
	return true


## Vergleicht das Wichtige aus der Datei mit dem laufenden Spiel.
func _round(d: Dictionary) -> Array:
	var out: Array = []
	if absf(GameState.dirty - float(d["dirty"])) > 0.5: out.append("Geld")
	if absf(GameState.reputation - float(d["reputation"])) > 0.5: out.append("Ruf")
	for s: String in d["stock"]:
		if GameState.grams_of(s) != int(d["stock"][s]): out.append("Ware " + s)
	if absf(GameState.hour - float(d["hour"])) > 0.3: out.append("Uhrzeit")
	var w: Dictionary = d["sections"]["world"]
	if main.vehicles.get_child_count() != (w["vehicles"] as Array).size(): out.append("Autos %d" % main.vehicles.get_child_count())
	if main.systems["home"].outfit != d["sections"]["home"]["outfit"]: out.append("Outfit")
	var orders: Array = main.systems["deal"].orders.orders
	if orders.size() < (d["sections"]["deal"]["orders"]["orders"] as Array).size(): out.append("Bestellungen %d" % orders.size())
	return out


## Unterschiede zweier Stände; Zahlen dürfen in der letzten Stelle, Orte um ein Stück Federweg abweichen.
func _compare(a: Variant, b: Variant, at: String, out: Array) -> void:
	if at in ["/meta/saved_at", "/rng_state"] or (at == "/sections/wanted/description/key" and str(a).begins_with("veh:") and str(b).begins_with("veh:")):      # Autos haben nach dem Laden eine neue Nummer
		return
	if a is Dictionary and b is Dictionary:
		for k: Variant in a:
			_compare(a[k], b.get(k), at + "/" + str(k), out)
		for k: Variant in b:
			if not a.has(k):
				out.append("%s/%s neu" % [at, k])
	elif a is Array and b is Array:
		if a.size() != b.size():
			out.append("%s %d/%d" % [at, a.size(), b.size()])
			return
		for i in a.size():
			_compare(a[i], b[i], "%s/%d" % [at, i], out)
	elif a is float and b is float:
		var room := 0.35 if at.contains("pos") or at.contains("yaw") or at.contains("last_known") else maxf(absf(a) * 1.0e-6, 0.02)
		if absf(a - b) > room:
			out.append("%s %s/%s" % [at, a, b])
	elif a != b:
		out.append("%s %s/%s" % [at, a, b])


func _count(status: String) -> int:
	return main.systems["deal"].orders.orders.filter(func(o: Dictionary) -> bool: return String(o["status"]) == status).size()


func _in_flat() -> bool:
	return main.systems["home"].in_flat(main.systems["home"].to_local(main.player_pos()))


func _moment_aufwachen() -> bool:
	return _in_flat() and GameState.day == 0 and absf(GameState.hour - 8.0) < 0.2 and GameState.sales_count == 0


func _moment_erster_deal() -> bool:
	return main.systems["game"].runner.active_id == "erster_tag" and main.systems["game"].runner.step_index == 4 and main.player_pos().distance_to(main.kiosk.global_position) < 14.0


func _moment_haltestelle() -> bool:
	return main.systems["game"].runner.active_id == "erster_tag" and main.systems["game"].runner.step_index == 5 and Vector2(main.player_pos().x - 62.0, main.player_pos().z - 74.0).length() < 8.0


func _moment_stammkunden() -> bool:
	return _count("ask") + _count("agreed") >= 1 and GameState.regulars.size() >= 2 and GameState.total_grams() > 0 and Corners.at(main.player_pos()) == "chlodwig"


func _moment_lieferanten() -> bool:
	return Suppliers.met_ids().size() >= 3 and _count("agreed") >= 2 and _count("ask") >= 1 and main.systems["deal"].jobs.offers.size() >= 1


func _moment_bewaffnet() -> bool:
	var a: Node = main.systems["crime"].armory
	return a.owned.size() >= 5 and main.vehicles.get_child_count() == 1 and main.player_pos().distance_to((main.vehicles.get_child(0) as Node3D).global_position) < 8.0 and main.systems["deal"].stash_items("home").size() >= 2


func _moment_verfolgung() -> bool:
	return main.systems["wanted"].level == 3 and main.player_mode() == "car" and main.patrol.chasing and main.current_vehicle.damage > 20.0 and main.current_vehicle.glass_level == 1


func _moment_streifenwagen() -> bool:
	return main.systems["wanted"].level == 2 and main.player_mode() == "car" and main.current_vehicle.has_meta("emergency_kind") and bool(main.systems["traffic"].stolen.unit_of(main.current_vehicle)["veh"].siren)


func _moment_regennacht() -> bool:
	return main.systems["life"].model.state in ["shower", "storm"] and (GameState.hour > 22.0 or GameState.hour < 3.0) and main.systems["home"].outfit == "regen"


func _moment_rheinufer() -> bool:
	return main.player_mode() == "bike" and main.riding.mounted.kind == "bike" and main.player_pos().x > 560.0


func _moment_boss() -> bool:
	return _in_flat() and Suppliers.met_ids().size() == Suppliers.DEFS.size() and main.vehicles.get_child_count() == 3 and GameState.stock.size() == Sorts.ids().size() and main.systems["crime"].armory.owned.size() >= 7


# ====================================================================================================== Ladeseite

func find(from: Node, text: String, nth := 0) -> Button:
	for b: Button in from.find_children("*", "Button", true, false):
		if b.text.strip_edges() == text:
			if nth == 0:
				return b
			nth -= 1
	return null


func _seite() -> void:
	SaveStore.finish()
	for n in range(1, 7):
		SaveStore.delete(SaveStore.slot_path(n))
	GameState.new_game()
	await seconds(1.0)
	GameState.dirty = 640.0
	GameState.save()
	var m: Menus = main.menus
	m.open_pause()
	await get_tree().process_frame
	ok(find(m.root, "Spielstände") != null, "das Pausenmenü hat den Eintrag „Spielstände“")
	find(m.root, "Spielstände").pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var panel: SavePanel = m.root.find_children("*", "SavePanel", true, false)[0] if not m.root.find_children("*", "SavePanel", true, false).is_empty() else null
	if panel == null:
		for c in m.root.find_children("*", "VBoxContainer", true, false):
			if c is SavePanel:
				panel = c
	ok(panel != null, "die Ladeseite öffnet sich")
	if panel == null:
		return
	ok(panel.get_combined_minimum_size().x <= SavePanel.WIDTH, "sie passt in die Breite (%d)" % int(panel.get_combined_minimum_size().x))
	find(panel, "Speichern").pressed.emit()
	await get_tree().process_frame
	ok(is_equal_approx(float(SaveStore.head(SaveStore.slot_path(1))["dirty"]), 640.0), "„Speichern“ füllt Platz 1")
	GameState.dirty = 650.0
	find(panel, "Speichern").pressed.emit()
	await get_tree().process_frame
	ok(find(panel, "Ja") != null and is_equal_approx(float(SaveStore.head(SaveStore.slot_path(1))["dirty"]), 640.0), "ein belegter Platz fragt vor dem Überschreiben")
	find(panel, "Nein").pressed.emit()
	await get_tree().process_frame
	ok(find(panel, "Ja") == null and is_equal_approx(float(SaveStore.head(SaveStore.slot_path(1))["dirty"]), 640.0), "„Nein“ ändert nichts")
	find(panel, "Speichern").pressed.emit()
	await get_tree().process_frame
	find(panel, "Ja").pressed.emit()
	await get_tree().process_frame
	ok(is_equal_approx(float(SaveStore.head(SaveStore.slot_path(1))["dirty"]), 650.0), "„Ja“ überschreibt")
	GameState.dirty = 1.0
	saves.load_path(SaveStore.slot_path(1))
	await loaded()
	ok(is_equal_approx(GameState.dirty, 650.0) and not m.is_open() and not get_tree().paused, "Laden schließt das Menü und bringt den Stand")
	m.open_pause()
	m._open_pause_page(m.pause_pages[0])
	await get_tree().process_frame
	await get_tree().process_frame
	for c in m.root.find_children("*", "VBoxContainer", true, false):
		if c is SavePanel:
			panel = c
	var before := FileAccess.file_exists(SaveStore.slot_path(1))
	# der letzte „Löschen“-Knopf gehört zu Platz 1 (davor stehen „Vorheriger Stand“ und „Letzter Testlauf“)
	var last: Button
	for b: Button in panel.find_children("*", "Button", true, false):
		if b.text.strip_edges() == "Löschen":
			last = b
	last.pressed.emit()
	await get_tree().process_frame
	ok(before and FileAccess.file_exists(SaveStore.slot_path(1)) and find(panel, "Ja") != null, "Löschen fragt nach")
	find(panel, "Ja").pressed.emit()
	await get_tree().process_frame
	ok(not FileAccess.file_exists(SaveStore.slot_path(1)), "danach ist der Platz frei")
	m.close()
	await seconds(0.5)
