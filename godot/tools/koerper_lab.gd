extends RefCounted
## Prüfstand für Körper (Auftrag 65, Session „Körper“): eine ebene Platte ohne Stadt, das System „Wucht“ mit einer Attrappe des Spiels,
## Passanten und Autos zum Anfahren. Benutzt von `film_koerper.gd` (Bilder) und `check_koerper.gd` (Zahlen).

class Game extends Node3D:
	var current_vehicle: Node3D
	var systems := {}
	var peds: Node3D
	var player: Node3D
	func player_pos() -> Vector3:
		return player.global_position
	func player_mode() -> String:
		return "car" if current_vehicle != null else ""


## Attrappe des Verkehrs: fährt gerade in −Z, hält nach dem Treffer sofort an (wie `hit_stop` im Spiel).
class Veh:
	var pos := Vector2.ZERO
	var dir := Vector2(0, -1)
	var hl := 6.0
	var hw := 1.27
	var speed := 0.0
	var kind := "bus"
	var state := "drive"
	var node: Node3D

class Sim:
	var vehicles: Array = []

class Traffic extends Node:
	var sim := Sim.new()
	var enabled := true
	var stopped := 0
	func hit_stop(v, _hold := 6.0, _honk := true) -> void:
		stopped += 1
		v.speed = 0.0
	func _physics_process(dt: float) -> void:
		for v in sim.vehicles:
			v.pos += v.dir * v.speed * dt
			v.node.global_position = Vector3(v.pos.x, 0.0, v.pos.y)

class BusBody extends Node3D:
	var veh: Veh


var tree: SceneTree
var traffic: Traffic
var game: Game
var impact: Node
var gore: Node
var ground: StaticBody3D
var PedC
var VehicleC
var serial := 0


func setup(t: SceneTree, with_gore := true) -> void:
	tree = t
	var gs: Node = tree.root.get_node("GameState")
	gs.save_path = "user://koerper_lab.json"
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
	game = Game.new()
	game.peds = Node3D.new()
	game.add_child(game.peds)
	game.player = Node3D.new()
	game.player.add_to_group("player")
	game.add_child(game.player)
	tree.root.add_child(game)
	game.player.global_position = Vector3(60, 0, 0)
	if with_gore:
		gore = load("res://scripts/crime/gore.gd").new()
		game.add_child(gore)
	impact = load("res://scripts/impact/impact_system.gd").new()
	game.add_child(impact)
	impact.setup(game)
	game.systems["impact"] = impact
	for i in 6:
		await tree.physics_frame


func _box(body: CollisionObject3D, size: Vector3, at: Vector3, tilt := 0.0) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = at
	cs.rotation.x = tilt
	body.add_child(cs)


## Gehwegkante (0,14 m) und drei Stufen neben der Bahn, zum Liegen darauf. Gibt den Körper zurück.
func add_steps(at: Vector3, mat: Material = null) -> StaticBody3D:
	var b := StaticBody3D.new()
	for k in 4:
		var size := Vector3(4.0, 0.16 * (k + 1), 0.32 if k < 3 else 3.0)
		var pos := Vector3(0, size.y * 0.5, -0.32 * k - (0.0 if k < 3 else 1.34))
		_box(b, size, pos)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.position = pos
		mi.material_override = mat
		b.add_child(mi)
	tree.root.add_child(b)
	b.global_position = at
	return b


func ped(at: Vector3, yaw := 0.0, seed_value := -1):
	serial += 1
	var p = PedC.new()
	game.peds.add_child(p)
	p.setup(9100 + serial if seed_value < 0 else seed_value, {}, "civil")
	p.global_position = at + Vector3(0, 0.02, 0)
	p.stand_still(false)
	p.look_yaw = yaw
	p.stand_yaw = yaw
	p.model.rotation.y = yaw
	return p


## Auto, das gleich mit `speed` m/s in −Z fährt.
func car(model: String, at: Vector3, speed: float, paint := Color(0.72, 0.12, 0.1)):
	var v = VehicleC.new()
	v.setup(model, paint)
	tree.root.add_child(v)
	v.place(Transform3D(Basis.IDENTITY, at), Vector3(0, 0, -speed))
	v.set_driver(true)
	v.test_input = Vector2(0.0, 0.0)
	game.current_vehicle = v
	return v


## Hält das Tempo, ohne der Federung ins Handwerk zu pfuschen (jeden Schritt gesetztes Tempo drückt den Wagen in den Boden).
static func keep(v, speed: float) -> void:
	if absf(-v.linear_velocity.z - speed) > speed * 0.02 + 0.05 or absf(v.linear_velocity.x) > 0.1:
		v.linear_velocity = Vector3(0, v.linear_velocity.y, -speed)


## Bus der Verkehrs-Rechnung (Kasten, 12 × 2,5 × 2,9 m) mit `speed` m/s in −Z.
func bus(at: Vector3, speed: float) -> Veh:
	if traffic == null:
		traffic = Traffic.new()
		game.add_child(traffic)
		game.systems["traffic"] = traffic
	var v := Veh.new()
	v.pos = Vector2(at.x, at.z)
	v.speed = speed
	var b := BusBody.new()
	b.veh = v
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(v.hw * 2.0, 2.6, v.hl * 2.0)
	mi.mesh = bm
	mi.position.y = 1.6
	b.add_child(mi)
	game.add_child(b)
	b.global_position = at
	v.node = b
	traffic.sim.vehicles.append(v)
	return v


static func hips(p) -> Vector3:
	return bone(p, "DEF-hips")


## Gezeichnete Lage eines Knochens (bei laufender Simulation aus den Körpern).
static func bone(p, bone_name: String) -> Vector3:
	if p.state == p.State.RAGDOLL or (p.get("stirred") != null and p.stirred):
		return Ragdoll.bone_world(p.ragdoll, p.skeleton, bone_name).origin
	var i: int = p.skeleton.find_bone(bone_name)
	if p.blend != null and p.blend.amount > 0.5 and i < p.blend.snapshot.size():
		return p.skeleton.global_transform * (p.blend.snapshot[i] as Transform3D).origin
	return p.skeleton.global_transform * p.skeleton.get_bone_global_pose(i).origin
