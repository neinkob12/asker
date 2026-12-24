extends Node
## Bäume (docs/anprall.md): Ein Stoß lässt die Krone schwanken, Laub regnet, Äste brechen, die Rinde ist ab. Dünne Stämme (unter `TREE_THIN` m Höhe) knicken
## bei Tempo um und liegen quer; am nächsten Morgen steht dort ein junger Baum mit Pfählen.

const B := preload("res://scripts/anprall/anprall_balance.gd")
const CELL := 16.0
const LEAF := Color(1, 1, 1)

var stats := {"shaken": 0, "felled": 0, "branches": 0, "replanted": 0}
var fallen: Array = []                   # {tree, node, body, stump, a, w, end, axis, undo}
var _sys: AnprallSystem
var _cells := {}
var _shakes: Array = []                  # {tree, parts, axis, amp, t}
var _state := {}
var _young := {}                         # Nummer → Node3D (Pfähle)
var _rng := RandomNumberGenerator.new()


func setup(sys: AnprallSystem) -> void:
	_sys = sys
	_rng.seed = 690
	_twig(0)
	var world: WorldBuilder = sys.game.world
	var i := 0
	for t: Dictionary in world.placement["trees"]:
		var pos := WorldBuilder.at(t["x"], t["y"], WorldBuilder.CURB)
		var k := Vector2i(floori(pos.x / CELL), floori(pos.z / CELL))
		if not _cells.has(k):
			_cells[k] = []
		(_cells[k] as Array).append({"i": i, "pos": pos, "h": float(t["height"]), "v": int(t["variant"]), "down": false, "rest": 0.0})
		i += 1


func around(p: Vector3, reach: float) -> Array:
	var out: Array = []
	var a := Vector2i(floori((p.x - reach) / CELL), floori((p.z - reach) / CELL))
	var b := Vector2i(floori((p.x + reach) / CELL), floori((p.z + reach) / CELL))
	for x in range(a.x, b.x + 1):
		for z in range(a.y, b.y + 1):
			for t: Dictionary in _cells.get(Vector2i(x, z), []):
				if not t["down"] and Vector2(t["pos"].x - p.x, t["pos"].z - p.z).length() < reach:
					out.append(t)
	return out


static func thin(t: Dictionary) -> bool:
	return float(t["h"]) < B.TREE_THIN


func step(delta: float, cars: Array) -> void:
	var now := {}
	for car: Vehicle in cars:
		var id := car.get_instance_id()
		var vel := car.linear_velocity
		var before: Vector3 = _state.get(id, vel)
		now[id] = vel
		var flat := Vector3(vel.x, 0, vel.z)
		var fast := maxf(flat.length(), Vector2(before.x, before.z).length())
		if fast < B.TREE_SHAKE:
			continue
		for t: Dictionary in around(car.global_position, car.size.z * 0.5 + 1.6 + fast * delta * 2.0):
			var gap := _gap(car, t["pos"], flat * delta * 2.0)
			if thin(t) and flat.length() >= B.TREE_BREAK and gap < 0.42 and flat.dot(t["pos"] - car.global_position) > 0.0:
				fell(t, flat, car)
			elif gap < 0.5 and Time.get_ticks_msec() > int(t["rest"]):
				var lost := (before - vel).length()                # erst wenn der Stamm das Auto wirklich gebremst hat
				if lost > B.TREE_SHAKE:
					t["rest"] = Time.get_ticks_msec() + 700
					shake(t, Vector3(before.x, 0, before.z), lost)
	_state = now
	for f: Dictionary in fallen:
		_tip(f, delta)


## Abstand des Fußes vom Kasten des Autos, das noch `way` weiterfährt
static func _gap(car: Vehicle, foot: Vector3, way: Vector3) -> float:
	var best := INF
	for k in [0.0, 1.0]:
		var p: Vector3 = car.global_transform.affine_inverse() * (foot - way * k)
		best = minf(best, Vector2(maxf(absf(p.x) - car.size.x * 0.5, 0.0), maxf(absf(p.z) - car.size.z * 0.5, 0.0)).length())
	return best


func _parts(t: Dictionary) -> Array:
	return AnprallSystem.instances(_sys.game.world.get_node_or_null("Trees"), "Baum%d_" % t["v"], t["pos"])


func _crown(t: Dictionary) -> Vector3:
	return (t["pos"] as Vector3) + Vector3(0, float(t["h"]) * 0.62, 0)


func shake(t: Dictionary, vel: Vector3, speed: float) -> void:
	stats["shaken"] += 1
	var dir := vel.normalized() if vel.length() > 0.1 else Vector3.RIGHT
	var foot: Vector3 = t["pos"]
	var amp := clampf(speed * 0.007 * (9.0 / float(t["h"])), 0.012, 0.12)
	if _shakes.size() < B.SHAKES_MAX and not _shakes.any(func(s: Dictionary) -> bool: return s["tree"] == t):
		_shakes.append({"tree": t, "parts": _parts(t), "axis": Vector3.UP.cross(dir).normalized(), "amp": amp, "t": 0.0})
	_sys.fx.leaves(_crown(t), float(t["h"]) * 0.24, int(8 + speed * 4.0), foot.y, LEAF)
	_sys.fx.play("laub", _crown(t), clampf(-12.0 + speed, -10.0, 2.0), 7.0)
	if speed >= B.TREE_BARK:
		_sys.fx.play("holz", foot + Vector3(0, 0.6, 0), clampf(-14.0 + speed, -12.0, 0.0))
		_sys.fx.mark("rinde", foot + Vector3(0, 0.62, 0) - dir * 0.24, -dir, Vector3.UP.cross(dir), Vector2(0.42, 0.62))
	if speed >= B.TREE_BRANCH:
		_branches(t, clampi(int(speed / 4.0), 1, 4))
	_birds(foot)
	_sys.tell("tree", foot, dir, speed, "car")


## Äste fallen: kleine lose Zweige mit Laub, liegen bis zum Aufräumen
func _branches(t: Dictionary, n: int) -> void:
	var w := _sys.wreck_fx()
	if w == null:
		return
	stats["branches"] += n
	for i in n:
		var at := _crown(t) + Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.6, 0.4), _rng.randf_range(-1, 1))
		w.scatter([[_twig(i), 1]], at, Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)))


static var _twigs: Array = []

static func _twig(i: int) -> Mesh:
	if _twigs.is_empty():
		for k in 3:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var c := CylinderMesh.new()
			c.top_radius = 0.008
			c.bottom_radius = 0.022
			c.height = 0.7 + k * 0.25
			c.radial_segments = 5
			c.rings = 1
			st.append_from(c, 0, Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3.ZERO))
			for j in 4:
				var side := CylinderMesh.new()
				side.top_radius = 0.003
				side.bottom_radius = 0.01
				side.height = 0.3
				side.radial_segments = 4
				side.rings = 1
				var x := -0.2 + j * 0.14
				st.append_from(side, 0, Transform3D(Basis(Vector3(1, 0, 0), 1.1 if j % 2 == 0 else -1.1), Vector3(-x, 0, 0.12 if j % 2 == 0 else -0.12)))
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.23, 0.18, 0.13)
			m.roughness = 0.95
			var mesh := st.commit()
			mesh.surface_set_material(0, m)
			_twigs.append(mesh)
	return _twigs[i % _twigs.size()]


func _birds(at: Vector3) -> void:
	var life := _sys.other("life")
	if life != null:
		for n in life.find_children("*", "", true, false):
			if n.has_method("scatter_all"):
				n.call("scatter_all", at, 22.0)
				return


## Der Stamm bricht und kippt in Fahrtrichtung.
func fell(t: Dictionary, vel: Vector3, car: Vehicle = null) -> void:
	if t["down"]:
		return
	var dir := Vector3(vel.x, 0, vel.z).normalized()
	var foot: Vector3 = t["pos"]
	var undo: Array = []
	var node := Node3D.new()
	add_child(node)
	node.global_position = foot + Vector3(0, 0.22, 0)
	for p: Array in _parts(t):
		var mm: MultiMesh = p[0]
		var i: int = p[1]
		var xf: Transform3D = p[2]
		var mi := MeshInstance3D.new()
		mi.mesh = mm.mesh
		mi.material_override = p[3]
		node.add_child(mi)
		mi.transform = Transform3D(xf.basis, Vector3(0, -0.22, 0))
		if String((p[4] as Node).name).contains("Tufts"):
			mi.visibility_range_end = StreamBalance.TUFTS_RANGE
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), xf.origin))
		undo.append(func() -> void: mm.set_instance_transform(i, xf))
	ObstaclePoles._sink_collider(_sys.game.world.get_node_or_null("Trees/Staemme"), [foot], undo)
	var stump := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.085
	c.bottom_radius = 0.12
	c.height = 0.26
	c.radial_segments = 9
	c.material = (_twig(0) as ArrayMesh).surface_get_material(0)
	stump.mesh = c
	add_child(stump)
	stump.global_position = foot + Vector3(0, 0.12, 0)
	_sys.fx.mark("rinde", foot + Vector3(0, 0.25, 0), Vector3.UP, dir, Vector2(0.3, 0.3))
	t["down"] = true
	stats["felled"] += 1
	fallen.append({"tree": t, "node": node, "stump": stump, "body": null, "a": 0.0, "w": clampf(vel.length() * 0.07, 0.7, 1.7), "end": deg_to_rad(80.0), "axis": Vector3.UP.cross(dir).normalized(), "dir": dir, "undo": undo, "done": false})
	_sys.fx.play("holz", foot + Vector3(0, 0.5, 0), 4.0, 12.0)
	_sys.fx.leaves(_crown(t), float(t["h"]) * 0.28, 46, foot.y, LEAF)
	_birds(foot)
	if car != null:
		car.linear_velocity = Vector3(car.linear_velocity.x * B.TREE_KEEP, car.linear_velocity.y, car.linear_velocity.z * B.TREE_KEEP)
		var masts := _sys.masts()
		if masts != null:
			masts._dent_car.call_deferred(car.get_instance_id(), vel.length() * 0.55, foot + Vector3(0, 0.5, 0))
	_sys.tell("tree_thin", foot, dir, vel.length(), "car")
	_sys.report("tree", foot, func() -> void: _replant(t))
	while fallen.size() > B.FALLEN_MAX:
		var old: Dictionary = fallen[0]
		_remove(old)


func _tip(f: Dictionary, delta: float) -> void:
	if f["done"]:
		return
	f["w"] = float(f["w"]) + (0.25 + sin(float(f["a"])) * 2.6) * delta
	f["a"] = minf(float(f["a"]) + float(f["w"]) * delta, float(f["end"]))
	(f["node"] as Node3D).basis = Basis(f["axis"], float(f["a"]))
	if float(f["a"]) >= float(f["end"]):
		f["done"] = true
		_landed(f)


## Er liegt: Staub, Laub, wer darunter steht, geht zu Boden; Fußgänger gehen außen herum, Autos rollen darüber.
func _landed(f: Dictionary) -> void:
	var t: Dictionary = f["tree"]
	var foot: Vector3 = t["pos"]
	var dir: Vector3 = f["dir"]
	var long := float(t["h"]) * 0.85
	_sys.fx.play("laub", foot + dir * long * 0.7, 3.0, 10.0)
	_sys.fx.leaves(foot + dir * long * 0.7 + Vector3(0, 0.8, 0), long * 0.28, 40, foot.y, LEAF)
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if ped == null or ped.dead or ped.is_protected():
			continue
		var to := ped.global_position - foot
		var l := to.dot(dir)
		if l > 0.6 and l < long and absf(to.dot(f["axis"])) < 0.9 and absf(to.y) < 1.5:
			ped.start_ragdoll(dir * 1.2 + Vector3(0, -0.5, 0))
	var body := StaticBody3D.new()
	body.name = "LiegenderStamm"
	body.collision_layer = 32
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.16
	cap.height = long * 0.6
	cs.shape = cap
	body.add_child(cs)
	add_child(body)
	body.global_transform = Transform3D(Basis(f["axis"], PI * 0.5), foot + dir * long * 0.35 + Vector3(0, 0.3, 0))
	f["body"] = body
	var a := foot + dir * 0.2
	var b := foot + dir * long
	WalkBlocks.put("anprall_baum_%d" % t["i"], [PackedFloat32Array([a.x, a.z, b.x, b.z, 0.7])])


func _remove(f: Dictionary) -> void:
	for u: Callable in f["undo"]:
		u.call()
	for k in ["node", "stump", "body"]:
		if f[k] != null and is_instance_valid(f[k]):
			(f[k] as Node).queue_free()
	WalkBlocks.drop("anprall_baum_%d" % f["tree"]["i"])
	f["tree"]["down"] = false
	fallen.erase(f)


## Am nächsten Morgen: ein junger Baum an drei Pfählen
func _replant(t: Dictionary) -> void:
	for f: Dictionary in fallen.duplicate():
		if f["tree"] == t:
			_remove(f)
	stats["replanted"] += 1
	var full := _parts(t)
	for p: Array in full:
		(p[0] as MultiMesh).set_instance_transform(p[1], Transform3D((p[2] as Transform3D).basis * Basis.from_scale(Vector3.ONE * 0.62), (p[2] as Transform3D).origin))
	var root := Node3D.new()
	add_child(root)
	root.global_position = t["pos"]
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.58, 0.44, 0.28)
	wood.roughness = 0.9
	for i in 3:
		var a := TAU * i / 3.0
		var post := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.035
		c.bottom_radius = 0.035
		c.height = 1.7
		c.radial_segments = 7
		c.material = wood
		post.mesh = c
		root.add_child(post)
		post.position = Vector3(cos(a) * 0.36, 0.85, sin(a) * 0.36)
		var bar := MeshInstance3D.new()
		var q := BoxMesh.new()
		q.size = Vector3(0.62, 0.05, 0.03)
		q.material = wood
		bar.mesh = q
		root.add_child(bar)
		var b := a + TAU / 6.0
		bar.position = Vector3(cos(b) * 0.18, 1.5, sin(b) * 0.18)
		bar.rotation.y = -b + PI * 0.5
	_young[int(t["i"])] = {"node": root, "full": full}


func tick(delta: float) -> void:
	for k in range(_shakes.size() - 1, -1, -1):
		var s: Dictionary = _shakes[k]
		s["t"] = float(s["t"]) + delta
		var u: float = s["t"]
		var a := float(s["amp"]) * exp(-u * 2.1) * sin(u * 11.0)
		var over: bool = u > 2.0 or s["tree"]["down"]
		if over:
			_shakes.remove_at(k)
			if s["tree"]["down"]:
				continue
			a = 0.0
		for p: Array in s["parts"]:
			var xf: Transform3D = p[2]
			(p[0] as MultiMesh).set_instance_transform(p[1], Transform3D(Basis(s["axis"], a) * xf.basis, xf.origin))


func clear() -> void:
	for s: Dictionary in _shakes:
		for p: Array in s["parts"]:
			(p[0] as MultiMesh).set_instance_transform(p[1], p[2])
	_shakes.clear()
	for f: Dictionary in fallen.duplicate():
		_remove(f)
	for i: int in _young:
		(_young[i]["node"] as Node).queue_free()
		for p: Array in _young[i]["full"]:
			(p[0] as MultiMesh).set_instance_transform(p[1], p[2])
	_young.clear()
	_state.clear()


func cheats(add: Callable, _place: Callable) -> void:
	add.call("Gegenfahren", "Nächsten dünnen Baum fällen", func() -> String:
		var list := around(_sys.eye(), 80.0).filter(thin)
		if list.is_empty():
			return "Kein dünner Baum in der Nähe"
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["pos"].distance_to(_sys.eye()) < b["pos"].distance_to(_sys.eye()))
		fell(list[0], (list[0]["pos"] - _sys.eye()).normalized() * 10.0)
		return "Baum fällt, %d m entfernt" % int(list[0]["pos"].distance_to(_sys.eye())))
