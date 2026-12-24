class_name TrafficEmergency
extends Node3D
## Aussehen und Klang eines Einsatzfahrzeugs im Verkehr (Auftrag 55, System `wanted`): Dachbalken mit blau (Streife, Rettung:
## blau, Feuerwehr: blau) wechselnd blinkenden Lampen, ein Streifen und eine Aufschrift an der Seite, ein einziges Licht je
## Fahrzeug (OmniLight3D, wechselt Blau und Rot, nur nachts kräftig). Die Sirene (Tatütata, hergestellt im Code, `siren_stream`) spielt
## `TrafficSirens` für alle Wagen in einem Takt (Auftrag 56). Gehört einem `TrafficBody` und wird von ihm gebaut und getaktet. Lampen und Aufschrift teilen
## sich Material und Mesh, damit die Draw Calls klein bleiben.

const FLASH_STEP := 0.09                 # s: ein Schritt des Blitzmusters (Doppelblitz je Seite, dann die andere)
const FLASH_PATTERN := [1, 0, 1, 0, 2, 0, 2, 0]   # 1 = linke Seite (blau), 2 = rechte Seite, 0 = dunkel
const FLASH_PERIOD := 0.34               # nur noch Kompatibilität (Prüfungen lesen sie)
const LIGHT_FADE_FROM := 55.0            # m bis zur Kamera
const LIGHT_RANGE := 11.0
const LIGHT_ENERGY := 2.4
const SIREN_RANGE := 170.0               # m: so weit ist die Sirene zu hören
const SIREN_UNIT := 24.0                 # m: bis hierher voll laut, danach nimmt es nach und nach ab (bei 100 m rund -12 dB)
const SIREN_DB := -6.0
const SIREN_DB_CABIN := -12.0            # im Spielerauto leiser und dumpfer
const SIREN_CUTOFF_OPEN := 4200.0        # Hz, im Freien
const SIREN_CUTOFF_CABIN := 1500.0       # Hz, im Auto (Scheiben zu)
const SIREN_RATE := 22050                # Abtastrate der erzeugten Sirene
const SIREN_SECONDS := 1.5               # Länge einer Schleife = ein Takt (zwei Töne zu je 0,75 s)
const SIREN_LOW := 440.0                 # Hz
const SIREN_HIGH := 585.0
const STRIPE_COLORS := {"police": Color(0.1, 0.22, 0.62), "ambulance": Color(0.9, 0.35, 0.05), "fire": Color(0.95, 0.95, 0.9)}
const LABELS := {"police": "POLIZEI", "ambulance": "RETTUNG", "fire": "FEUERWEHR"}
const STRIPE_LENGTH := 1.25              # Länge des Seitenstreifens als Vielfaches der halben Wagenlänge (die Enden der Karosserie verjüngen sich)
const BAR_LENGTH := 0.3                  # Tiefe des Lichtbalkens (Meter)
const BAR_SINK := 0.04                   # der Fuß sitzt so tief im Dach (das Dach ist leicht gewölbt)
static var _roof_cache: Dictionary = {}
static var _strip_cache: Dictionary = {}     # Streifen je Karosserie, einmal gebaut
## Modelle mit eigenem Streifen im Modell (kein aufgesetzter Seitenstreifen) und eigener Höhe der Aufschrift (Löschfahrzeug:
## Streifen und Leiter gehören zum Modell `firetruck`, die Aufschrift sitzt über den Rollläden).
const MODEL_HAS_STRIPE := ["firetruck", "mannschaftswagen", "rettungswagen"]
const STRIPE_Y := 0.72                   # Mitte des Streifens (Meter über der Straße), auf der Tür
const LABEL_Z := 0.15
const LABEL_Z_BY_MODEL := {"mannschaftswagen": 2.12, "rettungswagen": 1.55}     # hinter der Schiebetür, auch wenn sie offen steht
const DOOR_MODEL := {"mannschaftswagen": "res://assets/vehicles/mannschaftswagen_tuer.glb"}   # Schiebetür rechts (Auftrag 56)
const DOOR_SLIDE := 1.14                 # m, so weit gleitet das Blatt nach hinten
const DOOR_TIME := 0.7                   # s
const LABEL_HEIGHT := {"firetruck": 2.5, "mannschaftswagen": 1.13, "rettungswagen": 1.14}

static var _siren_stream: AudioStreamWAV
static var _mat_blue: StandardMaterial3D
static var _mat_red: StandardMaterial3D
static var _mat_off: StandardMaterial3D
static var _stripe_cache: Dictionary = {}

var veh: TrafficVeh
var _lamps_a: Array[MeshInstance3D] = []   # linke Seite (blau)
var _lamps_b: Array[MeshInstance3D] = []   # rechte Seite (rot beziehungsweise blau)
var _light: OmniLight3D
var _door: MeshInstance3D                 # Schiebetür (nur Mannschaftswagen)
var _opening: MeshInstance3D
var _door_t := 0.0                        # 0 zu .. 1 offen
var coat: Array[Node3D] = []              # Streifen und Aufschrift auf den Türen: gehen mit ihnen auf (`PanelRig`, Auftrag 67)
var _t := 0.0
var _siren_on := false
var _bar_pos := Vector3.ZERO
var _step := 0


## Die Sirene als geschleifte Welle: Tief und Hoch im Wechsel. Weich gemacht (Auftrag 56): wenige, leise Obertöne statt des schrillen
## fünften, jeder Ton setzt mit einer kurzen Senke neu an, und die Schleife schließt ohne Phasensprung (vorher ein Knacks je Runde).
static func siren_stream() -> AudioStreamWAV:
	if _siren_stream != null:
		return _siren_stream
	var n := int(SIREN_RATE * SIREN_SECONDS)
	var half := SIREN_SECONDS * 0.5
	var freq := PackedFloat32Array()
	freq.resize(n)
	var cycles := 0.0
	for i in n:
		var t := float(i) / float(SIREN_RATE)
		var up := smoothstep(half - 0.03, half + 0.03, t) - smoothstep(SIREN_SECONDS - 0.03, SIREN_SECONDS + 0.03, t) \
				+ (1.0 - smoothstep(-0.03, 0.03, t))
		freq[i] = lerpf(SIREN_LOW, SIREN_HIGH, up)
		cycles += freq[i] / float(SIREN_RATE)
	var fit := roundf(cycles) / cycles                   # ganze Zahl von Schwingungen je Schleife
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	for i in n:
		var t := float(i) / float(SIREN_RATE)
		var edge := minf(minf(t, SIREN_SECONDS - t), absf(t - half))
		var env := lerpf(0.35, 1.0, smoothstep(0.0, 0.07, edge))
		var sample := (sin(phase) + sin(phase * 2.0) * 0.26 + sin(phase * 3.0) * 0.14 + sin(phase * 4.0) * 0.04) * 0.5 * env
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 17000.0))
		phase += TAU * freq[i] * fit / float(SIREN_RATE)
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
			# auf dem Grill, nicht auf Höhe der weiter vorn stehenden Frontlippe (Auftrag 56)
			var grill := CarModels.nose(v.model, [Vector2(side * v.hw * 0.42, fy)] as Array[Vector2])[0]
			fl.position = Vector3(side * v.hw * 0.42, fy, -grill - 0.01 if grill > 0.5 else float(roof["front_z"]) - 0.01)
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
	# Der Streifen liegt als Folie auf dem Blech und folgt den Radkästen, die Aufschrift steht auf der Tür (Auftrag 56)
	var stripe_y: float = STRIPE_Y
	if not MODEL_HAS_STRIPE.has(v.model):
		if not _strip_cache.has(v.model):
			_strip_cache[v.model] = CarModels.flank_strip(v.model, stripe_y - 0.1, stripe_y + 0.1, v.hl * STRIPE_LENGTH * 0.5)
		var st := MeshInstance3D.new()
		st.mesh = _strip_cache[v.model]
		st.material_override = _stripe_cache[key]
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(st)
		coat.append(st)
	var flank: float = float(roof["side_x"]) if float(roof["side_x"]) > 0.3 else v.hw
	var label_z := LABEL_Z
	if not LABEL_HEIGHT.has(v.model):
		label_z = PanelCut.door_mid(v.model, LABEL_Z)      # mitten auf der Vordertür, nicht über der Fuge (Auftrag 67)
		flank = CarModels.flank(v.model, [Vector2(label_z, stripe_y)] as Array[Vector2])[0]
	for side in [-1.0, 1.0]:
		var label := Label3D.new()
		label.text = String(LABELS.get(v.kind, ""))
		label.font_size = 36
		label.pixel_size = 0.0036
		label.modulate = Color(1, 1, 1)
		label.outline_size = 0
		label.shaded = false
		label.double_sided = false
		label.position = Vector3(side * (flank + 0.03), float(LABEL_HEIGHT.get(v.model, stripe_y)), float(LABEL_Z_BY_MODEL.get(v.model, 0.0 if LABEL_HEIGHT.has(v.model) else label_z)))
		label.rotation.y = PI * 0.5 if side > 0.0 else -PI * 0.5
		add_child(label)
		coat.append(label)
	if v.model == "mannschaftswagen":            # Schrift auch am Heck
		var back := Label3D.new()
		back.text = String(LABELS.get(v.kind, ""))
		back.font_size = 36
		back.pixel_size = 0.0036
		back.outline_size = 0
		back.shaded = false
		back.double_sided = false
		back.position = Vector3(-0.42, float(LABEL_HEIGHT[v.model]), 3.0)
		add_child(back)
	# Feuerwehr: Leiter auf dem Dach, hinten (liest sich als Feuerwehrwagen, nicht als Kastenwagen)
	if v.kind == "fire" and v.model != "firetruck":      # das Löschfahrzeug hat seine Leiter im Modell
		_add_ladder(roof)
	if DOOR_MODEL.has(v.model):
		_build_door(v)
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


## Schiebetür des Mannschaftswagens: das Blatt liegt in geschlossener Lage auf der Karosserie, dahinter der dunkle Einstieg.
func _build_door(v: TrafficVeh) -> void:
	var scene := (load(String(DOOR_MODEL[v.model])) as PackedScene).instantiate()
	for part in ["Opening", "Door"]:
		var mi := scene.find_child(part, true, false) as MeshInstance3D
		mi.get_parent().remove_child(mi)
		mi.owner = null
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		if part == "Door":
			_door = mi
			for i in mi.mesh.get_surface_count():
				if mi.mesh.surface_get_material(i).resource_name == "door":
					mi.set_surface_override_material(i, Mats.paint(v.paint if v.paint != Color.GRAY else Color(0.86, 0.89, 0.95)))     # derselbe Lack wie die Karosserie
		else:
			_opening = mi
			_opening.visible = false
	scene.free()


func _move_door(delta: float) -> void:
	var goal := 1.0 if veh.door_open else 0.0
	if _door_t == goal:
		return
	_door_t = move_toward(_door_t, goal, delta / DOOR_TIME)
	_opening.visible = _door_t > 0.0
	var k := smoothstep(0.0, 1.0, _door_t)
	_door.position = Vector3(0.045 * minf(_door_t * 5.0, 1.0), 0.0, DOOR_SLIDE * k)


## Jedes Bild: Lampen und Licht folgen dem Zustand `veh.siren` (ein Wrack blinkt nicht mehr).
func tick(delta: float) -> void:
	if veh == null:
		return
	if _door != null:
		_move_door(delta)
	var on := veh.siren and not (veh.state == "wreck" and veh.hazard)      # eine Straßensperre steht als „wreck“ ohne Warnblinker: sie blinkt weiter
	if on != _siren_on:
		_siren_on = on
		if on:
			_t = FLASH_STEP                     # das erste Muster gleich im nächsten Schritt
			_step = 0
			_t += float(absi(veh.id) % 7) * -0.045      # Blaulichter dürfen leicht versetzt blitzen
		else:
			_set_lamps(0)
			_light.light_energy = 0.0
	if not on:
		return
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


## `side`: 0 dunkel, 1 linke Seite blau, 2 rechte Seite (Polizei rot, sonst blau).
func _set_lamps(side: int) -> void:
	for l in _lamps_a:
		l.material_override = _mat_blue if side == 1 else _mat_off
	for l in _lamps_b:
		l.material_override = (_mat_red if veh.kind == "police" else _mat_blue) if side == 2 else _mat_off


## Läuft das Blaulicht (für Prüfungen). Welche Sirene man hört, weiß `TrafficSirens`.
func light_active() -> bool:
	return _siren_on
