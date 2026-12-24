extends RefCounted
## Teile aus `assets/betrieb/betrieb.glb` (gebaut mit `tools/build_betrieb.py`) und ihre Punkte aus `data/betrieb_points.json`. Netze sind geteilt.

const MODELS := "res://assets/betrieb/betrieb.glb"
const POINTS := "res://data/betrieb_points.json"

static var _meshes := {}
static var _points := {}


static func has(n: String) -> bool:
	if _meshes.is_empty() and ResourceLoader.exists(MODELS):
		var s := (load(MODELS) as PackedScene).instantiate()
		for m in s.find_children("*", "MeshInstance3D", true, false):
			_meshes[String(m.name)] = (m as MeshInstance3D).mesh
		s.free()
	return _meshes.has(n)


static func mesh(n: String) -> Mesh:
	return _meshes[n] if has(n) else null


static func make(n: String, far := 90.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = mesh(n)
	mi.visibility_range_end = far
	return mi


## Ein Punkt eines Wagens oder Teils (Meter, vorn −Z). `key` darf ein Pfad sein: "MW_Schuettung/drehpunkt", "trittbrett/0/fuss".
static func point(thing: String, key: String, fallback := Vector3.ZERO) -> Vector3:
	var a: Variant = data(thing)
	for k in key.split("/"):
		if a is Dictionary:
			a = (a as Dictionary).get(k)
		elif a is Array and k.is_valid_int() and int(k) < (a as Array).size():
			a = (a as Array)[int(k)]
		else:
			return fallback
	return Vector3(float(a[0]), float(a[1]), float(a[2])) if a is Array and (a as Array).size() == 3 else fallback


static func points(thing: String, key: String) -> Array[Vector3]:
	var out: Array[Vector3] = []
	while true:
		var p := point(thing, "%s/%d" % [key, out.size()], Vector3.INF)
		if p == Vector3.INF:
			break
		out.append(p)
	return out


static func data(thing: String) -> Dictionary:
	if _points.is_empty() and FileAccess.file_exists(POINTS):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(POINTS))
		_points = d if d is Dictionary else {}
	var t: Variant = _points.get(thing, {})
	return t if t is Dictionary else {}


## Gelbe Rundumleuchten eines Wagens: das Modell an jedem Ort und ein kleines Licht am ersten, das `spin` dreht.
static func beacon(thing: String) -> Node3D:
	var root := Node3D.new()
	var at := points(thing, "MW_Leuchte/orte")
	for i in at.size():
		var m := make("MW_Leuchte")
		m.name = "Haube%d" % i
		m.position = at[i]
		root.add_child(m)
	var l := SpotLight3D.new()
	l.name = "Licht"
	l.light_color = Color(1.0, 0.62, 0.12)
	l.spot_range = 11.0
	l.spot_angle = 38.0
	l.light_energy = 0.0
	l.shadow_enabled = false
	l.position = (at[0] if not at.is_empty() else Vector3(0, 2.5, 0)) + Vector3(0, 0.1, 0)
	l.distance_fade_enabled = true
	l.distance_fade_begin = 40.0
	l.distance_fade_length = 15.0
	root.add_child(l)
	return root


static func spin(root: Node3D, t: float, on: bool) -> void:
	if root == null or not is_instance_valid(root):
		return
	var l := root.get_node("Licht") as SpotLight3D
	l.visible = on
	for i in root.get_child_count():
		var m := root.get_child(i)
		if m != l:
			(m as Node3D).visible = on and fposmod(t * 1.35 + i * 0.5, 1.0) < 0.42
	if on:
		l.rotation = Vector3(-0.25, t * 6.6, 0)
		l.light_energy = 2.6


## Ein loser Körper für alles, was ein Auto wegräumen darf (wie die Ständer vor den Läden): alle Regeln der Gruppe `physprops` gelten.
static func loose(kind: String, n: String, xf: Transform3D, kg: float) -> RigidBody3D:
	var b := FrontThings.Stand.new()
	var m := mesh(n)
	var bb := m.get_aabb()
	b.kind = kind
	b.name = n
	b.mass = kg
	b.height = bb.size.y
	b.collision_layer = PhysProps.LAYER
	b.collision_mask = 1 | PhysProps.LAYER
	b.contact_monitor = true
	b.max_contacts_reported = 4
	b.linear_damp = 0.12
	b.angular_damp = 0.6
	b.com = Vector3(bb.get_center().x, bb.position.y + bb.size.y * 0.25, bb.get_center().z)
	b.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	b.center_of_mass = b.com
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = (bb.size * 0.97).max(Vector3(0.05, 0.05, 0.05))
	cs.shape = box
	cs.position = bb.get_center()
	b.add_child(cs)
	var mi := make(n, 110.0)
	b.add_child(mi)
	b.set_meta("contact_slabs", [Parasol._ring(bb.size.x * 0.5, bb.size.z * 0.5, bb.position.y, bb.end.y)])
	b.set_meta("contact_key", "betrieb|%s" % n)
	b.set_meta("walk_box", bb)
	b.add_to_group("physprops")
	b.transform = xf
	return b
