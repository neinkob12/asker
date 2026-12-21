extends SceneTree
## Bilder der Ego-Hände in allen Haltungen, vor ruhigem Grund, ohne Welt (schnell):
## xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 960x540 --script tools/shot_hands.gd -- <Ordner>
## Schreibt hands_<haltung>.png in den Ordner.

## Blickwinkel der Handstudie im Raum des Arms (rechte Hand; für die linke gespiegelt): Standort, Oben-Richtung
const VIEWS := {
	"innen": [Vector3(0.0, -0.64, -0.07), Vector3(0, 0, -1)],         # auf die Handfläche
	"ruecken": [Vector3(0.0, 0.64, -0.07), Vector3(0, 0, -1)],        # auf den Handrücken
	"daumen": [Vector3(-0.64, -0.02, -0.07), Vector3(0, 1, 0)],       # von der Daumenseite
	"klein": [Vector3(0.64, -0.02, -0.07), Vector3(0, 1, 0)],         # von der Kleinfingerseite
	"vorn": [Vector3(0.0, -0.02, -0.71), Vector3(0, 1, 0)],          # von den Fingerspitzen her
	"schraeg": [Vector3(-0.37, -0.37, -0.37), Vector3(0, 0, -1)],
}
## Blickwinkel auf beide Arme im Raum der Hände (ganzer Arm von außen: sitzt der Ellbogen richtig, knickt das Handgelenk?)
const WIDE := {
	"oben": [Vector3(0.0, 1.5, -0.2), Vector3(0.0, -0.2, -0.2), Vector3(0, 0, -1)],
	"rechts": [Vector3(1.5, -0.1, -0.2), Vector3(0.0, -0.2, -0.2), Vector3(0, 1, 0)],
	"links": [Vector3(-1.5, -0.1, -0.2), Vector3(0.0, -0.2, -0.2), Vector3(0, 1, 0)],
	"hinten": [Vector3(0.3, 0.5, 1.3), Vector3(0.0, -0.2, -0.3), Vector3(0, 1, 0)],
}


## Blickwinkel im Raum des gehaltenen Gegenstands (Waffe: Lauf nach −Z, oben +Y, rechts +X), auf die gezeigte Hand gerichtet:
## So sieht man, wie die Hand am Gegenstand sitzt, egal wie die Haltung im Bild steht. Richtung zur Kamera, Oben-Richtung.
const ITEM_VIEWS := {
	"g_links": [Vector3(-1, 0.15, 0), Vector3(0, 1, 0)],
	"g_rechts": [Vector3(1, 0.15, 0), Vector3(0, 1, 0)],
	"g_oben": [Vector3(0, 1, 0.1), Vector3(0, 0, -1)],
	"g_unten": [Vector3(0, -1, 0.1), Vector3(0, 0, 1)],
	"g_hinten": [Vector3(0.1, 0.2, 1), Vector3(0, 1, 0)],
	"g_vorn": [Vector3(-0.1, 0.2, -1), Vector3(0, 1, 0)],
}


func _initialize() -> void:
	var out := "/tmp"
	for a in OS.get_cmdline_user_args():
		if not String(a).begins_with("--"):
			out = String(a)
	var ground := ""
	var cross := false
	var solo := false
	var bare := false
	var bones_on := false
	var close := false
	var study := false
	var tag := ""                             # Zusatz im Dateinamen (`--name=...`)
	var turn := 0.0
	var views: PackedStringArray = ["schraeg"]
	var study_hand := 1
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--blicke="):
			views = String(a).substr(9).split(",")      # Namen aus `VIEWS`: jede Haltung aus mehreren Richtungen
			study = true
		if String(a) == "--links":
			study_hand = 0                             # Studie der linken Hand
		if String(a).begins_with("--grund="):
			ground = String(a).substr(8)      # hell oder dunkel (Waffe bei Tag und nachts)
		if String(a).begins_with("--dreh="):
			turn = float(String(a).substr(7))   # Hände um die Hochachse drehen: Waffe von der Seite ansehen
		if String(a) == "--nah":
			close = true                      # Nahaufnahme der rechten Hand (enger Blickwinkel, Hand in die Mitte)
		if String(a).begins_with("--name="):
			tag = "_" + String(a).substr(7)
		if String(a) == "--studie":
			study = true                      # Handstudie: rechte Hand aus der Nähe von schräg vorn oben (Form der Finger beurteilen)
		if String(a) == "--solo":
			solo = true                       # Studie: die andere Hand ausblenden
		if String(a) == "--nur-waffe":
			bare = true                       # beide Arme ausblenden: Was im Bild ist Gegenstand, was ist Hand?
		if String(a) == "--kreuz":
			cross = true                      # Fadenkreuz-Markierung in der Bildmitte (Zielen prüfen)
		if String(a) == "--skelett" or String(a) == "--umriss":
			bones_on = true                   # Hilfslinien: Knochen und Gelenke beider Hände, Zielpunkte der Kuppen
		if String(a) == "--umriss":
			_outline = true                   # dazu die Formen des Gegenstands, wie sie der Griff-Rechner sieht
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.2, 0.26)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.52, 0.58)
	env.ambient_light_energy = 1.1
	var sun_energy := 0.8
	if ground == "hell":
		env.background_color = Color(0.66, 0.7, 0.74)
		env.ambient_light_energy = 1.3
	elif ground == "dunkel":
		env.background_color = Color(0.03, 0.035, 0.05)
		env.ambient_light_color = Color(0.25, 0.3, 0.45)
		env.ambient_light_energy = 0.18
		sun_energy = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(30), 0)
	sun.light_energy = sun_energy
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 78.0
	cam.near = 0.06
	root.add_child(cam)
	cam.make_current()
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--stil="):
			HandStyle.use(String(a).substr(7))      # klassik, kantig, weich, block (`scripts/hand_style.gd`)
	var hands := Hands.new()
	cam.add_child(hands)
	hands.free_view = turn != 0.0 or close or study
	hands.rotation_degrees.y = turn
	if close:
		cam.fov = 26.0
		hands.scale = Vector3.ONE                 # Nahaufnahme zeigt die wahre Form, ohne die Streckung des Stils
		hands.position = Vector3(-0.1, 0.19, 0.02)
	if study:
		hands.scale = Vector3.ONE
		hands.position = Vector3.ZERO
	if turn != 0.0:
		hands.position = Vector3(-0.13, 0.15, -0.1)
	for a in OS.get_cmdline_user_args():
		# Ausführung für die Bilder: Jacke (Standard), dunkler Hoodie mit hochgekrempelten Ärmeln, T-Shirt
		if String(a) == "--look=hoodie":
			hands.set_look({"sleeve_kind": "hoodie", "sleeve_roll": 0.75, "sleeve": Color(0.1, 0.1, 0.12), "cuff": Color(0.15, 0.15, 0.17)})
		elif String(a) == "--look=tee":
			hands.set_look({"sleeve_kind": "tee", "bracelet": false})
	await process_frame
	await process_frame
	var poses := {
		"rest": func() -> void: pass,
		"guard": func() -> void: hands.guard_time = 9999.0,
		"block": func() -> void: hands.blocking = true,
		"punch": func() -> void:
			hands.punch_len = 1e6
			hands.punch_t = 0.45
			hands.punch_side = 1,
		"punchl": func() -> void:
			hands.punch_len = 1e6
			hands.punch_t = 0.45
			hands.punch_side = 0,
		"handover": func() -> void: hands.start_handover(9999.0, true),
		"cash": func() -> void: hands.start_handover(9999.0, false),
		"joint": func() -> void: hands.start_joint(9999.0),
		"phone": func() -> void: hands.start_phone(0.0),
		"gun": func() -> void: hands.set_weapon("pistol"),
		"gun_aim": func() -> void:
			hands.set_weapon("pistol")
			hands.set_aim(1.0),
		"gun_fire": func() -> void:
			hands.set_weapon("pistol")
			hands.set_aim(1.0),
		"gun_draw": func() -> void: hands.set_weapon("pistol"),
		"gun_reload": func() -> void:
			hands.set_weapon("pistol")
			hands.set_aim(0.0),
		"gun_reload2": func() -> void:
			hands.set_weapon("pistol")
			hands.set_aim(0.0),
		"revolver": func() -> void: hands.set_weapon("revolver"),
		"revolver_aim": func() -> void:
			hands.set_weapon("revolver")
			hands.set_aim(1.0),
		"shotgun": func() -> void: hands.set_weapon("shotgun"),
		"shotgun_aim": func() -> void:
			hands.set_weapon("shotgun")
			hands.set_aim(1.0),
		"smg": func() -> void: hands.set_weapon("smg"),
		"smg_aim": func() -> void:
			hands.set_weapon("smg")
			hands.set_aim(1.0),
		"bat": func() -> void: hands.set_weapon("bat"),
		"bat_wind": func() -> void: hands.set_weapon("bat"),
		"bat_hit": func() -> void: hands.set_weapon("bat"),
		"bat_mid0": func() -> void: hands.set_weapon("bat"),
		"bat_mid1": func() -> void: hands.set_weapon("bat"),
		"bat_mid15": func() -> void: hands.set_weapon("bat"),
		"bat_mid2": func() -> void: hands.set_weapon("bat"),
		"bat_back": func() -> void: hands.set_weapon("bat"),
		"bat_swing": func() -> void: hands.set_weapon("bat"),
		"bat_follow": func() -> void: hands.set_weapon("bat"),
		"knife": func() -> void: hands.set_weapon("knife"),
		"knife_stab": func() -> void: hands.set_weapon("knife"),
		"sleeves_up": func() -> void:
			hands.set_look({"sleeve_roll": 0.8, "sleeve_kind": "hoodie"})
			hands.guard_time = 9999.0,
	}
	var only := ""
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--only="):
			only = String(a).substr(7)
	var wanted := only.split(",")
	for w in wanted:
		# jede Nahkampfwaffe an jeder Stelle des Hiebs: `--only=plank@0,plank@39,crowbar@52` (Hundertstel; ohne Zahl: Bereitschaft)
		if String(w).contains("@"):
			var weapon := String(w).get_slice("@", 0)
			poses[w] = func() -> void: hands.set_weapon(weapon)
	for name in poses:
		if only != "" and not wanted.has(name):
			continue
		hands.mode = Hands.Mode.REST
		hands.guard_time = 0.0
		hands.blocking = false
		hands.punch_t = -1.0
		hands.punch_len = 0.3
		hands.prop_goods.visible = false
		hands.prop_cash.visible = false
		hands.prop_joint.visible = false
		hands.handover_left = 0.0
		hands.joint_left = 0.0
		hands.stop_phone()
		hands._remove_weapon()
		hands.gun_drawn = false
		hands.swing_t = -1.0
		hands._draw_cur = 0.0
		hands._aim_cur = 0.0
		hands.aim_amount = 0.0
		hands.recoil = 0.0
		hands.reload_progress = -1.0
		poses[name].call()
		var hold := {"bat_wind": 0.28, "bat_mid0": 0.33, "bat_mid1": 0.37, "bat_mid15": 0.42, "bat_hit": 0.46, "bat_mid2": 0.54, "bat_swing": 0.62, "bat_back": 0.9, "bat_follow": 0.84, "knife_stab": 0.42}
		if String(name).contains("@") and int(String(name).get_slice("@", 1)) > 0:
			hold[name] = float(String(name).get_slice("@", 1)) / 100.0
		for i in (9 if name == "gun_draw" else 70):      # Ziehen: nur ein Drittel der Zeit, mitten in der Bewegung
			if hold.has(name):
				hands.swing_t = float(hold[name])      # Hieb auf einer Stelle festhalten
				hands.swing_kind = String(name).get_slice("@", 0) if String(name).contains("@") else ("knife" if name.begins_with("knife") else "bat")
			hands.update_motion(0.016, 0.0, 0.0, hands.blocking)
		if name == "gun_fire":
			hands.fire_kick(0.06)
			hands.update_motion(0.016, 0.0, 0.0, false)
		elif name == "gun_reload" or name == "gun_reload2":
			hands.set_reload(0.32 if name == "gun_reload" else 0.68)
			for i in 40:
				hands.update_motion(0.016, 0.0, 0.0, false)
		for side in 2:
			for part in [hands.skeletons[side], hands.fores[side], hands.uppers[side]]:
				(part as Node3D).visible = not bare
		if study:
			# `--solo`: nur die gezeigte Hand, die andere verdeckt sonst den Blick (die Waffe hängt am rechten Arm und bleibt)
			var other := 1 - study_hand
			for part in [hands.skeletons[other], hands.fores[other], hands.uppers[other]]:
				(part as Node3D).visible = not solo
		if study:
			# Handstudie: eigene Kamera um die Hand herum (`--blicke=innen,daumen,...`), die Form von Fingern und Griff aus der Nähe
			var arm: Node3D = hands.arms[study_hand]
			var mirror := -1.0 if study_hand == 0 else 1.0
			for vname in views:
				var cam2 := Camera3D.new()
				cam2.fov = 34.0
				cam2.near = 0.02
				root.add_child(cam2)
				if ITEM_VIEWS.has(vname):
					var item: Node3D = hands.weapon_node
					if item == null or not item.is_visible_in_tree():
						for pr in [hands.prop_phone, hands.prop_goods, hands.prop_cash, hands.prop_joint]:
							if pr != null and (pr as Node3D).is_visible_in_tree():
								item = pr
					var ib := item.global_basis.orthonormalized() if item != null else hands.global_basis
					var iv: Array = ITEM_VIEWS[vname]
					var target := arm.to_global(Vector3(0.0, -0.02, -0.07))
					cam2.fov = 30.0
					cam2.look_at_from_position(target + ib * (iv[0] as Vector3).normalized() * 0.6, target, ib * (iv[1] as Vector3))
				elif WIDE.has(vname):
					var wd: Array = WIDE[vname]
					cam2.look_at_from_position(hands.to_global(wd[0]), hands.to_global(wd[1]), hands.global_basis * (wd[2] as Vector3))
				else:
					var vd: Array = VIEWS.get(vname, VIEWS["schraeg"])
					var from: Vector3 = vd[0]
					var up: Vector3 = vd[1]
					cam2.look_at_from_position(arm.to_global(Vector3(from.x * mirror, from.y, from.z)), arm.to_global(Vector3(0.0, -0.02, -0.07)), arm.global_basis * Vector3(up.x * mirror, up.y, up.z))
				cam2.make_current()
				var fill := DirectionalLight3D.new()       # Aufheller aus Blickrichtung, sonst liegt die gezeigte Seite im Schatten
				fill.light_energy = 0.45
				cam2.add_child(fill)
				for i in 4:
					await process_frame
				var simg := root.get_viewport().get_texture().get_image()
				if bones_on:
					_overlay(simg, cam2, hands)
				simg.save_png("%s/hands_%s%s_%s.png" % [out, name, tag, vname])
				cam.make_current()
				cam2.queue_free()
			print("Studie ", name, "  Handgelenk über der Grenze: %.0f / %.0f Grad" % [hands.wrist_over[0], hands.wrist_over[1]])
			for gr in hands.grip_report():
				var an: PackedFloat32Array = gr["angles"]
				var txt := ""
				for q in an.size():
					txt += "%d " % roundi(an[q])
					if q == 2 or q == 5 or q == 8 or q == 11 or q == 15 or q == 18 or q == 21:
						txt += "| "
				var miss := ""
				for m in (gr["miss"] as PackedFloat32Array):
					miss += ("– " if m < 0.0 else "%.0f " % (m * 1000.0))
				print("   Griff %s Hand %d: %d Kuppen liegen an, Haut steckt %.1f mm tief (Knochen %d), Ziel verfehlt um (mm): %s Winkel: %s" % [gr["key"], gr["hand"], gr["touching"], gr["depth_mm"], gr["bone"], miss, txt])
			continue
		for i in 3:
			await process_frame
		var img := root.get_viewport().get_texture().get_image()
		if bones_on:
			_overlay(img, cam, hands)
		if cross:
			for d in range(-6, 7):
				img.set_pixel(img.get_width() / 2 + d, img.get_height() / 2, Color(1, 0.1, 0.1))
				img.set_pixel(img.get_width() / 2, img.get_height() / 2 + d, Color(1, 0.1, 0.1))
		img.save_png("%s/hands_%s%s%s%s.png" % [out, name, tag, ("_" + ground) if ground != "" else "", ("_" + HandStyle.id) if HandStyle.id != "modell" else ""])
		print("Bild ", name, "  Handgelenk über der Grenze: %.0f / %.0f Grad" % [hands.wrist_over[0], hands.wrist_over[1]],
				"  Unterarm will (L, R): ", hands.wrist_want[0].snappedf(0.01), " ", hands.wrist_want[1].snappedf(0.01))
	quit()


# --- Hilfslinien (`--skelett`): zeigen, wo die Hand wirklich liegt, auch hinter dem Gegenstand ---

const BONE_COLORS := [Color(1.0, 0.85, 0.1), Color(0.2, 0.95, 0.3), Color(0.2, 0.9, 1.0), Color(1.0, 0.3, 0.9), Color(1.0, 0.25, 0.2)]   # Zeige-, Mittel-, Ringfinger, kleiner Finger, Daumen
const ARM_COLOR := Color(0.3, 0.55, 1.0)
const ITEM_COLOR := Color(1.0, 0.55, 0.1)
var _outline := false


## Malt auf das fertige Bild: Knochen und Gelenke beider Hände (je Finger eine Farbe), Unter- und Oberarm in Blau, die Formen
## des gegriffenen Gegenstands in Orange und die Zielpunkte der Kuppen als weißes Kreuz. Ohne Tiefe: Man sieht auch, was verdeckt ist.
func _overlay(img: Image, cam: Camera3D, hands: Hands) -> void:
	var size := Vector2(root.get_viewport().get_visible_rect().size)
	var k := Vector2(img.get_width(), img.get_height()) / size
	var to2 := func(p: Vector3) -> Vector2:
		if cam.is_position_behind(p):
			return Vector2(-1e6, -1e6)
		return cam.unproject_position(p) * k
	for i in 2:
		var sk: Skeleton3D = hands.skeletons[i]
		var arm: Node3D = hands.arms[i]
		if sk == null or not sk.is_visible_in_tree() or not arm.is_visible_in_tree():
			continue
		var xf := sk.global_transform
		# Gegenstand
		var key := hands.grip_key[i]
		var g: Dictionary = (HandsBalance.GRIPS as Dictionary).get(key, {})
		if key != "" and not g.is_empty():
			if _outline:
				for sh in hands.grip_shapes(key, i):
					_shape_lines(img, to2, xf, sh as Dictionary)
			var spec := hands._grip_spec(key, g, i)
			var marks: Array = []
			for f in (spec.get("fingers", []) as Array):
				if f != null and (f as Dictionary).has("tip"):
					marks.append((f as Dictionary)["tip"])
			if spec.has("thumb") and (spec["thumb"] as Dictionary).has("tip"):
				marks.append((spec["thumb"] as Dictionary)["tip"])
			for m in marks:
				var c: Vector2 = to2.call(xf * (m as Vector3))
				_line(img, c + Vector2(-6, -6), c + Vector2(6, 6), Color.WHITE, 1)
				_line(img, c + Vector2(-6, 6), c + Vector2(6, -6), Color.WHITE, 1)
		# Arm: Schulter – Ellbogen – Handgelenk
		var wrist: Vector3 = xf.origin
		var elbow: Vector3 = arm.global_transform * (hands.fores[i].basis * Vector3(0, 0, HandMesh.elbow_z()))
		var shoulder: Vector3 = elbow + (hands.uppers[i].global_basis * Vector3(0, 0, HandsBalance.UPPER_ARM))
		_line(img, to2.call(wrist), to2.call(elbow), ARM_COLOR, 2)
		_line(img, to2.call(elbow), to2.call(shoulder), ARM_COLOR.darkened(0.3), 2)
		_dot(img, to2.call(elbow), 5, ARM_COLOR)
		_dot(img, to2.call(wrist), 5, Color.WHITE)
		# Finger und Daumen
		for c in 5:
			var pts := HandGrip.chain_points(sk, c)
			var col: Color = BONE_COLORS[c]
			_line(img, to2.call(wrist), to2.call(xf * pts[0]), col.darkened(0.45), 1)
			for j in 3:
				_line(img, to2.call(xf * pts[j]), to2.call(xf * pts[j + 1]), col, 2)
			for j in 3:
				_dot(img, to2.call(xf * pts[j]), 3, Color.WHITE)
			_dot(img, to2.call(xf * pts[3]), 4, col)


func _shape_lines(img: Image, to2: Callable, xf: Transform3D, sh: Dictionary) -> void:
	if String(sh["k"]) == "box":
		var full := xf * (sh["inv"] as Transform3D).affine_inverse()
		var h: Vector3 = sh["h"]
		var cs: Array = []
		for q in 8:
			cs.append(to2.call(full * Vector3(h.x * (1.0 if q & 1 else -1.0), h.y * (1.0 if q & 2 else -1.0), h.z * (1.0 if q & 4 else -1.0))))
		for e in [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]:
			_line(img, cs[e[0]], cs[e[1]], ITEM_COLOR, 1)
	else:
		_line(img, to2.call(xf * (sh["a"] as Vector3)), to2.call(xf * (sh["b"] as Vector3)), ITEM_COLOR, 1)


func _line(img: Image, a: Vector2, b: Vector2, col: Color, half: int) -> void:
	if absf(a.x) > 1e5 or absf(b.x) > 1e5:
		return
	var n := int(maxf(absf(b.x - a.x), absf(b.y - a.y))) + 1
	if n > 4000:
		return
	for t in n + 1:
		var p := a.lerp(b, float(t) / float(n))
		_dot(img, p, half, col)


func _dot(img: Image, p: Vector2, r: int, col: Color) -> void:
	if absf(p.x) > 1e5:
		return
	var w := img.get_width()
	var h := img.get_height()
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if dx * dx + dy * dy > r * r + 1:
				continue
			var x := int(p.x) + dx
			var y := int(p.y) + dy
			if x >= 0 and y >= 0 and x < w and y < h:
				img.set_pixel(x, y, col)
