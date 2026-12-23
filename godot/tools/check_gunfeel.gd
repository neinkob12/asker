extends SceneTree
## Schussgefühl (Auftrag 65), ohne Bild:  godot --headless --path godot --script tools/check_gunfeel.gd
## Rückstoß gleich bei 30, 60 und 144 Bildern je Sekunde, Rückkehr, Gegenhalten mit der Maus, Mündungsfeuer steht mindestens ein Bild und nie
## als Dauerlicht, die Waffe drückt sichtbar in die Hand, Hülsen fallen in der Welt, Einschläge und Klänge je Material, Ort des Halls.
## Skripte erst zur Laufzeit laden: Autoloads gibt es im `--script`-Modus vorher nicht.

var checks := 0
var errors := 0


func ok(good: bool, text: String) -> void:
	checks += 1
	if not good:
		errors += 1
	print("  %s %s" % ["ok  " if good else "FEHLER", text])


func _initialize() -> void:
	await process_frame
	recoil()
	await flash()
	await hand()
	await world()
	sounds()
	print("%d Prüfungen, %d Fehler" % [checks, errors])
	quit(1 if errors > 0 else 0)


## Eine Salve mit `fps` Bildern je Sekunde; gibt die Lage nach 0,2 … 1,6 s zurück.
func _salvo(script: GDScript, id: String, count: int, every: float, fps: int) -> Array:
	var r: Object = script.new()
	(r.get("_rng") as RandomNumberGenerator).seed = 77
	var out := []
	var fired := 0
	var marks := [0.1, 0.3, 0.6, 0.9, 1.6]
	var t := 0.0
	while out.size() < marks.size():
		while fired < count and t >= fired * every - 0.0001:
			r.call("fire", id)
			fired += 1
		r.call("step", 1.0 / fps)
		t += 1.0 / fps
		if t >= float(marks[out.size()]) - 0.0001:
			out.append(Vector2(r.get("pitch"), r.get("yaw")))
	return out


func recoil() -> void:
	print("== Rückstoß im Blick")
	var script: GDScript = load("res://scripts/weapons/gun_recoil.gd")
	for id in ["pistol", "revolver", "shotgun", "smg"]:
		var a := _salvo(script, id, 1, 1.0, 30)
		var b := _salvo(script, id, 1, 1.0, 60)
		var c := _salvo(script, id, 1, 1.0, 144)
		var worst := 0.0
		for i in a.size():
			worst = maxf(worst, maxf((a[i] as Vector2).distance_to(b[i]), (b[i] as Vector2).distance_to(c[i])))
		ok(worst < 0.25, "%s, ein Schuss: 30, 60 und 144 Bilder gleich (größter Unterschied %.3f°)" % [id, worst])
		ok(absf((b[4] as Vector2).length()) < 0.05, "%s: der Blick ist wieder am Ziel (%.3f°)" % [id, (b[4] as Vector2).length()])
	var s := [_salvo(script, "smg", 8, 0.1, 30), _salvo(script, "smg", 8, 0.1, 60), _salvo(script, "smg", 8, 0.1, 120)]
	ok((s[0][2] as Vector2).distance_to(s[1][2]) < 0.5 and (s[1][2] as Vector2).distance_to(s[2][2]) < 0.5, "MP, Salve: gleich weit gewandert (%.2f / %.2f / %.2f°)" % [s[0][2].x, s[1][2].x, s[2][2].x])
	ok(float(s[1][2].x) > 1.2 and float(s[1][2].x) < 3.0, "MP wandert im Dauerfeuer spürbar nach oben, aber nicht über alle Köpfe (%.1f°)" % s[1][2].x)
	var r: Object = script.new()
	for i in 10:
		r.call("fire", "smg")
		for k in 5:
			r.call("step", 1.0 / 60.0)
	var up: float = r.get("pitch")
	var rest: Vector2 = r.call("counter", Vector2(-up, 0))
	for k in 120:
		r.call("step", 1.0 / 60.0)
	ok(absf(rest.x) < 0.35 * up and float(r.get("pitch")) > -0.3, "Gegenhalten verbraucht den Weg, der Blick sinkt danach nicht unter das Ziel (%.2f° von %.2f°, Rest %.2f°)" % [rest.x, up, r.get("pitch")])
	var idle: Vector2 = r.call("counter", Vector2(3, -2))
	ok(idle == Vector2(3, -2), "Ohne Rückstoß bleibt die Maus unverändert")
	r.call("fire", "quatsch")
	r.call("step", 5.0)
	ok(is_finite(r.get("pitch")), "Unbekannte Waffe und langer Ruckler: endlich")


func flash() -> void:
	print("== Mündungsfeuer")
	var script: GDScript = load("res://scripts/weapons/muzzle_fx.gd")
	for fps in [30, 60, 144]:
		var f: Object = script.call("create", "smg")
		root.add_child(f)
		var on := 0
		var n := 0
		var looks := {}
		for shot in 12:
			f.call("fire")
			looks[(f.get("_ball") as Node3D).transform] = true
			var first := true
			var steps := roundi(0.075 * fps)
			for k in steps:
				for part in (2 if fps == 30 else 1):       # wie im Spiel: Bei 30 Bildern rechnet die Hand zweimal je Bild
					f.call("step", 1.0 / maxi(fps, 60))
				if first and not bool(f.call("lit")):
					ok(false, "%d Bilder: Feuer war nie zu sehen" % fps)
				first = false
				on += 1 if bool(f.call("lit")) else 0
				n += 1
				await process_frame
		ok(looks.size() == 12, "%d Bilder: jeder Schuss sieht anders aus" % fps)
		ok(on < n * 0.72, "%d Bilder: das Feuer flackert, es steht nicht (%d von %d Bildern)" % [fps, on, n])
		f.free()


func hand() -> void:
	print("== Waffe in der Hand")
	var cam := Camera3D.new()
	root.add_child(cam)
	var hands: Node3D = (load("res://scripts/hands.gd") as GDScript).new()
	hands.set("variation", false)
	cam.add_child(hands)
	await process_frame
	# [Waffe, Weg zurück von, bis (m), höchster Winkel (Grad)]: spürbar, aber nicht weiter als eine echte Waffe (docs/waffen.md)
	for w in [["smg", 0.006, 0.02, 2.0], ["pistol", 0.014, 0.03, 8.0], ["revolver", 0.024, 0.045, 14.5], ["shotgun", 0.035, 0.07, 8.0]]:
		hands.call("set_weapon", w[0])
		for k in 90:
			hands.call("update_motion", 1.0 / 60.0, 0.0, 0.0, false)
		var rest: Vector3 = (hands.get("cur_p") as Array)[1]
		var most := 0.0
		var angle := 0.0
		var when := 0
		var late := 0.0
		var motion: Object = hands.get("motion")
		hands.call("fire_kick", 0.05)
		for k in 60:
			hands.call("update_motion", 1.0 / 60.0, 0.0, 0.0, false)
			most = maxf(most, ((hands.get("cur_p") as Array)[1] as Vector3).z - rest.z)
			var a: float = ((motion.get("_s") as Dictionary)["shot_r"][0] as Vector3).x + ((motion.get("_s") as Dictionary)["dip_r"][0] as Vector3).x
			if a > angle:
				angle = a
				when = k + 1
			if k >= 30:
				late = maxf(late, absf(a))
		ok(most > float(w[1]) and most < float(w[2]), "%s drückt die Hand zurück, in echtem Maß (%.1f cm)" % [w[0], most * 100.0])
		ok(angle > 0.4 and angle < float(w[3]) and when <= 4, "%s: Mündung steigt %.1f°, höchster Punkt nach %d Bildern" % [w[0], angle, when])
		ok(late < 0.25 * angle, "%s: nach einer halben Sekunde ruhig, kein Nachfedern (%.2f°)" % [w[0], late])
	for k in 150:                                    # die letzte Hülse der Schrotflinte erst ausfliegen lassen
		hands.call("update_motion", 1.0 / 60.0, 0.0, 0.0, false)
	hands.call("dry_fire")
	hands.call("update_motion", 1.0 / 60.0, 0.0, 0.0, false)
	ok(int(hands.get("shells_live")) == 0, "Leeres Magazin: keine Hülse")
	cam.queue_free()
	await process_frame


func _box(size: Vector3, pos: Vector3, name: String, shape: Shape3D = null) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = name
	var c := CollisionShape3D.new()
	if shape == null:
		shape = BoxShape3D.new()
		(shape as BoxShape3D).size = size
	c.shape = shape
	b.add_child(c)
	root.add_child(b)
	b.position = pos
	return b


func world() -> void:
	print("== Welt: Einschläge, Hülsen, Ort")
	var fx: Node3D = (load("res://scripts/weapons/gun_fx.gd") as GDScript).new()
	root.add_child(fx)
	var at := Vector3(4000, 0, 4000)                # weit weg von allen Häusern
	var made: Array[Node] = [_box(Vector3(60, 1, 60), at + Vector3(0, -0.5, 0), "Boden")]
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.4
	cyl.height = 3.0
	made.append(_box(Vector3.ONE, at + Vector3(0, 1.5, -6), "Staemme", cyl))
	var rod := CylinderShape3D.new()
	rod.radius = 0.06
	rod.height = 3.0
	made.append(_box(Vector3.ONE, at + Vector3(3, 1.5, -6), "PropColliders", rod))
	var car := _box(Vector3(1.8, 1.5, 4.4), at + Vector3(-5, 0.75, -6), "Auto")
	(car.get_child(0) as Node3D).position.y = 0.0
	car.set_meta("parked_car", {"model": "x"})
	car.position.y = 0.0
	(car.get_child(0) as Node3D).position.y = 0.75
	made.append(car)
	await physics_frame
	await physics_frame
	var of: GDScript = load("res://scripts/weapons/shot_surface.gd")
	var space := root.world_3d.direct_space_state
	for e in [[Vector3(0, 1.4, 0), Vector3(0, 1.4, -10), "wood", "Baumstamm"], [Vector3(3, 1.4, 0), Vector3(3, 1.4, -10), "metal", "Pfosten"],
			[Vector3(-5, 0.5, 0), Vector3(-5, 0.5, -10), "metal", "Autotür"], [Vector3(-5, 1.2, 0), Vector3(-5, 1.2, -10), "glass", "Autoscheibe"]]:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + (e[0] as Vector3), at + (e[1] as Vector3)))
		var got := String(of.call("of", hit)) if not hit.is_empty() else "nichts"
		ok(got == e[2], "%s ist %s (%s)" % [e[3], e[2], got])
	of.call("prepare")
	var cells: Dictionary = of.get("_windows")
	ok(cells.size() > 2000, "Fenster der Häuser gelesen (%d Zellen)" % cells.size())
	var w: Array = (cells.values()[cells.size() / 2] as Array)[0]
	var out := (w[1] as Vector3).cross(Vector3.UP)
	var mid: Vector3 = (w[0] as Vector3) + Vector3(0, float(w[3]) * 0.5, 0)
	ok(bool(of.call("_window", mid, out)) and not bool(of.call("_window", mid + Vector3(0, -float(w[3]) * 0.5 - 0.4, 0), out)), "Fenstermitte ist Glas, die Wand darunter nicht")
	var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	for kind in ["stone", "asphalt", "metal", "glass", "wood", "earth", "plastic"]:
		for i in 12:
			fx.call("impact", kind, at + Vector3(i, 1, 0), Vector3.BACK, Vector3.FORWARD)
	fx.call("_process", 0.02)
	ok(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) == nodes, "84 Einschläge legen keinen Knoten an")
	ok(int(fx.call("live")) <= 272 and int((fx.get("stats") as Dictionary)["holes"]) == 60, "Teilchen gedeckelt (%d), Löcher auf fünf Materialien" % int(fx.call("live")))
	var times: Array[int] = []
	for i in 21:
		var t0 := Time.get_ticks_usec()
		fx.call("_process", 0.0)
		times.append(Time.get_ticks_usec() - t0)
	times.sort()
	print("    volle Vorräte kosten je Bild %.2f ms" % (times[10] / 1000.0))
	ok(times[10] < 3000, "Teilchen bleiben billig, auch wenn alle Vorräte voll sind")
	for i in 100:
		fx.call("_process", 0.02)
	ok(int(fx.call("live")) == 0, "Nach zwei Sekunden ist alles verflogen")
	# Hülsen: fallen auf den Boden der Welt, melden sich einmal, bleiben liegen
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.position = at + Vector3(0, 1.6, 6)
	var hands: Node3D = (load("res://scripts/hands.gd") as GDScript).new()
	cam.add_child(hands)
	await process_frame
	hands.call("set_weapon", "smg")
	for k in 60:
		hands.call("update_motion", 1.0 / 60.0, 0.0, 0.0, false)
	var landed: Array[Vector3] = []
	hands.connect("shell_landed", func(p: Vector3, _red: bool) -> void: landed.append(p))
	var lying := int((fx.get("stats") as Dictionary)["casings"])
	for i in 6:
		hands.call("fire_kick", 0.03)
		for k in 5:
			hands.call("update_motion", 1.0 / 60.0, 0.0, 0.0, false)
	cam.position.x += 5.0                           # wer weiterläuft, nimmt die Hülsen nicht mit
	for k in 80:
		hands.call("update_motion", 1.0 / 60.0, 0.0, 0.0, false)
	var good := landed.size() == 6
	for p in landed:
		good = good and absf(p.y - at.y) < 0.03 and p.x < at.x + 3.5
	ok(good, "Sechs Schuss, sechs Hülsen schlagen auf dem Boden auf (%d)" % landed.size())
	ok(int((fx.get("stats") as Dictionary)["casings"]) - lying == 6, "Sie bleiben liegen")
	cam.queue_free()
	# Ort des Halls
	var place: GDScript = load("res://scripts/weapons/gun_place.gd")
	var ear := at + Vector3(20, 1.6, 20)
	ok(String(place.call("at", root.world_3d, ear)) == "street", "Freies Feld: Straße")
	made.append(_box(Vector3(1, 8, 30), ear + Vector3(3, 2, 0), "WandA"))
	made.append(_box(Vector3(1, 8, 30), ear + Vector3(-3, 2, 0), "WandB"))
	await physics_frame
	await physics_frame
	ok(String(place.call("at", root.world_3d, ear)) == "alley", "Zwischen zwei Wänden: Gasse")
	made.append(_box(Vector3(8, 0.3, 30), ear + Vector3(0, 2, 0), "Decke"))
	await physics_frame
	await physics_frame
	ok(String(place.call("at", root.world_3d, ear)) == "room", "Mit Decke: Raum")
	for b in made:
		b.queue_free()
	fx.queue_free()
	await process_frame
	ok((load("res://scripts/weapons/gun_fx.gd") as GDScript).get("current") == null, "Ohne `GunFx` bleibt kein Verweis zurück")


func sounds() -> void:
	print("== Klänge")
	var files: Dictionary = (load("res://scripts/crime/crime_audio.gd") as GDScript).get_script_constant_map()["FILES"]
	var missing := []
	for key: String in files:
		for f: String in files[key]:
			if not ResourceLoader.exists("res://assets/audio/crime/%s.wav" % f):
				missing.append(f)
	ok(missing.is_empty(), "Alle Klänge sind da (%s)" % ", ".join(missing))
	var few := []
	for key in ["pistol", "revolver", "shotgun", "smg"]:
		if (files[key] as Array).size() < 5:
			few.append(key)
	ok(few.is_empty(), "Jede Waffe hat mindestens fünf Fassungen ihres Knalls")
	for look: Dictionary in ((load("res://scripts/weapons/gun_fx.gd") as GDScript).get_script_constant_map()["LOOK"] as Dictionary).values():
		if not files.has("impact_" + String(look["sound"])):
			ok(false, "Klang fehlt: impact_" + String(look["sound"]))
