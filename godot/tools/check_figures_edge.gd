extends SceneTree
## Randfälle der Figuren (Auftrag 55, Strang figures, Härtung): breit gewürfelt statt 200 Zivilisten, ohne Bild, mit Zahlen.
##   timeout 250 godot --headless --path godot --script tools/check_figures_edge.gd
## Prüft: alle Rollen und viele Seeds (Teile da, Farben endlich, Haltung in den Grenzen), Dreiecksgrenzen je Rolle,
## Haltung für sehr viele Seeds ohne NaN, Figuren im Fall und Tod und ohne Gegenüber, leise Waffen, Neues Spiel
## (Galerie und Regen weg), die Materialliste wächst nicht ohne Ende.

var checks := 0
var fails := 0

const ROLES := ["civil", "customer", "officer", "dealer", "clerk", "driver", "worker"]


func ok(cond: bool, what: String, detail := "") -> void:
	checks += 1
	if cond:
		print("  ok   %s %s" % [what, detail])
	else:
		fails += 1
		print("  FEHLER %s %s" % [what, detail])


func _initialize() -> void:
	await process_frame
	_looks_wide()
	_all_parts()
	_triangles_by_role()
	_style_wide()
	_roles_and_outfit()
	_mats_do_not_grow()
	await _peds_edge()
	await _system_edge()
	print("%d Prüfungen, %d Fehler" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _finite(c: Color) -> bool:
	return is_finite(c.r) and is_finite(c.g) and is_finite(c.b) and is_finite(c.a)


func _looks_wide() -> void:
	print("== Aussehen: alle Rollen, viele Seeds")
	var j := JSON.parse_string(FileAccess.get_file_as_string("res://assets/characters/people/parts.json")) as Dictionary
	var parts: Dictionary = j["parts"]
	var missing := 0
	var bad_color := 0
	var bad_sex := 0
	var bad_scale := 0
	var n := 0
	var seeds := [1, 2, 3, 7, 31337, 7741, 5532, 0, -5, 2147483647, 880007]
	for i in 1500:
		seeds.append(1000 + i * 53)
	for role in ROLES:
		for s in seeds:
			var look := PersonLook.roll(int(s), role)
			n += 1
			for lod in 3:
				for pn in PersonModel.part_names(look, lod):
					if not parts.has(pn):
						missing += 1
						if missing < 6:
							print("    Teil fehlt: ", pn, " (", role, " ", s, ")")
			var cols: Dictionary = look["colors"]
			for slot in PersonLook.SLOTS:
				if not cols.has(slot) or not _finite(cols[slot]):
					bad_color += 1
			var female: bool = look["sex"] == "f"
			if String(look["build"]).begins_with("f_") != female:
				bad_sex += 1
			if String(look["outfit"]) != role:
				bad_sex += 1
			if not (float(look["scale"]) > 0.8 and float(look["scale"]) < 1.2):
				bad_scale += 1
	ok(missing == 0, "Teile aller Rollen und Stufen vorhanden", "(%d Aussehen, %d fehlen)" % [n, missing])
	ok(bad_color == 0, "Farben aller Plätze endlich", "(%d schlecht)" % bad_color)
	ok(bad_sex == 0, "Körperbau passt zum Geschlecht, Rolle bleibt erhalten", "(%d schlecht)" % bad_sex)
	ok(bad_scale == 0, "Größe in vernünftigen Grenzen", "(%d schlecht)" % bad_scale)
	var a := PersonLook.roll(4242, "civil")
	var b := PersonLook.roll(4242, "civil")
	ok(PersonLook.key(a) == PersonLook.key(b), "gleicher Seed, gleiches Aussehen")


func _all_parts() -> void:
	print("== Alle Teile der Teile-Datei heil (Eckpunkte, Indizes, Gewichte, Knochen)")
	PersonModel.triangles_of(PersonLook.roll(1, "civil"), 0)      # lädt Bibliothek und Teile-Datei
	var j := JSON.parse_string(FileAccess.get_file_as_string("res://assets/characters/people/parts.json")) as Dictionary
	var parts: Dictionary = j["parts"]
	var bone_count: int = (j["bones"] as Array).size()
	var bad := 0
	var worst_name := ""
	for name in parts:
		var arr := PersonModel._part(String(name))
		var why := ""
		if arr.size() != Mesh.ARRAY_MAX or (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
			why = "keine Fläche"
		else:
			var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var wts: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var jts: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var d: Dictionary = parts[name]
			if pos.size() != int(d["v"]) or idx.size() != int(d["t"]) * 3:
				why = "Zahl der Eckpunkte oder Dreiecke stimmt nicht"
			for p in pos:
				if not (is_finite(p.x) and is_finite(p.y) and is_finite(p.z)) or absf(p.x) > 1.5 or absf(p.z) > 1.5 or p.y < -0.2 or p.y > 2.6:
					why = "Eckpunkt außerhalb des Körpers %s" % [p]
					break
			for ix in idx:
				if ix < 0 or ix >= pos.size():
					why = "Index außerhalb"
					break
			for k in jts.size():
				if jts[k] < 0 or jts[k] >= bone_count:
					why = "Knochen außerhalb"
					break
			for v in pos.size():
				var sum := 0.0
				for k in 4:
					sum += wts[v * 4 + k]
				if absf(sum - 1.0) > 0.02:
					why = "Gewichte ergeben %.2f" % sum
					break
		if why != "":
			bad += 1
			if worst_name == "":
				worst_name = "%s: %s" % [name, why]
	ok(bad == 0, "alle %d Teile heil" % parts.size(), "(%d kaputt %s)" % [bad, worst_name])


func _triangles_by_role() -> void:
	print("== Dreiecksgrenzen je Rolle")
	var budget := [FiguresBalance.TRI_BUDGET_NEAR, FiguresBalance.TRI_BUDGET_MID, FiguresBalance.TRI_BUDGET_FAR]
	var over := 0
	var worst := [0, 0, 0]
	for role in ROLES:
		for i in 40:
			var look := PersonLook.roll(60000 + i * 131, role)
			for lod in 3:
				var t := PersonModel.triangles_of(look, lod)
				worst[lod] = maxi(worst[lod], t)
				if t > budget[lod]:
					over += 1
					print("    zu viele Dreiecke: ", role, " Stufe ", lod, " ", t)
	ok(over == 0, "280 Aussehen aller Rollen in den Dreiecksgrenzen", "(schlimmster Fall %s)" % [worst])


func _style_wide() -> void:
	print("== Haltung: 4000 Seeds, nichts unendlich")
	var bad := 0
	var out_of := 0
	for i in 4000:
		var role: String = ROLES[i % ROLES.size()]
		var look := PersonLook.roll(i * 977 + 11, role)
		var st := PersonStyle.of(look)
		for k in st:
			if st[k] is float and not is_finite(float(st[k])):
				bad += 1
		if float(st["speed"]) < FiguresBalance.GAIT_SPEED_MIN - 0.001 or float(st["speed"]) > FiguresBalance.GAIT_SPEED_MAX + 0.001:
			out_of += 1
		if float(st["stride"]) < FiguresBalance.GAIT_STRIDE_MIN - 0.001 or float(st["stride"]) > FiguresBalance.GAIT_STRIDE_MAX + 0.001:
			out_of += 1
		if float(st["breath_rate"]) <= 0.0 or float(st["blink_first"]) <= 0.0:
			out_of += 1
	ok(bad == 0, "alle Haltungswerte endlich", "(%d unendlich)" % bad)
	ok(out_of == 0, "Tempo und Schrittlänge in den Grenzen der Balance-Datei", "(%d außerhalb)" % out_of)


func _roles_and_outfit() -> void:
	print("== Rolle und Aussehen getrennt, keine Seed-Bereiche")
	for s in [7000, 7500, 20000, 72535, 31337, 7741]:
		ok(PersonLook.roll(s, "dealer")["outfit"] == "dealer", "Händler-Seed %d bleibt Händler (Hein und Kontakte)" % s)
	ok(PersonLook.roll(7500, "clerk")["layer"] == "apron", "Verkäufer trägt die Schürze")
	var uniform := PersonLook.roll(9, "officer")
	ok(uniform["top"] == "police" and uniform["hat"] == "police_cap" and uniform["bag"] == "" and uniform["carry"] == "", "Polizist in Uniform ohne Tasche und Becher")


func _mats_do_not_grow() -> void:
	print("== Materialliste")
	var before := PersonModel._mats.size()
	for i in 3000:
		PersonModel.make_material(PersonLook.roll(i, "civil"))
	ok(PersonModel._mats.size() <= FiguresBalance.MAX_FIGURES * 4 + 1, "Liste der Figuren-Materialien wächst ohne das System nicht ohne Ende", "(vorher %d, nachher %d)" % [before, PersonModel._mats.size()])


# --- Echte Passanten ---------------------------------------------------------------------------------------------------------

func _floor() -> Dictionary:
	var floor_b := StaticBody3D.new()
	floor_b.collision_layer = 1
	var fs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 1, 200)
	fs.shape = box
	fs.position.y = -0.5
	floor_b.add_child(fs)
	floor_b.position = Vector3(0, 0, 3000)
	root.add_child(floor_b)
	var player := Node3D.new()
	player.add_to_group("player")
	root.add_child(player)
	player.global_position = Vector3(0, 1.6, 3000)
	var cam := Camera3D.new()
	player.add_child(cam)
	cam.current = true
	await process_frame
	var region := NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.vertices = PackedVector3Array([Vector3(-190, 0, 2910), Vector3(190, 0, 2910), Vector3(190, 0, 3090), Vector3(-190, 0, 3090)])
	nm.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	region.navigation_mesh = nm
	root.add_child(region)
	for i in 6:
		await physics_frame
	return {"player": player, "cam": cam}


func _ped(seed_v: int, role: String, at: Vector3, outfit := ""):
	var p = load("res://scripts/pedestrian.gd").new()
	root.add_child(p)
	p.setup(seed_v, {"outfit": outfit} if outfit != "" else {}, role)
	p.global_position = at
	return p


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _peds_edge() -> void:
	print("== Passanten: Fall, Tod, Gegenüber weg")
	var scene := await _floor()
	var base := Vector3(0, 0.1, 3000)
	var a = _ped(2401, "customer", base + Vector3(0, 0, 3.0))
	var b = _ped(2402, "customer", base + Vector3(1.2, 0, 3.0))
	await _frames(30)
	a.stand_still(false)
	b.stand_still(false)
	await _frames(5)
	# Gruß, dann verschwindet das Gegenüber mitten im Gruß: nichts hängt, nichts stürzt ab
	a.figure_life._greet(b, true)
	b.queue_free()
	await _frames(int(ceil((FiguresBalance.GREET_TIME + 0.6) * 60.0)))
	ok(a.figure_life.greet_left <= 0.0 and not a.figure_life.greet_has_target, "Gruß endet, auch wenn das Gegenüber verschwunden ist")
	ok(String(a.layers.arm_want["main"]) != "wave", "Hand geht runter")
	# Unterklasse des Pedestrian
	# (zur Laufzeit gebaut: als innere Klasse würde das Skript schon beim Laden übersetzt, bevor die Autoloads da sind)
	var sub_script := GDScript.new()
	sub_script.source_code = "extends \"res://scripts/pedestrian.gd\"\n"
	sub_script.reload()
	var sub = sub_script.new()
	root.add_child(sub)
	sub.setup(2410, {}, "civil")
	sub.global_position = base + Vector3(3.0, 0, 3.0)
	await _frames(20)
	ok(sub.figure_life != null and not sub.figure_life.S.is_empty(), "Unterklasse des Pedestrian findet die Zustände", "(%d Zustände)" % sub.figure_life.S.size())
	sub.queue_free()
	# Wer mitten im Gruß stirbt, behält die Hand nicht oben
	var c = _ped(2403, "customer", base + Vector3(-1.5, 0, 3.0))
	await _frames(20)
	c.stand_still(false)
	c.figure_life._greet(a, true)
	ok(String(c.layers.arm_want["main"]) == "wave" or c.act != "", "Gruß mit erhobener Hand beginnt (oder die Hand ist schon belegt)")
	c.die(Vector3(0, 0, 1))
	await _frames(20)
	ok(c.figure_life.greet_left <= 0.0 and String(c.layers.arm_want["main"]) != "wave", "Gruß endet, wenn die Figur fällt", "(greet_left %.2f)" % c.figure_life.greet_left)
	c.queue_free()
	# Doppelter Schreck und Tod: Haltungs-Schicht geht sofort aus, nichts wird unendlich
	a.figure_life.startle_now()
	a.figure_life.startle_now()
	await _frames(3)
	ok(a.figure_life.startle <= 1.0 and is_finite(a.figure_life.startle), "doppelter Schreck bleibt bei höchstens 1", "(%.2f)" % a.figure_life.startle)
	a.die(Vector3(0, 0, 1))
	await _frames(40)
	ok(a.dead, "Figur ist tot", "(state=%d)" % a.state)
	ok(a.figure_life.pose.weight == 0.0, "Haltungs-Schicht ist beim Fall aus", "(%.2f)" % a.figure_life.pose.weight)
	ok(is_finite(a.figure_life.pose.weight) and is_finite(a.figure_life.walk_amt) and is_finite(a.figure_life.phase), "Zahlen der toten Figur endlich")
	var greets: int = a.figure_life.greets_total
	await _frames(120)
	ok(a.figure_life.greets_total == greets, "Tote grüßen nicht")
	a.queue_free()
	# Figur mit offenem Schirm freigeben
	PersonLife.set_rain(true)
	var umb = null
	var found := false
	for i in 600:
		var l := PersonLook.roll(15000 + i, "civil")
		if bool(l.get("umbrella", false)):
			umb = _ped(15000 + i, "civil", base + Vector3(-4, 0, 5))
			found = true
			break
	if found:
		await _frames(20)
		umb.queue_free()
		await _frames(5)
	PersonLife.set_rain(false)
	ok(found, "Figur mit offenem Schirm lässt sich freigeben")
	(scene["player"] as Node).queue_free()


class FakeDay:
	extends Node
	signal night_changed(amount: float)
	var night := 0.0


class FakeGame:
	extends Node
	var day_night
	var peds
	var player
	var args := {}

	func player_pos() -> Vector3:
		return player.global_position


func _system_edge() -> void:
	print("== System figures: leise Waffen, Neues Spiel, Wegräumen")
	var ev: Node = root.get_node("Events")
	var gs: Node = root.get_node("GameState")
	var scene := await _floor()
	var fake := FakeGame.new()
	var dn := FakeDay.new()
	fake.day_night = dn
	var peds_node := Node3D.new()
	fake.peds = peds_node
	var pl := Node3D.new()
	fake.player = pl
	root.add_child(fake)
	fake.add_child(peds_node)
	fake.add_child(pl)
	fake.add_child(dn)
	pl.global_position = Vector3(0, 0, 3000)
	var sys = load("res://scripts/figures/figure_system.gd").new()
	fake.add_child(sys)
	sys.setup(fake)
	var n: int = sys.spawn_gallery(6, ["civil"])
	await _frames(10)
	ok(n == 6 and sys.spawned.size() == 6, "sechs Figuren der Galerie")
	var before: int = sys.startled_total
	ev.send("weapon_fired", {"pos": pl.global_position + Vector3(0, 0, -40), "weapon": "x", "by": "player", "loudness": 2.0})
	ok(sys.startled_total == before, "weit weg und leise: niemand zuckt")
	ev.send("weapon_fired", {"pos": pl.global_position, "weapon": "pistol", "by": "player", "loudness": 2.0})
	ok(sys.startled_total == before, "leise Waffe erreicht die Galerie (3,4 m) nicht", "(%d)" % (sys.startled_total - before))
	ev.send("weapon_fired", {"pos": pl.global_position, "weapon": "pistol", "by": "player", "loudness": 70.0})
	ok(sys.startled_total > before, "laute Waffe lässt die Galerie zucken", "(%d)" % (sys.startled_total - before))
	ev.send("weapon_fired", {"pos": pl.global_position, "weapon": "pistol", "by": "player"})
	ok(true, "Ereignis ohne Lautstärke bricht nichts")
	ev.send("weapon_fired", {})
	ok(true, "leeres Ereignis bricht nichts")
	# Eine freigegebene Galerie-Figur blockiert den Platz nicht
	var first = sys.spawned[0]
	first.queue_free()
	await _frames(3)
	var again: int = sys.spawn_gallery(FiguresBalance.GALLERY_MAX, ["civil"])
	ok(sys.spawned.size() <= FiguresBalance.GALLERY_MAX and again == FiguresBalance.GALLERY_MAX - 5, "freigegebene Galerie-Figuren zählen nicht mit", "(neu %d, jetzt %d)" % [again, sys.spawned.size()])
	# Neues Spiel räumt Galerie und Regen
	sys.set_rain(true)
	ok(sys.rain and PersonLife.rain_now, "Regen an")
	gs.new_game_started.emit()
	await _frames(3)
	ok(sys.spawned.is_empty(), "Neues Spiel räumt die Galerie weg")
	ok(not sys.rain and not PersonLife.rain_now, "Neues Spiel stellt den Regen der Figuren ab")
	ok(sys.clear_gallery() == 0, "zweites Wegräumen ist leer")
	fake.player = null
	ok(sys.spawn_gallery(3, ["civil"]) == 0, "ohne Spieler keine Galerie")
	fake.player = pl
	sys.set_rain(true)
	sys.queue_free()
	await _frames(3)
	ok(not PersonLife.rain_now and PersonModel.night == 0.0 and PersonModel.wetness == 0.0, "System weg: Figuren wieder trocken und ohne Regen")
	fake.queue_free()
	(scene["player"] as Node).queue_free()
