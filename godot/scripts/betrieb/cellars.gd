extends Node3D
## Kellerfenster mit Licht (Auftrag 69, docs/betrieb.md): unter den Fenstern im Erdgeschoss, an jedem zweiten. Abends brennt in manchen Licht, jemand geht vorbei,
## und in einem von zwölf ist ein Partykeller: buntes Licht im Takt, dumpfer Bass. Nur nah am Spieler, die Plätze stehen fest.

const REACH := 46.0
const MOST := 48
const PARTY := 12
const CELL := 4.0

var sys: BetriebSystem
var stats := {"shown": 0, "lit": 0, "party": 0}
var spots := {}                          # Schlüssel -> {xf, seed, party} oder null (geht dort nicht)
var _mm: MultiMesh
var _mat: ShaderMaterial
var _todo: Array = []
var _t := 0.0
var _fill := 0.0
var _bass: AudioStreamPlayer3D
var _doors: Array[Vector3] = []


func setup(s: BetriebSystem) -> void:
	sys = s
	ShotSurface.prepare()                    # einmal beim Laden, nicht beim ersten Suchen
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/betrieb_keller.gdshader")
	var q := QuadMesh.new()
	q.size = Vector2(0.86, 0.42)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = q
	_mm.instance_count = MOST
	_mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-2000, -5, -2000), Vector3(4000, 20, 4000))
	add_child(mi)
	_bass = sys.loop("bass_kneipe", self, -5.0, 26.0)
	_bass.attenuation_filter_cutoff_hz = 700.0
	_bass.stop()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/shops.json"))
	if data is Dictionary:
		for d: Dictionary in data["shops"]:
			_doors.append(Vector3(d["door"][0], 0.0, -float(d["door"][1])))


func tick(delta: float) -> void:
	for i in mini(2, _todo.size()):
		_try(_todo.pop_back())
	_t -= delta
	if _t <= 0.0:
		_t = 1.4
		_search()
	_fill -= delta
	if _fill <= 0.0:
		_fill = 0.7
		_show()


## Fenster im Erdgeschoss in der Nähe, deren Keller noch niemand geprüft hat.
func _search() -> void:
	if not _todo.is_empty():
		return
	var me := sys.player_pos()
	if me.y < -3.0:
		return
	var all := ShotSurface.windows()
	var r := ceili(REACH / CELL)
	var c := Vector2i(floori(me.x / CELL), floori(me.z / CELL))
	for x in range(c.x - r, c.x + r + 1):
		for z in range(c.y - r, c.y + r + 1):
			for w: Array in all.get(Vector2i(x, z), []):
				var at: Vector3 = w[0]
				var key := Vector3i((at * 10.0).round())
				if at.y > 0.72 and at.y < 2.2 and not spots.has(key) and posmod(hash(key), 2) == 0:
					spots[key] = null
					_todo.append([key, at, w[1]])


## Steht dort eine freie, gerade Wand mit genug Sockel? Dann bekommt sie ein Kellerfenster.
func _try(job: Array) -> void:
	var at: Vector3 = job[1]
	var across: Vector3 = job[2]
	for d in _doors:
		if absf(d.x - at.x) < 4.0 and absf(d.z - at.z) < 4.0:
			return
	var space := get_world_3d().direct_space_state
	for side: float in [1.0, -1.0]:
		var n := across.cross(Vector3.UP).normalized() * side
		var hits: Array[Vector3] = []
		for off: float in [-0.42, 0.0, 0.42]:
			var from := at + across * off + n * 1.4
			from.y = 0.42
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - n * 1.9, 1))
			if hit.is_empty() or (hit["normal"] as Vector3).dot(n) < 0.97:
				break
			hits.append(hit["position"])
		if hits.size() < 3 or absf((hits[0] - hits[1]).dot(n)) > 0.02 or absf((hits[2] - hits[1]).dot(n)) > 0.02:
			continue
		var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(hits[1] + n * 0.3, hits[1] + n * 0.3 + Vector3.DOWN * 1.5, 1))
		if floor_hit.is_empty():
			continue
		var y: float = (floor_hit["position"] as Vector3).y + 0.32
		if y + 0.3 > at.y:
			continue
		var pos := Vector3(hits[1].x, y, hits[1].z) + n * 0.085          # der gemauerte Sockel steht sechs Zentimeter vor
		var key: Vector3i = job[0]
		spots[key] = {"xf": Transform3D(Basis.looking_at(-n, Vector3.UP), pos), "seed": absi(hash([key, 3])) % 1000, "party": posmod(hash([key, "band"]), PARTY) == 0}
		return


func _lit(s: Dictionary) -> float:
	var h := GameState.hour
	var k: int = (int(s["seed"]) + GameState.day * 37) % 100
	if s["party"]:
		return 1.0 if (h > 20.0 or h < 1.5) and k < 70 else 0.0
	if h > 16.5 and h < 18.0 + float(k % 9) * 0.6 and k < 55:
		return 0.9
	return 0.55 if k >= 92 else 0.0          # hat jemand vergessen auszumachen


func _show() -> void:
	var me := sys.player_pos()
	var near: Array = []
	for key: Vector3i in spots:
		var s: Variant = spots[key]
		if s != null and ((s["xf"] as Transform3D).origin).distance_squared_to(me) < REACH * REACH:
			near.append(s)
	var n := mini(near.size(), MOST)
	stats["shown"] = n
	stats["lit"] = 0
	var party := Vector3.INF
	for i in n:
		var s: Dictionary = near[i]
		var on := _lit(s)
		_mm.set_instance_transform(i, s["xf"])
		_mm.set_instance_custom_data(i, Color(on, float(s["seed"]) * 0.001, 1.0 if s["party"] else 0.0, 0.0))
		stats["lit"] += 1 if on > 0.0 else 0
		if on > 0.0 and s["party"] and ((s["xf"] as Transform3D).origin).distance_to(me) < party.distance_to(me):
			party = (s["xf"] as Transform3D).origin
	_mm.visible_instance_count = n
	_mat.set_shader_parameter("nacht", sys.game.day_night.night)
	stats["party"] = 1 if party != Vector3.INF else 0
	if party != Vector3.INF:
		_bass.global_position = party
		if not _bass.playing:
			_bass.play()
	elif _bass.playing:
		_bass.stop()
	if spots.size() > 900:
		spots.clear()


func cheats(add: Callable, place: Callable) -> void:
	add.call("Stadtbetrieb", "Zum Partykeller (abends)", func() -> String:
		for key: Vector3i in spots:
			var s: Variant = spots[key]
			if s != null and s["party"]:
				var xf: Transform3D = s["xf"]
				place.call(xf.origin + xf.basis.z * 2.4, xf.origin)
				return "Ab 20 Uhr wird hier geprobt" if _lit(s) <= 0.0 else "Hör mal am Fenster"
		return "In der Nähe ist keiner, geh ein paar Straßen weiter")
