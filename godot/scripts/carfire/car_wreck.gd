class_name CarWreck
extends RefCounted
## Zerlegt ein Auto (Auftrag 66, docs/autobrand.md): Das echte Modell wird nach Lage in Haube, Türen, Dach, Klappe und Stoßstangen zerschnitten, dazu
## kommen Motor, Sitz und ein Gerippe (Boden, Schweller, Sitzgestelle, Lenkrad), das vorher niemand sah. `BLASTS` in `wreck_balance.gd` sagt, welche
## Explosion was abreißt. Geschnitten wird im Hintergrund (`_init`), der Knall selbst baut nur noch die Netze.

const W := preload("res://scripts/carfire/wreck_balance.gd")

static var _mat: ShaderMaterial
static var _fires: Array = []

var _task := -1
var _in := {}
var _out := {}                           # {kind: {arrays, mid, size}}, "shell" ist das Gerippe
var _hidden: Array = []                  # Kennzeichen, Lampen, Dachbalken: hingen an Blech, das weg ist
var _held := {}                          # Teile, die noch am Auto hängen: kind -> MeshInstance3D
var _blast := 0
var _since := 0.0
var _open := false


func _init(v: Vehicle) -> void:
	var d := v.car_damage
	var list: Array = []
	for sf: Dictionary in d._surfaces:
		var a: Array = sf["arrays"]
		list.append([String(sf["name"]), a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_INDEX], sf["orig"]])
	_in = {"list": list, "size": d.size, "base": d.base_y, "hood_z": d.hood_back_z, "hood_y": d.hood_y, "trunk_z": d.trunk_front_z, "lost": v.lost_parts.keys()}
	_task = WorkerThreadPool.add_task(_cut)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://shaders/car_wreck.gdshader")
		_mat.set_shader_parameter("noise", CarFx.fire_noise())
	return _mat


# ------------------------------------------------------------------------------------------------------ Schneiden (läuft in einem Thread)

## Zu welchem Teil gehört ein Dreieck mit dieser Mitte? "" = Gerippe.
static func part_of(c: Vector3, k: Dictionary) -> String:
	var size: Vector3 = k["size"]
	var h := (c.y - float(k["base"])) / size.y
	var fz := -size.z * 0.5
	var rz := size.z * 0.5
	var side := absf(c.x) / (size.x * 0.5)
	var hz: float = k["hood_z"]
	var tz: float = k["trunk_z"]
	if c.z < fz + 0.34 and h < 0.4:
		return "bumper_f"
	if c.z > rz - 0.34 and h < 0.4:
		return "bumper_r"
	if c.z < hz + 0.05 and c.z > fz + 0.12 and h > 0.42 and side < 0.8:
		return "hood"
	if h > 0.86 and c.z > hz and c.z < maxf(tz, rz - 0.3) and side < 0.8:
		return "roof"
	if c.z > minf(tz - 0.05, rz - 0.3) and h > 0.42 and side < 0.82:
		return "trunk"
	var lo := hz + 0.32
	var hi := minf(tz - 0.2, rz - 0.75)
	if side > 0.72 and h > 0.17 and h < 0.64 and c.z > lo and c.z < hi:
		var front := c.z < (lo + hi) * 0.5
		return ("door_l" if front else "door_rl") if c.x < 0.0 else ("door_r" if front else "door_rr")
	return ""


func _cut() -> void:
	var lost: Array = _in["lost"]
	var size: Vector3 = _in["size"]
	var bins := {}
	for e: Array in _in["list"]:
		var name: String = e[0]
		if name in ["glass", "light_front", "light_rear", "splitter"]:
			continue                                  # Glas und Lampen sind geschmolzen
		var verts: PackedVector3Array = e[1]
		var norms: PackedVector3Array = e[2]
		var idx: PackedInt32Array = e[3]
		var home: PackedVector3Array = e[4]            # zugeordnet wird am heilen Auto: Beulen und ein eingesacktes Dach ändern daran nichts
		var col := Color(1, 0, 0) if name == "paint" else (Color(0, 1, 0) if name in ["plastic", "gloss"] else Color(0, 0, 0))
		var maps := {}
		for t in range(0, idx.size() - 2, 3):
			var c := (home[idx[t]] + home[idx[t + 1]] + home[idx[t + 2]]) / 3.0
			var kind := part_of(c, _in)
			if kind != "" and lost.has(kind):
				continue
			if not bins.has(kind):
				bins[kind] = [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedInt32Array()]
			if not maps.has(kind):
				maps[kind] = {}
			var b: Array = bins[kind]
			var map: Dictionary = maps[kind]
			for q in 3:
				var i := idx[t + q]
				if not map.has(i):
					map[i] = (b[0] as PackedVector3Array).size()
					b[0].append(_bulge(verts[i], kind, size))
					b[1].append(norms[i])
					b[2].append(col)
				b[3].append(map[i])
	if not bins.has(""):
		bins[""] = [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedInt32Array()]
	_frame(bins[""], size)
	bins["engine"] = [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedInt32Array()]
	_engine(bins["engine"], size)
	bins["seat"] = [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedInt32Array()]
	_seat(bins["seat"], Vector3(size.x * 0.21, _floor(), _seat_z()), size)
	for kind: String in bins:
		var b: Array = bins[kind]
		var verts: PackedVector3Array = b[0]
		if verts.is_empty():
			continue
		var hull := AABB(verts[0], Vector3.ZERO)
		for p in verts:
			hull = hull.expand(p)
		var mid := Vector3.ZERO if kind == "" else hull.get_center()
		if kind != "":
			for i in verts.size():
				verts[i] -= mid
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = verts
		a[Mesh.ARRAY_NORMAL] = b[1]
		a[Mesh.ARRAY_COLOR] = b[2]
		a[Mesh.ARRAY_INDEX] = b[3]
		_out["shell" if kind == "" else kind] = {"arrays": a, "mid": mid, "size": hull.size}


## Der Druck von innen: Seiten beulen nach außen, Dach und Haube wölben sich, dazu Knitterfalten.
static func _bulge(p: Vector3, kind: String, size: Vector3) -> Vector3:
	var w := CarDamage._wave(p)
	var f := 0.035 if kind == "" else 0.055
	var along := clampf(1.0 - absf(p.z) / (size.z * 0.5), 0.0, 1.0)
	var out := Vector3(signf(p.x) * 0.10 * along * absf(p.x) / (size.x * 0.5), 0.0, 0.0)
	if kind in ["roof", "hood", "trunk"]:
		var edge := absf(p.x) / (size.x * 0.5)
		out = Vector3(0.0, 0.16 * (1.0 - edge * edge) - 0.05, 0.0)
	return p + w * f + out


# --- Gerippe aus Balken ---

func _floor() -> float:
	return float(_in["base"]) + 0.16


func _seat_z() -> float:
	return lerpf(float(_in["hood_z"]), float(_in["trunk_z"]), 0.42)


static func box(b: Array, at: Vector3, s: Vector3, basis := Basis.IDENTITY, col := Color(0, 0, 0)) -> void:
	for axis in 3:
		for sg: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = sg
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var w := n.cross(u)
			var o: int = b[0].size()
			for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				b[0].append(at + basis * ((n + u * q.x + w * q.y) * s * 0.5))
				b[1].append(basis * n)
				b[2].append(col)
			for i: int in [0, 2, 1, 0, 3, 2]:
				b[3].append(o + i)


static func bar(b: Array, from: Vector3, to: Vector3, thick := 0.035) -> void:
	var d := to - from
	var y := d.normalized()
	var x := y.cross(Vector3.BACK if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	box(b, (from + to) * 0.5, Vector3(thick, d.length(), thick), Basis(x, y, x.cross(y)))


func _frame(b: Array, size: Vector3) -> void:
	var y := _floor()
	var w := size.x * 0.5
	var hz: float = _in["hood_z"]
	var tz: float = _in["trunk_z"]
	var fz := -size.z * 0.5
	var rz := size.z * 0.5
	var top: float = float(_in["hood_y"]) + 0.16
	box(b, Vector3(0, y, (hz + rz - 0.35) * 0.5), Vector3(w * 1.62, 0.04, rz - 0.35 - hz))
	box(b, Vector3(0, y + 0.10, (hz + tz) * 0.5), Vector3(0.24, 0.18, tz - hz))                       # Mitteltunnel
	for sx: float in [-1.0, 1.0]:
		box(b, Vector3(sx * w * 0.80, y + 0.05, (hz + tz) * 0.5), Vector3(0.10, 0.14, tz - hz + 0.5))    # Schweller
		box(b, Vector3(sx * w * 0.52, y + 0.12, (fz + hz) * 0.5 + 0.1), Vector3(0.09, 0.12, hz - fz - 0.3))   # Längsträger vorn
		box(b, Vector3(sx * w * 0.62, top - 0.22, (fz + hz) * 0.5 + 0.2), Vector3(0.20, 0.30, 0.34))       # Federdom
	box(b, Vector3(0, (y + top) * 0.5, hz + 0.10), Vector3(w * 1.6, top - y, 0.03))                    # Spritzwand
	box(b, Vector3(0, y + 0.28, tz - 0.1), Vector3(w * 1.55, 0.5, 0.03))                              # Wand zum Kofferraum
	bar(b, Vector3(-w * 0.78, top - 0.04, hz + 0.42), Vector3(w * 0.78, top - 0.04, hz + 0.42), 0.05)       # Träger des Armaturenbretts
	bar(b, Vector3(-w * 0.6, y + 0.22, fz + 0.36), Vector3(w * 0.6, y + 0.22, fz + 0.36), 0.08)            # Querträger vorn
	bar(b, Vector3(-w * 0.6, y + 0.52, fz + 0.36), Vector3(w * 0.6, y + 0.52, fz + 0.36), 0.05)
	for z: float in [fz * 0.62, rz * 0.6]:
		bar(b, Vector3(-w * 0.86, 0.30, z), Vector3(w * 0.86, 0.30, z), 0.07)                             # Achsen
	# Lenksäule und der Ring des Lenkrads
	var hub := Vector3(-size.x * 0.21, top + 0.04, hz + 0.68)
	bar(b, Vector3(hub.x, top - 0.12, hz + 0.40), hub, 0.035)
	var tilt := Basis(Vector3.RIGHT, 1.15)
	for i in 10:
		var a := TAU * i / 10.0
		var c := TAU * (i + 1) / 10.0
		bar(b, hub + tilt * (Vector3(cos(a), 0, sin(a)) * 0.18), hub + tilt * (Vector3(cos(c), 0, sin(c)) * 0.18), 0.022)
	bar(b, hub + tilt * Vector3(-0.18, 0, 0), hub + tilt * Vector3(0.18, 0, 0), 0.02)
	_seat(b, Vector3(-size.x * 0.21, y, _seat_z()), size)
	for sx: float in [-0.23, 0.23]:
		if tz - _seat_z() > 0.9:
			_seat(b, Vector3(sx * size.x, y, _seat_z() + 0.82), size)


## Ausgebrannter Sitz: Rahmen und Federn.
func _seat(b: Array, at: Vector3, _size: Vector3) -> void:
	var r := 0.22
	var h := 0.24
	for sx: float in [-r, r]:
		bar(b, at + Vector3(sx, 0.02, -0.22), at + Vector3(sx, h, -0.24), 0.03)
		bar(b, at + Vector3(sx, 0.02, 0.2), at + Vector3(sx, h, 0.2), 0.03)
		bar(b, at + Vector3(sx, h, -0.26), at + Vector3(sx, h, 0.24), 0.032)
		bar(b, at + Vector3(sx, h, 0.22), at + Vector3(sx * 0.85, h + 0.56, 0.38), 0.032)
	for i in 5:
		bar(b, at + Vector3(-r, h - 0.02, -0.22 + i * 0.1), at + Vector3(r, h - 0.02, -0.22 + i * 0.1), 0.014)
	for i in 5:
		var k := 0.12 + i * 0.2
		var p := Vector3(0, h + 0.56 * k, lerpf(0.22, 0.38, k))
		bar(b, at + p + Vector3(-r * 0.92, 0, 0), at + p + Vector3(r * 0.92, 0, 0), 0.016 if i < 4 else 0.035)


func _engine(b: Array, size: Vector3) -> void:
	var at := Vector3(0.04, _floor() + 0.26, -size.z * 0.33)
	box(b, at, Vector3(0.52, 0.34, 0.44))
	box(b, at + Vector3(0, 0.21, 0.02), Vector3(0.40, 0.10, 0.30))
	box(b, at + Vector3(0.36, -0.05, 0.02), Vector3(0.24, 0.24, 0.28))                                # Getriebe
	for i in 4:
		bar(b, at + Vector3(-0.17 + i * 0.11, 0.20, -0.12), at + Vector3(-0.17 + i * 0.11, 0.06, -0.31), 0.045)       # Krümmer
	bar(b, at + Vector3(-0.24, 0.05, -0.31), at + Vector3(0.24, 0.05, -0.31), 0.06)
	box(b, at + Vector3(-0.30, 0.05, 0.0), Vector3(0.06, 0.26, 0.26))                                 # Riemenscheiben


# ------------------------------------------------------------------------------------------------------ Zerlegen

func _finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _view(kind: String, v: Vehicle) -> MeshInstance3D:
	var e: Dictionary = _out[kind]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, e["arrays"])
	mesh.surface_set_material(0, material())
	var mi := MeshInstance3D.new()
	mi.name = kind
	mi.mesh = mesh
	mi.position = e["mid"]
	dress(mi, e["mid"], v.paint_color)
	return mi


static func dress(mi: MeshInstance3D, mid: Vector3, paint: Color) -> void:
	mi.set_instance_shader_parameter("shift", mid)
	mi.set_instance_shader_parameter("tint", paint)
	mi.set_instance_shader_parameter("heat", 1.0)


## Karosserie gegen Gerippe und lose Teile tauschen.
func strip(v: Vehicle) -> void:
	if _open:
		return
	_open = true
	_finish()
	v.body_mi.material_overlay = null
	for mi: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
		if mi != v.body_mi and mi.visible and not v.wheel_views.any(func(w: Node3D) -> bool: return w == mi or w.is_ancestor_of(mi)) \
				and not (v.fire != null and is_instance_valid(v.fire) and v.fire.is_ancestor_of(mi)):
			mi.visible = false
			_hidden.append(mi)
	v.car_damage.shell = _shell_mesh()
	v.body_mi.mesh = v.car_damage.shell
	dress(v.body_mi, Vector3.ZERO, v.paint_color)
	for kind: String in _out:
		if kind == "shell":
			continue
		var mi := _view(kind, v)
		v.body_mi.add_child(mi)
		_held[kind] = mi
	var tw := v.create_tween()
	tw.tween_method(func(k: float) -> void: v.body_mi.set_instance_shader_parameter("heat", k), 1.0, 0.0, W.COOL_TIME)


func _shell_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _out["shell"]["arrays"])
	mesh.surface_set_material(0, material())
	return mesh


## Je Physikschritt nach dem ersten Knall. Gibt true zurück, solange noch etwas kommt.
func advance(v: Vehicle, delta: float) -> bool:
	_since += delta
	while _blast < W.BLASTS.size() and _since >= float(W.BLASTS[_blast]["after"]):
		var b: Dictionary = W.BLASTS[_blast]
		_blast += 1
		_burst(v, b)
	return _blast < W.BLASTS.size()


func _burst(v: Vehicle, b: Dictionary) -> void:
	var pos := v.to_global(Vector3(0.0, 0.7, v.size.z * 0.5 * float(b["z"])))
	var first := float(b["after"]) <= 0.0
	CarFx.boom(CarFx.holder(v), pos, float(b["size"]))
	for kind: String in b["parts"]:
		if _held.has(kind):
			fling(v, kind, _held[kind], pos, float(b["kick"]), v._rng, v.linear_velocity)
			_held.erase(kind)
			v.lost_parts[kind] = true
	for i in int(b["wheels"]):
		_throw_wheel(v, pos, float(b["kick"]))
	var push := float(b["kick"])
	v.apply_central_impulse(Vector3.UP * v.mass * 3.4 * push)
	v.apply_torque_impulse(Vector3(v._rng.randf_range(-1.0, 1.0), v._rng.randf_range(-0.4, 0.4), v._rng.randf_range(-1.0, 1.0)) * v.mass * 1.1 * push)
	if float(b["blast"]) > 0.0:
		var zone := AABB(Vector3(-v.size.x * 0.5, 0.0, -v.size.z * 0.5), v.size)
		Blast.run(v, pos, zone, float(b["blast"]))
		if not first:                                 # der erste Knall ist das Ereignis `vehicle_exploded` (zählt, ruft Hilfe); dies ist nur die Welle
			Events.send("vehicle_blast", {"vehicle": v, "pos": pos, "blast": float(b["blast"]), "box": zone})


func _throw_wheel(v: Vehicle, from: Vector3, kick: float) -> void:
	var left: Array = range(v.wheels.size()).filter(func(k: int) -> bool: return v.wheel_views[k].visible)
	if left.size() <= 1:
		return
	left.sort_custom(func(a: int, c: int) -> bool:
		return v.wheels[a].global_position.distance_squared_to(from) < v.wheels[c].global_position.distance_squared_to(from))
	var i: int = left[0]
	v.wheel_flat[i] = true
	v.wheel_views[i].visible = false
	v.wheels[i].wheel_radius = 0.12                      # die Ecke liegt auf der Nabe
	var mi := MeshInstance3D.new()
	mi.mesh = v.wheel_specs[i]["mesh"]
	mi.material_override = material()
	mi.position = v.body_mi.global_transform.affine_inverse() * v.wheel_views[i].global_position
	v.body_mi.add_child(mi)
	dress(mi, mi.position, v.paint_color)
	fling(v, "wheel", mi, from, kick, v._rng, v.linear_velocity)


## Ein Teil löst sich: Körper mit passender Hülle, fliegt von `from` weg, trudelt und brennt am Boden weiter.
static func fling(v: CollisionObject3D, kind: String, mi: MeshInstance3D, from: Vector3, kick: float, r: RandomNumberGenerator, drift := Vector3.ZERO) -> void:
	var xf := mi.global_transform
	mi.get_parent().remove_child(mi)
	var body := RigidBody3D.new()
	body.name = "Teil_" + kind
	body.mass = float(W.MASS.get(kind, W.MASS_DOOR))
	body.collision_layer = PhysProps.LAYER
	body.collision_mask = 1 | 4 | PhysProps.LAYER
	var pm := PhysicsMaterial.new()
	pm.friction = 0.7
	pm.bounce = 0.2
	body.physics_material_override = pm
	body.angular_damp = 1.1
	body.linear_damp = 0.25
	var cs := CollisionShape3D.new()
	var hull := mi.mesh.get_aabb()
	if kind == "wheel":
		var cyl := CylinderShape3D.new()
		cyl.radius = maxf(hull.size.y, hull.size.z) * 0.5
		cyl.height = maxf(hull.size.x, 0.12)
		cs.shape = cyl
		cs.rotation.z = PI * 0.5
	else:
		var bs := BoxShape3D.new()
		bs.size = (hull.size * 0.9).max(Vector3.ONE * 0.08)
		cs.shape = bs
	cs.position = hull.get_center()
	body.add_child(cs)
	mi.transform = Transform3D.IDENTITY
	body.add_child(mi)
	body.add_to_group("car_parts")
	v.get_parent().add_child(body)
	body.global_transform = xf.orthonormalized()
	body.add_collision_exception_with(v)                  # entsteht mitten im Wagenkasten
	var away := body.global_position - from
	away.y = 0.0
	var outward := body.global_position - v.global_position
	outward.y = 0.0
	away = (away.normalized() * 0.5 + outward.normalized() + Vector3(r.randf_range(-0.4, 0.4), 0, r.randf_range(-0.4, 0.4))).normalized()
	var heavy := clampf(sqrt(20.0 / body.mass), 0.35, 1.2)
	body.linear_velocity = drift * 0.7 + (away * r.randf_range(W.PART_KICK.x, W.PART_KICK.y) + Vector3.UP * r.randf_range(W.PART_UP.x, W.PART_UP.y)) * kick * heavy
	body.angular_velocity = Vector3(r.randf_range(-1, 1), r.randf_range(-1, 1), r.randf_range(-1, 1)) * W.PART_SPIN * heavy
	var tw := body.create_tween()
	tw.tween_method(func(k: float) -> void: mi.set_instance_shader_parameter("heat", k), 1.0, 0.0, W.COOL_TIME)
	if W.PART_FIRE.has(kind):
		_light_up(body, mi.mesh.get_aabb(), r.randf_range(W.PART_FIRE_TIME.x, W.PART_FIRE_TIME.y))
	CarFx.keep_part(body, W.PART_LIFE)
	Events.send("car_part_lost", {"vehicle": v, "kind": kind, "pos": body.global_position})


static func _light_up(body: RigidBody3D, hull: AABB, seconds: float) -> void:
	_fires = _fires.filter(func(p: Variant) -> bool: return is_instance_valid(p) and (p as CPUParticles3D).emitting)
	if _fires.size() >= W.PART_FIRES_MAX:
		return
	var f := CarFx.make_flames(body, Vector3.ZERO, (hull.size * 0.3).min(Vector3.ONE * 0.4), 0.42)
	f.amount = 4
	f.lifetime = 0.9
	f.local_coords = true                                # die Flamme fliegt mit dem Teil, statt in der Luft stehen zu bleiben
	f.gravity = Vector3.ZERO
	f.initial_velocity_max = 0.0
	f.initial_velocity_min = 0.0
	_fires.append(f)
	var tw := f.create_tween()
	tw.tween_interval(seconds * 0.6)
	tw.tween_property(f, "scale_amount_max", 0.12, seconds * 0.4)
	tw.parallel().tween_property(f, "scale_amount_min", 0.05, seconds * 0.4)
	tw.tween_callback(func() -> void: f.emitting = false)


## Ohne Knall gleich als ausgebranntes Gerippe hinstellen (Spielstand).
static func burnt_out(v: Vehicle) -> void:
	var w := CarWreck.new(v)
	w.strip(v)
	for kind: String in w._held:
		(w._held[kind] as Node).queue_free()
	w._held.clear()
	for mi in v.wheel_views:
		mi.squash(PhysicsBalance.TIRE_FLAT_SQUASH, 0.9)
	w._blast = W.BLASTS.size()
	v.wreck = w


## Repariert: Räder dran, Karosserie zurück.
func undo(v: Vehicle) -> void:
	for kind: String in _held:
		(_held[kind] as Node).queue_free()
	_held.clear()
	for mi: Variant in _hidden:
		if is_instance_valid(mi):
			(mi as MeshInstance3D).visible = true
	_hidden.clear()
	for i in v.wheels.size():
		v.wheel_views[i].visible = true
		v.wheels[i].wheel_radius = v.wheel_specs[i]["radius"]
