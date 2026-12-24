extends SceneTree
## Was kostet `hausleben` wirklich (Auftrag 69)? Schaltet im selben Lauf blockweise um und vergleicht die Rechenzeit des Hauptfadens je Bild; so
## verfälschen Ladezeit, Wetter und die Zahl der übrigen Passanten nichts.
##   godot --headless --path godot --fixed-fps 60 --script tools/measure_hausleben.gd -- [--runden=20] [--stunde=12.5] [--ort=-3,18] [--figuren=1] [--wetter=clear]
## Stände: `an` alles; `leute` nur die Figuren stehen still und unsichtbar (Helfer, Bewohner, Leute an Haustüren); `aus` das ganze System hält an.
## `--figuren=1` nimmt statt dessen je eine Art Figuren weg. Wer für sie pausiert (`HauslebenSystem.trade`), läuft in „aus“ und „leute“ wieder mit. Dazu die Spitzen: das teuerste Bild des Systems und was darin lief.

const BLOCK := 50
const WARM := 8

var main: Node
var sys: Node
var opts := {}
var cost := {}
var count := {}
var peaks: Array = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://measure_hausleben.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "all", "new": "1", "hour": String(opts.get("stunde", "12.5")), "nocustomers": "1", "nopatrol": "1"}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	sys = main.systems["hausleben"]
	gs.weekday = 1
	main.day_night.running = false
	if opts.has("wetter"):                      # sonst schlägt es womöglich mitten in der Messung um, und alle Markisen fahren
		main.systems["life"].set_weather(String(opts["wetter"]))
		main.systems["life"].model.snap()
	var at := String(opts.get("ort", "-3,18")).split_floats(",")
	main.player.global_position = Vector3(at[0], 0.3, at[1])
	for i in 900:
		await process_frame
	if opts.has("profil"):                      # je Teil 1500 Aufrufe hintereinander, dazu einzelne Funktionen: `--profil=markisen._decide,technik._signs`
		for q: String in sys.parts.keys() + Array(String(opts["profil"]).split(",")):
			var node: Node = sys.parts.get(q.get_slice(".", 0))
			var what := q.get_slice(".", 1) if "." in q else "tick"
			if node == null or not node.has_method(what):
				continue
			var args: Array = [1.0 / 60.0, sys.eye()].slice(0, node.get_method_argument_count(what))
			var t0 := Time.get_ticks_usec()
			for i in 1500:
				node.callv(what, args)
			print("  %-22s %6.1f µs" % [q, (Time.get_ticks_usec() - t0) / 1500.0])
		for what: String in ["_process", "_tick_lent", "_tell_shops", "clock"]:
			var t3 := Time.get_ticks_usec()
			for i in 1500:
				sys.callv(what, [1.0 / 60.0] if what == "_process" else [])
			if what == "_process":
				print("  danach je Teil ", sys.cost, " Spitze ", sys.peak, " lent ", sys.lent.size(), " jumped ", sys.jumped)
			print("  System %-15s %6.1f µs" % [what, (Time.get_ticks_usec() - t3) / 1500.0])
		var t4 := Time.get_ticks_usec()
		for i in 1500:
			sys.allowed("markisen")
		print("  System allowed         %6.1f µs" % ((Time.get_ticks_usec() - t4) / 1500.0))
		for kind: String in ["helfer", "bewohner"]:           # woraus die Zeit einer Figur besteht
			if kind == "helfer":
				for id: String in sys.part("helfer").places:
					if sys.part("helfer").ask("sweep", id):
						break
			else:
				sys.part("bewohner")._someone("win", 900)
			for i in 700:
				sys._process(1.0 / 60.0)
				await process_frame
			var figs := _figures("f_" + kind)
			if figs.is_empty():
				continue
			var fig: Node3D = figs[0]
			var sk := fig.find_child("Skeleton3D", true, false) as Skeleton3D
			print(kind, " ", sk.get_children().map(func(n: Node) -> String: return String(n.name)))
			for n: Node in sk.get_children():
				if n is SkeletonModifier3D:
					var on: bool = n.active
					n.active = false
					var a := _spend(sk)
					n.active = on
					print("  %-26s %6.1f µs" % [n.name, _spend(sk) - a])
			print("  Skelett zusammen           %6.1f µs" % _spend(sk))
			if kind == "helfer":
				var t1 := Time.get_ticks_usec()
				for i in 400:
					fig._physics_process(1.0 / 60.0)
				print("  Passant je Schritt         %6.1f µs" % ((Time.get_ticks_usec() - t1) / 400.0))
		quit()
		return
	var modes: Array = ["an", "leute", "aus"]
	if opts.has("figuren"):
		modes = ["an", "f_helfer", "f_tueren", "f_bewohner", "aus"]
	var figs := 0.0
	var rounds := int(opts.get("runden", "20"))
	var own := 0.0
	sys.spent.clear()
	sys.set_process(false)                      # wird hier von Hand gerufen, damit sich jeder Aufruf einzeln messen lässt
	for r in rounds:
		var order := modes.duplicate()
		order.shuffle()
		for mode: String in order:
			_switch(mode, true)
			for i in WARM:
				_step(mode)
				await process_frame
			for k: String in ["f_helfer", "f_tueren", "f_bewohner"]:
				count[k] = float(count.get(k, 0.0)) + _figures(k).size()
			figs += sys.part("helfer").crew.size() + sys.part("bewohner").live.size() + sys.part("tueren").trips.size()
			for i in BLOCK:
				var t0 := _cpu()
				own += _step(mode)
				await process_frame
				(cost.get_or_add(mode, []) as Array).append(_cpu() - t0)
			_switch(mode, false)
	print("Figuren im Schnitt: %.1f, Passanten %d" % [figs / (rounds * modes.size()), get_node_count_in_group("pedestrians")])
	for k: String in count:
		print("  %s im Schnitt %.2f" % [k, count[k] / (rounds * modes.size())])
	var base := _mid(cost["an"])
	for mode: String in modes:
		print("%-10s mittel %6.2f ms   getrimmt %6.2f   Unterschied zu an %+.2f ms" % [mode, _mean(cost[mode]), _mid(cost[mode]), _mid(cost[mode]) - base])
	peaks.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	if opts.has("marken"):
		for p: Node in main.peds.peds:
			print("  ", p.role, " ", p.state, " ", p.is_in_group("pedestrians"), " ", p.get_meta_list(), " ", snappedf(p.global_position.distance_to(root.get_viewport().get_camera_3d().global_position), 1.0))
	print("je Teil (geglättet, Uhrzeit): ", ", ".join(sys.cost.keys().map(func(k: String) -> String: return "%s %.0f µs" % [k, sys.cost[k]])), ", pausiert %d" % sys.lent.size())
	for m: Object in sys.part("markisen")._busy:
		print("  in Bewegung: ", m.key, " out ", m.out, " Ziel ", m.goal, " Tempo ", m.speed, " wartet auf Kurbel ", m.manned, " Wasser ", m.water, " schwingt ", m.swing, " ", m.swing_v, " Abstand ", m.dist, " Regen ", sys.rain)
	for c: Dictionary in sys.part("helfer").crew:
		print("  draußen: ", c["place"]["shop"], " ", c["job"], " Schritt ", c["steps"][0][0] if not c["steps"].is_empty() else "-", " ", snappedf(c["t"], 0.1), " s, noch ", c["steps"].size(), " Zustand ", c["ped"].state, " bei ", c["ped"].global_position, " Abstand ", snappedf(c["ped"].cam_dist, 0.1), " stats ", sys.part("helfer").stats)
	print("je Bild: ", ", ".join(sys.spent.keys().map(func(k: String) -> String: return "%s %.0f" % [k, sys.spent[k] / peaks.size()])), " µs")
	print("eigene Aufrufe im Mittel %.3f ms" % (peaks.reduce(func(a: float, p: Array) -> float: return a + p[0], 0.0) / peaks.size() / 1000.0))
	print("eigene Aufrufe: 99 %% unter %.2f ms, größte: %s" % [peaks[peaks.size() / 100][0] / 1000.0, str(peaks.slice(0, 8).map(func(p: Array) -> String: return "%.2f %s" % [p[0] / 1000.0, p[1]]))])
	quit()


func _step(mode: String) -> float:
	if mode == "aus":
		return 0.0
	for k: String in sys.peak:
		sys.peak[k] = 0.0
	var t0 := Time.get_ticks_usec()
	sys._process(1.0 / 60.0)
	var us := Time.get_ticks_usec() - t0
	var top := ""
	if us > 700:
		for k: String in sys.peak:
			if top == "" or sys.peak[k] > sys.peak[top]:
				top = k
	peaks.append([us, top])
	return us


func _figures(kind := "") -> Array:
	var out: Array = []
	for c: Dictionary in (sys.part("helfer").crew if kind in ["", "f_helfer"] else []) + (sys.part("tueren").trips if kind in ["", "f_tueren"] else []):
		if is_instance_valid(c.get("ped")):
			out.append(c["ped"])
	for a: Dictionary in (sys.part("bewohner").live if kind in ["", "f_bewohner"] else []):
		out.append(a["p"]["fig"])
	return out


var _off: Array = []

func _switch(mode: String, on: bool) -> void:
	if not on:
		for e: Array in _off:
			if is_instance_valid(e[0]):
				e[0].process_mode = e[1]
				if e[0] is Node3D:
					e[0].visible = e[2]
		_off.clear()
		return
	var list: Array = []
	if mode == "leute" or mode == "aus":
		list = _figures()
	elif mode.begins_with("f_"):
		list = _figures(mode)
	if mode == "aus":
		list += sys.parts.values()
	if mode == "leute" or mode == "aus":
		for e: Dictionary in sys.lent:
			if is_instance_valid(e["ped"]):
				_off.append([e["ped"], e["ped"].process_mode, e["ped"].visible])
				e["ped"].process_mode = Node.PROCESS_MODE_INHERIT
	for n: Node in list:
		_off.append([n, n.process_mode, n.get("visible")])
		n.process_mode = Node.PROCESS_MODE_DISABLED
		if n is Node3D and n in _figures():
			n.visible = false


static func _spend(sk: Skeleton3D) -> float:
	var t0 := Time.get_ticks_usec()
	for i in 400:
		sk.advance(1.0 / 60.0)
		sk.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)
	return (Time.get_ticks_usec() - t0) / 400.0


static func _cpu() -> int:
	var f := FileAccess.open("/proc/self/schedstat", FileAccess.READ)
	return int(f.get_line().get_slice(" ", 0).to_int() / 1000.0) if f != null else Time.get_ticks_usec()


static func _mean(list: Array) -> float:
	var s := 0.0
	for v: int in list:
		s += v
	return s / list.size() / 1000.0


## Mittel ohne die teuersten und billigsten zehn Prozent
static func _mid(list: Array) -> float:
	var l := list.duplicate()
	l.sort()
	return _mean(l.slice(l.size() / 10, l.size() * 9 / 10))
