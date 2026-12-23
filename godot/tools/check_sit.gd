extends SceneTree
## Misst die Augenhöhe beim Hinsetzen und Aufstehen (Auftrag 63, Thema 7) je Bild: in der Bahn, im Bus (auch auf der erhöhten Rückbank) und
## auf einer Bank. Verlangt: Wer wieder steht, ist so groß wie vorher; keine Stufe, kein Unterschwinger.
##   godot --headless --path godot --fixed-fps 60 --script tools/check_sit.gd [-- --nur=bahn|bus|bank|auto] [--kurve]

var failures := 0
var checks := 0
var main: Node
var ride
var player
var EV: Node


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  %s %s" % ["OK    " if cond else "FEHLER", what])


func _arg(n: String, fallback := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a == "--" + n:
			return "1"
		if a.begins_with("--" + n + "="):
			return a.get_slice("=", 1)
	return fallback


func _initialize() -> void:
	_run.call_deferred()


func until(cond: Callable, sec: float) -> bool:
	for i in int(sec * 60.0):
		if cond.call():
			return true
		await physics_frame
	return cond.call()


func _run() -> void:
	var gs := root.get_node("GameState")
	gs.save_path = "user://check_sit_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,tram,transit,feel", "nocustomers": "1", "nopatrol": "1", "hour": "13.0", "new": "1"}
	root.add_child(main)
	await until(func() -> bool: return main.game_ready, 20.0)
	player = main.player
	ride = main.systems.get("transit")
	main.day_night.running = false
	var only := _arg("nur")
	if only in ["", "auto"]:
		await _car()                                 # zuerst: am Startplatz ist es frei
	if only in ["", "bahn"]:
		await _tram()
	if only in ["", "bus"]:
		await _bus()
	if only in ["", "bank"]:
		await _bench()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	gs.delete_save()
	quit(1 if failures > 0 else 0)


## Aussteigen aus dem Auto: Der Spieler wird neben die Tür gesetzt, die Augen dürfen dabei weder fallen noch einsinken.
func _car() -> void:
	print("== Auto")
	var at: Vector3 = main.player_pos()
	await until(func() -> bool: return player.is_on_floor(), 3.0)
	await until(func() -> bool: return false, 1.0)
	var stand: float = player.camera.global_position.y - player.global_position.y
	main.enter_vehicle(main.spawn_vehicle("limousine", Color(0.3, 0.3, 0.35), Transform3D(Basis.IDENTITY, at + Vector3(0, 0.3, 0))))
	await until(func() -> bool: return false, 1.0)
	main.exit_vehicle()
	var low := INF
	var high := -INF
	var curve: Array = []
	var ys: Array = []
	for i in 60:
		await physics_frame
		await process_frame
		ys.append(player.camera.global_position.y)
	var floor_y: float = player.global_position.y
	for y in ys:
		var e: float = y - floor_y
		low = minf(low, e)
		high = maxf(high, e)
		curve.append(snappedf(e, 0.01))
	print("    Stehhöhe %.2f, nach dem Aussteigen zwischen %.2f und %.2f" % [stand, low, high])
	if _arg("kurve") != "":
		print("    ", curve)
	ok(low > stand - 0.04, "die Augen sinken beim Aussteigen nicht ein (%.2f m)" % (stand - low))
	ok(high < stand + 0.12, "und fallen nicht herunter (%.2f m darüber)" % (high - stand))


## Augen über dem Boden, auf dem der Spieler steht (im Fahrzeug: über dem Wagenboden).
func _eye() -> float:
	if ride.vehicle != null:
		var v = ride.vehicle
		return v.to_lane(player.camera.global_position, v.draw).y - float(v.lay["floor"])
	return player.camera.global_position.y - _ground


var _ground := 0.0


## Setzt sich, sitzt kurz, steht auf, wartet. Bewertet die Kurve.
func _cycle(label: String, sit: Callable, up: Callable) -> void:
	var before := _eye()
	var curve: Array[float] = []
	sit.call()
	for i in 150:
		await process_frame
		curve.append(_eye())
	var sat := curve[-1]
	up.call()
	var n0 := curve.size()
	for i in 210:
		await process_frame
		curve.append(_eye())
	var after := curve[-1]
	var step := 0.0
	var jerk := 0.0
	for i in range(1, curve.size()):
		step = maxf(step, absf(curve[i] - curve[i - 1]))
		if i > 1:
			jerk = maxf(jerk, absf(curve[i] - 2.0 * curve[i - 1] + curve[i - 2]))
	var low_up := 9.0
	for i in range(n0, curve.size()):
		low_up = minf(low_up, curve[i])
	var t_up := -1.0
	for i in range(n0, curve.size()):
		if curve[i] > before - 0.03:
			t_up = float(i - n0) / 60.0
			break
	print("  %s: steht %.3f m, sitzt %.3f m, danach %.3f m, tiefster Punkt beim Aufstehen %.3f m, wieder groß nach %.2f s, größte Stufe %.3f m, größter Knick %.4f m" % [label, before, sat, after, low_up, t_up, step, jerk])
	if _arg("kurve") != "":
		var out := ""
		for i in range(0, curve.size(), 6):
			out += "%.2f " % curve[i]
		print("    ", out)
		for i in range(2, curve.size()):
			if absf(curve[i] - 2.0 * curve[i - 1] + curve[i - 2]) > 0.006:
				print("    Knick bei Bild %d (Aufstehen ab %d): %.3f %.3f %.3f" % [i, n0, curve[i - 2], curve[i - 1], curve[i]])
	ok(absf(after - before) < 0.03, "%s: nach dem Aufstehen wieder so groß wie vorher (Abweichung %.3f m)" % [label, after - before])
	ok(t_up >= 0.0 and t_up < 1.3, "%s: in höchstens 1,3 s oben (%.2f s)" % [label, t_up])
	ok(low_up > sat - 0.03, "%s: taucht beim Aufstehen nicht unter die Sitzhöhe (%.3f m gegen %.3f m)" % [label, low_up, sat])
	ok(step < 0.035, "%s: keine Stufe im Bild (größte %.3f m je Bild)" % [label, step])
	ok(jerk < 0.012, "%s: weicher Anfang und weiches Ende (größter Knick %.4f m)" % [label, jerk])


func _tram() -> void:
	print("\nBahn")
	var sys = main.systems["tram"]
	sys.clear_trains()
	var trn = sys.sim.spawn_at_stop(0, 6.0)
	await until(func() -> bool: return trn.node != null, 3.0)
	await _aboard(trn.node.wagons[0] if "wagons" in trn.node else _first_vehicle("tram"))


func _first_vehicle(kind: String) -> Node:
	for v in get_nodes_in_group("transit_vehicles"):
		if v.kind == kind:
			return v
	return null


func _bus() -> void:
	print("\nBus")
	var sys = main.systems["traffic"]
	var v = null
	for i in 4000:
		for b in sys.sim.vehicles:
			if b.kind == "bus" and b.state == "dwell" and b.dwell > 3.0:
				v = b
		if v != null:
			break
		sys.sim.step()
	if v == null:
		ok(false, "ein Bus hält")
		return
	v.dwell = 30.0
	v.dwell_total = 34.0
	player.global_position = Vector3(v.pos.x, 0.3, v.pos.y) + Vector3(-v.dir.y, 0, v.dir.x) * 3.0
	await until(func() -> bool: return v.node != null and _first_vehicle("bus") != null, 4.0)
	var best = null
	for t in get_nodes_in_group("transit_vehicles"):
		if t.vehicle == v:
			best = t
	await _aboard(best)


## Der Spieler steht im Gang des Wagens; dann ein normaler Platz und, wo es sie gibt, ein erhöhter.
func _aboard(v) -> void:
	if v == null:
		ok(false, "Fahrzeug gefunden")
		return
	await until(func() -> bool: return v.door > 0.9, 6.0)
	var d: float = v.lay["doors"][1]
	ride._enter(v, Vector3(0.2, float(v.lay["floor"]), d))
	player.global_position = v.to_world(ride.lp, v.phys)
	ride._set_pos = player.global_position
	for i in 30:
		await physics_frame
	var low := -1
	var high := -1
	for i in v.lay["seats"].size():
		if v.riders != null and v.riders.taken(i):
			continue
		if float(v.lay["seats"][i][3]) < 0.1:
			low = i if low < 0 else low
		else:
			high = i
	for i in [low, high]:
		if i < 0:
			continue
		var s: Array = v.lay["seats"][i]
		ride.lp = Vector3(0.0, float(v.lay["floor"]), ride._bench_front(float(s[1])))
		await physics_frame
		await physics_frame
		await _cycle("%s, Platz %d%s" % [v.kind, i, " (erhöht %.2f m)" % float(s[3]) if float(s[3]) > 0.1 else ""], func() -> void: ride.sit_down(i), func() -> void: ride.stand_up())
	ride.leave(false)
	player.global_position = main.spawn_point


func _bench() -> void:
	print("\nBank")
	var touch = main.systems["feel"].parts["touch"]
	var seats: Script = load("res://scripts/seats.gd")
	var seat: Dictionary = seats.list[0]
	var front: Vector3 = seat["front"]
	player.global_position = Vector3((seat["pos"] as Vector3).x, 0.3, (seat["pos"] as Vector3).z) + front * 0.9
	for i in 60:
		await physics_frame
	_ground = player.global_position.y
	await _cycle("Bank", func() -> void: touch.sit(seat), func() -> void: touch.stand_up())
