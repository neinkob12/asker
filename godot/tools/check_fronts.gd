extends SceneTree
## Prüft die Ladenfronten (Auftrag 56): Beschreibung (shop_fronts.json), Musterdatei und Lader.
##   python3 godot/tools/shop_fronts.py && godot --headless --path godot --script res://tools/check_fronts.gd

const SIGNS := ["band", "lightbox", "letters", "rainbow", "bigband", "script", "patch"]
const BASES := ["clinker", "granite", "stone", "wood", "planks", "plaster", "paint"]
const GOODS := ["fruit", "flowers", "clothes", "board", "papers", "bargain", "stack", "crates", "socks", "hedge"]
const MAX_FRONT_TRIS := 6500             # eine Front allein
const MAX_CELL_MS := 6.0                  # ein Schritt im Bild (Ziel 2 ms, hier Luft für langsame Prüfrechner)
const MAX_CITY_BYTES := 6500000

var slowest := 0.0
var ok := 0
var bad := 0


func _t(cond: bool, text: String) -> void:
	if cond:
		ok += 1
	else:
		bad += 1
		print("FEHLER  ", text)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/shop_fronts.json"))
	_t(doc is Dictionary, "shop_fronts.json lesbar")
	var fronts: Array = doc["fronts"]
	_t(fronts.size() > 300, "viele Fronten (%d)" % fronts.size())
	var kinds := {}
	for k in JSON.parse_string(FileAccess.get_file_as_string("res://data/shop_kinds.json"))["kinds"]:
		kinds[k["id"]] = true
	var keys := {}
	for f in fronts:
		var key := String(f["key"])
		_t(not keys.has(key), "Schlüssel doppelt: " + key)
		keys[key] = true
		_t(kinds.has(f["kind"]), "%s: unbekannte Art %s" % [key, f["kind"]])
		_t(String(f["name"]).length() >= 3, key + ": Name fehlt")
		_t(f["sign"] == null or SIGNS.has(f["sign"][0]), key + ": Schildart")
		_t(BASES.has(f["base"][0]), key + ": Sockelart")
		_t(["roll", "grille"].has(f["shutter"][0]) and ["night", "half"].has(f["shutter"][2]), key + ": Rollgitter")
		_t(float(f["w"]) > 0.0, key + ": Breite")
		for g in f["goods"]:
			_t(GOODS.has(g), "%s: Auslage %s" % [key, g])

	_check_file("res://data/shop_fronts_demo.bin", {}, 30)
	var by_key := {}
	for sh in JSON.parse_string(FileAccess.get_file_as_string("res://data/shops.json"))["shops"]:
		by_key[String(sh["id"])] = sh
	_check_file("res://data/shop_fronts.bin", by_key, 100)
	_t(FileAccess.get_file_as_bytes("res://data/shop_fronts.bin").size() < MAX_CITY_BYTES, "Fronten der Stadt unter %.1f MB" % (MAX_CITY_BYTES / 1e6))
	print("check_fronts: %d ok, %d Fehler (langsamster Schritt im Bild %.1f ms)" % [ok, bad, slowest])
	quit(1 if bad > 0 else 0)


## Datei laden, Netze und Teile prüfen. `shops`: id -> Laden aus shops.json (leer = Musterdatei ohne Läden).
func _check_file(path: String, shops: Dictionary, min_goods: int) -> void:
	var s := ShopFronts.new()
	root.add_child(s)
	_t(not s.open("res://data/gibt_es_nicht.bin"), "fehlende Datei wird gemeldet, kein Absturz")
	_t(s.open(path), path + " öffnet (python3 tools/shop_fronts.py bzw. build_shops.py)")
	_t(s.tris == 0, "vor update() ist nichts Nahes geladen")
	var at := Vector3(float(s.cells[0]["x"]), 1.7, float(s.cells[0]["z"]))
	if not shops.is_empty():
		at = Vector3(0.0, 1.7, 50.0)       # am Platz: hier liegen die meisten Fronten
	var steps := 0
	while s.update(at) and steps < 4000:
		steps += 1
		OS.delay_msec(1)
	slowest = maxf(slowest, s.worst_build_ms)
	_t(s.tris > 0, "in der Nähe werden Zellen geladen (%d Dreiecke, %d Schritte)" % [s.tris, steps])
	_t(s.worst_build_ms < MAX_CELL_MS, "langsamster Schritt %.1f ms" % s.worst_build_ms)
	print("  %s: %d Zellen, nah %d Dreiecke, langsamster Schritt %.2f ms" % [path.get_file(), s.cells.size(), s.tris, s.worst_build_ms])
	for c in s.cells:
		if c["node"] == null:
			_t(c["far_node"] == null or (c["far_node"] as Node3D).visible, "ohne nahe Stufe ist die ferne sichtbar")
			continue
		_t(c["far_node"] == null or not (c["far_node"] as Node3D).visible, "mit naher Stufe ist die ferne weg")
		var m: ArrayMesh = (c["node"] as MeshInstance3D).mesh
		var arr := m.surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var h: Dictionary = c["near"]
		_t(verts.size() == int(h["n"]) and index.size() == int(h["q"]) * 6 + int(h["i"]), "Zelle vollständig")
		_t(m.get_aabb().size.y < 12.0 and m.get_aabb().position.y > -0.1, "Zelle steht auf dem Boden (%s)" % m.get_aabb())
		# Normale aus den Daten und Umlauf des Dreiecks müssen zusammenpassen, sonst fehlen Flächen im Bild
		var extra: PackedByteArray = arr[Mesh.ARRAY_CUSTOM1]
		var wrong := 0
		for k in range(0, index.size(), 3 * 17):
			var a := verts[index[k]]
			var n := (verts[index[k + 2]] - a).cross(verts[index[k + 1]] - a)
			var o := index[k] * 4
			var d := Vector3(extra[o] - 128, extra[o + 1] - 128, extra[o + 2] - 128)
			if n.length() > 2e-4 and n.normalized().dot(d.normalized()) < 0.6:       # winzige Flächen kippen durch das Runden der Lage
				wrong += 1
		_t(wrong == 0, "Umlauf und Normale passen (%d falsch)" % wrong)
	s.update(at + Vector3(5000.0, 0.0, 0.0))
	_t(s.tris == 0, "weit weg wird alles freigegeben")

	var goods := 0
	for it in s.items:
		var gate := s.part(String(it["key"]), "gate")
		_t(gate != null, "%s hat ein Rollgitter" % it["key"])
		if gate != null:
			var box := gate.mesh.get_aabb()
			_t((box.size.x > 1.0 or float(it["w"]) < 3.0) and box.size.x <= float(it["w"]) + 0.2 and box.end.y > 2.5, "%s: Gitter deckt die Front (%s)" % [it["key"], box])
			_t(gate.mesh.surface_get_array_index_len(0) / 3 < MAX_FRONT_TRIS, "%s: Gitter zu fein" % it["key"])
			gate.free()
		var out := s.part(String(it["key"]), "goods")
		if out != null:
			goods += 1
			_t(out.get_child_count() == 1, "%s: Auslage hat Kollision" % it["key"])
			# Die Tür bleibt frei: kein Teil der Auslage steht davor
			for shape in out.get_child(0).get_children():
				var b := (shape as CollisionShape3D).shape as BoxShape3D
				_t(String(it["key"]).contains("-seite-") or absf((shape as Node3D).position.x - float(it["door_x"])) > b.size.x / 2.0 + 0.6, "%s: Auslage steht vor der Tür" % it["key"])
			out.free()
	_t(goods > min_goods, "Auslagen vor den Läden (%d)" % goods)
	if not shops.is_empty():
		var seen := {}
		for it in s.items:
			seen[String(it["shop"])] = true
		_t(seen.size() == shops.size(), "jeder Laden hat eine Front (%d von %d)" % [seen.size(), shops.size()])
	s.free()
