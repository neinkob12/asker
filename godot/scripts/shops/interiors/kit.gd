class_name RoomKit
extends RefCounted
## Bausteine für die Innenräume der Läden: Quader und Zylinder mit Farbe (wie das Büdchen in kiosk.gd), Licht, Schrift, Hülle.
## Alles liegt auf der Sichtebene LAYER; Sonne und Mond sind drinnen davon ausgenommen (ShopSystem), damit nur das eigene Licht
## und das Umgebungslicht wirken. Koordinaten sind lokal zur Mitte des Raums: x quer, z in die Tiefe, die Tür liegt bei z = +Tiefe/2.

const LAYER := 1 << 19            # Sichtebene 20
const WORLD_LAYER := 1            # Kollisionsebene der Welt

static var _mats := {}
## Zusätzlicher Faktor auf alle Lampen des nächsten Raums. Das ShopSystem setzt ihn vor dem Bauen: Am Tag kommt viel
## Umgebungslicht dazu, dann leuchten die Lampen schwächer (sonst wird ein heller Raum weiß).
static var light_factor := 1.0


static func mat(c: Color, rough := 0.9) -> ShaderMaterial:
	var key := "%s|%s" % [c.to_html(), rough]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = Mats.shader("flat")
		m.set_shader_parameter("albedo", c)
		m.set_shader_parameter("use_vertex_color", 0.0)
		m.set_shader_parameter("roughness", rough)
		_mats[key] = m
	return _mats[key]


static func glow(c: Color, energy := 1.2) -> StandardMaterial3D:
	var key := "g|%s|%s" % [c.to_html(), energy]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = energy
		_mats[key] = m
	return _mats[key]


static func box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, collide := false, yaw := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	mi.rotation.y = yaw
	mi.layers = LAYER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	if collide:
		_collider(parent, BoxShape3D.new(), size, pos, yaw)
	return mi


static func cyl(parent: Node3D, radius: float, height: float, pos: Vector3, m: Material, collide := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 10
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = m
	mi.position = pos
	mi.layers = LAYER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	if collide:
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = radius
		sh.height = height
		cs.shape = sh
		cs.position = pos
		_body(parent).add_child(cs)
	return mi


static func sphere(parent: Node3D, radius: float, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 10
	sm.rings = 5
	mi.mesh = sm
	mi.material_override = m
	mi.position = pos
	mi.layers = LAYER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Ein gemeinsamer fester Körper je Raum für alle Kollisionsformen (spart Knoten).
static func _body(parent: Node3D) -> StaticBody3D:
	var b := parent.get_node_or_null("Fest") as StaticBody3D
	if b == null:
		b = StaticBody3D.new()
		b.name = "Fest"
		b.collision_layer = WORLD_LAYER
		b.collision_mask = 0
		parent.add_child(b)
	return b


static func _collider(parent: Node3D, shape: BoxShape3D, size: Vector3, pos: Vector3, yaw := 0.0) -> void:
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = pos
	cs.rotation.y = yaw
	_body(parent).add_child(cs)


static func lamp(parent: Node3D, pos: Vector3, color: Color, energy := 1.4, range_m := 8.0) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy * ShopBalance.LIGHT_SCALE * light_factor
	l.omni_range = range_m
	l.shadow_enabled = false
	parent.add_child(l)
	return l


static func text(parent: Node3D, txt: String, pos: Vector3, yaw: float, pixel := 0.006, color := Color(0.95, 0.9, 0.8), size := 48) -> Label3D:
	var l := Label3D.new()
	l.text = txt
	l.font_size = size
	l.pixel_size = pixel
	l.modulate = color
	l.shaded = false
	l.double_sided = false
	l.position = pos
	l.rotation.y = yaw
	l.layers = LAYER
	parent.add_child(l)
	return l


## Hülle: Boden, Wände, Decke (alles schließt und kollidiert), Tür in der +Z-Wand, Fußleiste.
static func shell(parent: Node3D, w: float, d: float, h: float, wall: Color, floor_c: Color, ceil_c: Color) -> void:
	var t := 0.2
	box(parent, Vector3(w + 2 * t, t, d + 2 * t), Vector3(0, -t / 2.0, 0), mat(floor_c, 0.7), true)
	box(parent, Vector3(w + 2 * t, t, d + 2 * t), Vector3(0, h + t / 2.0, 0), mat(ceil_c), true)
	var wm := mat(wall)
	box(parent, Vector3(w + 2 * t, h, t), Vector3(0, h / 2.0, -d / 2.0 - t / 2.0), wm, true)
	box(parent, Vector3(w + 2 * t, h, t), Vector3(0, h / 2.0, d / 2.0 + t / 2.0), wm, true)
	box(parent, Vector3(t, h, d), Vector3(-w / 2.0 - t / 2.0, h / 2.0, 0), wm, true)
	box(parent, Vector3(t, h, d), Vector3(w / 2.0 + t / 2.0, h / 2.0, 0), wm, true)
	# Fußleiste
	var sk := mat(wall.darkened(0.35))
	box(parent, Vector3(w, 0.12, 0.04), Vector3(0, 0.06, -d / 2.0 + 0.02), sk)
	box(parent, Vector3(0.04, 0.12, d), Vector3(-w / 2.0 + 0.02, 0.06, 0), sk)
	box(parent, Vector3(0.04, 0.12, d), Vector3(w / 2.0 - 0.02, 0.06, 0), sk)
	# Tür (nur Optik; der ansprechbare Körper kommt vom ShopSystem): dunkles Blatt mit Rahmen und Glas
	var door_z := d / 2.0 - 0.03
	box(parent, Vector3(1.1, 2.2, 0.04), Vector3(0, 1.1, door_z), mat(Color(0.17, 0.12, 0.09)))
	box(parent, Vector3(0.6, 0.9, 0.05), Vector3(0, 1.55, door_z - 0.01), glow(Color(0.62, 0.78, 0.9), 0.5))
	box(parent, Vector3(1.3, 0.1, 0.06), Vector3(0, 2.25, door_z), mat(Color(0.3, 0.25, 0.2)))
	text(parent, "Ausgang", Vector3(0, 2.5, door_z - 0.03), PI, 0.004, Color(0.6, 0.95, 0.65), 40)


static func stool(parent: Node3D, pos: Vector3, col: Color) -> void:
	cyl(parent, 0.17, 0.05, pos + Vector3(0, 0.62, 0), mat(col))
	cyl(parent, 0.03, 0.6, pos + Vector3(0, 0.31, 0), mat(Color(0.2, 0.2, 0.22)))
	cyl(parent, 0.14, 0.03, pos + Vector3(0, 0.02, 0), mat(Color(0.2, 0.2, 0.22)))


static func chair(parent: Node3D, pos: Vector3, yaw: float, col: Color) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	parent.add_child(holder)
	box(holder, Vector3(0.42, 0.05, 0.42), Vector3(0, 0.45, 0), mat(col))
	box(holder, Vector3(0.42, 0.45, 0.04), Vector3(0, 0.7, -0.2), mat(col))
	for sx in [-0.18, 0.18]:
		for sz in [-0.18, 0.18]:
			box(holder, Vector3(0.04, 0.43, 0.04), Vector3(sx, 0.215, sz), mat(Color(0.18, 0.15, 0.12)))


static func table(parent: Node3D, pos: Vector3, size: Vector2, top: Color, high := false) -> void:
	var hgt := 1.05 if high else 0.75
	box(parent, Vector3(size.x, 0.05, size.y), pos + Vector3(0, hgt, 0), mat(top, 0.6), true)
	box(parent, Vector3(0.08, hgt, 0.08), pos + Vector3(0, hgt / 2.0, 0), mat(Color(0.2, 0.18, 0.16)), true)


## Theke: Körper, Platte und Kasse. Gibt die Position der Kasse (auf der Platte) zurück. `length` in x.
static func counter(parent: Node3D, pos: Vector3, length: float, body: Color, top: Color) -> Vector3:
	box(parent, Vector3(length, 1.0, 0.7), pos + Vector3(0, 0.5, 0), mat(body), true)
	box(parent, Vector3(length + 0.1, 0.07, 0.85), pos + Vector3(0, 1.035, 0), mat(top, 0.5))
	var reg := pos + Vector3(length * 0.28, 1.07, 0.0)
	box(parent, Vector3(0.36, 0.16, 0.3), reg + Vector3(0, 0.08, 0), mat(Color(0.12, 0.13, 0.14)))
	box(parent, Vector3(0.3, 0.2, 0.04), reg + Vector3(0, 0.26, -0.1), glow(Color(0.5, 0.95, 0.6), 0.8), false)
	return reg + Vector3(0, 0.16, 0.0)


## Regal mit Waren: `cols` Fächer nebeneinander, `rows` übereinander; die Waren sind kleine bunte Quader.
static func shelf(parent: Node3D, pos: Vector3, size: Vector3, rows: int, rng: RandomNumberGenerator, palette: Array, yaw := 0.0) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	parent.add_child(holder)
	var frame := mat(Color(0.3, 0.3, 0.32))
	box(holder, size, Vector3(0, size.y / 2.0, 0), mat(Color(0.12, 0.12, 0.13)), true)
	for r in rows:
		var y := 0.1 + (size.y - 0.2) * float(r) / float(maxi(rows - 1, 1)) if rows > 1 else size.y * 0.5
		box(holder, Vector3(size.x, 0.03, size.z + 0.02), Vector3(0, y, 0.0), frame)
		var n := int(size.x / 0.2)
		for i in n:
			var c: Color = palette[rng.randi() % palette.size()]
			var s := Vector3(rng.randf_range(0.1, 0.17), rng.randf_range(0.14, 0.26), size.z * 0.5)
			box(holder, s, Vector3(-size.x / 2.0 + (float(i) + 0.5) * size.x / float(n), y + 0.02 + s.y / 2.0, size.z / 2.0 - s.z / 2.0 + 0.02), mat(c, 0.7))
