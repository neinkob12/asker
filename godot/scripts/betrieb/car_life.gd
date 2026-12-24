extends Node
## Kleinkram am Autoverkehr (Auftrag 69, docs/betrieb.md): Musik hinter den Scheiben, Lichthupe für den, der vorgelassen wird oder trödelt, freies Taxi mit
## leuchtendem Schild, Fehlzündungen, Leute im Taxi winken. Alles hängt an vorhandenen Wagen und wandert mit dem Spieler.

const TB := preload("res://scripts/life/traffic/traffic_balance.gd")
const REACH := 60.0
const MUSIC := 11                        # so viele von hundert hören laut …
const MUSIC_NIGHT := 26                  # … Freitag- und Samstagnacht
const MUSIC_MAX := 2
const FLASH_TIME := 0.16
const SIGNS_MAX := 6

var sys: BetriebSystem
var traffic: TrafficSystem
var stats := {"flash": 0, "music": 0, "signs": 0}
var _t := 0.0
var _music := {}                         # TrafficVeh -> AudioStreamPlayer3D
var _signs := {}                         # TrafficVeh -> Node3D
var _flashes: Array = []                 # {node, t, n}
var _flashed := {}                       # Fahrzeug-Kennung -> Zeit, zu der es zuletzt geblinkt hat
var _glow: ShaderMaterial
var _white: ShaderMaterial
var _clock := 0.0


func setup(s: BetriebSystem) -> void:
	sys = s
	traffic = sys.other("traffic") as TrafficSystem
	_glow = _mat(Color(1.0, 0.78, 0.28))
	_white = _mat(Color(0.9, 0.95, 1.0))
	sys.stream("bass_auto", true)


static func _mat(c: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/betrieb_schein.gdshader")
	m.set_shader_parameter("tint", c)
	return m


func _quad(mat: ShaderMaterial, size: float, at: Vector3) -> MeshInstance3D:
	var q := MeshInstance3D.new()
	var m := QuadMesh.new()
	m.size = Vector2(size, size)
	q.mesh = m
	q.material_override = mat
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.visibility_range_end = 140.0
	q.position = at
	return q


func tick(delta: float) -> void:
	if traffic == null or traffic.sim == null:
		return
	_clock += delta
	for i in range(_flashes.size() - 1, -1, -1):
		var f: Dictionary = _flashes[i]
		f["t"] += delta
		if not is_instance_valid(f["node"]) or f["t"] > FLASH_TIME * 2.0 * int(f["n"]):
			if is_instance_valid(f["node"]):
				(f["node"] as Node).queue_free()
			_flashes.remove_at(i)
		else:
			(f["node"] as Node3D).visible = fmod(f["t"], FLASH_TIME * 2.0) < FLASH_TIME
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.5
	var me := traffic.sim.viewer
	var night: float = sys.game.day_night.night
	var party := posmod(GameState.weekday, 7) in [4, 5] and (GameState.hour > 19.0) or posmod(GameState.weekday, 7) in [5, 6] and GameState.hour < 5.0
	var loud := {}
	var taxis := {}
	for v: TrafficVeh in traffic.sim.vehicles:
		if v.node == null or not is_instance_valid(v.node) or v.kind != "car" or v.pos.distance_squared_to(me) > REACH * REACH:
			continue
		if v.service == "" and v.hail == "" and loud.size() < MUSIC_MAX and absi(hash([v.seed_value, "laut"])) % 100 < (MUSIC_NIGHT if party else MUSIC) and not v.vacant:
			loud[v] = true
		if v.model == "taxi" and night > 0.25 and taxis.size() < SIGNS_MAX and not v.vacant and (v.people == null or v.people.in_seat(3) == null):
			taxis[v] = true
		_maybe_flash(v)
	_keep(_music, loud, func(v: TrafficVeh) -> Node:
		stats["music"] += 1
		var p := sys.loop("bass_auto", v.node, -7.0, 38.0)
		p.pitch_scale = 0.92 + float(absi(v.seed_value) % 17) * 0.01
		return p)
	_keep(_signs, taxis, func(v: TrafficVeh) -> Node:
		stats["signs"] += 1
		var top: AABB = CarModels.merged("taxi").get_aabb()
		var n := _quad(_glow, 0.85, Vector3(0, top.end.y - 0.06, 0.1))
		v.node.add_child(n)
		return n)


## Hält `have` und `want` gleich: Neues bauen, Weggefallenes abräumen, Verwaistes (neuer Körper) erneuern.
func _keep(have: Dictionary, want: Dictionary, make: Callable) -> void:
	for v: TrafficVeh in have.keys():
		if not is_instance_valid(have[v]) or (have[v] as Node).is_queued_for_deletion():
			have.erase(v)
		elif not want.has(v) or (have[v] as Node).get_parent() != v.node:
			(have[v] as Node).queue_free()
			have.erase(v)
	for v: TrafficVeh in want:
		if not have.has(v):
			have[v] = make.call(v)


## Lichthupe: wer hinter jemandem wartet, der gerade ausparkt („fahr schon raus“), und wer hinter einem Trödler steht.
func _maybe_flash(v: TrafficVeh) -> void:
	var o := v.lead
	if o == null or v.speed > 1.2 or v.lead_gap > 12.0 or _clock - float(_flashed.get(v.id, -100.0)) < 25.0 or v.is_emergency():
		return
	if not o.track.is_empty() or o.state == "dwell" and o.service != "" and v.still > 4.0 and v.seed_value % 3 == 0:
		flash(v, 2)


func flash(v: TrafficVeh, times: int) -> void:
	if _flashed.size() > 60:
		_flashed.clear()
	_flashed[v.id] = _clock
	stats["flash"] += 1
	var root := Node3D.new()
	for sx: float in [-0.7, 0.7]:
		root.add_child(_quad(_white, 1.3, Vector3(sx * v.hw, 0.66, -v.hl - 0.04)))
	v.node.add_child(root)
	_flashes.append({"node": root, "t": 0.0, "n": times})


func clear() -> void:
	for d: Dictionary in [_music, _signs]:
		for v: Variant in d:
			if is_instance_valid(d[v]):
				(d[v] as Node).queue_free()
		d.clear()
	for f: Dictionary in _flashes:
		if is_instance_valid(f["node"]):
			(f["node"] as Node).queue_free()
	_flashes.clear()


func load_state(_d: Dictionary) -> void:
	clear()


func cheats(_add: Callable, _place: Callable) -> void:
	pass
