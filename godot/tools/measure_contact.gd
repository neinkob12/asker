extends SceneTree
## Misst, wer beim Vorbeifahren umfällt (Auftrag 66, docs/kontakt.md): Ein Auto fährt mit gemessener Luft an einem abgestellten Zweirad vorbei.
## Die Luft ist der Abstand zwischen gezeichnetem Blech und gezeichnetem Rad, in Höhenstreifen von 5 cm, ohne Spiegel. Ohne Stadt.
##   godot --headless --path godot --fixed-fps 60 --script tools/measure_contact.gd -- [--wagen=klein,van] [--was=bike,scooter] [--kmh=10,30,60,100] [--luft=-10,5,10,20,40]
##        [--lage=laengs,quer,liegt] [--streng=1]
## `--streng=1`: Ausgang 1, wenn jemand ohne Berührung fällt oder trotz Berührung stehen bleibt.

const STEP := 0.05
var opts := {}
var game: Node3D
var sys: Node
var bad := {"zu_frueh": 0, "nicht": 0}
var cases := 0


class FakeGame extends Node3D:
	var world: Node3D
	var riding: Node = null
	var systems := {}
	var eye := Vector3.ZERO
	func player_pos() -> Vector3:
		return eye


class FakeSystem extends Node3D:
	var fx: Node3D
	var masts: Node3D
	var run_over: Node3D
	var loose: Array = []
	func _loosen_own(_w: Node) -> void:
		pass


func _list(key: String, default: String) -> Array:
	return Array(String(opts.get(key, default)).split(","))


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://measure_contact.json"
	gs.autosave_enabled = false
	await process_frame
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 2, 9000)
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
	var i := 0
	for what: String in _list("was", "bike,scooter"):
		for lage: String in _list("lage", "laengs,quer"):
			for car: String in _list("wagen", "klein,limousine,van,minivan,firetruck"):
				for kmh: String in _list("kmh", "10,30,60,100"):
					var row := "%-9s %-6s %-9s %4s km/h " % [what, lage, car, kmh]
					for luft: String in _list("luft", "-10,-3,5,10,20,40"):
						row += " | %4s cm: %s" % [luft, await _case(what, lage, car, float(kmh), float(luft) * 0.01, 4000.0 - 8.0 * (i % 990))]
						i += 1
					print(row)
	print("\n%d Fälle, ohne Berührung umgefallen: %d, trotz Berührung stehen geblieben: %d" % [cases, bad["zu_frueh"], bad["nicht"]])
	quit(1 if opts.has("streng") and bad["zu_frueh"] + bad["nicht"] > 0 else 0)


## Dreiecke aller Netze unter `n`, im Raum von `to`.
static func _tris(n: Node3D, to: Transform3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var CO = load("res://scripts/contact/car_outline.gd")
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		if mi.is_visible_in_tree() and mi.mesh != null:
			out.append_array(to * mi.global_transform * CO.triangles(mi.mesh))
	return out


static func _bands(t: PackedVector3Array) -> Array:
	var cuts := PackedFloat32Array()
	for i in 70:
		cuts.append(i * STEP)
	return load("res://scripts/contact/shape_bands.gd").of_triangles(t, cuts)


func _case(what: String, lage: String, model: String, kmh: float, luft: float, z: float) -> String:
	cases += 1
	var SB = load("res://scripts/contact/shape_bands.gd")
	var at := Vector3(0, 0, z)
	var w = load("res://scripts/two_wheeler.gd").new()
	w.setup(what)
	w.set_physics_process(false)
	w.collision_layer = 0
	w.collision_mask = 0
	var thing: Node3D = load("res://scripts/riders/fallen_bike.gd").new()
	game.world.add_child(thing)
	var basis := Basis(Vector3.UP, PI * 0.5 if lage == "quer" else 0.12)
	if lage == "liegt":
		basis = Basis(Vector3.UP, 0.9) * Basis(Vector3.BACK, 1.35)
	thing.stand(w, what, Transform3D(basis, at + Vector3(0, 0.1 if lage == "liegt" else 0.0, 0)))
	await physics_frame
	var bike := _bands(_tris(thing, Transform3D(Basis.IDENTITY, -at)))
	var car_bands := _bands(load("res://scripts/contact/car_outline.gd").without_mirrors(load("res://scripts/contact/car_outline.gd").mesh_of(model)))
	# seitlicher Versatz des Wagens, bei dem genau `luft` bleibt: der Wagen fährt links am Rad vorbei
	var need := -INF
	for a: Dictionary in car_bands:
		for b: Dictionary in bike:
			if absf(a["y0"] - b["y0"]) < 0.001:
				var right := -INF
				var left := INF
				for p: Vector2 in a["hull"]:
					right = maxf(right, p.x)
				for p: Vector2 in b["hull"]:
					left = minf(left, p.x)
				need = maxf(need, right - left)
	var speed := kmh / 3.6
	game.eye = at
	var v = load("res://scripts/vehicle.gd").new()
	v.setup(model, Color(0.14, 0.26, 0.42))
	root.add_child(v)
	var from: Vector3 = at + Vector3(-need - luft, 0, v.size.z * 0.5 + 1.5 + speed * 0.1)
	v.place(Transform3D(Basis.IDENTITY, from), Vector3(0, 0, -speed))
	v.set_driver(true)
	var high: float = v.global_position.y
	var home := thing.global_transform
	var out := ""
	var least := INF
	var alone := false
	var hits: int = sys.run_over.stats["hits"]
	while v.global_position.z > z - v.size.z * 0.5 - 1.6:
		v.linear_velocity = Vector3(0, 0, -speed)
		v.angular_velocity = Vector3.ZERO
		v.global_position = Vector3(from.x, high, v.global_position.z)        # auf der Schiene: Wer die Lage setzt, nimmt den Federn die Kraft
		sys.run_over.tick(v, 1.0 / 60.0)
		await physics_frame
		if not is_instance_valid(thing):
			out = "weg"
			break
		if opts.has("spur"):
			print(Engine.get_physics_frames(), " Rad ", thing.global_position - home.origin, " neigt ", snappedf(thing.global_transform.basis.y.dot(home.basis.y), 0.0001), " schläft ", thing.sleeping, " steht ", thing.parked, " Treffer ", sys.run_over.stats["hits"])
		if thing.wrecked or (not thing.parked and (sys.run_over.stats["hits"] > hits or thing.global_transform.basis.y.dot(home.basis.y) < 0.95)):
			alone = sys.run_over.stats["hits"] == hits
			# Abstand am Anfang dieses Schritts und an seinem Ende: Der kleinere zählt
			for back: float in [0.0, 0.5, 1.0]:
				var off := Vector2(v.global_position.x, v.global_position.z - z + speed / 60.0 * back)
				for a: Dictionary in car_bands:
					for b: Dictionary in bike:
						if absf(a["y0"] - b["y0"]) < 0.001:
							least = minf(least, SB.distance(Transform2D(0.0, off) * a["hull"], b["hull"]))
			out = "%s bei %3d cm" % ["von selbst" if alone else "getroffen ", roundi(least * 100.0)]
			break
	if luft > 0.0 and out != "":
		bad["zu_frueh"] += 1
	if luft < 0.0 and out == "":
		bad["nicht"] += 1
	if is_instance_valid(thing):
		thing.queue_free()
	sys.run_over.clear()
	sys.run_over._scan = 0.0
	v.queue_free()
	await physics_frame
	return out if out != "" else "steht               "
