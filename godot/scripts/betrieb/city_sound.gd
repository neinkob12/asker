extends Node3D
## Klang der Stadt (Auftrag 69, docs/betrieb.md): Hall in Durchfahrten und Tordurchgängen, dumpfer Bass vor Kneipen (geht die Tür auf, wird er klar), ferne
## Klänge aus der Liste `SOUNDS`: Sirene, Hupen, Schiffshorn, und aus offenen Fenstern Stimmen, Geschirr und jemand, der Klavier übt.

const B := preload("res://scripts/betrieb/betrieb_balance.gd")
const FAR_VOICES := 4

var sys: BetriebSystem
var stats := {"hall": 0.0, "pub": 0.0, "far": {}}
var _wait := {}
var _far: Array = []                     # {p, left, drift}
var _pub: AudioStreamPlayer3D
var _pub_lp := 420.0
var _pubs: Array = []                    # {at, out}
var _rev: AudioEffectReverb
var _bus := -1
var _hall := 0.0
var _want := 0.0
var _probe := 0.0
var _step := 0


func setup(s: BetriebSystem) -> void:
	sys = s
	for k: String in B.SOUNDS:
		stats["far"][k] = 0
		_wait[k] = randf_range(4.0, float((B.SOUNDS[k]["gap"] as Vector2).x))
	for i in FAR_VOICES:
		var p := AudioStreamPlayer3D.new()
		p.bus = "Ambience"
		add_child(p)
		_far.append({"p": p, "left": 0.0, "drift": Vector3.ZERO})
	_pub = AudioStreamPlayer3D.new()
	_pub.bus = "Ambience"
	_pub.stream = sys.stream("bass_kneipe", true)
	_pub.unit_size = 5.0
	_pub.max_distance = B.PUB_REACH + 4.0
	_pub.volume_db = -60.0
	add_child(_pub)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/shops.json"))
	if data is Dictionary:
		for d: Dictionary in data["shops"]:
			if String(d["kind"]) in B.PUB_KINDS:
				_pubs.append(Vector3(d["door"][0], 1.4, -float(d["door"][1])))
	_bus = AudioServer.get_bus_index("Effects")
	if _bus >= 0:
		_rev = AudioEffectReverb.new()
		_rev.room_size = 0.42
		_rev.damping = 0.35
		_rev.spread = 0.7
		_rev.wet = 0.0
		_rev.dry = 1.0
		AudioServer.add_bus_effect(_bus, _rev)
		_enable(false)


func _exit_tree() -> void:
	var i := _index()
	if i >= 0:
		AudioServer.remove_bus_effect(_bus, i)


func _index() -> int:
	if _bus < 0 or _rev == null:
		return -1
	for i in AudioServer.get_bus_effect_count(_bus):
		if AudioServer.get_bus_effect(_bus, i) == _rev:
			return i
	return -1


func _enable(on: bool) -> void:
	var i := _index()
	if i >= 0 and AudioServer.is_bus_effect_enabled(_bus, i) != on:
		AudioServer.set_bus_effect_enabled(_bus, i, on)


func _indoors() -> bool:
	var f := sys.other("feel")
	return f != null and f.has_method("indoors") and bool(f.call("indoors"))


func tick(delta: float) -> void:
	var me := sys.player_pos()
	_probe -= delta
	if _probe <= 0.0:
		_probe = 0.3
		_step += 1
		_want = _passage(me)
		_listen_pub(me)
	if _hall != _want:
		_hall = move_toward(_hall, _want, delta * 1.8)
		if _rev != null:
			_rev.wet = _hall * 0.34
			_enable(_hall > 0.01)
		stats["hall"] = _hall
	for f: Dictionary in _far:
		if f["left"] > 0.0:
			f["left"] -= delta
			var p: AudioStreamPlayer3D = f["p"]
			p.global_position += (f["drift"] as Vector3) * delta
			if f["left"] <= 0.0:
				p.stop()
	if me.y < -3.0:
		return
	for k: String in B.SOUNDS:
		_wait[k] -= delta
		if _wait[k] <= 0.0:
			var d: Dictionary = B.SOUNDS[k]
			_wait[k] = randf_range((d["gap"] as Vector2).x, (d["gap"] as Vector2).y)
			var hours: Vector2 = d["hours"]
			var days: Array = d["days"]
			if GameState.hour >= hours.x and GameState.hour <= hours.y and (days.is_empty() or posmod(GameState.weekday, 7) in days):
				play_far(k)


## Wie sehr hallt es hier? Decke dicht über dem Kopf und Wände auf beiden Seiten, aber draußen: Durchfahrt, Tor, Unterführung.
func _passage(me: Vector3) -> float:
	if me.y < -3.0 or _indoors():
		return 0.0
	var space := get_world_3d().direct_space_state
	var from := me + Vector3(0, 1.5, 0)
	var up := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3(0, 6.5, 0), 1))
	if up.is_empty():
		return 0.0
	var walls := 0
	for i in 8:
		var a := TAU * float(i) / 8.0
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3(cos(a), 0, sin(a)) * 4.5, 1)).is_empty():
			walls += 1
	return clampf(float(walls - 1) / 4.0, 0.0, 1.0)


func _listen_pub(me: Vector3) -> void:
	var h := GameState.hour + (24.0 if GameState.hour < 6.0 else 0.0)
	var best := Vector3.INF
	if h >= B.PUB_HOURS.x and h < B.PUB_HOURS.y and not _indoors():
		for q: Vector3 in _pubs:
			if q.distance_to(me) < minf(best.distance_to(me), B.PUB_REACH):
				best = q
	var k := 0.0
	if best != Vector3.INF:
		k = clampf(1.0 - best.distance_to(me) / B.PUB_REACH, 0.0, 1.0)
		_pub.global_position = best
		var open := false                               # jemand steht in der Tür: die Musik kommt klar heraus
		for ped in get_tree().get_nodes_in_group("pedestrians"):
			if (ped as Node3D).global_position.distance_squared_to(best) < 2.2:
				open = true
				break
		_pub_lp = 2600.0 if open else 420.0
		_pub.attenuation_filter_cutoff_hz = move_toward(_pub.attenuation_filter_cutoff_hz, _pub_lp, 1100.0)
	stats["pub"] = k
	if k <= 0.0:
		if _pub.playing:
			_pub.stop()
		return
	_pub.volume_db = -9.0 + (3.0 if posmod(GameState.weekday, 7) in [4, 5] else 0.0)
	if not _pub.playing:
		_pub.play(randf() * 3.0)


## Spielt einen Klang der Liste an seinem Ort. false: gerade kein Platz oder kein Fenster in der Nähe.
func play_far(k: String) -> bool:
	var d: Dictionary = B.SOUNDS[k]
	var me := sys.player_pos()
	var slot := {}
	for f: Dictionary in _far:
		if f["left"] <= 0.0:
			slot = f
			break
	if slot.is_empty() or _indoors():
		return false
	var at := Vector3.INF
	var a := randf() * TAU
	var dist := randf_range((d["dist"] as Vector2).x, (d["dist"] as Vector2).y)
	match String(d["from"]):
		"river":
			at = Vector3(FeelBalance.RIVER_X + 60.0, 5.0, me.z + randf_range(-250.0, 250.0))
		"window":
			at = _window(me, d["dist"])
		_:
			at = me + Vector3(cos(a) * dist, float(d["up"]), sin(a) * dist)
	if at == Vector3.INF:
		return false
	var endless := d.has("time")
	var s := sys.stream(String(d["file"]) if not String(d["file"]).begins_with("handle") else "x", endless)
	if s == null:
		s = load("res://assets/audio/%s.ogg" % d["file"]) as AudioStream if ResourceLoader.exists("res://assets/audio/%s.ogg" % d["file"]) else null
	if s == null:
		return false
	var p: AudioStreamPlayer3D = slot["p"]
	p.stream = s
	p.volume_db = float(d["db"])
	p.max_db = float(d["db"]) + 3.0
	p.attenuation_filter_cutoff_hz = float(d["lp"])
	var far := maxf(me.distance_to(at), 10.0)
	p.unit_size = maxf(far * 0.55, 6.0)
	p.max_distance = far * 1.8
	p.pitch_scale = randf_range(0.93, 1.07) if String(d["from"]) != "window" or k != "klavier" else 1.0
	p.global_position = at
	slot["left"] = float(d.get("time", s.get_length() + 0.2))
	slot["drift"] = Vector3(-sin(a), 0, cos(a)) * float(d.get("move", 0.0))
	p.play()
	stats["far"][k] += 1
	return true


## Ein Fenster im ersten Stock oder höher in der Nähe.
func _window(me: Vector3, dist: Vector2) -> Vector3:
	var all := ShotSurface.windows()
	var c := Vector2i(floori(me.x / 4.0), floori(me.z / 4.0))
	for i in 40:
		var a := randf() * TAU
		var r := randf_range(dist.x, dist.y) / 4.0
		var list: Array = all.get(c + Vector2i(roundi(cos(a) * r), roundi(sin(a) * r)), [])
		if not list.is_empty():
			var w: Array = list[randi() % list.size()]
			if (w[0] as Vector3).y > 3.0:
				return (w[0] as Vector3) + Vector3(0, 0.8, 0)
	return Vector3.INF


func clear() -> void:
	for f: Dictionary in _far:
		(f["p"] as AudioStreamPlayer3D).stop()
		f["left"] = 0.0
	_pub.stop()


func load_state(_d: Dictionary) -> void:
	clear()


func cheats(add: Callable, _place: Callable) -> void:
	for k: String in ["sirene", "schiff", "klavier"]:
		add.call("Stadtbetrieb", "Klang: " + String({"sirene": "ferne Sirene", "schiff": "Schiffshorn", "klavier": "Klavier am Fenster"}[k]), func() -> String:
			return "Hör hin" if play_far(k) else "Geht hier gerade nicht")
