class_name LosesModels
extends RefCounted
## Bilder der losen Dinge (Auftrag 69): Ladenmodelle (`ShopModels`), Kleinleben (`FindsModels`) und ein paar eigene Drehkörper mit gemalter Textur
## (Ball, Tennisball, Ei, Farbdose, Geldbündel). Alle stehen mit dem Fuß auf y = 0.

const DIR := "res://assets/loses/"
static var _meshes := {}
static var _mats := {}


static var _ready_made := {}             # Name → fertiges Ladennetz (`null` = gibt es nicht)


## Ladenmodell, einmal geholt: `ShopModels` ist mit einer Sperre geschützt, und baut gerade ein Raum im Hintergrund, stünde das Spiel so lange.
static func shop_mesh(key: String) -> ArrayMesh:
	if not _ready_made.has(key):
		_ready_made[key] = ShopModels.dressed(key) if ShopModels.has(key) else null
	return _ready_made[key]


## Alle auf einmal, im Hintergrund: erst sammeln, dann das ganze Verzeichnis tauschen (der Hauptfaden liest es ohne Sperre).
static func warm_shop(keys: Array) -> void:
	ShopModels.warm()
	var all := {}
	for key: String in keys:
		all[key] = ShopModels.dressed(key) if ShopModels.has(key) else null
	_ready_made = all


## Bild zu `view` aus `ThrowList.ITEMS`; `variant` wählt die Farbe (Farbdose).
static func create(view: String, variant := 0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Bild"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var what := view.get_slice(":", 0)
	var key := view.get_slice(":", 1)
	match what:
		"laden":
			if shop_mesh(key) != null:
				mi.mesh = shop_mesh(key)
		"fund":
			var fm: GDScript = load("res://scripts/finds/finds_models.gd")
			fm.call("load_all")
			mi.mesh = fm.call("mesh_of", key)
		"lose":
			mi.mesh = _own(key)
			mi.material_override = _material(key, variant)
	return mi


static func paint_color(variant: int) -> Color:
	return ThrowList.PAINTS[posmod(variant, ThrowList.PAINTS.size())]


static func _own(key: String) -> Mesh:
	if _meshes.has(key):
		return _meshes[key]
	var m: Mesh
	match key:
		"ball":
			m = _ball(0.11, 1.0, 32, 20)
		"tennisball":
			m = _ball(0.033, 1.0, 20, 12)
		"ei":
			m = _ball(0.0225, 1.28, 18, 12)
		"geld":
			m = BoxMesh.new()
			(m as BoxMesh).size = Vector3(0.132, 0.024, 0.071)
		"flieger":
			m = _plane()
		"farbdose":
			m = _lathe([[0.0, 0.003], [0.046, 0.003], [0.049, 0.0], [0.0515, 0.003], [0.0495, 0.007], [0.0495, 0.106], [0.0515, 0.11], [0.0505, 0.115], [0.047, 0.115], [0.046, 0.109], [0.040, 0.1085], [0.0, 0.1095]], 28)
		_:
			m = _lathe([[0.0, 0.003], [0.046, 0.003], [0.049, 0.0], [0.0515, 0.003], [0.0495, 0.007], [0.0495, 0.106], [0.0515, 0.11], [0.0505, 0.115], [0.0475, 0.114], [0.0475, 0.02], [0.0, 0.018]], 28)
	_meshes[key] = m
	return m


## Kugel (oder Ei: oben gestreckt) auf y = 0 mit Zylinderkarte.
static func _ball(r: float, tall: float, seg: int, rings: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in rings + 1:
		var lat := PI * 0.5 - PI * j / rings
		for i in seg + 1:
			var lon := TAU * i / seg
			var d := Vector3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon))
			st.set_uv(Vector2(float(i) / seg, float(j) / rings))
			st.set_normal(d)
			st.set_tangent(Plane(cos(lon), 0, -sin(lon), 1.0))
			st.add_vertex(Vector3(d.x * r, r + d.y * r * (tall if d.y > 0.0 else 1.0), d.z * r))
	_stitch(st, seg, rings)
	return st.commit()


static func _stitch(st: SurfaceTool, seg: int, rings: int) -> void:
	for j in rings:
		for i in seg:
			var a := j * (seg + 1) + i
			var b := a + seg + 1
			for k: int in [a, a + 1, b, a + 1, b + 1, b]:
				st.add_index(k)


## Ein einzelnes Blatt aus dem Papierbogen, fürs Halten in einer Hand (Papierart aus `LosesBalance.PAPER`).
static func sheet(kind: String, cell := -1) -> MeshInstance3D:
	var row: Dictionary = LosesBalance.PAPER[kind]
	var c := cell if cell >= 0 else int((row["front"] as Array)[0])
	var mi := MeshInstance3D.new()
	var size: Vector2 = row["size"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array = []
	for k: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
		pts.append([Vector3(k.x * size.x, k.x * k.x * 0.03, k.y * size.y), Vector2((c % 8 + 0.5 + k.x * 0.96) / 8.0, (floorf(c / 8.0) + 0.5 + k.y * 0.96) / 4.0)])
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.set_normal(Vector3.UP)
		st.set_uv(pts[i][1])
		st.add_vertex(pts[i][0])
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = _material("flieger", 0)
	return mi


## Papierflieger: zwei gefaltete Flügel und der Kiel, Nase nach −Z, beidseitig gezeichnet.
static func _plane() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nose := Vector3(0, 0.026, -0.105)
	for s: float in [-1.0, 1.0]:
		var root_a := Vector3(0.002 * s, 0.03, -0.085)
		var root_b := Vector3(0.004 * s, 0.03, 0.1)
		var tip := Vector3(0.062 * s, 0.042, 0.1)
		var fold := Vector3(0.03 * s, 0.037, 0.02)
		for tri: Array in [[nose, root_b, tip], [nose, tip, fold], [nose, Vector3(0, 0, 0.085), root_b], [root_a, Vector3(0, 0, 0.085), nose]]:
			var n := ((tri[1] - tri[0]) as Vector3).cross(tri[2] - tri[0]).normalized()
			if n.y < 0.0:
				n = -n
			for p: Vector3 in tri:
				st.set_uv(Vector2(0.0125 + (p.x + 0.07) * 0.75, 0.01 + (p.z + 0.11) * 1.0))
				st.set_normal(n)
				st.add_vertex(p)
	return st.commit()


## Drehkörper aus Punkten [Radius, Höhe] von unten Mitte bis oben Mitte; Kanten über 40° bleiben hart.
static func _lathe(points: Array, seg: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 0
	for p in points.size() - 1:
		var a := Vector2(points[p][0], points[p][1])
		var b := Vector2(points[p + 1][0], points[p + 1][1])
		var across := Vector2(b.y - a.y, -(b.x - a.x)).normalized()
		for i in seg + 1:
			var lon := TAU * i / seg
			var out := Vector3(sin(lon), 0, cos(lon))
			var side := absf(a.x - b.x) < 0.0005 and b.y - a.y > 0.05
			for q: Vector2 in [a, b]:
				st.set_uv(Vector2(float(i) / seg, 1.0 - (q.y - a.y) / (b.y - a.y)) if side else Vector2(0.02, 0.02))
				st.set_color(Color(1, 1, 1) if side else Color(0, 0, 0))
				st.set_normal(out * across.x + Vector3.UP * across.y)
				st.add_vertex(out * q.x + Vector3.UP * q.y)
		for i in seg:
			var k := n + i * 2
			for v: int in [k, k + 1, k + 2, k + 2, k + 1, k + 3]:
				st.add_index(v)
		n += (seg + 1) * 2
	return st.commit()


static func _material(key: String, variant: int) -> Material:
	var id := "%s%d" % [key, variant if key.begins_with("farbdose") else 0]
	if _mats.has(id):
		return _mats[id]
	var out: Material
	if key.begins_with("farbdose"):
		var s := ShaderMaterial.new()
		s.shader = preload("res://shaders/loses_dose.gdshader")
		s.set_shader_parameter("banderole", load(DIR + "dose.png"))
		s.set_shader_parameter("lack", paint_color(variant))
		s.set_shader_parameter("leer", 1.0 if key.ends_with("leer") else 0.0)
		out = s
	else:
		var m := StandardMaterial3D.new()
		m.roughness = 0.55
		match key:
			"ball":
				m.albedo_texture = load(DIR + "ball.png")
				m.normal_enabled = true
				m.normal_texture = load(DIR + "ball_n.png")
				m.normal_scale = 0.7
				m.roughness = 0.42
			"tennisball":
				m.albedo_color = Color(0.66, 0.78, 0.12)
				m.roughness = 0.95
				m.rim_enabled = true
				m.rim = 0.5
			"ei":
				m.albedo_color = Color(0.83, 0.65, 0.48)
				m.roughness = 0.5
			"flieger":
				m.albedo_texture = load(DIR + "papier.png")
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
				m.roughness = 0.9
			"geld":
				m.albedo_texture = load(DIR + "papier.png")
				m.uv1_scale = Vector3(3.0 / 8.0, 2.0 / 4.0, 1)
				m.uv1_offset = Vector3(1.0 / 8.0, 3.0 / 4.0, 0)
				m.roughness = 0.9
		out = m
	_mats[id] = out
	return out
