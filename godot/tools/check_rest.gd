extends SceneTree
## Ruhetest der Dinge (Fehlerrunde): godot --headless --path godot --script tools/check_rest.gd
## Für jeden Stadtteil-Ausschnitt wird der Spieler an eine Stelle gesetzt, die Körper in der Nähe werden aktiv,
## dann läuft die Physik 10 Sekunden. Geprüft wird: Kein Ding bewegt sich mehr als 5 cm, keines dreht sich mehr als 5 Grad,
## keines liegt beim Start in einer festen Kollision, nichts Festes (Laterne, Müllsäule) ist ein Körper.
## Ein Fehler druckt Art, Ort und Wert; am Ende steht die Zahl der Fehler (Ausgang 1 bei Fehlern).

const MAX_MOVE := 0.05
const MAX_TURN_DEG := 5.0
const SETTLE_SEC := 1.0
const TEST_SEC := 10.0
const CELL := 70.0

var failures := 0
var checks := 0


func _initialize() -> void:
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://check_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "none", "nocustomers": "1", "nopatrol": "1"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 600:
		await physics_frame
		n += 1
	var pp = main.physprops
	# Passanten und Kunden stoßen Dinge an (gewollt): für den Ruhetest sind sie weg
	main.customers.set_physics_process(false)
	main.customers.set_process(false)
	for kunde in main.customers.find_children("Kunde*", "CharacterBody3D", true, false):
		kunde.queue_free()
	main.peds.set_physics_process(false)
	main.peds.set_process(false)
	for ped in main.peds.peds:
		ped.queue_free()
	# Mittelpunkte der Zellen, in denen es Dinge gibt
	var cells := {}
	for e in pp.entries:
		var o: Vector3 = (e["xf"] as Transform3D).origin
		cells[Vector2i(floori(o.x / CELL), floori(o.z / CELL))] = Vector3((floori(o.x / CELL) + 0.5) * CELL, 0.0, (floori(o.z / CELL) + 0.5) * CELL)
	print("Dinge: ", pp.entries.size(), " in ", cells.size(), " Zellen")
	var seen := {}
	for key in cells:
		var c: Vector3 = cells[key]
		main.player.global_position = c + Vector3(0, 0.5, 0)
		main.player.velocity = Vector3.ZERO
		for i in int(SETTLE_SEC * 60.0):
			await physics_frame
		var start := {}
		for e in pp.entries:
			var body = e["body"]
			if body == null or seen.has(body.get_instance_id()):
				continue
			seen[body.get_instance_id()] = true
			start[body] = body.global_transform
			checks += 1
			var hits: String = _static_hits(pp, e["kind"], body.global_transform)
			if hits != "":
				_fail("%s steckt beim Start in fester Kollision (%s) bei (%.1f, %.1f), Höhe %.2f" % [e["kind"], hits, body.global_position.x, body.global_position.z, body.global_position.y])
		for i in int(TEST_SEC * 60.0):
			await physics_frame
		for body in start:
			if not is_instance_valid(body):
				continue
			var t0: Transform3D = start[body]
			var t1: Transform3D = body.global_transform
			var move := t0.origin.distance_to(t1.origin)
			var turn := rad_to_deg((t0.basis.inverse() * t1.basis).get_rotation_quaternion().get_angle())
			checks += 1
			if move > MAX_MOVE or turn > MAX_TURN_DEG:
				_fail("%s bewegt sich in %.0f s um %.2f m und dreht %.1f Grad bei (%.1f, %.1f), Höhe %.2f -> %.2f" % [_kind_of(pp, body), TEST_SEC, move, turn, t0.origin.x, t0.origin.z, t0.origin.y, t1.origin.y])
	for e in pp.entries:
		checks += 1
		if String(e["kind"]).begins_with("litter") or e["kind"] == "lantern":
			_fail("%s ist ein Körper, soll aber fest stehen" % e["kind"])
	gs.delete_save()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


## Wie PhysProps._is_free, aber nur gegen die feste Welt (Ebene 1), nicht gegen andere Dinge oder sich selbst.
func _static_hits(pp, kind: String, xf: Transform3D) -> String:
	var info: Dictionary = pp._shape_info(kind)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = info["shape"]
	# 3 cm angehoben: ein Ding, das auf dem Boden liegt, berührt ihn immer; gesucht wird, was in Wänden oder Kästen steckt
	q.transform = Transform3D(Basis.IDENTITY, Vector3(0, 0.03, 0)) * xf * Transform3D(Basis.IDENTITY, info["center"])
	q.collision_mask = 1
	q.margin = 0.0
	var names: Array = []
	for h in pp.get_world_3d().direct_space_state.intersect_shape(q, 4):
		var c: Node = h["collider"]
		names.append("%s/%s" % [c.get_parent().name if c.get_parent() else "", c.name])
	return ", ".join(names)


func _kind_of(pp, body) -> String:
	for e in pp.entries:
		if e["body"] == body:
			return e["kind"]
	return "?"


func _fail(what: String) -> void:
	failures += 1
	print("  FEHLER ", what)
