class_name ShopFront
extends Node
## Die Läden von außen: Rollgitter, solange ein Laden zu hat, Auslage vor der Tür, solange er offen ist (beides aus der Ladenfront,
## `ShopFronts.part`, für alle Läden der Karte), dazu an betretbaren Läden das Schild „Geschlossen“ und abends das Eingangslicht.
## Gebaut wird nur in der Nähe des Spielers (`FRONT_PART_RANGE`), höchstens `FRONT_PART_STEPS` Teile je Bild und höchstens
## `FRONT_LIGHT_MAX` Lichter gleichzeitig. Nachgesehen wird alle `FRONT_TICK` Sekunden, nicht jedes Bild.

var system: Node
var game: Node
var fronts: ShopFronts = null            # Geometrie der Straße (baut WorldBuilder); null ohne die Datei
var lights_on := 0                       # Anzahl der Eingangslichter, die gerade leuchten (Prüfskript)
var shutters_up := 0                     # Anzahl der sichtbaren Rollgitter
var mover: Node = null                   # Auftrag 69 (`hausleben`): bewegt Rollgitter und Auslagen, statt sie umzuschalten; `want` und `born`
var _t := 0.0
var _list: Array = []                    # je Front: {key, pos, kind_def, nodes: {"gate", "goods"}}
var _todo: Array = []                    # noch zu bauende Teile [Eintrag, was]


func setup(sys: Node, g: Node) -> void:
	system = sys
	game = g
	fronts = get_tree().get_first_node_in_group(ShopFronts.GROUP) as ShopFronts
	if fronts == null:
		return
	var defs := {}
	for s in ShopKinds.shops():
		defs[String(s["id"])] = ShopKinds.def_of(s)
	for it in fronts.items:
		if defs.has(String(it["shop"])):
			_list.append({"key": String(it["key"]), "pos": Vector3(float(it["x"]), 0.0, float(it["z"])), "kind_def": defs[String(it["shop"])], "nodes": {},
					"inner": it.get("inner") is Dictionary, "shop": String(it["shop"])})


func _process(delta: float) -> void:
	if not (ShopBalance.CLOSING_ENABLED or ShopBalance.FRONT_LIGHTS_ENABLED) or game == null or game.player == null:
		return
	for i in mini(ShopBalance.FRONT_PART_STEPS, _todo.size()):
		_build_part(_todo.pop_front())
	_t -= delta
	if _t > 0.0:
		return
	_t = ShopBalance.FRONT_TICK
	update_all()


## Alles sofort nachziehen (Prüfskripte, Bilder).
func finish() -> void:
	while not _todo.is_empty():
		_build_part(_todo.pop_front())


func update_all() -> void:
	if system.call("current_shop") != null and not system.call("in_house"):
		return                           # drinnen bleibt draußen alles, wie es war
	var at: Vector3 = game.player.global_position
	_parts(at)
	var hour := float(game.day_night.hour)
	var near: Array = []
	for p in system.call("all_shops"):
		var pl: ShopPlace = p
		var d := pl.global_position.distance_to(at)
		if d > ShopBalance.FRONT_PART_RANGE:
			_hide(pl)
			continue
		near.append([d, pl])
	near.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var lights := 0
	for e in near:
		var pl: ShopPlace = e[1]
		var open := bool(system.call("open_now", pl))
		_closed_sign(pl, not open and ShopBalance.CLOSING_ENABLED)
		var want_light := open and ShopBalance.FRONT_LIGHTS_ENABLED and lights < ShopBalance.FRONT_LIGHT_MAX and _evening(hour)
		if want_light:
			lights += 1
		_light(pl, want_light)
	lights_on = lights


## Rollgitter und Auslagen der Läden in der Nähe.
func _parts(at: Vector3) -> void:
	shutters_up = 0
	_todo.clear()
	for e in _list:
		var nodes: Dictionary = e["nodes"]
		var d := Vector2((e["pos"] as Vector3).x - at.x, (e["pos"] as Vector3).z - at.z).length()
		if e["inner"]:
			_inner(e, d)
		if d > ShopBalance.FRONT_PART_RANGE:
			if e["inner"]:
				continue
			if d > ShopBalance.FRONT_PART_RANGE + 15.0 and not nodes.is_empty():
				for n in nodes.values():
					if n != null:
						(n as Node).queue_free()
				nodes.clear()
			continue
		var closed: bool = ShopBalance.CLOSING_ENABLED and not bool(system.call("open_def", e["kind_def"]))
		shutters_up += int(closed)
		for what in ["gate", "goods"]:
			var want: bool = closed == (what == "gate")
			if mover != null:
				want = mover.want(e, what, want)
			if nodes.has(what):
				if nodes[what] != null:
					_show(nodes[what], want)
			elif want:
				_todo.append([e, what, d])
	_todo.sort_custom(func(a: Array, b: Array) -> bool: return float(a[2]) < float(b[2]))


## Gemalte Auslage, Tür und Rückwand eines Ladens, dessen Raum im Haus steht: zu sehen, solange der Raum fehlt (Auftrag 62). Sie gehört
## zur Ladenfront, deshalb kommt und geht sie mit deren naher Stufe, nicht erst mit den Auslagen.
func _inner(e: Dictionary, d: float) -> void:
	var nodes: Dictionary = e["nodes"]
	var want := d < ShopBalance.FRONT_INNER_RANGE and not bool(system.call("room_ready", e["shop"]))
	if nodes.get("inner") != null:
		_show(nodes["inner"], want)
	elif want:
		_todo.append([e, "inner", d * 0.1])


## Der Raum dieses Ladens ist da oder weg: seine gemalte Auslage sofort nachziehen.
func show_inner(shop: String, on: bool) -> void:
	for e in _list:
		if e["shop"] == shop and e["inner"] and (e["nodes"] as Dictionary).get("inner") != null:
			_show(e["nodes"]["inner"], on)


func _build_part(job: Array) -> void:
	var e: Dictionary = job[0]
	var node := fronts.part(e["key"], job[1])
	e["nodes"][job[1]] = node            # auch null merken: Der Laden hat so etwas nicht
	if node != null:
		fronts.add_child(node)
		if mover != null:
			mover.born(e, job[1], node)
		if job[1] == "inner" and bool(system.call("room_ready", e["shop"])):
			_show(node, false)


## Ein ausgeblendetes Teil hat auch keine Kollision.
func _show(node: MeshInstance3D, on: bool) -> void:
	if node.visible == on:
		return
	node.visible = on
	node.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


## Rollgitter bzw. Auslage eines Ladens (`key` = Kennung des Ladens), null, wenn gerade nicht gebaut (Prüfskripte).
func part_of(key: String, what: String) -> MeshInstance3D:
	for e in _list:
		if e["key"] == key:
			return e["nodes"].get(what)
	return null


static func _evening(hour: float) -> bool:
	return hour >= ShopBalance.FRONT_LIGHT_FROM or hour < ShopBalance.FRONT_LIGHT_TO


func _hide(pl: ShopPlace) -> void:
	if pl.closed_label != null:
		pl.closed_label.visible = false
	if pl.front_light != null:
		pl.front_light.visible = false


## Kleine Schrift auf Augenhöhe vor dem Gitter: wann der Laden wieder öffnet.
func _closed_sign(pl: ShopPlace, closed: bool) -> void:
	if not closed:
		if pl.closed_label != null:
			pl.closed_label.visible = false
		return
	if pl.closed_label == null:
		var lab := Label3D.new()
		lab.name = "Schild"
		lab.font_size = 56
		lab.pixel_size = 0.0018
		lab.modulate = Color(1.0, 0.95, 0.8)
		lab.outline_size = 14
		lab.outline_modulate = Color(0.05, 0.05, 0.06)
		lab.double_sided = false
		lab.visibility_range_end = 14.0
		lab.position = Vector3(0.0, 0.35, 0.06)
		pl.add_child(lab)
		pl.closed_label = lab
	pl.closed_label.visible = true
	var txt := String(system.call("closed_text_of", pl)).replace(", ", "\n")
	if pl.closed_label.text != txt:
		pl.closed_label.text = txt


func _light(pl: ShopPlace, on: bool) -> void:
	if not on:
		if pl.front_light != null:
			pl.front_light.visible = false
		return
	if pl.front_light == null:
		var l := OmniLight3D.new()
		l.name = "Eingangslicht"
		l.light_color = Color(String(pl.data["sign"]["bg"])).lerp(Color(1.0, 0.86, 0.62), 0.6)
		l.light_energy = ShopBalance.FRONT_LIGHT_ENERGY
		l.omni_range = ShopBalance.FRONT_LIGHT_RANGE
		l.shadow_enabled = false
		pl.add_child(l)
		l.position = Vector3(0.0, 1.15, 0.9)
		pl.front_light = l
	pl.front_light.visible = true
