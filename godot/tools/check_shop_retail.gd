extends "res://tools/check_shop_models.gd"
## Prüft die zwölf Läden „Handel und Dienste“ (Auftrag 64, docs/laeden-innen.md) mit demselben Verfahren wie check_shop_models.gd:
##
##   godot --headless --path godot --script tools/check_shop_retail.gd [-- --raeume=buecher,bank]
##
## 1. Maße der eigenen Modelle, alle stehen auf 0, bleiben im Budget und haben eine ferne Stufe.
## 2. Räume in drei Würfen: nichts schwebt, nichts steckt in Wand oder Decke, Budget. Jeder Laden hat neue Modelle und keine Bauteile der alten Regale.
## 3. Fächer liegen vor einem Möbel, die Bauzeit bleibt klein (gemessen im zweiten Durchgang, der erste liest die Modelle ein).

const LAEDEN := ["apotheke", "bank", "blumen", "buecher", "drogerie", "elektro", "fahrrad", "friseur", "haushalt", "kleidung", "optiker", "waschsalon"]
const MASSE := {
	"stuhl_holz": ["y", 0.8, 0.95], "hocker": ["y", 0.42, 0.5], "tisch_holz": ["y", 0.72, 0.78], "regal_holz": ["y", 2.0, 2.2], "wandbord": ["x", 0.95, 1.05],
	"novitaet_0": ["y", 0.08, 0.35], "medreihe_0": ["y", 0.1, 0.3], "schubladenwand": ["y", 2.1, 2.2], "waage": ["x", 0.2, 0.5], "brille_0": ["x", 0.12, 0.16],
	"brillenwand_0": ["y", 2.0, 2.1], "geldautomat": ["y", 1.4, 2.0], "tresortuer": ["x", 1.6, 2.0], "schuhreihe_0": ["x", 0.85, 0.95], "puppe_0": ["y", 1.75, 1.9],
	"kleiderstange_0": ["y", 1.3, 1.6], "umkleide": ["y", 2.0, 2.2], "blumeneimer_0": ["y", 0.5, 0.8], "strauss_0": ["y", 0.38, 0.5], "giesskanne": ["y", 0.25, 0.4],
}
const HAELT := {"rad_diamant": "montagestaender"}       # hängt seitlich in einer Klemme: Die beiden müssen sich berühren
const BAUZEIT := 80.0


func _run() -> void:
	var rooms := LAEDEN
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--raeume="):
			rooms = Array(a.substr(9).split(","))
	ShopModels.warm()
	_masse()
	for r: String in rooms:
		for sd: int in [7, 4711, 90210]:
			_room(r, sd)
			await process_frame
	for r: String in rooms:
		await _bau(r)
	print("check_shop_retail: %d Prüfungen, %d Fehler" % [_ok + _bad, _bad])
	quit(1 if _bad > 0 else 0)


func _masse() -> void:
	var eigene := ShopModels._lib.keys().filter(func(k: String) -> bool: return String(ShopModels._lib[k]["source"]) == "handel")
	ok(eigene.size() > 300, "nur %d eigene Modelle" % eigene.size())
	for key: String in MASSE:
		if not ShopModels.has(key):
			ok(false, "Modell fehlt: " + key)
			continue
		var v: Array = MASSE[key]
		var size: Vector3 = ShopModels.size_of(key).size
		var m := size.x if v[0] == "x" else size.y
		ok(m >= v[1] and m <= v[2], "%s: Maß %s = %.3f m, erwartet %.2f bis %.2f" % [key, v[0], m, v[1], v[2]])
	for key: String in eigene:
		var tris: int = ShopModels.triangles_of(key)
		ok(tris > 0 and tris <= TRIS_MODEL, "%s: %d Dreiecke (höchstens %d)" % [key, tris, TRIS_MODEL])
		var i := ShopModels.info(key)
		if tris > 1500:
			ok(int(i.get("far", tris)) * 3 <= tris, "%s: ferne Stufe hat %s von %d Dreiecken" % [key, i.get("far", "keine"), tris])
		if i.has("ground"):
			ok(absf(ShopModels.size_of(key).position.y) < SLACK, "%s: unterster Punkt %.3f statt 0" % [key, ShopModels.size_of(key).position.y])


func _bau(kind: String) -> void:
	var node := Node3D.new()
	root.add_child(node)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	ShopModels.protocol = []
	var info: Dictionary = RoomsScript.build(kind, node, "Prüfung", rng, Color(0.7, 0.2, 0.15))
	var puts: Array = ShopModels.protocol
	ShopModels.protocol = null
	ok(puts.size() >= 12, "%s: nur %d neue Stücke, der Raum ist nicht neu eingerichtet" % [kind, puts.size()])
	for k: String in ["w", "d", "counter", "clerk", "clerk_yaw", "stations", "spots"]:
		ok(info.has(k), "%s: Angabe %s fehlt" % [kind, k])
	# Vor jedem Warenfach steht wirklich etwas: ein Stück höchstens 0,9 m neben dem Fach
	for st: Dictionary in info["stations"]:
		var p: Vector3 = st["pos"]
		var nah := puts.any(func(q: Array) -> bool:
			return ((q[1] as Transform3D) * ShopModels.size_of(q[0])).grow(0.55).has_point(Vector3(p.x, clampf(p.y, 0.3, 1.4), p.z)))
		ok(nah, "%s: Warenfach bei (%.1f %.1f) ohne Möbel" % [kind, p.x, p.z])
	# Bauzeit: bester von drei Läufen, damit andere Programme auf dem Rechner nicht mitgemessen werden
	var best := INF
	for n in 3:
		var probe := Node3D.new()
		root.add_child(probe)
		rng.seed = 7
		var t := Time.get_ticks_usec()
		RoomsScript.build(kind, probe, "Prüfung", rng, Color(0.7, 0.2, 0.15))
		best = minf(best, (Time.get_ticks_usec() - t) / 1000.0)
		probe.queue_free()
		await process_frame
	print("  %-15s Bauzeit %.1f ms" % [kind, best])
	ok(best < BAUZEIT, "%s: Bauzeit %.1f ms (höchstens %.0f)" % [kind, best, BAUZEIT])
	node.queue_free()


## Schilder, Plakate und Preisleisten hängen nicht auf, sondern an etwas: von den Ecken der Rückseite trifft ein kurzer Strahl nach hinten ein Möbel.
func _support(i: int, puts: Array, boxes: Array[AABB], w: float, d: float, h: float) -> float:
	var key: String = puts[i][0]
	if super(i, puts, boxes, w, d, h) == 0.0:
		return 0.0
	if HAELT.has(key):
		for j in puts.size():
			if puts[j][0] == HAELT[key] and boxes[j].intersects(boxes[i]):
				return 0.0
	if not (key.begins_with("schild_") or key.begins_with("schiene_") or key.begins_with("plakat_") or key.begins_with("zettel_")):
		return 1.0
	var size := ShopModels.size_of(key)
	var xf: Transform3D = puts[i][1]
	for j in puts.size():
		if j == i or not boxes[j].grow(0.03).intersects(boxes[i]):
			continue
		var tm := _tm(puts[j][0])
		var inv := (puts[j][1] as Transform3D).affine_inverse()
		for x: float in [0.1, 0.5, 0.9]:
			for y: float in [0.1, 0.5, 0.9]:
				var p := Vector3(size.position.x + size.size.x * x, size.position.y + size.size.y * y, size.end.z)
				if not tm.intersect_segment(inv * (xf * p), inv * (xf * Vector3(p.x, p.y, size.position.z - 0.025))).is_empty():
					return 0.0
	return 1.0
