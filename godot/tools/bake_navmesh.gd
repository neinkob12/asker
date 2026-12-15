extends SceneTree
## Backt das Navigationsnetz der Gehwege aus assets/world/walkable.glb nach data/navmesh.res.
## Aufruf: godot --headless --path godot --script tools/bake_navmesh.gd   (dauert etwa eine halbe Minute)

func _init() -> void:
	var root_scene := (load("res://assets/world/walkable.glb") as PackedScene).instantiate()
	var mi := root_scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var nm := NavigationMesh.new()
	nm.cell_size = 0.25
	nm.cell_height = 0.1
	nm.agent_radius = 0.35
	nm.agent_height = 1.8
	nm.agent_max_climb = 0.3
	nm.agent_max_slope = 45.0
	nm.region_min_size = 4.0
	nm.region_merge_size = 20.0
	nm.edge_max_length = 12.0
	nm.edge_max_error = 1.3
	nm.vertices_per_polygon = 6.0
	var src := NavigationMeshSourceGeometryData3D.new()
	src.add_mesh(mi.mesh, mi.transform)
	var t0 := Time.get_ticks_msec()
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	print("Navmesh: ", nm.get_polygon_count(), " Polygone, ", nm.get_vertices().size(), " Ecken, ", (Time.get_ticks_msec() - t0), " ms")
	var err := ResourceSaver.save(nm, "res://data/navmesh.res", ResourceSaver.FLAG_COMPRESS)
	print("Gespeichert: ", err)
	quit()
