class_name CarSounds
extends RefCounted
## Kurze Töne der Autodetails (Auftrag 67) aus `assets/audio/cardetails/` (oder ein ganzer Pfad), an einem Ort, höchstens `MAX` zugleich.

const DIR := "res://assets/audio/cardetails/"
const MAX := 10

static var _live: Array = []


static func play(host: Node, file: String, at: Vector3, volume_db := 0.0, reach := 45.0, pitch := 1.0) -> void:
	var path := file if file.begins_with("res://") else DIR + file + ".wav"
	_live = _live.filter(func(old: Variant) -> bool: return is_instance_valid(old))
	if _live.size() >= MAX or not host.is_inside_tree() or not ResourceLoader.exists(path):
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = load(path)
	p.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
	p.volume_db = volume_db
	p.max_distance = reach
	p.unit_size = 7.0
	p.pitch_scale = pitch * randf_range(0.94, 1.06)
	p.top_level = true
	host.add_child(p)
	p.global_position = at
	p.finished.connect(p.queue_free)
	p.play()
	_live.append(p)
