extends Node
## Gefahr im Bus (Auftrag 67): Wird an Bord geschossen oder jemand getroffen, bremst der Bus zügig, hält auf der Strecke, öffnet die Türen,
## und alle rennen hinaus. Was danach kommt, hängt am Fahrer:
##   lebt     er wartet, bis die Angst vorbei ist (`BUS_ALARM_WAIT`), schließt die Türen und fährt weiter
##   verletzt er hält, steigt selbst aus und flieht: Der Bus bleibt herrenlos stehen
##   tot      der Bus rollt mit Bremsung aus und bleibt stehen
## Einen herrenlosen Bus kann der Spieler übernehmen (`TrafficSystem.take_bus`); tut er es nicht, räumt ihn die Rechnung wie jedes Wrack weg.
## Der Knoten hängt am Körper des Busses (`TrafficBody`) und verbindet nur: gefahren wird in `TrafficSim`, gerannt in `transit_riders.gd`.

var body: Node3D
var danger := Vector3.INF                 # daher kam die letzte Gefahr
var _driver_leaves := false


func setup(b: Node3D) -> void:
	body = b
	name = "Alarm"
	var transit: Node3D = b.transit
	transit.driver_struck.connect(_on_driver_struck)
	if transit.riders != null:
		transit.riders.alarmed.connect(_on_alarmed)
		transit.riders.struck.connect(_on_rider_struck)
		transit.riders.fled.connect(_on_fled)


## Erst im Baum: Der Weg zu `Events` über den Pfad, weil Prüfskripte ohne Autoloads den Verkehr mitladen.
func _enter_tree() -> void:
	var ev := get_node_or_null("/root/Events")
	if ev != null:
		ev.on("crime", _on_crime)
		ev.on("vehicle_shot", _on_vehicle_shot)


func _exit_tree() -> void:
	var ev := get_node_or_null("/root/Events")
	if ev != null:
		ev.off("crime", _on_crime)
		ev.off("vehicle_shot", _on_vehicle_shot)


## Der Fahrer will hinaus, sobald der Bus steht und die Türen offen sind.
func _physics_process(_delta: float) -> void:
	if not _driver_leaves or body.transit == null:
		return
	if not body.transit.has_driver():
		_driver_leaves = false                # inzwischen tot
	elif body.veh.speed < 0.1 and body.transit.door > 0.6:
		_driver_leaves = false
		body.system.bus_driver_leaves(body, danger)


func _on_alarmed() -> void:
	body.system.bus_alarm(body.veh)


func _on_rider_struck(info: Dictionary) -> void:
	danger = info["shooter"]
	body.system.bus_alarm(body.veh)


func _on_driver_struck(info: Dictionary) -> void:
	danger = info["shooter"]
	if bool(info["killed"]):
		body.veh.no_driver = true
	else:
		_driver_leaves = true
	alarm(danger)


## Der Fahrer steigt aus und rennt mit, sobald der Bus steht (Motor brennt).
func flee_driver() -> void:
	_driver_leaves = true


## Alle an Bord erschrecken vor `from`, der Bus hält.
func alarm(from: Vector3) -> void:
	danger = from
	var transit: Node3D = body.transit
	if transit.riders != null:
		transit.riders.scare(clampf(transit.to_lane(from, transit.draw).z, 0.0, float(transit.lay["len"])))
	body.system.bus_alarm(body.veh)


func _on_fled(seed_value: int, pos: Vector3) -> void:
	body.veh.pax_aboard = maxi(0, body.veh.pax_aboard - 1)
	body.system.bus_pax.fled(seed_value, pos, danger if danger != Vector3.INF else body.global_position)


## Ein Schuss, der im Wagen fällt (`crime` der Art shot, shot_loud), oder einer von draußen in den Wagen.
func _on_crime(d: Dictionary) -> void:
	if body.transit == null or not String(d.get("kind", "")).begins_with("shot"):
		return
	var pos: Vector3 = d["pos"]
	if body.transit.distance_to_point(pos) <= 0.0 and absf(pos.y - body.global_position.y) < 3.0:
		alarm(pos)


func _on_vehicle_shot(d: Dictionary) -> void:
	if d.get("node") == body and body.transit != null and bool(d.get("holes", true)):
		alarm(d["pos"])
