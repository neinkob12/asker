extends Node
## Autoload "Sfx": kleine Töne, selbst erzeugt (Rauschen und Sinus als AudioStreamWAV, nichts aus dem Netz).
## `play("cash")` ohne Ort, `play_at("punch", position)` mit Ort. Namen: step, punch, hit, cash, buy, alert, thud, click, deny.

const RATE := 22050

var streams: Dictionary = {}
var players: Array[AudioStreamPlayer] = []
var enabled := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	streams["step"] = _make(0.11, func(t: float, n: float) -> float: return n * exp(-t * 38.0) * 0.55 + sin(t * 2.0 * PI * 70.0) * exp(-t * 30.0) * 0.5)
	streams["punch"] = _make(0.2, func(t: float, n: float) -> float: return n * exp(-t * 24.0) * 0.6 + sin(t * 2.0 * PI * 95.0 * exp(-t * 6.0)) * exp(-t * 14.0) * 0.9)
	streams["hit"] = _make(0.3, func(t: float, n: float) -> float: return n * exp(-t * 16.0) * 0.5 + sin(t * 2.0 * PI * 60.0 * exp(-t * 4.0)) * exp(-t * 9.0) * 1.0)
	streams["cash"] = _make(0.42, func(t: float, _n: float) -> float:
		var a := sin(t * 2.0 * PI * 1320.0) * exp(-t * 14.0)
		var b := sin((t - 0.09) * 2.0 * PI * 1760.0) * exp(-(t - 0.09) * 11.0) if t > 0.09 else 0.0
		return (a + b) * 0.45)
	streams["buy"] = _make(0.3, func(t: float, _n: float) -> float: return sin(t * 2.0 * PI * 520.0) * exp(-t * 9.0) * 0.4 + sin(t * 2.0 * PI * 780.0) * exp(-t * 8.0) * 0.25)
	streams["alert"] = _make(0.7, func(t: float, _n: float) -> float:
		var f := 640.0 if int(t / 0.175) % 2 == 0 else 860.0
		return sin(t * 2.0 * PI * f) * 0.3 * (1.0 - t / 0.7))
	streams["thud"] = _make(0.6, func(t: float, n: float) -> float: return sin(t * 2.0 * PI * 48.0 * exp(-t * 2.0)) * exp(-t * 6.0) * 1.0 + n * exp(-t * 30.0) * 0.3)
	streams["click"] = _make(0.05, func(t: float, _n: float) -> float: return sin(t * 2.0 * PI * 900.0) * exp(-t * 80.0) * 0.4)
	streams["deny"] = _make(0.22, func(t: float, _n: float) -> float: return sin(t * 2.0 * PI * 180.0) * exp(-t * 9.0) * 0.5)
	for i in 8:
		var p := AudioStreamPlayer.new()
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		p.volume_db = Balance.MASTER_VOLUME_DB
		add_child(p)
		players.append(p)


## Erzeugt einen mono 16-Bit-Ton: `fn(t, zufall)` liefert −1…1.
func _make(length: float, fn: Callable) -> AudioStreamWAV:
	var count := int(length * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in count:
		var t := float(i) / RATE
		var v: float = clampf(float(fn.call(t, rng.randf_range(-1.0, 1.0))), -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


func play(sound: String, volume_db := 0.0) -> void:
	if not enabled or not streams.has(sound):
		return
	for p in players:
		if not p.playing:
			p.stream = streams[sound]
			p.volume_db = Balance.MASTER_VOLUME_DB + volume_db
			p.play()
			return


func play_at(sound: String, where: Vector3, volume_db := 0.0) -> void:
	if not enabled or not streams.has(sound):
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = streams[sound]
	p.volume_db = Balance.MASTER_VOLUME_DB + volume_db
	p.max_distance = 40.0
	p.unit_size = 6.0
	var parent: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	parent.add_child(p)
	p.global_position = where
	p.finished.connect(p.queue_free)
	p.play()
