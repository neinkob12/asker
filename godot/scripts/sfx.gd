extends Node
## Autoload "Sfx": Klänge aus `res://assets/audio/` (erzeugt von tools/build_audio.py, dazu freie Aufnahmen von Kenney, siehe
## assets/LIZENZ.md). Jeder Klang hat mehrere Varianten, dazu kleine Zufallsabweichungen in Tonhöhe und Lautstärke.
##
## Aufrufe: `play("cash")` ohne Ort, `play_at("punch", position)` mit Ort, `step(pos, sprint)` für den Spieler (Untergrund
## aus der Bodenkachel), `npc_step(pos, speed)` für Passanten (leise, kurze Reichweite, nur nahe der Kamera).
## Namen: step, punch, hit, whoosh, block, land, cloth, cash, buy, alert, thud, click, deny.
## Busse: Master (Begrenzer), Effects, Ambience. Straßenkulisse (Verkehr fern, abends ruhiger) lässt sich ausschalten.

const DIR := "res://assets/audio/"
const SURFACES := ["pavement", "asphalt", "grass"]
## Name -> Dateien (ohne Endung). Fehlt eine Datei, bleibt der Klang still (kein Fehler).
const VARIANTS := {
	"punch": ["punch_0", "punch_1", "punch_2", "punch_3", "punch_4", "punch_5"],
	"hit": ["hit_0", "hit_1", "hit_2", "hit_3", "hit_4"],
	"whoosh": ["whoosh_0", "whoosh_1", "whoosh_2", "whoosh_3"],
	"block": ["block_0", "block_1", "block_2"],
	"land": ["land_0", "land_1", "land_2"],
	"thud": ["block_0", "block_1", "block_2"],
	"cloth": ["cloth1", "cloth2", "cloth3", "cloth4"],
	"cash": ["handleCoins", "handleCoins2"],
	"buy": ["handleCoins2"],
	"alert": ["alert"],
	"hand_metal": ["climb/hand_metal_0", "climb/hand_metal_1", "climb/hand_metal_2"],
	"hand_stone": ["climb/hand_stone_0", "climb/hand_stone_1", "climb/hand_stone_2"],
	"effort": ["climb/effort_0", "climb/effort_1", "climb/effort_2"],
	"click": ["click"],
	"deny": ["deny"],
}
## Lautstärke und Zufallsbereich je Klang: [Grundlautstärke dB, Tonhöhe ± , Lautstärke ± dB]
const TUNING := {
	"punch": [0.0, 0.07, 1.5], "hit": [0.0, 0.06, 1.5], "whoosh": [-4.0, 0.10, 2.0], "block": [-2.0, 0.06, 1.5],
	"land": [-3.0, 0.05, 1.5], "thud": [-4.0, 0.06, 1.5], "cloth": [-6.0, 0.08, 2.0], "cash": [-2.0, 0.03, 1.0],
	"buy": [-2.0, 0.03, 1.0], "alert": [0.0, 0.0, 0.0], "click": [0.0, 0.03, 1.0], "deny": [0.0, 0.0, 0.0],
	"hand_metal": [-2.0, 0.07, 1.5], "hand_stone": [-2.0, 0.07, 1.5], "effort": [-6.0, 0.05, 1.5],
}
const CELL := 1.0                 # Raster für die Untergrundsuche in Metern
const NPC_STEP_RANGE := 16.0      # weiter weg hört man Passanten nicht
const NPC_VOICES := 10

var enabled := true:
	set(v):
		enabled = v
		_apply_ambience()
var ambience_enabled := true:
	set(v):
		ambience_enabled = v
		_apply_ambience()

var _streams: Dictionary = {}                    # Name -> Array[AudioStream]
var _last: Dictionary = {}                       # Name -> zuletzt gespielte Variante (keine direkte Wiederholung)
var _players: Array[AudioStreamPlayer] = []
var _npc_players: Array[AudioStreamPlayer3D] = []
var _npc_next := 0
var _foot := 0
var _rng := RandomNumberGenerator.new()
var _day: AudioStreamPlayer
var _night: AudioStreamPlayer
var _ground_tiles: Array = []                    # { "aabb": AABB, "mesh": Mesh, "xf": Transform3D, "cache": Array }
var _ground_ready := false
var _ground_retry := 0
var _ground_scene: Node = null
var _cell_cache: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 4242
	_setup_buses()
	for key in VARIANTS:
		var list: Array = []
		for f in VARIANTS[key]:
			var s := _load(f)
			if s != null:
				list.append(s)
		_streams[key] = list
	for surf in SURFACES:
		var list: Array = []
		for i in 6:
			var s := _load("step_%s_%d" % [surf, i])
			if s != null:
				list.append(s)
		_streams["step_" + surf] = list
	for i in 8:
		var p := AudioStreamPlayer.new()
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		p.bus = "Effects"
		add_child(p)
		_players.append(p)
	for i in NPC_VOICES:
		var q := AudioStreamPlayer3D.new()
		q.bus = "Effects"
		q.max_distance = NPC_STEP_RANGE
		q.unit_size = 3.0
		q.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
		q.volume_db = -10.0
		add_child(q)
		_npc_players.append(q)
	_day = _make_loop("ambience_day")
	_night = _make_loop("ambience_night")
	_apply_ambience()


func _process(_delta: float) -> void:
	# Tag und Nacht überblenden: abends (18 bis 22 Uhr) wird der Verkehr leiser, nachts bleibt nur das Grundrauschen.
	if _day == null or not ambience_enabled or not enabled:
		return
	var h: float = GameState.hour
	var night := smoothstep(18.0, 23.0, h) if h >= 12.0 else 1.0 - smoothstep(4.0, 7.0, h)
	_day.volume_db = lerpf(-17.0, -40.0, night)
	_night.volume_db = lerpf(-60.0, -23.0, night)


func _setup_buses() -> void:
	for bus_name in ["Effects", "Ambience"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Effects"), Balance.MASTER_VOLUME_DB)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Ambience"), Balance.MASTER_VOLUME_DB)
	# Begrenzer auf Master: mehrere Schläge übereinander übersteuern nicht
	var master := AudioServer.get_bus_index("Master")
	var has_limiter := false
	for i in AudioServer.get_bus_effect_count(master):
		if AudioServer.get_bus_effect(master, i) is AudioEffectHardLimiter:
			has_limiter = true
	if not has_limiter:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -1.0
		lim.pre_gain_db = 0.0
		AudioServer.add_bus_effect(master, lim)


func _load(base: String) -> AudioStream:
	for ext in [".wav", ".ogg"]:
		var path: String = DIR + base + ext
		if ResourceLoader.exists(path):
			return load(path) as AudioStream
	return null


func _make_loop(base: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	p.bus = "Ambience"
	var s := _load(base)
	if s is AudioStreamWAV:
		var w := s as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = floori(w.data.size() / float((2 if w.format == AudioStreamWAV.FORMAT_16_BITS else 1) * (2 if w.stereo else 1)))
	p.stream = s
	add_child(p)
	return p


func _apply_ambience() -> void:
	if _day == null:
		return
	var on := ambience_enabled and enabled
	for p in [_day, _night]:
		if on and p.stream != null:
			if not p.playing:
				p.play()
		else:
			p.stop()


## Nimmt eine Variante, die nicht dieselbe wie zuletzt ist.
func _pick(key: String) -> AudioStream:
	var list: Array = _streams.get(key, [])
	if list.is_empty():
		return null
	var i := _rng.randi() % list.size()
	if list.size() > 1 and i == int(_last.get(key, -1)):
		i = (i + 1 + _rng.randi() % (list.size() - 1)) % list.size()
	_last[key] = i
	return list[i]


func _jitter(key: String, volume_db: float) -> Array:
	var t: Array = TUNING.get(key, [0.0, 0.0, 0.0])
	var pitch := 1.0 + _rng.randf_range(-t[1], t[1])
	return [pitch, t[0] + volume_db + _rng.randf_range(-t[2], t[2])]


func play(sound: String, volume_db := 0.0) -> void:
	if not enabled:
		return
	var s := _pick(sound)
	if s == null:
		return
	var j := _jitter(sound, volume_db)
	for p in _players:
		if not p.playing:
			p.stream = s
			p.pitch_scale = j[0]
			p.volume_db = j[1]
			p.play()
			return


func play_at(sound: String, where: Vector3, volume_db := 0.0) -> void:
	if not enabled:
		return
	var s := _pick(sound)
	if s == null:
		return
	var j := _jitter(sound, volume_db)
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.bus = "Effects"
	p.pitch_scale = j[0]
	p.volume_db = j[1]
	p.max_distance = 40.0
	p.unit_size = 6.0
	var parent: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	parent.add_child(p)
	p.global_position = where
	p.finished.connect(p.queue_free)
	p.play()


## Schritt des Spielers. `sprint` = schneller und etwas kräftiger; jeder zweite Schritt etwas anders (linker und rechter Fuß).
func step(where: Vector3, sprint: bool) -> void:
	if not enabled:
		return
	var s := _pick("step_" + surface_at(where))
	if s == null:
		return
	_foot = 1 - _foot
	var p := _free_player()
	if p == null:
		return
	p.stream = s
	p.pitch_scale = (1.12 if sprint else 1.0) * (1.0 + _rng.randf_range(-0.06, 0.06)) * (0.985 if _foot == 0 else 1.015)
	p.volume_db = (-3.0 if sprint else -8.0) + _rng.randf_range(-1.5, 1.0)
	p.play()


## Schritt einer Figur: leise, räumlich, nur nahe an der Kamera.
func npc_step(where: Vector3, speed: float) -> void:
	if not enabled:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_squared_to(where) > NPC_STEP_RANGE * NPC_STEP_RANGE:
		return
	var s := _pick("step_" + surface_at(where))
	if s == null:
		return
	var q := _npc_players[_npc_next]
	_npc_next = (_npc_next + 1) % _npc_players.size()
	q.stream = s
	q.global_position = where + Vector3(0, 0.1, 0)
	q.pitch_scale = (0.95 + clampf(speed, 0.0, 5.0) * 0.04) * (1.0 + _rng.randf_range(-0.07, 0.07))
	q.volume_db = -11.0 + clampf(speed, 0.0, 5.0) * 0.8 + _rng.randf_range(-1.5, 1.0)
	q.play()


func _free_player() -> AudioStreamPlayer:
	for p in _players:
		if not p.playing:
			return p
	return null


# ---------- Untergrund ----------

## "pavement", "asphalt" oder "grass" an dieser Stelle (aus den Flächen der Bodenkacheln, Raster 1 m, bei Bedarf gefüllt).
func surface_at(where: Vector3) -> String:
	if WorldDepth.is_below(where):
		return "pavement"                 # U-Bahn: Stein (Auftrag 62)
	_prepare_ground()
	var key := Vector2i(floori(where.x / CELL), floori(where.z / CELL))
	if _cell_cache.has(key):
		return _cell_cache[key]
	var result := "pavement"
	if _ground_ready:
		result = _lookup(Vector2((key.x + 0.5) * CELL, (key.y + 0.5) * CELL))
	_cell_cache[key] = result
	return result


func _prepare_ground() -> void:
	if _ground_scene != null and is_instance_valid(_ground_scene):
		return
	var now := Time.get_ticks_msec()
	if now < _ground_retry:
		return
	_ground_retry = now + 2000   # die Suche im Baum nicht bei jedem Schritt wiederholen
	var ground := get_tree().root.find_child("Ground", true, false)
	_ground_scene = ground
	_ground_tiles.clear()
	_cell_cache.clear()
	_ground_ready = false
	if ground == null:
		return
	for node in ground.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var box := mi.global_transform * mi.mesh.get_aabb()
		_ground_tiles.append({"aabb": box.grow(0.2), "mesh": mi.mesh, "xf": mi.global_transform, "cache": null})
	_ground_ready = not _ground_tiles.is_empty()


func _lookup(p: Vector2) -> String:
	var best := -1
	var found := false
	for t in _ground_tiles:
		var box: AABB = t["aabb"]
		if p.x < box.position.x or p.x > box.end.x or p.y < box.position.z or p.y > box.end.z:
			continue
		found = true
		if t["cache"] == null:
			t["cache"] = _tile_triangles(t["mesh"], t["xf"])
		for tri in t["cache"]:
			if tri["rank"] > best and _in_tri(p, tri["a"], tri["b"], tri["c"]):
				best = tri["rank"]
	if not found:
		return "pavement"
	if best == 4:
		return "grass"
	if best >= 0:
		return "pavement"
	return "asphalt"   # keine andere Fläche darüber: Fahrbahn


## Rang je Fläche (höher gewinnt): Rasen > Platz > Gehweg > Bordstein > Gleisbett; Markierung und Schienen zählen nicht.
func _rank_of(surface_name: String) -> int:
	match surface_name:
		"lawn": return 4
		"plaza": return 3
		"sidewalk": return 2
		"curb": return 1
		"trackbed": return 0
	return -1


func _tile_triangles(mesh: Mesh, xf: Transform3D) -> Array:
	var out: Array = []
	for s in mesh.get_surface_count():
		var nm: String = mesh.surface_get_name(s)
		if nm == "":
			var m := mesh.surface_get_material(s)
			nm = m.resource_name if m != null else ""
		var rank := _rank_of(nm)
		if rank < 0:
			continue
		var arr := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.is_empty():
			idx.resize(v.size())
			for i in v.size():
				idx[i] = i
		var i := 0
		while i + 2 < idx.size():
			var a := xf * v[idx[i]]
			var b := xf * v[idx[i + 1]]
			var c := xf * v[idx[i + 2]]
			out.append({"rank": rank, "a": Vector2(a.x, a.z), "b": Vector2(b.x, b.z), "c": Vector2(c.x, c.z)})
			i += 3
	return out


func _in_tri(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var d1 := (p.x - b.x) * (a.y - b.y) - (a.x - b.x) * (p.y - b.y)
	var d2 := (p.x - c.x) * (b.y - c.y) - (b.x - c.x) * (p.y - c.y)
	var d3 := (p.x - a.x) * (c.y - a.y) - (c.x - a.x) * (p.y - a.y)
	var neg := d1 < 0.0 or d2 < 0.0 or d3 < 0.0
	var pos := d1 > 0.0 or d2 > 0.0 or d3 > 0.0
	return not (neg and pos)
