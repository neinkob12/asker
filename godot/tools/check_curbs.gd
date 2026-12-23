extends SceneTree
## Prüft die Bordsteine aus einzelnen Steinen (Auftrag 66): Datei passt zur Kante im Boden, Netze ohne Fehler, nie eine Lücke zwischen Steinen und
## einfacher Kante, Schalter und Grafikstufen, Aufwand. Lädt nur den Boden, nicht das ganze Spiel (rund 20 s).
##   godot --headless --path godot --script res://tools/check_curbs.gd

const PLACES := {"Insel mit drei Pollern": Vector3(-386.8, 1.7, 221.6), "Poller an der Ecke": Vector3(-232.0, 1.7, 295.0), "Chlodwigplatz": Vector3(0, 1.7, 0),
	"Rheinufer": Vector3(620.0, 1.7, 60.0)}

var failures := 0
var checks := 0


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
	print("Ohne Datei")
	ok(not CurbStones.read("res://data/gibtsnicht.bin") and CurbStones.index.is_empty(), "fehlt die Datei, bleibt die einfache Kante")
	if not CurbStones.read():
		print("\n%d Prüfungen, %d Fehler. Die Steine selbst sind NICHT geprüft: data/curbs.bin fehlt (python3 godot/tools/curbs.py)" % [checks, failures])
		quit(1 if failures > 0 else 0)
		return
	var wall := _walls()
	_data(wall)
	_meshes()
	await _stream(cam)
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)


## Senkrechte Bordsteinwände aus ground.glb: Raster 0,5 m -> true, dazu ihre Länge.
func _walls() -> Dictionary:
	var out := {"grid": {}, "len": 0.0, "odd": 0.0}
	var scene := (load("res://assets/world/ground.glb") as PackedScene).instantiate()
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			var tag: String = (m.resource_name if m != null else "") + " " + mi.mesh.surface_get_name(s) + " " + String(mi.name)
			if not tag.contains("curb"):
				continue
			var arr := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
			for k in range(0, idx.size(), 3):
				var p: Array[Vector3] = [v[idx[k]], v[idx[k + 1]], v[idx[k + 2]]]
				var n := (p[1] - p[0]).cross(p[2] - p[0])
				if n.length() < 1e-7 or absf(n.normalized().y) > 0.2:
					continue
				var lo := minf(minf(p[0].y, p[1].y), p[2].y)
				var hi := maxf(maxf(p[0].y, p[1].y), p[2].y)
				if lo > 0.01:                             # Rand einer Wiese auf dem Gehweg, kein Bordstein an der Fahrbahn
					continue
				for e in 3:
					var a: Vector3 = p[e]
					var b: Vector3 = p[(e + 1) % 3]
					if absf(a.y - b.y) > 0.005 or a.y < 0.05:
						continue
					var d := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
					out["len"] += d
					if absf(hi - 0.14) > 0.003 and absf(hi - 0.21) > 0.003:
						out["odd"] += d
					for q in int(d / 0.25) + 2:
						var at := a.lerp(b, minf(1.0, q * 0.25 / maxf(d, 0.001)))
						out["grid"][Vector2i(floori(at.x * 2.0), floori(at.z * 2.0))] = true
	scene.free()
	return out


func _data(wall: Dictionary) -> void:
	print("Daten")
	ok(float(wall["odd"]) < 1.0, "die Kante an der Fahrbahn ist überall 0,14 m hoch, an Wiesen 0,21 m (%.1f m anders)" % wall["odd"])
	var n := 0
	var total := 0.0
	var off := 0
	var long := 0.0
	var short := INF
	for k: Vector2i in CurbStones.index:
		var e: Array = CurbStones.index[k]
		n += int(e[1])
		var mid := (Vector2(k) + Vector2(0.5, 0.5)) * CurbStones.cell_size
		for i in int(e[1]):
			var o := CurbStones.first + (int(e[0]) + i) * 16
			var a := mid + Vector2(CurbStones.data.decode_s16(o), CurbStones.data.decode_s16(o + 2)) / 500.0
			var b := mid + Vector2(CurbStones.data.decode_s16(o + 4), CurbStones.data.decode_s16(o + 6)) / 500.0
			var d := a.distance_to(b)
			total += d
			long = maxf(long, d)
			short = minf(short, d)
			var m := (a + b) * 0.5
			var hit := false
			for x in [-1, 0, 1]:
				for z in [-1, 0, 1]:
					hit = hit or (wall["grid"] as Dictionary).has(Vector2i(floori(m.x * 2.0) + x, floori(m.y * 2.0) + z))
			off += 0 if hit else 1
	ok(n > 1000, "%d Steine in %d Zellen, %.1f km" % [n, CurbStones.index.size(), total / 1000.0])
	ok(off == 0, "jeder Stein sitzt an einer Bordsteinwand des Bodens (%d daneben)" % off)
	ok(total > float(wall["len"]) * 0.93 and total < float(wall["len"]) * 1.07, "die ganze Kante hat Steine (%.1f von %.1f km)" % [total / 1000.0, float(wall["len"]) / 1000.0])
	ok(long < 1.8 and short > 0.05, "Längen %.2f bis %.2f m" % [short, long])


func _meshes() -> void:
	print("Netze")
	var bad := 0
	var high := -INF
	var most := 0
	var tris := 0
	var slow := 0.0
	var cells := 0
	var worst := Vector2i.ZERO
	for k: Vector2i in CurbStones.index:
		if hash(k) % 6 != 0:
			continue
		cells += 1
		var t := Time.get_ticks_usec()
		var a := CurbStones.build(k)
		slow = maxf(slow, (Time.get_ticks_usec() - t) / 1000.0)
		var c := (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		tris += c
		if c > most:
			most = c
			worst = k
		var at: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var info: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
		for i in at.size():
			if not at[i].is_finite() or at[i].y < -0.05 or at[i].y > 0.35:
				bad += 1
			if info[i].x > 0.0:                           # Stein; Halme und Laub (unter 0) dürfen darüber hinausragen
				high = maxf(high, at[i].y)
		for v: Vector3 in a[Mesh.ARRAY_NORMAL]:
			if not v.is_finite() or absf(v.length() - 1.0) > 0.05:
				bad += 1
	ok(bad == 0, "%d Zellen ohne kaputte Punkte oder Normalen" % cells)
	ok(high < 0.23, "kein Stein höher als 23 cm (%.3f m): die Kollision bleibt die einfache Kante" % high)
	ok(most < 45000, "Dreiecke je Zelle im Mittel %d, höchstens %d (%s)" % [tris / maxi(cells, 1), most, worst])
	ok(slow < 400.0, "längste Zelle rechnet %.0f ms, in einem eigenen Faden" % slow)


func _stream(cam: Camera3D) -> void:
	print("Nachladen")
	GrafikProbe.on = true
	var node := CurbStones.new()
	root.add_child(node)
	var reach := node.wanted_range()
	ok(reach > 30.0, "Umkreis %.0f m" % reach)
	for name_: String in PLACES:
		cam.global_position = PLACES[name_]
		var t0 := Time.get_ticks_msec()
		var gap := 0
		while Time.get_ticks_msec() - t0 < 8000:
			await process_frame
			gap += _gaps(node, Vector2(cam.global_position.x, cam.global_position.z))
			if node.near_r >= reach - 0.01:
				break
		ok(node.near_r >= reach - 0.01, "%s: Steine da nach %d ms (Umkreis %.0f m, %d Steine geladen)" % [name_, Time.get_ticks_msec() - t0, node.near_r, node.stones_shown])
		ok(gap == 0, "%s: die einfache Kante geht erst, wenn die Steine stehen" % name_)
	var gap2 := 0
	for i in 200:                                  # mit 90 km/h über die Karte
		cam.global_position = Vector3(-300.0 + i * 0.42 * 3.0, 1.7, 250.0 - i * 0.6)
		await process_frame
		gap2 += _gaps(node, Vector2(cam.global_position.x, cam.global_position.z))
	ok(gap2 == 0, "auch in schneller Fahrt keine Lücke")
	cam.global_position = Vector3(0, 120, 0)
	await process_frame
	await process_frame
	ok(node.near_r == 0.0 and not node.visible, "von oben nur die einfache Kante")
	cam.global_position = PLACES["Chlodwigplatz"]
	GrafikProbe.on = false
	await process_frame
	await process_frame
	ok(node.near_r == 0.0, "alte Grafik: nur die einfache Kante")
	GrafikProbe.on = true
	node.free()


## Zellen im Umkreis `near_r`, deren Steine noch fehlen: dort wäre ein Loch.
func _gaps(node: CurbStones, p: Vector2) -> int:
	var n := 0
	if node.near_r <= 0.0:
		return 0
	for k: Vector2i in CurbStones.index:
		if node._distance(k, p) < node.near_r - 0.01 and (not node._cells.has(k) or node._cells[k]["node"] == null):
			n += 1
	return n
