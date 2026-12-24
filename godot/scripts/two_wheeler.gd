class_name TwoWheeler
extends CharacterBody3D
## Fahrrad, E-Roller und Motorrad: eigenes Fahrmodell ohne VehicleBody3D (Fahrradmodell: Lenkwinkel, Gierrate aus Tempo und Radstand, Neigung in
## Kurven). Das Rad beschleunigt durch Treten (W), rollt aus und bremst mit S; der Roller hat einen Motor und rollt weniger aus.
## Das Motorrad hat einen starken Motor, legt sich tief in die Kurve und tritt nicht.
## Die Modelle (assets/vehicles/two_wheelers.glb aus tools/build_two_wheelers.py, motorbike.glb aus tools/build_motorbike.py,
## moped.glb aus tools/build_moped.py) haben Rahmen, Räder, Gabel (lenkt) und Kurbel;
## die Teile drehen und lenken sichtbar. Der Fahrer ist eine Person aus PersonModel mit der Haltung aus `RidePose`.
## Gefahren wird über `Riding` (Eingabe, Kamera, Auf- und Absteigen); hier steht nur das Fahrzeug.

signal crashed(impact: float, collider: Object)

const SPECS := {
	"bike": {
		"title": "Fahrrad", "node": "", "max_speed": 25.0 / 3.6, "accel": 2.3, "boost_accel": 3.4, "coast": 0.55, "drag": 0.04,
		"brake": 6.0, "wheelbase": 1.06, "wheel_r": 0.34, "max_steer": 0.5, "cadence": 2.2,
		"seat": Vector3(0, 0.95, 0.2), "lean_deg": 36.0,          # Auftrag 56: so reichen die Hände an den Lenker
		"hip_lift": 0.0,
		"grip": Vector3(0.26, 0.955, -0.385), "pedal": 0.17, "pedal_y": 0.011, "axis": Vector3(0, 0.22, 0.05),
	},
	"scooter": {
		"title": "E-Roller", "node": "2", "max_speed": 21.0 / 3.6, "accel": 3.0, "boost_accel": 3.0, "coast": 1.1, "drag": 0.06,
		"brake": 6.5, "wheelbase": 0.91, "wheel_r": 0.11, "max_steer": 0.45, "cadence": 0.0,
		"seat": Vector3(0, 1.0, 0.12), "lean_deg": 20.0,
		"hip_lift": 0.0,
		"grip": Vector3(0.24, 1.05, -0.4), "pedal": 0.0, "pedal_y": 0.0, "axis": Vector3(0, 0.9, 0.04),
	},
	# Maße aus tools/build_motorbike.py (Achsen, Lenkachse, Griffe, Rasten, Sitzbank): dort ändern heißt hier mit ändern
	"motorbike": {
		"title": "Motorrad", "node": "", "scene": "res://assets/vehicles/motorbike.glb", "root": "motorbike",
		"max_speed": 115.0 / 3.6, "accel": 6.5, "boost_accel": 8.5, "coast": 0.9, "drag": 0.004,
		"brake": 8.5, "wheelbase": 1.42, "wheel_r": 0.31, "max_steer": 0.5, "cadence": 0.0,
		"seat": Vector3(0, 0.9, 0.2), "lean_deg": 26.0, "hip_lift": 0.0, "knee_out": 0.3,
		"grip": Vector3(0.33, 0.995, -0.345), "pedal": 0.0, "pedal_y": 0.0, "axis": Vector3(0, 0.9135, 0.4067),
		"foot_l": Vector3(-0.2, 0.348, 0.2), "foot_r": Vector3(0.2, 0.348, 0.2),
		"length": 2.0, "tilt": 0.9, "tilt_max": 0.7, "half_length": 1.05,
	},
	# Der Motorroller vom Straßenrand, 45 km/h; Maße aus tools/build_moped.py: dort ändern heißt hier mit ändern
	"moped": {
		"title": "Moped", "node": "", "scene": "res://assets/vehicles/moped.glb", "root": "moped",
		"max_speed": 45.0 / 3.6, "accel": 3.4, "boost_accel": 3.4, "coast": 1.0, "drag": 0.02,
		"brake": 7.0, "wheelbase": 1.13, "wheel_r": 0.22, "max_steer": 0.5, "cadence": 0.0,
		"seat": Vector3(0, 0.895, 0.3), "lean_deg": 27.0, "hip_lift": 0.0, "knee_out": 0.2,
		"grip": Vector3(0.255, 1.01, -0.293), "pedal": 0.0, "pedal_y": 0.0, "axis": Vector3(0, 0.76, 0.22),
		"foot_l": Vector3(-0.1, 0.328, -0.05), "foot_r": Vector3(0.1, 0.328, -0.05),
		"length": 1.7, "tilt": 0.9, "tilt_max": 0.6, "half_length": 0.9,
	},
}
## Gänge des Fahrrads (Auftrag 55, riders2): `dev` = Weg je Kurbelumdrehung in m (Übersetzung), `kmh` = Höchsttempo, `accel` = Faktor auf die
## Beschleunigung. Ein höherer Gang tritt sich langsamer (weniger Tritte je Meter), fährt schneller, zieht aber träge an.
## Bei Höchsttempo sind es in jedem Gang etwa 1,2 Tritte pro Sekunde. Der Roller hat einen Motor und keine Gänge.
const GEARS := [
	{"dev": 2.8, "kmh": 11.0, "accel": 1.45},
	{"dev": 4.4, "kmh": 19.0, "accel": 1.05},
	{"dev": 5.8, "kmh": 25.0, "accel": 0.8},
	{"dev": 7.2, "kmh": 31.0, "accel": 0.62},
	{"dev": 8.6, "kmh": 37.0, "accel": 0.5},
]
const DEFAULT_GEAR := 2              # Zählung ab 1
## Automatik (Auftrag 66): Wer nicht schaltet, kommt trotzdem auf 25 km/h. Sie schaltet bis Gang 3, darüber nur der Spieler.
const AUTO_TOP := 3
const AUTO_UP := 0.84                # Anteil am Höchsttempo des Gangs, ab dem sie hochschaltet
const AUTO_DOWN := 0.62              # …und am Höchsttempo des Gangs darunter, unter dem sie zurückschaltet
const AUTO_WAIT := 6.0               # so lange (s) gilt der Gang, den der Spieler gewählt hat
## Akku der E-Roller (Auftrag 66)
const BATTERY_RANGE := 2600.0        # m mit vollem Akku
const BATTERY_START := Vector2(0.2, 0.95)      # Ladung, mit der er in der Stadt steht (fest je Roller)
const BATTERY_WEAK := 0.15           # darunter wird er langsamer
const BATTERY_CRAWL := 8.0 / 3.6     # …bis auf dieses Tempo, dann ist er leer
const KICK_SPEED := 4.0 / 3.6        # leer: mit dem Fuß geschoben
const CRASH_SPEED := 4.2             # ab diesem Tempo gegen Wand, Auto oder Passant stürzt der Fahrer
const UPPER_RIDDEN := [0.8, 1.7]     # obere Kapsel von bis (m): mit Fahrer der Mensch …
const UPPER_EMPTY := [0.54, 1.06]    # … ohne ihn Sattel und Lenker
const STEP_HEIGHT := 0.2             # Bordsteine (12 cm) sind überfahrbar
const GRAVITY := 22.0
const MASK := 1 | 4 | 8 | 128        # Welt, Fahrzeuge, Leute, Festes am Straßenrand (`FindsChunks.STREET_LAYER`)
const SCENE_PATH := "res://assets/vehicles/two_wheelers.glb"
## Lack ohne eigene Angabe (Material „paint“ des Modells; im Verkehr und im Spielstand steht die Farbe am Fahrzeug)
const PAINT := {"bike": Color(0.16, 0.38, 0.54), "scooter": Color(0.86, 0.86, 0.84), "motorbike": Color(0.55, 0.07, 0.05), "moped": Color(0.38, 0.54, 0.59)}
## Ausführungen des Fahrrads mit eigenem Rahmen und eigener Gabel (Wurzel „bike_<look>“ im Modell): Drahtkorb, Weidenkorb, Mietrad mit roter Kiste, Sportrad
const LOOKS := ["korb", "weide", "miet", "sport"]
const RENT_PAINT := Color(0.91, 0.91, 0.9)
const LAY_ANGLE := 1.35              # Neigung des liegenden Fahrzeugs (rad)

static var _scenes: Dictionary = {}
static var _paints: Dictionary = {}

var kind := "bike"
var spec: Dictionary
var paint_color := Color.WHITE
var look := ""                          # Ausführung aus `LOOKS`, leer = das schlichte Rad
var model: Node3D                       # alles Sichtbare; neigt sich in Kurven
var wheel_f: Node3D
var wheel_r: Node3D
var fork: Node3D
var crank: Node3D
var stand: Node3D                       # Mittelständer (nur Moped), ausgeklappt nur im Stand
var seat: Marker3D
var grip_l: Marker3D
var grip_r: Marker3D
var foot_l: Marker3D
var foot_r: Marker3D
var rider: Node3D                       # Person (nur sichtbar, solange jemand fährt)
var ride_pose: RidePose
var mounted := false
var speed := 0.0
var steer := 0.0
var lean := 0.0
var fallen := 0.0                       # 0 steht, 1 liegt auf der Seite (nach einem Sturz)
var input_throttle := 0.0
var input_steer := 0.0                  # positiv = links
var input_boost := false
var input_hand := false                 # Leertaste: Hinterradbremse (nur der Spieler, `BikeDrift`)
var input_wheelie := false              # Strg: aufs Hinterrad (nur der Spieler, `BikeWheelie`)
var drift: BikeDrift
var wheelie: BikeWheelie
var _spin_f := 0.0                      # Tempo des Vorderrads: in der Luft dreht es nur aus
var _foot_out := Vector2.ZERO           # Fuß raus im Drift, links und rechts (0 .. 1)
var _foot_rest: Array[Vector3] = []
var gear := DEFAULT_GEAR:               # 1 bis GEARS.size() (nur Fahrrad); wer ihn setzt, schaltet die Automatik ab
	set(v):
		gear = v
		auto_gear = false
var auto_gear := false                  # schaltet selbst (nur der Spieler, `Riding.mount`)
var _auto_wait := 0.0
var charge := -1.0                      # Akku 0 .. 1 (nur E-Roller); unter 0: noch nicht festgelegt (`battery`)
var hit_velocity := Vector3.ZERO        # Tempo unmittelbar vor dem letzten Aufprall (waagerecht)
var kick := 0.0                         # nur im nächsten Schritt: Stoß nach oben (über einen Liegenden, m/s)
var hit_normal := Vector3.ZERO          # …und die Richtung, aus der das Hindernis drückt
var back := 0.0                         # Rückwärtstempo (m/s, ≥ 0): S im Stand schiebt das Rad rückwärts aus der Berührung
var stuck_time := 0.0                   # so lange drückt das Rad schon gegen etwas, ohne voranzukommen (s)
var _turn_away := 0.0                    # Drehrichtung beim Loskommen (+ links), gilt, bis das Rad frei ist
var _turn_from := 0.0                   # `stuck_time`, als sie gewählt wurde
var _wall_normal := Vector3.ZERO        # waagerechte Normale der letzten Berührung
var distance := 0.0                     # gefahrene Strecke (für Prüfungen)
var yaw_rate := 0.0
var _down_ms := 0                       # seit wann es liegt (Uhr der Engine)
var skid_velocity := Vector3.ZERO       # rutscht ohne Fahrer weiter (nach einem Sturz, `skid`), klingt von selbst ab
var skid_spin := 0.0                    # Raddrehung beim Rutschen (rad/s), klingt ab
var _shape_low: CollisionShape3D
var _shape_upper: CollisionShape3D      # stehende Kapsel (der Fahrer darüber)
var _crank_angle := 0.0
var _axis := Vector3(0, 1, 0.1).normalized()


static func _load_scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path) as PackedScene
	return _scenes[path]


## `color`: Lack; ohne Angabe die Farbe der Art aus `PAINT`.
func setup(kind_name: String, color: Color = Color(0, 0, 0, 0), look_name := "") -> void:
	kind = kind_name
	look = look_name if kind == "bike" and LOOKS.has(look_name) else ""
	paint_color = color if color.a > 0.0 else PAINT[kind_name]
	spec = SPECS[kind_name]
	drift = BikeDrift.new(kind_name)
	wheelie = BikeWheelie.new(kind_name)
	name = "%s" % spec["title"]
	add_to_group("twowheelers")
	collision_layer = 4
	collision_mask = MASK
	floor_snap_length = 0.3
	floor_max_angle = deg_to_rad(50.0)
	# Kollision: liegende Kapsel (rundet Bordsteine ab) und der Fahrer als stehende Kapsel darüber
	var low := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = float(spec.get("length", 1.6))
	low.shape = cap
	low.rotation = Vector3(deg_to_rad(90), 0, 0)
	low.position = Vector3(0, 0.3, 0.05)
	add_child(low)
	var upper := CollisionShape3D.new()
	var uc := CapsuleShape3D.new()
	uc.radius = 0.26
	uc.height = 0.9
	upper.shape = uc
	upper.position = Vector3(0, 1.25, 0.12)
	add_child(upper)
	_shape_upper = upper
	_shape_low = low
	_fit_upper()
	# Modell
	model = Node3D.new()
	model.name = "Modell"
	add_child(model)
	var scene := _load_scene(String(spec.get("scene", SCENE_PATH))).instantiate() as Node3D
	var src := scene.get_node(String(spec.get("root", "bike" if kind == "bike" else "escooter"))) as Node3D
	var own: Node3D = scene.get_node_or_null("bike_" + look) as Node3D if look != "" else null
	var suffix: String = spec["node"]
	for part in ["Frame", "WheelF", "WheelR", "Fork", "Crank", "Stand"]:
		var n := _find_part(own, part)
		if n == null:
			n = src.get_node_or_null(part + suffix) as MeshInstance3D
		if n == null:
			continue
		n.get_parent().remove_child(n)
		n.owner = null          # sonst meldet die Engine einen widersprüchlichen Besitzer (Szenenwurzel „two_wheelers“)
		n.mesh = _fix_mesh(n.mesh as ArrayMesh)
		_apply_paint(n)
		_take_part(part, n)
	scene.free()
	# Das Vorderrad hängt an der Gabel (lenkt mit), seine Lage bleibt dieselbe
	if fork != null and wheel_f != null:
		var wf_xf := wheel_f.transform
		model.remove_child(wheel_f)
		fork.add_child(wheel_f)
		wheel_f.transform = fork.transform.affine_inverse() * wf_xf
	_axis = (spec["axis"] as Vector3).normalized()
	_make_markers()


## Teil einer Ausführung. Godot hängt an doppelte Knotennamen eine Zahl an („Frame3“).
static func _find_part(from: Node3D, part: String) -> MeshInstance3D:
	if from == null:
		return null
	for c in from.get_children():
		if String(c.name).rstrip("0123456789") == part:
			return c as MeshInstance3D
	return null


func _take_part(part: String, n: MeshInstance3D) -> void:
	model.add_child(n)
	match part:
		"WheelF": wheel_f = n
		"WheelR": wheel_r = n
		"Fork": fork = n
		"Crank": crank = n
		"Stand": stand = n


func _fix_mesh(mesh: ArrayMesh) -> ArrayMesh:
	for s in mesh.get_surface_count():
		var m := mesh.surface_get_material(s) as StandardMaterial3D
		if m == null:
			continue
		if m.resource_name == "paint":         # vor der Marke: Rahmen und Schutzblech teilen sich das Material
			mesh.surface_set_material(s, Mats.paint())
			continue
		if m.has_meta("fixed"):
			continue
		m.set_meta("fixed", true)              # das Material gehört allen Fahrzeugen der Art: nur einmal anmelden
		match m.resource_name:
			"light_front":
				Mats.register_emissive(m, 0.15, 2.5)
			"light_rear":
				Mats.register_emissive(m, 0.2, 0.9)
	return mesh


## Lackflächen bekommen ein Material je Farbe (geteilt), der Rest behält das Material des Modells (Normalen stehen im Modell).
func _apply_paint(mi: MeshInstance3D) -> void:
	for s in mi.mesh.get_surface_count():
		if mi.mesh.surface_get_material(s) is ShaderMaterial:
			var key := paint_color.to_html(false)
			if not _paints.has(key):
				_paints[key] = Mats.paint(paint_color)
			mi.set_surface_override_material(s, _paints[key])


func _make_markers() -> void:
	seat = _marker("Sitz", spec["seat"], model)
	var g: Vector3 = spec["grip"]
	var host: Node3D = fork if fork != null else model
	# Griffe in Fahrzeugkoordinaten angeben und in den Raum der Gabel umrechnen (die Gabel steht bei der Anlage noch gerade)
	var fork_xf := fork.transform if fork != null else Transform3D.IDENTITY
	grip_l = _marker("GriffL", fork_xf.affine_inverse() * Vector3(-g.x, g.y, g.z), host)
	grip_r = _marker("GriffR", fork_xf.affine_inverse() * Vector3(g.x, g.y, g.z), host)
	if kind == "bike" and crank != null:
		var p: float = spec["pedal"]
		var y: float = spec["pedal_y"]
		# Das Pedal des linken Fußes (Fahrer-Links = Fahrzeug-Links = −X) liegt an einem Ende der Kurbel, das andere gegenüber
		foot_l = _marker("FussL", Vector3(-0.14, y, p), crank)
		foot_r = _marker("FussR", Vector3(0.14, y, -p), crank)
	else:
		foot_l = _marker("FussL", spec.get("foot_l", Vector3(-0.045, 0.125, 0.06)), model)
		foot_r = _marker("FussR", spec.get("foot_r", Vector3(0.045, 0.125, 0.38)), model)


func _marker(marker_name: String, pos: Vector3, parent: Node3D) -> Marker3D:
	var m := Marker3D.new()
	m.name = marker_name
	m.position = pos
	parent.add_child(m)
	return m


## Fahrer sichtbar machen oder entfernen. `look` aus PersonLook.roll.
func set_rider(look: Dictionary) -> void:
	if rider != null:
		return
	rider = PersonModel.instance(look)
	rider.rotation.y = PI                       # die Figur schaut nach +Z, das Fahrzeug nach −Z
	rider.visible = false
	model.add_child(rider)
	var sk := rider.find_child("Skeleton3D", true, false) as Skeleton3D
	var ap := rider.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap != null and ap.has_animation("Idle"):
		ap.play("Idle")
	ride_pose = RidePose.new()
	ride_pose.name = "RidePose"
	ride_pose.seat = seat
	ride_pose.grip_l = grip_l
	ride_pose.grip_r = grip_r
	ride_pose.foot_l = foot_l
	ride_pose.foot_r = foot_r
	ride_pose.lean_deg = spec["lean_deg"]
	ride_pose.hip_lift = spec["hip_lift"]
	ride_pose.knee_out = float(spec.get("knee_out", 0.12))
	sk.add_child(ride_pose)


func has_gears() -> bool:
	return kind == "bike" and RidersBalance.GEARS_ON


## Schaltet um `d` Gänge (±1) und gibt den neuen Gang zurück (am Ende der Reihe bleibt er).
func shift_gear(d: int) -> int:
	if has_gears():
		var was_auto := auto_gear or _auto_wait > 0.0
		gear = clampi(gear + d, 1, GEARS.size())
		_auto_wait = AUTO_WAIT if was_auto else 0.0
	return gear


func _shift_auto(delta: float) -> void:
	if _auto_wait > 0.0:
		_auto_wait -= delta
		if _auto_wait > 0.0:
			return
		auto_gear = true
	if not auto_gear or not has_gears():
		return
	var g := gear
	if gear < AUTO_TOP and speed > gear_max_speed() * AUTO_UP:
		g = gear + 1
	elif gear > 1 and speed < float(GEARS[gear - 2]["kmh"]) / 3.6 * AUTO_DOWN:
		g = gear - 1
	if g != gear:
		gear = g
		auto_gear = true


func has_battery() -> bool:
	return kind == "scooter"


## Ladung 0 bis 1. Beim ersten Mal steht sie fest nach dem Ort, an dem der Roller gerade ist.
func battery() -> float:
	if not has_battery():
		return 1.0
	if charge < 0.0:
		var h := absi(hash(Vector2i(roundi(global_position.x), roundi(global_position.z))))
		charge = lerpf(BATTERY_START.x, BATTERY_START.y, float(h % 1000) / 999.0)
	return charge


## Höchsttempo (m/s) im aktuellen Gang (ohne Umschalt-Kraft).
func gear_max_speed() -> float:
	if has_battery() and charge >= 0.0 and charge < BATTERY_WEAK:
		return lerpf(BATTERY_CRAWL, float(spec["max_speed"]), charge / BATTERY_WEAK) if charge > 0.0 else KICK_SPEED
	if not has_gears():
		return float(spec["max_speed"])
	return float(GEARS[gear - 1]["kmh"]) / 3.6


## Weg je Kurbelumdrehung (m); 0 = ohne Pedale.
func gear_development() -> float:
	if kind != "bike":
		return 0.0
	return float(GEARS[gear - 1]["dev"]) if has_gears() else float(spec["cadence"])


## Tritte (Kurbelumdrehungen) pro Sekunde bei Tempo `v`.
func cadence_at(v: float) -> float:
	var dev := gear_development()
	return v / dev if dev > 0.0 else 0.0


func set_mounted(on: bool) -> void:
	mounted = on
	_fit_upper()
	if stand != null:
		stand.visible = not on
	back = 0.0
	stuck_time = 0.0
	input_hand = false
	input_wheelie = false
	drift.reset()
	wheelie.reset()
	model.rotation.x = 0.0
	model.position = Vector3.ZERO
	if rider != null:
		rider.visible = on
	if on:
		fallen = 0.0
		skid_velocity = Vector3.ZERO
		skid_spin = 0.0
		remove_from_group("road_obstacles")
		model.rotation.z = 0.0
		model.position.y = 0.0
		_lying_shape(false)


## Ein Schritt Fahren (aufgerufen von `Riding` in jedem Physikbild, solange jemand fährt).
func step(delta: float) -> void:
	_shift_auto(delta)
	hit_velocity = Vector3.ZERO
	var max_v: float = gear_max_speed()
	var thr := input_throttle
	# Aufs Hinterrad (Auftrag 66): im Drift nicht; die Handbremse holt das Vorderrad herunter, statt den Drift zu beginnen
	var hand := input_hand and BikeDrift.ENABLED
	if BikeWheelie.ENABLED and (wheelie.active() or input_wheelie):
		var brake_down := hand and wheelie.up()
		wheelie.step(delta, input_wheelie and not drift.active() and not hand, input_steer, -1.0 if brake_down else thr, speed, maxf(max_v, float(spec["max_speed"]) * 1.3 if kind == "bike" else 0.0), is_on_floor())
		if brake_down:
			hand = false
			speed = move_toward(speed, 0.0, 3.0 * delta)
		if wheelie.failed != "":
			_pose_model()
			crashed.emit(speed, null)
			return
	elif not input_wheelie:
		wheelie.step(delta, false, 0.0, 0.0, speed, max_v, is_on_floor())
	if thr > 0.0 and not hand:
		var a: float = spec["boost_accel"] if input_boost else spec["accel"]
		if has_gears():
			a *= float(GEARS[gear - 1]["accel"])
		var cap_v := max_v * (1.12 if input_boost and kind == "bike" else 1.0)
		speed += a * thr * maxf(1.0 - pow(speed / cap_v, 3.0), 0.0) * delta
		if speed > cap_v and not (has_battery() and charge < BATTERY_WEAK):          # leer: Er rollt aus, statt zu bremsen
			speed = move_toward(speed, cap_v, 4.0 * delta)
		if has_battery():
			charge = maxf(battery() - speed * delta / BATTERY_RANGE, 0.0)
	if thr <= 0.0 or speed > max_v * 1.12:
		speed = move_toward(speed, 0.0, (float(spec["coast"]) + float(spec["drag"]) * speed * speed) * delta)
	if thr < 0.0:
		speed = move_toward(speed, 0.0, float(spec["brake"]) * -thr * delta)
	if drift.active() or hand:
		speed = move_toward(speed, 0.0, drift.drag(thr) * delta)
	speed = maxf(speed, 0.0)
	# Rückwärts (riders2): S im Stand schiebt das Rad langsam zurück, so kommt man von Pfosten und Wänden los
	if RidersBalance.UNSTICK_ON:
		if thr < 0.0 and speed < 0.3 and not hand:
			back = move_toward(back, RidersBalance.BACK_SPEED, 5.0 * delta)
		else:
			back = move_toward(back, 0.0, 8.0 * delta)
	# Lenken: bei Tempo schlägt der Lenker weniger ein
	var target := input_steer * float(spec["max_steer"]) / (1.0 + speed * speed * 0.035)
	steer = move_toward(steer, target, delta * (3.2 if absf(target) > absf(steer) else 4.5))
	yaw_rate = (speed - back) * tan(steer) / float(spec["wheelbase"])
	if wheelie.up():                            # nur das Hinterrad führt: weniger Lenkung, die Schräglage zieht es zur Seite
		yaw_rate = yaw_rate * lerpf(1.0, float(wheelie.spec["hold_turn"]), wheelie.share()) + wheelie.tip * BikeWheelie.TIP_TURN * wheelie.share()
	elif wheelie.wobble > 0.0:                  # nach hartem Aufsetzen schlingert der Lenker
		yaw_rate += sin(wheelie.wobble * 26.0) * wheelie.wobble * 0.9
	# Festgefahren (riders2): Das Rad dreht sich über das Vorderrad weg, auch ohne Tempo; ohne Lenkeingabe von selbst an der
	# Wand entlang. Nie ohne Berührung, sonst hätte das Rad im Stand eine Drehung.
	if RidersBalance.UNSTICK_ON and stuck_time > RidersBalance.STUCK_AFTER and back < 0.1:
		var pivot := RidersBalance.PIVOT_RATE
		if absf(input_steer) > 0.1:
			yaw_rate += input_steer * pivot
		elif _wall_normal != Vector3.ZERO:
			if _turn_away == 0.0:
				_turn_away = _open_side()
				_turn_from = stuck_time
			elif stuck_time - _turn_from > RidersBalance.TURN_BACK:      # auf dieser Seite klemmt es: andersherum
				_turn_away = -_turn_away
				_turn_from = stuck_time
			yaw_rate += pivot * _turn_away
	# Handbremse: Weg und Blick laufen auseinander (`BikeDrift`)
	if drift.active() or hand:
		var was := drift.angle
		yaw_rate = drift.step(delta, hand, input_steer, thr, speed, yaw_rate) / delta
		rotate_y(yaw_rate * delta + drift.angle - was)
		if drift.falls(speed):
			crashed.emit(speed, null)
			return
	else:
		rotate_y(yaw_rate * delta)
	# Neigung: Fliehkraft gegen Schwerkraft
	var tilt_max := float(spec.get("tilt_max", 0.4))
	var lean_target := clampf(atan(speed * yaw_rate / 9.81) * float(spec.get("tilt", 0.6)), -tilt_max, tilt_max)
	if drift.active():
		var most := lerpf(tilt_max, minf(tilt_max, 0.6), clampf(absf(drift.angle) * 3.0, 0.0, 1.0))      # im Drift aufrechter als in der tiefen Kurve
		lean_target = clampf(lean_target + clampf(drift.angle * 1.6, -1.0, 1.0) * float(drift.spec["lean"]), -most, most)
	lean = lerpf(lean, lean_target, clampf(delta * 6.0, 0.0, 1.0))
	_pose_model()
	# Bewegung
	var fwd := travel_dir()
	velocity.x = fwd.x * (speed - back)
	velocity.z = fwd.z * (speed - back)
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = maxf(velocity.y, -1.0)
	if wheelie.hop > 0.0 or kick > 0.0:
		velocity.y = maxf(wheelie.hop, kick)
		kick = 0.0
	_try_step(Vector3(velocity.x, 0, velocity.z) * delta)
	var before := Vector3(velocity.x, 0, velocity.z)
	var from := global_position
	move_and_slide()
	distance += Vector2(global_position.x - from.x, global_position.z - from.z).length()
	# Hindernisse bremsen: das echte Tempo nach vorn begrenzt das Fahrtempo
	var real_fwd := travel_dir().dot(Vector3(get_real_velocity().x, 0, get_real_velocity().z))
	if back > 0.0:
		back = minf(back, maxf(-real_fwd, 0.0))
	elif real_fwd < speed:
		speed = maxf(real_fwd, 0.0)
	# Festgefahren? Gas liegt an, das Rad kommt aber nicht voran.
	_wall_normal = Vector3.ZERO
	for i in get_slide_collision_count():
		var cn := get_slide_collision(i).get_normal()
		if cn.y <= 0.6:
			_wall_normal = Vector3(cn.x, 0.0, cn.z).normalized()
	if thr > 0.0 and speed < 0.5 and _wall_normal != Vector3.ZERO:
		stuck_time += delta
	else:
		stuck_time = maxf(stuck_time - delta * 0.5, 0.0)
		if stuck_time == 0.0:
			_turn_away = 0.0
	# Aufprall?
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var n := c.get_normal()
		if n.y > 0.6:
			continue
		var impact := -before.dot(Vector3(n.x, 0, n.z).normalized())
		if impact > CRASH_SPEED:
			hit_velocity = before
			hit_normal = Vector3(n.x, 0.0, n.z).normalized()
			crashed.emit(impact, c.get_collider())
			return
	_animate(delta)


## Wohin sich ein festgefahrenes Rad dreht (+1 links, −1 rechts): am Hindernis entlang, aber nicht auf die Seite, an der gleich eine Wand steht. Die Wahl
## bleibt: Eine zweite Berührung mit der Wand daneben kehrte die Richtung sonst jedes Bild um, und das Rad zitterte zwischen Laterne und Wand.
func _open_side() -> float:
	var tang := Vector3(-_wall_normal.z, 0.0, _wall_normal.x)
	var f := -global_transform.basis.z
	if tang.dot(f) < 0.0:
		tang = -tang
	var s := 1.0 if f.cross(tang).y >= 0.0 else -1.0
	return -s if _turned_hits(s) > _turned_hits(-s) else s


## Woran das Rad anstieße, wenn es sich im Stand schon um `TURN_LOOK` weggedreht hätte (Anzahl): einmal um die Mitte (stößt das Heck an?) und
## einmal um das Hinterrad (wohin käme die Nase, wenn das Heck an der Wand freischrammt?).
func _turned_hits(s: float) -> int:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _shape_low.shape
	q.collision_mask = collision_mask
	q.exclude = [get_rid()]
	var n := 0
	for z: float in [0.0, float(spec["wheelbase"]) * 0.5]:
		var pivot := Vector3(0, 0, z)
		q.transform = (global_transform * Transform3D(Basis(Vector3.UP, s * RidersBalance.TURN_LOOK), pivot)).translated_local(-pivot) * _shape_low.transform
		q.transform.origin.y += STEP_HEIGHT       # Bordsteine zählen nicht
		n += get_world_3d().direct_space_state.intersect_shape(q, 4).size()
	return n


## Neigung und Nicken des Modells. Auf dem Hinterrad dreht es sich um dessen Achse (der Reifen bleibt am Boden), im Stoppie um die vordere.
func _pose_model() -> void:
	var a := wheelie.angle + wheelie.dip
	if a == 0.0 and wheelie.tip == 0.0 and wheelie.wobble == 0.0:
		if model.rotation.x != 0.0:
			model.rotation.x = 0.0
			model.position = Vector3.ZERO
		model.rotation.z = lean
		return
	var side := lerpf(lean, wheelie.tip, smoothstep(0.0, 0.25, wheelie.angle)) + sin(wheelie.wobble * 22.0) * wheelie.wobble * 0.09
	var axle := Vector3(0.0, float(spec["wheel_r"]), wheel_r.position.z if wheel_r != null else 0.5)
	if wheelie.angle < 0.0:
		axle.z -= float(spec["wheelbase"])
	var tilt := Basis(Vector3.RIGHT, a)
	var roll := Basis(Vector3.BACK, side)
	model.transform = Transform3D(roll * tilt, roll * (axle - tilt * axle))


## Wohin es fährt (waagerecht): im Drift nicht dorthin, wohin die Nase zeigt.
func travel_dir() -> Vector3:
	var f := -global_transform.basis.z
	return f.rotated(Vector3.UP, -drift.angle) if drift.angle != 0.0 else f


func _try_step(motion: Vector3) -> void:
	if not is_on_floor() or motion.length() < 0.0005:
		return
	var t := global_transform
	if not test_move(t, motion):
		return
	if test_move(t, Vector3(0, STEP_HEIGHT, 0)):
		return
	var up := t.translated(Vector3(0, STEP_HEIGHT, 0))
	if test_move(up, motion.normalized() * maxf(motion.length(), 0.06)):
		return
	global_position.y += STEP_HEIGHT


## Räder, Pedale und Lenker (nur Bild).
func _animate(delta: float) -> void:
	var r: float = spec["wheel_r"]
	if wheel_r != null:
		wheel_r.rotation.x -= (speed / r * (1.0 - drift.hold) * (1.0 if wheelie.angle >= 0.0 else 0.3) + drift.spin) * delta
	if wheel_f != null:
		_spin_f = speed * cos(drift.angle) if not wheelie.up() else move_toward(_spin_f, 0.0, 1.2 * delta)
		wheel_f.rotation.x -= _spin_f / r * delta
	if fork != null:
		# Im Drift zeigt das Vorderrad dorthin, wohin es geht: der Lenker steht gegen die Kurve
		var k := clampf(absf(drift.angle) * 4.0, 0.0, 1.0)
		fork.basis = Basis(_axis, lerpf(steer * 0.9, clampf(-drift.angle * 0.85 + input_steer * 0.08, -0.62, 0.62), k))
	_animate_foot(delta)
	if crank != null and gear_development() > 0.0:
		# Freilauf: rollt das Rad aus (kein Treten), stehen die Pedale; sonst folgt die Kurbel dem Tempo und dem Gang
		var pedalling := input_throttle > 0.0 or not has_gears()
		var cadence := TAU * cadence_at(speed) if pedalling else 0.0
		_crank_angle -= cadence * delta
		crank.rotation.x = _crank_angle


## Fuß raus: Im Drift und beim Burnout geht der Fuß auf der Innenseite von der Raste und streift knapp über den Boden.
func _animate_foot(delta: float) -> void:
	if not drift.spec["foot"] or foot_l == null:
		return
	if _foot_rest.is_empty():
		_foot_rest = [foot_l.position, foot_r.position]
	var a := drift.angle
	var want := Vector2(smoothstep(0.14, 0.34, a), smoothstep(0.14, 0.34, -a))
	if drift.burning and speed < 0.8:
		want = Vector2.ONE                     # im Stand stehen beide Füße am Boden
	_foot_out = _foot_out.move_toward(want, delta * 4.5)
	if _foot_out == Vector2.ZERO and foot_l.position == _foot_rest[0] and foot_r.position == _foot_rest[1]:
		return
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var k := smoothstep(0.0, 1.0, _foot_out.x if i == 0 else _foot_out.y)
		var lift := 0.02 if drift.burning else 0.05
		var ground := model.to_local(global_transform * Vector3(side * (0.42 if drift.burning else 0.5), lift, 0.0 if drift.burning else -0.22))
		var m := foot_l if i == 0 else foot_r
		m.position = _foot_rest[i].lerp(ground, k) + Vector3(0, 0.08 * sin(k * PI), 0)


## Nach einem Sturz: das Fahrzeug liegt kurz auf der Seite (nur Bild). Liegt es, ist es für den Verkehr ein Hindernis
## (Gruppe `road_obstacles`, siehe `obstacle_info`).
func tip_over(side: float) -> void:
	var tw := create_tween()
	tw.tween_property(model, "rotation:z", side * LAY_ANGLE, 0.25)
	tw.parallel().tween_property(model, "position:y", 0.12, 0.25)
	fallen = 1.0
	_down_ms = Time.get_ticks_msec()
	add_to_group("road_obstacles")
	_lying_shape(true)


func stand_up() -> void:
	var tw := create_tween()
	tw.tween_property(model, "rotation:z", 0.0, 0.3)
	tw.parallel().tween_property(model, "position:y", 0.0, 0.3)
	fallen = 0.0
	skid_velocity = Vector3.ZERO
	remove_from_group("road_obstacles")
	_lying_shape(false)


## Es steht wieder (`BikeLift` hat es aufgerichtet).
func set_upright() -> void:
	fallen = 0.0
	skid_velocity = Vector3.ZERO
	remove_from_group("road_obstacles")
	_lying_shape(false)


## Sofort in der Lage eines gestürzten Rades (ohne Tween): für ein Rad, das als Starrkörper liegengeblieben ist.
func lay_down(side: float) -> void:
	model.rotation.z = side * LAY_ANGLE
	model.position.y = 0.12
	fallen = 1.0
	_down_ms = Time.get_ticks_msec()
	add_to_group("road_obstacles")
	_lying_shape(true)


## Die obere Kapsel ist so hoch wie das, was da ist: mit Fahrer bis zu dessen Schultern, ohne nur bis zum Lenker. Sonst stünde über jedem leeren
## Rad ein unsichtbarer Mensch, an dem Schüsse hängen bleiben (gefunden mit `check_riders`, „Rumpfschuss“).
func _fit_upper() -> void:
	if _shape_upper == null:
		return
	var span: Array = UPPER_RIDDEN if mounted else UPPER_EMPTY
	(_shape_upper.shape as CapsuleShape3D).height = float(span[1]) - float(span[0])
	_shape_upper.position.y = (float(span[0]) + float(span[1])) * 0.5


## Liegt das Rad, bleibt von der Kollision nur die flache Kapsel am Boden: Die stehende Kapsel des Fahrers darüber würde
## sonst Schüsse, Fäuste und Schritte abfangen, obwohl dort nur ein Rad liegt. Verzögert, weil das auch mitten in einer
## Physikabfrage geschehen kann.
func _lying_shape(lying: bool) -> void:
	if _shape_upper != null:
		_shape_upper.set_deferred("disabled", lying)


## Rutscht ohne Fahrer mit `vel` (m/s, waagerecht) weiter und bremst von selbst (Rad des Spielers nach einem Sturz).
func skid(vel: Vector3) -> void:
	skid_velocity = Vector3(vel.x, 0.0, vel.z)
	skid_spin = absf(speed) / float(spec["wheel_r"])
	if skid_spin < 0.5:
		skid_spin = vel.length() / float(spec["wheel_r"])


## Der Fahrer verschwindet samt Haltung (das Rad wird danach vom Spieler gefahren, `Riding.mount` setzt dessen Figur ein).
func clear_rider() -> void:
	if rider != null and is_instance_valid(rider):
		if rider.get_parent() != null:
			rider.get_parent().remove_child(rider)       # sofort aus dem Baum, nicht erst am Ende des Bildes
		rider.queue_free()
	rider = null
	ride_pose = null


## Für die Verkehrsrechnung: Ein liegendes Rad auf der Fahrbahn ist ein Hindernis (leer, wenn es steht oder gefahren wird). Nach
## `LIE_BLOCKS` Sekunden verliert der Verkehr die Geduld und fährt darüber (`RunOver` macht daraus ein Wrack, Auftrag 65).
func obstacle_info() -> Dictionary:
	if fallen <= 0.0 or mounted or Time.get_ticks_msec() - _down_ms > int(ObstaclesBalance.LIE_BLOCKS * 1000.0):
		return {}
	var f := -global_transform.basis.z
	var d := Vector2(f.x, f.z)
	if d.length() < 0.01:
		d = Vector2.RIGHT
	return {"pos": Vector2(global_position.x, global_position.z), "dir": d.normalized(), "hl": float(spec.get("half_length", 0.9)), "hw": 0.45, "kind": "ped"}


func _physics_process(delta: float) -> void:
	if mounted:
		return
	var slide := Vector3(skid_velocity.x, 0.0, skid_velocity.z)
	if slide.length_squared() < 0.0009 and skid_spin < 0.05:
		return
	if slide.length_squared() >= 0.0009:
		velocity.x = slide.x
		velocity.z = slide.z
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		else:
			velocity.y = maxf(velocity.y, -1.0)
		_try_step(slide * delta)               # Bordsteine nimmt auch das rutschende Rad
		move_and_slide()
		var hit_wall := false
		for i in get_slide_collision_count():
			if get_slide_collision(i).get_normal().y < 0.3:
				hit_wall = true
		# Nach dem Zusammenstoß gilt das Tempo, mit dem das Rad an der Wand entlang weiterkommt (`move_and_slide` rechnet es
		# aus). Früher wurde bei jedem Bild an der Wand halbiert: ein Rad, das nur an einer Kante entlangschrammte, stand nach
		# drei Bildern (Ursache des Prüffehlers „Rad ist ein Stück weiter gerutscht“, 0,7 statt über 2,5 m).
		if hit_wall:
			slide = Vector3(velocity.x, 0.0, velocity.z)
			slide *= exp(-RidersBalance.SKID_WALL_LOSS * delta)
		slide = slide.move_toward(Vector3.ZERO, RidersBalance.SKID_FRICTION * delta)
		skid_velocity = slide
	skid_spin *= exp(-RidersBalance.WHEEL_SPIN_DECAY * delta)
	if wheel_r != null:
		wheel_r.rotation.x -= skid_spin * delta
	if wheel_f != null:
		wheel_f.rotation.x -= skid_spin * delta


func speed_kmh() -> float:
	return speed * 3.6


## Abgestellt: auf den Boden setzen und aufrichten (nach dem Absteigen).
func settle() -> void:
	speed = 0.0
	steer = 0.0
	lean = 0.0
	drift.reset()
	wheelie.reset()
	model.rotation.x = 0.0
	model.position = Vector3.ZERO
	velocity = Vector3.ZERO
	move_and_collide(Vector3(0, -0.6, 0))
	if fork != null:
		fork.basis = Basis(_axis, 0.0)
