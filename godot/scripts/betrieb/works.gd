extends Node3D
## Baustellen (Auftrag 69, docs/betrieb.md): drei über die Karte verteilt, jede auf drei Parkplätzen, nie auf der Fahrbahn. Wo sie stehen, folgt fest aus
## Spieltag und Ort, nach vier Tagen ziehen sie weiter. Aufgebaut wird, wenn der Spieler weit genug weg ist.

const W := preload("res://scripts/betrieb/works_balance.gd")
const Rows := preload("res://scripts/betrieb/parked_rows.gd")
const Site := preload("res://scripts/betrieb/work_site.gd")

var sys: BetriebSystem
var sites: Array = []
var glow: ShaderMaterial
var force_hour := -1.0                   # Testmenü und Prüfung: so tun, als wäre es diese Stunde
var _era := -1
var _t := 1.0
var _shovel: ArrayMesh


func setup(s: BetriebSystem) -> void:
	sys = s
	glow = ShaderMaterial.new()
	glow.shader = preload("res://shaders/betrieb_schein.gdshader")
	glow.set_shader_parameter("tint", Color(1.0, 0.66, 0.16))
	preload("res://scripts/betrieb/betrieb_kit.gd").has("Bake")
	shovel_mesh()
	plan()                                             # noch auf der Ladeseite


func night() -> float:
	var dn: Node = sys.game.get("day_night")
	return float(dn.night) if dn != null else 0.0


func service_leave(p: Pedestrian) -> void:
	var s: Node = sys.parts.get("service")
	if s != null:
		s.leave(p)
	else:
		sys.staff.give(p)


func shout(p: Pedestrian) -> void:
	sys.say("Bauarbeiter", W.SHOUTS[randi() % W.SHOUTS.size()], p)


func era() -> int:
	return int(GameState.day / float(W.DAYS))


## Orte dieser Zeit: über die Karte verteilt, aus dem festen Würfel.
func plan() -> void:
	clear()
	_era = era()
	var rows := Rows.rows(sys.game.world, W.CARS)
	var rng := RandomNumberGenerator.new()
	rng.seed = 6900 + _era * 131
	var picked: Array[Vector3] = []
	for i in rows.size() * 2:
		if picked.size() >= W.SITES or rows.is_empty():
			break
		var row: Array = rows[rng.randi() % rows.size()]
		var mid := (row[1] as Node3D).global_position
		if absf((row[0] as Node3D).global_position.y - (row[2] as Node3D).global_position.y) > 0.1 or picked.any(func(p: Vector3) -> bool: return p.distance_to(mid) < 180.0):
			continue
		picked.append(mid)
		_add(row)


func _add(row: Array) -> RefCounted:
	var s := Site.new()
	s.open(self, row)
	sites.append(s)
	return s


func tick(delta: float) -> void:
	if sys.game.get("world") == null or not sys.game.game_ready:
		return
	_t -= delta
	if _t <= 0.0:
		_t = 0.5
		if _era != era():
			if sites.any(func(s: RefCounted) -> bool: return s.up and s.near(110.0)):
				return                                    # nicht vor den Augen des Spielers
			plan()
		for s: RefCounted in sites:
			if not s.up and (s.near(170.0) and not s.near(60.0) or s.near(170.0) and not sys.in_view(s.root.global_position, 120.0)):
				s.build(false)
				break
	var hour := force_hour if force_hour >= 0.0 else GameState.hour
	for s: RefCounted in sites:
		s.tick(delta, hour, posmod(GameState.weekday, 7) < 6 or force_hour >= 0.0)


func clear() -> void:
	for s: RefCounted in sites:
		s.strike()
	sites.clear()
	_era = -1


func load_state(_d: Dictionary) -> void:
	clear()


func cheats(add: Callable, place: Callable) -> void:
	add.call("Stadt", "Baustelle: hingehen", func() -> void:
		if sites.is_empty():
			plan()
		var s: RefCounted = sites[0]
		if not s.up:
			s.build()
		place.call(s.at(Vector3(4.5, 0.3, 0.0)), s.root.global_position))


## Eine Schaufel: Blatt, Stiel, Griff. Ursprung unten am Blatt, Stiel nach oben.
func shovel_mesh() -> ArrayMesh:
	if _shovel != null:
		return _shovel
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := Color(0.36, 0.37, 0.39)
	var wood := Color(0.52, 0.36, 0.19)
	var rod := CylinderMesh.new()
	rod.top_radius = 0.016
	rod.bottom_radius = 0.018
	rod.height = 1.05
	rod.radial_segments = 8
	rod.rings = 0
	_append(st, rod, Transform3D(Basis.IDENTITY, Vector3(0, 0.80, 0)), wood)
	var bar := CylinderMesh.new()
	bar.top_radius = 0.015
	bar.bottom_radius = 0.015
	bar.height = 0.13
	bar.radial_segments = 8
	bar.rings = 0
	_append(st, bar, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0, 1.33, 0)), wood.darkened(0.3))
	st.set_smooth_group(-1)
	for i in 5:                                             # gewölbtes Blatt, unten spitz
		for k in 4:
			var q: Array[Vector3] = []
			for c: Vector2i in [Vector2i(i, k), Vector2i(i + 1, k), Vector2i(i + 1, k + 1), Vector2i(i, k + 1)]:
				var u := c.x / 5.0 * 2.0 - 1.0
				var v := c.y / 4.0
				q.append(Vector3(u * 0.115 * (0.55 + 0.45 * smoothstep(0.0, 0.45, v)), v * 0.30 + absf(u) * 0.05 * (1.0 - v), 0.035 * (u * u) - 0.02 + 0.02 * v))
			for t: Array in [[0, 1, 2], [0, 2, 3]]:
				for back: bool in [false, true]:
					var o := t.duplicate()
					if back:
						o.reverse()
					for n: int in o:
						st.set_color(steel.lightened(0.18) if q[n].y < 0.06 else steel)
						st.add_vertex(q[n])
	st.generate_normals()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.55
	m.metallic = 0.15
	_shovel = st.commit()
	_shovel.surface_set_material(0, m)
	return _shovel


static func _append(st: SurfaceTool, mesh: PrimitiveMesh, xf: Transform3D, c: Color) -> void:
	var a := mesh.get_mesh_arrays()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i: int in a[Mesh.ARRAY_INDEX]:
		st.set_smooth_group(1)
		st.set_color(c)
		st.add_vertex(xf * v[i])
