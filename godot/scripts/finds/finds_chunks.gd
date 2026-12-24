class_name FindsChunks
extends Node3D
## Zellen des Kleinlebens (Auftrag 56): Je Zelle werden alle Dinge zu höchstens drei Netzen zusammengefügt (Großes mit Schatten,
## Kleinkram, Auflagen), das sind höchstens drei Draw Calls je Zelle statt einer je Ding-Art. Geplant und gerechnet wird im
## Hintergrund (`WorkerThreadPool`), der Hauptthread lädt nur das fertige Netz hoch, höchstens eine Zelle je Bild. Zellen
## außerhalb von `FREE_RADIUS` werden freigegeben. Der `StreamCells` der Welt kennt nur feste Teile (keine Abmeldung), deshalb
## verwaltet sich dieses Netz selbst.
## Dinge, die sich bewegen sollen (`REACTIVE`), kennt die Zelle einzeln: `hide_item` faltet ihre Ecken zusammen, `move_item`
## schreibt sie an neuer Stelle zurück, ohne das Netz neu zu bauen.

signal cell_ready(cell: Vector2i)
signal cell_freed(cell: Vector2i)

const B := preload("res://scripts/finds/finds_balance.gd")
const M := preload("res://scripts/finds/finds_models.gd")
const REACTIVE := {"sack_black0": "sack", "sack_black1": "sack", "sack_blue": "sack", "sack_yellow0": "sack", "sack_yellow1": "sack", "sack_small": "sack",
		"carton": "carton", "carton_open": "carton", "pizza_shut": "light",
		"can0_stand": "can", "can1_stand": "can", "can2_stand": "can", "can3_stand": "can", "can0_lie": "can", "can1_lie": "can", "can2_lie": "can", "can3_lie": "can",
		"cup_stand": "can", "cup_lie": "can", "bottle_brown_stand": "bottle", "bottle_green_stand": "bottle", "bottle_brown_lie": "bottle", "bottle_green_lie": "bottle",
		"bottle_pet": "bottle", "news_ball": "can"}

## Feste Dinge und welcher Anteil ihrer Hülle zählt
const SOLID := {"container_blue": Vector3.ONE, "container_black": Vector3.ONE, "container_green": Vector3.ONE, "container_full0": Vector3(1, 0.8, 0.9), "container_full1": Vector3(1, 0.65, 0.8),
		"bin_shut0": Vector3.ONE, "bin_shut1": Vector3.ONE, "bin_shut2": Vector3.ONE, "bin_full0": Vector3(1, 0.85, 0.9), "bin_full1": Vector3(1, 0.85, 0.9),
		"bin_full2": Vector3(1, 0.7, 0.75), "switchbox": Vector3.ONE,
		"moped": Vector3(0.95, 0.9, 0.6), "chairs_red": Vector3(0.95, 1, 0.9), "parasol_shut": Vector3(0.3, 1, 0.3), "barrier": Vector3(1, 1, 0.4),
		"sofa": Vector3(1, 0.9, 1), "mattress": Vector3(1, 1, 0.8), "shelf": Vector3(0.9, 1, 0.8), "cart": Vector3(0.9, 1, 0.9), "chalkboard": Vector3(0.9, 1, 0.7),
		"bike_black": Vector3(0.9, 0.95, 0.35), "bike_blue": Vector3(0.9, 0.95, 0.35), "bike_green": Vector3(0.9, 0.95, 0.35), "bike_ochre": Vector3(0.9, 0.95, 0.35),
		"bike_rent": Vector3(0.9, 0.95, 0.35), "escooter": Vector3(0.95, 0.95, 0.4)}
## Abgestellte Zweiräder (Auftrag 63): `ObstaclesSystem` macht daraus fahrbare Räder und lässt sie vor einem Auto umfallen. Art und Lack.
const TWO := {"bike_black": ["bike", Color(0.15, 0.157, 0.172), "korb"], "bike_blue": ["bike", Color(0.21, 0.345, 0.47), "sport"], "bike_green": ["bike", Color(0.28, 0.385, 0.26), "weide"],
		"bike_ochre": ["bike", Color(0.77, 0.57, 0.2), "sport"], "bike_rent": ["bike", Color(0.91, 0.91, 0.9), "miet"], "escooter": ["scooter", Color(0, 0, 0, 0)], "moped": ["moped", Color(0, 0, 0, 0)]}
## Was ein Auto wegschiebt oder umwirft; der Schaltkasten ist angeschraubt
const KNOCK := {"container_blue": "container", "container_black": "container", "container_green": "container", "container_full0": "container", "container_full1": "container",
		"bin_shut0": "bin", "bin_shut1": "bin", "bin_shut2": "bin", "bin_full0": "bin", "bin_full1": "bin", "bin_full2": "bin", "barrier": "barrier", "sofa": "sofa",
		"mattress": "mattress", "shelf": "shelf", "cart": "cart", "chairs_red": "chairs", "chalkboard": "board", "parasol_shut": "parasol"}
## Ebene der festen Dinge am Straßenrand (zusätzlich zu 32): Fahrräder des Spielers sehen sie, Dosen und Säcke (nur 32) nicht
const STREET_LAYER := 128

var plan: FindsPlan
var _beat := 0
var _hungry := true
var staged: Array = []                   # Netze, die noch eingesetzt werden: [Zelle, Schicht, Daten, Knoten der Zelle]
var cells := {}                          # Vector2i -> {day, nodes, items, loot, movable, verts}
var pending := {}                        # Vector2i -> {task, out}
var day := 0
var weekday := 0
var ridden := {}                         # Kennungen der Räder, die heute jemand genommen oder umgefahren hat (Auftrag 63, steht im Spielstand)
var moved := {}                          # "tag:x:z:i" -> Transform3D (heute verschoben) oder null (gerade ein Körper bzw. weg)
var view := Vector3.ZERO
var stats := {"cells": 0, "items": 0, "tris": 0, "built": 0, "upload_us": 0, "upload_max_us": 0}


func update(at: Vector3) -> void:
	view = at
	if plan == null or at.length() > B.MAP_LIMIT:
		return
	if staged.is_empty():
		_collect_done()
	else:
		_stage()
	_beat += 1
	if not _hungry and _beat % 6 != 0:
		return                              # alles da: nur jedes sechste Bild nachsehen
	var want := _missing()
	_hungry = not want.is_empty()
	while pending.size() < B.MAX_TASKS and not want.is_empty():
		_start(want.pop_front())
	for c in cells.keys():
		if _dist(c) > B.FREE_RADIUS:
			_free_cell(c)


## Abstand des Betrachters zum Rand der Zelle.
func _dist(c: Vector2i) -> float:
	var dx := maxf(maxf(c.x * B.CELL - view.x, view.x - (c.x + 1) * B.CELL), 0.0)
	var dz := maxf(maxf(c.y * B.CELL - view.z, view.z - (c.y + 1) * B.CELL), 0.0)
	return sqrt(dx * dx + dz * dz)


## Fehlende und veraltete Zellen, die nächste zuerst.
func _missing() -> Array:
	var out: Array = []
	var here := FindsGround.cell_of(view)
	var n := ceili(B.LOAD_RADIUS / B.CELL)
	for x in range(here.x - n, here.x + n + 1):
		for z in range(here.y - n, here.y + n + 1):
			var c := Vector2i(x, z)
			var d := _dist(c)
			if d > B.LOAD_RADIUS or pending.has(c):
				continue
			if not cells.has(c):
				out.append([d, c])
			elif int(cells[c]["day"]) != day and d > B.REFRESH_MIN:
				out.append([d + 1000.0, c])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out.map(func(e: Array) -> Vector2i: return e[1])


func _start(c: Vector2i) -> void:
	var box := {"out": null, "day": day}
	var wd := weekday
	var today := day
	var skip := {}
	for k in moved:
		if String(k).begins_with("%d:%d:%d:" % [day, c.x, c.y]):
			skip[k] = moved[k]
	box["task"] = WorkerThreadPool.add_task(func() -> void: box["out"] = compose(c, today, wd, skip), false, "Kleinleben")
	pending[c] = box


func _collect_done() -> void:
	for c in pending.keys():
		var box: Dictionary = pending[c]
		if not WorkerThreadPool.is_task_completed(box["task"]):
			continue
		PoolWait.done(box["task"])
		pending.erase(c)
		if int(box["day"]) == day:
			_install(c, box["out"], true)
			return                          # höchstens eine Zelle je Bild


## Alles im Umkreis sofort bauen (Start, Sprung, Prüfungen).
func flush(radius := B.LOAD_RADIUS) -> void:
	while not staged.is_empty():
		_stage()
	for c in pending.keys():
		PoolWait.done(pending[c]["task"])
		if int(pending[c]["day"]) == day:
			_install(c, pending[c]["out"])
	pending.clear()
	for c in _missing():
		if _dist(c) <= radius:
			_install(c, compose(c, day, weekday, moved))


# ---------------------------------------------------------------------------------------------------- Netz bauen (Hintergrund)

func compose(c: Vector2i, for_day: int, wd: int, changes: Dictionary) -> Dictionary:
	var res := plan.cell(c, for_day, wd)
	var origin := Vector3(c.x * B.CELL + B.CELL * 0.5, 0.0, c.y * B.CELL + B.CELL * 0.5)
	var back := Transform3D(Basis.IDENTITY, -origin)
	var pos: Array = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	var uv: Array = [PackedVector2Array(), PackedVector2Array(), PackedVector2Array()]
	var col: Array = [PackedColorArray(), PackedColorArray(), PackedColorArray()]
	var movable: Array = []
	var standing: Array = []
	var pasted: Array = []
	var items: Array = res["items"]
	for i in items.size():
		var it: Array = items[i]
		var key: String = it[0]
		var part: Dictionary = M.parts[key]
		var layer := M.layer_of(key)
		var id := "%d:%d:%d:%d" % [for_day, c.x, c.y, i]
		var xf: Transform3D = it[1]
		var gone := false
		if changes.has(id):
			if changes[id] == null:
				gone = true
			else:
				xf = changes[id]
		if REACTIVE.has(key):
			movable.append({"id": id, "key": key, "xf": xf, "layer": layer, "from": (pos[layer] as PackedVector3Array).size(), "gone": gone})
		elif key.begins_with("w_poster"):                # Auftrag 69: lassen sich abreißen (`loses/posters.gd`)
			pasted.append({"id": id, "key": key, "xf": xf, "layer": layer, "from": (pos[layer] as PackedVector3Array).size(), "gone": gone})
		elif SOLID.has(key):
			standing.append({"id": id, "key": key, "xf": xf, "home": it[1], "layer": layer, "from": (pos[layer] as PackedVector3Array).size(), "gone": gone, "shape": null})
		var v: PackedVector3Array = back * xf * (part["pos"] as PackedVector3Array)
		if gone:
			v.fill(Vector3.ZERO)
		pos[layer].append_array(v)
		uv[layer].append_array(part["uv"])
		if layer == M.LAYER_DECAL:
			var tint := PackedColorArray()
			tint.resize(v.size())
			tint.fill(Color(1, 1, 1, it[2]))
			col[layer].append_array(tint)
		else:
			col[layer].append_array(part["col"])
	return {"pos": pos, "uv": uv, "col": col, "movable": movable, "standing": standing, "pasted": pasted, "loot": res["loot"], "items": items, "origin": origin, "day": for_day}


## `slow`: die drei Netze kommen in drei Bildern nacheinander, damit keine Zelle ein Bild lang aufhält.
func _install(c: Vector2i, d: Dictionary, slow := false) -> void:
	var t0 := Time.get_ticks_usec()
	if cells.has(c):
		_free_cell(c)
	var nodes: Array = [null, null, null]
	for layer in 3:
		if (d["pos"][layer] as PackedVector3Array).is_empty():
			continue
		if slow:
			staged.append([c, layer, d, nodes])
		else:
			nodes[layer] = _mesh_node(d, layer)
	var solid := _solid_body(d["standing"], d["origin"])
	if solid != null:
		add_child(solid)
	_place_mopeds(d["standing"])
	cells[c] = {"day": d["day"], "solid": solid, "nodes": nodes, "movable": d["movable"], "standing": d["standing"], "pasted": d["pasted"], "loot": d["loot"], "items": d["items"], "origin": d["origin"]}
	stats["cells"] = cells.size()
	stats["items"] += (d["items"] as Array).size()
	stats["built"] += 1
	var us := Time.get_ticks_usec() - t0
	stats["upload_us"] = us
	stats["upload_max_us"] = maxi(stats["upload_max_us"], us)
	cell_ready.emit(c)


func _stage() -> void:
	var e: Array = staged.pop_front()
	var t0 := Time.get_ticks_usec()
	(e[3] as Array)[e[1]] = _mesh_node(e[2], e[1])
	var us := Time.get_ticks_usec() - t0
	stats["upload_us"] = us
	stats["upload_max_us"] = maxi(stats["upload_max_us"], us)


func _mesh_node(d: Dictionary, layer: int) -> MeshInstance3D:
	var v: PackedVector3Array = d["pos"][layer]
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_TEX_UV] = d["uv"][layer]
	a[Mesh.ARRAY_COLOR] = d["col"][layer]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mesh.surface_set_material(0, M.decal() if layer == M.LAYER_DECAL else M.solid())
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = d["origin"]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if layer == M.LAYER_BIG else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Sichtweite misst Godot ab der Mitte der Zelle: der halben Zellbreite wegen kommt sie obendrauf
	mi.visibility_range_end = [B.VIEW_BIG, B.VIEW_SMALL, B.VIEW_DECAL][layer] + B.CELL * 0.5
	mi.visibility_range_end_margin = B.VIEW_FADE
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	add_child(mi)
	stats["tris"] += floori(v.size() / 3.0)
	return mi


## Was im Weg steht, ist fest: ein Körper je Zelle mit je einem Quader. Ebene 32 hält den Spieler und bewegliche Dinge auf, `STREET_LAYER` das
## Rad des Spielers. Fahrzeuge sehen 32 nicht, deshalb sieht dieser Körper sie (Maske 4): Bei Jolt genügt eine Seite. Leute gehen über
## `WalkBlocks` außen herum.
func _solid_body(standing: Array, origin: Vector3) -> StaticBody3D:
	var body: StaticBody3D = null
	for m in standing:
		if body == null:
			body = StaticBody3D.new()
			body.collision_layer = PhysProps.LAYER | STREET_LAYER
			body.collision_mask = 4
			body.position = origin
		var box: AABB = M.parts[m["key"]]["aabb"]
		var shrink: Vector3 = SOLID[m["key"]]
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		var xf: Transform3D = m["xf"]
		var sc := xf.basis.get_scale()
		sh.size = box.size * shrink * sc
		cs.shape = sh
		cs.disabled = m["gone"]
		cs.transform = Transform3D(xf.basis.orthonormalized(), xf * box.get_center() - origin)
		m["shape"] = cs
		body.add_child(cs)
	return body


## Motorroller sind eigene Netze (`FindsModels.moped_node`), mit derselben Sichtweite wie das Große der Zelle.
func _place_mopeds(standing: Array) -> void:
	for m: Dictionary in standing:
		if m["key"] != "moped" or M.moped_mesh == null:
			continue
		m["color"] = M.moped_color((m["home"] as Transform3D).origin)
		var n := M.moped_node(m["color"])
		n.transform = (m["xf"] as Transform3D) * M.MOPED_TURN
		n.visible = not m["gone"]
		n.visibility_range_end = B.VIEW_BIG + B.CELL * 0.5
		n.visibility_range_end_margin = B.VIEW_FADE
		add_child(n)
		m["node"] = n


func _free_cell(c: Vector2i) -> void:
	staged = staged.filter(func(w: Array) -> bool: return w[0] != c)
	var e: Dictionary = cells[c]
	for n in e["nodes"]:
		if n != null:
			stats["tris"] -= floori(((n as MeshInstance3D).mesh as ArrayMesh).surface_get_array_len(0) / 3.0)
			(n as Node).queue_free()
	if e["solid"] != null:
		(e["solid"] as Node).queue_free()
	for m: Dictionary in e["standing"]:
		if m.has("node"):
			(m["node"] as Node).queue_free()
	stats["items"] -= (e["items"] as Array).size()
	cells.erase(c)
	stats["cells"] = cells.size()
	cell_freed.emit(c)


# ---------------------------------------------------------------------------------------------------- Bewegliches

func _write(c: Vector2i, m: Dictionary, v: PackedVector3Array) -> void:
	var n: MeshInstance3D = cells[c]["nodes"][m["layer"]]
	if n == null:
		return
	# Ecken ohne Normalen liegen als dichte 12-Byte-Folge im Puffer
	(n.mesh as ArrayMesh).surface_update_vertex_region(0, int(m["from"]) * 12, v.to_byte_array())


func hide_item(c: Vector2i, m: Dictionary) -> void:
	m["gone"] = true
	moved[m["id"]] = null
	if m.get("shape") != null:
		(m["shape"] as CollisionShape3D).disabled = true
	if m.has("node"):
		(m["node"] as Node3D).visible = false
	var v := PackedVector3Array()
	v.resize((M.parts[m["key"]]["pos"] as PackedVector3Array).size())
	_write(c, m, v)


## Das Ding liegt jetzt woanders: zurück ins Netz seiner Zelle (falls es sie noch gibt), sonst merkt es sich der Tag.
func move_item(c: Vector2i, id: String, xf: Transform3D) -> void:
	moved[id] = xf
	if not cells.has(c):
		return
	for m in (cells[c]["movable"] as Array) + (cells[c]["standing"] as Array):
		if m["id"] == id:
			m["gone"] = false
			m["xf"] = xf
			if m.has("node"):
				(m["node"] as Node3D).transform = xf * M.MOPED_TURN
				(m["node"] as Node3D).visible = true
			if m.get("shape") != null:
				var cs: CollisionShape3D = m["shape"]
				cs.transform = Transform3D(xf.basis.orthonormalized(), xf * (M.parts[m["key"]]["aabb"] as AABB).get_center() - (cells[c]["origin"] as Vector3))
				cs.disabled = false
			_write(c, m, Transform3D(Basis.IDENTITY, -(cells[c]["origin"] as Vector3)) * xf * (M.parts[m["key"]]["pos"] as PackedVector3Array))
			return


func set_day(new_day: int, new_weekday: int) -> void:
	if new_day == day and new_weekday == weekday:
		return
	day = new_day
	weekday = new_weekday
	moved.clear()
	ridden.clear()


## Alles weg und neu (Neues Spiel, Laden eines Spielstands, Prüfungen).
func rebuild() -> void:
	for c in pending.keys():
		PoolWait.done(pending[c]["task"])
	pending.clear()
	for c in cells.keys():
		_free_cell(c)


func _exit_tree() -> void:
	for c in pending.keys():
		PoolWait.done(pending[c]["task"])
	pending.clear()
