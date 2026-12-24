class_name BetriebSystem
extends Node
## Die Stadt arbeitet (Auftrag 69, docs/betrieb.md): Müllabfuhr, Lieferungen, Baustelle, Himmel, Klang, Wochenrhythmus. Aufbau wie `DetailsSystem`:
## Jeder Teil ist ein Node aus `BetriebBalance.PARTS` und darf fehlen. Er kann haben: setup(sys), tick(delta), clear(), cheats(add, place), save(),
## load_state(d). Abschalten: `-- --betrieb=0` alles, `-- --betrieb=service,works` nur diese.

const SAVE_ID := "betrieb"
const VOICES := 8                        # so viele einzelne Töne zugleich

var game: Node
var parts := {}
var cost := {}                           # Kurzname -> geglättete Zeit je Bild in µs
var peak := {}
var last := {}                           # Zeit im letzten Bild in µs
var staff: StaffReserve
var _ticks: Array = []
var _streams := {}
var _voices: Array[AudioStreamPlayer3D] = []


func setup(g: Node) -> void:
	game = g
	var args: Dictionary = g.get("args") if g.get("args") != null else {}
	var want := String(args.get("betrieb", "all"))
	if want == "0":
		return
	staff = StaffReserve.new()
	staff.name = "Personal"
	add_child(staff)
	staff.fill_all()
	const KIT := preload("res://scripts/betrieb/betrieb_kit.gd")
	KIT.has("")                              # Teile und Punkte beim Laden holen, nicht bei der ersten Fahrt
	KIT.data("")
	for key: String in BetriebBalance.PARTS:
		var path := String(BetriebBalance.PARTS[key]["file"])
		if (want != "all" and want != "1" and not want.split(",").has(key)) or not ResourceLoader.exists(path):
			continue
		var script := load(path) as GDScript
		if script == null:
			push_warning("Betrieb: Teil lässt sich nicht laden: %s" % path)
			continue
		var node: Node = script.new()
		node.name = "Betrieb_%s" % key
		add_child(node)
		parts[key] = node
		cost[key] = 0.0
		peak[key] = 0.0
		if node.has_method("setup"):
			node.call("setup", self)
		if node.has_method("tick"):
			_ticks.append([key, node])
	Events.on("cheats_collect", _on_cheats_collect)
	GameState.register_section(SAVE_ID, _save, _load, _reset)


func _exit_tree() -> void:
	Events.off("cheats_collect", _on_cheats_collect)


func allowed(key: String) -> bool:
	return DetailsSystem.level() <= int(BetriebBalance.PARTS[key]["level"])


func player_pos() -> Vector3:
	return game.player_pos()


## Ein anderes System des Spiels oder null.
func other(key: String) -> Node:
	var s: Dictionary = game.get("systems") if game.get("systems") != null else {}
	var n: Variant = s.get(key)
	return n if n is Node and is_instance_valid(n) else null


## Sieht der Spieler diese Stelle gerade?
func in_view(at: Vector3, far := 90.0) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	var to := at - cam.global_position
	return to.length() < 10.0 or to.length() < far and (-cam.global_transform.basis.z).dot(to.normalized()) > 0.4


func _process(delta: float) -> void:
	for t: Array in _ticks:
		last[t[0]] = 0.0
		if not allowed(t[0]):
			continue
		var t0 := Time.get_ticks_usec()
		(t[1] as Node).call("tick", delta)
		var us := float(Time.get_ticks_usec() - t0)
		last[t[0]] = us
		cost[t[0]] = lerpf(float(cost[t[0]]), us, 0.02)
		peak[t[0]] = maxf(float(peak[t[0]]), us)


# ------------------------------------------------------------------------------------------------------ Klang

func stream(sound: String, endless := false) -> AudioStream:
	var key := sound + ("*" if endless else "")
	if not _streams.has(key):
		var path := "res://assets/audio/betrieb/%s.wav" % sound if not sound.contains("/") else "res://assets/audio/%s.wav" % sound
		var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
		if endless and s is AudioStreamWAV:
			var w := (s as AudioStreamWAV).duplicate() as AudioStreamWAV
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_begin = 0
			w.loop_end = int(w.get_length() * w.mix_rate)
			s = w
		_streams[key] = s
	return _streams[key]


## Ein einzelner Ton an einem Ort. `sound` liegt in assets/audio/betrieb, mit Schrägstrich in assets/audio (zum Beispiel "feel/doorbell").
func play(sound: String, at: Vector3, db := 0.0, far := 45.0, pitch := 1.0) -> void:
	var s := stream(sound)
	if s == null or at.distance_to(player_pos()) > far * 1.2:
		return
	var p: AudioStreamPlayer3D = null
	for v in _voices:
		if not v.playing:
			p = v
			break
	if p == null:
		if _voices.size() >= VOICES:
			return
		p = AudioStreamPlayer3D.new()
		p.bus = "Effects"
		add_child(p)
		_voices.append(p)
	p.stream = s
	p.volume_db = db
	p.max_distance = far
	p.unit_size = clampf(far / 9.0, 2.0, 40.0)
	p.pitch_scale = pitch * randf_range(0.96, 1.04)
	p.global_position = at
	p.play()


## Dauerton an einem Knoten; er läuft, solange der Knoten da ist.
func loop(sound: String, parent: Node3D, db := 0.0, far := 40.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream(sound, true)
	p.volume_db = db
	p.max_distance = far
	p.unit_size = far / 9.0
	p.bus = "Effects"
	parent.add_child(p)
	if p.stream != null:
		p.play(randf() * p.stream.get_length())
	return p


## Jemand sagt etwas: Untertitel und Stimme macht `feel`, fehlt es, bleibt er stumm.
func say(who: String, text: String, ped: Pedestrian = null, at := Vector3.INF) -> void:
	var f := other("feel")
	if f != null and f.has_method("say"):
		f.call("say", who, text, ped, at)


# ------------------------------------------------------------------------------------------------------ Testmenü und Spielstand

func _on_cheats_collect(d: Dictionary) -> void:
	for key: String in parts:
		if (parts[key] as Node).has_method("cheats"):
			parts[key].call("cheats", d["add"], d["place"])


func _save() -> Dictionary:
	var out := {}
	for key: String in parts:
		if (parts[key] as Node).has_method("save"):
			out[key] = parts[key].call("save")
	return out


func _load(d: Dictionary) -> void:
	for key: String in parts:
		if (parts[key] as Node).has_method("load_state"):
			parts[key].call("load_state", d.get(key, {}))


func _reset() -> void:
	for key: String in parts:
		if (parts[key] as Node).has_method("clear"):
			parts[key].call("clear")
