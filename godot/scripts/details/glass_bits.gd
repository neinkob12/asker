class_name GlassBits
extends Node3D
## Scherben einer Scheibe (Auftrag 67): große Stücke lösen sich von oben nach unten, kippen heraus und zerspringen am Boden; dort bleibt ein
## Teppich aus Splittern liegen. Die fallenden Stücke teilen sich ein MultiMesh je Scheibe, das nach einer Sekunde weg ist.

const B := preload("res://scripts/details/glass_balance.gd")

static var _mat: StandardMaterial3D

var _mm: MultiMeshInstance3D
var _fall: Array = []                    # {p, v, spin, axis, rot, wait, size}
var _t := 0.0
var _floor := 0.0
var _basis := Basis.IDENTITY


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.albedo_color = Color(0.72, 0.84, 0.82, 0.5)
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.roughness = 0.08
		_mat.metallic_specular = 0.9
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat.vertex_color_use_as_albedo = true
	return _mat


## `at` Mitte des herausgefallenen Felds, `yaw` Richtung nach außen, `half` halbe Größe, `push` Stoß (m/s, Welt), `flying` false = nur liegende Scherben.
func setup(at: Vector3, yaw: float, half: Vector2, floor_y: float, push: Vector3, seed_value: int, flying: bool) -> void:
	_floor = floor_y
	_basis = Basis(Vector3.UP, yaw)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var carpet := MeshInstance3D.new()
	carpet.mesh = _carpet(half.x, clampf(at.y - floor_y, 0.6, 9.0), rng)
	carpet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	carpet.visibility_range_end = 40.0
	add_child(carpet)
	carpet.global_transform = Transform3D(_basis, Vector3(at.x, floor_y + 0.006, at.z))
	if not flying:
		set_process(false)
		return
	carpet.visible = false
	carpet.name = "Teppich"
	_mm = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _shard()
	mm.instance_count = B.PIECES
	_mm.multimesh = mm
	_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mm.custom_aabb = AABB(Vector3(-6, -12, -6), Vector3(12, 16, 12))
	add_child(_mm)
	_mm.global_transform = Transform3D(Basis.IDENTITY, at)
	var cols := 5
	for i in B.PIECES:
		var u := (float(i % cols) + rng.randf_range(0.15, 0.85)) / cols * 2.0 - 1.0
		var row := floorf(float(i) / cols) / maxf(ceilf(float(B.PIECES) / cols) - 1.0, 1.0)
		var w := clampf(row + rng.randf_range(-0.1, 0.1), 0.0, 1.0) * 2.0 - 1.0
		var size := Vector2(half.x * 2.0 / cols, half.y * 0.42) * rng.randf_range(0.55, 1.25)
		_fall.append({"p": _basis * Vector3(u * half.x, w * half.y, 0.0), "v": push * rng.randf_range(0.3, 1.0) + _basis * Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(-0.3, 0.3), rng.randf_range(-0.2, 0.7)),
			"spin": rng.randf_range(-5.0, 5.0), "axis": (_basis * Vector3(1.0, rng.randf_range(-0.4, 0.4), rng.randf_range(-0.4, 0.4))).normalized(),
			"rot": Basis(_basis.z, rng.randf() * TAU) * _basis, "wait": rng.randf_range(0.0, 0.10) + (1.0 - row) * 0.05, "size": Vector3(size.x, size.y, 1.0)})
	_draw_pieces()


func _process(delta: float) -> void:
	_t += delta
	var alive := false
	for f: Dictionary in _fall:
		if _t < float(f["wait"]):
			alive = true
			continue
		if float(f["wait"]) < 0.0:
			continue
		var v: Vector3 = f["v"]
		v.y -= 9.8 * delta
		f["v"] = v
		f["p"] += v * delta
		f["rot"] = Basis(f["axis"], float(f["spin"]) * delta) * (f["rot"] as Basis)
		if _mm.global_position.y + (f["p"] as Vector3).y < _floor + 0.04:
			f["wait"] = -1.0
			var c := get_node_or_null("Teppich") as Node3D
			if c != null and not c.visible:
				c.visible = true
		else:
			alive = true
	_draw_pieces()
	if not alive or _t > 3.0:
		_mm.queue_free()
		_mm = null
		_fall.clear()
		(get_node("Teppich") as Node3D).visible = true
		set_process(false)


func _draw_pieces() -> void:
	for i in _fall.size():
		var f: Dictionary = _fall[i]
		var gone := float(f["wait"]) < 0.0
		_mm.multimesh.set_instance_transform(i, Transform3D((f["rot"] as Basis).scaled_local(Vector3.ZERO if gone else f["size"]), f["p"]))


static func _shard() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector2] = [Vector2(-0.5, -0.38), Vector2(0.12, -0.55), Vector2(0.52, 0.05), Vector2(0.1, 0.5), Vector2(-0.42, 0.24)]
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		for p: Vector2 in [Vector2.ZERO, a, b]:
			st.set_normal(Vector3(0, 0, 1))
			st.set_color(Color(1, 1, 1, 0.55 if p == Vector2.ZERO else 1.0))
			st.add_vertex(Vector3(p.x, p.y, 0.0))
	st.set_material(material())
	return st.commit()


## Splitter am Boden: viele kleine, wenige große, dicht unter dem Fenster und dünner zur Straße hin; jeder liegt etwas schief, damit manche glitzern.
static func _carpet(half_w: float, height: float, rng: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var reach := 0.7 + height * 0.35
	for i in B.LYING:
		var big := i < 9
		var s := rng.randf_range(0.07, 0.17) if big else rng.randf_range(0.012, 0.05)
		var at := Vector3(rng.randf_range(-1.1, 1.1) * half_w, 0.0, absf(rng.randfn(0.0, 0.42)) * reach + 0.05)
		var tilt := Vector3(rng.randf_range(-0.16, 0.16), 1.0, rng.randf_range(-0.16, 0.16)).normalized()
		var side := tilt.cross(Vector3(cos(i * 2.4), 0, sin(i * 2.4))).normalized()
		var fwd := side.cross(tilt)
		var shine := rng.randf_range(0.75, 1.25)
		var ring: Array[Vector3] = []
		var n := 4 if big else 3
		for k in n:
			var a := TAU * (k + rng.randf_range(-0.28, 0.28)) / n
			ring.append(at + (side * cos(a) + fwd * sin(a)) * s * rng.randf_range(0.6, 1.0) + Vector3(0, s * 0.16, 0))
		for k in range(1, n - 1):
			for p: Vector3 in [ring[0], ring[k], ring[k + 1]]:
				st.set_normal(tilt)
				st.set_color(Color(shine, shine, shine, 1.2))
				st.add_vertex(p)
	st.set_material(material())
	return st.commit()
