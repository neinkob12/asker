class_name GunFx
extends Node3D
## Was ein Schuss in der Welt hinterlässt (Auftrag 65, docs/waffen.md, „Schussgefühl“): Rauch, Staub, Splitter, Funken, Löcher und
## liegende Hülsen. Alles steht in sechs `MultiMesh`: Es entstehen beim Schießen keine Knoten, und mehr als sechs Zeichenaufrufe werden
## es nie. Gerechnet wird mit echter Zeit (geschlossene Formeln), also gleich bei 30, 60 und 144 Bildern je Sekunde.
## Wer etwas braucht, ruft `GunFx.current` (kann null sein, etwa in Prüfskripten ohne Spiel).

const PUFFS := 72
const CHIPS := 110
const SPARKS := 90
const HOLES := 80
const CASINGS := 48
const GRAVITY := 9.8
const PUFF_LAYER := 1 << 19               # Rauch liegt auf einer eigenen Zeichenebene, das Mündungslicht lässt sie aus

## Je Material: `dust` Farbe, `puffs` Zahl, `size` Größe (m), `chips` Zahl, `chip` Farbe, `sparks` Zahl, `hole` Spalte im Bild (−1 = keins),
## `hole_size` (m), `sound` Klang (`CrimeAudio.impact`)
const LOOK := {
	"stone": {"dust": Color(0.5, 0.46, 0.4, 0.62), "puffs": 5, "size": 0.5, "chips": 9, "chip": Color(0.66, 0.61, 0.54), "sparks": 0, "hole": 0, "hole_size": 0.13, "sound": "world"},
	"asphalt": {"dust": Color(0.4, 0.4, 0.4, 0.6), "puffs": 4, "size": 0.38, "chips": 6, "chip": Color(0.17, 0.17, 0.18), "sparks": 4, "hole": 0, "hole_size": 0.1, "sound": "asphalt"},
	"metal": {"dust": Color(0.5, 0.5, 0.5, 0.3), "puffs": 2, "size": 0.24, "chips": 1, "chip": Color(0.4, 0.42, 0.44), "sparks": 13, "hole": 1, "hole_size": 0.075, "sound": "metal"},
	"glass": {"dust": Color(0.6, 0.66, 0.68, 0.35), "puffs": 3, "size": 0.3, "chips": 18, "chip": Color(0.8, 0.93, 0.95), "sparks": 0, "hole": 2, "hole_size": 0.4, "sound": "glass"},
	"wood": {"dust": Color(0.62, 0.5, 0.36, 0.5), "puffs": 3, "size": 0.32, "chips": 12, "chip": Color(0.72, 0.54, 0.33), "sparks": 0, "hole": 3, "hole_size": 0.12, "sound": "wood"},
	"earth": {"dust": Color(0.33, 0.26, 0.18, 0.75), "puffs": 4, "size": 0.3, "chips": 10, "chip": Color(0.2, 0.15, 0.09), "sparks": 0, "hole": -1, "hole_size": 0.0, "sound": "earth"},
	"plastic": {"dust": Color(0.6, 0.6, 0.6, 0.35), "puffs": 2, "size": 0.18, "chips": 6, "chip": Color(0.4, 0.42, 0.42), "sparks": 0, "hole": -1, "hole_size": 0.0, "sound": "world"},
}

static var current: GunFx

var stats := {"puffs": 0, "chips": 0, "sparks": 0, "holes": 0, "casings": 0}      # so viele je entstanden (Prüfskripte)
var _mm := {}
var _items := {"puff": [], "chip": [], "spark": []}
var _next := {"puff": 0, "chip": 0, "spark": 0, "hole": 0, "casing": 0}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	current = self
	_rng.seed = 6517
	var quad := QuadMesh.new()
	_new("puff", quad, _picture("rauch", Vector2(2, 2), 1.0), PUFFS)
	(get_node("Puff") as VisualInstance3D).layers = PUFF_LAYER
	_new("hole", quad, _picture("loch", Vector2(4, 2), 0.0), HOLES)
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var dull := StandardMaterial3D.new()
	dull.vertex_color_use_as_albedo = true
	dull.roughness = 0.85
	_new("chip", box, dull, CHIPS)
	var hot := StandardMaterial3D.new()
	hot.vertex_color_use_as_albedo = true
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_new("spark", box, hot, SPARKS)
	var tube := CylinderMesh.new()
	tube.top_radius = 0.5
	tube.bottom_radius = 0.5
	tube.height = 1.0
	tube.radial_segments = 7
	tube.rings = 1
	var brass := StandardMaterial3D.new()
	brass.vertex_color_use_as_albedo = true
	brass.metallic = 0.6
	brass.roughness = 0.35
	_new("casing", tube, brass, CASINGS)


func _exit_tree() -> void:
	if current == self:
		current = null


static func _picture(file: String, cells: Vector2, turns: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/gunfx.gdshader")
	m.set_shader_parameter("bild", load("res://assets/fx/%s.png" % file))
	m.set_shader_parameter("felder", cells)
	m.set_shader_parameter("ballen", turns)
	return m


func _new(key: String, mesh: Mesh, mat: Material, count: int) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	mm.custom_aabb = AABB(Vector3(-3000, -100, -3000), Vector3(6000, 300, 6000))
	var node := MultiMeshInstance3D.new()
	node.name = key.capitalize()
	node.multimesh = mm
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false                       # erst mit dem ersten Stück
	add_child(node)
	_mm[key] = mm
	if _items.has(key):
		for i in count:
			_items[key].append(null)


func _put(key: String, item: Dictionary) -> void:
	var i: int = _next[key]
	_next[key] = (i + 1) % (_items[key] as Array).size()
	item["t"] = 0.0
	_items[key][i] = item
	var mm: MultiMesh = _mm[key]
	mm.set_instance_color(i, item["color"])
	mm.set_instance_custom_data(i, Color(_rng.randi() % 4, _rng.randf() * TAU, 0, 0))
	_place(key, i, item)
	(get_node(key.capitalize()) as Node3D).visible = true
	stats[key + "s"] += 1


## Ein Ballen Rauch oder Staub: treibt mit `vel`, wird gebremst, wächst von `size` auf `grow` und verblasst.
func puff(pos: Vector3, vel: Vector3, size: float, grow: float, life: float, color: Color) -> void:
	_put("puff", {"p": pos, "v": vel, "s": size, "g": grow, "life": life, "color": color})


## Einschlag auf dem Material `kind`; `dir` = Flugrichtung der Kugel, `force` 1 = Pistole, `hole` = Loch bleibt.
func impact(kind: String, pos: Vector3, normal: Vector3, dir: Vector3, force := 1.0, hole := true) -> void:
	var look: Dictionary = LOOK.get(kind, LOOK["stone"])
	var out := (normal + dir.bounce(normal) * 0.45).normalized()
	for i in int(look["puffs"]):
		var v := (out + _ball() * 0.45) * _rng.randf_range(0.8, 3.4) * force + Vector3(0, 0.25, 0)
		var s: float = float(look["size"]) * _rng.randf_range(0.7, 1.25) * lerpf(1.0, force, 0.5)
		puff(pos + normal * 0.05, v, s * 0.4, s * 2.1, _rng.randf_range(0.5, 1.0), look["dust"])
	for i in int(look["chips"]):
		var c: Color = (look["chip"] as Color) * _rng.randf_range(0.75, 1.2)
		c.a = 1.0
		var w := _rng.randf_range(0.008, 0.024) * (0.8 + 0.2 * force)
		var shape := Vector3(w, w * _rng.randf_range(0.4, 0.9), w * (_rng.randf_range(2.0, 4.5) if kind == "wood" else 1.2))
		if kind == "glass":
			shape = Vector3(w * 1.3, w * 1.5, 0.002)
		_put("chip", {"p": pos + normal * 0.02, "v": (out + _ball() * 0.75) * _rng.randf_range(1.4, 4.6) * force, "size": shape, "turn": _ball().normalized(),
			"spin": _rng.randf_range(8.0, 26.0), "floor": _floor(pos, normal, i), "life": _rng.randf_range(0.7, 1.3), "color": c})
	for i in int(look["sparks"]):
		_put("spark", {"p": pos + normal * 0.01, "v": (out + _ball() * 0.8) * _rng.randf_range(3.0, 9.0) * force, "life": _rng.randf_range(0.16, 0.42),
			"color": Color(2.0, 0.75, 0.14) if _rng.randf() < 0.6 else Color(2.2, 1.35, 0.4)})
	if hole and int(look["hole"]) >= 0:
		_hole(int(look["hole"]), pos, normal, float(look["hole_size"]) * _rng.randf_range(0.85, 1.2) * lerpf(1.0, force, 0.4))


var _floor_y := 0.0


## Höhe des Bodens unter dem Einschlag, einmal je Einschlag gesucht: Splitter bleiben dort liegen.
func _floor(pos: Vector3, normal: Vector3, i: int) -> float:
	if i == 0:
		_floor_y = floor_below(get_world_3d(), pos + normal * 0.15, 6.0)
	return _floor_y


static func floor_below(world: World3D, from: Vector3, length: float) -> float:
	if world == null:
		return -1.0e6
	var hit := world.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - Vector3(0, length, 0), 1))
	return (hit["position"] as Vector3).y if not hit.is_empty() else -1.0e6


func _hole(col: int, pos: Vector3, normal: Vector3, size: float) -> void:
	var i: int = _next["hole"]
	_next["hole"] = (i + 1) % HOLES
	var side := normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT).normalized()
	var b := Basis(side, normal.cross(side).normalized(), normal)
	if col != 3:                              # Holz splittert längs, alles andere liegt beliebig gedreht
		b = b * Basis(Vector3.BACK, _rng.randf() * TAU)
	var mm: MultiMesh = _mm["hole"]
	mm.set_instance_transform(i, Transform3D(b.scaled_local(Vector3.ONE * size), pos + normal * (0.006 + 0.0002 * (i % 10))))
	mm.set_instance_color(i, Color.WHITE)
	mm.set_instance_custom_data(i, Color(col + 4 * (_rng.randi() % 2), 0, 0, 0))
	(get_node("Hole") as Node3D).visible = true
	stats["holes"] += 1


## Eine Hülse bleibt liegen (`red` = Schrot).
func casing(at: Transform3D, red: bool) -> void:
	var i: int = _next["casing"]
	_next["casing"] = (i + 1) % CASINGS
	var axis := at.basis.y
	axis.y = 0.0
	axis = axis.normalized() if axis.length() > 0.05 else Vector3.RIGHT
	var r := 0.021 if red else 0.0095
	var mm: MultiMesh = _mm["casing"]
	mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP.cross(axis), axis, Vector3.UP) .scaled_local(Vector3(r, 0.058 if red else 0.021, r)), at.origin + Vector3(0, r * 0.5, 0)))
	mm.set_instance_color(i, Color(0.62, 0.08, 0.06) if red else Color(0.85, 0.63, 0.27))
	(get_node("Casing") as Node3D).visible = true
	stats["casings"] += 1


func clear() -> void:
	for key: String in _mm:
		for i in (_mm[key] as MultiMesh).instance_count:
			(_mm[key] as MultiMesh).set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		if _items.has(key):
			(_items[key] as Array).fill(null)


func live() -> int:
	var n := 0
	for key: String in _items:
		for it in _items[key]:
			n += 1 if it != null else 0
	return n


func _process(delta: float) -> void:
	for key: String in _items:
		var list: Array = _items[key]
		var any := false
		for i in list.size():
			if list[i] == null:
				continue
			var it: Dictionary = list[i]
			it["t"] = float(it["t"]) + delta
			if float(it["t"]) >= float(it["life"]):
				list[i] = null
				(_mm[key] as MultiMesh).set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
				continue
			any = true
			_place(key, i, it)
		if not any:
			(get_node(key.capitalize()) as Node3D).visible = false


func _place(key: String, i: int, it: Dictionary) -> void:
	var t: float = it["t"]
	var u := t / float(it["life"])
	var mm: MultiMesh = _mm[key]
	var p: Vector3 = it["p"]
	var v: Vector3 = it["v"]
	match key:
		"puff":
			var drag := 4.5
			p += v * (1.0 - exp(-drag * t)) / drag + Vector3(0.12, 0.22, 0.05) * t * t
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * lerpf(it["s"], it["g"], 1.0 - pow(1.0 - u, 2.2))), p))
			var c: Color = it["color"]
			c.a *= minf(u * 9.0, 1.0) * pow(1.0 - u, 1.5)
			mm.set_instance_color(i, c)
		"chip":
			p += v * t - Vector3(0, 0.5 * GRAVITY * t * t, 0)
			var turn: float = float(it["spin"]) * t
			if p.y < float(it["floor"]) + 0.006:
				p.y = float(it["floor"]) + 0.006
				var fall := (v.y + sqrt(maxf(v.y * v.y + 2.0 * GRAVITY * maxf((it["p"] as Vector3).y - p.y, 0.0), 0.0))) / GRAVITY
				p.x = (it["p"] as Vector3).x + v.x * fall
				p.z = (it["p"] as Vector3).z + v.z * fall
				turn = float(it["spin"]) * fall
			var small := 1.0 - smoothstep(0.8, 1.0, u)
			mm.set_instance_transform(i, Transform3D(Basis(it["turn"], turn).scaled_local((it["size"] as Vector3) * maxf(small, 0.01)), p))
		"spark":
			var now := v - Vector3(0, GRAVITY * t, 0)
			p += v * t - Vector3(0, 0.5 * GRAVITY * t * t, 0)
			var d := now.normalized()
			var x := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized()
			mm.set_instance_transform(i, Transform3D(Basis(x * 0.01, x.cross(d) * 0.01, d * (0.03 + now.length() * 0.026 * (1.0 - u))), p))


func _ball() -> Vector3:
	return Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1))
