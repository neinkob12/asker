class_name HausTon
extends RefCounted
## Klänge des Systems `hausleben` (Auftrag 69): Dateien aus assets/hausleben/audio/, gebaut mit tools/build_hausleben_audio.py. Fehlt eine, bleibt es still.
## Mehrere Fassungen heißen `<name>_0`, `<name>_1` …

const MAX := 14                          # so viele Einzelklänge zugleich

static var _streams := {}
static var _count := 0


static func stream(base: String) -> AudioStream:
	if _streams.has(base):
		return _streams[base]
	var path := HauslebenBalance.SOUND_DIR + base + ".wav"
	_streams[base] = load(path) if ResourceLoader.exists(path) else null
	return _streams[base]


const ALL := ["auslage_ab", "auslage_rollen", "decke", "fegen", "fenster_auf", "fenster_zu", "giessen", "gitter_halt", "gitter_hand", "gitter_motor", "gitter_scheppern",
		"gitter_schlag", "haustuer_auf", "haustuer_zu", "klimageraet", "klopfen", "markise_guss", "markise_halt", "markise_kurbel", "markise_motor", "neon", "neon_zucken",
		"rollladen", "spruehen", "tuch_riss", "vorhang", "wischen"]

## Alles beim Laden holen (3 MB): Beim ersten Abspielen mitten im Spiel dauerte das ein langes Bild.
static func warm() -> void:
	for base: String in ALL:
		pick(base)


static func pick(base: String) -> AudioStream:
	var one := stream(base)
	if one != null:
		return one
	var n := 0
	while n < 6 and stream("%s_%d" % [base, n]) != null:
		n += 1
	return stream("%s_%d" % [base, randi() % n]) if n > 0 else null


static func at(parent: Node, base: String, where: Vector3, db := 0.0, reach := 40.0) -> void:
	var s := pick(base)
	if s == null or not Sfx.enabled or _count >= MAX:
		return
	var p := _player(s, db, reach)
	p.pitch_scale = randf_range(0.95, 1.05)
	parent.add_child(p)
	p.global_position = where
	_count += 1
	p.tree_exited.connect(func() -> void: _count -= 1)
	p.finished.connect(p.queue_free)
	p.play()


## Schleife, bis der Rufer den Knoten freigibt.
static func loop(parent: Node, base: String, where: Vector3, db := 0.0, reach := 40.0) -> AudioStreamPlayer3D:
	var s := pick(base)
	if s is AudioStreamWAV:
		s = s.duplicate()
		(s as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
		(s as AudioStreamWAV).loop_end = roundi(s.get_length() * (s as AudioStreamWAV).mix_rate)
	var p := _player(s, db, reach)
	parent.add_child(p)
	p.global_position = where
	if s != null and Sfx.enabled:
		p.play()
	return p


static func _player(s: AudioStream, db: float, reach: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.bus = "Effects" if AudioServer.get_bus_index("Effects") != -1 else "Master"
	p.volume_db = db
	p.max_distance = reach
	p.unit_size = 5.0
	return p
