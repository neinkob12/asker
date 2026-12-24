extends SceneTree
## Baut `assets/characters/people/hit_hulls.bin`: je Teil (Körper, Jacke, Hose, Haare …) und Körpergruppe die Ausdehnung in 26 Richtungen, im
## Raum des Knochens. Nach jeder Änderung an `parts.bin` neu:  godot --headless --path godot --script tools/build_hit_hulls.gd

const TIGHT := 0.0018           # Hüllen der realistischen Leute, m
const MIN_WEIGHT := 0.35        # so viel eines Netzpunkts muss an der Gruppe hängen
const MIN_TORSO := 0.45         # realistische Leute, Rumpf: sonst zieht der Ärmel die Brust in die Achsel


func _initialize() -> void:
	PersonModel._load_lib()
	var leute := OS.get_cmdline_user_args().has("--leute")
	var root_n := PersonModel._scene.instantiate()
	var sk := root_n.find_child("Skeleton3D", true, false) as Skeleton3D
	var group := PackedInt32Array()
	for b: String in PersonModel._bones:
		group.append(BodyHit.group_of(b))
	var neck_y := sk.get_bone_global_rest(sk.find_bone("DEF-neck")).origin.y - 0.01
	var arm_x := absf(sk.get_bone_global_rest(sk.find_bone("DEF-upper_arm.L")).origin.x) - 0.005
	print("Schulter bei %.3f m" % arm_x)
	var inv: Array[Transform3D] = []
	for g in BodyHit.GROUPS:
		inv.append(sk.get_bone_global_rest(sk.find_bone(g[0])).affine_inverse())
	var bend: Array = []                           # leute: Finger so gekrümmt, wie die Hand meist gezeichnet wird (die Ruhelage hat gestreckte)
	if leute:
		await process_frame
		root.add_child(root_n)
		var ap := root_n.find_child("AnimationPlayer", true, false) as AnimationPlayer
		ap.play("Idle")
		ap.seek(0.4, true)
		ap.pause()
		print("Finger gekrümmt: %.0f Grad" % rad_to_deg(sk.get_bone_pose_rotation(sk.find_bone("DEF-f_middle.02.L")).angle_to(sk.get_bone_rest(sk.find_bone("DEF-f_middle.02.L")).basis.get_rotation_quaternion())))
		for b: String in LeuteModell.bone_names():
			var g := BodyHit.group_of(b)
			var i := sk.find_bone(b)
			var t := Transform3D.IDENTITY
			if (g == 7 or g == 10) and not b.begins_with("DEF-hand"):
				var h := sk.find_bone(BodyHit.GROUPS[g][0])
				t = sk.get_bone_global_rest(h) * sk.get_bone_global_pose(h).affine_inverse() * sk.get_bone_global_pose(i) * sk.get_bone_global_rest(i).affine_inverse()
			bend.append(t)
	var axes: Array[Vector3] = []
	for a: Vector3 in BodyHit.AXES:
		axes.append(a.normalized())
	# Auftrag 68: Hüllen der realistischen Leute (`-- --leute`), aus allen Flächen ihres nahen Netzes, in eine eigene Datei
	var names: Array = LeuteDaten.PEOPLE.keys() if leute else PersonModel._index.keys()
	if leute:
		group.clear()
		for b: String in LeuteModell.bone_names():
			group.append(BodyHit.group_of(b))
	var out := {}
	for part: String in names:
		if "@" in part:
			continue
		var arr: Array = LeuteModell.joined(part) if leute else PersonModel._part(part)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var bi: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var tri: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		if leute:
			for i in v.size():
				var p := Vector3.ZERO
				for k in 4:
					p += bend[bi[i * 4 + k]] * v[i] * w[i * 4 + k]
				v[i] = p
		var mine: Array = []                       # je Punkt: welche Gruppen ihn tragen
		for i in v.size():
			var sum := {}
			for k in 4:
				var g := group[bi[i * 4 + k]] if w[i * 4 + k] > 0.0 else -1
				if g >= 0:
					sum[g] = float(sum.get(g, 0.0)) + w[i * 4 + k]
			var gs := {}
			for g: int in sum:
				# Kragen, Kapuze und Kinnbart hängen am Hals, liegen aber auf der Brust: Dort zählte ein Brustschuss als Kopftreffer
				if leute and g in [3, 4] and v[i].y < neck_y:
					continue
				if leute and g == 2 and absf(v[i].x) > arm_x:          # Ärmel gehören zum Arm, nicht zur Brust
					continue
				if sum[g] >= (MIN_TORSO if leute and g < 3 else MIN_WEIGHT):
					gs[g] = inv[g] * v[i]
			mine.append(gs)
		var pts := {}
		for i in v.size():
			for g: int in mine[i]:
				_put(pts, g, mine[i][g])
		for t in range(0, tri.size(), 3):          # Kanten, die über eine Grenze laufen, zählen mit ihrem Schnittpunkt auf beiden Seiten
			for e in 3:
				var i := tri[t + e]
				var j := tri[t + (e + 1) % 3]
				for g: int in mine[i]:
					if not mine[j].has(g):
						continue
					var cut: Array = BodyHit.CUTS[g]
					var a: Vector3 = mine[i][g]
					var b: Vector3 = mine[j][g]
					for c in range(1, cut.size()):
						var da: float = a[cut[0]] - cut[c]
						var db: float = b[cut[0]] - cut[c]
						if da * db < 0.0:
							var m := a.lerp(b, da / (da - db))
							_add(pts, g * BodyHit.SLICES + c - 1, m)
							_add(pts, g * BodyHit.SLICES + c, m)
		var d := {}
		for g: int in pts:
			var e := PackedFloat32Array()
			e.resize(26)
			e.fill(-INF)
			for p: Vector3 in pts[g]:
				for k in 13:
					var s := p.dot(axes[k])
					e[k * 2] = maxf(e[k * 2], s)
					e[k * 2 + 1] = maxf(e[k * 2 + 1], -s)
			if leute:                          # die Hülle steht über Mulden (Taille, Finger, Saum) ab: etwas enger trifft genauer
				for k in 26:
					e[k] -= TIGHT
			d[g] = e
		out[part] = d
	var file := LeuteModell.HULLS if leute else BodyHit.FILE
	var f := FileAccess.open(file, FileAccess.WRITE)
	f.store_var(out)
	f.close()
	print("%d Teile, %d Byte" % [out.size(), FileAccess.get_file_as_bytes(file).size()])
	root_n.free()
	quit()


static func _put(pts: Dictionary, g: int, p: Vector3) -> void:
	var cut: Array = BodyHit.CUTS[g]
	var s := 0
	while s + 1 < cut.size() and p[cut[0]] > cut[s + 1]:
		s += 1
	_add(pts, g * BodyHit.SLICES + s, p)


static func _add(pts: Dictionary, key: int, p: Vector3) -> void:
	if not pts.has(key):
		pts[key] = PackedVector3Array()
	pts[key].append(p)
