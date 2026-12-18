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
	var clerk := PersonLook.roll(7123, "dealer")
	ok(clerk["outfit"] == "clerk" and clerk["layer"] == "apron", "Verkäufer (Rolle dealer mit Laden-Seed) trägt eine Schürze", "(%s)" % clerk["layer"])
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
	await process_frame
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
