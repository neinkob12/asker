extends SceneTree
## Räder und Scheiben der Autos (Auftrag 63): godot --headless --path godot --fixed-fps 60 --script tools/check_car_looks.gd
##   raeder   Jedes Modell fährt; die Nabe des gezeichneten Rades darf gegen das Auto nur federn, nie kreisen, und das Drehen passt zum Tempo.
##   verkehr  dasselbe für Wagen des Verkehrs (Nabe fest, Drehtempo, Lenkwinkel).
##   blech    Unfälle ohne gezogene Flächen: Grill und Scheinwerfer bleiben, wo sie sind.
##   scheiben Treffer, Sprünge, Loch, Bröckeln, Reparieren, Speichern; nichts wird durchsichtig.
## `-- --nur=raeder,blech` nimmt nur einen Teil.

var failures := 0
var checks := 0
var only: PackedStringArray = []
var VehicleC
var ModelsC


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  OK     " if cond else "  FEHLER ", what)


func _wants(part: String) -> bool:
	return only.is_empty() or only.has(part)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--nur="):
			only = String(a).substr(6).split(",")
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://check_car_looks.json"
	gs.autosave_enabled = false
	VehicleC = load("res://scripts/vehicle.gd")
	ModelsC = load("res://scripts/car_models.gd")
	await process_frame
	var fb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 2, 4000)
	cs.shape = box
	cs.position.y = -1.0
	fb.add_child(cs)
	root.add_child(fb)
	if _wants("raeder"):
		await _test_wheels()
	if _wants("verkehr"):
		await _test_traffic()
	if _wants("blech"):
		await _test_metal()
	if _wants("folie"):
		_test_foil()
	if _wants("scheiben"):
		await _test_glass()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _car(model: String, at := Vector3.ZERO, vel := Vector3.ZERO):
	var v = VehicleC.new()
	root.add_child(v)
	v.setup(model, Color(0.7, 0.1, 0.1))
	v.place(Transform3D(Basis.IDENTITY, at), vel)
	return v


## Mitte des gezeichneten Rades im Auto.
func _hub(v, i: int) -> Vector3:
	var n: Node3D = v.wheel_views[i].spin_node if "wheel_views" in v else v._wheel_mi[i]
	return v.global_transform.affine_inverse() * n.global_position


func _test_wheels() -> void:
	print("Räder: Nabe des gezeichneten Rades gegen das Auto bei 12 km/h")
	var cars: Array = []
	var x := -60.0
	for model in ModelsC.NAMES:
		var v = _car(model, Vector3(x, 0, 1500), Vector3(0, 0, -12 / 3.6))
		v.set_driver(true)
		v.test_input = Vector2(0.1, 0.0)
		cars.append(v)
		x += 12.0
	for i in 60:
		await physics_frame
	var lo: Array = []
	var hi: Array = []
	var turned: Array = []
	var way: Array = []
	for v in cars:
		lo.append(Vector3.ONE * INF)
		hi.append(Vector3.ONE * -INF)
		turned.append(0.0)
		way.append(v.global_position)
	for i in 90:
		var before: Array = []
		for v in cars:
			v.test_input.x = clampf((12 / 3.6 - v.forward_speed()) * 0.5, -0.3, 1.0)
			before.append(v.wheel_views[0].angle if "wheel_views" in v else 0.0)
		await physics_frame
		await process_frame
		for k in cars.size():
			var h := _hub(cars[k], 0)
			lo[k] = (lo[k] as Vector3).min(h)
			hi[k] = (hi[k] as Vector3).max(h)
			if "wheel_views" in cars[k]:
				turned[k] += angle_difference(before[k], cars[k].wheel_views[0].angle)
	for k in cars.size():
		var d: Vector3 = (hi[k] - lo[k]) * 1000.0
		var gone: float = (way[k] as Vector3).distance_to(cars[k].global_position)
		var r: float = cars[k].wheel_specs[0]["radius"]
		ok(d.z < 0.5 and d.y < 8.0, "%-16s Nabe wandert %.1f mm längs, %.1f mm hoch" % [ModelsC.NAMES[k], d.z, d.y])
		ok(absf(turned[k] * r / gone - 1.0) < 0.05, "%-16s dreht %.2f rad auf %.2f m (soll %.2f)" % [ModelsC.NAMES[k], turned[k], gone, gone / r])
		cars[k].queue_free()
	await process_frame


## Ein Wagen des Verkehrs ohne Simulation: fährt einen Bogen (0 = geradeaus) mit festem Tempo.
func _test_traffic() -> void:
	print("Verkehr: Räder drehen um die eigene Nabe, vorn wird gelenkt")
	var BodyC = load("res://scripts/life/traffic/traffic_body.gd")
	var VehC = load("res://scripts/life/traffic/traffic_veh.gd")
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.position = Vector3(0, 3, 8)
	cam.make_current()
	for model: String in ["klein", "kombi", "van"]:
		for bend: float in [0.0, 0.1]:                        # Krümmung 1/m, positiv = rechts
			var t = VehC.new()
			t.model = model
			t.speed = 3.0
			var b = BodyC.new()
			root.add_child(b)
			var at := Vector2(0, 0)
			var a := 0.0
			t.show_dir_from = Vector2(0, -1)
			t.show_dir_to = Vector2(0, -1)
			b.build(t, null)
			var wheel = b._wheels[0]["node"]
			var rest: Vector3 = wheel.position
			var wander := 0.0
			var turned := 0.0
			var gone := 0.0
			for i in 120:
				var step: float = b.B.STEP
				t.show_from = at
				t.show_dir_from = Vector2(sin(a), -cos(a))
				a += bend * t.speed * step
				at += Vector2(sin(a), -cos(a)) * t.speed * step
				t.show_to = at
				t.show_dir_to = Vector2(sin(a), -cos(a))
				for k in 4:                                        # kurze Bilder: sonst greift die Bremse gegen das Rückwärtsdrehen im Bild
					var was: float = wheel.angle
					b.update_visual(step / 4.0, false)
					turned += angle_difference(was, wheel.angle)
				gone += t.speed * step
				wander = maxf(wander, (b.global_transform.affine_inverse() * wheel.spin_node.global_position - rest).length())
			ok(wander < 0.001, "%s Nabe wandert %.2f mm" % [model, wander * 1000.0])
			ok(absf(absf(turned) * wheel.radius / gone - 1.0) < 0.03 and (turned < 0.0) == (_forward_sign() < 0.0), "%s dreht %.1f rad auf %.1f m" % [model, turned, gone])
			var steer: float = wheel.steer_node.rotation.y
			ok(absf(steer) < 0.01 if bend == 0.0 else steer < -0.12 and steer > -0.5, "%s Lenkwinkel %.2f rad bei Krümmung %.1f" % [model, steer, bend])
			b.queue_free()
	cam.queue_free()
	await process_frame


## Das Vorzeichen, in das `angle` beim Vorwärtsrollen läuft, aus der Geometrie: Der obere Punkt des Rades muss nach vorn (−z) gehen.
func _forward_sign() -> float:
	var w = load("res://scripts/car_wheel.gd").new()
	root.add_child(w)
	w.setup(ModelsC.parts("klein")["wheels"][0])
	w.turn(1.0, 0.1, 0.0)
	var top: Vector3 = w.spin_node.global_transform.basis * Vector3.UP
	var out := signf(w.angle)
	ok(top.z < -0.01, "der obere Punkt des Rades geht beim Vorwärtsrollen nach vorn (%.3f)" % top.z)
	w.queue_free()
	return out


## Folie der Einsatzwagen: überall, wo in ihrer Höhe Blech ist, liegt sie auch, knapp davor (vorher fehlten am Kotflügel ganze Felder).
func _test_foil() -> void:
	var models = load("res://scripts/car_models.gd")
	for m in ["limousine", "kombi", "van", "suv"]:
		var strip: ArrayMesh = models.flank_strip(m, 0.62, 0.82, 1.4)
		var vs: PackedVector3Array = strip.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var pts: Array[Vector2] = []
		for i in 57:
			for y in [0.64, 0.70, 0.75, 0.80]:
				pts.append(Vector2(-1.38 + i * 2.76 / 56.0, y))
		var metal: PackedFloat32Array = models.flank(m, pts)
		var holes := 0
		var off := 0
		var seen := 0
		for i in pts.size():
			if metal[i] < 0.6:
				continue
			seen += 1
			var x := -1.0
			for k in range(0, vs.size(), 3):
				if vs[k].x > 0.0:
					var hit: Variant = Geometry3D.ray_intersects_triangle(Vector3(3, pts[i].y, pts[i].x), Vector3.LEFT, vs[k], vs[k + 1], vs[k + 2])
					if hit != null:
						x = maxf(x, (hit as Vector3).x)
			if x < 0.0:
				holes += 1
			elif x < metal[i] or x > metal[i] + 0.03:
				off += 1
		ok(seen > 60 and holes <= seen * 0.04, "%s: die Folie hat keine Löcher (%d von %d)" % [m, holes, seen])
		ok(off <= seen * 0.04, "%s: sie liegt knapp vor dem Blech (%d daneben)" % [m, off])


func _test_metal() -> void:
	print("Blech: fünf Unfälle vorn, nichts wird hochgerissen, das Kennzeichen bleibt in einem Stück")
	var x := 0.0
	for model: String in ModelsC.NAMES:
		var v = _car(model, Vector3(x, 0, 1000))
		x += 12.0
		await physics_frame
		# Kennzeichen mit Beulen und Biegen, solange die Stoßstange noch dran ist
		v.car_damage.dent(Vector3(0.1, 0.6, -v.size.z * 0.5), Vector3(0, 0, 1), 9.0, false)
		v.car_damage.dent(Vector3(-0.2, 0.6, v.size.z * 0.5), Vector3(0, 0, -1), 9.0, false)
		v.car_damage.set_bend(0.6, 0.6, 1.0)
		var torn := _plate_torn(v)
		for k in 5:
			v.take_hit(9.0, v.global_transform * Vector3([-0.3, 0.2, 0.0, 0.4, -0.5][k] * v.size.x, 0.6, -v.size.z * 0.5))
		var up := 0.0
		var front: float = -v.size.z * 0.5 + 0.35
		for sf: Dictionary in v.car_damage._surfaces:
			if String(sf["name"]) not in ["light_front", "plastic", "gloss"]:
				continue
			var orig: PackedVector3Array = sf["orig"]
			var now: PackedVector3Array = (sf["arrays"] as Array)[Mesh.ARRAY_VERTEX]
			for i in orig.size():
				if orig[i].z < front:
					up = maxf(up, now[i].y - orig[i].y)
		ok(up < 0.22, "%-16s Grill und Scheinwerfer höchstens %.0f mm nach oben" % [model, up * 1000.0])
		ok(torn < 0.0005, "%-16s Kennzeichen verzogen um %.2f mm" % [model, torn * 1000.0])
		v.queue_free()
	await process_frame


## So weit (m) sind die Lagen der Kennzeichen (Halter, Schild, Zeichen) gegeneinander verrutscht; INF, wenn es kein Schild gibt.
func _plate_torn(v) -> float:
	var torn := 0.0
	var seen := 0
	for sf: Dictionary in v.car_damage._surfaces:
		if not sf.has("plates"):
			continue
		var orig: PackedVector3Array = sf["orig"]
		var now: PackedVector3Array = (sf["arrays"] as Array)[Mesh.ARRAY_VERTEX]
		for list: PackedInt32Array in sf["plates"]:
			for i in list:
				for j in list:
					if absf(orig[i].x - orig[j].x) < 0.001:
						seen += 1
						torn = maxf(torn, ((now[i] - now[j]) - (orig[i] - orig[j])).length())
	return torn if seen > 0 else 0.0


## Alles am Auto deckend? Liefert die Namen der durchsichtigen Flächen.
func _see_through(v) -> Array:
	var out: Array = []
	var mesh: ArrayMesh = v.car_damage.mesh
	for s in mesh.get_surface_count():
		var m: Material = mesh.surface_get_material(s)
		if m is BaseMaterial3D and (m as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			out.append(mesh.surface_get_name(s))
		elif m is ShaderMaterial and RegEx.create_from_string("\\bALPHA\\b\\s*=").search((m as ShaderMaterial).shader.code) != null:
			out.append(mesh.surface_get_name(s))
	return out


func _has_surface(v, name: String) -> bool:
	for s in v.car_damage.mesh.get_surface_count():
		if v.car_damage.mesh.surface_get_name(s) == name:
			return true
	return false


func _test_glass() -> void:
	print("Scheiben: Riss, Loch, Bröckeln, Reparieren, Speichern")
	var FxC = load("res://scripts/car_fx.gd")
	var x := 0.0
	for model: String in ModelsC.NAMES:
		var v = _car(model, Vector3(x, 0, 500))
		x += 14.0
		await physics_frame
		var g = v.car_damage.glass
		var front := -1
		var side := -1
		for p in g.pane_count():
			if g.laminated(p) and front < 0:
				front = p
			elif not g.laminated(p) and side < 0 and absf(g.center(p).x) > v.size.x * 0.3:
				side = p
		ok(front >= 0 and side >= 0 and not g.damaged(), "%-16s %d Scheiben, Front %d, Seite %d, heil" % [model, g.pane_count(), front, side])
		if front < 0 or side < 0:
			v.queue_free()
			continue
		# Schuss von vorn durch die Frontscheibe, zwei Schüsse in die Seitenscheibe
		var c: Vector3 = g.center(front)
		FxC.glass_shot(v, v.global_transform * (c + Vector3(0, 0, -3.0)), v.global_transform.basis * Vector3(0, 0, 1))
		ok(g.shots_in(front) == 1 and g.state[front] == 0 and v.glass_level == 1, "%-16s Schuss: Loch mit Rissen, die Frontscheibe steht (%d)" % [model, g.shots_in(front)])
		var sc: Vector3 = g.center(side)
		var out_dir := Vector3(signf(sc.x), 0, 0)
		for k in 4:
			FxC.glass_shot(v, v.global_transform * (sc + out_dir * 2.0), v.global_transform.basis * -out_dir)
		ok(g.state[side] == 2 and _has_surface(v, "splitter"), "%-16s Seitenscheibe nach Schüssen heraus, Splitter im Rahmen" % model)
		await process_frame
		await process_frame
		ok(v.body_mi.mesh == v.car_damage.mesh, "%-16s das Auto zeigt den neuen Stand im nächsten Bild" % model)
		ok(_see_through(v).is_empty(), "%-16s nichts durchsichtig nach Schüssen %s" % [model, _see_through(v)])
		v.take_hit(24.0, v.global_transform * Vector3(0.1, 0.8, -v.size.z * 0.5))
		ok(v.glass_level == 2 and _see_through(v).is_empty(), "%-16s schwerer Unfall: Stufe %d, alles deckend" % [model, v.glass_level])
		# Speichern und Laden (als Text, wie im Spielstand)
		var data: Dictionary = JSON.parse_string(JSON.stringify(g.capture()))
		var w = _car(model, Vector3(x, 0, 480))
		w.car_damage.glass.restore(data)
		w.car_damage.rebuild()
		ok(w.car_damage.glass.state == g.state and w.car_damage.glass.hits.size() == g.hits.size(), "%-16s Stand gespeichert und geladen (%d Treffer)" % [model, g.hits.size()])
		w.queue_free()
		v.repair()
		ok(not g.damaged() and v.glass_level == 0 and not _has_surface(v, "splitter"), "%-16s repariert: alles heil" % model)
		v.queue_free()
	await process_frame
