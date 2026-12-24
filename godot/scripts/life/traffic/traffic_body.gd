class_name TrafficBody
extends AnimatableBody3D
## Ein Fahrzeug des Verkehrs in der Welt: ein bewegter Körper (Ebene 4, Gruppe `traffic_vehicles`, Eigenschaft `speed`) mit der
## Darstellung darunter. Die Rechnung steht in `TrafficSim`; hier wird nur gezeigt: Lage aus der Simulation (zwischen zwei
## Schritten überblendet), Detailstufen nach Abstand, drehende Räder, Brems- und Warnlichter, bei Rädern der Fahrer.
## Autos geben sich mit `hijack()` an den Spieler ab (siehe `TrafficCarBody`); Busse, Räder und Roller nicht.

const B := preload("res://scripts/life/traffic/traffic_balance.gd")
const LOD_NEAR := 30.0                    # bis hierher mit einzelnen Rädern
const LOD_MID := 75.0                     # bis hierher die volle Karosserie, dahinter die grobe Stufe
const Transit := preload("res://scripts/life/transit/transit_vehicle.gd")
const TransitRiders := preload("res://scripts/life/transit/transit_riders.gd")
const TransitB := preload("res://scripts/life/transit/transit_balance.gd")
const BusAlarm := preload("res://scripts/life/traffic/traffic_bus_alarm.gd")
const TAKE_REACH := 1.7                    # so nah an der vorderen Tür nimmt man den Bus (m)
const DOOR_TIME := 1.3                     # so lange dauert Öffnen und Schließen (s)

const HEIGHTS := {"klein": 1.45, "kombi": 1.46, "limousine": 1.41, "suv": 1.63, "van": 2.2, "taxi": 1.57, "kompakt": 1.38, "coupe": 1.28, "bus_solo": 3.2, "firetruck": 3.0, "mannschaftswagen": 2.7, "rettungswagen": 2.75,
	"minivan": 1.78, "muellwagen": 3.2, "kehrmaschine": 2.1, "koffer": 3.3, "abschlepper": 2.5, "bike": 1.75, "scooter": 1.75, "motorbike": 1.7}

static var _paint_cache: Dictionary = {}
static var _brake_mat: StandardMaterial3D
static var _hazard_mat: StandardMaterial3D
static var _box_mesh: BoxMesh

var veh: TrafficVeh
var system: Node
var speed := 0.0                          # m/s, für Prüfungen und Geräusche
var lod := -1
var _body_mi: MeshInstance3D              # Karosserie der nahen Stufe (ihr Glas zeigt die Leute, Auftrag 67)
var _near: Node3D                         # Karosserie ohne Räder + Räder einzeln
var _mid: MeshInstance3D                  # volle Stufe, Räder eingebacken
var _far: MeshInstance3D
var transit: Node3D                       # begehbarer Bus (transit_vehicle.gd, Auftrag 56), sonst null
var alarm: Node                           # Gefahr an Bord (Auftrag 67), nur beim Bus
var _door_t := 0.0
var _door_target := 0.0
var _wheels: Array = []                   # {node: CarWheel, steer}
var _brake: Node3D
var _hazard: Node3D
var _two: TwoWheeler
const BIKE_LOOKS := ["", "korb", "miet", "sport", "", "weide", "sport"]          # Ausführungen der Räder im Verkehr, fest aus dem Samen
var _last_two_speed := 0.0               # Tempo im vorigen Bild (Ausrollen erkennen)
var _emergency: TrafficEmergency          # nur bei Einsatzfahrzeugen (Auftrag 55, System `wanted`)
var rider_gone := false                   # der Fahrer ist abgeworfen (Auftrag 55, `riders`): der Körper ist leer und wird entfernt
var _steer := 0.0
var _sign_key := ""
var _last_signal := 0
var _signal_t := 0.0
var _next_signal := 0
var _last_hazard := false
var _last_brake := false


## Farbe eines Lacks (ein Material je Farbe, geteilt).
static func paint_material(color: Color) -> ShaderMaterial:
	var key := color.to_html(false)
	if not _paint_cache.has(key):
		_paint_cache[key] = Mats.paint(color)
	return _paint_cache[key]


static func _paint_surfaces(mi: MeshInstance3D, color: Color) -> void:
	var mesh := mi.mesh
	for s in mesh.get_surface_count():
		if CarModels.is_paint(mesh.surface_get_material(s)):
			mi.set_surface_override_material(s, paint_material(color))


static func _light_box(mat: StandardMaterial3D, pos: Vector3, size: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if _box_mesh == null:
		_box_mesh = BoxMesh.new()
	mi.mesh = _box_mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = size
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _signal_materials() -> void:
	if _brake_mat != null:
		return
	_brake_mat = StandardMaterial3D.new()
	_brake_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_brake_mat.albedo_color = Color(1.0, 0.08, 0.05)
	_hazard_mat = StandardMaterial3D.new()
	_hazard_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hazard_mat.albedo_color = Color(1.0, 0.55, 0.05)


func build(v: TrafficVeh, owner_system: Node) -> void:
	veh = v
	system = owner_system
	name = "Verkehr%d" % v.id
	collision_layer = 4
	collision_mask = 0
	sync_to_physics = true
	add_to_group("traffic_vehicles")
	var height: float = HEIGHTS.get(v.model, 1.6)
	var shapes: Array = CarOutline.shapes(v.model, height) if v.kind not in B.TWO_WHEELERS else []
	for shape: ConvexPolygonShape3D in shapes:       # das gezeichnete Blech (Auftrag 66, docs/kontakt.md)
		var part := CollisionShape3D.new()
		part.shape = shape
		add_child(part)
	if v.kind in B.TWO_WHEELERS:
		# Rad und Mensch, beide etwas schmaler als gezeichnet: Der Stoß (`TrafficSystem._touches_rider`) kommt so immer vor dem Körper,
		# und das Auto bleibt an niemandem hängen
		for e: Array in [[Vector3(0.12, 0.8, v.hl * 1.8), Vector3(0, 0.45, 0)], [Vector3(0.4, minf(height, 1.7) - 0.8, 0.5), Vector3(0, (minf(height, 1.7) + 0.8) * 0.5, 0.1)]]:
			var part := CollisionShape3D.new()
			part.shape = BoxShape3D.new()
			(part.shape as BoxShape3D).size = e[0]
			part.position = e[1]
			add_child(part)
	elif shapes.is_empty():
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(v.hw * 2.0, height, v.hl * 2.0)
		cs.shape = box
		cs.position.y = height * 0.5
		add_child(cs)
	match v.kind:
		"bike", "scooter", "motorbike":
			_build_two_wheeler()
		"bus":
			_build_bus()
		_:
			_build_car()
	_signal_materials()
	if v.kind not in B.TWO_WHEELERS:
		_build_signals()
	if v.is_emergency():
		_emergency = TrafficEmergency.new()
		add_child(_emergency)
		_emergency.setup(v)
	set_lod(_wanted_lod())
	apply_pose(1.0)


func _build_two_wheeler() -> void:
	_two = TwoWheeler.new()
	add_child(_two)
	var look := String(BIKE_LOOKS[absi(veh.seed_value) % BIKE_LOOKS.size()]) if veh.kind == "bike" else ""
	var paint := TwoWheeler.RENT_PAINT if look == "miet" else veh.paint
	_two.setup(veh.kind, Color(0, 0, 0, 0) if veh.kind == "scooter" else paint, look)
	# Nur als Darstellung: keine Kollision, nicht zum Aufsteigen anbieten
	_two.collision_layer = 0
	_two.collision_mask = 0
	_two.remove_from_group("twowheelers")
	_two.set_physics_process(false)
	_two.set_process(false)
	_two.set_rider(PersonLook.roll(veh.seed_value, "civil"))
	if veh.gear > 0:
		_two.gear = veh.gear              # Auftrag 55 (riders3): fester Gang, die Kurbel dreht im Takt von Tempo und Gang
	_two.set_mounted(true)
	_two.process_mode = Node.PROCESS_MODE_DISABLED


## Der Bus ist seit Auftrag 56 ein begehbares Fahrzeug mit echten Türen und Innenraum (`transit_vehicle.gd`); der Körper hier ist nur
## noch die Kollisionsbox darum. Einsteigen und Mitfahren rechnet `transit_ride.gd`.
func _build_bus() -> void:
	transit = Transit.new()
	add_child(transit)
	transit.build("bus", veh.seed_value)
	transit.vehicle = veh
	transit.owner_node = self
	update_signs()
	if system != null and system.game != null and String(system.game.args.get("passengers", "1")) != "0":
		var rd: Node3D = TransitRiders.new()
		transit.add_child(rd)
		rd.setup(transit, veh.seed_value)
		rd.fill(clampf(veh.pax_aboard / 24.0, 0.0, 0.6))
	if veh.no_driver:
		transit.driver_state["gone"] = true
	if system != null:
		alarm = BusAlarm.new()
		add_child(alarm)
		alarm.setup(self)


## Offenheit der Türen 0..1 (nur Bild); bewegt sich weich auf den Sollwert der Rechnung zu.
func _update_doors(delta: float) -> void:
	if transit == null:
		return
	var target := veh.door_target()
	if target != _door_target:
		_door_target = target
		if lod <= 1 and system != null and system.has_method("door_sound"):
			system.door_sound(self, target > 0.5)
	# Warnleuchten beim Öffnen, Schließen und in den letzten Sekunden davor
	var warn: bool = absf(_door_t - target) > 0.01 or (veh.state == "dwell" and target > 0.5 and veh.dwell < TrafficVeh.DOOR_CLOSE_LEAD + 1.2)
	_door_t = move_toward(_door_t, target, delta / DOOR_TIME)
	transit.set_doors(door_open(), 1, warn)


## Wie weit die Türen gerade offen sind (0 zu, 1 ganz auf).
func door_open() -> float:
	return smoothstep(0.0, 1.0, _door_t)


## Lack des Verkehrsautos; ein Fahrdienst (Auftrag 66) trägt seine Folie darin.
func _paint_car(mi: MeshInstance3D) -> void:
	if veh.hail == "":
		_paint_surfaces(mi, veh.paint)
		return
	for s in mi.mesh.get_surface_count():
		if CarModels.is_paint(mi.mesh.surface_get_material(s)):
			mi.set_surface_override_material(s, HailBrand.material(veh.hail, veh.model))


func _build_car() -> void:
	var info := CarModels.parts(veh.model)
	_near = Node3D.new()
	add_child(_near)
	var body := MeshInstance3D.new()
	body.mesh = info["body"]
	_paint_car(body)
	_near.add_child(body)
	_body_mi = body
	for w in info["wheels"]:
		var wheel := CarWheel.new()
		_near.add_child(wheel)
		wheel.setup(w)
		wheel.position = w["pos"]
		_wheels.append({"node": wheel, "steer": bool(w["steer"])})
	_mid = MeshInstance3D.new()
	_mid.mesh = CarModels.merged(veh.model)
	_paint_car(_mid)
	add_child(_mid)
	_far = MeshInstance3D.new()
	_far.mesh = CarModels.far(veh.model)
	_paint_car(_far)
	add_child(_far)
	if veh.hail != "":
		add_child(HailBrand.sign_node(veh.hail, veh.model))


## Türen dieses Autos (Auftrag 67); null bei Bus, Zweirad und Löschwagen oder wenn es zu weit weg ist.
func panel_rig() -> PanelRig:
	if _near == null or transit != null or lod != 0:
		return null
	var mi := _near.get_child(0) as MeshInstance3D
	return PanelRig.for_body(mi, veh.model, HailBrand.material(veh.hail, veh.model) if veh.hail != "" else paint_material(veh.paint))


func _build_signals() -> void:
	var hl := veh.hl
	var hw := veh.hw
	_brake = Node3D.new()
	_brake.visible = false
	add_child(_brake)
	# Auftrag 56: bei Autos leuchten die Rückleuchten des Modells selbst, sonst zwei Kästchen
	var own: ArrayMesh = CarModels.brake_mesh(veh.model) if _near != null and transit == null else null
	if own != null:
		var bl := MeshInstance3D.new()
		bl.mesh = own
		bl.material_override = _brake_mat
		bl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_brake.add_child(bl)
	for sx in ([-1.0, 1.0] if own == null and transit == null else []):
		_brake.add_child(_light_box(_brake_mat, Vector3(sx * hw * 0.68, 0.78, hl - 0.02), Vector3(0.28, 0.1, 0.04)))
	_hazard = Node3D.new()
	_hazard.visible = false
	add_child(_hazard)
	if _near != null:                      # Blinker sitzen an den gemessenen Ecken der Karosserie (Auftrag 56)
		for c in CarModels.corners(veh.model):
			_hazard.add_child(_light_box(_hazard_mat, c, Vector3(0.1, 0.09, 0.1)))
		return
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_hazard.add_child(_light_box(_hazard_mat, Vector3(sx * (hw - 0.1), 0.72, sz * (hl - 0.05)), Vector3(0.14, 0.12, 0.1)))


func _wanted_lod() -> int:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var d := 0.0
	if cam != null:
		d = cam.global_position.distance_to(global_position)
	elif system != null:
		d = 0.0
	if _near != null and d < LOD_NEAR:
		return 0
	return 1 if d < LOD_MID else 2


func set_lod(l: int) -> void:
	if l == lod:
		return
	lod = l
	if _near != null:
		_near.visible = l == 0
	if _mid != null:
		_mid.visible = l == 1 or (_near == null and l == 0)
	if _far != null:
		_far.visible = l == 2


# ====================================================================================================== Fahrer (Auftrag 55)
# Rad und Roller mit Fahrer können vom Spieler vom Rad geholt, geschlagen und beschossen werden. Die Folgen rechnet das System
# `riders` (es steht in der Gruppe `riders_handler`); ohne es bleibt alles beim Alten: kein Hinweis, die Schläge gehen durch.

func has_rider() -> bool:
	return _two != null and not rider_gone and veh != null and veh.kind in B.TWO_WHEELERS


## Das Zweirad als Modell samt Fahrer (für Prüfungen und für `riders`).
func two_wheeler() -> TwoWheeler:
	return _two


## Nimmt das Zweirad mit seinem Fahrer aus dem Körper (für `riders`): danach ist dieser Körper leer. Die Lage vorher mit
## `global_transform` merken.
func take_two() -> TwoWheeler:
	if _two == null:
		return null
	var t := _two
	_two = null
	rider_gone = true
	remove_child(t)
	# Der leere Körper wird erst am Ende des Bildes freigegeben; bis dahin darf er nichts mehr berühren (das neue Rad entsteht an
	# derselben Stelle und würde sonst von seiner Kollisionsbox weggeschleudert) und von keinem Strahl mehr getroffen werden
	collision_layer = 0
	visible = false
	remove_from_group("traffic_vehicles")
	return t


func _riders() -> Node:
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group("riders_handler")


## Ansprechbar mit E (Absprache `Player.find_interactable`): „Runterziehen“, solange jemand auf dem Rad sitzt.
func interact_hint(player: Node) -> String:
	if transit != null:
		var take := _take_hint(player)
		return take if take != "" else String(transit.interact_hint(player))          # Bus: „Einsteigen“ vor der offenen Tür (Auftrag 56)
	if not has_rider():
		return ""
	var h := _riders()
	if h == null or not h.has_method("hint_for"):
		return ""
	return String(h.call("hint_for", self, player))


## Den Bus von draußen nehmen (Auftrag 67): an der vorderen Tür, wenn er steht. Ohne Fahrer immer; sitzt einer darin, nur mit der Waffe in
## der Hand oder bei geschlossenen Türen (sonst ist E das gewöhnliche Einsteigen).
func _take_hint(player: Node) -> String:
	if system == null or veh.speed > 0.3 or not player is Node3D:
		return ""
	var lp: Vector3 = transit.to_lane((player as Node3D).global_position, transit.phys)
	if absf(lp.z - float(transit.lay["doors"][0])) > TAKE_REACH or lp.x < 0.0 or lp.x > veh.hw + TAKE_REACH:
		return ""
	if not transit.has_driver():
		return "E  Bus übernehmen"
	return "E  Fahrer herausziehen" if transit.door < 0.5 or _armed() else ""


## Hat der Spieler eine Waffe in der Hand?
func _armed() -> bool:
	var crime: Variant = system.game.systems.get("crime")
	var arms: Variant = crime.get("armory") if crime != null else null
	return arms != null and bool(arms.armed())


## Vom Gang aus am Fahrerplatz (`transit_ride.gd`): übernehmen, oder erst den Fahrer hinauswerfen.
func drive_hint() -> String:
	return "E  Fahrer hinauswerfen" if transit.has_driver() else "E  Bus übernehmen"


func take_wheel() -> void:
	if transit.has_driver():
		alarm.flee_driver()
		alarm.alarm(system.game.player.global_position)
	else:
		system.take_bus(self)


func interact(player: Node) -> void:
	if transit != null:
		if _take_hint(player) != "":
			system.take_bus(self)
		else:
			transit.interact(player)
		return
	var h := _riders()
	if h != null and h.has_method("pull_rider"):
		h.call("pull_rider", self, player)


## Faustschlag des Spielers (`Player._resolve_punch` ruft das für jeden Körper, der es kann).
func take_punch(direction: Vector3, damage: float, from_pos: Vector3) -> void:
	if not has_rider():
		return
	var h := _riders()
	if h != null and h.has_method("punch_rider"):
		h.call("punch_rider", self, direction, damage, from_pos)


## Schuss (`Shot.apply`): leeres Dictionary, wenn niemand darauf sitzt oder `riders` fehlt; sonst Zone, Schaden, Tod.
func take_shot(direction: Vector3, damage: float, shooter_pos: Vector3, hit_pos: Vector3, zones := {}) -> Dictionary:
	if not has_rider():
		return {}
	var h := _riders()
	if h == null or not h.has_method("shoot_rider"):
		return {}
	return h.call("shoot_rider", self, direction, damage, shooter_pos, hit_pos, zones)


## Lage aus der Simulation, zwischen dem vorigen und dem jetzigen Schritt überblendet.
func apply_pose(alpha: float) -> void:
	var p := veh.show_from.lerp(veh.show_to, alpha)
	var a0 := atan2(-veh.show_dir_from.x, -veh.show_dir_from.y)
	var a1 := atan2(-veh.show_dir_to.x, -veh.show_dir_to.y)
	var yaw := lerp_angle(a0, a1, alpha)
	global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, 0.0, p.y))
	speed = veh.speed
	if transit != null:
		transit.set_physics([global_transform], speed)


## Der Bus steht plötzlich woanders (Wende am Kartenrand): nichts überblenden.
func resnap() -> void:
	sync_to_physics = false
	apply_pose(1.0)
	sync_to_physics = true
	if transit != null:
		transit.snap([global_transform])


## Linie, Ziel und nächster Halt auf den Anzeigen (Namen erfunden, `transit_balance.gd`).
func update_signs() -> void:
	_sign_key = "%s:%d" % [veh.line_id, veh.next_stop]
	var dest: String = TransitB.BUS_DESTS.get(veh.line_id, TransitB.BUS_DEST_OTHER)
	var nxt := ""
	if veh.next_stop < veh.stops.size():
		nxt = TransitB.BUS_STOP_NAMES[veh.next_stop % TransitB.BUS_STOP_NAMES.size()]
	transit.set_texts(veh.line_id, dest, nxt)


## Bild des Busses: Lage zwischen den letzten beiden Physikschritten, Lenkwinkel aus der Drehung, Anzeigen, Licht.
func _update_transit(delta: float) -> void:
	transit.render_between(Engine.get_physics_interpolation_fraction())
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	var night := 0.0
	if system != null and system.game != null and system.game.get("day_night") != null:
		night = float(system.game.day_night.night)
	if _sign_key != "%s:%d" % [veh.line_id, veh.next_stop]:
		update_signs()
	_steer_from_path(delta, 5.88)
	transit.update_visual(cam.global_position, night, veh.braking or veh.state != "drive", delta, _steer)


## Lenkwinkel aus der Drehung des Wagens (`wheelbase` = Radstand in m).
func _steer_from_path(delta: float, wheelbase := 2.6) -> void:
	if veh.speed <= 0.5 and (veh.track.is_empty() or absf(veh.speed) < 0.15):
		return
	var turn := angle_difference(atan2(-veh.show_dir_from.x, -veh.show_dir_from.y), atan2(-veh.show_dir_to.x, -veh.show_dir_to.y))
	_steer = lerpf(_steer, clampf(atan(turn / (B.STEP * veh.speed) * wheelbase), -0.7, 0.7), clampf(delta * 6.0, 0.0, 1.0))


## Blinker (Auftrag 69): beim Parken wie vorgegeben, sonst vor dem Abbiegen. Manche blinken nie, fest aus dem Samen.
func _signal(delta: float) -> int:
	if veh.turn_signal != 0:
		return veh.turn_signal
	_signal_t -= delta
	if _signal_t > 0.0:
		return _next_signal
	_signal_t = 0.35
	_next_signal = 0
	if veh.state != "drive" or veh.seed_value % 100 < B.NEVER_BLINKS or system == null or system.get("sim") == null:
		return 0
	var net: TrafficNet = system.sim.net
	for j in range(veh.ri, mini(veh.ri + 3, veh.route.size())):
		if veh.rstart[j] - veh.front() > B.SIGNAL_AHEAD:
			break
		var lane: int = veh.route[j]
		if net.is_arc[lane]:
			var turn := net.dir_at(lane, 0.0).angle_to(net.dir_at(lane, net.length[lane]))
			if absf(turn) > B.SIGNAL_ANGLE:
				_next_signal = 1 if turn > 0.0 else -1
			break
	return _next_signal


## Räder drehen, Lichter schalten (nur Bild; vom System jedes Bild gerufen).
func update_visual(delta: float, blink_on: bool) -> void:
	if _emergency != null:
		_emergency.tick(delta)
	if _near != null and lod == 0:
		_steer_from_path(delta)
		for w in _wheels:
			var wheel := w["node"] as CarWheel
			wheel.turn(veh.speed / wheel.radius, delta, _steer if w["steer"] else 0.0)
	if _two != null and lod <= 1:
		# Auftrag 55 (riders3): getreten wird nur bei Fahrt ohne Bremsen und ohne Ausrollen; im Stand steht die Kurbel
		var pedal: bool = veh.speed > B.BIKE_PEDAL_MIN_SPEED and not veh.braking and veh.speed >= _last_two_speed - 0.01
		_last_two_speed = veh.speed
		_two.input_throttle = 1.0 if pedal else 0.0
		_two.speed = veh.speed
		_two._animate(delta)
	_update_doors(delta)
	if transit != null:
		_update_transit(delta)
	if _brake != null:
		var b := veh.braking or (veh.speed < 0.2 and veh.state != "drive")
		if b != _last_brake:
			_last_brake = b
			_brake.visible = b
	if _hazard != null:
		var sig := 0 if veh.hazard else _signal(delta)
		if sig != _last_signal:
			_last_signal = sig
			for c in _hazard.get_children():              # nur die eine Seite blinkt
				(c as Node3D).visible = sig == 0 or signf((c as Node3D).position.x) == float(sig)
		var h := (veh.hazard or sig != 0) and blink_on
		if h != _last_hazard:
			_last_hazard = h
			_hazard.visible = h
