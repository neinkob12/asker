class_name TrafficEmergency
extends Node3D
## Aussehen und Klang eines Einsatzfahrzeugs im Verkehr (Auftrag 55, System `wanted`): Dachbalken mit blau (Streife, Rettung:
## blau, Feuerwehr: blau) wechselnd blinkenden Lampen, ein Streifen und eine Aufschrift an der Seite, ein einziges Licht je
## Fahrzeug (OmniLight3D, wechselt Blau und Rot, nur nachts kräftig) und die Sirene (Tatütata, hergestellt im Code, ein
## `AudioStreamPlayer3D`). Gehört einem `TrafficBody` und wird von ihm gebaut und getaktet. Lampen und Aufschrift teilen
## sich Material und Mesh, damit die Draw Calls klein bleiben.

const FLASH_PERIOD := 0.34               # s: so oft wechselt das Blaulicht die Seite
const LIGHT_RANGE := 11.0
const LIGHT_ENERGY := 2.4
const SIREN_RANGE := 150.0               # m: so weit ist die Sirene zu hören
const SIREN_UNIT := 14.0
const SIREN_DB := -4.0
const SIREN_RATE := 22050                # Abtastrate der erzeugten Sirene
const SIREN_SECONDS := 3.2               # Länge einer Schleife (zwei Tonfolgen)
const SIREN_LOW := 440.0                 # Hz
const SIREN_HIGH := 587.0
const STRIPE_COLORS := {"police": Color(0.1, 0.22, 0.62), "ambulance": Color(0.9, 0.35, 0.05), "fire": Color(0.95, 0.95, 0.9)}
const LABELS := {"police": "POLIZEI", "ambulance": "RETTUNG", "fire": "FEUERWEHR"}
const BAR_HEIGHT := {"limousine": 1.48, "van": 2.42}

static var _siren_stream: AudioStreamWAV
static var _mat_blue: StandardMaterial3D
static var _mat_red: StandardMaterial3D
static var _mat_off: StandardMaterial3D
static var _stripe_cache: Dictionary = {}

var veh: TrafficVeh
var _lamps_a: Array[MeshInstance3D] = []   # linke Seite (blau)
var _lamps_b: Array[MeshInstance3D] = []   # rechte Seite (rot beziehungsweise blau)
var _light: OmniLight3D
var _siren: AudioStreamPlayer3D
var _t := 0.0
var _phase := false
var _siren_on := false


## Die Sirene als geschleifte Welle: Hoch und Tief im Wechsel (eine Sekunde je Ton), mit sanftem Übergang und Oberton. Wird
## einmal gebaut (rund 70.000 Abtastwerte) und von allen Fahrzeugen geteilt.
static func siren_stream() -> AudioStreamWAV:
	if _siren_stream != null:
		return _siren_stream
	var n := int(SIREN_RATE * SIREN_SECONDS)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	var cycle := SIREN_SECONDS / 2.0
	for i in n:
		var t := float(i) / float(SIREN_RATE)
		# Tonhöhe: Rechteckwechsel mit weichem Übergang (0,12 s)
		var u := fmod(t, cycle) / cycle
		var edge := smoothstep(0.0, 0.12 / cycle, u) - smoothstep(0.5, 0.5 + 0.12 / cycle, u)
		var f := lerpf(SIREN_LOW, SIREN_HIGH, edge)
		phase += TAU * f / float(SIREN_RATE)
		var sample := sin(phase) * 0.55 + sin(phase * 2.0) * 0.22 + sin(phase * 3.0) * 0.08
		var v := int(clampf(sample, -1.0, 1.0) * 14000.0)
		data.encode_s16(i * 2, v)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SIREN_RATE
	w.stereo = false
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	_siren_stream = w
	return w


static func _materials() -> void:
	if _mat_blue != null:
		return
	_mat_blue = _lamp_material(Color(0.1, 0.3, 1.0))
	_mat_red = _lamp_material(Color(1.0, 0.12, 0.08))
	_mat_off = _lamp_material(Color(0.05, 0.06, 0.1), 0.0)


static func _lamp_material(c: Color, energy := 3.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.emission_enabled = energy > 0.0
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


func setup(v: TrafficVeh) -> void:
	veh = v
	name = "Einsatz"
	_materials()
	var h: float = BAR_HEIGHT.get(v.model, 1.5)
	# Dachbalken: zwei Lampen links und rechts
	var bar_mat := StandardMaterial3D.new()
	bar_mat.albedo_color = Color(0.1, 0.1, 0.12)
	var bar := MeshInstance3D.new()
	var bar_mesh := BoxMesh.new()
	bar_mesh.size = Vector3(v.hw * 1.15, 0.08, 0.3)
	bar.mesh = bar_mesh
	bar.material_override = bar_mat
	bar.position = Vector3(0.0, h + 0.02, -v.hl * 0.12)
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bar)
	for side in [-1.0, 1.0]:
		var lamp := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(v.hw * 0.5, 0.14, 0.26)
		lamp.mesh = lm
		lamp.material_override = _mat_off
		lamp.position = Vector3(side * v.hw * 0.3, h + 0.1, -v.hl * 0.12)
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(lamp)
		if side < 0.0:
			_lamps_a.append(lamp)
		else:
			_lamps_b.append(lamp)
	# Streifen an beiden Seiten und Aufschrift
	var stripe_color: Color = STRIPE_COLORS.get(v.kind, Color.WHITE)
	var key := v.kind
	if not _stripe_cache.has(key):
		var sm := StandardMaterial3D.new()
		sm.albedo_color = stripe_color
		sm.roughness = 0.5
		_stripe_cache[key] = sm
	for side in [-1.0, 1.0]:
		var st := MeshInstance3D.new()
		var stm := BoxMesh.new()
		stm.size = Vector3(0.03, 0.2, v.hl * 1.7)
		st.mesh = stm
		st.material_override = _stripe_cache[key]
		st.position = Vector3(side * (v.hw + 0.005), 0.78, 0.0)
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(st)
		var label := Label3D.new()
		label.text = String(LABELS.get(v.kind, ""))
		label.font_size = 36
		label.pixel_size = 0.0036
		label.modulate = Color(1, 1, 1) if v.kind != "ambulance" else Color(0.9, 0.3, 0.05)
		label.outline_size = 0
		label.shaded = false
		label.double_sided = false
		label.position = Vector3(side * (v.hw + 0.03), 1.03, 0.0)
		label.rotation.y = PI * 0.5 if side > 0.0 else -PI * 0.5
		add_child(label)
	_light = OmniLight3D.new()
	_light.omni_range = LIGHT_RANGE
	_light.light_energy = 0.0
	_light.light_color = Color(0.25, 0.4, 1.0)
	_light.shadow_enabled = false
	_light.position = Vector3(0.0, h + 0.5, -v.hl * 0.12)
	add_child(_light)
	_siren = AudioStreamPlayer3D.new()
	_siren.stream = siren_stream()
	_siren.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
	_siren.unit_size = SIREN_UNIT
	_siren.max_distance = SIREN_RANGE
	_siren.volume_db = SIREN_DB
	_siren.position = Vector3(0.0, h, 0.0)
	add_child(_siren)


## Jedes Bild: Lampen wechseln, Licht und Sirene folgen dem Zustand `veh.siren`.
func tick(delta: float) -> void:
	if veh == null:
		return
	var on := veh.siren
	if on != _siren_on:
		_siren_on = on
		if on:
			if _siren != null and not _siren.playing:
				_siren.play(fmod(float(veh.id) * 0.37, SIREN_SECONDS))
		else:
			if _siren != null:
				_siren.stop()
			_set_lamps(false, false)
			_light.light_energy = 0.0
	if not on:
		return
	_t += delta
	if _t >= FLASH_PERIOD:
		_t = 0.0
		_phase = not _phase
		_set_lamps(_phase, not _phase)
		_light.light_color = Color(0.25, 0.4, 1.0) if _phase else (Color(1.0, 0.2, 0.15) if veh.kind == "police" else Color(0.25, 0.4, 1.0))
		_light.light_energy = LIGHT_ENERGY
	# Tonhöhe leicht nach Tempo (Doppler-Eindruck kommt vom Spieler selbst)


func _set_lamps(a_on: bool, b_on: bool) -> void:
	for l in _lamps_a:
		l.material_override = _mat_blue if a_on else _mat_off
	for l in _lamps_b:
		l.material_override = (_mat_red if veh.kind != "ambulance" and veh.kind != "fire" else _mat_blue) if b_on else _mat_off


## Ist die Sirene an (für Prüfungen).
func siren_active() -> bool:
	return _siren_on and _siren != null and _siren.playing
