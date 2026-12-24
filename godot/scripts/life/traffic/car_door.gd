class_name CarDoor
extends Node3D
## Hintere rechte Tür eines Verkehrsautos zum Aufschwingen (Auftrag 66, Fahrdienste). Die Automodelle sind aus einem Stück; das Türblatt
## wird deshalb aus der Flanke der Karosserie herausgeschnitten (`_cut`, je Modell einmal), an der Vorderkante angeschlagen und schwingt nach
## außen. Wo es saß, liegt ein dunkler Ausschnitt auf dem Blech. Gibt es nur, solange jemand ein- oder aussteigt.

const OPEN := deg_to_rad(62.0)
const TIME := 0.45                       # s zum Öffnen oder Schließen
const LENGTH := 0.84                     # m, Länge des Blatts
const SILL := 0.34                       # Höhe der Schwelle (m)

static var _cache: Dictionary = {}
static var _dark: StandardMaterial3D
static var _pane: StandardMaterial3D

var open := 0.0                          # 0 zu .. 1 offen
var target := 0.0
var _hinge: Node3D


## Lage der Tür im Wagen: x außen am Blech, z von `z0` (Scharnier) bis `z1`.
static func span(model: String) -> Dictionary:
	return _of(model)


func setup(model: String, paint: Material) -> void:
	var d := _of(model)
	if _dark == null:
		_dark = StandardMaterial3D.new()
		_dark.albedo_color = Color(0.028, 0.028, 0.032)
		_dark.roughness = 0.95
		_dark.cull_mode = BaseMaterial3D.CULL_DISABLED
		_pane = StandardMaterial3D.new()
		_pane.albedo_color = Color(0.05, 0.06, 0.07)
		_pane.roughness = 0.12
	var hole := MeshInstance3D.new()
	hole.mesh = d["hole"]
	hole.material_override = _dark
	hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(hole)
	_hinge = Node3D.new()
	_hinge.position = d["hinge"]
	add_child(_hinge)
	var leaf := MeshInstance3D.new()
	leaf.mesh = d["leaf"]
	leaf.position = -(d["hinge"] as Vector3) + Vector3(0.012, 0, 0)
	for s in leaf.mesh.get_surface_count():
		match leaf.mesh.surface_get_name(s):
			"paint": leaf.set_surface_override_material(s, paint)
			"glass": leaf.set_surface_override_material(s, _pane)
			"inside": leaf.set_surface_override_material(s, _dark)
	_hinge.add_child(leaf)
	_pose()


func _process(delta: float) -> void:
	if open == target:
		return
	open = move_toward(open, target, delta / TIME)
	_pose()


func _pose() -> void:
	_hinge.rotation.y = smoothstep(0.0, 1.0, open) * OPEN
	visible = open > 0.0


static func _of(model: String) -> Dictionary:
	if _cache.has(model):
		return _cache[model]
	var info := CarModels.parts(model)
	var z1 := 0.95
	for w: Dictionary in info["wheels"]:
		if String(w["id"]) == "rr" or (not bool(w["left"]) and not bool(w["steer"])):
			z1 = (w["pos"] as Vector3).z - float(w["radius"]) * 0.2
	var z0 := z1 - LENGTH
	var body: ArrayMesh = info["body"]
	var top := (info["aabb"] as AABB).end.y * 0.93
	var leaf := ArrayMesh.new()
	var all := SurfaceTool.new()                # Blatt von innen und der Ausschnitt: dieselbe Form
	all.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hinge_x := 0.0
	var n_all := 0
	for s in body.get_surface_count():
		var part := body.surface_get_name(s)
		var is_paint := CarModels.is_paint(body.surface_get_material(s)) and part != "glass"
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := 0
		for poly: Array in _cut(body.surface_get_arrays(s), z0, z1, SILL, top):
			for k in range(1, poly.size() - 1):
				for c: Array in [poly[0], poly[k], poly[k + 1]]:
					st.set_normal(c[1])
					st.set_color(c[2])
					st.add_vertex(c[0])
					all.set_normal(Vector3.RIGHT)
					all.add_vertex(c[0])
					hinge_x = maxf(hinge_x, (c[0] as Vector3).x)
				n += 1
		n_all += n
		if n == 0:
			continue
		st.commit(leaf)
		leaf.surface_set_name(leaf.get_surface_count() - 1, "paint" if is_paint else ("glass" if part == "glass" else "inside"))
	if n_all > 0:
		var arr := all.commit_to_arrays()
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var out := vs.duplicate()
		for i in vs.size():
			out[i].x += 0.005
		arr[Mesh.ARRAY_VERTEX] = out
		var hole := ArrayMesh.new()
		hole.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		for i in vs.size():
			out[i].x = vs[i].x - 0.045
		arr[Mesh.ARRAY_VERTEX] = out
		leaf.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		leaf.surface_set_name(leaf.get_surface_count() - 1, "inside")
		_cache[model] = {"leaf": leaf, "hole": hole, "hinge": Vector3(hinge_x - 0.02, 0, z0), "z0": z0, "z1": z1, "x": hinge_x}
	else:
		_cache[model] = {"leaf": leaf, "hole": ArrayMesh.new(), "hinge": Vector3(0.9, 0, z0), "z0": z0, "z1": z1, "x": 0.9}
	return _cache[model]


## Dreiecke der rechten Außenhaut, auf den Kasten der Tür zugeschnitten: Vielecke aus [Ort, Normale, Farbe].
static func _cut(arr: Array, z0: float, z1: float, y0: float, y1: float) -> Array:
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR] if arr[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var out: Array = []
	var n := idx.size() if not idx.is_empty() else vs.size()
	for k in range(0, n, 3):
		var poly: Array = []
		var mean := Vector3.ZERO
		for j in 3:
			var i := idx[k + j] if not idx.is_empty() else k + j
			mean += ns[i]
			poly.append([vs[i], ns[i], cs[i] if not cs.is_empty() else Color.WHITE])
		if mean.normalized().x < 0.35 or minf(minf((poly[0][0] as Vector3).x, (poly[1][0] as Vector3).x), (poly[2][0] as Vector3).x) < 0.4:
			continue
		poly = _clip(poly, 2, z0, 1.0)
		poly = _clip(poly, 2, z1, -1.0)
		poly = _clip(poly, 1, y0, 1.0)
		poly = _clip(poly, 1, y1, -1.0)
		if poly.size() >= 3:
			out.append(poly)
	return out


static func _clip(poly: Array, axis: int, at: float, side: float) -> Array:
	var out: Array = []
	for i in poly.size():
		var a: Array = poly[i]
		var b: Array = poly[(i + 1) % poly.size()]
		var da := ((a[0] as Vector3)[axis] - at) * side
		var db := ((b[0] as Vector3)[axis] - at) * side
		if da >= 0.0:
			out.append(a)
		if (da >= 0.0) != (db >= 0.0):
			var t := da / (da - db)
			out.append([(a[0] as Vector3).lerp(b[0], t), (a[1] as Vector3).lerp(b[1], t), (a[2] as Color).lerp(b[2], t)])
	return out
