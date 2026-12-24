extends SceneTree
## Vorzeige-Platz, Leute: macht aus den Rohnetzen von tools/build_people_echt.py gepackte Netze (`assets/platz/leute/<name>_<stufe>.res`).
##   godot --headless --path godot --script res://tools/build_people_echt.gd -- --quelle=/tmp/leute [--nur=m1_1,f1_1]

const OUT := "res://assets/platz/leute/"


func _initialize() -> void:
	var src := ""
	var only: PackedStringArray = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--quelle="):
			src = a.substr(9)
		elif a.begins_with("--nur="):
			only = a.substr(6).split(",")
	for f in DirAccess.get_files_at(src):
		if f.get_extension() != "json" or (not only.is_empty() and not only.has(f.get_basename())):
			continue
		var key := f.get_basename()
		var j := JSON.parse_string(FileAccess.get_file_as_string(src.path_join(f))) as Dictionary
		var bytes := FileAccess.get_file_as_bytes(src.path_join(key + ".bin"))
		for lv in (j["lods"] as Array).size():
			var m := ArrayMesh.new()
			for s: Dictionary in j["lods"][lv]:
				_surface(m, s, bytes, lv)
			m.set_meta("clothes", j["clothes"])
			var path := OUT + "%s_%d.res" % [key, lv]
			ResourceSaver.save(m, path, ResourceSaver.FLAG_COMPRESS)
			print(path, " ", FileAccess.get_file_as_bytes(path).size() / 1024, " KB")
	quit()


func _surface(m: ArrayMesh, s: Dictionary, bytes: PackedByteArray, lv: int) -> void:
	var n := int(s["v"])
	var off := [int(s["off"])]
	var cut := func(size: int) -> PackedByteArray:
		off[0] += size
		return bytes.slice(off[0] - size, off[0])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = (cut.call(n * 12) as PackedByteArray).to_vector3_array()
	a[Mesh.ARRAY_NORMAL] = (cut.call(n * 12) as PackedByteArray).to_vector3_array()
	a[Mesh.ARRAY_TANGENT] = (cut.call(n * 16) as PackedByteArray).to_float32_array()
	a[Mesh.ARRAY_TEX_UV] = (cut.call(n * 8) as PackedByteArray).to_vector2_array()
	a[Mesh.ARRAY_COLOR] = (cut.call(n * 16) as PackedByteArray).to_color_array()
	var lid := (cut.call(n * 12) as PackedByteArray).to_float32_array()
	a[Mesh.ARRAY_BONES] = (cut.call(n * 16) as PackedByteArray).to_int32_array()
	a[Mesh.ARRAY_WEIGHTS] = (cut.call(n * 16) as PackedByteArray).to_float32_array()
	a[Mesh.ARRAY_INDEX] = (cut.call(int(s["t"]) * 12) as PackedByteArray).to_int32_array()
	var kind := String(s["kind"])
	var flags := 0           # keine verdichteten Eckpunkte: Damit rechnet das Skelett falsch (Punkte fliegen durchs Bild)
	if lv == 0 and (kind == "skin" or kind == "brow"):
		# Lidschluss je Punkt, in Zentimetern (halbe Genauigkeit reicht)
		var img := PackedByteArray()
		img.resize(n * 8)
		for i in n:
			img.encode_half(i * 8, lid[i * 3] * 100.0)
			img.encode_half(i * 8 + 2, lid[i * 3 + 1] * 100.0)
			img.encode_half(i * 8 + 4, lid[i * 3 + 2] * 100.0)
		a[Mesh.ARRAY_CUSTOM0] = img
		flags |= Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, flags)
	m.surface_set_name(m.get_surface_count() - 1, kind)
