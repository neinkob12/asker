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

const BUDGET := {"pistol": 3000, "revolver": 3600, "shotgun": 4200, "smg": 4200, "bat": 1200, "knife": 900}
const PARTS := {"pistol": ["Slide", "Mag"], "revolver": ["Cylinder", "Hammer"], "shotgun": ["Pump", "Bolt"], "smg": ["Bolt", "Mag"], "bat": [], "knife": []}
# Länge (m) von der kleinsten bis zur größten Ausdehnung des Modells entlang seiner längsten Achse: [min, max]
const LENGTH := {"pistol": [0.15, 0.24], "revolver": [0.17, 0.27], "shotgun": [0.85, 1.15], "smg": [0.45, 0.65], "bat": [0.75, 0.95], "knife": [0.2, 0.34]}
const TRI_BUDGET_HANDS := 24000
const NODE_BUDGET_ARM := 40


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		errors += 1
		print("  FEHLER ", what)


func _initialize() -> void:
	await _run()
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
		if id == "bat" or id == "knife":
			ok(mz.y > 0.2, "%s: Schlagpunkt/Spitze liegt oben (y=%.2f)" % [id, mz.y])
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
	ok(htris <= TRI_BUDGET_HANDS, "beide Hände: %d Dreiecke (Budget %d)" % [htris, TRI_BUDGET_HANDS])
	var mats := {}
	for n in hands.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.material_override != null:
			mats[mi.material_override] = true
	print("    %d Materialien, %d Meshes an den Händen" % [mats.size(), hands.find_children("*", "MeshInstance3D", true, false).size()])
	var hw := _winding_errors(hands)
	ok(int(hw[0]) == 0, "Hände: Umlaufrichtung stimmt (%d von %d)" % [hw[0], hw[1]])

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
	var skin_mat := (hands.arms[1].find_child("Forearm", true, false) as MeshInstance3D).material_override as ShaderMaterial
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
	ok(phone_mp.z < -0.2 and phone_mp.z > -0.8 and absf(phone_mp.x) < 0.4 and phone_mp.y < 0.0 and phone_mp.y > -0.5, "Handy liegt im Blickfeld vor der Kamera (%.2f, %.2f, %.2f)" % [phone_mp.x, phone_mp.y, phone_mp.z])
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
		hands.set_weapon(id)
		_step(40)
		var line := "%s (Haltung %s)" % [id, hands.weapon_hold]
		ok(hands.weapon_id == id and hands.weapon_node != null, "%s: Waffe in der Hand" % line)
		var good := _hand_state_ok()
		var mz := hands.weapon_node.find_child("Muzzle", true, false) as Node3D
		var mp := cam.to_local(mz.global_position)
		ok(mp.z < -0.15 and mp.z > -1.6 and absf(mp.x) < 1.0 and absf(mp.y) < 0.8, "%s: Mündung im Blickfeld vor der Kamera (%.2f, %.2f, %.2f)" % [line, mp.x, mp.y, mp.z])
		# Zielen und Nachladen
		if id != "bat" and id != "knife":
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
	for id in ["bat", "knife"]:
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
		samples_t.append(hands.arms[1].position.x - hands.cur_p[1].x)
	var calm := 0.0
	for v in samples_t:
		calm = maxf(calm, absf(float(v)))
	hands.set_strain(1.0)
	var shake := 0.0
	for k in 40:
		hands.update_motion(0.016, 0.0, 0.0, false)
		shake = maxf(shake, absf(hands.arms[1].position.x - hands.cur_p[1].x))
	ok(calm < 0.0005 and shake > 0.002, "Zittern: ruhig %.4f m, bei Anstrengung %.4f m" % [calm, shake])
	hands.set_strain(0.0)
	_step(30)
	var y_calm := hands.cur_p[1].y
	hands.land_kick(1.0)
	_step(2)
	ok(hands.cur_p[1].y < y_calm - 0.01, "Landestoß: Hände sinken (%.3f → %.3f)" % [y_calm, hands.cur_p[1].y])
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


## Abstand zwischen der Mitte der linken Faust und dem Marker `Support` der Waffe (m).
func _support_error() -> float:
	var node := hands.weapon_node
	if node == null:
		return 99.0
	var sup := node.find_child("Support", true, false) as Node3D
	var arm := hands.arms[0]
	var palm_center := arm.global_transform * Vector3(0, -0.03, -0.075)
	return palm_center.distance_to(sup.global_position)
