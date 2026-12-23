extends SceneTree
## Trägt im Hof der Startwohnung alles, was man sieht (Auftrag 66, docs/wohnung.md)? Vergleicht von oben die gezeichneten Flächen des Häuserblocks
## mit den festen Körpern: Dächer, Vordächer, Tonnen und Container bis 6 m Höhe, auf die man klettern kann. Ohne die Stadt, in Sekunden.
##   godot --headless --path godot --script tools/check_yard_solid.gd      Ausgang 1 bei Fehlern

const STEP := 0.25
const LOW := 0.4                        # darunter ist es Boden oder Kleinkram
const HIGH := 6.0                       # höher kommt niemand
const SINK := 0.3                       # so viel tiefer als gezeichnet darf man stehen


func _initialize() -> void:
	await process_frame
	var placement: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/placement.json"))
	var HB = load("res://scripts/home/home_builder.gd")
	var place := Node3D.new()
	root.add_child(place)
	place.global_transform = HB.frame(placement["home"])
	HB.outside(place, placement["home"])
	var near: Array = placement["footprints"].filter(func(r: Array) -> bool:
		return not r.is_empty() and Vector2(r[0], -r[1]).distance_to(Vector2(place.position.x, place.position.z)) < 90.0)
	root.add_child(load("res://scripts/solids.gd").prisms(near, 0.0, 14.0, "Haeuser"))
	for i in 3:
		await physics_frame
	var drawn: Array = []
	for mi: MeshInstance3D in place.find_children("Block_*", "MeshInstance3D", true, false):
		drawn.append(mi.mesh.generate_triangle_mesh())
	var space := root.get_world_3d().direct_space_state
	var holes := {}
	var count := 0
	var x := -5.4
	while x < 27.0:
		var z := 0.1
		while z < 19.0:
			var top := -1.0
			for t: TriangleMesh in drawn:
				var h := t.intersect_ray(Vector3(x, 40, z), Vector3.DOWN)
				if not h.is_empty():
					top = maxf(top, (h["position"] as Vector3).y)
			if top > LOW and top < HIGH:
				count += 1
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(place.to_global(Vector3(x, top + 0.6, z)), place.to_global(Vector3(x, -1, z)), 1))
				# beginnt der Strahl schon in einem Körper, steht dort etwas Höheres: Es trägt
				var inside := space.intersect_point(_point(place.to_global(Vector3(x, top - 0.1, z))))
				var y: float = place.to_local(hit["position"]).y if not hit.is_empty() else -9.0
				if inside.is_empty() and y < top - SINK:
					var key := "%.1f" % top
					if not holes.has(key):
						holes[key] = [0, Rect2(x, z, 0, 0)]
					holes[key][0] += 1
					holes[key][1] = (holes[key][1] as Rect2).expand(Vector2(x, z))
			z += STEP
		x += STEP
	var lost := 0
	for k: String in holes:
		lost += holes[k][0]
		print("  Höhe %s m: %d Stellen ohne Körper, x %s" % [k, holes[k][0], holes[k][1]])
	print("%s %d von %d Trittflächen tragen nicht" % ["OK    " if lost <= count * 0.02 else "FEHLER", lost, count])
	quit(0 if lost <= count * 0.02 else 1)


static func _point(at: Vector3) -> PhysicsPointQueryParameters3D:
	var q := PhysicsPointQueryParameters3D.new()
	q.position = at
	q.collision_mask = 1
	return q
