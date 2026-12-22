extends SceneTree
## Packt die Zwischendatei von build_mocap.py zu einer Animationsbibliothek (Auftrag 59). Aufruf nur durch build_mocap.py.
## Regeln wie bei gaits.res: Gangarten haben je Doppelschritt genau eine Sekunde und beginnen mit dem Auftritt links; die Schrittlänge
## steht im Metadatum `stride` der Bibliothek, der Weg einmaliger Bewegungen in `travel` (je Bild x, z, Drehung; 30 Bilder/s).

## So weit darf die Kurve nach dem Ausdünnen danebenliegen: Beine genau (sonst rutschen die Füße), Arme und Kopf gröber
const TOL_LEG := 0.0012                  # rad
const TOL_ROT := 0.0045
const TOL_POS := 0.0008                  # m


func _opt(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--" + k + "="):
			return String(a).substr(k.length() + 3)
	return d


func _initialize() -> void:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_opt("in", "") + ".json"))
	var bin := FileAccess.open(_opt("in", "") + ".bin", FileAccess.READ)
	var r := (load("res://assets/characters/quaternius/AnimationLibrary_Godot_Standard.gltf") as PackedScene).instantiate()
	var ap := r.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var src := ap.get_animation("Walk_Formal")
	var base := String(src.track_get_path(0)).get_slice(":", 0)
	var lib := AnimationLibrary.new()
	var strides := {}
	var travel := {}
	var phase := {}
	var contact := {}
	var sources := {}
	var keys := 0
	var all := 0
	for c in doc["clips"]:
		var a := Animation.new()
		a.length = c["length"]
		a.loop_mode = Animation.LOOP_LINEAR if c["loop"] else Animation.LOOP_NONE
		a.step = 1.0 / float(doc["fps"])
		for t in c["tracks"]:
			var bone: String = t[0]
			var pos := bone == "hips"
			var path := NodePath(base + ":" + ("DEF-hips" if pos else bone))
			var n: int = t[2]
			bin.seek(int(t[1]))
			var raw := bin.get_buffer(n * (12 if pos else 16)).to_float32_array()
			var v := []
			for i in n:
				if pos:
					v.append(Vector3(raw[i * 3], raw[i * 3 + 1], raw[i * 3 + 2]))
				else:
					v.append(Quaternion(raw[i * 4], raw[i * 4 + 1], raw[i * 4 + 2], raw[i * 4 + 3]).normalized())
			if c["loop"] and not c.get("closed", false):
				v.append(v[0] if pos or (v[0] as Quaternion).dot(v[n - 1]) >= 0.0 else -(v[0] as Quaternion))
			var dt: float = a.length / (v.size() - 1) if c["loop"] or c.get("closed", false) else 1.0 / float(doc["fps"])
			var k := a.add_track(Animation.TYPE_POSITION_3D if pos else Animation.TYPE_ROTATION_3D)
			a.track_set_path(k, path)
			a.track_set_interpolation_loop_wrap(k, bool(c["loop"]))
			var keep := {0: true, v.size() - 1: true}
			var leg := false
			for part in ["thigh", "shin", "foot", "hips"]:
				leg = leg or part in bone
			var tol := TOL_POS if pos else (TOL_LEG if leg else TOL_ROT)
			_split(v, 0, v.size() - 1, keep, pos, tol)
			var order := keep.keys()
			order.sort()
			if order.size() == 2 and _same(v[0], v[v.size() - 1], pos, tol):
				order = [0]
			for i in order:
				if pos:
					a.position_track_insert_key(k, i * dt, v[i])
				else:
					a.rotation_track_insert_key(k, i * dt, v[i])
			keys += order.size()
			all += v.size()
		lib.add_animation(c["name"], a)
		sources[c["name"]] = c["source"]
		if c.has("stride"):
			strides[c["name"]] = snappedf(c["stride"], 0.0001)
		if c.has("travel"):
			var p := PackedVector3Array()
			for q in c["travel"]:
				p.append(Vector3(q[0], q[1], q[2]))
			travel[c["name"]] = p
		if c.has("phase"):
			phase[c["name"]] = PackedFloat32Array(c["phase"])
		if c.has("contact"):
			var q := PackedByteArray()
			for i in (c["contact"]["L"] as Array).size():
				q.append(int(c["contact"]["L"][i]) + 2 * int(c["contact"]["R"][i]))
			contact[c["name"]] = q
	lib.set_meta("stride", strides)
	lib.set_meta("travel", travel)
	lib.set_meta("phase", phase)
	lib.set_meta("contact", contact)         # je Bild: 1 = linker Fuß trägt, 2 = rechter, 3 = beide
	lib.set_meta("source", sources)
	lib.set_meta("about", doc["about"])
	var out := _opt("out", "res://assets/characters/people/mocap.res")
	print("gespeichert: %s (Fehler %d), %d Clips, %d von %d Schlüsseln, %.0f KB" % [out, ResourceSaver.save(lib, out, ResourceSaver.FLAG_COMPRESS),
			lib.get_animation_list().size(), keys, all, FileAccess.get_file_as_bytes(out).size() / 1024.0])
	r.free()
	quit()


func _same(a: Variant, b: Variant, pos: bool, tol: float) -> bool:
	return (a as Vector3).distance_to(b) < tol if pos else _angle(a, b) < tol


static func _angle(a: Quaternion, b: Quaternion) -> float:
	return 2.0 * acos(minf(absf(a.dot(b)), 1.0)) if absf(a.dot(b)) < 0.99999 else 2.0 * (a - (b if a.dot(b) > 0.0 else -b)).length()


## Ausdünnen: Schlüssel nur dort, wo die gerade Mischung zwischen den Nachbarn nicht reicht
func _split(v: Array, a: int, b: int, keep: Dictionary, pos: bool, tol: float) -> void:
	var worst := 0.0
	var at := -1
	for i in range(a + 1, b):
		var u := float(i - a) / (b - a)
		var e: float = (v[a] as Vector3).lerp(v[b], u).distance_to(v[i]) / tol if pos else _angle((v[a] as Quaternion).slerp(v[b], u), v[i]) / tol
		if e > worst:
			worst = e
			at = i
	if worst > 1.0:
		keep[at] = true
		_split(v, a, at, keep, pos, tol)
		_split(v, at, b, keep, pos, tol)
