class_name Navigator
extends RefCounted
## Der Weg auf der Karte (Auftrag 56, Strang hud): führt entlang der Straßen zum gesetzten Wegpunkt oder, ohne Wegpunkt, zum Marker der
## laufenden Mission. Gerechnet wird höchstens einmal je Sekunde und nur nach Bewegung; dazwischen schrumpft die Linie mit.
## Andere Teile setzen einen Wegpunkt mit `Events.send("waypoint_set", {"pos": Vector3, "label": …})`, `waypoint_clear` nimmt ihn weg.

const REACHED := 9.0                   # so nah gilt der Wegpunkt als erreicht
const STRAY := 16.0                    # weiter neben der Linie: neu rechnen

var sys: Node
var markers: Markers
var net: MapNet
var waypoint: Variant = null           # Vector2 (Welt x, z) oder null
var line := PackedVector2Array()
var kind := ""                         # "waypoint", "mission" oder ""
var distance := 0.0
var computed := 0                      # wie oft gerechnet wurde (Messung)
var _full := PackedVector2Array()
var _target := Vector2.INF
var _car := false
var _t := 0.0


func setup(system: Node, m: Markers) -> void:
	sys = system
	markers = m
	net = MapNet.shared()
	Events.on("waypoint_set", _on_set)
	Events.on("waypoint_clear", _on_clear)


func detach() -> void:
	Events.off("waypoint_set", _on_set)
	Events.off("waypoint_clear", _on_clear)


func _on_set(d: Dictionary) -> void:
	var p: Variant = d.get("pos")
	if p is Vector3:
		set_waypoint(Vector2((p as Vector3).x, (p as Vector3).z))
	elif p is Vector2:
		set_waypoint(p)


func _on_clear(_d: Dictionary) -> void:
	clear_waypoint()


func set_waypoint(p: Vector2) -> void:
	waypoint = p
	_t = 0.0
	markers.add({"id": "waypoint", "pos": Vector3(p.x, 0.0, p.y), "label": "Wegpunkt", "kind": "waypoint"})


func clear_waypoint() -> void:
	waypoint = null
	_t = 0.0
	markers.remove("waypoint")


func color() -> Color:
	return UiStyle.ROUTE if kind == "waypoint" else UiStyle.MISSION


func _goal(me: Vector2) -> Dictionary:
	if waypoint != null:
		return {"kind": "waypoint", "pos": waypoint}
	if not sys.runner.is_active():
		return {}
	var best := {}
	var best_d := INF
	for m in markers.all():
		if m["kind"] == "mission":
			var p := Vector2((m["pos"] as Vector3).x, (m["pos"] as Vector3).z)
			if p.distance_to(me) < best_d:
				best_d = p.distance_to(me)
				best = {"kind": "mission", "pos": p}
	return best


func tick(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.25
	var pp: Vector3 = sys.player_pos()
	var me := Vector2(pp.x, pp.z)
	if waypoint != null and me.distance_to(waypoint) < REACHED:
		clear_waypoint()
	var goal := _goal(me)
	if goal.is_empty():
		kind = ""
		line = PackedVector2Array()
		_full = line
		_target = Vector2.INF
		distance = 0.0
		return
	kind = goal["kind"]
	var to: Vector2 = goal["pos"]
	var car: bool = sys.player_mode() == "car"
	var cut := MapNet.trim(_full, me) if _full.size() > 1 else {"line": PackedVector2Array(), "off": INF}
	if to.distance_to(_target) > 6.0 or car != _car or float(cut["off"]) > STRAY:
		_full = net.route(me, to, car)
		_target = to
		_car = car
		computed += 1
		cut = MapNet.trim(_full, me) if _full.size() > 1 else {"line": PackedVector2Array(), "off": 0.0}
	line = cut["line"]
	distance = MapNet.length_of(line) if line.size() > 1 else me.distance_to(to)
