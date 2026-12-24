extends SceneTree
## Prüfung der Trefferflächen (Auftrag 65): Ein Raster von Strahlen gegen das echte, gezeichnete Netz und gegen `BodyHit`, in jeder Haltung
## und Statur; daneben die alte Kapsel. Zahlen: „daneben“ = Treffer ohne Haut dahinter, „durch“ = Haut ohne Treffer (je in % der Fläche des
## Körpers), „Rand“ = so weit neben der Haut trifft es höchstens noch (cm), „Teil“ = Strahlen, deren Körperteil stimmt.
##   godot --headless --path godot --script tools/check_body_hits.gd [-- --leute] [-- --bild=<Ordner>]     (Bild nur mit xvfb-run, siehe film_koerper)

const Lab = preload("res://tools/koerper_lab.gd")
const STEP := 0.035
var lab
var failures := 0
var checks := 0
var worst := {"daneben": 0.0, "durch": 0.0, "rand": 0.0, "teil": 100.0}
var sums := {"n": 0, "neu_d": 0.0, "neu_l": 0.0, "alt_d": 0.0, "alt_l": 0.0}


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print(("  OK     " if cond else "  FEHLER ") + what)


func _initialize() -> void:
	await process_frame
	LeuteModell.active = OS.get_cmdline_user_args().has("--leute")        # Auftrag 68: dasselbe mit den realistischen Leuten
	lab = Lab.new()
	await lab.setup(self, false)
	await _poses()
	print("Mittel: neu daneben %.1f %%, durch %.1f %% | alt daneben %.1f %%, durch %.1f %%" % [sums.neu_d / sums.n, sums.neu_l / sums.n, sums.alt_d / sums.n, sums.alt_l / sums.n])
	ok(sums.neu_d / sums.n < 15.0 and worst.daneben < 20.0, "Schüsse daneben treffen kaum (schlechteste Haltung %.1f %%)" % worst.daneben)
	ok(worst.rand <= 7.0, "ein Treffer liegt höchstens so weit neben der Haut (%.1f cm)" % worst.rand)
	ok(sums.neu_l / sums.n < 1.0 and worst.durch < 3.0, "auf sichtbare Haut trifft es immer (schlechteste Haltung %.1f %% durch)" % worst.durch)
	ok(worst.teil > 85.0, "das Körperteil stimmt (schlechteste Haltung %.0f %%)" % worst.teil)
	print("%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


## Welcher realistische Mensch an diesem Skelett hängt.
func _who(sk: Node) -> String:
	while sk != null and not sk.has_meta("leute"):
		sk = sk.get_parent()
	return "" if sk == null else String(sk.get_meta("leute"))


func _wait(n: int) -> void:
	for i in n:
		await physics_frame


func _poses() -> void:
	var names := ["steht", "steht breit", "geht", "rennt", "Hände hoch", "duckt sich", "sitzt", "fällt", "liegt tot"]
	var seeds := [9100, 9137, 9103, 9104, 9105, 9106, 9107, 9108, 9109]
	var peds: Array = []
	for i in names.size():
		peds.append(lab.ped(Vector3(i * 4.0 - 16.0, 0, 0), 0.4 * i, seeds[i]))
	await _wait(20)
	peds[2].go_to(peds[2].global_position + Vector3(0, 0, 30), 1.3)
	peds[3].go_to(peds[3].global_position + Vector3(0, 0, 60), 4.6)
	peds[4].threaten(peds[4].global_position + Vector3(0, 0, 3))
	peds[5].threaten(peds[5].global_position + Vector3(0, 0, 3))
	peds[5].threat_mode = "duck"
	peds[8].take_shot(Vector3(0, 0, -1), 500.0, Vector3(0, 1, 5), peds[8].global_position + Vector3(0, 1.3, 0))
	peds[6].anim_tree.active = false
	peds[6].set_physics_process(false)
	peds[6].anim_player.play("Sitting_Idle")
	await _wait(80)
	peds[7].hit(Vector3(1, 0, 0.3).normalized())
	await _wait(34)
	print("%-13s %8s %8s %7s %6s | %8s %8s" % ["Haltung", "daneben", "durch", "Rand", "Teil", "alt dan.", "alt dur."])
	for i in names.size():
		_measure(names[i], peds[i].skeleton, peds[i].look, peds[i], peds[i].ragdoll if peds[i].state == 2 else null)
	# Rad: der Fahrer mit den Händen am Lenker
	for kind in ["bike", "motorbike"]:
		var tw = load("res://scripts/two_wheeler.gd").new()
		root.add_child(tw)
		tw.setup(kind)
		tw.set_rider(PersonLook.roll(77, "civil"))
		tw.set_mounted(true)
		tw.global_position = Vector3(0, 0.0, 8)
		tw.set_physics_process(false)
		for k in 5:
			tw._animate(0.1)
			await process_frame
		var sk := tw.rider.find_child("Skeleton3D", true, false) as Skeleton3D
		_measure("fährt " + kind, sk, tw.rider.get_meta("look"), null, null)
		tw.free()


## Alle Dreiecke so, wie sie gerade gezeichnet werden (mit allen Aufsätzen), dazu die Gruppe jedes Dreiecks.
func _skin(sk: Skeleton3D) -> Dictionary:
	var mi := sk.find_child("Body", false, false) as MeshInstance3D
	var arr := mi.mesh.surface_get_arrays(0) if not mi.has_meta(LeuteModell.OLD) else LeuteModell.joined(_who(sk))
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var b: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var skin := mi.skin
	var m: Array[Transform3D] = []
	var grp := PackedInt32Array()
	BodyHit.drawn(sk, func() -> void:
		for i in skin.get_bind_count():
			var bi := sk.find_bone(skin.get_bind_name(i))
			m.append(sk.get_bone_global_pose(bi) * skin.get_bind_pose(i))
			grp.append(BodyHit.group_of(skin.get_bind_name(i))))
	var g := sk.global_transform
	var pts := PackedVector3Array()
	pts.resize(v.size())
	var vg := PackedInt32Array()
	vg.resize(v.size())
	for i in v.size():
		var p := Vector3.ZERO
		var top := -1.0
		for k in 4:
			var wt := w[i * 4 + k]
			if wt > 0.0:
				p += (m[b[i * 4 + k]] * v[i]) * wt
				if wt > top:
					top = wt
					vg[i] = grp[b[i * 4 + k]]
		pts[i] = g * p
	var faces := PackedVector3Array()
	var fg := PackedInt32Array()
	for i: int in arr[Mesh.ARRAY_INDEX]:
		faces.append(pts[i])
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for t in idx.size() / 3:
		fg.append(vg[idx[t * 3]])
	var tm := TriangleMesh.new()
	tm.create_from_faces(faces)
	return {"tm": tm, "fg": fg, "pts": pts}


func _measure(label: String, sk: Skeleton3D, look: Dictionary, ped, sim) -> void:
	var s := _skin(sk)
	var tm: TriangleMesh = s.tm
	var box := AABB((s.pts as PackedVector3Array)[0], Vector3.ZERO)
	for p in s.pts:
		box = box.expand(p)
	box = box.grow(0.2)
	var body := 0
	var extra := 0
	var miss := 0
	var part_ok := 0
	var both := 0
	var old_extra := 0
	var old_miss := 0
	var rand := 0.0
	var where := ""
	var cap_a: Vector3 = ped.global_position + Vector3(0, 0.28, 0) if ped != null else Vector3.ZERO
	var cap_b: Vector3 = ped.global_position + Vector3(0, 1.44, 0) if ped != null else Vector3.ZERO
	var old_on: bool = ped != null and ped.collision_layer != 0
	for view in 3:
		var dir: Vector3 = [Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(-0.5, -0.8, -0.35).normalized()][view]
		var u := dir.cross(Vector3.UP).normalized()
		var up := u.cross(dir)
		var c := box.get_center()
		var hu := absf(u.x) * box.size.x * 0.5 + absf(u.y) * box.size.y * 0.5 + absf(u.z) * box.size.z * 0.5
		var hv := absf(up.x) * box.size.x * 0.5 + absf(up.y) * box.size.y * 0.5 + absf(up.z) * box.size.z * 0.5
		var nu := int(hu / STEP)
		var nv := int(hv / STEP)
		var solid := {}
		var falses: Array = []
		var parts := {}
		var h := BodyHit.hulls(look)
		var pose := BodyHit.pose(sk, sim)
		for a in range(-nu, nu + 1):
			for e in range(-nv, nv + 1):
				var from: Vector3 = c + u * a * STEP + up * e * STEP - dir * 3.0
				var to: Vector3 = from + dir * 6.0
				var t := tm.intersect_segment(from, to)
				var real := not t.is_empty()
				var r := _fast(h, pose, sk.global_transform, from, to)
				var old := old_on and _capsule(from, to, cap_a, cap_b, 0.28)
				if real:
					body += 1
					solid[Vector2i(a, e)] = true
					if r.is_empty():
						miss += 1
					else:
						both += 1
						var g1: int = s.fg[int(t["face_index"])]
						if g1 >= 0 and String(BodyHit.GROUPS[g1][1]) == String(BodyHit.GROUPS[r["group"]][1]):
							part_ok += 1
					if not old:
						old_miss += 1
				else:
					if not r.is_empty():
						extra += 1
						falses.append(Vector2i(a, e))
						parts[Vector2i(a, e)] = String(BodyHit.GROUPS[r["group"]][1])
					if old:
						old_extra += 1
		for f: Vector2i in falses:                  # Abstand zur nächsten Haut im Raster
			var near := 99.0
			for a in range(-4, 5):
				for e in range(-4, 5):
					if solid.has(f + Vector2i(a, e)):
						near = minf(near, Vector2(a, e).length())
			var off := (minf(near, 5.0) - 0.5) * STEP * 100.0
			if off > rand:
				rand = off
				where = parts[f]
	var d := 100.0 * extra / body
	var l := 100.0 * miss / body
	var od := 100.0 * old_extra / body
	var ol := 100.0 * old_miss / body
	var tp := 100.0 * part_ok / maxi(both, 1)
	print("%-13s %7.1f%% %7.1f%% %5.1fcm %5.0f%% | %7.1f%% %7.1f%%  %s %s" % [label, d, l, rand, tp, od, ol, where, _who(sk) if LeuteModell.active else ""])
	worst.daneben = maxf(worst.daneben, d)
	worst.durch = maxf(worst.durch, l)
	worst.rand = maxf(worst.rand, rand)
	worst.teil = minf(worst.teil, tp)
	sums.n += 1
	sums.neu_d += d
	sums.neu_l += l
	sums.alt_d += od
	sums.alt_l += ol


## Wie `BodyHit.ray`, aber mit fertig geholter Haltung (sonst holte jeder der Tausend Strahlen sie neu).
func _fast(h: Array, p: Array[Transform3D], sk: Transform3D, from: Vector3, to: Vector3) -> Dictionary:
	return BodyHit.ray_posed(h, p, sk, from, to)


func _capsule(from: Vector3, to: Vector3, a: Vector3, b: Vector3, r: float) -> bool:
	var q := Geometry3D.get_closest_points_between_segments(from, to, a, b)
	return q[0].distance_to(q[1]) < r
