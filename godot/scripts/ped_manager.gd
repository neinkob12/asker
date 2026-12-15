class_name PedManager
extends Node3D
## Navigationsnetz laden und Passanten auf den Gehwegen verteilen.

var region: NavigationRegion3D
var peds: Array[Pedestrian] = []


func setup(count: int, avoid: Vector3 = Vector3.ZERO) -> void:
	region = NavigationRegion3D.new()
	region.name = "Gehwege"
	region.navigation_mesh = load("res://data/navmesh.res") as NavigationMesh
	add_child(region)
	await get_tree().physics_frame
	await get_tree().physics_frame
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
