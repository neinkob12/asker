extends Node3D
## Leben auf dem Rhein (Auftrag 67, docs/details.md, „Rhein“): Containerschiff und Ausflugsschiff neben dem Frachter der Welt, jedes mit
## Positionslichtern und Kielwasser, dazu Nebelbänke am frühen Morgen und bei Nebelwetter. Ein neues Schiff ist eine Zeile in `SHIPS`.

const LEVEL := -2.4                      # Wasserspiegel (WorldBounds.WATER_LEVEL)
const FAR := 420.0                       # weiter weg wird nicht gerechnet
## side: Versatz quer zur Bahn des Frachters (m, + = weg von der Stadt), up: gegen den Strom, start: Anteil des Wegs beim Laden
const SHIPS := [
	{"name": "container", "side": -48.0, "speed": 2.3, "up": true, "start": 0.42, "size": Vector3(10.5, 2.6, 92.0), "hull": Color(0.05, 0.10, 0.17), "load": "boxes"},
	{"name": "ausflug", "side": -86.0, "speed": 4.2, "up": false, "start": 0.30, "size": Vector3(9.0, 1.5, 56.0), "hull": Color(0.72, 0.72, 0.70), "load": "decks"},
]
const BOX_COLORS := [Color(0.42, 0.09, 0.06), Color(0.06, 0.16, 0.30), Color(0.10, 0.26, 0.15), Color(0.55, 0.36, 0.08), Color(0.42, 0.42, 0.42), Color(0.36, 0.14, 0.05)]
const BANKS := 54                        # Nebelbänke
const MIST_HOURS := Vector4(3.5, 6.0, 7.5, 10.0)      # kommt, voll, voll bis, weg

var stats := {"ships": 0, "mist": 0.0}
var _sys: DetailsSystem
var _ships: Array = []                   # {node, from, to, len, s, speed}
var _mist: MultiMeshInstance3D
var _mist_mat: ShaderMaterial
var _fog := 0.0
var _wait := 0.0


func setup(sys: DetailsSystem) -> void:
	_sys = sys
	var world: Node = sys.game.get("world")
	var place: Dictionary = world.get("placement") if world != null and world.get("placement") is Dictionary else {}
	var way: Array = place.get("barge", [])
	var barge := world.find_child("frachter", true, false) as Node3D if world != null else null
	if way.size() < 2 or barge == null:
		return
	var run := Vector3(way[0], 0.0, way[1])
	var dir := run.normalized()
	var box := (barge as MeshInstance3D).mesh.get_aabb()
	var from := barge.global_position + box.get_center()
	from.y = LEVEL
	# Anfang der Bahn: der Frachter ist beim Laden schon 45 Prozent weit (WorldBuilder._sail)
	from -= run * 0.45
	_wake(barge, dir, Vector3(9.0, 2.0, maxf(box.size.x, box.size.z)), 3.2, box.get_center())
	var out := Vector3(-dir.z, 0.0, dir.x)
	if out.x < 0.0:
		out = -out
	for k: Dictionary in SHIPS:
		var ship := _build(k)
		add_child(ship)
		var a: Vector3 = from + out * float(k["side"])
		var b := a + run
		if k["up"]:
			var t := a
			a = b
			b = t
		ship.global_transform = Transform3D(Basis.looking_at((b - a).normalized(), Vector3.UP), a.lerp(b, k["start"]))
		_ships.append({"node": ship, "from": a, "to": b, "len": a.distance_to(b), "s": a.distance_to(b) * float(k["start"]), "speed": float(k["speed"])})
		_wake(ship, (b - a).normalized(), k["size"], float(k["speed"]), Vector3.ZERO)
	stats["ships"] = _ships.size() + 1
	_make_mist(from, run, out)
	Events.on("weather_changed", _on_weather)


func _exit_tree() -> void:
	Events.off("weather_changed", _on_weather)


func _on_weather(d: Dictionary) -> void:
	_fog = clampf(float(d.get("fog", 0.0)), 0.0, 1.0)


## Kielwasser als Kind des Schiffs; `mid` ist die Mitte des Rumpfs im Raum des Knotens.
func _wake(ship: Node3D, dir: Vector3, size: Vector3, speed: float, mid: Vector3) -> void:
	var length := 26.0 + speed * 22.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 13:
		var k := i / 12.0
		var w := size.x * 0.55 + k * length * 0.20
		for e: float in [-1.0, 1.0]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(e, k))
			st.add_vertex(Vector3(w * e, 0, size.z * 0.42 + k * length))
	for i in 12:
		var o := i * 2
		for q: int in [o, o + 1, o + 3, o, o + 3, o + 2]:
			st.add_index(q)
	var mi := MeshInstance3D.new()
	mi.name = "Kielwasser"
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/kielwasser.gdshader")
	mat.set_shader_parameter("tempo", speed)
	mat.set_shader_parameter("breite", size.x * 0.5)
	mi.material_override = mat
	mi.visibility_range_end = 600.0
	ship.add_child(mi)
	mi.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), Vector3.ZERO)
	var at := ship.global_transform * mid
	mi.global_position = Vector3(at.x, LEVEL + 0.05, at.z)


# ---------------------------------------------------------------------------------------------------------------- Schiffe bauen

## Rumpf und Aufbauten aus Flächen, vorn ist −z, y = 0 der Wasserspiegel.
func _build(k: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Schiff_" + String(k["name"])
	var size: Vector3 = k["size"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var glow := SurfaceTool.new()
	glow.begin(Mesh.PRIMITIVE_TRIANGLES)
	_hull(st, size, k["hull"])
	var white := Color(0.66, 0.66, 0.63)
	var dark := Color(0.03, 0.035, 0.04)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(k["name"])
	var hz := size.z * 0.5
	if k["load"] == "boxes":
		# Ladung: Containerreihen, zwei bis drei hoch, mit Lücken
		var z := -hz + 13.0
		while z < hz - 19.0:
			for row in 3:
				var high := rng.randi_range(1, 3)
				for y in high:
					var c: Color = BOX_COLORS[rng.randi() % BOX_COLORS.size()]
					_box(st, Vector3((row - 1) * 2.62, size.y * 0.75 + 1.3 + y * 2.62, z), Vector3(2.44, 2.59, 6.05), c * rng.randf_range(0.8, 1.1))
			z += 6.5
		_box(st, Vector3(0, size.y + 1.2, hz - 9.0), Vector3(size.x * 0.78, 2.6, 11.0), white)
		_box(st, Vector3(0, size.y + 4.4, hz - 11.5), Vector3(size.x * 0.62, 3.6, 4.6), white)
		_box(st, Vector3(0, size.y + 5.1, hz - 11.5), Vector3(size.x * 0.64, 1.1, 4.7), dark)
		_box(st, Vector3(0, size.y + 6.3, hz - 11.5), Vector3(size.x * 0.70, 0.18, 5.4), white * 0.85)
		_box(st, Vector3(0, size.y + 8.0, hz - 10.5), Vector3(0.14, 3.4, 0.14), white)
		_box(st, Vector3(0, size.y + 8.8, hz - 10.5), Vector3(2.6, 0.12, 0.2), white)
		for i in 4:
			_box(glow, Vector3(size.x * 0.392, size.y + 1.5, hz - 13.0 + i * 2.6), Vector3(0.05, 0.6, 0.9), Color(1.0, 0.72, 0.36))
			_box(glow, Vector3(-size.x * 0.392, size.y + 1.5, hz - 13.0 + i * 2.6), Vector3(0.05, 0.6, 0.9), Color(1.0, 0.72, 0.36))
	else:
		# zwei Decks mit Fensterband, Sonnendeck mit Geländer und Steuerhaus
		for d in 2:
			var l := size.z * (0.80 - 0.10 * d)
			var y := size.y + 1.25 + d * 2.6
			_box(st, Vector3(0, y, 1.5 + d), Vector3(size.x * (0.9 - 0.06 * d), 2.4, l), white)
			_box(st, Vector3(0, y + 1.27, 1.5 + d), Vector3(size.x * (0.94 - 0.06 * d), 0.14, l + 0.8), Color(0.46, 0.05, 0.05))
			var n := int(l / 2.0)
			for i in n:
				for e: float in [-1.0, 1.0]:
					_box(glow, Vector3(e * size.x * (0.9 - 0.06 * d) * 0.5, y + 0.15, 1.5 + d - l * 0.5 + (i + 0.5) * l / n), Vector3(0.05, 1.15, l / n - 0.35), Color(1.0, 0.70, 0.36) * (1.0 if rng.randf() < 0.8 else 0.12))
		var top := size.y + 1.25 + 2.6 + 1.34
		for e: float in [-1.0, 1.0]:
			_box(st, Vector3(e * size.x * 0.40, top + 1.0, 4.0), Vector3(0.05, 0.05, size.z * 0.6), white)
			for i in 15:
				_box(st, Vector3(e * size.x * 0.40, top + 0.5, 4.0 - size.z * 0.3 + i * size.z * 0.6 / 14.0), Vector3(0.05, 1.0, 0.05), white)
		_box(st, Vector3(0, top + 1.0, -size.z * 0.27), Vector3(3.6, 2.0, 3.4), white)
		_box(st, Vector3(0, top + 1.25, -size.z * 0.27), Vector3(3.66, 0.9, 3.46), dark)
	# Positionslichter: rechts grün, links rot, Topp und Heck weiß
	var bow := -hz + 9.0
	_box(glow, Vector3(size.x * 0.46, size.y + 1.0, bow), Vector3(0.25, 0.25, 0.4), Color(0.05, 1.0, 0.25) * 2.0)
	_box(glow, Vector3(-size.x * 0.46, size.y + 1.0, bow), Vector3(0.25, 0.25, 0.4), Color(1.0, 0.06, 0.04) * 2.0)
	_box(st, Vector3(0, size.y + 2.8, bow), Vector3(0.12, 5.6, 0.12), white)
	_box(glow, Vector3(0, size.y + 5.7, bow), Vector3(0.28, 0.28, 0.28), Color(1.0, 0.95, 0.85) * 2.0)
	_box(glow, Vector3(0, size.y + 1.0, hz - 0.8), Vector3(0.28, 0.28, 0.28), Color(1.0, 0.95, 0.85) * 2.0)
	var src := StandardMaterial3D.new()
	src.vertex_color_use_as_albedo = true
	src.roughness = 0.8
	var body := MeshInstance3D.new()
	body.mesh = st.commit()
	body.material_override = Mats.flat_from(src)
	root.add_child(body)
	var li := MeshInstance3D.new()
	li.mesh = glow.commit()
	var lm := ShaderMaterial.new()
	lm.shader = preload("res://shaders/schiffslicht.gdshader")
	li.material_override = lm
	li.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(li)
	return root


## Rumpf: Spanten von vorn nach hinten, der Bug läuft spitz zu und steigt an, das Heck ist rund.
func _hull(st: SurfaceTool, size: Vector3, col: Color) -> void:
	var rings: Array = []
	var n := 14
	for i in n + 1:
		var u := float(i) / n
		var z := (u - 0.5) * size.z
		var front := clampf(u * size.z / 14.0, 0.0, 1.0)
		var back := clampf((1.0 - u) * size.z / 6.0, 0.0, 1.0)
		var w := size.x * 0.5 * sin(front * PI * 0.5) * (0.72 + 0.28 * sin(back * PI * 0.5))
		var h := size.y + 0.9 * pow(1.0 - front, 2.0)
		rings.append([Vector3(-w * 0.82, -0.6, z), Vector3(-w, h * 0.55, z), Vector3(-w, h, z), Vector3(w, h, z), Vector3(w, h * 0.55, z), Vector3(w * 0.82, -0.6, z)])
	for i in n:
		for q in 5:
			var c := Color(0.16, 0.15, 0.14) if q == 2 else (Color(0.20, 0.03, 0.03) if q in [0, 4] else col)
			_quad(st, rings[i][q], rings[i][q + 1], rings[i + 1][q + 1], rings[i + 1][q], c)
	for q in [1, 2, 3, 4]:
		_tri(st, rings[n][0], rings[n][q], rings[n][q + 1], col)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var nrm := (c - a).cross(b - a).normalized()
	for p: Vector3 in [a, b, c]:
		st.set_normal(nrm)
		st.set_color(col)
		st.add_vertex(p)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_tri(st, a, b, c, col)
	_tri(st, a, c, d, col)


static func _box(st: SurfaceTool, at: Vector3, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	for ax in 3:
		for sg: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = sg
			var u := Vector3.ZERO
			u[(ax + 1) % 3] = 1.0
			var v := n.cross(u)
			var m := at + n * h
			_quad(st, m - u * h - v * h, m - u * h + v * h, m + u * h + v * h, m + u * h - v * h, col)


# ---------------------------------------------------------------------------------------------------------------- Nebel

func _make_mist(from: Vector3, run: Vector3, out: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 676
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	mm.mesh = q
	mm.instance_count = BANKS
	for i in BANKS:
		var at := from + run * lerpf(0.12, 0.72, (i + rng.randf()) / BANKS) + out * rng.randf_range(-165.0, 30.0)
		var size := Vector3(rng.randf_range(34.0, 62.0), rng.randf_range(5.0, 9.5), 1.0)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(size), Vector3(at.x, LEVEL + size.y * 0.32, at.z)))
	_mist_mat = ShaderMaterial.new()
	_mist_mat.shader = preload("res://shaders/nebelbank.gdshader")
	_mist = MultiMeshInstance3D.new()
	_mist.multimesh = mm
	_mist.material_override = _mist_mat
	_mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mist.visible = false
	add_child(_mist)


static func mist_at(hour: float, fog: float) -> float:
	var h := MIST_HOURS
	var morning := smoothstep(h.x, h.y, hour) * (1.0 - smoothstep(h.z, h.w, hour))
	return clampf(maxf(morning * 0.55, fog * 0.8), 0.0, 0.85)


func tick(delta: float) -> void:
	for s: Dictionary in _ships:
		s["s"] = fposmod(float(s["s"]) + float(s["speed"]) * delta, float(s["len"]))
		(s["node"] as Node3D).global_position = (s["from"] as Vector3).lerp(s["to"], float(s["s"]) / float(s["len"]))
	_wait -= delta
	if _wait > 0.0 or _mist == null:
		return
	_wait = 0.5
	var dn: DayNight = _sys.game.get("day_night")
	var m := mist_at(dn.hour, _fog) if dn != null and DetailsSystem.level() < 3 else 0.0
	if absf(m - float(stats["mist"])) > 0.004:
		stats["mist"] = m
		_mist_mat.set_shader_parameter("dichte", m)
		_mist.visible = m > 0.01


func clear() -> void:
	_wait = 0.0
