class_name StreamCells
extends Node
## Laden nach Bedarf für die feste Welt (Auftrag 55, Strang `stream`): Die Karte ist in Zellen (`StreamBalance.CELL`, 64 m)
## geteilt. Jede Zelle kennt ihre Anzeigeteile (MultiMeshes, Schilder, Lichtscheine) und ihre statischen Kollisionsformen
## (Häuser, Möbel, Baumstämme, geparkte Autos). Weit vom Betrachter (Kamera, also auch im Auto oder auf dem Rad) wird eine Zelle
## unsichtbar (`visible = false`) bzw. ihre Formen werden abgeschaltet; nahe Zellen gehen wieder an. Dazwischen liegt eine Hysterese,
## und es schalten je Bild nur wenige Zellen um (`VIS_PER_FRAME`, `COL_PER_FRAME`). Die Zelle des Betrachters und ihre Nachbarn
## sind immer an. Springt der Betrachter weit (Testmenü, Tod, Festnahme, Ladentür, Laden eines Spielstands), gilt der neue Stand
## sofort (`flush`), damit nie ein Spieler vor einer ungeladenen Zelle steht.
## Seit Auftrag 56 (große Karte) entstehen die Anzeigeteile einer Zelle erst, wenn der Betrachter zum ersten Mal in ihre Nähe kommt
## (`add_lazy`: ein kleiner Auftrag je Teil, höchstens `LAZY_BUDGET_MS` je Bild): Das Laden kostet so nicht mehr als bei der kleinen Karte.
## Boden, Fahrbahn, Rand und alles, worauf Verkehr und Passanten überall auf der Karte laufen, ist nie Teil davon.
## Sichtweiten je Weltteil (`visibility_range_end` mit Überblenden) stehen in `StreamBalance` und werden beim Bauen gesetzt.

## Zählwerte für F3 (PerfMonitor) und die Prüfungen.
static var stats := {"cells": 0, "vis_on": 0, "col_on": 0, "shapes": 0, "shapes_on": 0, "lamps": 0, "lamps_on": 0,
		"toggles": 0, "queue": 0, "lazy": 0, "flushes": 0, "enabled": false}

var enabled := true:
	set(v):
		enabled = v
		if not v:
			_plan_all_on()
			flush(true)
var lazy_left := 0                       # Aufträge, die noch niemand gebraucht hat (Teile ferner Zellen)
var lights: StreamLights                 # liefert die Nacht (kürzere Sicht) und die Zahl brennender Lichter
var cells := {}                          # Vector2i -> {"vis": Array, "shapes": Array, "muted": Array, "vis_muted": Array, "vis_on": bool, "col_on": bool, "want_vis": bool, "want_col": bool, "x0", "z0", "x1", "z1"}
var viewpoint := Vector3.ZERO
var focus_key := Vector2i(1 << 20, 1 << 20)
var toggles := 0                         # Umschaltungen seit dem Start (Anzeige und Kollision)
var flushes := 0
var _dirty_vis: Array = []
var _dirty_col: Array = []
var _tick := 0.0
var _stats_t := 0.0
var _have_view := false
var _prev_frame_view := Vector3.ZERO     # Betrachter im Bild davor (Sprungerkennung)


func _init() -> void:
	name = "Streaming"
	add_to_group("stream_cells")
	process_priority = -100              # vor allem anderen: ein Sprung (Versetzen) wird im selben Bild bedient


func _ready() -> void:
	# Testmenü (godot/docs/testmenue.md): Streaming schalten und weit weg versetzen. Der Autoload wird erst zur Laufzeit gesucht,
	# damit die Prüfskripte, die nur die Welt bauen, dieses Skript auch ohne Autoloads übersetzen können.
	var ev := get_node_or_null("/root/Events")
	if ev != null and ev.has_method("on"):
		ev.call("on", "cheats_collect", _on_cheats_collect)


func _on_cheats_collect(d: Dictionary) -> void:
	d["add"].call("Leistung", "Streaming an/aus (jetzt %s)" % ("an" if enabled else "aus"), func() -> String:
		set_streaming(not enabled)
		return "Streaming %s: Zellen, Lichter, Knochenformen" % ("an" if enabled else "aus"))
	d["place"].call("Weit weg: Bottmühle", Vector3(196.0, 0.6, -112.0))
	d["place"].call("Weit weg: Lutherkirche", Vector3(-455.0, 0.6, 235.0))


## Streaming für Welt, Lichter und Passanten zusammen schalten (Testmenü, Prüfungen).
func set_streaming(on: bool) -> void:
	enabled = on
	if lights != null:
		lights.enabled = on
	get_tree().call_group("stream_actors", "set_enabled", on)


static func key_of(p: Vector3, size: float = StreamBalance.CELL) -> Vector2i:
	return Vector2i(floori(p.x / size), floori(p.z / size))


func _cell(key: Vector2i) -> Dictionary:
	if not cells.has(key):
		var s := StreamBalance.CELL
		cells[key] = {"vis": [], "shapes": [], "muted": [], "vis_muted": [], "lazy": [], "lazy_col": [], "vis_on": true, "col_on": true, "want_vis": true, "want_col": true,
				"x0": key.x * s, "z0": key.y * s, "x1": (key.x + 1) * s, "z1": (key.y + 1) * s}
	return cells[key]


## Ein Anzeigeteil gehört zur Zelle, in der `pos` liegt.
## `half`: halbe Kantenlänge des Gebiets, das die Instanzen des Teils ungefähr abdecken (nur für die Schätzung in `tools/census.gd`:
## Ohne Bildschirm kennt die Engine die Box eines MultiMesh nicht).
func add_visual(node: Node3D, pos: Vector3, half: float = -1.0) -> void:
	var h := half if half > 0.0 else StreamBalance.CELL * 0.5
	var mid := pos if half > 0.0 else Vector3((floorf(pos.x / StreamBalance.CELL) + 0.5) * StreamBalance.CELL, pos.y, (floorf(pos.z / StreamBalance.CELL) + 0.5) * StreamBalance.CELL)
	node.set_meta("stream_box", AABB(mid - Vector3(h, 12.0, h), Vector3(2.0 * h, 24.0, 2.0 * h)))
	(_cell(key_of(pos))["vis"] as Array).append(node)


## Ein Anzeigeteil, das erst entsteht, wenn seine Zelle gebraucht wird (Auftrag 56): `build` legt die Knoten an und meldet sie mit
## `add_visual` in derselben Zelle. Ohne Streaming entstehen alle sofort.
func add_lazy(pos: Vector3, build: Callable) -> void:
	(_cell(key_of(pos))["lazy"] as Array).append(build)
	lazy_left += 1


## Baut wartende Teile einer Zelle, bis `deadline` (Mikrosekunden der Uhr) erreicht ist. true: nichts mehr offen.
func _build_lazy(c: Dictionary, deadline: int) -> bool:
	var list: Array = c["lazy"]
	while not list.is_empty():
		(list.pop_back() as Callable).call()
		lazy_left -= 1
		if Time.get_ticks_usec() >= deadline:
			return list.is_empty()
	return true


## Feste Formen, die erst entstehen, wenn ihre Zelle Kollision braucht (Auftrag 56, Leistung: Häuser und Stämme der ganzen Karte zu
## bauen kostete eine halbe Sekunde beim Laden und 6 000 Knoten). `build` legt sie an und meldet sie mit `add_shape` in derselben Zelle.
func add_lazy_shapes(pos: Vector3, build: Callable) -> void:
	(_cell(key_of(pos))["lazy_col"] as Array).append(build)


## Macht die Zellen im Umkreis `reach` um `at` sofort fest, auch fern vom Betrachter (`CarSpot`: Steht dort ein Haus?). Der nächste Durchgang
## schaltet ferne Zellen von selbst wieder ab.
func ensure_solid(at: Vector3, reach: float) -> void:
	var a := key_of(at - Vector3(reach, 0.0, reach))
	var b := key_of(at + Vector3(reach, 0.0, reach))
	for x in range(a.x, b.x + 1):
		for z in range(a.y, b.y + 1):
			var c: Dictionary = cells.get(Vector2i(x, z), {})
			if c.is_empty():
				continue
			_build_lazy_shapes(c)
			if not c["col_on"]:
				_set_col(c, true)


func _build_lazy_shapes(c: Dictionary) -> void:
	var list: Array = c["lazy_col"]
	c["lazy_col"] = []
	for b: Callable in list:
		b.call()


## Ein Anzeigeteil gehört zur Zelle der Mitte seiner Box (Weltkoordinaten).
func add_visual_aabb(node: Node3D, box: AABB) -> void:
	add_visual(node, box.get_center())
	node.set_meta("stream_box", box)


## Eine statische Kollisionsform gehört zur Zelle, in der `pos` liegt.
func add_shape(cs: CollisionShape3D, pos: Vector3) -> void:
	(_cell(key_of(pos))["shapes"] as Array).append(cs)


## Fester Körper für die Formen der Zelle, in der `pos` liegt (Kind von `parent`). Viele kleine Körper statt eines großen: Eine Form
## an- oder abzuschalten rechnet den ganzen Körper neu; bei einem Körper mit 5 000 Häusern hing das erste Bild sekundenlang (Auftrag 56).
static func cell_body(parent: Node3D, pos: Vector3) -> StaticBody3D:
	var key := key_of(pos)
	var id := "Zelle_%d_%d" % [key.x, key.y]
	var body := parent.get_node_or_null(id) as StaticBody3D
	if body == null:
		body = StaticBody3D.new()
		body.name = id
		body.collision_layer = 1
		body.collision_mask = 0
		parent.add_child(body)
	return body


## Verteilt die Formen eines Körpers (noch nicht im Baum) auf Körper je Zelle und meldet sie an. Gibt den Behälter mit demselben Namen
## zurück; `body` wird freigegeben. Bei konvexen Stücken zählt die Mitte der Punkte.
func split_body(body: StaticBody3D) -> Node3D:
	var holder := Node3D.new()
	holder.name = body.name
	var list := body.get_children()
	list.reverse()                       # von hinten: dann kostet das Herausnehmen nichts
	for c in list:
		var cs := c as CollisionShape3D
		if cs == null or cs.shape == null:
			continue
		var pos := cs.position
		var cv := cs.shape as ConvexPolygonShape3D
		if cv != null and cv.points.size() > 0:
			var sum := Vector3.ZERO
			for pt in cv.points:
				sum += pt
			pos += sum / float(cv.points.size())
		body.remove_child(cs)
		cell_body(holder, pos).add_child(cs)
		add_shape(cs, pos)
	body.free()
	return holder


## Lage in der Welt, auch wenn die Welt noch nicht im Baum hängt (Prüfskripte bauen sie allein, `global_transform` meldet dort Fehler).
static func world_xform(n: Node3D) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p is Node3D and not (p as Node3D).top_level:
		t = (p as Node3D).transform * t
		p = p.get_parent()
	return t


func cell_count() -> int:
	return cells.size()


func _process(delta: float) -> void:
	if not enabled:
		_update_stats(delta)          # F3 soll "Streaming aus" und alle Zellen als an zeigen, nicht den letzten Stand
		return
	var p := _view()
	var jumped := _have_view and p.distance_to(_prev_frame_view) > StreamBalance.TELEPORT_DIST
	_prev_frame_view = p
	_tick -= delta
	if _tick <= 0.0 or jumped or not _have_view or p.distance_squared_to(viewpoint) > StreamBalance.REPLAN_DIST * StreamBalance.REPLAN_DIST:
		_tick = StreamBalance.TICK
		viewpoint = p
		_plan(p)
		if jumped or not _have_view:
			flush()
		_have_view = true
	_apply(StreamBalance.VIS_PER_FRAME, StreamBalance.COL_PER_FRAME)
	_update_stats(delta)


func _view() -> Vector3:
	return find_view(self, viewpoint)


## Wo der Betrachter ist: die aktive Kamera (auch im Auto, auf dem Rad), sonst der Spieler, sonst der letzte bekannte Punkt.
static func find_view(n: Node, fallback: Vector3) -> Vector3:
	if not n.is_inside_tree():
		return fallback
	var cam := n.get_viewport().get_camera_3d()
	if cam != null:
		return cam.global_position
	var pl := n.get_tree().get_first_node_in_group("player") as Node3D
	if pl != null:
		return pl.global_position
	return fallback


## Wie `find_view`, aber steht der Betrachter weit außerhalb der Karte (Innenraum eines Ladens bei x=3000), bleibt es beim letzten Punkt in
## der Welt (Auftrag 55, Teil B): Passanten und Fahrzeuge schalten dann nichts um, und beim Hinaustreten ist alles schon richtig. Die Zellen der
## Welt (`find_view`) schalten im Innenraum wie in Teil A alles ab.
static func find_world_view(n: Node, fallback: Vector3) -> Vector3:
	var p := find_view(n, fallback)
	if absf(p.x) > ActorBalance.VIEW_LIMIT or absf(p.z) > ActorBalance.VIEW_LIMIT:
		return fallback
	return p


func _night() -> float:
	return lights.night if lights != null else 0.0


## Setzt `want_vis`/`want_col` aller Zellen nach Abstand und Hysterese und füllt die Warteschlangen (nahe zuerst).
func _plan(p: Vector3) -> void:
	focus_key = key_of(p)
	var vis_r := StreamBalance.VIS_RADIUS * lerpf(1.0, StreamBalance.VIS_RADIUS_NIGHT, _night())
	var col_r := StreamBalance.COL_RADIUS + StreamBalance.COL_MARGIN
	_dirty_vis.clear()
	_dirty_col.clear()
	for key in cells:
		var c: Dictionary = cells[key]
		var d := _dist(c, p)
		var forced := absi(key.x - focus_key.x) <= StreamBalance.FORCE_RING and absi(key.y - focus_key.y) <= StreamBalance.FORCE_RING
		var vr := vis_r + (StreamBalance.VIS_HYSTERESIS if c["vis_on"] else 0.0)
		c["want_vis"] = forced or d <= vr
		if c["want_vis"] != c["vis_on"] or (c["want_vis"] and not (c["lazy"] as Array).is_empty()):
			_dirty_vis.append([d, key])
		var cr := col_r + (StreamBalance.COL_HYSTERESIS if c["col_on"] else 0.0)
		c["want_col"] = forced or d <= cr or not StreamBalance.COLLISION_STREAMING
		if c["want_col"] != c["col_on"] or (c["want_col"] and not (c["lazy_col"] as Array).is_empty()):
			_dirty_col.append([d, key])
	_dirty_vis.sort_custom(func(a, b): return a[0] < b[0])
	_dirty_col.sort_custom(func(a, b): return a[0] < b[0])


func _plan_all_on() -> void:
	_dirty_vis.clear()
	_dirty_col.clear()
	for key in cells:
		var c: Dictionary = cells[key]
		c["want_vis"] = true
		c["want_col"] = true
		if not c["vis_on"] or not (c["lazy"] as Array).is_empty():
			_dirty_vis.append([0.0, key])
		if not c["col_on"] or not (c["lazy_col"] as Array).is_empty():
			_dirty_col.append([0.0, key])


func _dist(c: Dictionary, p: Vector3) -> float:
	var dx := maxf(maxf(float(c["x0"]) - p.x, 0.0), p.x - float(c["x1"]))
	var dz := maxf(maxf(float(c["z0"]) - p.z, 0.0), p.z - float(c["z1"]))
	return sqrt(dx * dx + dz * dz)


## Setzt die Warteschlangen sofort um (Sprung des Betrachters, Prüfskripte).
## Neue Teile entstehen dabei nur bis `LAZY_NOW` um den Betrachter sofort, der Rest in den nächsten Bildern; `all`: wirklich alles.
func flush(all: bool = false) -> void:
	flushes += 1
	_apply(1 << 20, 1 << 20, INF if all else StreamBalance.LAZY_NOW)


func _apply(vis_budget: int, col_budget: int, now_radius: float = -1.0) -> void:
	var deadline := Time.get_ticks_usec() + int(StreamBalance.LAZY_BUDGET_MS * 1000.0)
	var later: Array = []
	# Nahe zuerst einschalten, ferne ausschalten: die Reihenfolge der Warteschlange (nach Abstand) gilt für beides
	var i := 0
	while i < _dirty_vis.size() and vis_budget > 0:
		var key: Vector2i = _dirty_vis[i][1]
		var c: Dictionary = cells[key]
		if c["want_vis"] and not (c["lazy"] as Array).is_empty():
			var now: bool = float(_dirty_vis[i][0]) <= now_radius
			if (not now and Time.get_ticks_usec() >= deadline) or not _build_lazy(c, (1 << 62) if now else deadline):
				later.append(_dirty_vis[i])
		if c["vis_on"] != c["want_vis"]:
			_set_vis(c, c["want_vis"])
			vis_budget -= 1
		i += 1
	if i > 0:
		_dirty_vis = later + _dirty_vis.slice(i)
	i = 0
	while i < _dirty_col.size() and col_budget > 0:
		var key: Vector2i = _dirty_col[i][1]
		var c: Dictionary = cells[key]
		if c["want_col"] and not (c["lazy_col"] as Array).is_empty():
			_build_lazy_shapes(c)
			if c["col_on"]:
				col_budget -= 1
		if c["col_on"] != c["want_col"]:
			_set_col(c, c["want_col"])
			col_budget -= 1
		i += 1
	if i > 0:
		_dirty_col = _dirty_col.slice(i)


func _set_vis(c: Dictionary, on: bool) -> void:
	c["vis_on"] = on
	toggles += 1
	var muted: Array = c["vis_muted"]
	if on:
		# Nur was der Streamer selbst versteckt hat, wird wieder gezeigt (ein Teil, das ein anderes System versteckt hat, bleibt weg).
		for n in muted:
			if is_instance_valid(n):
				(n as Node3D).visible = true
		muted.clear()
		return
	var live: Array = []
	for n in c["vis"]:
		if is_instance_valid(n):
			var nd := n as Node3D
			if nd.visible:
				nd.visible = false
				muted.append(nd)
			live.append(n)
	c["vis"] = live


func _set_col(c: Dictionary, on: bool) -> void:
	c["col_on"] = on
	toggles += 1
	var muted: Array = c["muted"]
	if on:
		# Nur was der Streamer selbst abgeschaltet hat, geht wieder an: eine Form, die ein anderes System bewusst abgeschaltet hat
		# (genommenes Fahrrad, entferntes Möbel), kommt nicht als unsichtbare Wand zurück.
		for s in muted:
			if is_instance_valid(s):
				(s as CollisionShape3D).disabled = false
		muted.clear()
		return
	var live: Array = []
	for s in c["shapes"]:
		if is_instance_valid(s):
			var cs := s as CollisionShape3D
			if not cs.disabled:
				cs.disabled = true
				muted.append(cs)
			live.append(s)
	c["shapes"] = live


## Zählwerte neu, höchstens alle `TICK` Sekunden (sie gehen über alle Zellen und Lichter).
func _update_stats(delta: float) -> void:
	_stats_t -= delta
	if _stats_t > 0.0:
		return
	_stats_t = StreamBalance.TICK
	_count_stats()


func _count_stats() -> void:
	var v := 0
	var k := 0
	var sh := 0
	var sh_on := 0
	for key in cells:
		var c: Dictionary = cells[key]
		if c["vis_on"]:
			v += 1
		if c["col_on"]:
			k += 1
			sh_on += (c["shapes"] as Array).size()
		sh += (c["shapes"] as Array).size()
	stats["cells"] = cells.size()
	stats["vis_on"] = v
	stats["col_on"] = k
	stats["shapes"] = sh
	stats["shapes_on"] = sh_on
	stats["toggles"] = toggles
	stats["queue"] = _dirty_vis.size() + _dirty_col.size()
	stats["lazy"] = lazy_left
	stats["flushes"] = flushes
	stats["enabled"] = enabled
	if lights != null:
		stats["lamps"] = lights.lamps.size()
		stats["lamps_on"] = lights.active_count()


## Prüfhilfe: eine Zählung ohne auf `_process` zu warten (Anzahl Anzeigeteile an/aus, Formen an/aus).
func census() -> Dictionary:
	var r := {"vis_nodes_on": 0, "vis_nodes_off": 0, "shapes_on": 0, "shapes_off": 0}
	for key in cells:
		var c: Dictionary = cells[key]
		for n in c["vis"]:
			if is_instance_valid(n):
				r["vis_nodes_on" if (n as Node3D).visible else "vis_nodes_off"] += 1
		r["vis_nodes_off"] += (c["lazy"] as Array).size()      # noch nicht gebaut zählt als aus
		for s in c["shapes"]:
			if is_instance_valid(s):
				r["shapes_off" if (s as CollisionShape3D).disabled else "shapes_on"] += 1
	return r
