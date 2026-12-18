class_name PedManager
extends Node3D
## Navigationsnetz laden und Passanten auf den Gehwegen verteilen.

var region: NavigationRegion3D
var peds: Array[Pedestrian] = []
var actors: ActorStream                 # Laden nach Bedarf für Passanten (Auftrag 55, scripts/stream/actor_stream.gd)


func setup(count: int, _avoid: Vector3 = Vector3.ZERO) -> void:
	actors = ActorStream.new()
	add_child(actors)
	var main_args = get_parent().get("args") if get_parent() != null else null
	actors.enabled = StreamBalance.ACTORS_ENABLED and (main_args == null or String((main_args as Dictionary).get("stream", "1")) != "0")
	region = NavigationRegion3D.new()
	region.name = "Gehwege"
	region.navigation_mesh = load("res://data/navmesh.res") as NavigationMesh
	add_child(region)
	await get_tree().physics_frame
	await get_tree().physics_frame
	# Warten, bis das Navmesh wirklich in der Karte steht (die erste Synchronisierung kommt erst nach ein paar Bildern)
	var waited := 0
	var probe := Vector3(-4.0, 0.0, 31.5)
	while waited < 300:
		var nm := region.get_world_3d().navigation_map
		if NavigationServer3D.map_get_iteration_id(nm) > 0 and NavigationServer3D.map_get_closest_point(nm, probe).distance_to(probe) < 6.0:
			break
		await get_tree().physics_frame
		waited += 1
	var map := region.get_world_3d().navigation_map
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	for i in count:
		var p := NavigationServer3D.map_get_random_point(map, 1, true)
		var ped := Pedestrian.new()
		ped.name = "Passant%d" % i
		add_child(ped)
		ped.setup(1000 + i)
		ped.global_position = p
		peds.append(ped)
