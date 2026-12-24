class_name StaffReserve
extends "res://scripts/wanted/figure_reserve.gd"
## Vorrat der Leute im Dienst (Müllmänner, Zusteller, Bauarbeiter, Ordnungsamt). Wie `figure_reserve.gd`, nur mit eigener Kleidung aus
## `BetriebBalance.STAFF`: Der Körper ist fest gewürfelt, die Sachen kommen aus den Daten.


var _out := {}                           # Art -> wer gerade arbeitet: kommt zurück, also nicht nachbauen
var want_seed := 0                       # diese Figur soll es sein, falls sie im Vorrat steht


static func look_of(kind: String, seed_value: int) -> Dictionary:
	var d: Dictionary = BetriebBalance.STAFF[kind]
	if d.get("any", false):                              # Anwohner: gekleidet wie jeder andere auf der Straße
		return PersonLook.roll(seed_value, "civil")
	var look := PersonLook.roll(seed_value, "worker")
	var cols: Dictionary = look["colors"]
	var hats: Array = d["hats"]
	look["top"] = d["top"]
	look["bottom"] = d["bottom"]
	look["layer"] = d["layer"]
	look["hat"] = hats[seed_value % hats.size()]
	look["grime"] = d["grime"]
	cols["top"] = d["top_c"]
	cols["top2"] = (d["top_c"] as Color).darkened(0.25)
	cols["bottom"] = d["bottom_c"]
	cols["bottom2"] = (d["bottom_c"] as Color).darkened(0.3)
	if d.has("layer_c"):
		cols["layer"] = d["layer_c"]
	cols["hat"] = d["hat_c"]
	cols["hat2"] = (d["hat_c"] as Color).darkened(0.4)
	return look


## Eine Kraft an `pos`. Beim ersten Mal wird die Art angemeldet, ihr Vorrat füllt sich danach in Ruhe.
func staff(kind: String, pos: Vector3) -> Pedestrian:
	ready_kind(kind)
	if want_seed != 0:
		var list: Array = kinds[kind]["stock"]
		for i in list.size():
			if is_instance_valid(list[i]) and int((list[i] as Pedestrian).look.get("seed", 0)) == want_seed:
				list.push_front(list.pop_at(i))
				break
	var o := take(kind, pos)
	(_out.get_or_add(kind, []) as Array).append(o)
	return o


## So viele sind im Dienst und wohlauf.
func _busy(kind: String) -> int:
	var list: Array = _out.get(kind, [])
	for i in range(list.size() - 1, -1, -1):
		var o: Variant = list[i]
		if not is_instance_valid(o) or (o as Node).is_queued_for_deletion() or (o as Pedestrian).dead or not (o as Node).has_meta("reserve") or (kinds[kind]["stock"] as Array).has(o):
			list.remove_at(i)
	return list.size()


## Wer als Nächstes drankommt (Samen der Figur), 0 = niemand fertig. Damit sitzt schon im Wagen, wer später aussteigt.
func peek_seed(kind: String) -> int:
	ready_kind(kind)
	for o: Variant in kinds[kind]["stock"]:
		if is_instance_valid(o):
			return int((o as Pedestrian).look.get("seed", 0))
	return 0


func ready_kind(kind: String) -> void:
	if not kinds.has(kind):
		kinds[kind] = {"parent": self, "target": int(BetriebBalance.STAFF[kind]["stock"]), "outfit": "worker", "seed": 52000 + kind.hash() % 9000, "serial": 0,
				"on_demand": 0, "dress": func(_o: Pedestrian) -> void: pass, "stock": []}


## Der ganze Vorrat auf der Ladeseite: Im Spiel kostete jede Figur ein Bild mit 5 ms, und das gleich in den ersten zehn Sekunden.
func fill_all() -> void:
	for kind: String in BetriebBalance.STAFF:
		ready_kind(kind)
		while stock(kind) < int(kinds[kind]["target"]):
			_park(_build(kind, _next_seed(kind)))


## Ist jemand fertig? Dann kostet `staff` fast nichts.
func has_ready(kind: String, count: int) -> bool:
	ready_kind(kind)
	return stock(kind) >= count


func _build(kind: String, seed_value: int) -> Pedestrian:
	var o := Pedestrian.new()
	o.name = "%s%d" % [kind.capitalize(), seed_value]
	add_child(o)
	o.setup(seed_value, {"look": look_of(kind, seed_value)}, "civil")
	o.curious = false
	o.set_meta("reserve", kind)
	built += 1
	return o


func _process(_delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_fill()
	get_parent().last["staff"] = float(Time.get_ticks_usec() - t0)


func _fill() -> void:
	_step += 1
	if _step < WantedBalance.RESERVE_STEP_FRAMES:
		return
	_step = 0
	if _job.is_empty():
		for kind: String in kinds:
			if stock(kind) + _busy(kind) < int(kinds[kind]["target"]):
				_job = {"kind": kind, "seed": _next_seed(kind), "stage": 0}
				break
		return
	var kind := String(_job["kind"])
	var stage := int(_job["stage"])
	if stage < 3:
		PersonModel.prepare(look_of(kind, int(_job["seed"])), stage)
		_job["stage"] = stage + 1
		return
	_park(_build(kind, int(_job["seed"])))
	_job = {}
