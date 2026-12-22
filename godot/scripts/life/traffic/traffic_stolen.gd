class_name TrafficStolen
extends Node
## Geklaute Einsatzwagen (Auftrag 56, Rückmeldung des Spielers: „wenn man ein Polizeiauto klaut, wird es zu einem normalen Auto“). Das
## fahrbare Auto des Spielers (`Vehicle`) bekommt denselben Aufbau wie der Wagen im Verkehr (`TrafficEmergency`: Lichtbalken, Streifen,
## Aufschrift) und behält ihn, auch wenn der Spieler aussteigt. Am Steuer schaltet L das Blaulicht und K das Martinshorn, beides steht
## klein über dem Tempo. Mit Blaulicht macht der Verkehr Platz (`TrafficSim.player_siren`), wie vor einem echten Einsatzwagen.
## Hört auf `vehicle_entered` (die Angabe `info` stammt aus `TrafficSystem.take_over`).

const KEY_LIGHT := KEY_L
const KEY_HORN := KEY_K
const ACT_LIGHT := "blue_light"
const ACT_HORN := "siren_horn"

var system: Node
var units: Array = []                    # [{vehicle: Vehicle (ohne Typ), veh: TrafficVeh (Stellvertreter), em: TrafficEmergency}]
var stats := {"stolen": 0}
var _switches: HudSwitches
var _shown := ""


func setup(sys: Node) -> void:
	system = sys
	name = "Geklaut"
	Controls.add_key(ACT_LIGHT, KEY_LIGHT, "L   Blaulicht (geklauter Einsatzwagen)", true)
	Controls.add_key(ACT_HORN, KEY_HORN, "K   Martinshorn (geklauter Einsatzwagen)", true)
	Events.on("vehicle_entered", _on_vehicle_entered)
	_build_hud()


func _exit_tree() -> void:
	Events.off("vehicle_entered", _on_vehicle_entered)


func _on_vehicle_entered(d: Dictionary) -> void:
	var info: Dictionary = d.get("info", {})
	var kind := String(info.get("kind", ""))
	if kind != "police" and kind != "ambulance" and kind != "fire":
		return
	attach(d.get("vehicle") as Node3D, kind, bool(info.get("siren", false)))


## Macht aus `vehicle` einen Einsatzwagen der Art `kind` (auch für Prüfungen und das Testmenü).
func attach(vehicle: Node3D, kind: String, light := false) -> Dictionary:
	if vehicle == null or not unit_of(vehicle).is_empty():
		return {}
	var v := TrafficVeh.new()
	v.id = -1000 - vehicle.get_instance_id() % 1000000      # nie die Kennung eines Fahrzeugs im Verkehr
	v.kind = kind
	v.model = String(vehicle.get("model_name"))
	var dims: Array = system.B.DIMS.get(v.model, [2.3, 1.0])
	v.hl = float(dims[0])
	v.hw = float(dims[1])
	v.siren = light
	v.horn = light
	v.by_player = true
	var em := TrafficEmergency.new()
	# am Aufbau, nicht am Fahrgestell: Balken und Schrift nicken und wanken mit
	var holder: Node3D = vehicle.get("body_mi") if vehicle.get("body_mi") != null else vehicle
	holder.add_child(em)
	em.setup(v)
	vehicle.set_meta("emergency_kind", kind)
	vehicle.add_to_group("stolen_emergency")
	var u := {"vehicle": vehicle, "veh": v, "em": em}
	units.append(u)
	stats["stolen"] += 1
	system.sirens.add_source(v, vehicle)
	return u


func unit_of(vehicle: Node) -> Dictionary:
	for u in units:
		if u["vehicle"] == vehicle:
			return u
	return {}


## Der Wagen, an dessen Steuer der Spieler gerade sitzt (oder leer).
func current() -> Dictionary:
	var cv: Variant = system.game.get("current_vehicle")
	return unit_of(cv) if cv != null and is_instance_valid(cv) else {}


func toggle_light() -> void:
	var u := current()
	if u.is_empty():
		return
	var v: TrafficVeh = u["veh"]
	v.siren = not v.siren
	if not v.siren:
		v.horn = false


func toggle_horn() -> void:
	var u := current()
	if u.is_empty():
		return
	var v: TrafficVeh = u["veh"]
	v.horn = not (v.horn and v.siren)
	if v.horn:
		v.siren = true                    # ein Martinshorn ohne Blaulicht gibt es nicht


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(ACT_LIGHT) and not event.is_echo():
		toggle_light()
	elif event.is_action_pressed(ACT_HORN) and not event.is_echo():
		toggle_horn()


func _process(delta: float) -> void:
	for u in units.duplicate():
		if not is_instance_valid(u["vehicle"]):
			system.sirens.remove_source(u["veh"])
			units.erase(u)
			continue
		var car: Node3D = u["vehicle"]
		var v: TrafficVeh = u["veh"]
		var f := -car.global_transform.basis.z
		v.pos = Vector2(car.global_position.x, car.global_position.z)
		if Vector2(f.x, f.z).length() > 0.01:
			v.dir = Vector2(f.x, f.z).normalized()
		v.speed = (car.get("linear_velocity") as Vector3).length() if car.get("linear_velocity") != null else 0.0
		if bool(car.get("wrecked")) and v.state != "wreck":
			v.state = "wreck"                # Totalschaden: Blaulicht und Sirene sind mit hinüber
			v.hazard = true
		elif not bool(car.get("wrecked")) and v.state == "wreck":
			v.state = "drive"
			v.hazard = false
		(u["em"] as TrafficEmergency).tick(delta)
	var cur := current()
	var on: bool = not cur.is_empty() and (cur["veh"] as TrafficVeh).siren and (cur["veh"] as TrafficVeh).state != "wreck"
	if on:
		var v: TrafficVeh = cur["veh"]
		system.sim.player_siren = {"pos": v.pos, "dir": v.dir, "hl": v.hl, "hw": v.hw}
	elif not system.sim.player_siren.is_empty():
		system.sim.player_siren = {}
	_update_hud(cur)


# ====================================================================================================== Anzeige

func _build_hud() -> void:
	var hud: Variant = system.game.get("hud")
	if hud == null or (hud as Object).get("slot_switches") == null:
		return
	_switches = hud.slot_switches                    # Auftrag 56 (hud): Schalter links neben dem Tacho


func _update_hud(cur: Dictionary) -> void:
	if _switches == null or not is_instance_valid(_switches):
		return
	var key := "" if cur.is_empty() else "%s%s" % [(cur["veh"] as TrafficVeh).siren, (cur["veh"] as TrafficVeh).horn]
	if key == _shown:
		return
	_shown = key
	if key == "":
		_switches.set_items([])
		return
	var v: TrafficVeh = cur["veh"]
	_switches.set_items([["L", "Blaulicht", v.siren], ["K", "Sirene", v.siren and v.horn]])


## Text der Anzeige (für Prüfungen), leer = nicht zu sehen.
func hud_text() -> String:
	return _switches.plain() if _switches != null and is_instance_valid(_switches) else ""
