class_name TrafficEmergency
extends Node3D
## Aussehen und Klang eines Einsatzfahrzeugs im Verkehr (Auftrag 55, System `wanted`): Dachbalken mit blau (Streife, Rettung:
## blau, Feuerwehr: blau) wechselnd blinkenden Lampen, ein Streifen und eine Aufschrift an der Seite, ein einziges Licht je
## Fahrzeug (OmniLight3D, wechselt Blau und Rot, nur nachts kräftig) und die Sirene (Tatütata, hergestellt im Code, ein
## `AudioStreamPlayer3D`). Gehört einem `TrafficBody` und wird von ihm gebaut und getaktet. Lampen und Aufschrift teilen
## sich Material und Mesh, damit die Draw Calls klein bleiben.

const FLASH_STEP := 0.09                 # s: ein Schritt des Blitzmusters (Doppelblitz je Seite, dann die andere)
const FLASH_PATTERN := [1, 0, 1, 0, 2, 0, 2, 0]   # 1 = linke Seite (blau), 2 = rechte Seite, 0 = dunkel
const FLASH_PERIOD := 0.34               # nur noch Kompatibilität (Prüfungen lesen sie)
const LIGHT_FADE_FROM := 55.0            # m bis zur Kamera
const LIGHT_RANGE := 11.0
const LIGHT_ENERGY := 2.4
const SIREN_RANGE := 170.0               # m: so weit ist die Sirene zu hören
const SIREN_UNIT := 30.0                 # m: bis hierher voll laut, danach nimmt es nach und nach ab (bei 100 m rund -10 dB)
const SIREN_DB := -2.0
const SIREN_DB_CABIN := -7.0             # im Spielerauto leiser und dumpfer
const SIREN_CUTOFF_OPEN := 6500.0        # Hz, im Freien
const SIREN_CUTOFF_CABIN := 1500.0       # Hz, im Auto (Scheiben zu)
const SIREN_RATE := 22050                # Abtastrate der erzeugten Sirene
const SIREN_SECONDS := 2.0               # Länge einer Schleife (zwei Töne, eine Sekunde je Ton)
const SIREN_LOW := 440.0                 # Hz
const SIREN_HIGH := 587.0
const STRIPE_COLORS := {"police": Color(0.1, 0.22, 0.62), "ambulance": Color(0.9, 0.35, 0.05), "fire": Color(0.95, 0.95, 0.9)}
const LABELS := {"police": "POLIZEI", "ambulance": "RETTUNG", "fire": "FEUERWEHR"}
const STRIPE_LENGTH := 1.25              # Länge des Seitenstreifens als Vielfaches der halben Wagenlänge (die Enden der Karosserie verjüngen sich)
const BAR_LENGTH := 0.3                  # Tiefe des Lichtbalkens (Meter)
const BAR_SINK := 0.04                   # der Fuß sitzt so tief im Dach (das Dach ist leicht gewölbt)
static var _roof_cache: Dictionary = {}
## Modelle mit eigenem Streifen im Modell (kein aufgesetzter Seitenstreifen) und eigener Höhe der Aufschrift (Löschfahrzeug:
## Streifen und Leiter gehören zum Modell `firetruck`, die Aufschrift sitzt über den Rollläden).
const MODEL_HAS_STRIPE := ["firetruck"]
const LABEL_HEIGHT := {"firetruck": 2.5}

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
var _siren_on := false
var _bar_pos := Vector3.ZERO
var _step := 0
var _cabin := false
var _cabin_check := 0.0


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
		var sample := sin(phase) * 0.5 + sin(phase * 2.0) * 0.18 + sin(phase * 3.0) * 0.16 + sin(phase * 5.0) * 0.07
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


## Dach, Front und Maße der Karosserie, gemessen an den Eckpunkten des Modells (nicht geraten): `top` (Dachhöhe), `roof_z0/z1`
## (flache Dachfläche von vorn nach hinten, vorn ist -Z), `roof_half_w` (halbe Breite der flachen Fläche), `front_z`, `front_h`
## (Höhe der Haubenkante vorn). Je Modell einmal.
## Leiter auf dem Dach eines Feuerwehrwagens: zwei Holme und Sprossen, nach hinten versetzt, alles Grundformen.
func _add_ladder(roof: Dictionary) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.78, 0.78, 0.76)
	mat.metallic = 0.6
	mat.roughness = 0.4
	var top: float = float(roof["top"])
	var roof_len: float = float(roof["roof_z1"]) - float(roof["roof_z0"])
	var len_l := maxf(roof_len * 0.6, 1.4)
	var z := float(roof["roof_z0"]) + roof_len * 0.68
	var half := float(roof["roof_half_w"]) * 0.7
	var base := top + 0.04
	for sx in [-half, half]:
		var rail := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.06, 0.09, len_l)
		rail.mesh = bm
		rail.material_override = mat
		rail.position = Vector3(sx, base + 0.045, z)
		rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(rail)
	var rungs := maxi(int(len_l / 0.35), 2)
	for i in rungs:
		var rz := z - len_l * 0.5 + (float(i) + 0.5) * len_l / float(rungs)
		var rung := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(half * 2.0, 0.05, 0.05)
		rung.mesh = rm
		rung.material_override = mat
		rung.position = Vector3(0.0, base + 0.09, rz)
		rung.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(rung)


static func roof_of(model: String) -> Dictionary:
	if _roof_cache.has(model):
		return _roof_cache[model]
	var mesh := CarModels.merged(model)
	var top := 0.0
	var front_z := 99.0
	var verts: Array[PackedVector3Array] = []           # nur einmal von der Grafikkarte holen (Auftrag 56)
	for si in mesh.get_surface_count():
		verts.append(mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX])
	for list in verts:
		for v in list:
			top = maxf(top, v.y)
			front_z = minf(front_z, v.z)
	var z0 := 99.0
	var z1 := -99.0
	var hw := 0.0
	var front_h := 0.0
	var side_x := 0.0
	for list in verts:
		for v in list:
			if v.y > 0.55 and v.y < 0.92 and absf(v.z) < 1.4:
				side_x = maxf(side_x, absf(v.x))     # Flanke auf Türhöhe (ohne Spiegel und Radkästen darüber)
			if v.y > top - 0.05:
				z0 = minf(z0, v.z)
				z1 = maxf(z1, v.z)
				hw = maxf(hw, absf(v.x))
			if v.z < front_z + 0.15:
				front_h = maxf(front_h, v.y)
	var info := {"top": top, "roof_z0": z0, "roof_z1": z1, "roof_half_w": hw, "front_z": front_z, "front_h": front_h, "side_x": side_x}
	_roof_cache[model] = info
	return info


static func _materials() -> void:
	if _mat_blue != null:
		return
	_mat_blue = _lamp_material(Color(0.1, 0.3, 1.0))
	_mat_red = _lamp_material(Color(1.0, 0.12, 0.08))
	_mat_off = _lamp_material(Color(0.07, 0.09, 0.16), 0.0)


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
	var roof := roof_of(v.model)
	var top: float = roof["top"]
	var roof_len: float = float(roof["roof_z1"]) - float(roof["roof_z0"])
	# Mitte der flachen Dachfläche; auf einem langen Dach (Kastenwagen) im vorderen Drittel
	var bar_z: float = (float(roof["roof_z0"]) + float(roof["roof_z1"])) * 0.5 if roof_len < 2.0 else float(roof["roof_z0"]) + roof_len * 0.3
	var bar_w := clampf(float(roof["roof_half_w"]) * 2.0 + 0.2, 0.7, v.hw * 1.0)
	var h := top - BAR_SINK                  # Unterkante des Balkens
	var bar_mat := StandardMaterial3D.new()
	bar_mat.albedo_color = Color(0.1, 0.1, 0.12)
	var bar := MeshInstance3D.new()
	var bar_mesh := BoxMesh.new()
	bar_mesh.size = Vector3(bar_w, 0.07, BAR_LENGTH)
	bar.mesh = bar_mesh
	bar.material_override = bar_mat
	bar.position = Vector3(0.0, h + 0.035, bar_z)
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bar)
	_bar_pos = Vector3(0.0, h + 0.07, bar_z)
	for side in [-1.0, 1.0]:
		var lamp := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(bar_w * 0.46, 0.12, BAR_LENGTH * 0.86)
		lamp.mesh = lm
		lamp.material_override = _mat_off
		lamp.position = Vector3(side * bar_w * 0.24, h + 0.07 + 0.06, bar_z)
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(lamp)
		if side < 0.0:
			_lamps_a.append(lamp)
		else:
			_lamps_b.append(lamp)
	# Frontblitzer im Kühlergrill (nur Polizei und Rettung): zwei kleine Leuchten vorn, wechseln mit dem Balken
	if v.kind == "police" or v.kind == "ambulance":
		var fy: float = float(roof["front_h"]) * 0.62
		for side in [-1.0, 1.0]:
			var fl := MeshInstance3D.new()
			var fm := BoxMesh.new()
			fm.size = Vector3(0.22, 0.07, 0.04)
			fl.mesh = fm
			fl.material_override = _mat_off
			fl.position = Vector3(side * v.hw * 0.42, fy, float(roof["front_z"]) - 0.01)
			fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(fl)
			if side < 0.0:
				_lamps_a.append(fl)
			else:
				_lamps_b.append(fl)
	# Streifen an beiden Seiten und Aufschrift
	var stripe_color: Color = STRIPE_COLORS.get(v.kind, Color.WHITE)
	var key := v.kind
	if not _stripe_cache.has(key):
		var sm := StandardMaterial3D.new()
		sm.albedo_color = stripe_color
		sm.roughness = 0.5
		_stripe_cache[key] = sm
	for side in [-1.0, 1.0]:
		var flank: float = float(roof["side_x"]) if float(roof["side_x"]) > 0.3 else v.hw
		if not MODEL_HAS_STRIPE.has(v.model):
			var st := MeshInstance3D.new()
			var stm := BoxMesh.new()
			stm.size = Vector3(0.03, 0.2, v.hl * STRIPE_LENGTH)
			st.mesh = stm
			st.material_override = _stripe_cache[key]
			st.position = Vector3(side * (flank + 0.005), 0.78, 0.0)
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
		label.position = Vector3(side * (flank + 0.03), float(LABEL_HEIGHT.get(v.model, 1.03)), 0.0)
		label.rotation.y = PI * 0.5 if side > 0.0 else -PI * 0.5
		add_child(label)
	# Feuerwehr: Leiter auf dem Dach, hinten (liest sich als Feuerwehrwagen, nicht als Kastenwagen)
	if v.kind == "fire" and v.model != "firetruck":      # das Löschfahrzeug hat seine Leiter im Modell
		_add_ladder(roof)
	_light = OmniLight3D.new()
	_light.omni_range = LIGHT_RANGE
	_light.light_energy = 0.0
	_light.light_color = Color(0.25, 0.4, 1.0)
	_light.shadow_enabled = false
	_light.distance_fade_enabled = true      # Auftrag 56: ferne Blaulichter leuchten nur noch selbst, ohne die Umgebung anzustrahlen
	_light.distance_fade_begin = LIGHT_FADE_FROM
	_light.distance_fade_length = 15.0
	_light.position = _bar_pos + Vector3(0.0, 0.45, 0.0)
	add_child(_light)
	_siren = AudioStreamPlayer3D.new()
	_siren.stream = siren_stream()
	_siren.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
	_siren.unit_size = SIREN_UNIT
	_siren.max_distance = SIREN_RANGE
	_siren.volume_db = SIREN_DB
	_siren.position = _bar_pos
	_siren.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_IDLE_STEP
	_siren.attenuation_filter_cutoff_hz = SIREN_CUTOFF_OPEN
	add_child(_siren)


## Jedes Bild: Lampen wechseln, Licht und Sirene folgen dem Zustand `veh.siren` (ein Wrack blinkt und heult nicht mehr).
func tick(delta: float) -> void:
	if veh == null:
		return
	var on := veh.siren and veh.state != "wreck"
	if on != _siren_on:
		_siren_on = on
		if on:
			_t = FLASH_STEP                     # das erste Muster gleich im nächsten Schritt
			_step = 0
			if _siren != null and not _siren.playing:
				_siren.play(fmod(float(veh.id) * 0.37, SIREN_SECONDS))
		else:
			if _siren != null:
				_siren.stop()
			_set_lamps(0)
			_light.light_energy = 0.0
	if not on:
		return
	_cabin_check -= delta
	if _cabin_check <= 0.0:
		_cabin_check = 0.4
		_update_cabin()
	_t += delta
	if _t >= FLASH_STEP:
		_t = 0.0
		var side: int = FLASH_PATTERN[_step % FLASH_PATTERN.size()]
		_step += 1
		_set_lamps(side)
		if side == 0:
			_light.light_energy = 0.0
		else:
			_light.light_color = Color(0.25, 0.4, 1.0) if side == 1 else (Color(1.0, 0.2, 0.15) if veh.kind == "police" else Color(0.25, 0.4, 1.0))
			_light.light_energy = LIGHT_ENERGY


## Sitzt der Spieler in einem Auto, klingt die Sirene leiser und dumpfer (Scheiben zu).
func _update_cabin() -> void:
	if not is_inside_tree():
		return
	var pl: Node = get_tree().get_first_node_in_group("player")   # ohne Typ Player: sonst hängt dieses Skript an player.gd (GameState)
	var cabin: bool = pl != null and "active" in pl and not bool(pl.get("active"))
	if cabin == _cabin or _siren == null:
		return
	_cabin = cabin
	_siren.volume_db = SIREN_DB_CABIN if cabin else SIREN_DB
	_siren.attenuation_filter_cutoff_hz = SIREN_CUTOFF_CABIN if cabin else SIREN_CUTOFF_OPEN


## `side`: 0 dunkel, 1 linke Seite blau, 2 rechte Seite (Polizei rot, sonst blau).
func _set_lamps(side: int) -> void:
	for l in _lamps_a:
		l.material_override = _mat_blue if side == 1 else _mat_off
	for l in _lamps_b:
		l.material_override = (_mat_red if veh.kind == "police" else _mat_blue) if side == 2 else _mat_off


## Ist die Sirene an (für Prüfungen).
func siren_active() -> bool:
	return _siren_on and _siren != null and _siren.playing
