extends Vehicle
## Der Linienbus in den Händen des Spielers (Auftrag 67): fährt wie jedes `Vehicle`, gezeichnet wird aber das begehbare Fahrzeug
## (`transit_vehicle.gd`) samt Innenraum, Türen, Fahrgästen und Toten. Aus dem Verkehr übernimmt er genau dessen Wagen (`cabin`), nach dem
## Laden baut er einen leeren. Gelenkt wird unsichtbar das Netz `body_mi`, von dort kommen Beulen, Glas und das Wanken des Aufbaus.
## Türen auf O; ein- und aussteigen kann man auch zu Fuß durch die offenen Türen (`transit_ride.gd`), ans Steuer kommt man vorn mit E.

const Transit := preload("res://scripts/life/transit/transit_vehicle.gd")
const Models := preload("res://scripts/life/transit/transit_models.gd")
const BusDamage := preload("res://scripts/bus_damage.gd")
const BurningBus := preload("res://scripts/carfire/burning_bus.gd")

const ACT_DOORS := "bus_doors"
const DOOR_TIME := 1.3                 # wie im Verkehr (`TrafficBody.DOOR_TIME`)
const DOOR_MAX_SPEED := 0.6            # schneller gehen die Türen nicht auf (m/s)
const DOOR_SHUT_SPEED := 1.5           # ab hier schließen sie von selbst
const CAM_BACK := 12.5                 # Verfolgerkamera: so weit hinter der Mitte (m), das Heck steht 6 m hinten
const ENGINE_Z := 5.6                  # der Motor sitzt im Heck

var cabin: Node3D                      # das begehbare Fahrzeug
var system = null                      # fragt `transit_ride.gd` am Verkehrskörper ab: dieser Bus hat keine Linie
var game: Node
var doors_open := false
var seed_value := 0
var _door_t := 0.0
var _shown: Mesh                       # Karosserie, die der Wagen gerade zeigt
var _switches: Object
var _told := ""


func make_damage() -> CarDamage:
	return BusDamage.new()


## `given`: der Wagen aus dem Verkehr, null baut einen neuen ohne Leute.
func board(g: Node, given: Node3D, look := 0) -> void:
	game = g
	set_meta("contact_kind", "bus")
	body_mi.visible = false
	cabin = given
	if cabin == null:
		seed_value = look
		cabin = Transit.new()
		add_child(cabin)
		cabin.build("bus", look)
		cabin.driver_state["gone"] = true
		cabin.set_texts("", "Betriebsfahrt", "")
	else:
		seed_value = cabin.body_seed()
		cabin.reparent(self, false)
		_door_t = 1.0 - absf(1.0 - cabin.door)
		doors_open = cabin.door > 0.5
		cabin.set_texts("", "Betriebsfahrt", "")
	cabin.owner_node = self
	cabin.vehicle = null
	cabin.drop_wheels()
	_show_body()
	cabin.snap([global_transform])
	if cabin.riders != null:
		cabin.riders.fled.connect(_on_fled)
		cabin.riders.struck.connect(_on_struck)
		if cabin.riders.living() > 0:            # wer noch lebt, will hinaus
			doors_open = true
			cabin.riders.scare(2.0)
	if not InputMap.has_action(ACT_DOORS):
		Controls.add_key(ACT_DOORS, KEY_O, "O   Bustüren (geklauter Bus)", true)


# ------------------------------------------------------------------------------------------------ Türen

func toggle_doors() -> void:
	if not doors_open and absf(forward_speed()) > DOOR_MAX_SPEED:
		return
	doors_open = not doors_open


func _tick_doors(delta: float) -> void:
	if doors_open and absf(forward_speed()) > DOOR_SHUT_SPEED:
		doors_open = false
	var target := 1.0 if doors_open else 0.0
	var moving := absf(_door_t - target) > 0.01
	if moving and is_equal_approx(_door_t, 1.0 - target):
		var traffic := _traffic()
		if traffic != null and traffic.has_method("door_sound"):
			traffic.door_sound(self, doors_open)
	_door_t = move_toward(_door_t, target, delta / DOOR_TIME)
	cabin.set_doors(smoothstep(0.0, 1.0, _door_t), 1, moving)


## Darf gerade jemand die Türtaste drücken: am Steuer oder zu Fuß im Wagen.
func _my_doors() -> bool:
	if driven:
		return true
	var pl: Variant = game.get("player") if game != null else null
	var r: Variant = pl.get("ride") if pl != null else null
	return r != null and r.vehicle == cabin


func _unhandled_input(event: InputEvent) -> void:
	if cabin != null and event.is_action_pressed(ACT_DOORS) and not event.is_echo() and _my_doors():
		toggle_doors()
		return
	super(event)


# ------------------------------------------------------------------------------------------------ Bild und Physik

func _physics_process(delta: float) -> void:
	super(delta)
	if cabin == null:
		return
	_tick_doors(delta)
	cabin.set_physics([global_transform], linear_velocity.length())
	if cabin.riders != null and cabin.riders.living() > 0:
		cabin.riders.fear = maxf(cabin.riders.fear, 5.0)        # im geklauten Bus beruhigt sich niemand
	_update_switches()


func _process(delta: float) -> void:
	super(delta)
	if cabin == null:
		return
	if body_mi.mesh != _shown:
		_show_body()
	cabin.set_render([global_transform * body_mi.transform])
	var view := get_viewport().get_camera_3d()
	if view == null:
		return
	cabin.front_lit = _lf > 0.05 or _rf > 0.05
	cabin.update_visual(view.global_position, night_amount, braking, delta, steering)
	var near: bool = cabin.level == 0
	for w in wheel_views:
		w.visible = near


func _show_body() -> void:
	_shown = body_mi.mesh
	cabin.set_body(_shown)


func _update_switches() -> void:
	if _switches == null:
		var hud: Variant = game.get("hud") if game != null else null
		_switches = hud.get("slot_switches") if hud != null else null
		if _switches == null:
			return
	var key := "" if not driven else str(doors_open)
	if key == _told:
		return
	_told = key
	_switches.set_items([] if key == "" else [["O", "Türen", doors_open]])


func _cam_distance() -> float:
	return CAM_BACK


# ------------------------------------------------------------------------------------------------ Ein- und Aussteigen

## Mitte der vorderen Tür außen, `out` Meter neben dem Blech.
func driver_door(out := 0.55) -> Vector3:
	return cabin.to_world(Vector3(float(cabin.lay["hw"]) + out, 0.0, float(cabin.lay["doors"][0])), [global_transform])


## Orte zum Aussteigen, der beste zuerst: neben der vorderen Tür, dann die anderen Türen, dann links.
func exit_spots() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var hw: float = cabin.lay["hw"]
	for d: Variant in cabin.lay["doors"]:
		out.append(global_transform * Vector3(hw + 0.8, 0.25, float(d) - size.z * 0.5))
	out.append(global_transform * Vector3(-hw - 0.8, 0.25, -size.z * 0.5 + 1.4))
	out.append(global_transform * Vector3(-hw - 0.8, 0.25, size.z * 0.3))
	return out


## Vom Gang aus am Fahrerplatz (`transit_ride.gd`).
func drive_hint() -> String:
	return "E  Ans Steuer" if enterable() else ""


func take_wheel() -> void:
	var pl: Node = game.get("player")
	if not enterable() or pl == null:
		return
	if pl.get("ride") != null:
		pl.get("ride").leave(false)
	game.call("_on_request_enter", self)


# ------------------------------------------------------------------------------------------------ Leute an Bord

func _traffic() -> Node:
	return game.systems.get("traffic") if game != null and game.get("systems") != null else null


func _on_fled(who: int, pos: Vector3) -> void:
	var traffic := _traffic()
	if traffic != null and traffic.get("bus_pax") != null:
		traffic.bus_pax.fled(who, pos, driver_door(-1.0))


func _on_struck(_info: Dictionary) -> void:
	if absf(forward_speed()) < DOOR_MAX_SPEED:
		doors_open = true


## Eine Kugel kommt an dieser Stelle durch den Aufbau (`Shot`): Loch in der Scheibe.
func glass_hit(pos: Vector3, dir: Vector3) -> bool:
	var g := car_damage.glass
	var inv := body_mi.global_transform.affine_inverse()
	var d := (inv.basis * dir).normalized()
	var h := g.ray(inv * pos - d * 1.5, d)
	if h.is_empty():
		return false
	var uv := g.uv_of(h["pane"], h["point"])
	for e: Dictionary in g.hits:                     # dieselbe Kugel hat `carfire` schon gemeldet (Ereignis `vehicle_shot`)
		if int(e["pane"]) == int(h["pane"]) and (e["uv"] as Vector2).distance_to(uv) < 0.01:
			return true
	return CarFx.glass_shot(self, pos, dir)


# ------------------------------------------------------------------------------------------------ Feuer

func _make_smoke() -> void:
	smoke = CarFx.make_smoke(self, Vector3(0, 2.4, ENGINE_Z))


## Brennt er, gilt dasselbe wie für jeden Bus: Der feste Brand (`BurningBus`: Heckmotor, drei Brandherde, Gerippe) nimmt seine Stelle ein.
## Der Spieler steht dann draußen, wer noch lebt, auch.
func become_fire() -> Node3D:
	if driven:
		Events.send("vehicle_exit_request", {"vehicle": self})
	elif _my_doors():
		var r: Node = game.player.ride
		r.lp = Vector3(float(cabin.lay["hw"]) + 0.8, 0.0, float(cabin.lay["doors"][cabin.nearest_door(r.lp.z)]))
		r.leave(true)
	if cabin.riders != null:
		var k := 0
		for rec: Dictionary in cabin.riders.recs:
			if rec["mode"] != "dead":
				_on_fled(int(rec["seed"]), exit_spots()[k % 3] + global_transform.basis.x * 0.6 * floorf(k / 3.0))
				k += 1
	var bus := BurningBus.new()
	get_parent().get_parent().add_child(bus)
	bus.setup({"model": model_name, "paint": paint_color, "hl": size.z * 0.5, "hw": size.x * 0.5})
	bus.global_transform = global_transform
	collision_layer = 0
	visible = false
	queue_free()
	return bus


func _ignite() -> void:
	become_fire().ignite(true)


func _exit_tree() -> void:
	if _switches != null and is_instance_valid(_switches) and _told != "":
		_switches.set_items([])
