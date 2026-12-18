class_name CryVoice
extends Node
## Der Schrei eines Getroffenen (Auftrag 55, Strang „gore“): ein kurzer, vokalischer Laut ohne Wort („Aah!“), im Code erzeugt
## (Sägezahn als Stimmband, zwei Formanten, fallende Tonhöhe, Vibrato, Hauch). Keine Datei, kein Wort, nichts Anhaltendes: etwa
## eine halbe Sekunde, leise gemischt. Drei Stimmen (tief, mittel, hoch) werden einmal gerechnet und reihum gespielt.
## `played` merkt sich die letzten Laute (Prüfskripte); ohne Ton (`Sfx.enabled` aus) bleibt es still.

const RATE := 22050
const DURATION := 0.46
const POOL := 4
## Grundton am Anfang (Hz), erster und zweiter Formant (Hz), Hauchanteil.
const VOICES := [
	{"f0": 118.0, "f1": 720.0, "f2": 1150.0, "breath": 0.10},
	{"f0": 165.0, "f1": 780.0, "f2": 1250.0, "breath": 0.12},
	{"f0": 245.0, "f1": 850.0, "f2": 1400.0, "breath": 0.14},
]

var played: Array = []
var _streams: Array = []
var _players: Array[AudioStreamPlayer3D] = []
var _next := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = GoreBalance.SEED + 7
	var bus := "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
	for i in POOL:
		var p := AudioStreamPlayer3D.new()
		p.bus = bus
		p.unit_size = 7.0
		p.max_distance = GoreBalance.CRY_RANGE * 2.5
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
		p.volume_db = GoreBalance.CRY_VOLUME_DB
		add_child(p)
		_players.append(p)
	set_process(true)


## Die Stimmen werden nach dem Start nacheinander gerechnet (je Bild eine, etwa 6 ms), damit der erste Schrei nicht ruckelt.
func _process(_delta: float) -> void:
	if _streams.size() < VOICES.size():
		_streams.append(make_stream(VOICES[_streams.size()]))
	else:
		set_process(false)


## Spielt einen Schrei an `pos`. `kind` ist die Art ("help"); `voice` wählt die Stimme (−1 = reihum).
func play(pos: Vector3, kind := "help", voice := -1) -> void:
	played.append(kind)
	if played.size() > 40:
		played.pop_front()
	if not Sfx.enabled or _players.is_empty():
		return
	if _streams.is_empty():
		_streams.append(make_stream(VOICES[0]))
	var i := voice if voice >= 0 else _rng.randi() % _streams.size()
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _streams[i % _streams.size()]
	p.global_position = pos
	p.pitch_scale = _rng.randf_range(0.94, 1.06)
	p.play()


## Rechnet einen Schrei als 16-Bit-Strom. Zwei Zweipol-Resonatoren (Formanten) hinter einem Sägezahn.
static func make_stream(voice: Dictionary) -> AudioStreamWAV:
	var n := int(RATE * DURATION)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(float(voice["f0"]) * 10.0)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var f0 := float(voice["f0"])
	var f1 := float(voice["f1"])
	var f2 := float(voice["f2"])
	var breath := float(voice["breath"])
	# Resonator: y = a·x + b1·y1 + b2·y2, Bandbreite 90 bzw. 130 Hz
	var c1 := _resonator(f1, 90.0)
	var c2 := _resonator(f2, 130.0)
	var y1a := 0.0
	var y1b := 0.0
	var y2a := 0.0
	var y2b := 0.0
	var phase := 0.0
	for k in n:
		var t := float(k) / float(n)
		var f := f0 * (1.0 + 0.14 * sin(t * 2.2) - 0.30 * t) * (1.0 + 0.025 * sin(float(k) / RATE * TAU * 5.4))
		phase = fposmod(phase + f / RATE, 1.0)
		var src := (phase - 0.5) * 2.0 + rng.randf_range(-1.0, 1.0) * breath
		var o1: float = c1[0] * src + c1[1] * y1a + c1[2] * y1b
		y1b = y1a
		y1a = o1
		var o2: float = c2[0] * src + c2[1] * y2a + c2[2] * y2b
		y2b = y2a
		y2a = o2
		var env := minf(t / 0.05, 1.0) * pow(1.0 - t, 1.4)
		samples[k] = (o1 + 0.6 * o2) * env
	var peak := 0.0001
	for s in samples:
		peak = maxf(peak, absf(s))
	var data := PackedByteArray()
	data.resize(n * 2)
	for k in n:
		data.encode_s16(k * 2, int(clampf(samples[k] / peak * 0.8, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


## Koeffizienten [a, b1, b2] eines Zweipol-Bandpasses (Klatt-Resonator) für Mitte `f` und Bandbreite `bw` in Hz.
static func _resonator(f: float, bw: float) -> Array:
	var r := exp(-PI * bw / RATE)
	var b1 := 2.0 * r * cos(TAU * f / RATE)
	var b2 := -r * r
	var a := 1.0 - b1 - b2
	return [a, b1, b2]
