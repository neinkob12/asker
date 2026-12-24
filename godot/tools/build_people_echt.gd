extends SceneTree
## Vorzeige-Platz, Leute: macht aus den Rohnetzen von tools/build_people_echt.py gepackte Netze (`assets/platz/leute/<name>_<stufe>.res`).
##   godot --headless --path godot --script res://tools/build_people_echt.gd -- --quelle=/tmp/leute [--nur=m1_1,f1_1]

const MORPH := 15                # Zahlen je Punkt: Lidschlag und vier Mienen (netz.py, MIENEN)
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
	var uv2 := (cut.call(n * 8) as PackedByteArray).to_vector2_array()
	if String(s["kind"]) == "fern":
		a[Mesh.ARRAY_TEX_UV2] = uv2
	a[Mesh.ARRAY_COLOR] = (cut.call(n * 16) as PackedByteArray).to_color_array()
	var lid := (cut.call(n * 4 * MORPH) as PackedByteArray).to_float32_array()
	a[Mesh.ARRAY_BONES] = (cut.call(n * 16) as PackedByteArray).to_int32_array()
	a[Mesh.ARRAY_WEIGHTS] = (cut.call(n * 16) as PackedByteArray).to_float32_array()
	a[Mesh.ARRAY_INDEX] = (cut.call(int(s["t"]) * 12) as PackedByteArray).to_int32_array()
	var kind := String(s["kind"])
	if kind == "solid":            # nur Schatten: Ort und Knochen genügen
		for k: int in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_COLOR]:
			a[k] = null
	var flags := 0           # keine verdichteten Eckpunkte: Damit rechnet das Skelett falsch (Punkte fliegen durchs Bild)
	var moves := false
	for x in lid:
		moves = moves or absf(x) > 1e-6
	if (lv == 0 or lv == 1) and moves:
		# Lidschlag und vier Mienen je Punkt, in Zentimetern (halbe Genauigkeit reicht), hintereinander in CUSTOM0..3
		for c in 4:
			var raw := PackedByteArray()
			raw.resize(n * 8)
			for i in n:
				for k in 4:
					if c * 4 + k < MORPH:
						raw.encode_half(i * 8 + k * 2, lid[i * MORPH + c * 4 + k] * 100.0)
			a[Mesh.ARRAY_CUSTOM0 + c] = raw
			flags |= Mesh.ARRAY_CUSTOM_RGBA_HALF << (Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT + c * Mesh.ARRAY_FORMAT_CUSTOM_BITS)
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, flags)
	m.surface_set_name(m.get_surface_count() - 1, kind)
