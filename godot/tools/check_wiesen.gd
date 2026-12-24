extends SceneTree
## Prüft die Wiesen (Auftrag 67, docs/wiesen.md): Kein Halm auf Weg, Gleis, Fahrbahn oder im Haus, Halme sitzen auf dem Boden, nichts ploppt auf,
## Tritte und Reifen drücken und das Gras richtet sich auf, Grafikstufen und Aufwand. Lädt nur Boden und Häuser, nicht das Spiel (rund 30 s).
##   godot --headless --path godot --script res://tools/check_wiesen.gd

const PLACES := {"Park am Ubierring": Vector3(452, 1.7, -30), "Kreisel": Vector3(3, 1.7, 91), "Sachsenring": Vector3(-380, 1.7, -150),
	"Beet am Platz": Vector3(-36, 1.7, -2), "Rheinufer": Vector3(578, 1.7, 90)}
const TRIANGLES_MAX := 320000               # Halme rundum auf „hoch“; im Bild ist etwa ein Drittel davon

var failures := 0
var checks := 0
var ground := {}                           # Raster 2 m -> [[a, b, c, Art, Höhe]]
var houses := {}


func ok(cond: bool, what: String) -> void:
	checks += 1
	print("  OK     " if cond else "  FEHLER ", what)
	if not cond:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	ok(Halme.read(), "data/wiese.bin gelesen (%d Kacheln)" % Halme.index.size())
	_load("res://assets/world/ground.glb", ground, ["lawn", "sidewalk", "asphalt", "gutter", "setts", "trackbed", "ballast", "groove", "rail", "slabs", "plaza", "cobbles", "curb"])
	_load("res://assets/world/buildings.glb", houses, ["roof"])
	_places()
	_benches()
	_bins()
	await _stream(cam)
	await _pressing(cam)
	_switching()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


## Dreiecke, die nach oben zeigen, in ein Raster von 2 m.
func _load(path: String, into: Dictionary, kinds: Array) -> void:
	var scene := (load(path) as PackedScene).instantiate()
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			var kind := m.resource_name if m != null else ""
			if not kinds.has(kind):
				continue
			var arr := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			for k in range(0, idx.size(), 3):
				var a := v[idx[k]]
				var b := v[idx[k + 1]]
				var c := v[idx[k + 2]]
				if absf((b - a).cross(c - a).normalized().y) < 0.2:
					continue
				var t := [Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z), kind, maxf(maxf(a.y, b.y), c.y)]
				var lo := (t[0] as Vector2).min(t[1]).min(t[2]) / 2.0
				var hi := (t[0] as Vector2).max(t[1]).max(t[2]) / 2.0
				if (hi - lo).x * (hi - lo).y > 60000.0:       # die große Grundplatte
					continue
				for x in range(floori(lo.x), floori(hi.x) + 1):
					for z in range(floori(lo.y), floori(hi.y) + 1):
						var key := Vector2i(x, z)
						if not into.has(key):
							into[key] = []
						(into[key] as Array).append(t)
	scene.free()


## Oberste Fläche an dieser Stelle: [Art, Höhe]
func _top(grid: Dictionary, p: Vector2) -> Array:
	var best := ["", -100.0]
	for t: Array in grid.get(Vector2i((p / 2.0).floor()), []):
		if float(t[4]) > float(best[1]) and Geometry2D.point_is_inside_triangle(p, t[0], t[1], t[2]):
			best = [t[3], t[4]]
	return best


func _places() -> void:
	print("Wo Halme stehen")
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var keys := Halme.index.keys()
	var wrong := {}
	var n := 0
	var lawn := 0
	var pits := 0
	var in_house := 0
	var off := 0.0
	var path := 0
	var picture: Image = (load("res://assets/wiese/karte.png") as Texture2D).get_image()
	for i in 260:
		var k: Vector2i = keys[rng.randi() % keys.size()]
		var d := Halme.build(k, 32.0)
		var b: PackedFloat32Array = d[0]
		for j in range(0, int(d[1]), 11):
			var p := Vector2(k.x * Halme.TILE + b[j * Halme.STRIDE + 3], k.y * Halme.TILE + b[j * Halme.STRIDE + 11])
			var y := b[j * Halme.STRIDE + 7]
			var top := _top(ground, p)
			n += 1
			if top[0] == "lawn":
				lawn += 1
				off = maxf(off, absf(float(top[1]) - y))
			elif absf(y - 0.165) < 0.004 and top[0] in ["sidewalk", "plaza", "slabs", "setts", "cobbles"]:
				pits += 1                             # Baumscheibe im Pflaster (darüber liegt die Erde)
			else:
				wrong[top[0]] = int(wrong.get(top[0], 0)) + 1
			if not _top(houses, p)[0].is_empty():
				in_house += 1
			var c := picture.get_pixel(clampi(int((p.x + 660.0) * 2.0), 0, picture.get_width() - 1), clampi(int((p.y + 440.0) * 2.0), 0, picture.get_height() - 1))
			path += 1 if c.a > 0.9 else 0
	ok(n > 5000, "%d Büschel nachgemessen: %d im Rasen, %d in Baumscheiben" % [n, lawn, pits])
	ok(wrong.is_empty(), "keiner auf Fahrbahn, Gehweg, Bordstein oder Gleis %s" % ("" if wrong.is_empty() else str(wrong)))
	ok(in_house == 0, "keiner in einem Haus (%d)" % in_house)
	ok(path <= n / 500, "keiner mitten auf einem Parkweg (%d)" % path)
	ok(off < 0.02, "alle sitzen auf dem Boden (höchstens %.3f m daneben)" % off)


func _settle(grass: Halme) -> void:
	for i in 4000:
		await process_frame
		if not grass.busy():
			return


func _stream(cam: Camera3D) -> void:
	print("Aufwand")
	var grass := Halme.new()
	grass.name = "Halme"
	root.add_child(grass)
	for place: String in PLACES:
		cam.global_position = PLACES[place]
		await process_frame
		await _settle(grass)
		var tiles := 0
		for c in grass.get_children():
			tiles += 1 if (c as Node3D).visible else 0
		ok(grass.drawn > 50 and grass.triangles < TRIANGLES_MAX and tiles < 90, "%s: %d von %d Büscheln, %d Dreiecke, %d Zeichenaufrufe" % [place, grass.drawn, grass.tufts, grass.triangles, tiles])
	# Aufploppen: Der Rang wächst stufenlos. Beim Zeigen einer Kachel stehen am Rand der Reichweite noch keine Halme.
	var reach := float(WieseBalance.LEVELS[2]["range"])
	ok(Halme.share(reach, reach) == 0.0 and Halme.share(reach * 0.93, reach) < 0.03, "am Rand der Reichweite steht noch nichts, kurz davor fast nichts")
	var jump := 0.0
	for i in 270:
		jump = maxf(jump, Halme.share(i * 0.1, reach) - Halme.share((i + 1) * 0.1, reach))
	ok(jump < 0.02, "je 10 cm Weg kommt höchstens %.1f %% der Büschel dazu" % (jump * 100.0))
	# Gehen: Kacheln rechtzeitig fertig
	cam.global_position = PLACES["Park am Ubierring"]
	await _settle(grass)
	var late := 0.0
	for i in 240:
		cam.global_position += Vector3(0.1, 0, 0)
		await process_frame
		for k: Vector2i in grass._cells:
			if int(grass._cells[k]["task"]) >= 0:
				late = maxf(late, Halme.share(Halme._distance(k, Vector2(cam.global_position.x, cam.global_position.z)), reach))
	ok(late < 0.2, "beim Rennen (6 m/s) fehlen einer neuen Kachel höchstens %.0f %% ihrer Halme" % (late * 100.0))
	var t := Time.get_ticks_usec()
	for i in 300:
		grass.update(cam.global_position)
	t = Time.get_ticks_usec() - t
	ok(t / 300.0 < 1000.0, "Verwalten je Bild %.2f ms" % (t / 300000.0))
	t = Time.get_ticks_usec()
	Halme.build(Vector2i(56, -4), 32.0)
	print("         eine Kachel rechnen (im Hintergrund): %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	cam.global_position.y = 40.0
	await process_frame
	await process_frame
	ok(not grass.visible, "vom Dach aus stehen keine Halme")
	cam.global_position = PLACES["Park am Ubierring"]


func _force(grass: Halme, at: Vector3) -> float:
	var step := Halme.PRESS_SIZE / Halme.PRESS_CELLS
	var c := grass._press.get_pixel(posmod(floori(at.x / step), Halme.PRESS_CELLS), posmod(floori(at.z / step), Halme.PRESS_CELLS))
	var f := fposmod(c.r, 1.0)
	return f * exp(-maxf(grass.clock - c.g, 0.0) / (3.0 + 42.0 * f * f))       # wie halm.gdshader


class Lying:
	extends Node3D
	var state := 4
	var skeleton: Skeleton3D


func _pressing(cam: Camera3D) -> void:
	print("Tritte")
	var grass := root.get_node("Halme") as Halme
	await _settle(grass)
	for i in 30:
		await process_frame
	var at := PLACES["Park am Ubierring"] * Vector3(1, 0, 1) + Vector3(2, 0.16, 0)
	ok(_force(grass, at) < 0.01, "vorher unberührt")
	grass.press(at, WieseBalance.FOOT[1], Vector3.RIGHT, WieseBalance.FOOT[0])
	grass.press(at + Vector3(0, 0, 3), WieseBalance.TYRE[1], Vector3.RIGHT, WieseBalance.TYRE[0])
	ok(_force(grass, at) > 0.5 and _force(grass, at + Vector3(1.5, 0, 0)) < 0.01, "ein Schritt drückt nur dort, wo er hintritt")
	grass.press(at + Vector3(0, 2.0, 1), 0.2, Vector3.RIGHT)
	ok(_force(grass, at + Vector3(0, 0, 1)) < 0.01, "wer darüber hinwegspringt, drückt nichts")
	grass.clock += 20.0
	ok(_force(grass, at) < 0.25 and _force(grass, at + Vector3(0, 0, 3)) > 0.45, "nach 20 s steht das Gras wieder, die Reifenspur liegt noch")
	grass.clock += 160.0
	ok(_force(grass, at + Vector3(0, 0, 3)) < 0.05, "nach drei Minuten ist auch sie weg")
	grass.press(at, 0.2, Vector3.RIGHT)
	for i in 60:
		cam.global_position += Vector3(0.6, 0, 0)
		grass._follow(cam.global_position)
	ok(_force(grass, at) < 0.01 and _force(grass, at + Vector3(32, 0, 0)) < 0.01, "wer weggeht, findet dort keine alten Tritte wieder")
	cam.global_position = PLACES["Park am Ubierring"]
	await process_frame
	var person: Node = (load("res://assets/characters/people/person_0.glb") as PackedScene).instantiate() if ResourceLoader.exists("res://assets/characters/people/person_0.glb") else null
	var body := Lying.new()
	body.add_to_group("pedestrians")
	if person != null:
		body.add_child(person)
		body.skeleton = person.find_children("*", "Skeleton3D", true, false)[0]
	else:
		body.skeleton = Skeleton3D.new()
		for b: String in Halme.BONES:
			body.skeleton.add_bone(b)
		body.add_child(body.skeleton)
	root.add_child(body)
	body.global_position = at + Vector3(0, 0, -3)
	grass._follow(cam.global_position)
	grass._walkers(cam.global_position)
	ok(_force(grass, body.global_position) > 0.6, "unter Liegenden liegt das Gras")
	body.queue_free()


## Parkbänke (tools/park_benches.py): auf dem Rasen, nicht in Baum, Haus oder Möbel, und die Welt kennt das Modell.
func _benches() -> void:
	print("Parkbänke")
	var list: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/park_benches.json"))["props"]
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/placement.json"))
	var furn := (load("res://assets/props/furniture.glb") as PackedScene).instantiate()
	var off := []
	var hit := []
	for b: Dictionary in list:
		var at := Vector2(float(b["x"]), -float(b["y"]))
		var front := Vector2(cos(float(b["yaw"])), -sin(float(b["yaw"])))
		var side := Vector2(-front.y, front.x)
		for foot: Vector2 in [at + side * 0.96 + front * 0.26, at - side * 0.96 + front * 0.26, at + side * 0.96 - front * 0.4, at - side * 0.96 - front * 0.4]:
			var top := _top(ground, foot)
			if top[0] != "lawn" or absf(float(top[1]) - float(b["h"]) - 0.012) > 0.03 or _top(houses, foot)[0] != "":
				off.append("%.0f,%.0f %s %.2f" % [at.x, at.y, top[0], top[1]])
		for t: Dictionary in world["trees"]:
			if at.distance_to(Vector2(float(t["x"]), -float(t["y"]))) < 0.75:
				hit.append(at)
		for p: Dictionary in world["props"]:
			if at.distance_to(Vector2(float(p["x"]), -float(p["y"]))) < 0.8:
				hit.append(at)
	ok(list.size() > 40 and off.is_empty(), "%d Bänke stehen mit allen Beinen auf dem Rasen (daneben: %s)" % [list.size(), str(off)])
	ok(hit.is_empty(), "keine Bank steckt in einem Baum oder Möbel (%s)" % str(hit))
	ok(furn.get_node_or_null("bench_grid") != null and furn.get_node_or_null("bench_grid_red") != null, "beide Modelle sind in furniture.glb")
	furn.free()


## Mülleimer (tools/litter_bins.py): der grüne auf dem Rasen, der silberne auf dem Gehweg, keiner im Haus, Baum, Auto oder Möbel.
func _bins() -> void:
	print("Mülleimer")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/litter_bins.json"))
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/placement.json"))
	var benches: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/park_benches.json"))["props"]
	var off := []
	var hit := []
	var green := 0
	for b: Dictionary in data["props"]:
		var at := Vector2(float(b["x"]), -float(b["y"]))
		var park: bool = b["model"] == "litter_park"
		green += 1 if park else 0
		for k in 4:
			var foot := at + Vector2.from_angle(k * PI / 2 + 0.03) * (0.3 if park else 0.2)
			var top := _top(ground, foot)
			if (top[0] == "lawn") != park or float(top[1]) < 0.12 or float(top[1]) > 0.2 or _top(houses, foot)[0] != "":
				off.append("%.1f,%.1f %s %.2f" % [at.x, at.y, top[0], top[1]])
		for t: Dictionary in world["trees"]:
			if at.distance_to(Vector2(float(t["x"]), -float(t["y"]))) < 0.5:
				hit.append(at)
		for p: Dictionary in world["props"] + benches:
			if p["model"] != "litter" and at.distance_to(Vector2(float(p["x"]), -float(p["y"]))) < 0.5:
				hit.append(at)
	var known := {}
	for p: Dictionary in world["props"]:
		if p["model"] == "litter":
			known[Vector2(p["x"], p["y"])] = true
	var stale := (data["weg"] as Array).filter(func(e: Array) -> bool: return not known.has(Vector2(e[0], e[1])))
	ok(off.is_empty(), "%d Eimer stehen auf dem richtigen Boden, %d davon grün auf Rasen (falsch: %s)" % [data["props"].size(), green, str(off)])
	ok(hit.is_empty(), "kein Eimer steckt in Baum, Bank oder Möbel (%s)" % str(hit))
	ok(stale.is_empty(), "die Liste passt zum Weltbau (%d veraltete Einträge, dann tools/litter_bins.py neu laufen lassen)" % stale.size())


func _switching() -> void:
	print("Stufen und Schalter")
	ok(WieseBalance.LEVELS.has(2) and WieseBalance.LEVELS.has(1) and not WieseBalance.LEVELS.has(0), "Halme auf hoch und mittel, auf niedrig keine")
	ok(float(WieseBalance.LEVELS[1]["range"]) < float(WieseBalance.LEVELS[2]["range"]), "mittel reicht weniger weit")
	var old := Node3D.new()
	root.add_child(old)
	Wiese.keep_old(old)
	var gone := Node3D.new()
	Wiese.keep_old(gone)
	gone.free()
	Wiese.switch(false)
	var grass := root.get_node("Halme") as Halme
	grass.update(PLACES["Kreisel"])
	ok(old.visible and not grass.visible and Mats.ground("lawn").shader == Mats.shader("ground"), "alte Grafik: alter Rasen, alte Büschel, keine Halme")
	Wiese.switch(true)
	grass.update(PLACES["Kreisel"])
	ok(not old.visible and grass.visible and Mats.ground("lawn").shader == Mats.shader("wiese"), "neue Grafik: neuer Rasen mit Halmen")
