extends Node3D
## Ordnungsamt (Auftrag 69, docs/betrieb.md): Eine Kraft geht die Reihe parkender Autos ab, schaut durch die Scheibe, tippt, druckt und klemmt das Knöllchen
## unter den Wischer. Manche Falschparker holt danach der Abschleppwagen (`round_tow.gd`). Steht das Auto des Spielers auf der Straße, trifft es auch ihn.

const Kit := preload("res://scripts/betrieb/betrieb_kit.gd")
const Rows := preload("res://scripts/betrieb/parked_rows.gd")
const HOURS := Vector2(8.0, 20.0)
const DAYS := [0, 1, 2, 3, 4, 5]
const REST := Vector2(14.0, 45.0)        # Spielminuten zwischen zwei Rundgängen
const TICKET_SHARE := 0.45               # so viele Autos bekommen eins
const TOW_SHARE := 0.35                  # … und so viele davon werden abgeschleppt
const TICKETS_MAX := 14
const FINE := 25.0
const B_FAR := 150.0                     # m: weiter weg endet die Runde
const OWN_REACH := 45.0                  # m: so weit geht sie für das Auto des Spielers aus dem Weg
const LINES := ["Schein liegt nicht aus. Macht 25 Euro.", "Steht hier jeden Tag. Und jeden Tag krieg ich ihn.", "Ich schreib nur auf, ich hab die Schilder nicht gemacht.", "Nee, Sie können jetzt nicht mehr schnell wegfahren."]
const OWN_LINES := ["Ist das Ihrer? Der steht mitten auf der Straße!", "Zweite Reihe, kein Warnblinker. Das wird teuer."]
const ANGRY := ["Och nee, ich war zwei Minuten weg!", "Das gibt’s doch nicht, schon wieder?", "Dafür habt ihr Zeit, ja?"]


## Ein Rundgang. Die Hände und Wege führt `WorkJob`.
class Beat extends WorkJob:
	var office: Node
	var list: Array = []                 # Autos dieser Reihe
	var i := -1
	var car: Node3D
	var block: MeshInstance3D
	var pane := {}
	var over := false
	var t := 0.0

	func _spot() -> Dictionary:
		return {"at": pane["stand"], "yaw": atan2(pane["at"].x - pane["stand"].x, pane["at"].z - pane["stand"].z)}

	func start(o: Node, cars: Array, from: Vector3) -> void:
		office = o
		sys = o.sys
		world = o
		list = cars
		spots["car"] = _spot
		grips["pane"] = func(_a: RescueActor) -> Dictionary: return {"at": pane["at"], "style": "flat"}
		grips["pad"] = func(w: RescueActor) -> Dictionary: return {"at": w.ped.global_position + Basis(Vector3.UP, w.ped.look_yaw) * Vector3(0.06, 1.16, 0.36), "style": "handle"}
		grips["type"] = func(w: RescueActor) -> Dictionary: return {"at": w.ped.global_position + Basis(Vector3.UP, w.ped.look_yaw) * Vector3(-0.05 + 0.02 * sin(w.t * 9.0), 1.20 + 0.012 * sin(w.t * 14.0), 0.36), "style": "push"}
		calls = {"next": _next, "print": func(w: RescueActor) -> void: sys.play("drucker", w.ped.global_position + Vector3.UP * 1.2, -6.0, 18.0), "stick": _stick, "talk": _talk}
		var a := hire("amt", from, 0.0)
		block = Kit.make("Block", 40.0)
		o.add_child(block)
		a.ped.set_meta("work_props", [block])
		_next(a)

	func _next(a: RescueActor) -> void:
		i += 1
		while i < list.size() and not (is_instance_valid(list[i]) and (Rows.usable(list[i]) or list[i] is Vehicle)):
			i += 1
		if i >= list.size():
			over = true
			return
		car = list[i]
		pane = office.pane_of(car, a.ped.global_position)
		if pane.is_empty():
			_next(a)
			return
		var own := car is Vehicle
		var write: bool = own or office.wants(car)
		var steps: Array = [{"do": "go", "at": "car"}, {"do": "act", "time": 1.6 if write else 1.0, "hands": {"L": "pad"}}]
		if write:
			if own or randf() < 0.3:
				steps.append({"do": "call", "what": "talk"})
			steps += [{"do": "act", "time": 3.6, "hands": {"L": "pad", "R": "type"}}, {"do": "call", "what": "print"}, {"do": "act", "time": 1.5, "hands": {"L": "pad"}},
					{"do": "act", "time": 1.0, "hands": {"L": "pad", "R": "pane"}}, {"do": "call", "what": "stick"}, {"do": "act", "time": 0.5, "hands": {"L": "pad"}}]
		steps.append({"do": "call", "what": "next"})
		a.begin.call_deferred(steps)

	func _talk(a: RescueActor) -> void:
		var own := car is Vehicle
		if a.ped.global_position.distance_to(sys.player_pos()) < 16.0:
			var from: Array = OWN_LINES if own else LINES
			sys.say("Ordnungsamt", from[randi() % from.size()], a.ped)

	func _stick(_a: RescueActor) -> void:
		if is_instance_valid(car):
			office.stick(car, pane)

	func tick(delta: float) -> bool:
		t += delta
		if crew.is_empty() or not crew[0].ok() or aborted != "":
			return false
		var ped := crew[0].ped
		var f := Basis(Vector3.UP, ped.look_yaw)
		var up_: bool = crew[0].step().has("hands")
		var want := Transform3D(f * Basis(Vector3.RIGHT, -0.75 if up_ else 0.1) * Basis(Vector3.UP, PI), ped.global_position + f * (Vector3(0.05, 1.17, 0.37) if up_ else Vector3(0.24, 0.80, 0.06)))
		block.global_transform = want if t < 0.1 else block.global_transform.interpolate_with(want, clampf(delta * 14.0, 0.0, 1.0))
		return not over


var sys: BetriebSystem
var beat: Beat
var tickets: Array = []                  # {car, node, tow}
var auto := true
var next := 0.0
var stats := {"beats": 0, "tickets": 0, "torn": 0}
var _rows: Array = []
var _t := 2.0
var _last: Node3D                         # zuletzt gefahrenes Auto
var _rng := RandomNumberGenerator.new()


func setup(s: BetriebSystem) -> void:
	sys = s
	_rng.seed = 6951
	Kit.has("Block")
	for m: String in CarModels.NAMES:
		if m != "firetruck":
			_probe(m)


static func _probe(model: String) -> PackedFloat32Array:
	var pts: Array[Vector2] = [Vector2(-0.35, 1.02), Vector2(-0.35, 1.10), Vector2(-0.35, 1.18)]
	return CarModels.nose(model, pts)


## Wo klemmt der Zettel an diesem Auto, und wo steht man dafür? Beifahrerseite, dort ist der Gehweg. {} = geht nicht.
func pane_of(car: Node3D, _from: Vector3) -> Dictionary:
	var model := String(car.get("model_name")) if car is Vehicle else String((car.get_meta("parked_car") as Dictionary)["model"])
	var z := _probe(model)
	if z[0] < 0.3 or z[1] < 0.3 or z[0] - z[1] < 0.03:
		return {}                                           # Kastenwagen mit steiler Scheibe oder nichts getroffen
	var xf := car.global_transform.orthonormalized()
	var slope := atan2(0.08, z[0] - z[1])
	var hw: float = CarModels.merged(model).get_aabb().size.x * 0.5
	for sx: float in [1.0, -1.0]:
		var at := xf * Vector3(0.35 * sx, 1.06, -(z[0] + z[1]) * 0.5 - 0.012)
		var stand := xf * Vector3(sx * (hw + 0.34), 0.0, -(z[0] + 0.25))
		var probe := WorkJob.new()
		probe.world = self
		stand.y = probe.ground(stand)
		if probe.stand_free(stand):
			return {"at": at, "stand": stand, "basis": xf.basis * Basis(Vector3.RIGHT, slope), "sx": sx, "model": model}
	return {}


func wants(car: Node) -> bool:
	return tickets.size() < TICKETS_MAX and not tickets.any(func(e: Dictionary) -> bool: return e["car"] == car) and _rng.randf() < TICKET_SHARE


func stick(car: Node3D, pane: Dictionary) -> void:
	var n := Ticket.new()
	n.office = self
	n.car = car
	add_child(n)
	n.global_transform = Transform3D(pane["basis"], pane["at"])
	if car is Vehicle:
		n.reparent(car)
	tickets.append({"car": car, "node": n, "tow": not car is Vehicle and _rng.randf() < TOW_SHARE})
	stats["tickets"] += 1
	Events.send("ticket_written", {"at": pane["at"], "own": car is Vehicle})


## Das Knöllchen hinter dem Wischer: E reißt es ab. Vom eigenen Auto kostet es Geld, vom fremden freut sich jemand.
class Ticket extends StaticBody3D:
	var office: Node
	var car: Node3D

	func _ready() -> void:
		collision_layer = 8
		collision_mask = 0
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(0.3, 0.12, 0.34)
		cs.shape = b
		add_child(cs)
		add_child(Kit.make("Knoellchen", 45.0))

	func interact_hint(_p: Node) -> String:
		return "E  Knöllchen bezahlen (%d €)" % int(FINE) if car is Vehicle and GameState.dirty >= FINE else "E  Knöllchen abreißen"

	func interact(_p: Node) -> void:
		if car is Vehicle and GameState.dirty >= FINE:
			GameState.add_dirty(-FINE)
		office.stats["torn"] += 1
		office.sys.play("paket", global_position, -8.0, 12.0, 1.7)
		office.drop(self)


func drop(n: Ticket) -> void:
	tickets = tickets.filter(func(e: Dictionary) -> bool: return e["node"] != n)
	n.queue_free()


func due() -> bool:
	return auto and GameState.hour >= HOURS.x and GameState.hour < HOURS.y and DAYS.has(posmod(GameState.weekday, 7)) and GameState.abs_hour() * 60.0 >= next


## Auto des Spielers, das herrenlos auf der Fahrbahn steht
func stray_car() -> Node3D:
	var tra := sys.other("traffic") as TrafficSystem
	var last: Variant = _last
	if tra == null or not is_instance_valid(last) or not last is Vehicle:
		return null
	var c := last as Vehicle
	if c == sys.game.get("current_vehicle") or c.linear_velocity.length() > 0.3 or tickets.any(func(e: Dictionary) -> bool: return e["car"] == c):
		return null
	var at := Vector2(c.global_position.x, c.global_position.z)
	for lane in tra.sim.net.lanes_near(at, 1.4):
		if not tra.sim.net.is_arc[lane]:
			return c
	return null


func begin(seen := false) -> bool:
	if seen and beat != null:
		_end()                                              # Testmenü: die alte Runde irgendwo anders zählt nicht
	if beat != null or not sys.staff.has_ready("amt", 1) and not seen:
		return false
	var me := sys.player_pos()
	var own := stray_car()
	if own != null and own.global_position.distance_to(me) < OWN_REACH:
		var p := own.global_position + own.global_basis.x * 14.0
		return _start([own], _walkable(p))
	var around := Rows.near(sys.game.world, Vector2(me.x, me.z), 78.0)
	_rows = Rows.rows(sys.game.world, 3, around) if around.size() > 2 else []
	var best: Array = []
	var score := INF
	for r: Array in _rows:
		var d := (r[1] as Node3D).global_position.distance_to(me)
		if d < (8.0 if seen else 24.0) or d > 75.0 or not seen and sys.in_view((r[0] as Node3D).global_position):
			continue
		var w := absf(d - 32.0) + _rng.randf() * 15.0
		if w < score:
			score = w
			best = r
	if best.is_empty():
		return false
	var first := best[0] as Node3D
	return _start(best, _walkable(first.global_position + first.global_basis.x * 2.2 + first.global_basis.z * 4.0))


func _walkable(p: Vector3) -> Vector3:
	return NavPoints.closest(get_world_3d().navigation_map, p)


func _start(cars: Array, from: Vector3) -> bool:
	beat = Beat.new()
	beat.start(self, cars, from)
	stats["beats"] += 1
	next = GameState.abs_hour() * 60.0 + _rng.randf_range(REST.x, REST.y)
	return true


func _end() -> void:
	for a in beat.crew:
		var ped := a.ped
		beat.dismiss(a)
		if is_instance_valid(ped):
			var s: Node = sys.parts.get("service")
			if s != null:
				s.leave(ped)
			else:
				sys.staff.give(ped)
	beat = null


func tick(delta: float) -> void:
	if beat != null and (not beat.tick(delta) or beat.crew[0].ped.global_position.distance_to(sys.player_pos()) > B_FAR):
		_end()                                              # fertig, oder niemand ist mehr da, der ihr zusieht
	_t -= delta
	if _t > 0.0:
		return
	_t = 1.0
	if sys.game.get("current_vehicle") != null:
		_last = sys.game.current_vehicle
	if beat == null and due():
		if not begin():
			next = GameState.abs_hour() * 60.0 + 2.0
	for i in range(tickets.size() - 1, -1, -1):
		var e: Dictionary = tickets[i]
		var gone := not is_instance_valid(e["car"]) or not is_instance_valid(e["node"])
		if gone or not e["car"] is Vehicle and not Rows.usable(e["car"]) or (e["node"] as Node3D).global_position.distance_to(sys.player_pos()) > 160.0:
			if is_instance_valid(e["node"]):
				(e["node"] as Node).queue_free()
			tickets.remove_at(i)


func clear() -> void:
	if beat != null:
		_end()
	for e: Dictionary in tickets:
		if is_instance_valid(e["node"]):
			(e["node"] as Node).queue_free()
	tickets.clear()
	next = 0.0


func load_state(_d: Dictionary) -> void:
	clear()


func cheats(add: Callable, place: Callable) -> void:
	add.call("Stadt", "Ordnungsamt: Knöllchen", func() -> void:
		if begin(true) and beat != null:
			place.call(beat.crew[0].ped.global_position + Vector3(3.0, 0.3, 3.0), beat.crew[0].ped.global_position))
