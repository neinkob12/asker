extends Node
## Autos brennen und explodieren, wenn man oft genug darauf schießt (Auftrag 56, Strang `autos`; Beschreibung docs/autobrand.md).
##
## Jedes Auto hat einen Motor mit Haltbarkeit, egal ob geparkt, im Verkehr, Streifenwagen, Taxi, Bus oder vom Spieler gefahren.
## Treffer (`vehicle_shot` aus `Shot`), schwere Unfälle (`vehicle_crashed`) und Explosionen daneben (`vehicle_exploded`) nehmen ihm
## etwas weg: heller Rauch → dunkler Rauch (Insassen steigen aus und fliehen) → Flammen → Vorwarnung → Explosion → verkohltes Wrack,
## das nach einer Weile verschwindet. Sobald es brennt, wird aus Kulisse und Verkehr ein echtes `Vehicle` (beim Bus `BurningBus`);
## Brand, Knall und Druckwelle rechnen dort. Andere Systeme sprechen wir nur über Ereignisse, `has_method` und `game.systems` an.

const B := preload("res://scripts/carfire/carfire_balance.gd")
const BurningBus := preload("res://scripts/carfire/burning_bus.gd")

var _warm_skin: ShaderMaterial          # hält den Shader im Speicher
var game: Node
var enabled := B.ENABLED
var cars := {}                     # Instanz-ID -> {node, hp, max, stage, kind, model, smoke, evacuated, by}
var fires: Array = []              # brennende und ausgebrannte Autos (Vehicle, BurningBus): {node, by, since_blast}
var stats := {"hits": 0, "ignited": 0, "exploded": 0, "evacuated": 0, "cleared": 0, "chain": 0}
var _pending: Array = []           # Kettenreaktion: {id, damage, left, by}
var _clock := 0.0
var _tick := 0.0
var _alert: HudAlert
var harm: FireHarm                 # Schaden, brennende Personen, Löschen (Auftrag 66)


func setup(g: Node) -> void:
	game = g
	name = "System_carfire"
	Events.on("vehicle_shot", _on_shot)
	Events.on("vehicle_crashed", _on_crashed)
	Events.on("vehicle_burning", _on_burning)
	Events.on("vehicle_exploded", _on_exploded)
	Events.on("cheats_collect", _on_cheats_collect)
	GameState.new_game_started.connect(clear)
	for m in CarFx.warm_meshes():
		StreamWarmup.add_mesh(m)
	StreamWarmup.add_material(CarFx.char_material())
	StreamWarmup.add_material(CarWreck.material())
	StreamWarmup.add_material(CarFx.haze_material())        # sonst steht das Flimmern beim ersten Brand kurz als schwarze Fläche da
	_warm_skin = CarFx.burn_skin(Vector3.ZERO)
	StreamWarmup.add_material(_warm_skin)
	StreamWarmup.add_material(CarGlass.shard_material())
	StreamWarmup.add_material(CarGlass.pane_material())
	StreamWarmup.add_material(CarWheel.blur_material())
	CarWheel.warm()
	_build_hud()
	harm = FireHarm.new()
	add_child(harm)
	harm.setup(g)


func _exit_tree() -> void:
	Events.off("vehicle_shot", _on_shot)
	Events.off("vehicle_crashed", _on_crashed)
	Events.off("vehicle_burning", _on_burning)
	Events.off("vehicle_exploded", _on_exploded)
	Events.off("cheats_collect", _on_cheats_collect)


# ====================================================================================================== Motorschaden

static func kind_of(node: Node) -> String:
	if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
		return ""
	if node is Vehicle:
		return "own"
	if node.is_in_group("burn_wrecks"):
		return "wreck"
	if node.has_meta("parked_car"):
		return "parked"
	if node.is_in_group("traffic_vehicles"):
		var veh: Variant = node.get("veh")
		if veh == null or String(veh.kind) in ["bike", "scooter", "motorbike"]:
			return ""
		return "bus" if String(veh.kind) == "bus" else "traffic"
	return ""


static func model_of(node: Node, kind: String) -> String:
	match kind:
		"own":
			return (node as Vehicle).model_name
		"parked":
			return String((node.get_meta("parked_car") as Dictionary)["model"])
		"traffic", "bus":
			return String(node.get("veh").model)
	return ""


func _record(node: Node) -> Dictionary:
	var id := node.get_instance_id()
	if cars.has(id):
		return cars[id]
	var kind := kind_of(node)
	if kind == "" or kind == "wreck":
		return {}
	var model := model_of(node, kind)
	var hp: float = B.HEALTH.get(model, B.HEALTH_DEFAULT)
	var rec := {"node": node, "hp": hp, "max": hp, "stage": 0, "kind": kind, "model": model, "smoke": null, "evacuated": false, "by": ""}
	cars[id] = rec
	return rec


## Rest der Haltbarkeit von 1 (heil) bis 0 (brennt); 1 für Autos ohne Eintrag.
func health_of(node: Node) -> float:
	var rec: Dictionary = cars.get(node.get_instance_id(), {})
	return float(rec["hp"]) / float(rec["max"]) if not rec.is_empty() else 1.0


func _on_shot(d: Dictionary) -> void:
	if not enabled:
		return
	var node := d["node"] as Node3D
	var kind := kind_of(node)
	if kind == "":
		return
	d["claimed"] = true
	if kind == "wreck" or not bool(d.get("holes", true)):
		if not bool(d.get("holes", true)) and node is Vehicle:
			d["claimed"] = false             # Schläger und Messer: nur Beulen wie bisher
		return
	stats["hits"] += 1
	var amount: float = float(B.WEAPON.get(String(d.get("weapon", "")), B.WEAPON_DEFAULT)) * float(d.get("scale", 1.0))
	var local := node.to_local(d["pos"])
	amount *= B.FRONT_FACTOR if _in_engine(node, kind, local) else B.BODY_FACTOR
	if node is Vehicle and not (node as Vehicle).has_exploded and not CarFx.glass_shot(node as Vehicle, d["pos"], d["dir"]):      # Glas: Loch statt Beule
		(node as Vehicle).apply_damage(minf(amount * B.DENT_SHARE, maxf(96.0 - (node as Vehicle).damage, 0.0)), local)
	hurt_engine(node, amount, "player")


func _in_engine(node: Node, kind: String, local: Vector3) -> bool:
	if kind == "bus" or node.has_method("become_fire"):
		return local.z > 3.5               # Heckmotor
	var half := 2.2
	if node is Vehicle:
		half = (node as Vehicle).size.z * 0.5
	return local.z < -half * 0.5


## Schaden am Motor. `by`: "player", wenn der Spieler schuld ist (dann ist die Explosion ein Verbrechen).
func hurt_engine(node: Node, amount: float, by := "") -> void:
	if not enabled or amount <= 0.0 or not is_finite(amount):
		return
	if node is Vehicle and ((node as Vehicle).burning or (node as Vehicle).has_exploded):
		return
	var rec := _record(node)
	if rec.is_empty():
		return
	if by != "":
		rec["by"] = by
	rec["hp"] = maxf(float(rec["hp"]) - amount, 0.0)
	_update_stage(rec)


func _update_stage(rec: Dictionary) -> void:
	var share: float = float(rec["hp"]) / float(rec["max"])
	var stage := 3 if share <= 0.0 else (2 if share < B.DARK_BELOW else (1 if share < B.SMOKE_BELOW else 0))
	if stage <= int(rec["stage"]):
		return
	rec["stage"] = stage
	var node := rec["node"] as Node3D
	if node is Vehicle:
		(node as Vehicle).engine_stage = mini(stage, 2)
		if stage == 2 and node == game.get("current_vehicle"):
			game.hud.toast("Der Motor raucht schwarz. Lange macht er das nicht mehr.", "warn")
	elif stage < 3:
		if rec["smoke"] == null:
			rec["smoke"] = CarFx.make_smoke(node, _hood(rec))
		CarFx.smoke_stage(rec["smoke"], stage)
	if stage >= 2:
		_evacuate(rec)
	Events.send("vehicle_engine", {"vehicle": node, "stage": stage, "pos": node.global_position})
	if stage == 3:
		_ignite(rec)


func _hood(rec: Dictionary) -> Vector3:
	if String(rec["model"]) == "bus_solo":
		return Vector3(0, 2.4, 5.6)
	var a: AABB = CarModels.parts(String(rec["model"]))["aabb"]
	return Vector3(0, a.position.y + a.size.y * 0.62, a.position.z + a.size.z * 0.14)


## Fahrer und Fahrgäste steigen aus und rennen vor dem Auto weg (nur im Verkehr; geparkte Autos sind leer).
func _evacuate(rec: Dictionary) -> void:
	var node := rec["node"] as Node
	if bool(rec["evacuated"]) or not String(rec["kind"]) in ["traffic", "bus"]:
		return
	rec["evacuated"] = true
	var traffic: Node = game.systems.get("traffic")
	if traffic != null and traffic.has_method("evacuate"):
		var out: Array = traffic.call("evacuate", node, B.BUS_PASSENGERS if String(rec["kind"]) == "bus" else 1, (node as Node3D).global_position)
		stats["evacuated"] += out.size()


func burning_count() -> int:
	var n := 0
	for f in fires:
		if is_instance_valid(f["node"]) and bool(f["node"].burning) and not bool(f["node"].has_exploded):
			n += 1
	return n


## Aus der Kulisse oder dem Verkehr wird ein echtes Auto, und das brennt.
func _ignite(rec: Dictionary) -> void:
	var node := rec["node"] as Node3D
	var target: Node3D = null
	cars.erase(node.get_instance_id())
	match String(rec["kind"]):
		"own":
			target = node.call("become_fire") if node.has_method("become_fire") else node      # Bus des Spielers (Auftrag 67)
		"parked":
			var gone: Array[RID] = [(node as CollisionObject3D).get_rid()]
			var info: Dictionary = game.world.take_parked(node)
			target = game.spawn_vehicle(info["model"], info["paint"], info["transform"], Vector3.ZERO, gone)
		_:
			var traffic: Node = game.systems.get("traffic")
			if traffic == null or not traffic.has_method("burn_out"):
				return
			var gone: Array[RID] = [(node as CollisionObject3D).get_rid()]
			var info: Dictionary = traffic.call("burn_out", node)
			if info.is_empty():
				return
			if String(rec["kind"]) == "bus":
				var bus := BurningBus.new()
				game.add_child(bus)
				bus.setup(info)
				bus.global_transform = info["transform"]
				target = bus
			else:
				target = game.spawn_vehicle(info["model"], info["paint"], info["transform"], info["velocity"], gone)
				HailBrand.apply_to(target, String(info.get("hail", "")))      # Auftrag 66
	fires.append({"node": target, "by": rec["by"], "blast": -1.0})
	target.call("ignite", true)


# ====================================================================================================== Ereignisse

func _on_crashed(d: Dictionary) -> void:
	var v := d.get("vehicle") as Vehicle
	var impact := float(d.get("impact", 0.0))
	if v == null or impact < B.CRASH_FROM or v.damage >= PhysicsBalance.WRECK_DAMAGE:
		return                                     # ab Totalschaden zündet das Auto selbst (`Vehicle._become_wreck`)
	var front := v.to_local(d["pos"]).z < -v.size.z * 0.2 if not v.has_method("become_fire") else _in_engine(v, "own", v.to_local(d["pos"]))
	hurt_engine(v, (impact - B.CRASH_FROM) * B.CRASH_PER_MS * (1.0 if front else B.CRASH_REAR), "player" if v.driven else "")


func _on_burning(d: Dictionary) -> void:
	var node: Node = d.get("vehicle")
	stats["ignited"] += 1
	var known := false
	for f in fires:
		known = known or f["node"] == node
	if not known and (node is Vehicle or node is BurningBus):          # Totalschaden: das Auto hat sich selbst angezündet
		fires.append({"node": node, "by": "player" if node.get("driven") else "", "blast": -1.0})
	cars.erase(node.get_instance_id())


func _on_exploded(d: Dictionary) -> void:
	var node: Node = d.get("vehicle")
	var pos: Vector3 = d["pos"]
	stats["exploded"] += 1
	var by := ""
	for f in fires:
		if f["node"] == node:
			f["blast"] = _clock
			by = String(f["by"])
	if by == "player":
		Events.send("crime", {"kind": "explosion", "pos": pos, "severity": B.CRIME_SEVERITY})
	# Kettenreaktion: andere Motoren in der Nähe, mit kurzer Verzögerung
	var r := B.CHAIN_RADIUS * float(d.get("scale", 1.0))
	var seen: Array = []
	for group in ["vehicles", "traffic_vehicles"]:
		seen.append_array(get_tree().get_nodes_in_group(group))
	if game.world != null:
		seen.append_array(game.world.parked)
	for n in seen:
		if n == node or not is_instance_valid(n) or not n is Node3D or kind_of(n) in ["", "wreck"]:
			continue
		var dist := (n as Node3D).global_position.distance_to(pos)
		if dist < r:
			_pending.append({"id": (n as Node).get_instance_id(), "damage": B.CHAIN_DAMAGE * (1.0 - dist / r),
					"left": B.CHAIN_DELAY + dist * B.CHAIN_DELAY_PER_M, "by": by})


# ====================================================================================================== Takt

func _physics_process(delta: float) -> void:
	_clock += delta
	var i := 0
	while i < _pending.size():
		var p: Dictionary = _pending[i]
		p["left"] -= delta
		if float(p["left"]) > 0.0:
			i += 1
			continue
		_pending.remove_at(i)
		var node := instance_from_id(int(p["id"])) as Node
		if node == null or not is_instance_valid(node) or not node.is_inside_tree():
			continue
		var amount := float(p["damage"])
		if burning_count() >= B.BURNING_MAX:                      # genug Feuer auf einmal: das nächste fängt an, sobald eines explodiert ist
			var rec := _record(node)
			if not rec.is_empty() and amount >= float(rec["hp"]):
				p["left"] = 0.4
				_pending.append(p)
				continue
		stats["chain"] += 1
		hurt_engine(node, amount, String(p["by"]))
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.2
		_forget_gone()
		_clear_wrecks()
		_update_hud()


func _forget_gone() -> void:
	for id in cars.keys():
		if not is_instance_valid(cars[id]["node"]) or (cars[id]["node"] as Node).is_queued_for_deletion():
			cars.erase(id)
	fires = fires.filter(func(f: Dictionary) -> bool: return is_instance_valid(f["node"]) and not (f["node"] as Node).is_queued_for_deletion())


## Ausgebrannte Wracks verschwinden, wenn niemand hinsieht, spätestens nach `WRECK_MAX` Sekunden.
func _clear_wrecks() -> void:
	var cam := get_viewport().get_camera_3d()
	for f in fires:                                             # ohne Knall ausgebrannt: ab jetzt auch ein Wrack
		if float(f["blast"]) < 0.0 and f["node"].get("has_exploded"):
			f["blast"] = _clock
	var burnt := fires.filter(func(f: Dictionary) -> bool: return float(f["blast"]) >= 0.0)
	for k in burnt.size():
		var f: Dictionary = burnt[k]
		var node := f["node"] as Node3D
		if node == game.get("current_vehicle"):
			continue
		var age := _clock - float(f["blast"])
		var too_many: bool = burnt.size() - k > B.WRECKS_MAX and age > 3.0
		var hidden := cam == null or not cam.is_position_in_frustum(node.global_position) \
				or cam.global_position.distance_to(node.global_position) > B.WRECK_FAR
		if (age > B.WRECK_LIFE and hidden) or age > B.WRECK_MAX or (too_many and (hidden or age > 20.0)):
			stats["cleared"] += 1
			node.queue_free()


## Alles vergessen und Wracks wegräumen (neues Spiel, Testmenü).
func clear() -> void:
	for f in fires:
		if is_instance_valid(f["node"]) and f["node"] != game.get("current_vehicle"):
			(f["node"] as Node).queue_free()
	for id in cars:
		if is_instance_valid(cars[id]["node"]) and cars[id]["smoke"] != null and is_instance_valid(cars[id]["smoke"]):
			(cars[id]["smoke"] as Node).queue_free()
	fires.clear()
	cars.clear()
	_pending.clear()
	harm.clear()


# ====================================================================================================== Anzeige

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 3
	layer.name = "Brandwarnung"
	add_child(layer)
	_alert = HudAlert.new()                          # Auftrag 56 (hud): große Schrift statt rotem Kasten
	layer.add_child(_alert)


## Im brennenden Auto und zu Fuß direkt daneben: was los ist, und wie viele Sekunden noch bleiben.
func _update_hud() -> void:
	var own: Variant = game.get("current_vehicle")
	if own != null and is_instance_valid(own) and own is Vehicle and (own as Vehicle).burning and not (own as Vehicle).has_exploded:
		_alert.warn("Motor brennt", "E  Aussteigen", ceili((own as Vehicle).fire_left()))
		return
	var me: Vector3 = game.player_pos()
	if harm.player_state() == "burn":
		_alert.warn("Du brennst", "", -1)
		return
	for f in fires:
		var left: float = f["node"].call("fire_left")
		if left < PhysicsBalance.EXPLODE_WARN + 1.0 and (f["node"] as Node3D).global_position.distance_to(me) < B.HUD_NEAR:
			_alert.warn("Weg hier, der Wagen explodiert")
			return
	if harm.player_state() == "heat":
		_alert.warn("Raus aus dem Feuer")
		return
	_alert.off()


# ====================================================================================================== Testmenü

func _on_cheats_collect(d: Dictionary) -> void:
	var add: Callable = d.get("add", Callable())
	if not add.is_valid():
		return
	add.call("Autobrand", "Nächstes Auto: heller Rauch", func() -> String: return _cheat_stage(B.SMOKE_BELOW - 0.05))
	add.call("Autobrand", "Nächstes Auto: dunkler Rauch, Insassen raus", func() -> String: return _cheat_stage(B.DARK_BELOW - 0.05))
	add.call("Autobrand", "Nächstes Auto anzünden", func() -> String: return _cheat_stage(0.0))
	add.call("Autobrand", "Nächstes Auto sofort sprengen", func() -> String:
		var before := fires.size()
		var said := _cheat_stage(0.0)
		if fires.size() > before:
			fires[-1]["node"].call("_explode")
			return "Bumm"
		return said)
	add.call("Autobrand", "Eigenes Auto anzünden", func() -> String:
		var own: Variant = game.get("current_vehicle")
		if own == null:
			return "Du sitzt in keinem Auto"
		(own as Vehicle).ignite(true)
		return "Raus da!")
	add.call("Autobrand", "Wracks wegräumen", func() -> String:
		var n := fires.size()
		clear()
		return "%d Brände und Wracks weg" % n)


## Das nächste heile Auto (geparkt, im Verkehr oder abgestellt) im Umkreis von 40 m.
func nearest_car(from: Vector3, reach := 40.0) -> Node3D:
	var best: Node3D = null
	var best_d := reach
	var all: Array = get_tree().get_nodes_in_group("vehicles") + get_tree().get_nodes_in_group("traffic_vehicles") + game.world.parked
	for n in all:
		if not is_instance_valid(n) or not n is Node3D or kind_of(n) in ["", "wreck"] or n == game.get("current_vehicle"):
			continue
		if n is Vehicle and ((n as Vehicle).burning or (n as Vehicle).has_exploded):
			continue
		var dist := (n as Node3D).global_position.distance_to(from)
		if dist < best_d:
			best_d = dist
			best = n
	return best


func _cheat_stage(share: float) -> String:
	var node := nearest_car(game.player_pos())
	if node == null:
		return "Kein Auto in der Nähe"
	var rec := _record(node)
	hurt_engine(node, float(rec["hp"]) - share * float(rec["max"]))
	return "%s in %d m" % [String(rec["model"]).capitalize(), roundi(node.global_position.distance_to(game.player_pos()))]
