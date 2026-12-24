extends SceneTree
## Liefert `tools/fit_grips.py` die Maße: Haut und Skelett der rechten Hand, dazu je Waffe die sichtbare Oberfläche (Raum der Waffe, Maßstab 1),
## ihre Marken und die Griffe, die gerade gelten. `godot --headless --path godot --script tools/export_grips.gd -- --aus=<ordner>`


func _initialize() -> void:
	var out := "/tmp/griffe"
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--aus="):
			out = String(a).substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	HandStyle.use("echt")
	var cam := Camera3D.new()
	root.add_child(cam)
	var hands := Hands.new()
	cam.add_child(hands)
	await process_frame
	await process_frame
	var sk: Skeleton3D = hands.skeletons[1]
	var mesh := (sk.get_node("Hand") as MeshInstance3D).mesh as ArrayMesh
	var arr := mesh.surface_get_arrays(0)
	var d := {"verts": _v(arr[Mesh.ARRAY_VERTEX]), "bones": Array(arr[Mesh.ARRAY_BONES]), "weights": Array(arr[Mesh.ARRAY_WEIGHTS]), "index": Array(arr[Mesh.ARRAY_INDEX])}
	var rest: Array = []
	for b in sk.get_bone_count():
		var fix: Quaternion = (sk.get_meta("fix") as Array)[b]
		rest.append({"parent": sk.get_bone_parent(b), "pos": _p(sk.get_bone_pose_position(b)), "fix": [fix.x, fix.y, fix.z, fix.w], "inv": _xf(sk.get_bone_global_rest(b).affine_inverse())})
	d["rest"] = rest
	var chains: Array = []
	for c in 5:
		chains.append({"bones": HandGrip._bones(c), "tip": _p(HandGrip.bone_xf(sk, int(HandGrip._bones(c)[2])).affine_inverse() * HandGrip.chain_points(sk, c)[3])})
	d["chains"] = chains
	var angles := PackedFloat32Array()
	for i in HandGrip.SIZE:
		angles.append(5.0 + 1.5 * i)
	HandGrip.pose(sk, 1, angles)
	d["probe"] = {"angles": Array(angles), "tips": [_p(HandGrip.chain_points(sk, 1)[3]), _p(HandGrip.chain_points(sk, 4)[3])]}
	_save(out + "/hand.json", d)
	for id: String in HandsBalance.WEAPONS:
		hands._remove_weapon()
		hands.set_weapon(id)
		for i in 60:
			hands.update_motion(0.016, 0.0, 0.0, false)
		var w: Node3D = hands.weapon_node
		var tris: Array = []
		for m in w.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			if mi.mesh == null or not mi.is_visible_in_tree():
				continue
			var xf := w.global_transform.affine_inverse() * mi.global_transform
			var name := String(w.get_path_to(mi))
			var pts: Array = []
			for q in mi.mesh.get_faces():
				pts.append_array(_p(xf * q))
			tris.append({"name": name, "tris": pts})
		var marks := {}
		for k in hands._marks:
			marks[k] = _p(hands._marks[k])
		var e := {"scale": hands._wp.get("scale", 1.0), "parts": tris, "marks": marks, "grips": {}, "frame": _xf(hands.weapon_now())}
		for side in 2:
			var key := String(hands._wp.get("l" if side == 0 else "r", ""))
			if key != "":
				e["grips"][key] = {"side": side, "xf": _xf(hands._hand_in_item(key, 1.0)), "angles": Array(hands._grip_of(key, side))}
		_save("%s/%s.json" % [out, id], e)
		print(id, " ", tris.size(), " Teile")
	quit()


func _p(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


func _v(a: PackedVector3Array) -> Array:
	var o: Array = []
	for q in a:
		o.append(_p(q))
	return o


func _xf(t: Transform3D) -> Array:
	return [_p(t.basis.x), _p(t.basis.y), _p(t.basis.z), _p(t.origin)]


func _save(path: String, d: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d, "", true, true))
