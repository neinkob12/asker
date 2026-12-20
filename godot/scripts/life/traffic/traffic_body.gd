class_name TrafficBody
extends AnimatableBody3D
## Ein Fahrzeug des Verkehrs in der Welt: ein bewegter Körper (Ebene 4, Gruppe `traffic_vehicles`, Eigenschaft `speed`) mit der
## Darstellung darunter. Die Rechnung steht in `TrafficSim`; hier wird nur gezeigt: Lage aus der Simulation (zwischen zwei
## Schritten überblendet), Detailstufen nach Abstand, drehende Räder, Brems- und Warnlichter, bei Rädern der Fahrer.
## Autos geben sich mit `hijack()` an den Spieler ab (siehe `TrafficCarBody`); Busse, Räder und Roller nicht.

const B := preload("res://scripts/life/traffic/traffic_balance.gd")
const LOD_NEAR := 30.0                    # bis hierher mit einzelnen Rädern
const LOD_MID := 75.0                     # bis hierher die volle Karosserie, dahinter die grobe Stufe
const DOOR_Z := [-4.5, 0.0, 4.55]          # Mitte der drei Türen (vorn, Mitte, hinten) entlang der Wagenachse (vorn ist −z), vom Modell abgemessen
const DOOR_W := 1.25
const DOOR_H := 1.92
const DOOR_Y := 1.34
const DOOR_X := 1.298                      # Außenhaut des Busses liegt bei 1,275 m
const DOOR_TIME := 0.9                     # so lange dauert Öffnen und Schließen (s)

const HEIGHTS := {"klein": 1.5, "kombi": 1.52, "limousine": 1.46, "suv": 1.72, "van": 2.4, "taxi": 1.7, "bus_solo": 3.2, "firetruck": 3.0,
	"bike": 1.75, "scooter": 1.75}

static var _paint_cache: Dictionary = {}
static var _brake_mat: StandardMaterial3D
static var _hazard_mat: StandardMaterial3D
static var _box_mesh: BoxMesh

var veh: TrafficVeh
var system: Node
var speed := 0.0                          # m/s, für Prüfungen und Geräusche
var lod := -1
var _near: Node3D                         # Karosserie ohne Räder + Räder einzeln
var _mid: MeshInstance3D                  # volle Stufe, Räder eingebacken
var _far: MeshInstance3D
var _doors: Node3D                        # Türen des Busses (Auftrag 56)
var _door_leaves: Array = []
var _door_t := 0.0
var _door_target := 0.0
var _wheels: Array = []                   # {node, radius}
var _brake: Node3D
var _hazard: Node3D
var _two: TwoWheeler
var _last_two_speed := 0.0               # Tempo im vorigen Bild (Ausrollen erkennen)
var _emergency: TrafficEmergency          # nur bei Einsatzfahrzeugen (Auftrag 55, System `wanted`)
var rider_gone := false                   # der Fahrer ist abgeworfen (Auftrag 55, `riders`): der Körper ist leer und wird entfernt
var _spin := 0.0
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
		if mesh.surface_get_material(s) is ShaderMaterial:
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
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(v.hw * 2.0, height, v.hl * 2.0)
	cs.shape = box
	cs.position.y = height * 0.5
	add_child(cs)
	match v.kind:
		"bike", "scooter":
			_build_two_wheeler()
		"bus":
			_build_bus()
		_:
			_build_car()
	_signal_materials()
	if v.kind != "bike" and v.kind != "scooter":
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
	_two.setup(veh.kind)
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


func _build_bus() -> void:
	_mid = MeshInstance3D.new()
	_mid.mesh = CarModels.merged("bus_solo")
	_paint_surfaces(_mid, veh.paint)
	add_child(_mid)
	_build_doors()
	_far = MeshInstance3D.new()
	_far.mesh = CarModels.far("bus_solo")
	_paint_surfaces(_far, veh.paint)
	add_child(_far)
	_far.visible = false


## Echte Türen (Auftrag 56): je Tür zwei Flügel in Wagenfarbe mit Scheibe und Gummikante vor der Öffnung an der rechten Seite.
## Bei offener Tür gleiten sie nach außen und zur Seite; dahinter bleibt der Einstieg mit warmem Innenlicht.
static var _door_mats: Dictionary = {}


static func _door_mat(key: String) -> StandardMaterial3D:
	if _door_mats.has(key):
		return _door_mats[key]
	var m := StandardMaterial3D.new()
	match key:
		"glass":
			m.albedo_color = Color(0.1, 0.14, 0.18, 0.78)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.metallic = 0.2
			m.roughness = 0.2
		"band":
			m.albedo_color = Color(0.62, 0.05, 0.07)
			m.roughness = 0.45
		"rubber":
			m.albedo_color = Color(0.03, 0.03, 0.035)
			m.roughness = 0.9
	_door_mats[key] = m
	return m


func _door_box(parent: Node3D, mat: Material, size: Vector3, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	if _box_mesh == null:
		_box_mesh = BoxMesh.new()
	mi.mesh = _box_mesh
	mi.material_override = mat
	mi.scale = size
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _build_doors() -> void:
	_doors = Node3D.new()
	add_child(_doors)
	var paint := paint_material(veh.paint)
	var leaf_w: float = DOOR_W * 0.5 - 0.015
	for cz in DOOR_Z:
		for side in [-1.0, 1.0]:
			var leaf := Node3D.new()
			leaf.position = Vector3(DOOR_X, DOOR_Y, cz + side * (leaf_w * 0.5 + 0.008))
			_doors.add_child(leaf)
			_door_box(leaf, paint, Vector3(0.05, DOOR_H, leaf_w), Vector3.ZERO)
			_door_box(leaf, _door_mat("glass"), Vector3(0.02, DOOR_H * 0.66, leaf_w - 0.1), Vector3(0.03, DOOR_H * 0.15, 0.0))
			_door_box(leaf, _door_mat("band"), Vector3(0.056, DOOR_H * 0.26, leaf_w), Vector3(0.0, -DOOR_H * 0.37, 0.0))
			_door_box(leaf, _door_mat("rubber"), Vector3(0.06, DOOR_H, 0.03), Vector3(0.0, 0.0, -side * (leaf_w * 0.5 - 0.015)))
			_door_leaves.append({"node": leaf, "z": leaf.position.z, "side": side, "w": leaf_w})


## Offenheit der Türen 0..1 (nur Bild); bewegt sich weich auf den Sollwert der Rechnung zu.
func _update_doors(delta: float) -> void:
	if _doors == null:
		return
	var target := veh.door_target()
	if target != _door_target:
		_door_target = target
		if lod <= 1 and system != null and system.has_method("door_sound"):
			system.door_sound(self, target > 0.5)
	var vis := lod <= 1
	if _doors.visible != vis:
		_doors.visible = vis
	if absf(_door_t - target) < 0.001:
		return
	_door_t = move_toward(_door_t, target, delta / DOOR_TIME)
	var e := smoothstep(0.0, 1.0, _door_t)
	for l in _door_leaves:
		var n: Node3D = l["node"]
		var side: float = l["side"]
		n.position.z = float(l["z"]) + side * float(l["w"]) * 0.92 * e
		n.position.x = DOOR_X + 0.16 * minf(1.0, e * 2.0)


## Wie weit die Türen gerade offen sind (0 zu, 1 ganz auf).
func door_open() -> float:
	return smoothstep(0.0, 1.0, _door_t)


func _build_car() -> void:
	var info := CarModels.parts(veh.model)
	_near = Node3D.new()
	add_child(_near)
	var body := MeshInstance3D.new()
	body.mesh = info["body"]
	_paint_surfaces(body, veh.paint)
	_near.add_child(body)
	for w in info["wheels"]:
		var holder := Node3D.new()
		holder.position = w["pos"]
		var mi := MeshInstance3D.new()
		mi.mesh = w["mesh"]
		holder.add_child(mi)
		_near.add_child(holder)
		_wheels.append({"node": holder, "radius": maxf(float(w["radius"]), 0.2)})
	_mid = MeshInstance3D.new()
	_mid.mesh = CarModels.merged(veh.model)
	_paint_surfaces(_mid, veh.paint)
	add_child(_mid)
	_far = MeshInstance3D.new()
	_far.mesh = CarModels.far(veh.model)
	_paint_surfaces(_far, veh.paint)
	add_child(_far)


func _build_signals() -> void:
	var hl := veh.hl
	var hw := veh.hw
	_brake = Node3D.new()
	_brake.visible = false
	add_child(_brake)
	for sx in [-1.0, 1.0]:
		_brake.add_child(_light_box(_brake_mat, Vector3(sx * hw * 0.68, 0.78, hl - 0.02), Vector3(0.28, 0.1, 0.04)))
	_hazard = Node3D.new()
	_hazard.visible = false
	add_child(_hazard)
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
	return _two != null and not rider_gone and veh != null and (veh.kind == "bike" or veh.kind == "scooter")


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
	if not has_rider():
		return ""
	var h := _riders()
	if h == null or not h.has_method("hint_for"):
		return ""
	return String(h.call("hint_for", self, player))


func interact(player: Node) -> void:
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
	var p := veh.prev_pos.lerp(veh.pos, alpha)
	var a0 := atan2(-veh.prev_dir.x, -veh.prev_dir.y)
	var a1 := atan2(-veh.dir.x, -veh.dir.y)
	var yaw := lerp_angle(a0, a1, alpha)
	global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, 0.0, p.y))
	speed = veh.speed


## Räder drehen, Lichter schalten (nur Bild; vom System jedes Bild gerufen).
func update_visual(delta: float, blink_on: bool) -> void:
	if _emergency != null:
		_emergency.tick(delta)
	if _near != null and lod == 0:
		_spin += veh.speed * delta
		for w in _wheels:
			(w["node"] as Node3D).rotation.x = -_spin / float(w["radius"])
	if _two != null and lod <= 1:
		# Auftrag 55 (riders3): getreten wird nur bei Fahrt ohne Bremsen und ohne Ausrollen; im Stand steht die Kurbel
		var pedal: bool = veh.speed > B.BIKE_PEDAL_MIN_SPEED and not veh.braking and veh.speed >= _last_two_speed - 0.01
		_last_two_speed = veh.speed
		_two.input_throttle = 1.0 if pedal else 0.0
		_two.speed = veh.speed
		_two._animate(delta)
	_update_doors(delta)
	if _brake != null:
		var b := veh.braking or (veh.speed < 0.2 and veh.state != "drive")
		if b != _last_brake:
			_last_brake = b
			_brake.visible = b
	if _hazard != null:
		var h := veh.hazard and blink_on
		if h != _last_hazard:
			_last_hazard = h
			_hazard.visible = h
