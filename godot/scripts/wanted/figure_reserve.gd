extends Node
## Vorrat fertiger Einsatzkräfte (Auftrag 56, Strang `tempo`). Eine Figur zu bauen (Körper, Animationsbaum, Ragdoll, Pistole) kostet rund
## 12 ms in zwei Bildern, kommt ein Wagen mit zwei Beamten, sah man das als Ruckler. Darum stehen Beamte, Sanitäter und Feuerwehrleute
## fertig im Baum: versteckt, ohne Rechenzeit (`PROCESS_MODE_DISABLED`), ohne Kollision und in keiner Gruppe. `take` stellt eine Figur
## in den Dienst (unter 1 ms), `give` nimmt eine unverletzte zurück. Was fehlt (Gefallene), wird in Ruhe nachgebaut, je Bild höchstens
## ein Schritt (`RESERVE_STEP_FRAMES`). Ist der Vorrat leer, baut `take` sofort, wie vorher.
## Auch Fahrgäste und Straßenmenschen kommen von hier (`register`, `civilian`), werden aber nicht zurückgenommen.
## Zahlen: `WantedBalance` (`*_RESERVE`), Beschreibung: docs/leistung.md, Teil D.

signal returned(figure: Pedestrian)      # eine Figur ist zurück im Vorrat (wer sie noch in einer Liste führt, streicht sie)

const PARK_POS := Vector3(0.0, -60.0, 0.0)

static var built := 0                    # gebaute Figuren insgesamt
static var built_on_demand := 0          # davon mitten im Spiel, weil der Vorrat leer war (Prüfung `check_perf_police`)

var kinds := {}                          # Art -> {parent, target, outfit, seed, serial, on_demand, dress: Callable, stock: Array}
var busy_fn := Callable()                # liefert true, solange gejagt wird: dann nur nachbauen, wenn es knapp wird
var _step := 0
var _job := {}                           # laufender Nachbau: {kind, seed, stage}
var _tour := 0


## Meldet eine Art an und baut ihren Vorrat sofort (beim Laden). `dress` bekommt die Figur nach `setup` (Weste, Schrift, Pistole).
func add_kind(kind: String, parent: Node, target: int, outfit: String, first_seed: int, dress: Callable) -> void:
	kinds[kind] = {"parent": parent, "target": target, "outfit": outfit, "seed": first_seed, "serial": 0, "on_demand": 0, "dress": dress, "stock": []}
	for i in target:
		_park(_build(kind, _next_seed(kind)))


## Für andere Systeme (Fahrgäste, Straßenmenschen): Vorrat an gewöhnlichen Leuten anmelden, am besten in `setup`. `game` ist der Kern.
static func register(game: Node, kind: String, parent: Node, target: int, first_seed: int) -> void:
	var r := _of(game)
	if r != null and not (r.get("kinds") as Dictionary).has(kind):
		r.call("add_kind", kind, parent, target, "civil", first_seed, func(_o: Pedestrian) -> void: pass)


## Eine Figur der Art `kind` an `pos`: aus dem Vorrat, oder (ohne Streife, nicht angemeldet) frisch gebaut mit `seed_value`.
static func civilian(game: Node, kind: String, parent: Node, seed_value: int, pos: Vector3) -> Pedestrian:
	var r := _of(game)
	if r != null and (r.get("kinds") as Dictionary).has(kind):
		return r.call("take", kind, pos)
	var o := Pedestrian.new()
	parent.add_child(o)
	o.setup(seed_value, {}, "civil")
	o.global_position = pos
	return o


static func _of(game: Node) -> Node:
	var patrol: Variant = game.get("patrol") if game != null else null
	return (patrol as Node).get("reserve") if patrol is Node else null


func _next_seed(kind: String) -> int:
	kinds[kind]["serial"] = int(kinds[kind]["serial"]) + 1
	return int(kinds[kind]["seed"]) + int(kinds[kind]["serial"])


func _build(kind: String, seed_value: int) -> Pedestrian:
	var k: Dictionary = kinds[kind]
	var o := Pedestrian.new()
	o.name = "%s%d" % [kind.capitalize(), seed_value]
	(k["parent"] as Node).add_child(o)
	var outfit := String(k["outfit"])
	o.setup(seed_value, {"outfit": outfit}, "officer" if outfit == "officer_team" else ("civil" if outfit.begins_with("crew_") else outfit))
	(k["dress"] as Callable).call(o)
	o.set_meta("reserve", kind)
	built += 1
	return o


func stock(kind: String) -> int:
	return (kinds[kind]["stock"] as Array).size() if kinds.has(kind) else 0


func _park(o: Pedestrian) -> void:
	o.set_detail(0)
	o.stand_still(false)
	o.velocity = Vector3.ZERO
	o.visible = false
	o.global_position = PARK_POS
	o.agent.avoidance_enabled = false
	o.remove_from_group("pedestrians")
	o.process_mode = Node.PROCESS_MODE_DISABLED
	PersonModel.live_count = maxi(PersonModel.live_count - 1, 0)      # zählt nicht gegen den Deckel der Figuren auf der Straße
	(kinds[String(o.get_meta("reserve"))]["stock"] as Array).append(o)


## Eine fertige Figur an `pos`, sichtbar und im Dienst.
func take(kind: String, pos: Vector3) -> Pedestrian:
	var list: Array = kinds[kind]["stock"]
	var o: Pedestrian = null
	while o == null and not list.is_empty():
		var c: Variant = list.pop_front()
		if is_instance_valid(c):
			o = c
	if o == null:
		built_on_demand += 1
		kinds[kind]["on_demand"] = int(kinds[kind]["on_demand"]) + 1
		o = _build(kind, _next_seed(kind))
	else:
		PersonModel.live_count += 1
	o.global_position = pos
	o.process_mode = Node.PROCESS_MODE_INHERIT
	o.agent.avoidance_enabled = true
	o.add_to_group("pedestrians")
	o.visible = true
	o.reset_physics_interpolation()
	_tour += 1
	o.set_meta("tour", _tour)
	return o


## Nimmt eine Figur zurück. Nur wer unverletzt auf den Beinen ist, kommt wieder in den Vorrat; alle anderen werden freigegeben und
## später frisch nachgebaut (keine alten Wunden, keine halben Ragdolls).
func give(o: Pedestrian) -> void:
	if not is_instance_valid(o) or o.is_queued_for_deletion():
		return
	var kind := String(o.get_meta("reserve", ""))
	returned.emit(o)
	if not kinds.has(kind) or stock(kind) >= int(kinds[kind]["target"]) or not _fresh(o):
		o.queue_free()
		return
	for m in ["block", "reported", "ems_done", "line", "line_tries", "line_via"]:
		if o.has_meta(m):
			o.remove_meta(m)
	o.no_aim_left = 0.0
	o.has_safe = false
	for g in o.get_groups():
		if not String(g).begins_with("_"):
			o.remove_from_group(g)
	_park(o)


func _fresh(o: Pedestrian) -> bool:
	return not (o.dead or o.stay_down or o.wounded or o.shot_down or o.knocked_out or o.bleeding or o.crawling) \
			and o.wound_count == 0 and o.limp <= 0.0 and o.health >= float(o.get_meta("full_health", Balance.PED_HEALTH)) - 0.01 \
			and o.state in [Pedestrian.State.STAND, Pedestrian.State.ORDER, Pedestrian.State.PAUSE, Pedestrian.State.AIM, Pedestrian.State.WANDER]


## Nachbau in kleinen Schritten: erst die drei Stufen des Körpers, dann die Figur, dazwischen immer einige Bilder Pause.
func _process(_delta: float) -> void:
	_step += 1
	if _step < WantedBalance.RESERVE_STEP_FRAMES:
		return
	_step = 0
	if _job.is_empty():
		var busy := busy_fn.is_valid() and bool(busy_fn.call())
		for kind in kinds:
			if not is_instance_valid(kinds[kind]["parent"]):
				continue                         # das System dazu gibt es nicht mehr
			var want := int(kinds[kind]["target"])
			if stock(kind) < (mini(want, WantedBalance.RESERVE_LOW) if busy else want):
				_job = {"kind": kind, "seed": _next_seed(kind), "stage": 0}
				break
		return
	var kind := String(_job["kind"])
	if not is_instance_valid(kinds[kind]["parent"]):
		_job = {}
		return
	var stage := int(_job["stage"])
	if stage < 3:
		PersonModel.prepare(PersonLook.roll(int(_job["seed"]), String(kinds[kind]["outfit"])), stage)
		_job["stage"] = stage + 1
		return
	_park(_build(kind, int(_job["seed"])))
	_job = {}
