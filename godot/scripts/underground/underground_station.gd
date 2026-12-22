class_name UndergroundStation
extends Node3D
## Eine Station aus ihren Daten (tools/underground_<name>.py): Netze je Abschnitt, feste Körper, Tafeln. Weitere Stationen bringen
## nur eine eigene Datei `data/underground/<name>.json` und eigene Netze mit.

var data := {}
var look: UndergroundLook
var parts := {}                   # Abschnitt -> MeshInstance3D ("zugang", "halle", "bahnsteig", "tunnel", "glas")
var bodies := {}                  # Abschnitt -> StaticBody3D
var labels: Array[Label3D] = []
var _o := Vector3.ZERO
var _u := Vector3.RIGHT
var _v := Vector3.BACK


func build(path: String) -> void:
	data = JSON.parse_string(FileAccess.get_file_as_string(path))
	var key := path.get_file().get_basename()
	name = key.capitalize()
	var fr: Dictionary = data["frame"]
	_o = vec(fr["origin"])
	_u = vec(fr["u"])
	_v = vec(fr["v"])
	look = UndergroundLook.new("res://assets/underground", key)
	var scene := (load("res://assets/underground/%s.glb" % key) as PackedScene).instantiate()
	for m: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := MeshInstance3D.new()
		mi.name = m.name
		mi.mesh = m.mesh
		mi.material_override = look.solid
		if String(m.name).begins_with("glas"):
			mi.material_override = look.glass
		mi.layers = UndergroundLook.LAYER
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(mi)
		parts[String(m.name)] = mi
	scene.free()
	for h: Array in data["hulls"]:
		var sec := String(h[0])
		if not bodies.has(sec):
			var b := StaticBody3D.new()
			b.name = "Fest_" + sec
			b.collision_layer = 1
			b.collision_mask = 0
			b.add_to_group("underground_solid")
			add_child(b)
			bodies[sec] = b
		var pts := PackedVector3Array()
		for p: Array in h[1]:
			pts.append(vec(p))
		var cs := CollisionShape3D.new()
		var sh := ConvexPolygonShape3D.new()
		sh.points = pts
		cs.shape = sh
		(bodies[sec] as StaticBody3D).add_child(cs)
	for d: Dictionary in data["labels"]:
		_label(d)
	look.set_glow(data["glow"], data["columns"])
	var mi_d: Dictionary = data["mirror"]
	var rc: Array = mi_d["rect"]
	look.set_mirror(_o, _u, _v, Vector4(float(rc[0]), float(rc[1]), float(rc[2]), float(rc[3])), Vector2(float(mi_d["hall"]), float(mi_d["platform"])))


static func vec(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


## Punkt aus örtlichen Achsen (u nach Norden, Höhe, v nach Westen).
func at(u: float, y: float, v: float) -> Vector3:
	return Vector3(_o.x, 0, _o.z) + _u * u + _v * v + Vector3(0, y, 0)


## Örtliche Achsen (u, Höhe, v) eines Punkts.
func local(p: Vector3) -> Vector3:
	var d := p - _o
	return Vector3(d.dot(_u), p.y, d.dot(_v))


func _label(d: Dictionary) -> void:
	var l := Label3D.new()
	var kind := String(d["kind"])
	var dir := vec(d["dir"])
	l.position = vec(d["pos"]) + dir * 0.005
	l.rotation.y = atan2(dir.x, dir.z)
	l.font = load("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
	l.font_size = 48
	l.outline_size = 0
	l.modulate = Color(1.0, 0.6, 0.2) if kind != "uhr" else Color(0.92, 0.95, 0.95)
	l.pixel_size = {"tafel": 0.0033, "uhr": 0.0052}.get(kind, 0.0042)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if kind != "uhr" else HORIZONTAL_ALIGNMENT_CENTER
	if kind != "uhr":
		l.position -= l.basis.x * float(d["w"]) * 0.45          # linksbündig am Rand der Tafel
	l.layers = UndergroundLook.LAYER
	l.set_meta("kind", kind)
	l.text = UndergroundTexts.board(kind, 0.0)
	add_child(l)
	labels.append(l)
