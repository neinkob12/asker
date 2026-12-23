extends "res://tools/koerper_lab.gd"
## Prüfstand „Angefahren werden“ (Auftrag 66): die ebene Platte aus `koerper_lab.gd`, dazu der echte Spieler, das echte Fahren auf
## Zweirädern (`Riding`), das System `riders` und Verkehrsautos, die geradeaus fahren und den echten Zusammenstoß des Verkehrs benutzen.
## Benutzt von `measure_hits.gd` (Tabelle), `film_hits.gd` (Bilder), `check_player_hit.gd` und `check_wheelie.gd`.

class FakeMenus extends Node:
	func is_open() -> bool:
		return false

class FakeWorld extends Node3D:
	var placement := {"spawn": {"x": 0.0, "y": 0.0}, "props": []}
	var claimed := {}

class Toasts extends Node:
	var last := ""
	func toast(t: String, _k := "") -> void:
		last = t
	func damage_flash(_s := 0.35) -> void:
		pass

class FullGame extends Game:
	var riding: Node
	var menus: Node
	var world: Node3D
	var hud: Node
	var args := {}
	var busy_scene := false
	var game_ready := true
	var patrol = null
	var day_night = null
	var customers = null
	func player_pos() -> Vector3:
		if current_vehicle != null:
			return current_vehicle.global_position
		if riding != null and riding.mounted != null:
			return riding.mounted.global_position
		return player.global_position
	func player_mode() -> String:
		if current_vehicle != null:
			return "car"
		return "bike" if riding != null and riding.mounted != null else ""


## Der Verkehr ohne Stadt: Die echte Klasse mit ihrer Rechnung der Zusammenstöße, aber ohne Netz; die Fahrzeuge fahren geradeaus.
class StraightTraffic extends Node:
	var real: Node
	var game: Node
	var gs: Node
	func _physics_process(dt: float) -> void:
		var B = load("res://scripts/life/traffic/traffic_balance.gd")
		for v in real.sim.vehicles.duplicate():
			var halt = v.get("halt")
			if halt != null and halt > 0.0:
				v.speed = move_toward(v.speed, 0.0, halt * dt)
				if v.speed <= 0.0:
					v.halt = 0.0
					v.state = "dwell"
			if v.state == "drive" or v.speed > 0.0:
				v.pos += v.dir * v.speed * dt
			v.snap_pose()
			if v.node != null and is_instance_valid(v.node):
				v.node.apply_pose(1.0)
				v.node.update_visual(dt, true)
		real.sim.time += dt
		real._check_contacts()


var gs: Node
var player
var riding
var riders
var tr
var driver_node


func full(t: SceneTree, with_gore := false) -> void:
	tree = t
	gs = tree.root.get_node("GameState")
	gs.save_path = "user://hit_lab.json"
	gs.autosave_enabled = false
	PedC = load("res://scripts/pedestrian.gd")
	VehicleC = load("res://scripts/vehicle.gd")
	ground = StaticBody3D.new()
	_box(ground, Vector3(400, 2, 1200), Vector3(0, -1, 0))
	tree.root.add_child(ground)
	var region := NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.vertices = PackedVector3Array([Vector3(-190, 0, -590), Vector3(190, 0, -590), Vector3(190, 0, 590), Vector3(-190, 0, 590)])
	nm.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	region.navigation_mesh = nm
	tree.root.add_child(region)
	var g := FullGame.new()
	game = g
	g.peds = Node3D.new()
	g.add_child(g.peds)
	g.menus = FakeMenus.new()
	g.add_child(g.menus)
	g.world = FakeWorld.new()
	g.add_child(g.world)
	g.hud = Toasts.new()
	g.add_child(g.hud)
	tree.root.add_child(g)
	player = load("res://scripts/player.gd").new()
	player.add_to_group("player")
	g.player = player
	g.add_child(player)
	player.global_position = Vector3(60, 0, 0)
	riding = load("res://scripts/riding.gd").new()
	g.riding = riding
	g.add_child(riding)
	riding.setup(g, player, g.world, g.hud)
	if with_gore:
		gore = load("res://scripts/crime/gore.gd").new()
		g.add_child(gore)
	impact = load("res://scripts/impact/impact_system.gd").new()
	g.add_child(impact)
	impact.setup(g)
	g.systems["impact"] = impact
	riders = load("res://scripts/riders/riders_system.gd").new()
	g.add_child(riders)
	riders.setup(g)
	g.systems["riders"] = riders
	tr = load("res://scripts/life/traffic/traffic_system.gd").new()
	tr.game = g
	tr.sim = load("res://scripts/life/traffic/traffic_sim.gd").new()
	tr.enabled = true
	g.add_child(tr)
	tr.set_physics_process(false)
	tr.set_process(false)
	g.systems["traffic"] = tr
	var st := StraightTraffic.new()
	st.real = tr
	st.game = g
	st.gs = gs
	g.add_child(st)
	for i in 6:
		await tree.physics_frame


## Ein Fahrzeug des Verkehrs, das mit `speed` m/s in −Z fährt. `kind` "car", "bus", "bike", "scooter", "motorbike", "ambulance" …
func traffic_vehicle(kind: String, model: String, at: Vector3, speed: float, half := Vector2(0.95, 1.965)):
	var v = load("res://scripts/life/traffic/traffic_veh.gd").new()
	serial += 1
	v.id = 7000 + serial
	v.kind = kind
	v.model = model
	v.paint = Color(0.72, 0.12, 0.1)
	v.seed_value = 4000 + serial
	v.hw = half.x
	v.hl = half.y
	v.pos = Vector2(at.x, at.z)
	v.dir = Vector2(0, -1)
	v.speed = speed
	v.gear = 3 if kind == "bike" else 0
	v.snap_pose()
	tr.sim.lane_veh = [[]]          # eine gedachte Spur, damit sich Zweiräder abmelden können
	tr.sim.vehicles.append(v)
	var b = load("res://scripts/life/traffic/traffic_body.gd" if kind in ["bus", "bike", "scooter", "motorbike"] else "res://scripts/life/traffic/traffic_car_body.gd").new()
	v.node = b
	tr.bodies[v.id] = b
	b.position = Vector3(at.x, 0.0, at.z)             # gleich am Ort in den Baum, sonst fährt der Körper im ersten Schritt vom Ursprung dorthin
	b.rotation.y = 0.0
	tr.add_child(b)
	b.build(v, tr)
	return v


const RIDER_HALF := {"bike": Vector2(0.3, 0.9), "scooter": Vector2(0.28, 0.75), "motorbike": Vector2(0.4, 1.05)}


## Ein Fahrer auf dem Zweirad im Verkehr. `yaw` 0 = fährt in −Z.
func rider(kind: String, at: Vector3, speed := 0.0, dir := Vector2(0, -1)):
	var v = traffic_vehicle(kind, kind, at, speed, RIDER_HALF[kind])
	v.dir = dir
	v.snap_pose()
	v.node.apply_pose(1.0)
	return v


## Setzt den Spieler auf ein Zweirad (oder zu Fuß, `kind` = "") an `at`, Blick quer zur Fahrbahn (`yaw`).
func seat_player(kind: String, at: Vector3, yaw := PI * 0.5):
	gs.health = 100.0
	gs.down = false
	player.global_position = at + Vector3(0, 0.05, 0)
	player.rotation.y = yaw
	player.velocity = Vector3.ZERO
	if kind == "":
		return null
	var w = riding._make_wheeler(kind, Transform3D(Basis(Vector3.UP, yaw), at + Vector3(0, 0.02, 0)))
	w.set_meta("own", true)
	riding.mount(w)
	return w


func clear() -> void:
	for v in tr.sim.vehicles.duplicate():
		if v.node != null and is_instance_valid(v.node):
			v.node.queue_free()
	tr.sim.vehicles.clear()
	tr.bodies.clear()
	tr._hit_cd.clear()
	if game.current_vehicle != null:
		game.current_vehicle.queue_free()
		game.current_vehicle = null
	if riding.mounted != null:
		riding.force_dismount()
	for w in riding.wheelers.duplicate():
		riding.release(w)
	for n in tree.get_nodes_in_group("fallen_bikes"):
		n.queue_free()
	if impact.get("you") != null:
		impact.you.cancel(true)
	for p in game.peds.get_children():
		if not p.has_meta("player_body"):
			p.queue_free()
	riders.riders.clear()
	riders.bikes.clear()
	riders.landed.clear()
	for i in 4:
		await tree.physics_frame
