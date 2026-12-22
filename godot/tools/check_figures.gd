extends SceneTree
## Prüfskript Figuren (Auftrag 55, Strang figures): ohne Bild, mit Zahlen.
##   timeout 250 godot --headless --path godot --script tools/check_figures.gd
## Prüft: 200 gewürfelte Aussehen (Teile gibt es, Dreiecksgrenzen je Stufe, Vielfalt), Rollen (Verkäufer, Fahrer, Arbeiter),
## Palette und Shader, Haltung und Atmung (PersonStyle), Detailstufen am Modell, Animationswechsel an einem echten Passanten,
## Blick und Lidschlag, Begegnungen (Gruß), Nacht und Nässe, Testmenü.

var checks := 0
var fails := 0


func ok(cond: bool, what: String, detail := "") -> void:
	checks += 1
	if cond:
		print("  ok   %s %s" % [what, detail])
	else:
		fails += 1
		print("  FEHLER %s %s" % [what, detail])


func _initialize() -> void:
	await process_frame
	_looks()
	await _models()
	_style()
	await _peds()
	await _system()
	print("%d Prüfungen, %d Fehler" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _looks() -> void:
	print("== Aussehen: 200 gewürfelte Figuren")
	var j := JSON.parse_string(FileAccess.get_file_as_string("res://assets/characters/people/parts.json")) as Dictionary
	ok(j["slots"] == PersonLook.SLOTS, "Farbplätze in Skript und Teile-Datei gleich", "(%d)" % PersonLook.SLOTS.size())
	var parts: Dictionary = j["parts"]
	var missing := 0
	var shapes := {}
	var colored := {}
	var faces := {}
	var builds := {}
	var hairs := {}
	var layers := {}
	var ages := {0: 0, 1: 0, 2: 0}
	var sexes := {"m": 0, "f": 0}
	var worst := [0, 0, 0]
	var over := [0, 0, 0]
	var budget := [FiguresBalance.TRI_BUDGET_NEAR, FiguresBalance.TRI_BUDGET_MID, FiguresBalance.TRI_BUDGET_FAR]
	var sum_tri := [0, 0, 0]
	var n := 200
	for i in n:
		var look := PersonLook.roll(5000 + i * 37, "civil")
		for lod in 3:
			for pn in PersonModel.part_names(look, lod):
				if not parts.has(pn):
					missing += 1
					print("    Teil fehlt: ", pn)
			var t := PersonModel.triangles_of(look, lod)
			sum_tri[lod] += t
			worst[lod] = maxi(worst[lod], t)
			if t > budget[lod]:
				over[lod] += 1
		shapes[PersonLook.shape_key(look)] = true
		colored[PersonLook.key(look)] = true
		faces[look["face"]] = true
		builds[look["build"]] = true
		hairs[look["hair"]] = true
		layers[look["layer"]] = true
		ages[int(look["age"])] += 1
		sexes[look["sex"]] += 1
	ok(missing == 0, "alle Teile der 200 Aussehen vorhanden", "(%d fehlen)" % missing)
	for lod in 3:
		ok(over[lod] == 0, "Dreiecke Stufe %d (%s) in der Grenze %d" % [lod, ["nah", "mittel", "fern"][lod], budget[lod]], "(Mittel %d, schlimmster Fall %d, %d darüber)" % [sum_tri[lod] / n, worst[lod], over[lod]])
	ok(shapes.size() >= 190, "Vielfalt: verschiedene Teile-Kombinationen", "(%d von 200)" % shapes.size())
	ok(colored.size() == 200, "Vielfalt: verschiedene Aussehen mit Farben", "(%d von 200)" % colored.size())
	ok(faces.size() == 6, "alle sechs Gesichtsformen kommen vor", "(%d)" % faces.size())
	ok(builds.size() == 8, "alle acht Körperbauten kommen vor", "(%d)" % builds.size())
	ok(hairs.size() >= 18, "mindestens 18 Frisuren kommen vor", "(%d)" % hairs.size())
	ok(layers.size() >= 3, "Jacken und Daunenjacken kommen vor", "(%s)" % [layers.keys()])
	ok(ages[0] > 20 and ages[1] > 40 and ages[2] > 10, "alle drei Altersstufen", "(%s)" % [ages])
	ok(sexes["m"] > 60 and sexes["f"] > 60, "beide Geschlechter", "(%s)" % [sexes])
	# Festigkeit: gleicher Seed = gleiche Person
	var a := PersonLook.roll(4242, "civil")
	var b := PersonLook.roll(4242, "civil")
	ok(PersonLook.key(a) == PersonLook.key(b), "gleicher Seed gibt dieselbe Person")
	ok(PersonLook.key(PersonLook.roll(4242, "civil")) != PersonLook.key(PersonLook.roll(4243, "civil")), "anderer Seed gibt eine andere Person")
	# Rollen
	var clerk := PersonLook.roll(7123, "clerk")
	ok(clerk["outfit"] == "clerk" and clerk["layer"] == "apron", "Verkäufer (Aussehen clerk) trägt eine Schürze", "(%s)" % clerk["layer"])
	ok(PersonLook.roll(7123, "dealer")["outfit"] == "dealer", "Rolle dealer ohne ausdrückliches Aussehen bleibt Händler, auch mit Laden-Seed")
	var hein := PersonLook.roll(31337, "dealer")
	ok(hein["outfit"] == "dealer" and hein["top"] == "vest" and hein["glasses"] == "round", "Hein bleibt Hein")
	var cop := PersonLook.roll(77, "officer")
	ok(cop["hat"] == "police_cap" and cop["top"] == "police", "Polizist in Uniform")
	var drv := PersonLook.roll(88, "driver")
	ok(drv["hat"] == "driver_cap" and drv["top"] == "shirt", "Bahnfahrer mit Dienstmütze")
	var wrk := PersonLook.roll(99, "worker")
	ok(wrk["layer"] == "hivis" and float(wrk["grime"]) > 0.5, "Müllwerker mit Warnweste und Schmutz")
	for r in ["clerk", "driver", "worker", "officer", "dealer", "customer"]:
		var l := PersonLook.roll(321, r)
		var miss := 0
		for lod in 3:
			for pn in PersonModel.part_names(l, lod):
				if not parts.has(pn):
					miss += 1
		ok(miss == 0, "Rolle %s: alle Teile vorhanden" % r)


func _models() -> void:
	print("== Modelle")
	var look := PersonLook.roll(123, "civil")
	var m := PersonModel.instance(look)
	root.add_child(m)
	for i in 8:
		await process_frame          # die groben Stufen kommen einzeln in den nächsten Bildern (Auftrag 56)
	var nodes := PersonModel.lod_nodes(m)
	ok(nodes.size() == 3, "drei Detailstufen am Modell", "(%d)" % nodes.size())
	if nodes.size() == 3:
		var t0 := PersonModel.triangles(nodes[0].mesh)
		var t2 := PersonModel.triangles(nodes[2].mesh)
		ok(t2 < t0 * 0.6, "ferne Stufe deutlich einfacher", "(%d gegen %d Dreiecke)" % [t2, t0])
		ok(nodes[0].visibility_range_end == FiguresBalance.LOD1_DIST and nodes[2].visibility_range_begin == FiguresBalance.LOD2_DIST, "Sichtweiten der Stufen gesetzt")
		ok(nodes[2].cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "ferne Stufe wirft keinen Schatten")
	var mat := PersonModel.material_of(m)
	ok(mat != null and mat.shader != null, "Material mit Shader")
	m.queue_free()
	# Kosten: neue Figuren aus dem Zwischenspeicher der Teile (erste Figur lädt die Datei, die nächsten setzen nur zusammen)
	var t0 := Time.get_ticks_usec()
	var made := []
	for i in 40:
		var lk := PersonLook.roll(20000 + i * 13, "civil")
		var mm := PersonModel.instance(lk)
		root.add_child(mm)
		made.append(mm)
	var per_ms := float(Time.get_ticks_usec() - t0) / 1000.0 / 40.0
	ok(per_ms < 40.0, "eine neue Figur zusammensetzen kostet wenig", "(%.1f ms je Figur)" % per_ms)
	for mm in made:
		mm.queue_free()


# --- Haltung und Gangart (reine Daten) ---------------------------------------------------------------------------------------

func _style() -> void:
	print("== Gangart und Haltung (PersonStyle)")
	var gaits := {}
	var lo := {"speed": 9.0, "stride": 9.0, "slouch": 9.0}
	var hi := {"speed": -9.0, "stride": -9.0, "slouch": -9.0}
	var same := true
	for i in 200:
		var look := PersonLook.roll(9000 + i * 11, "civil")
		var st := PersonStyle.of(look)
		var st2 := PersonStyle.of(look)
		if st["gait"] != st2["gait"] or absf(float(st["speed"]) - float(st2["speed"])) > 0.0001 or absf(float(st["phase"]) - float(st2["phase"])) > 0.0001:
			same = false
		gaits[st["gait"]] = int(gaits.get(st["gait"], 0)) + 1
		for k in lo:
			lo[k] = minf(lo[k], float(st[k]))
			hi[k] = maxf(hi[k], float(st[k]))
	ok(same, "gleiche Person gibt dieselbe Gangart")
	ok(gaits.size() >= 5, "mindestens fünf verschiedene Gangarten kommen vor", "(%s)" % [gaits])
	ok(lo["speed"] >= FiguresBalance.GAIT_SPEED_MIN * 0.8 and hi["speed"] <= FiguresBalance.GAIT_SPEED_MAX * 1.25, "Tempo bleibt in vernünftigen Grenzen", "(%.2f bis %.2f)" % [lo["speed"], hi["speed"]])
	ok(lo["stride"] >= 0.7 and hi["stride"] <= 1.4, "Schrittlänge bleibt in vernünftigen Grenzen", "(%.2f bis %.2f)" % [lo["stride"], hi["stride"]])
	ok(PersonStyle.of(PersonLook.roll(77, "officer"))["gait"] == "stiff", "Polizisten gehen steif")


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


func _peds() -> void:
	print("== Passanten mit Haltung, Augen und Begegnungen")
	var scene := await _floor()
	var base := Vector3(0, 0.1, 3000)
	var a = _ped(2301, "customer", base + Vector3(0, 0, 3.0))
	var b = _ped(2302, "customer", base + Vector3(1.2, 0, 3.0))
	await _frames(20)
	var life = a.figure_life
	ok(life != null and life.pose != null, "Passant trägt das Figuren-Leben (PersonLife)")
	if life == null:
		return
	ok(life.style["gait"] != "" and a.gait_stride > 0.7 and a.gait_stride < 1.4, "Gangart und Schrittlänge sind gesetzt", "(%s, Schritt %.2f)" % [life.style["gait"], a.gait_stride])
	await _frames(40)
	a.stand_still(false)
	ok(life.pose.weight > 0.95, "Haltungs-Schicht ist voll da (%.2f)" % life.pose.weight)
	# Atmung schwingt, Lidschlag kommt, der Blick ist beweglich
	var br_lo := 9.0
	var br_hi := -9.0
	var saw_blink := false
	var gaze_max := 0.0
	for i in 600:
		await physics_frame
		br_lo = minf(br_lo, life.pose.breath)
		br_hi = maxf(br_hi, life.pose.breath)
		if life.blink_t >= 0.0:
			saw_blink = true
		gaze_max = maxf(gaze_max, life.gaze.length())
		if i % 100 == 0 and OS.get_environment("FIG_DEBUG") != "":
			print("    dbg i=%d state=%d cam_dist=%.1f eyes_on=%s gaze_goal=%s look_w=%.2f pos=%s" % [i, a.state, a.cam_dist, life.eyes_on, life.gaze_goal, a.look_pose.weight, a.global_position])
	ok(br_hi - br_lo > 1.2, "Atmung schwingt", "(%.2f bis %.2f)" % [br_lo, br_hi])
	ok(saw_blink, "die Figur blinzelt innerhalb von zehn Sekunden")
	ok(life.eyes_on and life.eye_node != null, "Augen arbeiten in Reichweite")
	# Wechsel Stehen -> Gehen -> Stehen: Schichten bleiben ruhig, Gehphase läuft
	a.go_to(base + Vector3(6, 0, 4), 1.4)
	await _frames(90)
	ok(life.walk_amt > 0.5, "beim Gehen steigt der Gehanteil", "(%.2f)" % life.walk_amt)
	ok(absf(life.phase) > 0.01, "Gehphase läuft")
	a.stand_still(false)
	await _frames(120)
	ok(life.walk_amt < 0.3, "nach dem Anhalten fällt der Gehanteil", "(%.2f)" % life.walk_amt)
	# Schreck
	life.startle_now()
	ok(life.startle > 0.9, "Schreck setzt an")
	await _frames(int(ceil(FiguresBalance.STARTLE_TIME * 60.0)) + 10)
	ok(life.startle <= 0.01, "Schreck klingt ab")
	# Gruß: a grüßt b, b nickt zurück, danach ist alles wieder frei
	a.global_position = base + Vector3(0, 0, 3.0)
	b.global_position = base + Vector3(1.4, 0, 3.0)
	a.stand_still(false)
	b.stand_still(false)
	await _frames(5)
	var greeted: int = a.figure_life.greets_total      # vorher kann schon eine zufällige Begegnung gezählt haben
	a.figure_life._greet(b, true)
	ok(a.figure_life.greets_total == greeted + 1 and a.figure_life.greet_left > 0.0, "Gruß beginnt")
	ok(b.figure_life.nod_t >= 0.0 or b.figure_life.greet_left > 0.0, "der Andere nickt zurück")
	var greet_gaze := 0.0
	for i in int(ceil((FiguresBalance.GREET_TIME + 0.5) * 60.0)):
		await physics_frame
		greet_gaze = maxf(greet_gaze, a.figure_life.gaze.length())
	ok(greet_gaze > 0.05, "beim Gruß wandert der Blick zum Gegenüber", "(größter Ausschlag %.2f)" % greet_gaze)
	ok(a.figure_life.greet_left <= 0.0 and not a.figure_life.greet_has_target, "Gruß endet")
	ok(String(a.layers.arm_want["main"]) != "wave", "die Hand geht wieder runter")
	# Nacht und Nässe im Shader
	var mat := PersonModel.material_of(a.model)
	PersonModel.set_environment(1.0, 0.8)
	ok(absf(float(mat.get_shader_parameter("lift")) - FiguresBalance.NIGHT_LIFT) < 0.001 and absf(float(mat.get_shader_parameter("wet")) - 0.8) < 0.001, "Nacht und Nässe erreichen das Material")
	PersonModel.set_environment(0.0, 0.0)
	ok(float(mat.get_shader_parameter("wet")) == 0.0, "trocken zurück")
	# Kaffee: wer einen Becher hat, trinkt
	var cup_ped = null
	for i in 400:
		var l := PersonLook.roll(12000 + i, "civil")
		if String(l.get("carry", "")) == "coffee":
			cup_ped = _ped(12000 + i, "civil", base + Vector3(-3, 0, 4))
			break
	ok(cup_ped != null, "es gibt Leute mit Kaffeebecher")
	if cup_ped != null:
		await _frames(10)
		cup_ped.begin_act("coffee")
		await _frames(60)
		ok(cup_ped.act == "coffee" and cup_ped.figure_life.cup_prop != null and cup_ped.figure_life.cup_prop.visible, "Kaffee-Haltung zeigt den Becher")
		cup_ped.queue_free()
	# Schirm bei Regen
	var umb_ped = null
	for i in 600:
		var l2 := PersonLook.roll(15000 + i, "civil")
		if bool(l2.get("umbrella", false)):
			umb_ped = _ped(15000 + i, "civil", base + Vector3(-4, 0, 5))
			break
	ok(umb_ped != null, "es gibt Leute mit Schirm")
	if umb_ped != null:
		await _frames(10)
		umb_ped.stand_still(false)
		umb_ped._clear_act()
		umb_ped.state = load("res://scripts/pedestrian.gd").State.PAUSE
		PersonLife.set_rain(false)
		await _frames(20)
		ok(umb_ped.figure_life.umbrella_prop == null, "ohne Regen ist noch kein Schirm gebaut (spart Knoten)")
		PersonLife.set_rain(true)
		await _frames(30)
		ok(umb_ped.figure_life.umbrella_prop != null and umb_ped.figure_life.umbrella_prop.visible, "bei Regen geht der Schirm auf")
		PersonLife.set_rain(false)
		await _frames(20)
		ok(umb_ped.figure_life.umbrella_prop != null and not umb_ped.figure_life.umbrella_prop.visible, "nach dem Regen ist der Schirm wieder zu")
		umb_ped.queue_free()
	a.queue_free()
	b.queue_free()
	# Kosten: vierzig Figuren in Sichtweite, ein Schritt von PersonLife kostet wenig
	var crowd := []
	for i in 40:
		var cp = _ped(30000 + i * 5, "civil", base + Vector3(-12.0 + float(i % 10) * 2.4, 0, 6.0 + float(i / 10) * 2.0))
		crowd.append(cp)
	await _frames(30)
	var t0 := Time.get_ticks_usec()
	var steps := 0
	for rep in 20:
		for cp in crowd:
			cp.figure_life.step(1.0 / 60.0)
			steps += 1
	var per := float(Time.get_ticks_usec() - t0) / float(steps)
	ok(per < 1500.0, "ein Schritt Figuren-Leben kostet wenig", "(%.0f µs je Figur und Schritt, %d Figuren)" % [per, crowd.size()])
	for cp in crowd:
		cp.queue_free()
	# Deckel
	ok(PersonModel.live_count >= 0, "Zähler lebender Figuren plausibel", "(%d)" % PersonModel.live_count)
	(scene["player"] as Node).queue_free()


# --- System und Testmenü -----------------------------------------------------------------------------------------------------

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


func _system() -> void:
	print("== System figures und Testmenü")
	var ev: Node = root.get_node("Events")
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
	# Testmenü sammelt
	var entries := []
	var cb := func(group: String, text: String, action: Callable, in_all := false) -> void:
		entries.append([group, text, action, in_all])
	ev.send("cheats_collect", {"add": cb, "place": func(_t, _w) -> void: pass})
	var mine := entries.filter(func(e: Array) -> bool: return e[0] == "Figuren")
	ok(mine.size() >= 4, "Testmenü hat Einträge der Gruppe Figuren", "(%d)" % mine.size())
	# Nacht wirkt auf Figuren
	var look := PersonLook.roll(555, "civil")
	var m := PersonModel.instance(look)
	root.add_child(m)
	dn.night_changed.emit(1.0)
	var mat := PersonModel.material_of(m)
	ok(absf(float(mat.get_shader_parameter("lift")) - FiguresBalance.NIGHT_LIFT) < 0.001, "Nachtmeldung hellt Figuren auf")
	ev.send("weather_changed", {"wet": 0.6})
	ok(absf(float(mat.get_shader_parameter("wet")) - 0.6) < 0.01, "nasses Wetter macht Figuren nass")
	ev.send("weather_changed", {"wet": 0.0})
	ev.send("rain_changed", {"on": true})
	ok(PersonLife.rain_now and float(mat.get_shader_parameter("wet")) > 0.99, "Regen-Ereignis macht nass und öffnet Schirme")
	ev.send("rain_changed", {"on": false})
	ok(not PersonLife.rain_now, "Regen aus")
	dn.night_changed.emit(0.0)
	m.queue_free()
	# Galerie aus dem Testmenü
	var gal := mine.filter(func(e: Array) -> bool: return String(e[1]).begins_with("Zwanzig"))
	ok(gal.size() == 1 and gal[0][3] == false, "Galerie-Knopf da (nicht in „Alles holen“)")
	var msg: String = String((gal[0][2] as Callable).call())
	await _frames(10)
	ok(sys.spawned.size() == FiguresBalance.GALLERY_COUNT, "Galerie stellt zwanzig Leute hin", "(%d: %s)" % [sys.spawned.size(), msg])
	var keys := {}
	var roles_ok := true
	for p in sys.spawned:
		keys[PersonLook.key(p.look)] = true
		if p.figure_life == null:
			roles_ok = false
	ok(keys.size() == sys.spawned.size() and roles_ok, "alle verschieden und alle mit Leben", "(%d verschiedene)" % keys.size())
	var jobs := mine.filter(func(e: Array) -> bool: return String(e[1]).begins_with("Verkäufer"))
	(jobs[0][2] as Callable).call()
	await _frames(5)
	var outfits := {}
	for p in sys.spawned:
		outfits[p.look["outfit"]] = true
	ok(outfits.has("clerk") and outfits.has("driver") and outfits.has("worker") and outfits.has("officer"), "Berufe haben ihre Dienstkleidung", "(%s)" % [outfits.keys()])
	# Schuss lässt zusammenzucken
	var before: int = sys.startled_total
	ev.send("weapon_fired", {"pos": pl.global_position, "weapon": "pistol", "by": "player", "loudness": 60.0})
	ok(sys.startled_total > before, "Schuss lässt Figuren zusammenzucken", "(%d)" % (sys.startled_total - before))
	# Deckel der Galerie
	for i in 5:
		(gal[0][2] as Callable).call()
	ok(sys.spawned.size() <= FiguresBalance.GALLERY_MAX, "Galerie bleibt unter dem Deckel", "(%d)" % sys.spawned.size())
	var cleared: int = sys.clear_gallery()
	ok(cleared > 0 and sys.spawned.is_empty(), "Galerie wegräumen")
	await _frames(5)
	sys.queue_free()
	fake.queue_free()
	(scene["player"] as Node).queue_free()
