extends SceneTree
## Vorbereitung des zurückfallenden Lichts (Auftrag 68, docs/platz/licht.md): zwei VoxelGI-Netze, eins fein um den Platz, eins grob über die
## ganze Karte. Gebaut aus einfachen Stellvertretern (Farbe je Dreieck gerundet), weil VoxelGI unsere eigenen Shader nicht liest.
## Nach jedem Neubau der Welt laufen lassen:
##   godot --headless --path godot --script res://tools/build_licht.gd -- [--nur=platz|karte]

const BOXES := {
	# Mitte, Größe, Feinheit (Felder an der langen Seite)
	"platz": [Vector3(-3.0, 27.0, 18.0), Vector3(250.0, 60.0, 250.0), VoxelGI.SUBDIV_512],
	"karte": [Vector3(20.0, 38.0, -40.0), Vector3(1400.0, 82.0, 1400.0), VoxelGI.SUBDIV_512],
}
const LEVELS := 5.0                       # Farbstufen je Kanal

var _groups := {}                         # Farbe -> PackedVector3Array
var _box := AABB()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--nur="):
			only = String(a).trim_prefix("--nur=")
	var t0 := Time.get_ticks_msec()
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "home": "0", "menu": "0", "systems": "none", "stream": "0"}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	for key: String in BOXES:
		if only != "" and only != key:
			continue
		_box = AABB(BOXES[key][0] - BOXES[key][1] * 0.5, BOXES[key][1])
		_groups.clear()
		_collect(main.world, key == "platz")
		var holder := Node3D.new()
		var tris := 0
		for c: Color in _groups:
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = _groups[c]
			tris += (_groups[c] as PackedVector3Array).size() / 3
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var mat := StandardMaterial3D.new()
			mat.albedo_color = c
			m.surface_set_material(0, mat)
			var mi := MeshInstance3D.new()
			mi.mesh = m
			holder.add_child(mi)
		root.add_child(holder)
		var gi := VoxelGI.new()
		gi.size = _box.size
		gi.position = _box.get_center()
		gi.subdiv = BOXES[key][2]
		root.add_child(gi)
		print("%s: %d Dreiecke in %d Farben nach %.0f s" % [key, tris, _groups.size(), (Time.get_ticks_msec() - t0) / 1000.0])
		gi.bake(holder)
		var path := "res://assets/platz/licht/voxel_%s.res" % key
		var err := ResourceSaver.save(gi.data, path, ResourceSaver.FLAG_COMPRESS)
		print("%s: %s, %d Felder, %d KB, %.0f s" % [key, error_string(err), gi.data.get_data_cells().size() / 16, FileAccess.get_file_as_bytes(path).size() / 1024, (Time.get_ticks_msec() - t0) / 1000.0])
		holder.queue_free()
		gi.queue_free()
		await process_frame
	OS.kill(OS.get_process_id())


## Nur, was Licht wirft und feststeht: Boden, Häuser, Torburg, Bäume. Kleinkram und Fahrzeuge bleiben draußen.
func _collect(world: Node, fine: bool) -> void:
	for n: GeometryInstance3D in world.find_children("*", "GeometryInstance3D", true, false):
		if not n.is_visible_in_tree():
			continue
		var mesh: Mesh = null
		var xfs: Array[Transform3D] = [n.global_transform]
		if n is MeshInstance3D:
			mesh = (n as MeshInstance3D).mesh
		elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null:
			var mm := (n as MultiMeshInstance3D).multimesh
			mesh = mm.mesh
			xfs.clear()
			for i in mm.instance_count:
				xfs.append(n.global_transform * mm.get_instance_transform(i))
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var mat: Material = n.material_override
			if mat == null and n is MeshInstance3D:
				mat = (n as MeshInstance3D).get_surface_override_material(s)
			if mat == null:
				mat = mesh.surface_get_material(s)
			if not mat is ShaderMaterial or (mat as ShaderMaterial).shader == null:
				continue
			var kind := (mat as ShaderMaterial).shader.resource_path.get_file().get_basename()
			var base := Color(0, 0, 0, 0)
			match kind:
				"fassade": base = Color(1, 1, 1, 0)
				"roof": base = Color(0.9, 0.9, 0.9, 0)
				"stone": base = Color(0.42, 0.37, 0.30)
				"ground": base = Color(0.36, 0.35, 0.34)
				"wiese": base = Color(0.22, 0.30, 0.12)
				"leaf": base = Color(0.24, 0.33, 0.13)
				_: continue
			if kind == "leaf" and not fine and s > 0:
				continue
			_add(mesh, s, xfs, base, kind)


func _add(mesh: Mesh, s: int, xfs: Array[Transform3D], base: Color, kind: String) -> void:
	var a := mesh.surface_get_arrays(s)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var col: PackedColorArray = a[Mesh.ARRAY_COLOR] if a[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var n := idx.size() if idx.size() > 0 else v.size()
	var step := 9 if kind == "leaf" else 3         # Kronen lassen Licht durch: nur jedes dritte Blatt
	for xf in xfs:
		if not _box.intersects(xf * mesh.get_aabb()):
			continue
		for i in range(0, n - 2, step):
			var i0 := idx[i] if idx.size() > 0 else i
			var i1 := idx[i + 1] if idx.size() > 0 else i + 1
			var i2 := idx[i + 2] if idx.size() > 0 else i + 2
			var c := base
			if base.a == 0.0:
				var k := col[i0] if col.size() > 0 else Color(0.7, 0.66, 0.6)
				c = Color(k.r * base.r, k.g * base.g, k.b * base.b)
			c = Color(ceilf(c.r * LEVELS) / LEVELS, ceilf(c.g * LEVELS) / LEVELS, ceilf(c.b * LEVELS) / LEVELS) if base.a == 0.0 else c
			if not _groups.has(c):
				_groups[c] = PackedVector3Array()
			_groups[c].append(xf * v[i0])
			_groups[c].append(xf * v[i1])
			_groups[c].append(xf * v[i2])
