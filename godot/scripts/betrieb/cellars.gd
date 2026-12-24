extends Node3D
## Kellerfenster mit Licht (Auftrag 69, docs/betrieb.md): die 1503 Kellerfenster des Weltbaus (`placement.shopfront`, Art `cellar`) bekommen Tiefe. Abends brennt in manchen Licht, jemand geht vorbei,
## und in einem von zwölf ist ein Partykeller: buntes Licht im Takt, dumpfer Bass. Nur nah am Spieler, die Plätze stehen fest.

const REACH := 46.0
const MOST := 48
const PARTY := 12
const CELL := 46.0                       # so groß wie REACH: Nachbarfelder genügen
const PANE := Vector3(0, 0.2, 0.135)           # knapp vor dem Gitter aus `tools/shopfront.py` (`_cellar`)

var sys: BetriebSystem
var stats := {"shown": 0, "lit": 0, "party": 0}
var spots := {}                          # Schlüssel -> {xf, seed, party}
var _mm: MultiMesh
var _mat: ShaderMaterial
var _cells := {}
var _fill := 0.0
var _bass: AudioStreamPlayer3D


func setup(s: BetriebSystem) -> void:
	sys = s
	_read()
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/betrieb_keller.gdshader")
	var q := QuadMesh.new()
	q.size = Vector2(0.84, 0.34)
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


func tick(delta: float) -> void:
	_fill -= delta
	if _fill <= 0.0:
		_fill = 0.7
		_show()


## Alle Kellerfenster des Weltbaus, nach Feldern sortiert. Die Scheibe sitzt knapp vor der gemalten.
func _read() -> void:
	var front: Dictionary = sys.game.world.placement.get("shopfront", {})
	var kind: int = (front.get("kinds", []) as Array).find("cellar")
	for it: Array in front.get("items", []):
		if int(it[0]) != kind:
			continue
		var turn := Basis(Vector3.UP, float(it[4]))
		var at := Vector3(it[1], it[3], -float(it[2]))
		var key := Vector3i((at * 10.0).round())
		var cell := Vector2i(floori(at.x / CELL), floori(at.z / CELL))
		var s := {"xf": Transform3D(turn, at + turn * PANE), "seed": absi(hash([key, 3])) % 1000, "party": posmod(hash([key, "band"]), PARTY) == 0}
		spots[key] = s
		(_cells.get_or_add(cell, []) as Array).append(s)


func _near(me: Vector3) -> Array:
	var out: Array = []
	var c := Vector2i(floori(me.x / CELL), floori(me.z / CELL))
	for x in range(c.x - 1, c.x + 2):
		for z in range(c.y - 1, c.y + 2):
			for s: Dictionary in _cells.get(Vector2i(x, z), []):
				if (s["xf"] as Transform3D).origin.distance_squared_to(me) < REACH * REACH:
					out.append(s)
	return out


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
	var near := _near(me)
	if near.size() > MOST:
		near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["xf"] as Transform3D).origin.distance_squared_to(me) < (b["xf"] as Transform3D).origin.distance_squared_to(me))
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


func cheats(add: Callable, place: Callable) -> void:
	add.call("Stadtbetrieb", "Zum Partykeller (abends)", func() -> String:
		var best: Dictionary = {}
		var me := sys.player_pos()
		for s: Dictionary in spots.values():
			if s["party"] and (best.is_empty() or (s["xf"] as Transform3D).origin.distance_to(me) < (best["xf"] as Transform3D).origin.distance_to(me)):
				best = s
		if best.is_empty():
			return "Hier gibt es keinen"
		var xf: Transform3D = best["xf"]
		place.call(xf.origin + xf.basis.z * 2.4, xf.origin)
		return "Ab 20 Uhr wird hier geprobt" if _lit(best) <= 0.0 else "Hör mal am Fenster")
