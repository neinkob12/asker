extends SceneTree
## Prüft, dass ein umgefahrenes Zweirad nicht immer gleich aussieht (Auftrag 66, docs/kontakt.md). Ohne Stadt, rund eine Minute.
## Gemessen wird am fertigen Bild (Netze, gelöste Teile), nicht am Namen des Schadens.
##   godot --headless --path godot --fixed-fps 60 --script tools/check_bike_wrecks.gd -- [--was=bike,scooter,moped,motorbike]

var opts := {}
var game: Node3D
var sys: Node
var fails := 0
var slow_ms := 0.0


class FakeGame extends Node3D:
	var world: Node3D
	var riding: Node = null
	var systems := {}
	func player_pos() -> Vector3:
		return Vector3.ZERO


class FakeSystem extends Node3D:
	var fx: Node3D
	var masts: Node3D
	var run_over: Node3D
	var loose: Array = []
	func _loosen_own(_w: Node) -> void:
		pass


func _ok(good: bool, text: String) -> void:
	print("  %s  %s" % ["OK  " if good else "FEHL", text])
	if not good:
		fails += 1


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://check_bike_wrecks.json"
	gs.autosave_enabled = false
	await process_frame
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 2, 400)
	cs.shape = box
	cs.position.y = -1.0
	ground.add_child(cs)
	root.add_child(ground)
	load("res://scripts/finds/finds_models.gd").load_all()
	game = FakeGame.new()
	game.world = Node3D.new()
	var props := Node3D.new()
	props.name = "Props"
	game.world.add_child(props)
	game.add_child(game.world)
	root.add_child(game)
	sys = FakeSystem.new()
	game.add_child(sys)
	for e: Array in [["fx", "wreck_fx"], ["masts", "poles"], ["run_over", "run_over"]]:
		var n: Node = load("res://scripts/obstacles/%s.gd" % e[1]).new()
		sys.set(e[0], n)
		sys.add_child(n)
	sys.masts.setup(game, sys.fx)
	sys.run_over.setup(game, sys)
	load("res://scripts/contact/bike_damage.gd").settle(true)       # im Spiel ist die Vorarbeit beim ersten Aufprall längst fertig
	for what: String in String(opts.get("was", "bike,scooter,moped,motorbike")).split(","):
		await _kind(what)
	print("\nlängster Aufprall im Hauptfaden: %.1f ms" % slow_ms)
	print("%s: %d Fehler" % ["check_bike_wrecks", fails])
	quit(1 if fails > 0 else 0)


func _kind(what: String) -> void:
	print("\n", what)
	var prints: Array = []
	var names := {}
	var rolled := 0.0
	var flat := 0
	var total := 0
	var bad_mesh := 0
	var deep := 0.0
	for z: float in [-0.6, 0.0, 0.6]:
		for along: bool in [false, true]:
			for kmh: float in [5.0, 9.0, 18.0, 32.0, 55.0, 90.0]:
				if along and z == 0.0:
					continue
				var r: Dictionary = await _hit(what, z, along, kmh)
				total += 1
				names[r["name"]] = int(names.get(r["name"], 0)) + 1
				rolled = maxf(rolled, r["rolled"])
				flat += int(r["flat"])
				bad_mesh += int(r["bad"])
				deep = minf(deep, r["low"])
				if kmh == 5.0 and (r["wrecked"] or int(r["parts"]) > 0):
					_ok(false, "Schritttempo: Es fällt nur um (%s)" % r["name"])
				if kmh >= 18.0 and what == "bike" and not r["wrecked"]:
					_ok(false, "%d km/h: Das Rad ist kaputt" % kmh)
				var is_new := true
				for p: Array in prints:
					if _same(p, r["print"]):
						is_new = false
				if is_new:
					prints.append(r["print"])
				if opts.has("liste"):
					print("    %-6s %-6s %3d km/h  %-34s %s  %.2f" % [["vorn", "mitte", "hinten"][roundi(z / 0.6) + 1], "längs" if along else "quer", kmh, r["name"], r["print"], r["low"]] + ("" if r["flat"] else "  STEHT %.2f" % r["up"]))
	var need := 8 if what in ["bike", "scooter"] else 6
	_ok(prints.size() >= need, "%d deutlich verschiedene Ergebnisse aus %d Treffern (mindestens %d)" % [prints.size(), total, need])
	_ok(names.size() >= need, "%d verschiedene Schadensarten" % names.size())
	_ok(flat == total, "%d von %d liegen am Ende" % [flat, total])
	_ok(deep > -0.14, "nichts versinkt im Boden (tiefste Stelle %.0f cm)" % (deep * 100.0))
	_ok(bad_mesh == 0, "kein Netz ist zerrissen oder riesig (%d)" % bad_mesh)
	if what != "motorbike" and what != "moped":
		_ok(rolled > 4.0, "ein gelöstes Laufrad rollt davon (bis %.1f m vom Rad)" % rolled)
	# derselbe Treffer zweimal: gleiche Art, aber nicht dieselbe Beule
	var a: Dictionary = await _hit(what, -0.6, false, 30.0)
	var b: Dictionary = await _hit(what, -0.6, false, 30.0)
	_ok(a["name"] == b["name"] and a["shape"] != b["shape"], "zweimal derselbe Treffer: gleiche Folge, andere Beulen")


## Unterschied im Bild: ein Teil fehlt oder ist ab, oder eine Verformung liegt um eine Stufe auseinander.
static func _same(a: Array, b: Array) -> bool:
	for i in a.size():
		if absi(int(a[i]) - int(b[i])) >= (1 if i < 5 else 2):
			return false
	return true


func _hit(what: String, z: float, along: bool, kmh: float) -> Dictionary:
	var w = load("res://scripts/two_wheeler.gd").new()
	w.setup(what)
	w.set_physics_process(false)
	w.collision_layer = 0
	w.collision_mask = 0
	var thing: Node3D = load("res://scripts/riders/fallen_bike.gd").new()
	game.world.add_child(thing)
	thing.stand(w, what, Transform3D(Basis.IDENTITY, Vector3(0, 0, 12)))
	await physics_frame
	var before := _measure(w)
	var speed := kmh / 3.6
	var dir := Vector3(0, 0, signf(z) * -1.0) if along else Vector3.LEFT
	var got := {}
	var events: Node = root.get_node("Events")
	var token := events.get_instance_id()
	var note := func(p: Dictionary) -> void: got.merge(p)
	events.on("bike_damaged", note)
	var us := Time.get_ticks_usec()
	sys.run_over._strike(thing, dir * speed, speed, {"point": thing.global_position + Vector3(0, 0.5, z), "normal": dir}, null)
	slow_ms = maxf(slow_ms, (Time.get_ticks_usec() - us) / 1000.0)
	events.off("bike_damaged", note)
	assert(token != 0)
	var parts: int = sys.run_over.wrecks.size() - int(thing.wrecked)
	var wheel: Node3D = null
	for e: Dictionary in sys.run_over.wrecks:
		if String(e["body"].name).begins_with("LosesRad"):
			wheel = e["body"]
	for i in 260:
		sys.run_over.tick(null, 1.0 / 60.0)
		if sys.run_over.wrecker.busy():
			OS.delay_msec(16)                 # die Helfer verbiegen in echter Zeit, ohne Bild liefen die Schritte ihnen davon
		await physics_frame
	var after := _measure(w)
	var rolled := wheel.global_position.distance_to(thing.global_position) if wheel != null else 0.0
	# Fingerabdruck: was fehlt (0/1), dann Verformungen in Stufen
	var fp: Array = []
	for k: String in ["WheelF", "WheelR", "Fork"]:
		fp.append(int(after.has(k)))
	fp.append(int(thing.has_meta("ohne_sattel")))
	fp.append(int(w.model.find_child("LoseKette*", true, false) != null or w.model.get_children().any(func(n: Node) -> bool: return String(n.name).begins_with("LoseKette"))))
	for k: String in ["WheelF", "WheelR", "Fork", "Frame"]:
		var d := 0.0
		if after.has(k) and before.has(k):
			d = ((after[k]["box"] as AABB).size - (before[k]["box"] as AABB).size).abs().length() + (after[k]["mid"] as Vector3).distance_to(before[k]["mid"])
		fp.append(roundi(d / 0.05))
	var top := 0.0
	var low := 0.0                                                # so tief steckt etwas Gezeichnetes im Boden
	for mi: MeshInstance3D in thing.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
					var h: float = (mi.global_transform * v).y
					low = minf(low, h)
					top = maxf(top, h)
	var bad := false
	var shape := ""
	for k: String in after:
		var box: AABB = after[k]["box"]
		shape += "%.3v" % box.size
		if not box.size.is_finite() or box.size.length() > 2.6:
			bad = true
	var up := absf(thing.global_transform.basis.y.y)
	var out := {"name": got.get("damage", "nichts"), "wrecked": thing.wrecked, "parts": parts, "print": fp, "rolled": rolled, "flat": up < 0.75 or top < 0.45, "low": low, "up": up, "bad": bad, "shape": shape}
	sys.run_over.clear()
	if is_instance_valid(thing):
		thing.queue_free()
	await physics_frame
	return out


## Kasten und Schwerpunkt jedes Teils, wie es gerade gezeichnet wird (im Raum des Rads).
func _measure(w: Node3D) -> Dictionary:
	var out := {}
	var inv: Transform3D = w.model.global_transform.affine_inverse()
	for mi: MeshInstance3D in w.model.find_children("*", "MeshInstance3D", true, false):
		var key := ""
		for k: String in ["WheelF", "WheelR", "Fork", "Frame"]:
			if String(mi.name).begins_with(k):
				key = k
		if key == "" or mi.mesh == null:
			continue
		var t := inv * mi.global_transform
		var box := AABB()
		var mid := Vector3.ZERO
		var n := 0
		for s in mi.mesh.get_surface_count():
			for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var p := t * v
				box = AABB(p, Vector3.ZERO) if n == 0 else box.expand(p)
				mid += p
				n += 1
		out[key] = {"box": box, "mid": mid / maxf(n, 1.0)}
	return out
