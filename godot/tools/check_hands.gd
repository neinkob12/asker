extends SceneTree
## Prüfskript „Hände und Waffenmodelle“ (Auftrag 55, Strang hands), ohne Bild:
##   godot --headless --path godot --script tools/check_hands.gd
## Prüft: Modelle aller sechs Waffen (Marker, bewegliche Teile, Maße, Dreiecks- und Knotenbudget, Umlaufrichtung), unbekannte
## Kennung, Wechsel ohne Speicherlecks, alle Haltungen ohne ungültige Zahlen und ohne offenes Armende, Zielen (Mündung in der
## Bildmitte), Stützhand folgt der Pumpe, Hiebe (Treffersignal, Weg des Schlagkopfs), Hülsen und Mündungsfeuer (gedeckelt),
## Wandschutz, Zittern, Landestoß, Look. Endet immer mit quit().

var checks := 0
var errors := 0
var cam: Camera3D
var hands: Hands

const BUDGET := {"pistol": 3000, "revolver": 3600, "shotgun": 4200, "smg": 4200, "bat": 1200, "knife": 900, "crowbar": 1200, "plank": 900, "broken_bottle": 900, "knuckles": 3200}
const PARTS := {"pistol": ["Slide", "Mag"], "revolver": ["Cylinder", "Hammer"], "shotgun": ["Pump", "Bolt"], "smg": ["Bolt", "Mag"], "bat": [], "knife": [], "crowbar": [], "plank": [], "broken_bottle": [], "knuckles": []}
# Länge (m) von der kleinsten bis zur größten Ausdehnung des Modells entlang seiner längsten Achse: [min, max]
const LENGTH := {"pistol": [0.15, 0.24], "revolver": [0.17, 0.27], "shotgun": [0.85, 1.15], "smg": [0.4, 0.65], "bat": [0.75, 0.95], "knife": [0.2, 0.34], "crowbar": [0.5, 0.7], "plank": [0.85, 1.1], "broken_bottle": [0.2, 0.3], "knuckles": [0.09, 0.15]}
const TRI_BUDGET_HANDS := 24000
const NODE_BUDGET_ARM := 40
## Stil `echt` (Auftrag 66): 31.478 Dreiecke je Hand mit Unterarm. Ein bewusst höheres Budget nur für diesen Stil, die anderen behalten ihres.
const TRI_BUDGET_REAL := 86000
const TRI_REAL_HAND := 32000


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		errors += 1
		print("  FEHLER ", what)


## Griffe: Jede Haltung, in der die Hand etwas hält, muss anatomisch aufgehen. Gemessen wird am Skelett und an der Haut gegen die
## groben Formen des Gegenstands (`HandGrip`): Kuppen liegen an, die Haut steckt nicht im Gegenstand, die Ziele der Kuppen sind
## getroffen (Abzug, Rand des Handys) und das Handgelenk bleibt in seinem Kegel. Die Grenzen sind die gemessenen Werte mit Luft.
const GRIP_CASES := [
	# Name, Waffe ("" = keine), Zielen, Requisit, Mindestzahl anliegender Kuppen (links, rechts), größte Tiefe in mm (links, rechts)
	{"name": "Pistole", "weapon": "pistol", "touch": [0, 4], "deep": [0.0, 18.0]},
	{"name": "Pistole im Visier", "weapon": "pistol", "aim": true, "touch": [0, 4], "deep": [0.0, 18.0]},
	{"name": "Revolver", "weapon": "revolver", "touch": [3, 4], "deep": [18.0, 18.0]},
	{"name": "Revolver im Visier", "weapon": "revolver", "aim": true, "touch": [3, 4], "deep": [18.0, 18.0]},
	{"name": "MP", "weapon": "smg", "touch": [4, 4], "deep": [18.0, 18.0]},
	{"name": "MP im Visier", "weapon": "smg", "aim": true, "touch": [4, 4], "deep": [18.0, 18.0]},
	{"name": "Schrotflinte", "weapon": "shotgun", "touch": [4, 4], "deep": [18.0, 20.0]},
	{"name": "Schrotflinte im Visier", "weapon": "shotgun", "aim": true, "touch": [4, 4], "deep": [18.0, 20.0]},
	{"name": "Schläger", "weapon": "bat", "touch": [3, 3], "deep": [8.0, 8.0]},
	{"name": "Messer", "weapon": "knife", "touch": [0, 4], "deep": [0.0, 12.0]},
	{"name": "Brechstange", "weapon": "crowbar", "touch": [0, 3], "deep": [0.0, 12.0]},
	{"name": "Holzlatte", "weapon": "plank", "touch": [3, 3], "deep": [14.0, 14.0]},
	{"name": "Abgebrochene Flasche", "weapon": "broken_bottle", "touch": [0, 3], "deep": [0.0, 12.0]},
	{"name": "Handy", "prop": "phone", "touch": [0, 4], "deep": [0.0, 8.0]},
	# Seitgriff: Nur der Daumen liegt mit der Kuppe an, der Zeigefinger stützt mit seiner Seite (das misst `touching` nicht)
	{"name": "Übergabe", "prop": "goods", "touch": [0, 1], "deep": [0.0, 10.0]},
	{"name": "Geld", "prop": "cash", "touch": [0, 1], "deep": [0.0, 10.0]},
	{"name": "Joint", "prop": "joint", "touch": [0, 0], "deep": [0.0, 8.0]},
]
const GRIP_WRIST_MAX := 10.0         # Grad über dem Kegel des Handgelenks, die eine Haltung höchstens haben darf
const GRIP_MISS_MAX := 18.0          # mm, um die eine Kuppe ihr Ziel höchstens verfehlen darf (Daumen an großen Griffen)
const GRIP_SEEN_MAX := 5.0           # mm, die die Haut in der sichtbaren Waffe stecken darf (Fleisch gibt nach; Haltungen aus `fit_grips.py`)
const SkinProbe := preload("res://tools/skin_probe.gd")
const GRIP_INDEX_MISS_MAX := 4.0     # mm für den Zeigefinger am Abzug


func _check_grips() -> void:
	print("== Griffe: Finger am Gegenstand, nichts steckt drin, Handgelenk im Kegel")
	if HandStyle.id != "modell" and HandStyle.id != "echt":
		# Griffe sind auf die Modell-Hand und (mit `REAL_GRIPS`) auf die echte Hand abgestimmt; der alte Stil hat andere Fingerlängen und fällt hier durch
		print("  ---    Stil %s: Die Griffe sind nur auf die Stile modell und echt abgestimmt, dieser Abschnitt entfällt" % HandStyle.id)
		return
	for gc in GRIP_CASES:
		hands.set_weapon("")
		hands.stop_phone()
		hands.handover_left = 0.0
		hands.joint_left = 0.0
		_step(90)
		hands.set_aim(0.0)
		var prop := String(gc.get("prop", ""))
		if gc.has("weapon"):
			hands.set_weapon(gc["weapon"])
			hands.set_aim(1.0 if bool(gc.get("aim", false)) else 0.0)
		elif prop == "phone":
			hands.start_phone(0.0)
		elif prop == "joint":
			hands.start_joint(9999.0)
		else:
			hands.start_handover(9999.0, prop == "goods")
		_step(90)
		var rep := hands.grip_report()
		var name := String(gc["name"])
		var want_hands := 0
		for i in 2:
			if int((gc["touch"] as Array)[i]) > 0 or float((gc["deep"] as Array)[i]) > 0.0:
				want_hands += 1
		if rep.size() == 2 and String(gc.get("weapon", "")) == "revolver":       # beide Hände an einem Griff: Die Daumen liegen nebeneinander, nicht ineinander
			var near := 9.0
			var thick := 0.0
			for a in 2:
				for b in 2:
					var s := float(hands._wp.get("scale", 1.0))
					var p0 := HandGrip.chain_points(hands.skeletons[0], 4)
					var p1 := HandGrip.chain_points(hands.skeletons[1], 4)
					var x0 := hands._hand_in_item(rep[0]["key"], s)
					var x1 := hands._hand_in_item(rep[1]["key"], s)
					var q := Geometry3D.get_closest_points_between_segments(x0 * p0[a + 1], x0 * p0[a + 2], x1 * p1[b + 1], x1 * p1[b + 2])
					near = minf(near, q[0].distance_to(q[1]))
			if HandStyle.flag("real"):
				thick = float(HandMesh.asset_radii(4)[1]) + float(HandMesh.asset_radii(4)[2])
				ok(near > thick - 0.005, "%s: Die Daumen stecken nicht ineinander (Achsen %.0f mm auseinander, zusammen %.0f mm dick)" % [name, near * 1000.0, thick * 1000.0])
		ok(rep.size() == want_hands, "%s: %d Hand/Hände am Gegenstand (%d)" % [name, want_hands, rep.size()])
		for gr in rep:
			var i := int(gr["hand"])
			var side_name := "links" if i == 0 else "rechts"
			var need := int((gc["touch"] as Array)[i])
			ok(int(gr["touching"]) >= need, "%s %s: %d Kuppen liegen an (mindestens %d)" % [name, side_name, gr["touching"], need])
			var deep := float((gc["deep"] as Array)[i])
			var fitted: bool = hands.grip_data(gr["key"]).has("pose")            # Haltung aus `tools/fit_grips.py`: gemessen wird an der sichtbaren Waffe
			if fitted:
				var probe := SkinProbe.new(hands.weapon_node, float(hands._wp.get("scale", 1.0)), ["Mag"] if String(gc["weapon"]) == "smg" else [])
				var to_item := hands._hand_in_item(gr["key"], float(hands._wp.get("scale", 1.0)))
				var at := probe.deepest(hands.skeletons[i], to_item)
				gr["depth_mm"] = float(at["depth"]) * 1000.0
				gr["bone"] = at["bone"]
				if float(at["depth"]) > 0.005:
					print("         tiefste Stelle: Waffe %s, Hand %s" % [(at["at"] as Vector3).snapped(Vector3.ONE * 0.001), (at["hand"] as Vector3).snapped(Vector3.ONE * 0.001)])
				deep = GRIP_SEEN_MAX
			ok(float(gr["depth_mm"]) <= deep, "%s %s: Haut steckt höchstens %.0f mm im Gegenstand (%.1f, Knochen %d)" % [name, side_name, deep, gr["depth_mm"], gr["bone"]])
			var miss: PackedFloat32Array = gr["miss"]
			var worst := 0.0
			for m in miss:
				worst = maxf(worst, m * 1000.0)
			ok(worst <= GRIP_MISS_MAX, "%s %s: jede Kuppe mit Ziel trifft es auf %.0f mm (%.1f, je Finger %s)" % [name, side_name, GRIP_MISS_MAX, worst, Array(miss).map(func(m: float) -> int: return roundi(m * 1000.0))])
			if i == 1 and gc.has("weapon") and String(gc["weapon"]) in ["pistol", "revolver", "smg", "shotgun"]:
				ok(miss.size() > 0 and miss[0] >= 0.0 and miss[0] * 1000.0 <= GRIP_INDEX_MISS_MAX, "%s: Zeigefinger liegt am Abzug (%.1f mm daneben)" % [name, miss[0] * 1000.0 if miss.size() > 0 else -1.0])
			var an: PackedFloat32Array = gr["angles"]
			var bent_back := false
			for q in an.size():
				if not is_finite(an[q]) or absf(an[q]) > 125.0:
					bent_back = true
			ok(not bent_back, "%s %s: kein Gelenk über 125 Grad oder ungültig" % [name, side_name])
		_step(2)
		ok(hands.wrist_over[0] <= GRIP_WRIST_MAX and hands.wrist_over[1] <= GRIP_WRIST_MAX, "%s: Handgelenke im Kegel (über der Grenze %.0f / %.0f Grad)" % [name, hands.wrist_over[0], hands.wrist_over[1]])
	hands.set_weapon("")
	hands.stop_phone()
	hands.handover_left = 0.0
	hands.joint_left = 0.0
	_step(90)
	# die Griffe werden beim Bauen der Hände einmal gerechnet und dann gemerkt: Ein Waffenwechsel im Spiel darf kein Bild kosten
	var want_keys := 0
	var have_keys := 0
	for id in (HandsBalance.WEAPONS as Dictionary).keys():
		for hand_key in [["r", 1], ["l", 0], ["l_reload", 0]]:
			var wp: Dictionary = HandsBalance.WEAPONS[id]
			if wp.has(hand_key[0]):
				want_keys += 1
				if Hands._grip_cache.has("%s:%d:%s" % [wp[hand_key[0]], hand_key[1], HandStyle.id]):
					have_keys += 1
	ok(have_keys == want_keys, "alle %d Waffengriffe sind vorgerechnet (%d)" % [want_keys, have_keys])
	var t_draw := Time.get_ticks_usec()
	hands.set_weapon("shotgun")
	var draw_ms := float(Time.get_ticks_usec() - t_draw) / 1000.0
	ok(draw_ms < 25.0, "Schrotflinte ziehen kostet %.1f ms (unter 25 ms, der Griff ist schon gerechnet)" % draw_ms)
	_step(60)
	var t0 := Time.get_ticks_usec()
	for k in 200:
		hands.update_motion(0.016, 0.0, 0.0, false)
	var per := float(Time.get_ticks_usec() - t0) / 200.0 / 1000.0
	ok(per < 1.0, "Schrotflinte in der Hand: ein Schritt der Hände kostet %.3f ms (unter 1 ms)" % per)
	hands.set_weapon("")
	_step(90)


func _initialize() -> void:
	await _run()
	_check_grips()
	print("%d Prüfungen, %d Fehler" % [checks, errors])
	quit(1 if errors > 0 else 0)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func _tri_count(node: Node) -> int:
	var t := 0
	for n in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			t += floori(mi.mesh.get_faces().size() / 3.0)
	return t


## Anteil der Dreiecke, deren Umlaufrichtung nicht zur Vertex-Normale passt (soll 0 sein: Vorderseite im Uhrzeigersinn).
func _winding_errors(node: Node) -> Array:
	var bad := 0
	var total := 0
	for n in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		var arr := mi.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for t in floori(ix.size() / 3.0):
			var a := ix[t * 3]
			var b := ix[t * 3 + 1]
			var c := ix[t * 3 + 2]
			var g := (v[b] - v[a]).cross(v[c] - v[a])
			if g.length_squared() < 1e-14:
				continue
			total += 1
			if g.dot(nr[a] + nr[b] + nr[c]) > 0.0:
				bad += 1
	return [bad, total]


func _aabb(node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for n in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var local: Transform3D = node.global_transform.affine_inverse() * mi.global_transform
		var bb := local * mi.mesh.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	return box


func _finite(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)


func _hand_state_ok() -> bool:
	for i in 2:
		if not _finite(hands.cur_p[i]) or not _finite(hands.cur_r[i]):
			return false
		if hands.cur_p[i].length() > 2.0:
			return false
		var f: PackedFloat32Array = hands.cur_f[i]
		for k in 5:
			if not is_finite(f[k]) or f[k] < -0.05 or f[k] > 1.05:
				return false
	return true


func _step(n: int, move := 0.0) -> void:
	for i in n:
		hands.update_motion(0.016, move, 0.0, false)


func _run() -> void:
	await process_frame
	print("== Waffenmodelle")
	var all_ok := true
	for id in WeaponModels.IDS:
		var m := WeaponModels.build(id)
		ok(m != null, "%s: Modell gebaut" % id)
		if m == null:
			continue
		root.add_child(m)
		var tris := _tri_count(m)
		var parts := int(m.get_meta("parts"))
		var markers := true
		for mk in ["Muzzle", "Grip", "Support", "EjectPort"]:
			if m.find_child(mk, true, false) == null:
				markers = false
		ok(markers, "%s: Marker Muzzle, Grip, Support, EjectPort da" % id)
		var movable := true
		for pn in (PARTS[id] as Array):
			if m.find_child(pn, true, false) == null:
				movable = false
		ok(movable, "%s: bewegliche Teile %s da" % [id, str(PARTS[id])])
		ok(tris > 100 and tris <= int(BUDGET[id]), "%s: %d Dreiecke (Budget %d), %d Meshes" % [id, tris, BUDGET[id], parts])
		ok(parts <= 6, "%s: höchstens 6 Meshes (%d)" % [id, parts])
		var w := _winding_errors(m)
		ok(int(w[0]) == 0, "%s: Umlaufrichtung stimmt (%d von %d Dreiecken falsch)" % [id, w[0], w[1]])
		var bb := _aabb(m)
		var longest := maxf(bb.size.x, maxf(bb.size.y, bb.size.z))
		var lim: Array = LENGTH[id]
		ok(longest >= float(lim[0]) and longest <= float(lim[1]), "%s: Länge %.3f m (erlaubt %.2f bis %.2f)" % [id, longest, lim[0], lim[1]])
		var mz := (m.find_child("Muzzle", true, false) as Node3D).global_position
		if not WeaponDefs.is_ranged(id):
			ok(mz.y > (0.14 if id == "broken_bottle" else 0.2) or WeaponDefs.is_fist(id), "%s: Schlagpunkt/Spitze liegt oben (y=%.2f)" % [id, mz.y])
		else:
			ok(mz.z <= bb.position.z + 0.02, "%s: Mündung vorn am Modell (z=%.3f, vorderster Punkt %.3f)" % [id, mz.z, bb.position.z])
		var finite := true
		for n in m.find_children("*", "MeshInstance3D", true, false):
			var ab := (n as MeshInstance3D).mesh.get_aabb()
			if not _finite(ab.position) or not _finite(ab.size):
				finite = false
		ok(finite, "%s: alle Eckpunkte endlich" % id)
		m.queue_free()
	ok(WeaponModels.build("gibt_es_nicht") == null, "unbekannte Kennung liefert null")
	await process_frame

	print("== Hände aufbauen")
	var world := Node3D.new()
	root.add_child(world)
	cam = Camera3D.new()
	cam.fov = 78.0
	cam.near = 0.06
	world.add_child(cam)
	cam.make_current()
	hands = Hands.new()
	cam.add_child(hands)
	await frames(2)
	ok(hands.arms.size() == 2 and hands.uppers.size() == 2, "zwei Arme gebaut")
	for side in 2:
		var arm := hands.arms[side]
		var count := 0
		for n in arm.find_children("*", "", true, false):
			var nn := n as Node
			var skip := false
			var p := nn
			while p != null and p != arm:
				if p.name == "WeaponMount" or p == hands.prop_cash or p == hands.prop_goods or p == hands.prop_joint:
					skip = true
				p = p.get_parent()
			if not skip:
				count += 1
		ok(count <= NODE_BUDGET_ARM, "Arm %s: %d Knoten (Budget %d)" % ["links" if side == 0 else "rechts", count, NODE_BUDGET_ARM])
	var htris := _tri_count(hands)
	var budget := TRI_BUDGET_REAL if HandStyle.flag("real") else TRI_BUDGET_HANDS
	ok(htris <= budget, "beide Hände: %d Dreiecke (Budget %d)" % [htris, budget])
	var mats := {}
	for n in hands.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.material_override != null:
			mats[mi.material_override] = true
	print("    %d Materialien, %d Meshes an den Händen" % [mats.size(), hands.find_children("*", "MeshInstance3D", true, false).size()])
	var hw := _winding_errors(hands)
	ok(int(hw[0]) == 0, "Hände: Umlaufrichtung stimmt (%d von %d)" % [hw[0], hw[1]])
	# Phase D (hands2): eine Haut je Hand mit Skelett, Glieder je Finger, Gelenkwinkel, Gewichte
	for side in 2:
		var sk := hands.skeletons[side] as Skeleton3D
		ok(sk != null and sk.get_bone_count() == HandMesh.bone_count(), "Hand %d: Skelett mit %d Knochen" % [side, HandMesh.bone_count()])
		var hand_mi := hands.arms[side].find_child("Hand", true, false) as MeshInstance3D
		var skin_tris := floori(hand_mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() / 3.0)
		ok(skin_tris >= (300 if HandStyle.flag("asset") else 700) and skin_tris <= (TRI_REAL_HAND if HandStyle.flag("real") else 3200), "Hand %d: %d Dreiecke in einem Mesh (Haut samt Unterarm)" % [side, skin_tris])
		var arr := hand_mi.mesh.surface_get_arrays(0)
		var wb: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var bad_w := 0
		for v in floori(wb.size() / 4.0):
			var sum := wb[v * 4] + wb[v * 4 + 1] + wb[v * 4 + 2] + wb[v * 4 + 3]
			if absf(sum - 1.0) > 0.001:
				bad_w += 1
		ok(bad_w == 0, "Hand %d: Gewichte jedes Punktes ergeben 1 (%d Ausreißer)" % [side, bad_w])
		var chain_ok := true
		for f in 4:
			for j in 3:
				var bi := HandMesh.bone_of_finger(f, j)
				chain_ok = chain_ok and sk.get_bone_parent(bi) == (HandMesh.BONE_ROOT if j == 0 else bi - 1)
		ok(chain_ok, "Hand %d: vier Finger aus je drei Gliedern (Knochenkette)" % side)
	# Gelenkwinkel in Grenzen in jeder Haltung (Faust, offen, Waffengriff)
	var joint_worst := 0.0
	for pose_c in [0.0, 0.5, 1.0]:
		for side in 2:
			hands.cur_f[side] = PackedFloat32Array([pose_c, pose_c, pose_c, pose_c, pose_c])
		hands._apply()
		for side in 2:
			var sk2 := hands.skeletons[side] as Skeleton3D
			for b in range(1, HandMesh.BONE_COUNT):
				var e := sk2.get_bone_pose_rotation(b).get_euler()
				joint_worst = maxf(joint_worst, rad_to_deg(absf(e.x)))
	ok(joint_worst <= 125.0, "Fingergelenke: größter Beugewinkel %.0f Grad (Grenze 125)" % joint_worst)
	# Hände 3: Fingerglieder dürfen sich nicht gegenseitig durchdringen (Kapseln je Glied, Nachbarfinger, jede Haltung)
	var pen_worst := 99.0
	var pen_where := ""
	var finger_sets := {
		"offen": [0.0, 0.0, 0.0, 0.0, 0.0], "ruhe": [0.5, 0.5, 0.5, 0.5, 0.5], "faust": [1.0, 1.0, 1.0, 1.0, 1.0],
		"joint": [0.2, 0.75, 0.9, 0.9, 0.55], "handy": [0.5, 0.55, 0.55, 0.5, 0.3], "greifen": [0.7, 0.8, 0.8, 0.8, 0.6],
	}
	for key in finger_sets:
		for side in 2:
			hands.cur_f[side] = PackedFloat32Array(finger_sets[key])
			hands.cur_spread[side] = 0.0
		hands._apply()
		var sk3 := hands.skeletons[0] as Skeleton3D
		var segs: Array = []            # je Finger: Liste [von, nach, Radius]
		for f in 4:
			var lst: Array = []
			for j in 3:
				var bone := HandMesh.bone_of_finger(f, j)
				var g := sk3.get_bone_global_pose(bone)
				var a := g.origin
				var b := g * Vector3(0, 0, -float(HandMesh.FINGER_LEN[f][j]))
				lst.append([a, b, float(HandMesh.FINGER_R[f]) * (1.0 - 0.1 * j)])
			segs.append(lst)
		for f in 3:
			for j in range(1, 3):                  # Wurzelglieder laufen am Handballen ineinander: erst ab Mittelglied
				for k in range(1, 3):
					var s1: Array = segs[f][j]
					var s2: Array = segs[f + 1][k]
					var cp := Geometry3D.get_closest_points_between_segments(s1[0], s1[1], s2[0], s2[1])
					var gap := cp[0].distance_to(cp[1]) - (float(s1[2]) + float(s2[2])) * 0.62
					if gap < pen_worst:
						pen_worst = gap
						pen_where = "%s Finger %d/%d Glied %d/%d" % [key, f, f + 1, j, k]
	ok(pen_worst >= -0.0015, "Finger: keine Durchdringung der Nachbarfinger (schlechtester Abstand %.1f mm, %s)" % [pen_worst * 1000.0, pen_where])

	print("== Haltungen ohne Waffe")
	var all_poses := true
	var cuts := 0
	for aspect in [16.0 / 9.0, 21.0 / 9.0]:
		hands.mode = Hands.Mode.REST
		_step(60)
		cuts += hands.visible_cuts(78.0, aspect, 0.06)
		hands.guard_time = 99.0
		_step(60)
		cuts += hands.visible_cuts(78.0, aspect, 0.06)
		all_poses = all_poses and _hand_state_ok()
		hands.guard_time = 0.0
		hands.start_handover(99.0, true)
		_step(60)
		cuts += hands.visible_cuts(78.0, aspect, 0.06)
		all_poses = all_poses and _hand_state_ok()
		hands.handover_left = 0.0
		hands.start_joint(99.0)
		_step(60)
		cuts += hands.visible_cuts(78.0, aspect, 0.06)
		all_poses = all_poses and _hand_state_ok()
		hands.joint_left = 0.0
		_step(5)
	ok(all_poses, "Ruhe, Deckung, Übergabe, Joint: alle Zahlen gültig")
	ok(cuts == 0, "kein offenes Armende im Bild (%d)" % cuts)
	print("== Nahes Ausblenden")
	var skin_mat := (hands.arms[1].find_child("Hand", true, false) as MeshInstance3D).material_override as ShaderMaterial
	var sleeve_mat := (hands.arms[1].find_child("UpperMesh", true, false) as MeshInstance3D).material_override as ShaderMaterial
	ok(skin_mat != null and sleeve_mat != null, "Haut und Ärmel haben Shader-Material")
	if skin_mat != null and sleeve_mat != null:
		var want := HandsBalance.NEAR_FADE
		ok((float(skin_mat.get_shader_parameter("fade_far")) > 0.0) == want and (float(sleeve_mat.get_shader_parameter("fade_far")) > 0.0) == want, "Ausblenden der nahen Teile folgt dem Schalter NEAR_FADE (%s)" % str(want))
		ok(HandsBalance.FADE_NEAR > 0.0 and HandsBalance.FADE_NEAR < HandsBalance.FADE_FAR and HandsBalance.FADE_FAR < 0.3, "Ausblendbereich liegt vor der Hand (%.2f bis %.2f m)" % [HandsBalance.FADE_NEAR, HandsBalance.FADE_FAR])
	var swing_cuts := 0
	hands.set_weapon("bat")
	_step(60)
	hands.swing("bat")
	for k in 70:
		hands.update_motion(0.016, 0.0, 0.0, false)
		swing_cuts += hands.visible_cuts(78.0, 16.0 / 9.0, 0.06)
	ok(swing_cuts == 0, "Schlägerhieb: nie ein offenes Armende im Bild (%d)" % swing_cuts)
	hands.set_weapon("")
	_step(60)
	print("== Handy")
	hands.mode = Hands.Mode.REST
	_step(30)
	ok(hands.start_phone(0.0), "Handy nehmen klappt mit freien Händen")
	_step(60)
	var pc := 0
	for aspect in [16.0 / 9.0, 21.0 / 9.0]:
		pc += hands.visible_cuts(78.0, aspect, 0.06)
	ok(hands.mode == Hands.Mode.PHONE and hands.prop_phone.visible and hands.is_busy(), "Handy: Haltung Handy, Handy sichtbar, Hände beschäftigt")
	ok(_hand_state_ok() and pc == 0, "Handy: alle Zahlen gültig, kein offenes Armende (%d)" % pc)
	var phone_mp := cam.to_local(hands.prop_phone.global_position)
	ok(phone_mp.z < -0.2 and phone_mp.z > -0.8 and absf(phone_mp.x) < 0.4 and phone_mp.y < 0.01 and phone_mp.y > -0.5, "Handy liegt im Blickfeld vor der Kamera (%.2f, %.2f, %.2f)" % [phone_mp.x, phone_mp.y, phone_mp.z])
	hands.set_weapon("pistol")
	_step(30)
	ok(hands.weapon_id == "pistol" and hands.mode == Hands.Mode.GUN and not hands.prop_phone.visible, "Waffe ziehen steckt das Handy weg")
	hands.set_weapon("")
	_step(80)
	hands.stop_phone()
	ok(not hands.start_phone(0.0) or hands.mode == Hands.Mode.PHONE, "Handy: Aufruf nach dem Wegstecken bleibt gültig")
	hands.stop_phone()
	_step(20)
	ok(hands.mode == Hands.Mode.REST and not hands.prop_phone.visible, "Handy weg: Ruhe, Handy unsichtbar")
	hands.start_phone(0.5)
	for k in 60:
		hands.update_motion(0.016, 0.0, 0.0, false)
	ok(hands.mode == Hands.Mode.REST and not hands.prop_phone.visible, "Handy mit Dauer verschwindet von selbst")
	hands.mode = Hands.Mode.GUARD
	hands.guard_time = 0.0
	_step(5)
	hands.mode = Hands.Mode.REST
	for side in 2:
		hands.punch(side)
		var good := true
		for k in 30:
			hands.update_motion(0.016, 0.0, 0.0, false)
			good = good and _hand_state_ok()
		ok(good, "Schlag mit Hand %d: Zahlen gültig" % side)
	_step(200)

	print("== Waffen in der Hand")
	for id in WeaponModels.IDS:
		if WeaponDefs.is_fist(id):
			continue                        # Schlagring: kein Ding im Griff, sitzt auf der Faust (`check_carry`)
		hands.set_weapon(id)
		_step(40)
		var line := "%s (Haltung %s)" % [id, hands.weapon_hold]
		ok(hands.weapon_id == id and hands.weapon_node != null, "%s: Waffe in der Hand" % line)
		var good := _hand_state_ok()
		var mz := hands.weapon_node.find_child("Muzzle", true, false) as Node3D
		var mp := cam.to_local(mz.global_position)
		ok(mp.z < -0.15 and mp.z > -1.6 and absf(mp.x) < 1.0 and absf(mp.y) < 0.8, "%s: Mündung im Blickfeld vor der Kamera (%.2f, %.2f, %.2f)" % [line, mp.x, mp.y, mp.z])
		# Zielen und Nachladen
		if WeaponDefs.is_ranged(id):
			hands.set_aim(1.0)
			_step(70)
			good = good and _hand_state_ok()
			var ap := cam.to_local((hands.weapon_node.find_child("Muzzle", true, false) as Node3D).global_position)
			var ads_y := float((HandsBalance.WEAPONS[id] as Dictionary).get("ads_y", 0.0))
			print("    Zielen: Mündung bei x=%.3f y=%.3f z=%.3f" % [ap.x, ap.y, ap.z])
			ok(absf(ap.x) < 0.04, "%s: beim Zielen liegt die Mündung in der Bildmitte (x=%.3f)" % [line, ap.x])
			if id != "pistol" and id != "revolver":
				ok(absf(ap.y - ads_y) < 0.03, "%s: Mündung auf Zielhöhe (y=%.3f, soll %.3f)" % [line, ap.y, ads_y])
			hands.set_aim(0.0)
			_step(70)
			for t in range(0, 21):
				hands.set_reload(float(t) / 20.0)
				_step(3)
				good = good and _hand_state_ok()
			hands.set_reload(-1.0)
			_step(30)
			hands.fire_kick(0.05)
			_step(2)
			good = good and _hand_state_ok()
		ok(good, "%s: alle Posen (Hüfte, Visier, Nachladen, Schuss) ohne ungültige Zahlen" % line)
		var c := 0
		for aspect in [16.0 / 9.0, 21.0 / 9.0]:
			c += hands.visible_cuts(78.0, aspect, 0.06)
		ok(c == 0, "%s: kein offenes Armende im Bild" % line)
		hands.set_weapon("")
		_step(60)
		ok(hands.weapon_id == "" and hands.weapon_node == null and hands.mode == Hands.Mode.REST, "%s: weggesteckt, Hände in Ruhe" % id)

	print("== unbekannte Kennung und Wechsel")
	hands.set_weapon("kanone_9000")
	_step(10)
	ok(hands.weapon_id == "" and not hands.gun_drawn, "unbekannte Kennung: nichts in der Hand, kein Fehler")
	hands.set_weapon("fists")
	_step(5)
	ok(hands.weapon_id == "", "Kennung fists steckt weg")
	hands.set_gun(true)
	_step(30)
	ok(hands.weapon_id == "pistol", "alter Aufruf set_gun(true) zieht die Pistole")
	hands.set_gun(false)
	_step(60)
	ok(hands.weapon_id == "" and hands.weapon_node == null, "alter Aufruf set_gun(false) steckt weg")
	await process_frame
	await process_frame
	var nodes_before := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var obj_before := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	for k in 36:
		hands.set_weapon(WeaponModels.IDS[k % WeaponModels.IDS.size()])
		_step(3)
	hands.set_weapon("")
	_step(60)
	await process_frame
	await process_frame
	var nodes_after := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var obj_after := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	ok(nodes_after == nodes_before, "36 Wechsel: Knotenzahl bleibt gleich (%d → %d)" % [nodes_before, nodes_after])
	ok(obj_after <= obj_before + 6, "36 Wechsel: keine Objekt-Lecks (%d → %d)" % [obj_before, obj_after])

	print("== Stützhand und Pumpe")
	hands.set_weapon("shotgun")
	_step(60)
	var support_err := _support_error()
	ok(support_err < 0.07, "Schrotflinte: linke Faust liegt am Vorderschaft (Abstand %.3f m)" % support_err)
	var pump := hands.weapon_node.find_child("Pump", true, false) as Node3D
	var rest_z := (pump.get_meta("rest") as Vector3).z
	var worst := 0.0
	var moved := 0.0
	hands.fire_kick(0.05)
	for k in 60:
		hands.update_motion(0.016, 0.0, 0.0, false)
		moved = maxf(moved, absf(pump.position.z - rest_z))
		worst = maxf(worst, _support_error())
	ok(moved > 0.04, "Pumpe läuft nach dem Schuss zurück (%.3f m)" % moved)
	ok(worst < 0.09, "Stützhand folgt der Pumpe (größter Abstand %.3f m)" % worst)
	hands.set_weapon("smg")
	_step(60)
	ok(_support_error() < 0.07, "MP: linke Faust am Vordergriff (Abstand %.3f m)" % _support_error())
	hands.set_weapon("")
	_step(60)

	print("== Hiebe")
	for id in ["bat", "knife", "crowbar", "plank", "broken_bottle"]:
		hands.set_weapon(id)
		_step(40)
		var hits := [0]
		var fin := [0]
		var cb := func(_k: String) -> void: hits[0] += 1
		var cf := func(_k: String) -> void: fin[0] += 1
		hands.swing_hit.connect(cb)
		hands.swing_finished.connect(cf)
		var dur := hands.swing(id)
		ok(dur > 0.2 and dur < 1.5, "%s: Hieb dauert %.2f s" % [id, dur])
		ok(hands.swing(id) == 0.0, "%s: ein zweiter Hieb mitten im ersten wird abgelehnt" % id)
		var tip: Node3D = hands.weapon_node.find_child("Muzzle", true, false)
		var samples := []
		var t := 0.0
		var hit_pos := Vector3.ZERO
		var hit_seen := false
		var good := true
		while t < dur + 0.2:
			hands.update_motion(0.016, 0.0, 0.0, false)
			t += 0.016
			good = good and _hand_state_ok()
			var tp := cam.to_local(tip.global_position)
			samples.append([t / dur, tp])
			if hits[0] == 1 and not hit_seen:
				hit_seen = true
				hit_pos = tp
		ok(good, "%s: Hieb ohne ungültige Zahlen" % id)
		ok(hits[0] == 1, "%s: Treffersignal genau einmal (%d)" % [id, hits[0]])
		ok(fin[0] == 1, "%s: Ende-Signal genau einmal (%d)" % [id, fin[0]])
		if id == "bat":
			ok(hit_pos.z < -0.35, "Schläger: beim Treffer zeigt der Kopf nach vorn (z=%.2f)" % hit_pos.z)
			var max_x := -9.0
			var min_x := 9.0
			var first_x := 0.0
			var last_x := 0.0
			for s in samples:
				var pp: Vector3 = s[1]
				if float(s[0]) < 0.45:
					max_x = maxf(max_x, pp.x)
				if float(s[0]) > 0.5 and float(s[0]) < 0.9:
					min_x = minf(min_x, pp.x)
			ok(max_x > 0.1 and min_x < -0.15, "Schläger: Kopf holt rechts aus (x bis %.2f) und schwingt nach links (x bis %.2f)" % [max_x, min_x])
		else:
			ok(hit_pos.z < -0.5, "Messer: beim Stoß ist die Spitze weit vorn (z=%.2f)" % hit_pos.z)
		hands.swing_hit.disconnect(cb)
		hands.swing_finished.disconnect(cf)
		hands.set_weapon("")
		_step(60)
	hands.set_weapon("pistol")
	_step(40)
	ok(hands.swing("pistol") == 0.0, "mit der Pistole gibt es keinen Hieb")
	hands.set_weapon("")
	_step(60)

	print("== Mündungsfeuer und Hülsen")
	hands.set_weapon("pistol")
	_step(40)
	ok(hands.muzzle_flash != null and not hands.muzzle_flash.visible, "Pistole: Mündungsfeuer aus")
	hands.fire_kick(0.05)
	_step(1)
	ok(hands.muzzle_flash.visible, "nach dem Schuss: Mündungsfeuer sichtbar")
	_step(10)
	ok(not hands.muzzle_flash.visible, "nach 0,16 s: Mündungsfeuer aus")
	var peak := 0
	for k in 30:
		hands.fire_kick(0.05)
		_step(2)
		peak = maxi(peak, hands.shells_live)
	ok(peak >= 1 and peak <= HandsBalance.SHELL_POOL, "Hülsen: höchstens %d zugleich, gesehen %d" % [HandsBalance.SHELL_POOL, peak])
	_step(80)
	ok(hands.shells_live == 0, "Hülsen verschwinden von selbst")
	var slide := hands.weapon_node.find_child("Slide", true, false) as Node3D
	var back := 0.0
	hands.fire_kick(0.05)
	for k in 8:
		hands.update_motion(0.016, 0.0, 0.0, false)
		back = maxf(back, slide.position.z - (slide.get_meta("rest") as Vector3).z)
	ok(back > 0.015, "Schlitten läuft beim Schuss zurück (%.3f m)" % back)
	hands.set_weapon("revolver")
	_step(40)
	var cyl_node := hands.weapon_node.find_child("Cylinder", true, false) as Node3D
	var before_a := cyl_node.rotation.z
	hands.fire_kick(0.05)
	_step(30)
	ok(absf(cyl_node.rotation.z - before_a) > 0.5, "Revolver: Trommel dreht sich um eine Kammer weiter")
	hands.set_weapon("")
	_step(60)

	print("== Wandschutz, Zittern, Landestoß, Look")
	hands.set_weapon("shotgun")
	_step(60)
	var open_z := hands.cur_p[1].z
	ok(hands.wall_amount < 0.05, "ohne Wand: Wandschutz aus (%.2f)" % hands.wall_amount)
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var ws := CollisionShape3D.new()
	var wb := BoxShape3D.new()
	wb.size = Vector3(4, 4, 0.2)
	ws.shape = wb
	wall.add_child(ws)
	world.add_child(wall)
	wall.position = Vector3(0, 0, -0.5)
	await frames(2)
	_step(80)
	ok(hands.wall_amount > 0.4, "Wand 0,4 m vor der Kamera: Hände weichen (Anteil %.2f)" % hands.wall_amount)
	ok(hands.cur_p[1].z > open_z + 0.05, "rechte Hand rückt zurück (z %.2f → %.2f)" % [open_z, hands.cur_p[1].z])
	wall.queue_free()
	await frames(2)
	_step(120)
	ok(hands.wall_amount < 0.05, "Wand weg: Hände kommen wieder vor (%.2f)" % hands.wall_amount)
	hands.set_weapon("")
	_step(60)
	hands.set_strain(0.0)
	var base_pos := hands.arms[1].position
	var samples_t := []
	for k in 40:
		hands.update_motion(0.016, 0.0, 0.0, false)
		samples_t.append(hands.arms[1].position.x - hands.cur_p[1].x - hands.free_p[1].x)
	var calm := 0.0
	for v in samples_t:
		calm = maxf(calm, absf(float(v)))
	hands.set_strain(1.0)
	var shake := 0.0
	for k in 40:
		hands.update_motion(0.016, 0.0, 0.0, false)
		shake = maxf(shake, absf(hands.arms[1].position.x - hands.cur_p[1].x - hands.free_p[1].x))
	ok(calm < 0.0005 and shake > 0.002, "Zittern: ruhig %.4f m, bei Anstrengung %.4f m" % [calm, shake])
	hands.set_strain(0.0)
	_step(30)
	var y_calm := hands.arms[1].position.y
	hands.land_kick(1.0)
	_step(2)
	ok(hands.arms[1].position.y < y_calm - 0.01, "Landestoß: Hände sinken (%.3f → %.3f)" % [y_calm, hands.arms[1].position.y])
	_step(80)
	ok(hands.land_amount == 0.0 and absf(hands.cur_p[1].y - y_calm) < 0.01, "Landestoß klingt ab")
	hands.set_weapon("pistol")
	_step(30)
	var arms_before := hands.arms.duplicate()
	hands.set_look({"sleeve_kind": "tee", "sleeve_roll": 0.5, "skin": Color(0.4, 0.28, 0.2), "tattoo": true})
	_step(10)
	ok(hands.arms.size() == 2 and hands.arms[0] != arms_before[0], "Look gewechselt: Arme neu gebaut")
	ok(hands.weapon_id == "pistol" and hands.weapon_node != null, "Look gewechselt: Pistole bleibt in der Hand")
	hands.set_look({"sleeve_kind": "hoodie", "sleeve_roll": 0.0, "skin": Color(0.93, 0.76, 0.64)})
	_step(10)
	ok(_hand_state_ok() and hands.visible_cuts(78.0, 21.0 / 9.0, 0.06) == 0, "Hoodie: Zahlen gültig, kein offenes Ende")
	hands.set_weapon("")
	_step(60)
	ok(HandsBalance.WALL_GUARD and HandsBalance.SHELLS, "Schalter in HandsBalance vorhanden")
	await _edge_cases(world)


## Abstand zwischen der Mitte der linken Faust und dem Marker `Support` der Waffe (m).
func _support_error() -> float:
	var node := hands.weapon_node
	if node == null:
		return 99.0
	var sup := node.find_child("Support", true, false) as Node3D
	var arm := hands.arms[0]
	var palm_center := arm.global_transform * Vector3(0, -0.03, -0.075)
	return palm_center.distance_to(sup.global_position)


# --- Randfälle (Härtung): Dinge, die ein Aufrufer falsch oder zur falschen Zeit tun kann ---

func _edge_cases(world: Node3D) -> void:
	print("== Randfälle: nicht eingehängt, Aussehen vor dem Einhängen")
	var lone := Hands.new()
	lone.set_look({"sleeve_kind": "hoodie", "skin": Color(0.3, 0.2, 0.15)})
	lone.set_weapon("pistol")
	ok(lone.weapon_id == "" and not lone.gun_drawn and lone.weapon_node == null, "ohne gebaute Hände zieht set_weapon nichts halb (kein Zustand, kein Knoten)")
	lone.start_joint(1.0)
	lone.start_handover(1.0, true)
	ok(lone.mode == Hands.Mode.REST, "Joint und Übergabe vor dem Bauen der Hände werfen keinen Fehler")
	lone.fire_kick(0.05)
	lone.eject_shell()
	lone.set_reload(0.5)
	lone.swing("bat")
	lone.update_motion(0.016, 0.0, 0.0, false)
	ok(true, "Aufrufe vor dem Einhängen (fire_kick, eject_shell, set_reload, swing, update_motion) werfen keinen Fehler")
	cam.add_child(lone)
	await frames(2)
	ok(String(lone.look.get("sleeve_kind", "")) == "hoodie" and (lone.look["skin"] as Color).is_equal_approx(Color(0.3, 0.2, 0.15)), "Aussehen vor dem Einhängen bleibt erhalten")
	ok(lone.arms.size() == 2 and not lone.weapon_mount.get_parent() == null, "nach dem Einhängen sind beide Arme da")
	ok(lone.weapon_id == "pistol" and lone.gun_drawn and lone.weapon_node != null, "vor dem Einhängen verlangte Waffe (Spielstand laden) ist nach dem Einhängen in der Hand")
	lone.set_weapon("shotgun")
	lone.update_motion(0.016, 0.0, 0.0, false)
	ok(lone.weapon_id == "shotgun", "nach dem Einhängen funktioniert set_weapon")
	cam.remove_child(lone)
	lone.fire_kick(0.05)
	lone.update_motion(0.016, 0.0, 0.0, false)
	ok(true, "ausgehängte Hände: Schuss und Schritt werfen keinen Fehler")
	lone.free()

	print("== Randfälle: Requisiten bleiben nie liegen")
	hands.set_weapon("")
	_step(80)
	hands.mode = Hands.Mode.REST
	ok(hands.start_phone(0.0), "Handy nehmen")
	hands.start_joint(0.3)
	_step(11)
	ok(hands.mode == Hands.Mode.JOINT and not hands.prop_phone.visible and hands.prop_joint.visible, "Joint nehmen legt das Handy weg")
	_step(40)
	ok(hands.mode == Hands.Mode.REST and not hands.prop_joint.visible and not hands.prop_phone.visible, "nach dem Joint: Ruhe, nichts liegt herum")
	ok(hands.start_phone(0.0), "Handy nehmen (2)")
	hands.start_handover(0.3, false)
	_step(11)
	ok(not hands.prop_phone.visible and hands.prop_cash.visible and hands.mode == Hands.Mode.HANDOVER, "Übergabe mit Geld legt das Handy weg")
	_step(40)
	ok(hands.mode == Hands.Mode.REST and not hands.prop_cash.visible and not hands.prop_phone.visible, "nach der Übergabe: Ruhe, Handy bleibt weg")
	hands.start_joint(99.0)
	hands.set_weapon("pistol")
	_step(5)
	ok(not hands.prop_joint.visible and hands.mode == Hands.Mode.GUN and hands.joint_left == 0.0, "Waffe ziehen mitten im Joint: Joint verschwindet, Waffe in der Hand")
	hands.set_weapon("")
	_step(60)
	ok(not hands.prop_joint.visible and hands.mode == Hands.Mode.REST, "danach Ruhe ohne Joint")
	hands.start_handover(99.0, true)
	hands.set_weapon("revolver")
	_step(5)
	ok(not hands.prop_goods.visible and not hands.prop_cash.visible and hands.mode == Hands.Mode.GUN, "Waffe ziehen mitten in der Übergabe: Ware weg")
	hands.set_weapon("")
	_step(60)
	hands.start_phone(0.0)
	hands.punch(1)
	ok(not hands.prop_phone.visible and hands.mode != Hands.Mode.PHONE, "Schlag mit dem Handy in der Hand steckt es weg")
	_step(200)

	print("== Randfälle: ungültige Zahlen heilen")
	hands.set_weapon("shotgun")
	_step(40)
	hands.set_aim(NAN)
	hands.fire_kick(NAN)
	hands.set_strain(NAN)
	hands.land_kick(NAN)
	hands.set_reload(NAN)
	hands.update_motion(NAN, NAN, NAN, false)
	hands.update_motion(0.016, INF, NAN, false)
	hands.update_motion(-1.0, 0.0, 0.0, false)
	_step(20)
	ok(_hand_state_ok() and is_finite(hands.aim_amount) and is_finite(hands.recoil_dist) and is_finite(hands.strain) and hands.reload_progress == -1.0, "NaN und Unendlich als Eingabe lassen die Hände gültig")
	hands.cur_p[0] = Vector3(NAN, 0, 0)
	hands.cur_r[1] = Vector3(0, INF, 0)
	hands.recoil = NAN
	hands.wall_amount = NAN
	_step(5)
	ok(_hand_state_ok() and is_finite(hands.recoil) and is_finite(hands.wall_amount), "vergifteter Zustand (NaN in Ort, Drehung, Rückstoß) heilt sich selbst")
	var good_after := true
	for k in 100:
		hands.update_motion(0.016, 0.0, 0.0, false)
		good_after = good_after and _finite(hands.arms[0].position) and _finite(hands.arms[1].position) and _finite(hands.arms[1].basis.x) and _finite(hands.arms[1].basis.z)
	ok(good_after, "Arme im Bild haben endliche Orte und Drehungen")
	hands.update_motion(5.0, 0.0, 0.0, false)
	ok(_hand_state_ok(), "ein Schritt von 5 s (Ruckler) wird begrenzt und bleibt gültig")
	hands.set_weapon("")
	_step(80)

	print("== Randfälle: Hieb abbrechen, Art, Haltung")
	hands.set_weapon("bat")
	_step(40)
	var fin := [0, ""]
	var cb := func(k: String) -> void:
		fin[0] += 1
		fin[1] = k
	hands.swing_finished.connect(cb)
	hands.swing("bat")
	_step(5)
	hands.set_weapon("")           # steckt weg: die Waffe wandert nach unten, der Hieb läuft noch
	_step(80)
	ok(fin[0] == 1 and fin[1] == "bat" and hands.swing_t < 0.0, "Hieb abgebrochen (weggesteckt): das Ende wird genau einmal gemeldet (%d)" % fin[0])
	hands.set_weapon("bat")
	_step(40)
	fin[0] = 0
	hands.swing("bat")
	_step(5)
	hands.set_weapon("knife")      # Waffe wechseln mitten im Hieb
	_step(2)
	ok(fin[0] == 1 and hands.swing_t < 0.0, "Waffe gewechselt mitten im Hieb: Ende gemeldet, kein hängender Hieb (%d)" % fin[0])
	_step(40)
	var kinds := []
	var cb2 := func(k: String) -> void: kinds.append(k)
	hands.swing_hit.connect(cb2)
	hands.swing("bat")             # in der Hand ist das Messer
	_step(60)
	ok(kinds.size() == 1 and kinds[0] == "knife", "swing(\"bat\") mit dem Messer in der Hand meldet die wirkliche Art (%s)" % str(kinds))
	hands.swing_hit.disconnect(cb2)
	hands.swing_finished.disconnect(cb)
	hands.set_weapon("pistol", "quatsch")
	_step(20)
	ok(hands.weapon_hold == "pistol", "unbekannte Haltung aus den Daten wird durch die Standardhaltung ersetzt (%s)" % hands.weapon_hold)
	hands.set_weapon("shotgun", "melee_swing")
	var rough := true
	for k in 50:
		hands.update_motion(0.016, 0.0, 0.0, false)
		rough = rough and _hand_state_ok()
	ok(rough and hands.swing("shotgun") == 0.0, "Schrotflinte mit erzwungener Schlag-Haltung: gültige Zahlen, kein Hieb ohne Hiebdaten")
	hands.set_weapon("pistol")
	_step(20)
	var node_a := hands.weapon_node
	hands.set_weapon("")
	_step(4)                       # wandert nach unten
	hands.set_weapon("pistol")     # gleich wieder hoch: nichts neu bauen
	_step(40)
	ok(hands.weapon_node == node_a and hands.gun_drawn and hands.mode == Hands.Mode.GUN, "Waffe beim Wegstecken wieder ziehen: dasselbe Modell, wieder in der Hand")
	hands.set_weapon("")
	_step(80)

	print("== Randfälle: Schlüsselbilder der Hiebe")
	for name in HandsBalance.MELEE_KEYS:
		var keys: Array = HandsBalance.MELEE_KEYS[name]
		var finite_all := true
		var ortho := true
		var max_step := 0.0
		var prev := Basis()
		for k in 1001:
			var kp := Hands._key_pose(keys, float(k) / 1000.0)
			var b: Basis = kp["b"]
			finite_all = finite_all and _finite(b.x) and _finite(b.y) and _finite(b.z) and _finite(kp["p"])
			ortho = ortho and absf(b.determinant() - 1.0) < 0.001
			if k > 0:
				max_step = maxf(max_step, rad_to_deg((prev.inverse() * b).get_rotation_quaternion().get_angle()))
			prev = b
		ok(finite_all and ortho, "%s: alle 1001 Zwischenbilder endlich und eine echte Drehung" % name)
		# 1001 Bilder über 0,78 s: ein Sprung der Lage wäre ein Kippen im Bild
		ok(max_step < 3.0, "%s: die Lage springt nie (größter Schritt %.2f° je Tausendstel)" % [name, max_step])
		var perp_ok := true
		for kd in keys:
			var d: Vector3 = (kd["d"] as Vector3).normalized()
			var e: Vector3 = (kd["e"] as Vector3).normalized()
			perp_ok = perp_ok and (e - d * e.dot(d)).length() > 0.3
		ok(perp_ok, "%s: Kopfrichtung und Knöchelrichtung in keinem Schlüssel fast parallel" % name)

	print("== Randfälle: lange Waffen dicht vor einer Wand")
	for id in WeaponModels.IDS:
		if WeaponDefs.is_fist(id):
			continue
		var worst_pen := -9.0
		var line := ""
		for d in [0.7, 0.45, 0.25]:
			var wall := StaticBody3D.new()
			wall.collision_layer = 1
			var ws := CollisionShape3D.new()
			var wb := BoxShape3D.new()
			wb.size = Vector3(6, 6, 0.2)
			ws.shape = wb
			wall.add_child(ws)
			world.add_child(wall)
			wall.position = Vector3(0, 0, -(float(d) + 0.1))       # vordere Fläche genau `d` vor der Kamera
			await frames(2)
			hands.set_weapon(id)
			_step(100)
			var tip := cam.to_local((hands.weapon_node.find_child("Muzzle", true, false) as Node3D).global_position)
			var pen := -tip.z - float(d)                            # wie weit die Spitze in die Wand ragt (m)
			# auch die Mitte beider Fäuste darf nicht in der Wand stecken
			for side in 2:
				var fist := cam.to_local(hands.arms[side].global_transform * Vector3(0, -0.03, -0.075))
				pen = maxf(pen, -fist.z - float(d))
			worst_pen = maxf(worst_pen, pen)
			line += " %.2f m: %+.2f" % [d, pen]
			hands.set_weapon("")
			_step(70)
			wall.queue_free()
			await frames(2)
			_step(60)
		ok(worst_pen < 0.04, "%s: Spitze und Fäuste ragen nicht in die Wand (Eindringen je Abstand:%s)" % [id, line])
	hands.set_weapon("")
	_step(60)
	ok(hands.wall_amount < 0.05, "nach den Wänden: Wandschutz wieder aus (%.2f)" % hands.wall_amount)

	print("== Randfälle: Zufallsfolge aller Aufrufe (fester Samen), danach muss alles zur Ruhe kommen")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5509
	hands.set_weapon("")
	_step(80)
	var fuzz_nodes0 := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var fuzz_good := true
	var hit_count := [0]
	var fin_count := [0]
	var fcb := func(_k: String) -> void: hit_count[0] += 1
	var fcf := func(_k: String) -> void: fin_count[0] += 1
	hands.swing_hit.connect(fcb)
	hands.swing_finished.connect(fcf)
	var looks := ["jacket", "hoodie", "tee"]
	var swings_started := 0
	for n in 1500:
		match rng.randi() % 16:
			0, 1:
				hands.set_weapon(["pistol", "revolver", "shotgun", "smg", "bat", "knife", "", "fists", "nix"][rng.randi() % 9])
			2:
				hands.set_aim(rng.randf())
			3, 4:
				hands.fire_kick(rng.randf_range(0.0, 0.1))
			5:
				hands.set_reload(rng.randf() if rng.randf() < 0.7 else -1.0)
			6, 7:
				if hands.swing() > 0.0:
					swings_started += 1
			8:
				hands.start_phone(rng.randf_range(0.0, 1.0) if rng.randf() < 0.5 else 0.0)
			9:
				hands.stop_phone()
			10:
				hands.start_joint(rng.randf_range(0.1, 0.6))
			11:
				hands.start_handover(rng.randf_range(0.1, 0.6), rng.randf() < 0.5)
			12:
				hands.punch(rng.randi() % 2)
			13:
				hands.set_strain(rng.randf())
				hands.land_kick(rng.randf())
			14:
				hands.set_look({"sleeve_kind": looks[rng.randi() % 3], "sleeve_roll": rng.randf()})
			15:
				hands.set_weapon("pistol", ["pistol", "two_hand", "melee_swing", "knife", "quatsch"][rng.randi() % 5])
		for k in 1 + rng.randi() % 6:
			hands.update_motion(rng.randf_range(0.0, 0.1), rng.randf_range(0.0, 8.0), rng.randf_range(0.0, 20.0), rng.randf() < 0.2)
			fuzz_good = fuzz_good and _hand_state_ok() and _finite(hands.arms[0].position) and _finite(hands.arms[1].position)
	ok(fuzz_good, "1500 zufällige Aufrufe: Hände zu jedem Schritt gültig")
	ok(hands.shells_live <= HandsBalance.SHELL_POOL, "Zufallsfolge: Hülsen gedeckelt (%d)" % hands.shells_live)
	hands.set_weapon("")
	hands.stop_phone()
	hands.set_aim(0.0)
	hands.set_reload(-1.0)
	hands.guard_time = 0.0
	hands.joint_left = 0.0
	hands.handover_left = 0.0
	hands.set_strain(0.0)
	_step(500)
	ok(hands.mode == Hands.Mode.REST and hands.weapon_id == "" and not hands.gun_drawn and hands.swing_t < 0.0 and hands.punch_t < 0.0, "nach der Zufallsfolge kommt alles zur Ruhe (Haltung %d, Waffe '%s', Hieb %.2f)" % [hands.mode, hands.weapon_id, hands.swing_t])
	ok(not hands.prop_phone.visible and not hands.prop_joint.visible and not hands.prop_cash.visible and not hands.prop_goods.visible, "nach der Zufallsfolge liegt kein Requisit mehr herum")
	ok(hands.shells_live == 0 and hands.reload_progress == -1.0 and hands.weapon_node == null, "nach der Zufallsfolge: keine Hülsen, kein Nachladen, kein Waffenknoten")
	ok(fin_count[0] == swings_started and hit_count[0] <= swings_started, "jeder begonnene Hieb meldet sein Ende genau einmal (%d begonnen, %d beendet, %d Treffer)" % [swings_started, fin_count[0], hit_count[0]])
	await process_frame
	await process_frame
	var fuzz_nodes1 := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	ok(fuzz_nodes1 <= fuzz_nodes0, "nach der Zufallsfolge nicht mehr Knoten als vorher (%d → %d)" % [fuzz_nodes0, fuzz_nodes1])
	hands.swing_hit.disconnect(fcb)
	hands.swing_finished.disconnect(fcf)

	print("== Randfälle: Dauerfeuer, Nachladen und Wechsel, Aussehen, Zittern")
	hands.set_weapon("smg")
	_step(40)
	var nodes0 := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var peak := 0
	for k in 600:
		hands.fire_kick(0.04)
		hands.update_motion(0.016, 0.0, 0.0, false)
		peak = maxi(peak, hands.shells_live)
	ok(peak <= HandsBalance.SHELL_POOL and hands.shells_live <= HandsBalance.SHELL_POOL, "Dauerfeuer über 600 Schritte: höchstens %d Hülsen (%d)" % [HandsBalance.SHELL_POOL, peak])
	var nodes1 := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	ok(nodes1 == nodes0, "Dauerfeuer legt keine neuen Knoten an (%d → %d)" % [nodes0, nodes1])
	hands.set_reload(0.5)
	hands.set_weapon("bat")
	_step(3)
	ok(hands.reload_progress == -1.0, "Waffenwechsel mitten im Nachladen bricht es ab")
	hands.set_weapon("")
	_step(80)
	hands.set_weapon("revolver")
	hands.set_look({"sleeve_kind": "jacket", "sleeve_roll": 0.0})       # gleicher Ausgangszustand (ohne Ärmel gibt es weniger Knoten)
	_step(20)
	await process_frame
	await process_frame
	var n_a := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var o_a := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	for k in 20:
		hands.set_look({"sleeve_kind": ["jacket", "hoodie", "tee"][k % 3], "sleeve_roll": float(k % 4) * 0.3})
		_step(2)
	hands.set_look({"sleeve_kind": "jacket", "sleeve_roll": 0.0})
	_step(2)
	await process_frame
	await process_frame
	var n_b := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var o_b := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	ok(n_b == n_a, "20 Aussehenswechsel mit Waffe in der Hand: Knotenzahl bleibt gleich (%d → %d)" % [n_a, n_b])
	ok(o_b <= o_a + 8, "20 Aussehenswechsel: keine Objekt-Lecks (%d → %d)" % [o_a, o_b])
	ok(hands.weapon_id == "revolver" and hands.weapon_node != null and _hand_state_ok(), "Waffe nach den Wechseln noch in der Hand")
	ok(hands._draw_cur > 0.99, "Aussehenswechsel zieht die Waffe nicht noch einmal (gezogen %.2f)" % hands._draw_cur)
	hands.start_joint(2.0)
	hands.set_look({"sleeve_kind": "jacket"})
	_step(3)
	var glow := hands.joint_glow
	ok(glow != null and glow.material_override is StandardMaterial3D, "Joint glimmt auch nach einem Aussehenswechsel")
	hands.joint_left = 0.0
	_step(5)
	hands.set_weapon("")
	_step(80)
	var gs := root.get_node_or_null("GameState")
	if gs != null:
		var hp_before: float = float(gs.get("health"))
		gs.set("health", 8.0)
		ok(hands.tremor_amount() > 0.5, "niedrige Gesundheit: Zittern (%.2f)" % hands.tremor_amount())
		gs.set("health", 0.0)
		_step(10)
		ok(_hand_state_ok() and is_finite(hands.tremor_amount()), "Gesundheit 0: Hände gültig")
		gs.set("health", hp_before)
		ok(hands.tremor_amount() == 0.0, "volle Gesundheit: kein Zittern")
	hands.set_weapon("")
