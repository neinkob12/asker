extends SceneTree
## Sucht je Griff die Lage der Hand am Gegenstand (`palm`) und den Zielpunkt des Daumens für die echte Hand (Stil `echt`, Auftrag 66):
## godot --headless --path godot --script tools/tune_grips.gd -- --griffe=knife_r,bat_r
## Druckt fertige Zeilen für `HandsBalance.REAL_GRIPS`. Bewertet: Finger und Daumen liegen an, nichts steckt tief drin, Ziele werden getroffen.

const HOLD := {
	"pistol_r": ["pistol", 1], "revolver_r": ["revolver", 1], "revolver_l": ["revolver", 0], "smg_r": ["smg", 1], "smg_l": ["smg", 0],
	"shotgun_r": ["shotgun", 1], "shotgun_l": ["shotgun", 0], "bat_r": ["bat", 1], "bat_l": ["bat", 0], "knife_r": ["knife", 1],
	"knife_stab_r": ["knife", 1], "crowbar_r": ["crowbar", 1], "broken_bottle_r": ["broken_bottle", 1], "plank_r": ["plank", 1],
	"plank_l": ["plank", 0], "phone": ["", 1], "goods": ["", 1], "cash": ["", 1], "joint": ["", 1], "lighter": ["", 0],
}
var hands: Hands
var _verts := {}


func _initialize() -> void:
	HandStyle.use("echt")
	var keys: PackedStringArray = []
	var rounds := 3
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--griffe="):
			keys = String(a).substr(9).split(",")
	var cam := Camera3D.new()
	root.add_child(cam)
	hands = Hands.new()
	cam.add_child(hands)
	await process_frame
	for key in keys:
		if CarryBalance.GRIPS.has(key):              # Getragenes: Ergebnis gehört als `real_palm` in `CarryBalance.GRIPS`
			hands.start_carry(key, Node3D.new(), CarryBalance.raw_shapes(ThrowList.grip_shapes(key)), {"r": CarryBalance.GRIPS[key]}, CarryBalance.HELD.get(key, {}))
			_tune("carry_%s_r" % key, rounds)
			hands.stop_carry()
		else:
			_tune(key, rounds)
	quit()


func _tune(key: String, rounds: int) -> void:
	var hold: Array = HOLD.get(key, ["", 1])
	var weapon := String(hold[0])
	var side := int(hold[1])
	if HOLD.has(key):
		hands.set_weapon(weapon)
	for k in 60:
		hands.update_motion(0.016, 0.0, 0.0, false)
	var g: Dictionary = hands.grip_data(key).duplicate(true)
	if not g.has("real"):
		g["palm"] = HandsBalance.real_palm(g["palm"])
		if g.has("thumb") and (g["thumb"] as Dictionary).has("tip_hand"):
			g["thumb"]["tip_hand"] = HandsBalance.real_palm(g["thumb"]["tip_hand"])
		g["real"] = true
	var first := _cost(key, side, g)
	var best := first
	var start: Vector3 = g["palm"]
	var tkey := ""
	if g.has("thumb"):
		tkey = "tip_hand" if (g["thumb"] as Dictionary).has("tip_hand") else ("tip" if (g["thumb"] as Dictionary).has("tip") else "")
	for step: float in [0.008, 0.004, 0.002]:
		for r in rounds:
			var moved := false
			for p in (6 if tkey != "" else 3):
				for dir: float in [1.0, -1.0]:
					var trial := g.duplicate(true)
					var d := Vector3.ZERO
					d[p % 3] = dir * step
					if p < 3:
						trial["palm"] = (trial["palm"] as Vector3) + d
						if ((trial["palm"] as Vector3) - start).length() > 0.03:
							continue
					else:
						trial["thumb"][tkey] = (trial["thumb"][tkey] as Vector3) + d
					var c := _cost(key, side, trial)
					if float(c["sum"]) < float(best["sum"]) - 0.05:
						best = c
						g = trial
						moved = true
						break
			if not moved:
				break
	var out := "	\"%s\": {\"palm\": %s" % [key, _v(g["palm"])]
	if tkey != "":
		out += ", \"thumb\": %s" % _d(g["thumb"])
	print(out, "},")
	print("# ", key, " vorher ", first, " nachher ", best)
	hands._carry_grips.erase(key)


func _v(v: Vector3) -> String:
	return "Vector3(%.4f, %.4f, %.4f)" % [v.x, v.y, v.z]


func _d(d: Dictionary) -> String:
	var parts: PackedStringArray = []
	for k in d:
		var v: Variant = d[k]
		parts.append("\"%s\": %s" % [k, _v(v) if v is Vector3 else ("Vector2(%.0f, %.0f)" % [(v as Vector2).x, (v as Vector2).y] if v is Vector2 else str(v))])
	return "{" + ", ".join(parts) + "}"


func _cost(key: String, side: int, g: Dictionary) -> Dictionary:
	hands._carry_grips[key] = g
	var sk: Skeleton3D = hands.skeletons[side]
	var shapes := hands.grip_shapes(key, side)
	var pose := HandGrip.solve(sk, side, shapes, hands._grip_spec(key, g, side), HandGrip.from_curl(PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])))
	var miss := HandGrip.last_miss
	var deep := _deep(sk, side, shapes) * 1000.0
	var gap := 0.0
	var all := shapes.duplicate()
	for c in 5:
		var pts := HandGrip.chain_at(sk, side, c, pose)
		var radii := HandMesh.asset_radii(c) if c < 4 else [0.03, 0.0109, 0.009]
		var set := all if c == 4 else shapes
		for l in range(1 if c == 4 else 0, 3):
			var d := HandGrip.nearest(set, pts[l].lerp(pts[l + 1], 0.6)) - float(radii[l])
			gap += clampf(absf(d) * 1000.0, 0.0, 30.0) * (1.6 if l == 2 else 0.8)
			if c < 4:
				all.append(HandGrip.rod(pts[l], pts[l + 1], float(radii[l]) * 0.92))
	var far := 0.0
	for c in 5:
		if miss[c] > 0.0:
			far += maxf(miss[c] * 1000.0 - 1.5, 0.0) * (8.0 if c == 0 else 2.0)
	return {"sum": gap * 0.25 + far + maxf(deep - 3.0, 0.0) * 3.0, "gap": snappedf(gap, 0.1), "deep": snappedf(deep, 0.1), "far": snappedf(far, 0.1)}


## Eindringtiefe an jeder zweiten Ecke der Hand (die ganze Haut wäre für die Suche zu langsam).
func _deep(sk: Skeleton3D, side: int, shapes: Array) -> float:
	if not _verts.has(side):
		var arr := ((sk.get_node("Hand") as MeshInstance3D).mesh as ArrayMesh).surface_get_arrays(0)
		var list: Array = []
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for k in range(0, vs.size(), 7):
			if vs[k].z < 0.01:
				var b: PackedInt32Array = (arr[Mesh.ARRAY_BONES] as PackedInt32Array).slice(k * 4, k * 4 + 4)
				list.append([vs[k], b, (arr[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array).slice(k * 4, k * 4 + 4)])
		_verts[side] = list
	var mats: Array = []
	for b in sk.get_bone_count():
		mats.append(HandGrip.bone_xf(sk, b) * sk.get_bone_global_rest(b).affine_inverse())
	var worst := 0.0
	for e: Array in _verts[side]:
		var p := Vector3.ZERO
		for q in 4:
			if float(e[2][q]) > 0.0:
				p += ((mats[int(e[1][q])] as Transform3D) * (e[0] as Vector3)) * float(e[2][q])
		worst = maxf(worst, -HandGrip.nearest(shapes, p))
	return worst
