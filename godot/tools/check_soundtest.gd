extends SceneTree
## Prüft die Klangprobe (Auftrag 54, Feinschliff):  godot --headless --path godot --script tools/check_soundtest.gd
## System lädt, Seite hat mindestens 20 Zeilen, „Abspielen“ setzt den Player in Gang, „Alle der Reihe nach“ und „Stopp“ laufen ohne
## Skriptfehler, Zahlen stimmen, `--soundtest` öffnet die Seite. Jede Prüfung druckt OK oder FEHLER; Exit-Code 1 bei Fehlern.

var main: Node
var GS: Node
var failures := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		failures += 1
		print("  FEHLER ", what)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func new_main(args: Dictionary) -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = args
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	for i in 3:
		await physics_frame


func _initialize() -> void:
	GS = root.get_node("GameState")
	GS.save_path = "user://check_soundtest_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	await new_main({"systems": "soundtest", "nocustomers": "1", "nopatrol": "1", "new": "1"})
	var sys = main.systems.get("soundtest")
	ok(sys != null, "System soundtest ist geladen")
	if sys != null:
		await part_page(sys)
		await part_play(sys)
		await part_sequence(sys)
	main.queue_free()
	await frames(3)
	await part_start_arg()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func part_page(sys) -> void:
	print("Seite")
	var entry: Dictionary = {}
	for pg in main.menus.pause_pages:
		if String(pg["label"]) == "Klangprobe":
			entry = pg
	ok(not entry.is_empty(), "das Pausenmenü hat die Seite „Klangprobe“")
	if entry.is_empty():
		return
	var page: Control = (entry["build"] as Callable).call()
	main.add_child(page)
	await frames(2)
	ok(page != null, "der Builder liefert ein Control")
	ok(sys.rows.size() >= 20, "die Seite hat mindestens 20 Zeilen (%d)" % sys.rows.size())
	var groups := {}
	for item in sys.items:
		groups[String(item["group"])] = true
	ok(groups.has("") and groups.has("tram") and groups.has("crime") and groups.has("traffic"), "Gruppen Grundtöne, Bahn, Waffen und Verkehr sind da")
	var punch: Dictionary = {}
	for item in sys.items:
		if String(item["name"]) == "punch":
			punch = item
	ok(not punch.is_empty() and (punch["paths"] as Array).size() == 6, "die Schläge sind eine Zeile mit 6 Varianten")
	ok(sys._row_title(punch).contains("Variante 1 von 6"), "die Zeile sagt „Variante 1 von 6“ (%s)" % sys._row_title(punch))
	# Zahlen aus den Daten (die Hintergrundrechnung läuft, ein Ton pro Bild)
	var st: Dictionary = sys.measure("res://assets/audio/crime/pistol_0.wav")
	ok(bool(st["has_data"]) and float(st["len"]) > 0.6 and float(st["len"]) < 0.8, "Länge des Pistolenschusses stimmt (%.2f s)" % float(st["len"]))
	ok(float(st["peak_db"]) < -2.0 and float(st["peak_db"]) > -4.0, "Spitze des Pistolenschusses etwa -3 dBFS (%.1f)" % float(st["peak_db"]))
	var ogg: Dictionary = sys.measure("res://assets/audio/handleCoins.ogg")
	ok(bool(ogg["ok"]) and not bool(ogg["has_data"]) and float(ogg["len"]) > 0.0, "OGG hat nur die Länge (%.2f s)" % float(ogg["len"]))
	# Die Rechnung läuft je gezeichnetem Bild, nicht je Physikschritt: Unter Last kommen mehrere Physikschritte auf ein Bild,
	# deshalb hier auf gezeichnete Bilder warten.
	var budget: int = sys._pending.size() + 20
	while not sys._pending.is_empty() and budget > 0:
		await process_frame
		budget -= 1
	ok(sys._pending.is_empty(), "die Zahlen aller Töne sind nachgerechnet")
	var all_ok := true
	for p in sys._stats:
		all_ok = all_ok and bool(sys._stats[p]["ok"])
	ok(all_ok, "alle %d Töne lassen sich laden" % sys._stats.size())
	var text: String = sys.copy_list()
	ok(text.split("\n").size() > 60 and text.contains("crime/pistol_0.wav"), "Liste kopieren liefert alle Töne (%d Zeilen)" % text.split("\n").size())
	page.queue_free()
	await frames(2)


func part_play(sys) -> void:
	print("Abspielen")
	var page: Control = (sys.game.menus.pause_pages[sys.game.menus.pause_pages.size() - 1]["build"] as Callable).call()
	main.add_child(page)
	await frames(2)
	var row: Dictionary = {}
	for r in sys.rows:
		if String((r["item"] as Dictionary)["name"]) == "punch":
			row = r
	var btn: Button = row["button"]
	ok(btn.text == "Abspielen", "der Knopf heißt „Abspielen“")
	sys.player.stop()
	btn.pressed.emit()
	# gleich nachsehen: Der Schlag-Ton ist kurz, unter Last wäre er nach ein paar Bildern schon zu Ende
	var started: bool = sys.player.playing and sys.player.stream != null
	await frames(4)
	ok(started, "ein Klick setzt den Player in Gang")
	ok(String(sys.status_label.text).contains("punch"), "die Anzeige nennt den Ton (%s)" % sys.status_label.text)
	var first_stream = sys.player.stream
	btn.pressed.emit()
	await frames(2)
	ok(sys.player.stream != first_stream, "der zweite Klick nimmt die nächste Variante")
	ok(String((row["label_name"] as Label).text).contains("Variante 2 von 6"), "die Zeile zeigt „Variante 2 von 6“ (%s)" % (row["label_name"] as Label).text)
	# Schleife: spielt, endet nach 4 s
	var loop_item: Dictionary = {}
	for item in sys.items:
		if String(item["name"]) == "roll":
			loop_item = item
	sys.play_item(loop_item)
	await frames(10)
	ok(sys.player.playing and sys._stop_at == sys.LOOP_SECONDS, "eine Schleife spielt und hat ein Ende nach %.0f s" % sys.LOOP_SECONDS)
	sys.stop_all()
	await frames(3)
	ok(not sys.player.playing, "Stopp hält den Player an")
	ok(sys.player.process_mode == Node.PROCESS_MODE_ALWAYS, "der Player läuft auch bei angehaltenem Spiel (process_mode ALWAYS)")
	page.queue_free()
	await frames(2)


func part_sequence(sys) -> void:
	print("Alle der Reihe nach")
	var page: Control = (sys.game.menus.pause_pages[sys.game.menus.pause_pages.size() - 1]["build"] as Callable).call()
	main.add_child(page)
	await frames(2)
	sys.play_all()
	await frames(10)
	ok(sys.sequence_running and sys.player.playing, "„Alle der Reihe nach“ läuft und spielt den ersten Ton")
	ok(String(sys.status_label.text).begins_with("1 von"), "die Anzeige nennt Nummer und Namen (%s)" % sys.status_label.text)
	await frames(150)
	ok(sys.sequence_running, "nach einer Weile läuft die Reihe noch")
	sys.stop_all()
	await frames(5)
	ok(not sys.sequence_running and not sys.player.playing, "Stopp beendet die Reihe und den Ton")
	var id_before: int = sys._seq_id
	await frames(120)
	ok(id_before == sys._seq_id and not sys.player.playing, "nach Stopp spielt nichts weiter (kein später Ton)")
	# Klick auf „Abspielen“ unterbricht die Reihe
	sys.play_all()
	await frames(5)
	sys.play_item(sys.items[0])
	await frames(3)
	ok(not sys.sequence_running, "ein Klick auf „Abspielen“ beendet die Reihe")
	sys.stop_all()
	page.queue_free()
	await frames(2)


func part_start_arg() -> void:
	print("Startangabe --soundtest")
	await new_main({"systems": "soundtest", "soundtest": "1", "nocustomers": "1", "nopatrol": "1", "new": "1"})
	await frames(10)
	ok(String(main.menus.kind) == "page", "--soundtest öffnet die Seite im Pausenmenü (Art: %s)" % String(main.menus.kind))
	main.queue_free()
	await frames(3)
