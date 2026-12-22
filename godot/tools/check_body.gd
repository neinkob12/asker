extends SceneTree
## Prüfung von Körperbau und Bewegung (Auftrag 56, Strang figuren):
## 1. Maße der Figuren gegen menschliche (Netz im entspannten Stand, von Hand gehäutet): Kopfhöhen, Schultern, Hals, Taille, Gelenke.
## 2. Gehen, Joggen, Rennen echter Passanten: rutschen die Füße, wie stark beugen sich die Arme, gibt es eine Flugphase?
## 3. Flucht: Vorlage, Varianten, Stolpern, weicher Übergang, Verschnaufen.
## godot --headless --path godot --script res://tools/check_body.gd   (mit `-- --measure` nur messen, nie Fehler)

var checks := 0
var errors := 0
var only := false


func ok(cond: bool, what: String, detail := "") -> void:
	checks += 1
	if not cond and not only:
		errors += 1
	print("  %s %s %s" % ["ok  " if cond else ("----" if only else "FEHLER"), what, detail])


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	only = "--measure" in OS.get_cmdline_user_args()
	await process_frame
	_proportions()
	_floor()
	await _frames(3)
	await _gaits()
	if not only:
		await _flight()
	print("%d Prüfungen, %d Fehler" % [checks, errors])
	quit(1 if errors > 0 else 0)


# --- 1. Maße -------------------------------------------------------------------------------------------------------------

## Punkte des Netzes in der Pose des Clips: [Punkt, Hauptknochen]
func _posed(look: Dictionary, clip: String) -> Array:
	var p := PersonModel.instance(look)
	root.add_child(p)
	var sk := p.find_child("Skeleton3D", true, false) as Skeleton3D
	var ap := p.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var pose := PoseLib.to_globals(sk, PoseLib.sample(sk, ap.get_animation(clip if ap.has_animation(clip) else "Idle"), 0.0))
	var mi := p.find_child("Body", true, false) as MeshInstance3D
	var arr := (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bones = arr[Mesh.ARRAY_BONES]
	var weights = arr[Mesh.ARRAY_WEIGHTS]
	var per := int(bones.size() / verts.size())
	var mats := []
	for b in mi.skin.get_bind_count():
		mats.append((pose[sk.find_bone(mi.skin.get_bind_name(b))] as Transform3D) * mi.skin.get_bind_pose(b))
	var out := []
	for i in verts.size():
		var q := Vector3.ZERO
		var best := -1.0
		var main := ""
		for k in per:
			var w: float = weights[i * per + k]
			if w <= 0.0:
				continue
			q += (mats[bones[i * per + k]] as Transform3D) * verts[i] * w
			if w > best:
				best = w
				main = mi.skin.get_bind_name(bones[i * per + k])
		out.append([q, main])
	var joints := {}
	for n in ["forearm", "hand", "upper_arm", "thigh", "shin", "foot"]:
		joints[n] = (pose[sk.find_bone("DEF-%s.L" % n)] as Transform3D).origin
	p.queue_free()
	return [out, joints]


func _width(pts: Array, y: float, band: float, skip_arms: bool) -> float:
	var lo := 0.0
	var hi := 0.0
	for e in pts:
		var q: Vector3 = e[0]
		if absf(q.y - y) > band:
			continue
		if skip_arms and ("arm" in String(e[1]) or "hand" in String(e[1]) or "f_" in String(e[1]) or "thumb" in String(e[1])):
			continue
		lo = minf(lo, q.x)
		hi = maxf(hi, q.x)
	return hi - lo


func _proportions() -> void:
	print("== Maße im entspannten Stand (Anteile der Körperhöhe)")
	for build in ["m_norm", "m_slim", "m_heavy", "f_norm", "f_slim", "f_heavy"]:
		var look := PersonLook.roll(100, "civil")
		look["build"] = build
		look["face"] = build[0]
		look["sex"] = build[0]
		for k in ["hat", "hair", "beard", "glasses", "layer", "acc"]:
			look[k] = ""
		look["scarf"] = false
		look["top"] = "tee"
		look["bottom"] = "jeans"
		var r := _posed(look, "gait/Stand")
		var pts: Array = r[0]
		var j: Dictionary = r[1]
		var top := 0.0
		var chin := 9.0
		for e in pts:
			var q: Vector3 = e[0]
			top = maxf(top, q.y)
			if e[1] == "DEF-head" and q.z > 0.05:
				chin = minf(chin, q.y)
		var head := top - chin
		# Schulter: höchster Punkt über dem Oberarmgelenk
		var sh := 0.0
		for e in pts:
			var q: Vector3 = e[0]
			if absf(absf(q.x) - 0.165) < 0.03 and q.y < chin:
				sh = maxf(sh, q.y)
		var heads := top / head
		var broad := _width(pts, sh - 0.09, 0.05, false)
		var waist := 9.0
		var y := 0.60 * top
		while y < 0.70 * top:
			var w := _width(pts, y, 0.03, true)
			if w > 0.1:
				waist = minf(waist, w)
			y += 0.02
		var chest := _width(pts, 0.74 * top, 0.03, true)
		print("  %s: %.2f m, %.1f Köpfe, Schulterhöhe %.0f %%, Schulterbreite %.2f Kopfhöhen, Kinn bis Schulter %.1f cm, Taille/Brust %.2f, Ellbogen %.0f %%, Handgelenk %.0f %%, Hüftgelenk %.0f %%, Knie %.0f %%" % [
			build, top, heads, sh / top * 100, broad / head, (chin - sh) * 100, waist / chest, (j["forearm"] as Vector3).y / top * 100, (j["hand"] as Vector3).y / top * 100,
			(j["thigh"] as Vector3).y / top * 100, (j["shin"] as Vector3).y / top * 100])
		ok(heads >= 6.9 and heads <= 7.8, build + ": sieben bis siebeneinhalb Köpfe hoch", "(%.2f)" % heads)
		ok(sh / top >= 0.795 and sh / top <= 0.835, build + ": Schultern bei 81 bis 83 % der Höhe", "(%.1f %%)" % (sh / top * 100))
		ok(broad / head >= 1.8 and broad / head <= 2.4, build + ": Schultern rund zwei Kopfhöhen breit", "(%.2f)" % (broad / head))
		ok(chin - sh > 0.045, build + ": Hals zu sehen", "(%.1f cm zwischen Kinn und Schulter)" % ((chin - sh) * 100))
		ok(waist / chest < (1.12 if build.ends_with("heavy") else 0.97), build + ": Taille schmaler als der Brustkorb", "(%.2f)" % (waist / chest))
		var elbow: float = (j["forearm"] as Vector3).y / top
		var wrist: float = (j["hand"] as Vector3).y / top
		ok(elbow > 0.58 and elbow < 0.67 and wrist > 0.44 and wrist < 0.54, build + ": Ellbogen auf Höhe der Taille, Handgelenk im Schritt", "(%.0f %%, %.0f %%)" % [elbow * 100, wrist * 100])


# --- 2. Gangarten --------------------------------------------------------------------------------------------------------

func _floor() -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(400, 1, 400)
	cs.shape = bs
	cs.position.y = -0.5
	body.add_child(cs)
	root.add_child(body)
	var reg := NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.vertices = PackedVector3Array([Vector3(-190, 0, -190), Vector3(-190, 0, 190), Vector3(190, 0, 190), Vector3(190, 0, -190)])
	nm.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	reg.navigation_mesh = nm
	root.add_child(reg)
	var cam := Camera3D.new()
	cam.current = true
	root.add_child(cam)


func _ped(seed_value: int, at: Vector3) -> Node:
	var p = (load("res://scripts/pedestrian.gd") as GDScript).new()
	p.setup(seed_value)
	p.position = at
	root.add_child(p)
	p.curious = false
	return p


## Fußspitze und Ferse in der Welt
func _sole(p: Node, s: String) -> Array:
	var sk: Skeleton3D = p.skeleton
	var g := sk.global_transform
	var toe := g * sk.get_bone_global_pose(sk.find_bone("DEF-toe." + s)).origin
	var foot := sk.get_bone_global_pose(sk.find_bone("DEF-foot." + s))
	var rest := sk.get_bone_global_rest(sk.find_bone("DEF-foot." + s))
	var heel := g * (foot * (rest.affine_inverse() * Vector3(rest.origin.x, 0.015, rest.origin.z - 0.045)))
	return [toe, heel]


func _elbow(p: Node, s: String) -> float:
	var sk: Skeleton3D = p.skeleton
	var a := sk.get_bone_global_pose(sk.find_bone("DEF-upper_arm." + s)).origin
	var b := sk.get_bone_global_pose(sk.find_bone("DEF-forearm." + s)).origin
	var c := sk.get_bone_global_pose(sk.find_bone("DEF-hand." + s)).origin
	return rad_to_deg((a - b).angle_to(c - b))


func _gaits() -> void:
	print("== Füße und Arme in Bewegung")
	for row in [[0.9, "langsam gehen"], [1.3, "gehen"], [1.7, "zügig gehen"], [2.6, "joggen"], [4.6, "rennen"]]:
		var speed: float = row[0]
		var p = _ped(104, Vector3(0, 0.02, -60))
		await _frames(2)
		p.walk_path(PackedVector3Array([Vector3(0, 0, 160)]), speed)
		await _frames(110)
		var last := {}
		var slide := 0.0
		var n := 0
		var fly := 0
		var knee := 0.0
		var lo := 999.0
		var hi := 0.0
		var total := 150
		for i in total:
			(root.get_camera_3d()).global_position = p.global_position + Vector3(4, 1.5, 0)
			await physics_frame
			await process_frame
			var planted := 0
			var least := 9.0
			for s in ["L", "R"]:
				var sole := _sole(p, s)
				# der Punkt, der auf dem Boden liegt: Ferse oder Ballen
				var which := 0 if (sole[0] as Vector3).y < (sole[1] as Vector3).y else 1
				var q: Vector3 = sole[which]
				var low: bool = q.y < 0.036
				if low:
					planted += 1
					if last.has(s) and last[s][1] == which and last[s][2]:
						var d: Vector3 = q - (last[s][0] as Vector3)
						d.y = 0.0
						least = minf(least, d.length())
				last[s] = [q, which, low]
				knee = maxf(knee, (p.skeleton.get_bone_global_pose(p.skeleton.find_bone("DEF-shin." + s)).origin).y)
			# Der Fuß, der trägt, ist der ruhigere; der andere darf dicht über dem Boden nach vorn schwingen
			if least < 9.0:
				slide += least
				n += 1
			if planted == 0:
				fly += 1
			var e := _elbow(p, "L")
			lo = minf(lo, e)
			hi = maxf(hi, e)
		var ratio: float = (slide / maxf(n, 1)) / (p.speed_now / 60.0)
		print("  %s (%.1f m/s): Fuß am Boden rutscht mit %.0f %% des Tempos, Flugphase %.0f %%, Ellbogen %.0f bis %.0f Grad, Knie bis %.2f m" % [row[1], p.speed_now, ratio * 100, 100.0 * fly / total, lo, hi, knee])
		ok(ratio < 0.22, "%s: Füße rutschen kaum" % row[1], "(%.0f %%)" % (ratio * 100))
		if speed < 2.0:
			# Aufnahmen haben ihren eigenen Stil (eilige Leute beugen die Arme), nur das gebaute Gehen muss sie hängen lassen
			ok(fly < 5 and lo > (75.0 if MocapStyle.enabled() else 125.0), "%s: immer ein Fuß am Boden, Arme locker" % row[1], "(Flug %d Bilder, Ellbogen ab %.0f Grad)" % [fly, lo])
		elif speed > 4.0:
			ok(fly > total * 0.12, "rennen hat eine Flugphase", "(%.0f %%)" % (100.0 * fly / total))
			ok(lo > 55.0 and hi < 125.0, "rennen: Arme um 90 Grad gebeugt", "(%.0f bis %.0f)" % [lo, hi])
			ok(knee > 0.62, "rennen: Knie kommen hoch", "(%.2f m, stehend 0,53)" % knee)
		p.queue_free()
		await _frames(2)


# --- 3. Flucht -----------------------------------------------------------------------------------------------------------

func _flight() -> void:
	print("== Flucht")
	var kinds := {}
	var olds := []
	var young := []
	var stumbles := 0
	var peds := []
	for i in 24:
		var p = _ped(300 + i, Vector3(i * 2.0 - 24.0, 0.02, 0))
		p.flee_min = 0.0
		peds.append(p)
	await _frames(5)
	(root.get_camera_3d()).global_position = Vector3(0, 3, 8)
	for p in peds:
		p.panic(Vector3(p.global_position.x, 0, -8))
	var jump := 0.0
	var who := ""
	var prev := {}
	var lean := 0.0
	for f in 300:
		await physics_frame
		for p in peds:
			if p.state != p.State.FLEE:
				continue
			var hand: Vector3 = p.skeleton.get_bone_global_pose(p.skeleton.find_bone("DEF-hand.L")).origin
			if prev.has(p) and f > 4 and f < 90 and p.global_position.distance_to(root.get_camera_3d().global_position) < 14.0:      # weiter weg rechnet die Animation seltener
				var d := hand.distance_to(prev[p])
				if d > jump:
					jump = d
					who = "Seed %d, Schritt %d, %s, Gewicht %.2f, Gang %.2f" % [p.look["seed"], f, p.motion.panic_kind, p.motion.panic, p.gait_cur]
			prev[p] = hand
			if f == 90:
				(olds if p.motion.old else young).append(p.speed_now)
				var sk: Skeleton3D = p.skeleton
				var d := sk.get_bone_global_pose(sk.find_bone("DEF-neck")).origin - sk.get_bone_global_pose(sk.find_bone("DEF-hips")).origin
				lean += rad_to_deg(atan2(d.z, d.y)) / peds.size()
				kinds[p.motion.panic_kind_active()] = int(kinds.get(p.motion.panic_kind_active(), 0)) + 1
	for p in peds:
		stumbles += p.motion.stumbles
	var mean := func(a: Array) -> float: return a.reduce(func(x, y): return x + y, 0.0) / maxf(a.size(), 1)
	ok(kinds.size() >= 3, "mehrere Arten zu fliehen", str(kinds))
	ok(lean > 6.0, "Oberkörper beim Fliehen nach vorn", "(%.0f Grad im Mittel)" % lean)
	ok(jump < 0.30, "Anlaufen ohne Sprung in der Pose", "(größter Weg der Hand je Schritt %.2f m; %s)" % [jump, who])
	ok(young.size() > 5 and mean.call(young) > 4.0, "Junge rennen schnell", "(%.1f m/s)" % mean.call(young))
	ok(olds.is_empty() or mean.call(olds) < mean.call(young) * 0.85, "Alte fliehen langsamer", "(%.1f m/s, %d Alte)" % [mean.call(olds), olds.size()])
	ok(stumbles >= 1 and stumbles <= 24, "gelegentlich stolpert jemand", "(%d Mal bei 24 Leuten in 5 s)" % stumbles)
	await _frames(900)
	var spent := 0
	var back := 0
	for p in peds:
		if p.state != p.State.FLEE:
			back += 1
		if p.motion.spent < 0.5:
			spent += 1
	ok(back >= 20, "nach der Flucht wieder ruhig", "(%d von 24)" % back)
	ok(spent >= 16, "und wieder zu Atem gekommen", "(%d von 24)" % spent)
	for p in peds:
		p.queue_free()
	await _frames(3)
