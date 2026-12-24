extends Node3D
## Himmel über der Stadt (Auftrag 69, docs/betrieb.md): Flugzeuge mit Kondensstreifen (nachts nur Lichter), Gänse im Keil, Stare in der Dämmerung, ein ferner
## Hubschrauber, an ruhigen Abenden ein Heißluftballon. Alles hängt am Betrachter, nicht an der Straße: Wer weit weg ist, verschiebt sich beim Gehen nicht.

const B := preload("res://scripts/betrieb/betrieb_balance.gd")
const SKY := preload("res://shaders/betrieb_himmel.gdshader")
const GLOW := preload("res://shaders/betrieb_schein.gdshader")
const PLANE_FAR := 620.0
const PLANE_LEN := 9.0                   # so groß wirkt ein Verkehrsflugzeug in drei Kilometern Höhe
const TRAIL := 330.0

var sys: BetriebSystem
var stats := {}
var things: Array = []                   # {kind, node, t, …}
var _wait := {}
var _meshes := {}
var _glow_mats := {}
var _look := 0.0


func setup(s: BetriebSystem) -> void:
	sys = s
	for k: String in B.SKY:
		stats[k] = 0
		_wait[k] = randf_range(5.0, float(B.SKY[k]["gap"].x))
	for f: String in ["flugzeug", "hubschrauber"]:
		sys.stream(f, true)


func _view() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	return cam.global_position if cam != null else sys.player_pos()


func tick(delta: float) -> void:
	var below := sys.player_pos().y < -3.0
	visible = not below
	if below:
		return
	var rain := float(sys.game.day_night.weather.get("rain", 0.0))
	for k: String in B.SKY:
		var d: Dictionary = B.SKY[k]
		var hours: Vector2 = d["hours"]
		if GameState.hour < hours.x or GameState.hour > hours.y or rain > float(d["rain"]):
			continue
		_wait[k] -= delta
		if _wait[k] <= 0.0:
			_wait[k] = randf_range((d["gap"] as Vector2).x, (d["gap"] as Vector2).y)
			if not things.any(func(q: Dictionary) -> bool: return q["kind"] == k):
				send(k)
	_look -= delta
	if _look <= 0.0:
		_look = 0.4
		_colors(rain)
	var eye := _view()
	for i in range(things.size() - 1, -1, -1):
		var th: Dictionary = things[i]
		th["t"] += delta
		if not bool(call("_fly_" + String(th["kind"]), th, eye, delta)):
			(th["node"] as Node).queue_free()
			things.remove_at(i)


# ------------------------------------------------------------------------------------------------------ Aussehen

func _mat(art: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SKY
	m.set_shader_parameter("art", art)
	return m


func _part(mesh: Mesh, mat: Material, root: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.ignore_occlusion_culling = true
	root.add_child(mi)
	return mi


func _lamp(tint: Color, size: float, at: Vector3, root: Node3D) -> MeshInstance3D:
	if not _glow_mats.has(tint):
		var m := ShaderMaterial.new()
		m.shader = GLOW
		m.set_shader_parameter("tint", tint)
		m.set_shader_parameter("power", 2.2)
		_glow_mats[tint] = m
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var mi := _part(q, _glow_mats[tint], root)
	mi.position = at
	return mi


## Farben nach Sonne und Nacht für alles, was gerade fliegt.
func _colors(rain: float) -> void:
	var dn: Node = sys.game.day_night
	var night: float = dn.night
	var sun: DirectionalLight3D = dn.sun
	var dir := sun.global_transform.basis.z if sun != null else Vector3.UP
	var low := clampf(1.0 - absf(dir.y) * 2.6, 0.0, 1.0) * (1.0 - night)
	var lit := Color(1.0, 0.98, 0.95).lerp(Color(1.0, 0.66, 0.42), low).lerp(Color(0.05, 0.06, 0.09), night)
	var dark := Color(0.46, 0.52, 0.6).lerp(Color(0.42, 0.3, 0.34), low).lerp(Color(0.02, 0.024, 0.04), night)
	for th: Dictionary in things:
		for m: ShaderMaterial in th["mats"]:
			var bird := int(m.get_shader_parameter("art")) == 2
			m.set_shader_parameter("farbe", lit * 0.35 if bird else lit)
			m.set_shader_parameter("schatten", dark * 0.3 if bird else dark)
			m.set_shader_parameter("sonne", dir)
			if int(m.get_shader_parameter("art")) == 1:
				m.set_shader_parameter("deckung", (1.0 - night * 0.93) * (1.0 - rain * 2.0) * float(th.get("trail", 1.0)))


## Drehkörper entlang −Z aus [z, Radius, y]-Ringen.
static func _lathe(st: SurfaceTool, rings: Array, seg := 12) -> void:
	for i in rings.size() - 1:
		for j in seg:
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var r: Vector3 = rings[i + c.x]
				var a := TAU * float(j + c.y) / float(seg)
				st.set_normal(Vector3(cos(a), sin(a), 0))
				st.set_uv(Vector2(float(j + c.y) / seg, float(i + c.x) / (rings.size() - 1)))
				st.add_vertex(Vector3(cos(a) * r.y, sin(a) * r.y + r.z, r.x))


static func _plate(st: SurfaceTool, pts: Array, n: Vector3) -> void:
	for k: int in [0, 1, 2, 0, 2, 3]:
		st.set_normal(n)
		st.add_vertex(pts[k])


func _plane_mesh() -> Mesh:
	if not _meshes.has("plane"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_lathe(st, [Vector3(-0.5, 0.004, -0.012), Vector3(-0.475, 0.03, -0.006), Vector3(-0.42, 0.048, 0), Vector3(-0.3, 0.052, 0), Vector3(0.2, 0.052, 0), Vector3(0.38, 0.03, 0.018), Vector3(0.5, 0.006, 0.034)], 14)
		for s: float in [-1.0, 1.0]:
			_plate(st, [Vector3(s * 0.03, -0.02, -0.14), Vector3(s * 0.47, 0.03, 0.1), Vector3(s * 0.47, 0.03, 0.14), Vector3(s * 0.03, -0.02, 0.06)], Vector3.DOWN)
			_plate(st, [Vector3(s * 0.02, 0.03, 0.36), Vector3(s * 0.18, 0.04, 0.46), Vector3(s * 0.18, 0.04, 0.49), Vector3(s * 0.02, 0.03, 0.46)], Vector3.DOWN)
			var eng: Array = []
			for r: Vector3 in [Vector3(-0.13, 0.018, -0.045), Vector3(-0.11, 0.026, -0.045), Vector3(-0.03, 0.016, -0.045)]:
				eng.append(r)
			var tmp := SurfaceTool.new()
			tmp.begin(Mesh.PRIMITIVE_TRIANGLES)
			_lathe(tmp, eng, 8)
			st.append_from(tmp.commit(), 0, Transform3D(Basis.IDENTITY, Vector3(s * 0.16, 0, 0)))
		_plate(st, [Vector3(0, 0.03, 0.34), Vector3(0, 0.2, 0.47), Vector3(0, 0.2, 0.52), Vector3(0, 0.03, 0.47)], Vector3.RIGHT)
		_meshes["plane"] = st.commit()
	return _meshes["plane"]


func _heli_mesh() -> Mesh:
	if not _meshes.has("heli"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_lathe(st, [Vector3(-2.6, 0.05, -0.35), Vector3(-2.3, 0.6, -0.2), Vector3(-1.4, 1.05, 0), Vector3(0.6, 1.1, 0), Vector3(1.8, 0.5, 0.45), Vector3(2.4, 0.26, 0.55), Vector3(6.4, 0.12, 0.7)], 12)
		_plate(st, [Vector3(0, 0.6, 6.0), Vector3(0, 1.9, 6.9), Vector3(0, 1.9, 7.3), Vector3(0, 0.2, 6.6)], Vector3.RIGHT)
		for s: float in [-1.0, 1.0]:
			_plate(st, [Vector3(s * 1.0, -1.5, -1.9), Vector3(s * 1.0, -1.4, -1.9), Vector3(s * 1.0, -1.4, 1.5), Vector3(s * 1.0, -1.5, 1.5)], Vector3.RIGHT)
			_plate(st, [Vector3(s * 0.6, -0.8, -0.6), Vector3(s * 1.0, -1.45, -0.6), Vector3(s * 1.0, -1.45, -0.5), Vector3(s * 0.6, -0.8, -0.5)], Vector3.RIGHT)
		_meshes["heli"] = st.commit()
	return _meshes["heli"]


func _bird_mesh() -> Mesh:
	if not _meshes.has("bird"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for tri: Array in [[Vector3(0, 0, -0.42), Vector3(0.07, 0, 0), Vector3(-0.07, 0, 0)], [Vector3(-0.07, 0, 0), Vector3(0.07, 0, 0), Vector3(0, 0, 0.32)],
				[Vector3(0.05, 0, -0.12), Vector3(0.45, 0, -0.16), Vector3(0.05, 0, 0.1)], [Vector3(0.45, 0, -0.16), Vector3(0.85, 0, 0.1), Vector3(0.05, 0, 0.1)],
				[Vector3(-0.05, 0, -0.12), Vector3(-0.05, 0, 0.1), Vector3(-0.45, 0, -0.16)], [Vector3(-0.45, 0, -0.16), Vector3(-0.05, 0, 0.1), Vector3(-0.85, 0, 0.1)]]:
			for v: Vector3 in tri:
				st.set_normal(Vector3.UP)
				st.add_vertex(v)
		_meshes["bird"] = st.commit()
	return _meshes["bird"]


func _balloon_mesh() -> Mesh:
	if not _meshes.has("balloon"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rings: Array = []
		for i in 19:
			var u := float(i) / 18.0
			var r := 8.4 * sin(PI * pow(u, 0.74)) if u > 0.0 else 0.0
			rings.append(Vector3(-u * 19.0, maxf(r, 1.6 * (1.0 - u) if u < 0.3 else 0.02), 0))
		_lathe(st, rings, 28)
		var m := st.commit()
		var st2 := SurfaceTool.new()
		st2.begin(Mesh.PRIMITIVE_TRIANGLES)
		st2.append_from(m, 0, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
		_meshes["balloon"] = st2.commit()
	return _meshes["balloon"]


func _flock(count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _bird_mesh()
	mm.instance_count = count
	for i in count:
		mm.set_instance_custom_data(i, Color(fmod(i * 0.618, 1.0), 0, 0, 0))
	return mm


# ------------------------------------------------------------------------------------------------------ Losschicken

## Schickt etwas los (auch aus dem Testmenü). Gibt es schon, fliegt es weiter.
func send(kind: String) -> Dictionary:
	var root := Node3D.new()
	root.name = kind
	add_child(root)
	var a := randf() * TAU
	var th := {"kind": kind, "node": root, "t": 0.0, "yaw": a, "mats": []}
	match kind:
		"plane":
			var body := _mat(0)
			var mi := _part(_plane_mesh(), body, root)
			mi.scale = Vector3.ONE * PLANE_LEN
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for v: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				st.set_normal(Vector3.DOWN)
				st.set_uv(v)
				st.add_vertex(Vector3(v.y - 0.5, 0, v.x))
			var streak := _mat(1)
			var ribbon := _part(st.commit(), streak, root)
			th.merge({"mats": [body, streak], "tr": ribbon, "side": randf_range(-260.0, 260.0), "trail": 1.0 if randf() < 0.7 else 0.0,
				"lamps": [_lamp(Color(1, 0.15, 0.1), 5.0, Vector3(-4.2, 0.3, 1.0), root), _lamp(Color(0.2, 1, 0.3), 5.0, Vector3(4.2, 0.3, 1.0), root), _lamp(Color(1, 1, 1), 9.0, Vector3(0, -0.6, 0), root)]}, true)
			var p := sys.loop("flugzeug", root, -4.0, 1100.0)
			p.bus = "Ambience"
			p.unit_size = 120.0
			p.attenuation_filter_cutoff_hz = 900.0
			p.max_db = -8.0
			th["sound"] = p
		"geese", "starlings":
			var n := 17 if kind == "geese" else 70
			var m := _mat(2)
			m.set_shader_parameter("tempo", 0.55 if kind == "geese" else 1.6)
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = _flock(n)
			mmi.material_override = m
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.custom_aabb = AABB(Vector3(-60, -40, -60), Vector3(120, 80, 120))
			mmi.ignore_occlusion_culling = true
			root.add_child(mmi)
			th.merge({"mats": [m], "mm": mmi.multimesh, "side": randf_range(-70.0, 70.0), "from": _view()}, true)
		"heli":
			var hm := _mat(0)
			_part(_heli_mesh(), hm, root)
			var disc := CylinderMesh.new()
			disc.top_radius = 5.2
			disc.bottom_radius = 5.2
			disc.height = 0.04
			disc.radial_segments = 24
			var dm := _mat(0)
			dm.set_shader_parameter("deckung", 0.16)
			var dmi := _part(disc, dm, root)
			dmi.position = Vector3(0, 1.55, 0)
			var blade := BoxMesh.new()
			blade.size = Vector3(10.2, 0.05, 0.28)
			var bmi := _part(blade, hm, root)
			bmi.position = Vector3(0, 1.6, 0)
			var hp := sys.loop("hubschrauber", root, 0.0, 900.0)
			hp.bus = "Ambience"
			hp.unit_size = 55.0
			hp.attenuation_filter_cutoff_hz = 1600.0
			hp.max_db = -6.0
			th.merge({"mats": [hm, dm], "blade": bmi, "turn": 1.0 if randf() < 0.5 else -1.0, "far": randf_range(300.0, 420.0),
				"lamps": [_lamp(Color(1, 0.15, 0.1), 2.6, Vector3(-1.2, 0, 0), root), _lamp(Color(0.2, 1, 0.3), 2.6, Vector3(1.2, 0, 0), root), _lamp(Color(1, 1, 1), 6.0, Vector3(0, -1.3, 0), root)]}, true)
		"balloon":
			var em := _mat(3)
			_part(_balloon_mesh(), em, root)
			var wm := _mat(0)
			var basket := CylinderMesh.new()
			basket.top_radius = 0.75
			basket.bottom_radius = 0.6
			basket.height = 1.1
			_part(basket, wm, root).position = Vector3(0, -4.0, 0)
			var rope := BoxMesh.new()
			rope.size = Vector3(0.04, 3.6, 0.04)
			for c: Vector3 in [Vector3(-0.9, -1.8, -0.9), Vector3(0.9, -1.8, -0.9), Vector3(-0.9, -1.8, 0.9), Vector3(0.9, -1.8, 0.9)]:
				_part(rope, wm, root).position = c
			th.merge({"mats": [em, wm], "env": em, "far": randf_range(230.0, 330.0), "flame": _lamp(Color(1.0, 0.6, 0.2), 5.0, Vector3(0, -1.2, 0), root)}, true)
	things.append(th)
	stats[kind] += 1
	_look = 0.0
	call("_fly_" + kind, th, _view(), 0.0)          # gleich an seinen Platz
	return th


# ------------------------------------------------------------------------------------------------------ Fliegen (true = noch unterwegs)

func _blink(th: Dictionary, night: float) -> void:
	var t: float = th["t"]
	(th["lamps"][0] as Node3D).visible = night > 0.12
	(th["lamps"][1] as Node3D).visible = night > 0.12
	(th["lamps"][2] as Node3D).visible = night > 0.12 and fmod(t, 1.15) < 0.09


func _fly_plane(th: Dictionary, eye: Vector3, _delta: float) -> bool:
	var s: float = th["t"] * 26.0 - 700.0
	if s > 900.0:
		return false
	var b := Basis(Vector3.UP, th["yaw"])
	var node: Node3D = th["node"]
	node.global_transform = Transform3D(b, eye + b * Vector3(th["side"], 330.0, -s))
	var k := clampf((PLANE_FAR + 200.0 - node.position.distance_to(eye)) / 120.0, 0.0, 1.0)      # am Rand der Sicht ausblenden
	(th["mats"][0] as ShaderMaterial).set_shader_parameter("deckung", k)
	(th["tr"] as Node3D).transform = Transform3D(Basis.from_scale(Vector3(9.0, 1.0, TRAIL)), Vector3(0, 0, PLANE_LEN * 0.6))
	_blink(th, sys.game.day_night.night)
	return true


func _fly_geese(th: Dictionary, _eye: Vector3, _delta: float) -> bool:
	var t: float = th["t"]
	var s := t * 13.0 - 330.0
	if s > 380.0:
		return false
	var b := Basis(Vector3.UP, float(th["yaw"]) + 0.1 * sin(t * 0.13))
	(th["node"] as Node3D).global_transform = Transform3D(b, (th["from"] as Vector3) + b * Vector3(th["side"], 62.0 + 3.0 * sin(t * 0.2), -s))
	var mm: MultiMesh = th["mm"]
	for i in mm.instance_count:                      # Keil: ein Arm länger, jeder schwingt etwas hinterher
		var arm := 1.0 if i % 3 != 0 else -1.0
		var third := floorf(i / 3.0)
		var k := float(i) - third if arm > 0.0 else third
		var lag := sin(t * 0.8 - k * 0.45 + arm) * 0.35 * sqrt(k)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.FORWARD, lag * 0.12), Vector3(arm * k * 1.7 + lag, lag * 0.5, k * 1.9)))
	return true


func _fly_starlings(th: Dictionary, eye: Vector3, _delta: float) -> bool:
	var t: float = th["t"]
	if t > 75.0:
		return false
	var fade := minf(clampf(t / 6.0, 0.0, 1.0), clampf((75.0 - t) / 6.0, 0.0, 1.0))
	var b := Basis(Vector3.UP, th["yaw"])
	var mid := (th["from"] as Vector3) + b * Vector3(sin(t * 0.21) * 60.0, 48.0 + 12.0 * sin(t * 0.33) + (1.0 - fade) * 40.0, -90.0 + 40.0 * sin(t * 0.17))
	(th["node"] as Node3D).global_transform = Transform3D(Basis.IDENTITY, mid)
	(th["mats"][0] as ShaderMaterial).set_shader_parameter("deckung", fade * clampf((420.0 - mid.distance_to(eye)) / 100.0, 0.0, 1.0))
	var mm: MultiMesh = th["mm"]
	var half := int(Engine.get_process_frames()) % 2     # je Bild die Hälfte: Schwarm aus zusammengehörenden Wellen
	for i in range(half, mm.instance_count, 2):
		var g := float(i) * 2.39996
		var r := 3.0 + 9.0 * sqrt(float(i) / mm.instance_count)
		var w := t * 1.15 + float(i % 7) * 0.11
		var q := 0.65 + 0.35 * sin(t * 0.6 + g)
		var at := Vector3(cos(g + w * 0.6) * r * 1.6 * q, sin(g * 1.7 + w) * r * 0.45 * (1.3 - q), sin(g + w * 0.6) * r * q)
		var dir := Vector3(-sin(g + w * 0.6), 0.35 * cos(g * 1.7 + w), cos(g + w * 0.6))
		mm.set_instance_transform(i, Transform3D(Basis.looking_at(dir, Vector3.UP).scaled(Vector3.ONE * 0.42), at))
	return true


func _fly_heli(th: Dictionary, eye: Vector3, delta: float) -> bool:
	var t: float = th["t"]
	if t > 110.0:
		return false
	var a := float(th["yaw"]) + float(th["turn"]) * t * 0.05
	var far := float(th["far"]) + 380.0 * (1.0 - clampf(t / 14.0, 0.0, 1.0)) + 380.0 * clampf((t - 96.0) / 14.0, 0.0, 1.0)
	var at := eye + Vector3(cos(a) * far, 105.0 + 12.0 * sin(t * 0.2), sin(a) * far)
	var dir := Vector3(-sin(a), 0, cos(a)) * float(th["turn"])
	(th["node"] as Node3D).global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP) * Basis(Vector3.FORWARD, 0.12 * float(th["turn"])) * Basis(Vector3.RIGHT, -0.1), at)
	(th["blade"] as Node3D).rotate_y(delta * 34.0)
	_blink(th, sys.game.day_night.night)
	return true


func _fly_balloon(th: Dictionary, eye: Vector3, _delta: float) -> bool:
	var t: float = th["t"]
	if t > 200.0:
		return false
	var b := Basis(Vector3.UP, th["yaw"])
	(th["node"] as Node3D).global_transform = Transform3D(Basis(Vector3.UP, t * 0.03), eye + b * Vector3(-150.0 + t * 1.5, 85.0 + 8.0 * sin(t * 0.05), -float(th["far"])))
	var on := fmod(t, 11.0) < 2.6                    # der Brenner faucht alle paar Sekunden
	var fl := (0.75 + 0.25 * sin(t * 31.0)) if on else 0.0
	(th["env"] as ShaderMaterial).set_shader_parameter("flamme", fl * (0.25 + 0.75 * float(sys.game.day_night.night)))
	(th["env"] as ShaderMaterial).set_shader_parameter("deckung", clampf(minf(t, 200.0 - t) / 6.0, 0.0, 1.0))
	(th["flame"] as Node3D).visible = on
	return true


func clear() -> void:
	for th: Dictionary in things:
		(th["node"] as Node).queue_free()
	things.clear()


func load_state(_d: Dictionary) -> void:
	clear()


func cheats(add: Callable, _place: Callable) -> void:
	var names := {"plane": "Flugzeug mit Kondensstreifen", "geese": "Gänse im Keil", "starlings": "Starenschwarm", "heli": "Hubschrauber", "balloon": "Heißluftballon"}
	for k: String in names:
		add.call("Stadtbetrieb", "Himmel: " + String(names[k]), func() -> String:
			var th := send(k)
			if k in ["plane", "geese"]:
				th["t"] = 17.0                       # schon fast über einem
			return "Schau nach oben")
