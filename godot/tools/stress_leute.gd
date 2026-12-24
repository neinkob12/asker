extends SceneTree
## Friert das Spiel beim Umziehen der Leute ein? Läuft mit echtem Bild (klein), baut Läden im Hintergrund und schaltet dabei dauernd um:
## Vorzeige-Platz an und aus, Grafikstufe, Sprung zu einem anderen Laden, neue Leute. Ein Wächter-Faden meldet jeden Stillstand.
##   xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 320x180 --script res://tools/stress_leute.gd -- [--runden=60] [--seed=1]

const LIMIT := 45.0                 # so lange ohne neues Bild UND ohne Rechenzeit gilt als festgefahren, s (der Software-Treiber übersetzt Shader minutenlang)

var _beat := 0
var _what := "Laden"
var _stop := false
var _n := 0                         # gerade umgezogene Leute
var _most := 0
var _moves := 0                     # so oft wechselten alle zwischen altem und neuem Aussehen
var _busy := 0                      # so oft lief dabei im Hintergrund ein Raumbau


func _initialize() -> void:
	_run.call_deferred()


func _watch() -> void:
	var last := -1
	var since := Time.get_ticks_msec()
	var cpu := 0.0
	while not _stop:
		OS.delay_msec(1000)
		var f := FileAccess.open("/proc/self/stat", FileAccess.READ)
		var w := f.get_line().get_slice(") ", 1).split(" ")
		var now := (float(w[11]) + float(w[12])) / 100.0          # Rechenzeit aller Fäden, s
		var busy := now - cpu > 0.2
		cpu = now
		if _beat != last or busy:
			last = _beat
			since = Time.get_ticks_msec()
		elif Time.get_ticks_msec() - since > LIMIT * 1000.0:
			print("FESTGEFAHREN seit %.0f s bei: %s" % [LIMIT, _what])
			since = Time.get_ticks_msec() + 100000000


func _wait(n: int) -> void:
	for i in n:
		await process_frame
		_beat += 1


func _run() -> void:
	var o := {"runden": "60", "seed": "1", "platz": "figuren"}
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		o[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var t := Thread.new()
	t.start(_watch)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(o["seed"])
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://stress_leute_%s.json" % o["seed"]
	gs.autosave_enabled = false
	gs.delete_save()
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "home": "0", "menu": "0", "nopatrol": "1", "systems": "life,figures,shops,platz", "platz": o["platz"], "grafik": "hoch"}
	PlatzLook.wanted = false
	root.add_child(main)
	while not main.game_ready:
		await process_frame
		_beat += 1
	print("bereit nach %.1f s" % (Time.get_ticks_msec() / 1000.0))
	var platz: Node = main.systems["platz"]
	var shops: Array = main.systems["shops"].all_shops()
	var worst := 0.0
	var built := 0
	for r in int(o["runden"]):
		var shop: Node3D = shops[rng.randi() % shops.size()]
		_what = "Sprung zu %s" % shop.name
		main.player.global_position = shop.global_position + Vector3(rng.randf_range(-6, 6), 0.4, rng.randf_range(-6, 6))
		main.player.rotation.y = rng.randf() * TAU
		for q in 3:
			var p: Node3D = (load("res://scripts/pedestrian.gd") as GDScript).new()
			p.setup(rng.randi() % 100000)
			main.add_child(p)
			p.global_position = main.player.global_position + Vector3(rng.randf_range(-4, 4), 0.2, rng.randf_range(-4, 4))
		await _wait(rng.randi_range(1, 4))
		for q in 3:
			var t0 := Time.get_ticks_msec()
			_busy += 1 if PoolWait._open.any(func(m: Array) -> bool: return not m[0]) else 0
			match rng.randi() % 3:
				0, 1:
					_what = "Schalter %s, Raumbau offen: %d" % [not PlatzLook.wanted, PoolWait._open.size()]
					platz.switch(not PlatzLook.wanted)
				2:
					_what = "Grafikstufe"
					GraphicsLevel.current.apply(rng.randi() % GraphicsLevel.LADDER.size())
			await _wait(rng.randi_range(1, 3))
			var n := get_nodes_in_group(LeuteModell.GROUP).filter(func(m: Node) -> bool: return LeuteModell.dressed(m)).size()
			if (n > 0) != (_n > 0):
				_moves += 1
			_n = n
			_most = maxi(_most, n)
			worst = maxf(worst, (Time.get_ticks_msec() - t0) / 1000.0)
		for k: String in main.systems["shops"].rooms:
			built += 1 if main.systems["shops"].room_ready(k) else 0
		if r % 5 == 4:
			print("Runde %d nach %.0f s, längste Umschaltung %.1f s, fertige Räume gesehen %d, Leute neu: %d" % [r + 1, Time.get_ticks_msec() / 1000.0, worst, built, get_nodes_in_group(LeuteModell.GROUP).filter(func(m: Node) -> bool: return LeuteModell.dressed(m)).size()])
	print("fertig, kein Stillstand: %d Mal umgezogen (bis zu %d Leute), %d Mal lief beim Umschalten ein Raumbau" % [_moves, _most, _busy])
	_stop = true
	t.wait_to_finish()
	OS.kill(OS.get_process_id())
