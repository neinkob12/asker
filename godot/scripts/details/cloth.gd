extends Node3D
## Stoff im Wind (Auftrag 67, docs/details.md): Fahnen an schrägen Stangen und Decken, die morgens über dem Fensterbrett lüften. Gestreut wird
## über die Fenster der Wandtafel nach festen Zufallszahlen, jede Straße sieht also immer gleich aus. Eine neue Art ist eine Zeile in `KINDS`.

const RANGE := 85.0
const STEP := 18.0                       # m: so weit läuft man, bis neu verteilt wird
const LIMIT := {1: 90, 2: 60, 3: 0}      # Stück je Art und Grafikstufe; niedrig zeigt keine

## `share`: Anteil der Fenster. `floors`: Höhe des Fensterbretts von bis (m). `hours`: von bis, leer = immer. `dry`: nicht bei Regen. `colors`, `looks`: Farbe und Muster
## im Shader (0 glatt, 1 zwei Streifen, 2 Regenbogen, 3 Karo, 4 Punkte).
const KINDS := {
	"flag": {"share": 0.022, "floors": Vector2(4.2, 11.0), "hours": [], "looks": [1, 1, 1, 2, 0],
		"colors": [Color(0.62, 0.03, 0.04), Color(0.62, 0.03, 0.04), Color(0.05, 0.12, 0.42), Color(0.55, 0.02, 0.03), Color(0.04, 0.25, 0.12)]},
	"blanket": {"share": 0.024, "floors": Vector2(4.6, 16.0), "hours": [8.0, 12.5], "looks": [0, 3, 3, 4, 3],
		"colors": [Color(0.72, 0.72, 0.70), Color(0.10, 0.20, 0.42), Color(0.45, 0.24, 0.14), Color(0.42, 0.10, 0.16), Color(0.12, 0.34, 0.30)]},
	"wash": {"share": 0.014, "floors": Vector2(4.6, 16.0), "hours": [9.0, 20.0], "dry": true, "looks": [0, 0, 0, 0, 0],
		"colors": [Color(0.10, 0.16, 0.30), Color(0.45, 0.08, 0.09), Color(0.16, 0.28, 0.18), Color(0.30, 0.30, 0.32), Color(0.50, 0.38, 0.12)]},
}
## Eine Leine Wäsche: Mitte und Breite (m), Länge, Art (0 Handtuch, 1 Hemd, 2 Hose, 3 Socke)
const WASH := [[-0.48, 0.30, 0.46, 0], [-0.13, 0.34, 0.50, 1], [0.13, 0.08, 0.20, 3], [0.23, 0.08, 0.20, 3], [0.47, 0.30, 0.62, 2]]
const MESHES := {"flag": ["flag_mesh", 0.0], "blanket": ["blanket_mesh", 1.0], "wash": ["wash_mesh", 2.0]}      # Netz und Bewegung im Shader

var stats := {}                          # Art → gezeigte Stücke
var _sys: DetailsSystem
var _mm := {}
var _all := {}                           # Art → [Fenster, Zufallszahl]
var _mats: Array[ShaderMaterial] = []
var _poles: MultiMesh
var _at := Vector3(1e9, 0, 0)
var _hour := -9.0
var _wind := 0.2
var _wait := 0.0
var _wet := false


func setup(sys: DetailsSystem) -> void:
	_sys = sys
	for kind: String in KINDS:
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/tuch.gdshader")
		mat.set_shader_parameter("decke", MESHES[kind][1])
		_mats.append(mat)
		_mm[kind] = _multi(call(MESHES[kind][0]), mat, true)
		stats[kind] = 0
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.62, 0.60, 0.56)
	wood.roughness = 0.6
	var rod := CylinderMesh.new()
	rod.top_radius = 0.014
	rod.bottom_radius = 0.017
	rod.height = 1.9
	rod.radial_segments = 8
	rod.rings = 1
	_poles = _multi(rod, wood, false)
	_choose()
	Events.on("weather_changed", _on_weather)


func _exit_tree() -> void:
	Events.off("weather_changed", _on_weather)


func _multi(mesh: Mesh, mat: Material, custom: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = custom
	mm.mesh = mesh
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = mat
	inst.visibility_range_end = 400.0
	add_child(inst)
	return mm


func _on_weather(d: Dictionary) -> void:
	_wind = float(d.get("wind", 0.2))
	var wet := float(d.get("rain", 0.0)) > 0.05
	if wet != _wet:
		_wet = wet
		_at = Vector3(1e9, 0, 0)
	for m in _mats:
		m.set_shader_parameter("wind", _wind)


## Fahne: hängt mit der kurzen Seite an der Stange, das freie Ende zeigt nach x.
static func flag_mesh() -> ArrayMesh:
	return _grid(12, 5, func(u: float, v: float) -> Vector3: return Vector3(u * 1.15, (v - 1.0) * 0.72, 0.0), func(u: float, _v: float) -> float: return minf(u * 2.0, 1.0))


## Decke: liegt über dem Fensterbrett und hängt außen herunter.
static func blanket_mesh() -> ArrayMesh:
	return _grid(8, 8, func(u: float, v: float) -> Vector3:
		var s := (1.0 - v) * 1.25                         # Weg entlang des Tuchs von innen nach außen
		var out := minf(s, 0.24)
		return Vector3((u - 0.5) * 0.95, 0.05 - maxf(s - 0.24, 0.0) + 0.02 * sin(clampf(s / 0.24, 0.0, 1.0) * PI), out - 0.12),
		func(_u: float, v: float) -> float: return clampf((0.78 - v) * 1.6, 0.0, 1.0))


## Wäsche am Fenster: zwei Arme mit einer Leine vor dem Fensterbrett (COLOR.b = Metall), daran die Stücke aus `WASH` (COLOR.g = welches).
static func wash_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var line := 0.44
	for bar: Array in [[Vector3(-0.68, 0, line * 0.5), Vector3(0.022, 0.022, line)], [Vector3(0.68, 0, line * 0.5), Vector3(0.022, 0.022, line)],
			[Vector3(0, 0, line), Vector3(1.4, 0.009, 0.009)], [Vector3(0, 0, line * 0.55), Vector3(1.4, 0.009, 0.009)]]:
		var box := BoxMesh.new()
		box.size = bar[1]
		var a := box.get_mesh_arrays()
		for i: int in a[Mesh.ARRAY_INDEX]:
			st.set_color(Color(0, 0, 1))
			st.set_uv(Vector2.ZERO)
			st.set_normal(a[Mesh.ARRAY_NORMAL][i])
			st.add_vertex((a[Mesh.ARRAY_VERTEX][i] as Vector3) + (bar[0] as Vector3))
	for n in WASH.size():
		var k: Array = WASH[n]
		var nx := 6
		var ny := 6
		var at := func(x: int, y: int) -> Vector3:
			var u := float(x) / nx - 0.5
			var v := float(y) / ny
			var w: float = k[1]
			var down: float = v * float(k[2])
			if k[3] == 1:                      # Hemd: oben mit Ärmeln, die schräg hängen
				w *= 1.45 if v < 0.3 else 0.92
				down += absf(u) * 0.10 if v < 0.3 else 0.0
			elif k[3] == 2 and v > 0.3:        # Hose: Schlitz zwischen den Beinen
				u = signf(u) * maxf(absf(u), 0.05 * v) * (1.0 - 0.1 * v)
			elif k[3] == 3 and v > 0.7:        # Socke: der Fuß steht vor
				u += 0.7 * (v - 0.7) / 0.3
			return Vector3(float(k[0]) + u * w, -down, line)
		for y in ny:
			for x in nx:
				if k[3] == 2 and y > 1 and x == nx >> 1 and y >= 2:
					continue                   # der Schlitz selbst
				for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
					st.set_color(Color(float(y + c.y) / ny, (n + 1) / 8.0, 0))
					st.set_uv(Vector2(float(x + c.x) / nx, 0.5))
					st.set_normal(Vector3(0, 0, 1))
					st.add_vertex(at.call(x + c.x, y + c.y))
	st.index()
	return st.commit()


static func _grid(nx: int, ny: int, at: Callable, free_: Callable) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in ny + 1:
		for x in nx + 1:
			var u := float(x) / nx
			var v := float(y) / ny
			st.set_uv(Vector2(u, v))
			st.set_color(Color(free_.call(u, v), 0, 0))
			st.add_vertex(at.call(u, v))
	for y in ny:
		for x in nx:
			var i := y * (nx + 1) + x
			for k: int in [i, i + 1, i + nx + 2, i, i + nx + 2, i + nx + 1]:
				st.add_index(k)
	st.generate_normals()
	return st.commit()


func tick(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.5
	var me := _sys.player_pos()
	var dn: Node = _sys.game.get("day_night")
	var hour: float = dn.get("hour") if dn != null else 12.0
	if me.distance_to(_at) < STEP and absf(hour - _hour) < 0.5:
		return
	_at = me
	_hour = hour
	_spread(me, hour)


## Welche Fenster etwas tragen, steht fest: einmal beim Laden aus ihrer Lage gewürfelt.
func _choose() -> void:
	for kind: String in KINDS:
		_all[kind] = []
	var seen := {}
	var all := ShotSurface.windows()
	for cell: Vector2i in all:
		for w: Array in all[cell]:
			var at: Vector3 = w[0]
			var h := absi(hash(Vector3i(roundi(at.x * 10.0), roundi(at.y * 10.0), roundi(at.z * 10.0))))
			var roll := (h % 10007) / 10007.0
			for kind: String in KINDS:
				var k: Dictionary = KINDS[kind]
				if roll < float(k["share"]):
					var floors: Vector2 = k["floors"]
					if at.y >= floors.x and at.y <= floors.y and float(w[2]) > 0.35 and not seen.has(h):
						seen[h] = true
						(_all[kind] as Array).append([w, h])
					break
				roll -= float(k["share"])


func _spread(me: Vector3, hour: float) -> void:
	var limit: int = LIMIT[DetailsSystem.level()]
	for kind: String in KINDS:
		var hours: Array = KINDS[kind]["hours"]
		var list: Array = []
		if (hours.is_empty() or (hour >= hours[0] and hour < hours[1])) and not (_wet and KINDS[kind].has("dry")):
			list = (_all[kind] as Array).filter(func(e: Array) -> bool: return (e[0][0] as Vector3).distance_squared_to(me) < RANGE * RANGE)
		list.sort_custom(func(a: Array, b: Array) -> bool: return (a[0][0] as Vector3).distance_squared_to(me) < (b[0][0] as Vector3).distance_squared_to(me))
		list.resize(mini(list.size(), limit))
		var k: Dictionary = KINDS[kind]
		var mm: MultiMesh = _mm[kind]
		mm.instance_count = list.size()
		if kind == "flag":
			_poles.instance_count = list.size()
		stats[kind] = list.size()
		for i in list.size():
			var w: Array = list[i][0]
			var h: int = int(float(list[i][1]) / 10007.0)
			var across := (w[1] as Vector3).normalized()
			var out := Vector3(-across.z, 0, across.x)
			out = Vector3(sin(atan2(-across.z, across.x)), 0, cos(atan2(-across.z, across.x)))
			var pick: int = h % (k["colors"] as Array).size()
			var col: Color = k["colors"][pick]
			var foot := (w[0] as Vector3)
			if kind == "flag":
				# Stange schräg aus der Ecke des Fensterbretts, die Fahne hängt am oberen Ende und weht die Straße entlang
				var side := 1.0 if h % 2 == 0 else -1.0
				var dir := (out * 0.8 + Vector3.UP * 0.62).normalized()
				var base := foot + across * side * (float(w[2]) - 0.06) + Vector3(0, 0.08, 0)
				var pole := Basis(dir.cross(across).normalized(), dir, across)
				_poles.set_instance_transform(i, Transform3D(pole.orthonormalized(), base + dir * 0.9))
				mm.set_instance_transform(i, Transform3D(Basis(across * side, dir, (across * side).cross(dir)).orthonormalized(), base + dir * 1.82))
			elif kind == "wash":
				mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out).scaled_local(Vector3(minf(float(w[2]) / 0.68, 1.0), 1, 1)), foot + Vector3(0, -0.02, 0)))
			else:
				mm.set_instance_transform(i, Transform3D(Basis(across, Vector3.UP, across.cross(Vector3.UP)), foot + out * 0.10))
			mm.set_instance_custom_data(i, Color(col.r, col.g, col.b, float((k["looks"] as Array)[pick])))


func clear() -> void:
	_at = Vector3(1e9, 0, 0)
