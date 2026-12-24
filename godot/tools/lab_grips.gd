extends SceneTree
## Werkbank für Griffe (Auftrag 66): zeigt mehrere Varianten eines Griffs nebeneinander, aus der Sicht des Spielers und rund um den Gegenstand.
## xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 800x640 --script tools/lab_grips.gd -- --varianten=<datei> --aus=<bild.jpg> [--stil=echt] [--blicke=ich,links,…]
## Jede Zeile der Datei: `name | waffe | griff | {Angaben wie in HandsBalance.REAL_GRIPS}`. Zeilen mit gleichem Namen gehören zusammen; was fehlt,
## bleibt wie im Spiel. `--skelett` malt Knochen und Gelenke darüber, `--gelenke` schreibt ihre Lage auf. Eine Zeile `name | waffe` zeigt den Stand im Spiel (`faust` als Waffe: leere Hände in Deckung).

const DIRS := {
	"links": [Vector3(-1, 0.15, 0), Vector3(0, 1, 0)], "rechts": [Vector3(1, 0.15, 0), Vector3(0, 1, 0)], "vorn": [Vector3(-0.1, 0.2, -1), Vector3(0, 1, 0)],
	"oben": [Vector3(0, 1, 0.1), Vector3(0, 0, -1)], "unten": [Vector3(0, -1, 0.1), Vector3(0, 0, 1)], "hinten": [Vector3(-0.35, 0.5, 1), Vector3(0, 1, 0)], "schraeg": [Vector3(-1, 0.6, -0.6), Vector3(0, 1, 0)],
}


func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--%s=" % key):
			return String(a).get_slice("=", 1)
	return fallback


func _initialize() -> void:
	HandStyle.use(_arg("stil", "echt"))
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.66, 0.7, 0.74)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.52, 0.58)
	env.ambient_light_energy = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(30), 0)
	sun.light_energy = 0.9
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.near = 0.05
	root.add_child(cam)
	var hands := Hands.new()
	cam.add_child(hands)
	var side_cam := Camera3D.new()
	side_cam.near = 0.02
	side_cam.fov = 34.0
	root.add_child(side_cam)
	await process_frame
	await process_frame
	var order: PackedStringArray = []
	var weapon := {}
	var sets := {}
	for line in FileAccess.get_file_as_string(_arg("varianten", "")).split("\n", false):
		var p := line.split("|")
		if line.begins_with("#") or p.size() < 2:
			continue
		var n := p[0].strip_edges()
		if not sets.has(n):
			order.append(n)
			sets[n] = {}
		weapon[n] = p[1].strip_edges()
		if p.size() > 3:
			sets[n][p[2].strip_edges()] = str_to_var(p[3].strip_edges())
	var views := _arg("blicke", "ich,links,vorn,rechts").split(",")
	var size := root.get_visible_rect().size
	var sheet := Image.create(int(size.x) * views.size(), int(size.y) * order.size(), false, Image.FORMAT_RGB8)
	for row in order.size():
		var n := order[row]
		hands._carry_grips.clear()
		hands._grip_cache.clear()
		hands._remove_weapon()
		for key: String in sets[n]:
			var g: Dictionary = hands.grip_data(key).duplicate(true)
			if (sets[n][key] as Dictionary).has("pose"):
				for k in ["axis", "side", "psi", "lean", "ix", "iy", "mark", "fingers", "thumb"]:
					g.erase(k)
			g.merge(sets[n][key] as Dictionary, true)
			g["real"] = true
			hands._carry_grips[key] = g
		if weapon[n] == "faust":
			hands.guard_time = 9999.0
		else:
			hands.guard_time = 0.0
			hands.set_weapon(weapon[n])
		for i in 90:
			hands.update_motion(0.016, 0.0, 0.0, false)
		for gr in hands.grip_report():
			var miss := ""
			for m in (gr["miss"] as PackedFloat32Array):
				miss += "– " if m < 0.0 else "%.0f " % (m * 1000.0)
			print("%s %s: %d liegen an, %.1f mm tief (Knochen %d), Ziel verfehlt %s, Handgelenk %.0f/%.0f" % [n, gr["key"], gr["touching"], gr["depth_mm"], gr["bone"], miss, hands.wrist_over[0], hands.wrist_over[1]])
			if OS.get_cmdline_user_args().has("--gelenke"):      # Grundgelenk, Mittelgelenk und Kuppe jedes Fingers in den Maßen des Gegenstands (mm)
				var s := float(hands._wp.get("scale", 1.0))
				var side := int(gr["hand"])
				var to_item := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE / s), Vector3.ZERO) * hands._hand_in_item(gr["key"], s)
				for c in 5:
					var pts := HandGrip.chain_at(hands.skeletons[side], side, c, gr["angles"])
					print("   ", ["Zeige", "Mittel", "Ring", "klein", "Daumen"][c], "  ", (to_item * pts[0] * 1000.0).round(), " ", (to_item * pts[1] * 1000.0).round(), " ", (to_item * pts[3] * 1000.0).round())
		for col in views.size():
			hands.free_view = views[col] != "ich"
			if views[col] == "ich":
				cam.fov = 48.0
				cam.rotation_degrees = Vector3(-36, 0, 0)
				hands.top_level = true                       # Blick nur für das Bild etwas nach unten, die Hände bleiben stehen
				cam.make_current()
			else:
				var item: Node3D = hands.weapon_node if hands.weapon_node != null else hands
				var ib := item.global_basis.orthonormalized()
				var d: Array = DIRS[views[col]]
				var target := (hands.arms[0].to_global(Vector3(0, -0.02, -0.08)) + hands.arms[1].to_global(Vector3(0, -0.02, -0.08))) * 0.5 if hands.weapon_node != null else hands.arms[1].to_global(Vector3(0, -0.02, -0.08))
				side_cam.look_at_from_position(target + ib * (d[0] as Vector3).normalized() * float(_arg("weit", "0.75")), target, ib * (d[1] as Vector3))
				side_cam.make_current()
			for i in 4:
				await process_frame
			var img := root.get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			if OS.get_cmdline_user_args().has("--skelett"):
				_bones(img, side_cam if views[col] != "ich" else cam, hands)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(col * int(size.x), row * int(size.y)))
	sheet.save_jpg(_arg("aus", "griffe.jpg"), 0.9)
	quit()


## Knochen und Gelenke beider Hände über das Bild (auch verdeckte): je Finger eine Farbe, Gelenke weiß.
func _bones(img: Image, cam: Camera3D, hands: Hands) -> void:
	var colors := [Color(1.0, 0.85, 0.1), Color(0.2, 0.95, 0.3), Color(0.2, 0.9, 1.0), Color(1.0, 0.3, 0.9), Color(1.0, 0.25, 0.2)]
	var k := Vector2(img.get_size()) / root.get_visible_rect().size
	if hands.weapon_node != null:                       # Laufachse als Vergleich (schwarz)
		var w := hands.weapon_node.global_transform.orthonormalized()
		_stroke(img, cam, k, [w * Vector3(0, 0.02, -0.3), w * Vector3(0, 0.02, 0.45)], Color.BLACK)
	for i in 2:
		var arm := hands.arm_joints(i)                    # Schulter, Ellbogen, Handgelenk
		_stroke(img, cam, k, [hands.to_global(arm[0]), hands.to_global(arm[1]), hands.to_global(arm[2])], Color(0.1, 0.2, 1.0))
		var sk: Skeleton3D = hands.skeletons[i]
		var wrist := cam.unproject_position(sk.global_position) * k
		for c in 5:
			var last := wrist
			for p in HandGrip.chain_points(sk, c):
				var q := cam.unproject_position(sk.global_transform * p) * k
				var n := int(last.distance_to(q)) + 1
				for t in n:
					img.fill_rect(Rect2i(Vector2i(last.lerp(q, float(t) / n)) - Vector2i.ONE, Vector2i(2, 2)), colors[c])
				img.fill_rect(Rect2i(Vector2i(q) - Vector2i(2, 2), Vector2i(5, 5)), Color.WHITE)
				last = q


func _stroke(img: Image, cam: Camera3D, k: Vector2, pts: Array, col: Color) -> void:
	for j in pts.size() - 1:
		var n := 200
		for t in n + 1:
			var p := (pts[j] as Vector3).lerp(pts[j + 1], float(t) / n)
			if not cam.is_position_behind(p):
				img.fill_rect(Rect2i(Vector2i(cam.unproject_position(p) * k) - Vector2i.ONE, Vector2i(4, 4)), col)
	for p in pts:
		if not cam.is_position_behind(p):
			img.fill_rect(Rect2i(Vector2i(cam.unproject_position(p) * k) - Vector2i(4, 4), Vector2i(9, 9)), Color.WHITE)
