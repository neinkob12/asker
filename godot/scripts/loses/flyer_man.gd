class_name FlyerMan
extends Node3D
## Flyerverteilung am Platz (Auftrag 69): Tagsüber steht dort jemand mit einem Stapel und hält jedem Vorbeigehenden einen Flyer hin. Manche
## nehmen ihn, die meisten davon werfen ihn ein paar Meter weiter weg, den Rest besorgen Wind und Autos (`Papers`). Der Spieler kann einen nehmen.
## Wird die Person erschreckt, umgerannt oder getroffen, fliegt der ganze Stapel in die Luft.

const FigureReserve := preload("res://scripts/wanted/figure_reserve.gd")
const B := preload("res://scripts/loses/loses_balance.gd")
## Plätze rund um den Platz (x, z), je Tag einer davon
const SPOTS := [Vector2(-4.0, 24.0), Vector2(-30.0, -14.0), Vector2(8.0, -20.0), Vector2(-24.0, 26.0)]
const OFFERS := ["Flohmarkt am Samstag, komm vorbei!", "Hier, zwei für eins heute Abend.", "Nimmst du einen mit? Kostet nix.", "Konzert im Hinterhof, Eintritt frei!"]
const THANKS := ["Danke dir!", "Super, sag's weiter!", "Ehrenmensch."]
const FIGURE_SEED := 6941

class Handler extends RefCounted:
	var part: Node
	func interact_hint(_player: Node) -> String:
		return String(part.call("hint"))
	func interact(_player: Node) -> void:
		part.call("give_player")

var ped: Pedestrian = null
var home := Vector3.INF
var given := 0
var dropped := 0
var refused := 0
var _sys: Node
var _day := -1
var _t := 0.0
var _out := 0.0                          # so lange ist der Arm noch ausgestreckt
var _stack: Node3D = null
var _one: Node3D = null                  # der Flyer in der ausgestreckten Hand
var _taken := 0.0                        # ab hier (Restzeit) ist die Hand wieder leer
var _said := 0.0
var _met := {}                           # Kennung → Zeit
var _carry: Array = []                   # {id, node, left, keep}
var _clock := 0.0
var _rest := 0.0                         # s, bis wieder jemand kommt (nach einem Schreck)
var _rng := RandomNumberGenerator.new()
var _handler: Handler


func setup(sys: Node) -> void:
	_sys = sys
	_rng.seed = 6942
	_handler = Handler.new()
	_handler.part = self
	if _sys.get("game").get("patrol") != null:
		FigureReserve.register(_sys.get("game"), "flyer", self, 1, FIGURE_SEED)


func hint() -> String:
	return "E  Flyer nehmen"


func _open() -> bool:
	var gs := get_node("/root/GameState")
	var hour := float(gs.get("hour"))
	var air: Node = (_sys.get("parts") as Dictionary).get("air")
	return hour >= B.FLYER_HOURS.x and hour < B.FLYER_HOURS.y and (air == null or float(air.get("rain")) < 0.15) and _rest <= 0.0


func step(delta: float) -> void:
	_clock += delta
	_rest = maxf(_rest - delta, 0.0)
	_said = maxf(_said - delta, 0.0)
	_tick_carry(delta)
	if ped != null and not is_instance_valid(ped):
		ped = null
	if _out > 0.0 and ped != null:
		_out -= delta
		if _out <= 0.0:
			ped.layers.set_arm("main", "")
		if _one != null and is_instance_valid(_one):
			_one.visible = _out > _taken
	_t += delta
	if _t < 0.25:
		return
	_t = 0.0
	var me := _sys.call("player_pos") as Vector3
	if ped == null:
		_maybe_come(me)
		return
	if ped.dead or not (ped.state in [Pedestrian.State.STAND, Pedestrian.State.ORDER, Pedestrian.State.PAUSE]):
		burst()
		return
	if me.distance_to(ped.global_position) > B.FLYER_RANGE + 20.0 or (not _open() and not _seen(ped.global_position)):
		_send_home()
		return
	if ped.global_position.distance_to(home) > 1.2 and ped.state == Pedestrian.State.STAND:
		ped.go_to(home, 1.2)
		return
	if ped.state != Pedestrian.State.STAND:
		return
	ped.stand_timer = 1.0e9
	ped.layers.set_arm("off", "flyer_stack")            # der Stapel bleibt vor dem Bauch, auch nach einem Weg oder einer anderen Regung
	_offer(me)


func _seen(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.is_position_in_frustum(p + Vector3(0, 1, 0))


func _maybe_come(me: Vector3) -> void:
	if not _open():
		return
	var day := int(get_node("/root/GameState").get("day"))
	if day != _day or home == Vector3.INF:
		_day = day
		var region: Variant = _sys.get("game").get("peds")
		if region == null:
			return
		var map: RID = region.get("region").get_world_3d().navigation_map
		var s: Vector2 = SPOTS[posmod(day, SPOTS.size())]
		home = NavPoints.closest(map, Vector3(s.x, 0.15, s.y))
		if Vector2(home.x - s.x, home.z - s.y).length() > 9.0:
			home = Vector3.INF
			return
	var d := me.distance_to(home)
	if d > B.FLYER_RANGE or d < 14.0 or (d < 45.0 and _seen(home)):
		return
	appear()


func appear() -> void:
	ped = FigureReserve.civilian(_sys.get("game"), "flyer", self, FIGURE_SEED + _day, home)
	ped.name = "Flyerverteilung"
	ped.set_meta("feel", "flyer")                       # gehört diesem Teil (Besitzregel, docs/zusammenspiel.md)
	ped.set_meta("keep_live", true)
	ped.set_meta("interactable", _handler)
	ped.look_yaw = _rng.randf() * TAU
	ped.stand_yaw = ped.look_yaw
	ped.begin_act("idle")
	ped.act_time = 1.0e9
	ped.stand_timer = 1.0e9
	ped.layers.set_arm("off", "flyer_stack")
	_stack = _hand(ped, false)
	fill_stack(_stack, _day % 6)


static func fill_stack(at: Node3D, cell: int) -> void:
	for i in 6:
		var leaf := LosesModels.sheet("flyer", posmod(cell, 6))
		at.add_child(leaf)
		leaf.position = Vector3(0.0, 0.004 * i, 0.0)
		leaf.rotation.y = 0.07 * (i % 3 - 1)


## Halter an einer Hand der Figur; darin liegt Papier flach in der Handfläche.
static func _hand(p: Pedestrian, main: bool) -> Node3D:
	var hold := BoneAttachment3D.new()
	hold.bone_name = "DEF-hand.R" if p.main_right == main else "DEF-hand.L"
	p.skeleton.add_child(hold)
	var at := Node3D.new()
	at.position = Vector3(0.0, 0.1, 0.03)
	at.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	hold.add_child(at)
	return at


static func _drop_hand(at: Node3D) -> void:
	if at != null and is_instance_valid(at) and at.get_parent() != null:
		at.get_parent().queue_free()


## Wer nah vorbeigeht, bekommt einen hingehalten.
func _offer(me: Vector3) -> void:
	var here := ped.global_position
	if me.distance_to(here) < 3.4 and _said <= 0.0 and _sys.get("game").get("current_vehicle") == null:
		_said = 25.0
		_reach(me)
		_say(OFFERS)
	if me.distance_to(here) < 0.95 and (_sys.get("game").get("player").get("velocity") as Vector3).length() > 4.6:
		burst()
		return
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var p := n as Pedestrian
		if p == null or p == ped or p.dead or p.state != Pedestrian.State.WANDER or p.role != "civil" or p.phone_mode or p.has_meta("feel"):
			continue
		if p.global_position.distance_to(here) > 2.3 or float(_met.get(p.get_instance_id(), -99.0)) > _clock - 60.0:
			continue
		_met[p.get_instance_id()] = _clock
		if _met.size() > 80:
			_met.clear()
		_reach(p.global_position)
		if _hand_free(p) and _rng.randf() < B.FLYER_TAKE:
			hand_to(p)
		else:
			refused += 1
		return


## Wer schon etwas in der Haupthand hat (Becher, Eis, Tüte, Leine, Telefon), greift nicht auch noch nach einem Flyer.
func _hand_free(p: Pedestrian) -> bool:
	if p.walk_call or String(p.layers.arm_want["main"]) != "" or String(p.look.get("carry", "")) == "coffee":
		return false
	var systems: Variant = _sys.get("game").get("systems")
	var daily: Variant = (systems as Dictionary).get("alltag") if systems is Dictionary else null
	var carry: Variant = (daily.get("parts") as Dictionary).get("carry") if daily != null else null
	if carry != null:
		for it: Dictionary in carry.call("items_of", p):
			if String(it["side"]) in ["both", "R" if p.main_right else "L"]:
				return false
	return true


func _reach(to: Vector3) -> void:
	ped.look_yaw = ped.yaw_to(to)
	ped.stand_yaw = ped.look_yaw
	ped.layers.set_arm("main", "flyer_offer")
	if _one == null or not is_instance_valid(_one):
		_one = _hand(ped, true)
		_one.add_child(LosesModels.sheet("flyer", posmod(_day, 6)))
	_one.visible = true
	_out = 1.3
	_taken = 0.0


func hand_to(p: Pedestrian) -> void:
	if p.skeleton == null or _carry.size() >= 8:
		return
	given += 1
	_taken = 1.25
	var at := _hand(p, true)
	at.add_child(LosesModels.sheet("flyer", _day % 6))
	p.layers.set_arm("main", "coffee_hold")              # ansehen, dann erst überlegen
	(_sys.get("audio") as LosesAudio).play_at("paper", p.global_position + Vector3(0, 1.1, 0))
	_carry.append({"id": p.get_instance_id(), "node": at, "left": _rng.randf_range(B.FLYER_KEEP.x, B.FLYER_KEEP.y), "keep": _rng.randf() > B.FLYER_DROP})


func _tick_carry(delta: float) -> void:
	for i in range(_carry.size() - 1, -1, -1):
		var c: Dictionary = _carry[i]
		c["left"] = float(c["left"]) - delta
		var p := instance_from_id(int(c["id"])) as Pedestrian
		var at := c["node"] as Node3D if is_instance_valid(c["node"]) else null
		if p == null or at == null:
			if p != null:
				p.layers.set_arm("main", "")
			_drop_hand(at)
			_carry.remove_at(i)
			continue
		if float(c["left"]) > 0.0 and p.on_feet() and p.state != Pedestrian.State.FLEE:
			continue
		if not bool(c["keep"]) or not p.on_feet() or p.state == Pedestrian.State.FLEE:
			dropped += 1
			_sys.call("scatter", "flyer", at.global_position, p.velocity * 0.5 + Vector3(0, 0.3, 0), 1, 0.4)
		p.layers.set_arm("main", "")
		_drop_hand(at)
		_carry.remove_at(i)


## E: Der Spieler nimmt einen (als Papier in der Hand: werfen, wegwerfen, zum Flieger falten).
func give_player() -> void:
	if ped == null or not is_instance_valid(ped) or ped.state != Pedestrian.State.STAND:
		return
	var th: Node = _sys.call("throwing")
	if th == null or not bool(th.call("usable")):
		return
	if (th.get("carried") as Array).size() >= B.FLYER_PLAYER_MAX:
		_say(["Hast ja die Hände voll."])
		return
	given += 1
	_reach(_sys.call("player_pos"))
	_taken = 1.1
	(_sys.get("audio") as LosesAudio).play_at("paper", ped.global_position + Vector3(0, 1.1, 0))
	(th.get("carried") as Array).append("paper")
	(th.call("_look_stack", "paper") as Array).append(0)
	th.call("_refresh_held")
	_say(THANKS)
	get_node("/root/Events").call("send", "flyer_taken", {"pos": ped.global_position})


func _say(lines: Array) -> void:
	var systems: Variant = _sys.get("game").get("systems")
	var feel: Variant = (systems as Dictionary).get("feel") if systems is Dictionary else null
	if feel != null and bool(feel.call("quiet")):
		feel.call("say", "Flyerverteilung", lines[_rng.randi() % lines.size()], ped)


## Der Stapel fliegt in die Luft, die Person gehört danach dem Spiel.
func burst() -> void:
	var at := ped.global_position + Vector3(0, 1.15, 0)
	_sys.call("scatter", "flyer", at, Vector3(0, 2.6, 0) + ped.velocity * 0.4, 16, 2.6)
	(_sys.get("audio") as LosesAudio).play_at("paper_big", at, 3.0)
	get_node("/root/Events").call("send", "flyers_burst", {"pos": at})
	_rest = 150.0
	_release()


func _release() -> void:
	_drop_hand(_stack)
	_drop_hand(_one)
	_stack = null
	_one = null
	if ped != null and is_instance_valid(ped):
		for m in ["feel", "keep_live", "interactable"]:
			if ped.has_meta(m):
				ped.remove_meta(m)
		ped.layers.set_arm("off", "")
		ped.layers.set_arm("main", "")
		if ped.state == Pedestrian.State.STAND and not ped.dead:
			ped.state = Pedestrian.State.PAUSE
	ped = null


## Feierabend oder der Spieler ist weit weg: außer Sicht verschwinden.
func _send_home() -> void:
	var p := ped
	_release()
	p.queue_free()


func clear() -> void:
	for c: Dictionary in _carry:
		if is_instance_valid(c["node"]):
			_drop_hand(c["node"])
	_carry.clear()
	if ped != null and is_instance_valid(ped):
		_send_home()
	ped = null
	_rest = 0.0
	home = Vector3.INF


func cheats(_add: Callable, place: Callable) -> void:
	if home != Vector3.INF:
		place.call("Zur Flyerverteilung", home + Vector3(2.0, 0.2, 2.0))
