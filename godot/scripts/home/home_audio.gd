class_name HomeAudio
extends RefCounted
## Klänge der Wohnung (assets/audio/home, gebaut von tools/build_home_audio.py): Tür, Tor, Schalter, Kühlschrank, Dusche. Im Raum hörbar,
## der Abspieler hängt an dem Ding, das klingt, und räumt sich selbst weg.

const DIR := "res://assets/audio/home/"
const NAMES := {"door": ["door_0", "door_1"], "gate": ["gate"], "gate_shut": ["gate_shut"], "switch": ["switch"], "fridge": ["fridge"], "shower": ["shower"]}

static var played := {}          # Name -> Anzahl (Prüfskripte)


static func play_at(node: Node3D, sound: String, volume_db := 0.0) -> void:
	played[sound] = int(played.get(sound, 0)) + 1
	var list: Array = NAMES.get(sound, [])
	if list.is_empty() or node == null or not node.is_inside_tree():
		return
	var path: String = DIR + String(list[int(played[sound]) % list.size()]) + ".wav"
	if not ResourceLoader.exists(path):
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = load(path)
	p.volume_db = volume_db
	p.max_distance = 45.0
	p.unit_size = 4.0
	p.bus = "Effects" if AudioServer.get_bus_index("Effects") != -1 else "Master"
	p.finished.connect(p.queue_free)
	node.add_child(p)
	p.play()
