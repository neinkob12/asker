class_name RescueJob
extends RefCounted
## Ein Einsatz am Ort (Auftrag 66): zwei Einsatzkräfte, ein Wagen, ein Verletzter oder ein Feuer, eine Aufgabe aus `rescue_tasks.gd`. Er kennt die Lage aller
## Dinge (Türen, Trage, Decke, Gerät), rechnet Plätze und Griffe daraus und räumt bei einem Abbruch auf. Er kennt weder Verkehr noch Fahndung:
## Wagen und Leute gibt `WantedSystem` hinein (`setup`), Ergebnisse kommen über `on_event` zurück.

const B := preload("res://scripts/rescue/rescue_balance.gd")
const Kit := preload("res://scripts/rescue/rescue_kit.gd")
const Tasks := preload("res://scripts/rescue/rescue_tasks.gd")

signal happened(what: String, job: RescueJob)      # "revived", "covered", "loaded", "aborted:<Grund>", "done"

var kind := "ems"
var _model := ""
var plan := ""
var world: Node3D
var car_xf: Callable                       # -> Transform3D des Wagens (vorn −Z)
var car_node: Callable                     # -> Node3D (Körper im Bild) oder null
var hl := 3.0
var hw := 1.05
var car: RescueCar
var crew: Array[RescueActor] = []
var patient: RescuePatient
var stretcher: RescueStretcher
var fire = null                            # Einsatzteil der Feuerwehr (`RescueFire`), sonst null
var things := {}                           # Ding -> 0..1
var props := {}                            # Gerät -> Node3D
var phase_i := -1
var time := 0.0
var done := false
var aborted := ""
var side := 1.0                            # Seite des Verletzten, auf der die Trage steht (+1 = seine linke)
var pressing := false
var misses := 0                            # Schritte, die nicht sauber zu Ende gingen (Prüfung)
var missed_steps: Array = []
var pushed := 0.0                          # s ohne Kollision geschoben (Prüfung)
var grips := {}                            # Griff -> größter Abstand der Hand (Prüfung)
var history: Array = []                    # [Phase, Zeit]
var wound_at := "DEF-spine.002"
var _pat := Transform3D.IDENTITY           # Lage des Verletzten, bleibt gültig, wenn er aufsteht
var _way: PackedVector3Array = PackedVector3Array()
var _yaws := PackedFloat32Array()
var _way_len := 0.0
var _gone := 0.0
var _tempo := 0.0
var _zone: Zone
var _press_t := 0.0
var _bed_xf := Transform3D.IDENTITY
var _bed_from := Transform3D.IDENTITY
var _sheet: Node3D
var _sheet_given := false
var _bandage: Node3D
var _pads: Array[Node3D] = []


func setup(o: Dictionary) -> void:
	kind = o.get("kind", "ems")
	world = o["world"]
	car_xf = o["car_xf"]
	car_node = o["car_node"]
	hl = o["hl"]
	hw = o["hw"]
	plan = o["plan"]
	_model = o.get("model", "")
	car = RescueCar.new()
	car.setup(_model, hl)
	for k in ["door_l", "door_r", "slide", "way", "low", "lift", "lay", "sheet", "awake", "crouch", "shutter_rear", "shutter_side", "roll", "fire"]:
		things[k] = 0.0
	if o.get("patient") != null:
		patient = RescuePatient.new()
		patient.take(o["patient"])
		_pat = _lying_frame()
		if not (patient.ped.wound_parts as Array).is_empty():
			wound_at = _wound_bone(String(patient.ped.wound_parts[0]))
	if o.get("sheet") != null and is_instance_valid(o["sheet"]):     # Abholen: Das Tuch liegt schon und kommt mit auf die Trage
		_sheet = o["sheet"]
		_sheet_given = true
		things["sheet"] = 1.0
	if plan == "collect" and patient != null:
		patient.lay(1.0)                                   # nach dem kurzen Ablauf liegt er noch, wie er gefallen ist
		_pat = patient.frame()
		if _sheet is RescueCloth:
			(_sheet as RescueCloth).drape(RescueCloth.bones_of(patient.ped, _pat))
	_attach_car()
	if kind == "ems":
		for p: Array in [["Defi", "bay_l"], ["Rucksack", "bay_r"]]:
			_make_prop(p[0], place(p[1]))
		stretcher = RescueStretcher.new()
		world.add_child(stretcher)
		_place_bed()
		if Tasks.NEEDS_BED.has(plan) and not _plan_bed():
			plan = Tasks.NEEDS_BED[plan]
	if patient != null and not (_can_pass() and _reachable()):
		plan = ""
	if kind == "fire":
		fire = RescueFire.new()
		fire.setup(self, o["fire"])
		if fire.target.size() <= 0.5 and fire.place(true):
			plan = "extinguisher"
		elif not fire.place(false):
			plan = ""
		for p: Array in ([["Loescher", "box_ext"]] if plan == "extinguisher" else [["Strahlrohr", "box_nozzle"]]) + [["Kegel_0", "box_cone_0"], ["Kegel_1", "box_cone_1"]]:
			_make_prop(p[0], place(p[1]))
	_zone = Zone.new()
	_zone.job = self
	world.add_child(_zone)
	_zone.add_to_group("road_obstacles")
	var roles := ["a", "b"]
	for k in (o["crew"] as Array).size():
		var a := RescueActor.new()
		a.setup(self, o["crew"][k], roles[k])
		crew.append(a)
	if plan == "":
		abort("platz")


func _wound_bone(part: String) -> String:
	return {"head": "DEF-neck", "chest": "DEF-spine.002", "belly": "DEF-spine.001", "arm": "DEF-upper_arm.L", "leg": "DEF-thigh.L"}.get(part, "DEF-spine.002")


func phases() -> Array:
	return Tasks.PLANS.get(plan, [])


func phase() -> String:
	return phases()[phase_i] if phase_i >= 0 and phase_i < phases().size() else ""


func value(thing: String) -> float:
	return float(things.get(thing, 0.0))


# --- Takt -----------------------------------------------------------------------------------------------------------------

func tick(delta: float) -> void:
	if done:
		return
	time += delta
	if crew.size() < 2:
		abort("mannschaft")
		return
	for a in crew:
		if not a.ok():
			abort("mannschaft")
			return
	if patient != null and value("awake") <= 0.0 and not patient.ok():
		abort("verletzter")
		return
	if patient != null and value("awake") <= 0.0:
		patient.ped.state_time = 0.0
	if patient != null and not patient.dead and patient.ped.dead and value("awake") <= 0.0:
		patient.dead = true
		if value("lift") <= 0.0 and plan in ["patch", "transport", "revive"]:
			_switch("cover")                                  # er ist währenddessen gestorben
	if time > B.JOB_TIMEOUT:
		abort("zeit")
		return
	_attach_car()
	if pressing:
		_press_t += delta
	_tick_things(delta)
	if fire != null:
		fire.tick(delta)
	var all := true
	for a in crew:
		all = all and a.idle()
	if all:
		_next_phase()


func _next_phase() -> void:
	phase_i += 1
	if phase_i >= phases().size():
		finish()
		return
	history.append([phase(), time])
	if phase() == "push_there" or phase() == "push_back":
		_tempo = 0.0
	for a in crew:
		a.begin((Tasks.PHASES[phase()] as Dictionary)[a.role])


## Mitten im Ablauf eine andere Aufgabe: ab der ersten Phase, die sie nicht schon hinter sich hat
func _switch(to: String) -> void:
	var had: Array = phases().slice(0, maxi(phase_i, 0))
	plan = to
	phase_i = -1
	for k in phases().size():
		if phases()[k] in had:
			phase_i = k
	for a in crew:
		a.pose.free_hands()
		a.begin([])


func press_wave() -> float:
	return maxf(sin(_press_t * TAU * B.PRESS_RATE), 0.0)


func partner_ready(me: RescueActor, thing: String, waited: float) -> bool:
	for a in crew:
		if a != me and not a.ready_for(thing) and waited < B.SYNC_TIMEOUT * 0.4 and _shares(a, thing):
			return false
	return true


func _shares(a: RescueActor, thing: String) -> bool:
	for k in range(maxi(a.i, 0), a.steps.size()):
		if (a.steps[k] as Dictionary).get("thing", "") == thing:
			return true
	return false


## Ding weiterbewegen, gleichmäßig über `secs` (weich an und aus)
func advance(thing: String, to: float, secs: float, delta: float) -> void:
	if thing == "way":
		_advance_way(to, delta)
		return
	if thing == "roll":
		secs = clampf(fire.full / B.ROLL_RATE, 3.0, 12.0)
	var key := "t_" + thing
	if not things.has(key):
		things[key] = 0.0
		things["f_" + thing] = value(thing)
	things[key] = float(things[key]) + delta / maxf(secs, 0.05)
	var k := minf(float(things[key]), 1.0)
	_set_thing(thing, lerpf(float(things["f_" + thing]), to, PoseLib.smooth01(k)))
	if k >= 1.0:
		force(thing, to)


## Ist das Ding noch unterwegs? (Erst am Ende rastet es genau ein)
func moving(thing: String) -> bool:
	return things.has("t_" + thing)


func force(thing: String, to: float) -> void:
	_set_thing(thing, to)
	things.erase("t_" + thing)
	things.erase("f_" + thing)
	if thing == "way":
		_gone = _way_len * to
		_place_bed()


func _set_thing(thing: String, v: float) -> void:
	things[thing] = v
	match thing:
		"door_l", "door_r":
			car.set_open(thing, v)
		"shutter_rear", "shutter_side":
			car.set_open(thing, v)
			for n: String in props:                          # was im Fach liegt, sieht man erst, wenn es offen ist
				var p := prop(n)
				if p != null and not p.visible and v > 0.03:
					p.visible = true
		"roll":
			fire.thing(thing, v)
		"lay":
			if patient != null:
				patient.lay(v)
				_pat = patient.frame()
		"lift":
			things["crouch"] = 1.0 - smoothstep(0.45, 1.0, v) * 0.6
		"slide", "low":
			_place_bed()


func _tick_things(delta: float) -> void:
	if stretcher != null:
		_place_bed()
		stretcher.roll()
		_place_patient()
	if patient != null and value("awake") > 0.0 and value("awake") < 1.0:
		var up: bool = not is_instance_valid(patient.ped) or not (patient.ped.state in [Pedestrian.State.KO, Pedestrian.State.GETUP])
		things["awake"] = 1.0 if up else 0.5
	if patient == null:
		return
	if value("lift") <= 0.0 and phase() == "lift":
		things["crouch"] = move_toward(value("crouch"), 1.0, delta * 1.2) if _all_at_goal() else value("crouch")
	elif phase() != "lift":
		things["crouch"] = 0.0
	if _sheet != null:
		_lay_sheet()
	if fire == null and _bandage != null and is_instance_valid(patient.ped):
		_bandage.global_position = patient.bone(wound_at) if value("awake") <= 0.0 else _bandage.global_position


func _all_at_goal() -> bool:
	for a in crew:
		if not a.at_goal() or a.step().get("do", "") == "go":
			return false
	return true


# --- Lage der Dinge -------------------------------------------------------------------------------------------------------

## Sperrfläche hinter dem Heck für den Verkehr (Gruppe `road_obstacles`)
class Zone extends Node3D:
	var job
	func obstacle_info() -> Dictionary:
		if job == null or job.done:
			return {}
		var f: Transform3D = job.frame("rear")
		var p := f * Vector3(0, 0, 2.5)
		return {"pos": Vector2(p.x, p.z), "dir": Vector2(-f.basis.z.x, -f.basis.z.z).normalized(), "hl": 2.6, "hw": 1.2, "kind": "rescue"}


static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _attach_car() -> void:
	var n: Variant = car_node.call()
	if not is_instance_valid(car):                      # der Körper des Wagens wurde gewechselt oder ausgeblendet: Teile neu anhängen
		car = RescueCar.new()
		car.setup(_model, hl)
		for d: String in car.open.keys():
			car.set_open(d, value(d))
	if n != null and is_instance_valid(n) and n != car.get_parent():
		car.attach(n)
	elif car.get_parent() == null:
		world.add_child(car)
	if n == null or not is_instance_valid(n):
		car.global_transform = car_xf.call()


func frame(f: String) -> Transform3D:
	var c: Transform3D = car_xf.call()
	match f:
		"rear":
			return c * Transform3D(Basis.IDENTITY, Vector3(0, 0, hl))
		"zone":
			return c * Transform3D(Basis.IDENTITY, Vector3(0, 0, hl))
		"cab":
			return c * Transform3D(Basis.IDENTITY, Vector3(0, 0, -hl * 0.45))
		"door_l", "door_r":
			return c * car.hinge(f)
		"pat", "work":
			return patient.frame() if patient != null and value("awake") <= 0.0 and patient.laid else _pat
		"bed", "bed_m":
			return stretcher.global_transform
		"sheet":
			return frame("pat") * Transform3D(Basis.IDENTITY, Vector3(0, 0, _sheet_edge()))
	return fire.frame(f) if fire != null else c


func _mirror(f: String) -> float:
	return -side if f == "work" else (side if f == "bed_m" else 1.0)


func spot(n: String) -> Dictionary:
	var s: Array = Tasks.SPOTS[n]
	var f := frame(s[0])
	var m := _mirror(s[0])
	var p: Vector3 = s[1]
	if s[0] == "cab":
		p.x += hw * signf(p.x)
	p.x *= m
	var at := f * p
	var way := f.basis * (Basis(Vector3.UP, deg_to_rad(float(s[2])) * m) * Vector3(0, 0, 1))
	return {"at": Vector3(at.x, 0, at.z), "yaw": atan2(way.x, way.z)}


func grip(n: String, who: RescueActor) -> Dictionary:
	var g: Array = Tasks.GRIPS[n]
	var f := String(g[0])
	var at := Vector3.ZERO
	if f.begins_with("bone:"):
		var b := f.substr(5)
		if b.ends_with(".near"):
			var l := patient.bone(b.replace(".near", ".L"))
			var r := patient.bone(b.replace(".near", ".R"))
			b = b.replace(".near", ".L" if flat(l, who.ped.global_position) < flat(r, who.ped.global_position) else ".R")
		at = patient.bone(b) + frame("pat").basis * (g[1] as Vector3)
		if n.begins_with("chest") and pressing:
			at.y -= B.PRESS_DEPTH * press_wave()
	elif f == "wound":
		at = patient.bone(wound_at) + Vector3(0, 0.09, 0) + frame("pat").basis * Vector3(0, 0, (g[1] as Vector3).z)
	elif f.begins_with("prop:"):
		var p := prop(f.substr(5))
		at = p.global_transform * Kit.point(f.substr(5), String(g[1])) if p != null else who.ped.global_position + Vector3.UP
	elif f == "sheet":
		var fr := frame("sheet")
		var sx := signf((fr.affine_inverse() * who.ped.global_position).x)
		at = fr * Vector3(0.34 * sx, RescueCloth.HOLD, 0)
	elif f in ["door_l", "door_r"]:
		at = frame(f) * _door_grip(f)
	elif f in ["bed", "bed_m"]:
		var q: Vector3 = g[1]
		q.x *= _mirror(f)
		at = frame(f) * (q + Vector3(0, stretcher.bed, 0))
	elif fire != null:
		return fire.grip(n, who)
	return {"at": at, "style": g[2]}


func _door_grip(f: String) -> Vector3:
	var d: Dictionary = Kit.points().get("rettungswagen", {})
	var l := f == "door_l"
	var p := Kit.vec((d.get("griff_aussen_knoten", {}) as Dictionary).get("l" if l else "r"), Vector3(0.735 if l else -0.735, 1.42, 0.014))
	return p


func place(n: String) -> Transform3D:
	var s: Array = Tasks.PLACES[n]
	var f := frame(s[0])
	var m := _mirror(s[0])
	var p: Vector3 = s[1]
	p.x *= m
	var at := f * p
	if p.y < 0.3:
		at.y = _ground(at) + p.y
	return Transform3D(Basis(Vector3.UP, f.basis.get_euler().y + deg_to_rad(float(s[2])) * m), at)


func _ground(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.2, 0), p + Vector3(0, -1.5, 0), 1)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(q)
	return (hit["position"] as Vector3).y if not hit.is_empty() else 0.0


# --- Gerät ----------------------------------------------------------------------------------------------------------------

## "Kegel_1" ist der zweite Kegel: Modell und Griffpunkte heißen "Kegel"
static func model_of(n: String) -> String:
	return n.get_slice("_", 0) if n.begins_with("Kegel") else n


func _make_prop(n: String, xf: Transform3D) -> Node3D:
	var p := Kit.make(model_of(n))
	world.add_child(p)
	p.global_transform = xf
	p.visible = not xf.origin.y > 0.4 or car.any_open()
	props[n] = p
	return p


func prop(n: String) -> Node3D:
	var p: Variant = props.get(n)
	return p if p != null and is_instance_valid(p) else null


func prop_grip(n: String) -> Vector3:
	return Kit.point(model_of(n), "griff", Vector3(0, 0.2, 0) if n == "Schlauchrolle" else Vector3(0, 0.3, 0))


func prop_turn(n: String) -> Basis:
	return {"Rucksack": Basis(Vector3.UP, PI * 0.5), "Defi": Basis(Vector3.UP, PI * 0.5), "Strahlrohr": Basis(Vector3.UP, PI)}.get(n, Basis.IDENTITY)


func lifted(n: String) -> void:
	props[n].visible = true


func settle_prop(n: String, xf: Transform3D) -> void:
	var p := prop(n)
	if p == null:
		return
	var tw := p.create_tween()
	tw.tween_property(p, "global_transform", xf, 0.16)


func note_grip(_role: String, n: String, err: float) -> void:
	grips[n] = maxf(float(grips.get(n, 0.0)), err)


# --- Ereignisse aus den Schritten -------------------------------------------------------------------------------------------

func call_event(what: String, who: RescueActor) -> void:
	match what:
		"open_bag", "close_bag":
			var bag := prop("Rucksack")
			if bag != null:
				var n := "Rucksack_Offen" if what == "open_bag" else "Rucksack"
				(bag as MeshInstance3D).mesh = (Kit.make(n) as MeshInstance3D).mesh
		"bandaged":
			_bandage = Kit.make("Verband")
			world.add_child(_bandage)
			_bandage.global_transform = Transform3D(Basis(Vector3.UP, _pat.basis.get_euler().y), patient.bone(wound_at) + Vector3(0, 0.08, 0))
		"pads":
			for x in [Vector3(-0.09, 0.13, -0.06), Vector3(0.12, 0.12, 0.14)]:
				var e := Kit.make("Elektrode")
				world.add_child(e)
				e.global_transform = Transform3D(_pat.basis, patient.bone("DEF-spine.003") + _pat.basis * x)
				_pads.append(e)
		"mask", "mask_off":
			var m := prop("Beutel")
			if m == null and what == "mask":
				m = _make_prop("Beutel", Transform3D(_pat.basis, patient.bone("DEF-head") + Vector3(0, 0.22, 0)))
				m.visible = true
			elif m != null and what == "mask_off":
				m.queue_free()
				props.erase("Beutel")
		"straps":
			stretcher.belt(true, null if patient.dead else patient.ped)
			_drop_extras()
		"sheet":
			_sheet = RescueCloth.over(patient.ped, frame("pat"), 0.0)
			world.add_child(_sheet)
			_lay_sheet()
		"wake":
			_drop_extras()
			patient.release()
			things["awake"] = 0.5
			var was := patient.keep()
			happened.emit("revived", self)
			patient.rise(was)
		"covered", "pulse":
			happened.emit(what, self)
		_:
			if fire != null:
				fire.call_event(what, who)


func _drop_extras() -> void:
	if _bandage != null and is_instance_valid(_bandage):
		_bandage.queue_free()
	_bandage = null
	for e in _pads:
		if is_instance_valid(e):
			e.queue_free()
	_pads.clear()


## Tuch über den Toten: Die Kante wandert von den Füßen zum Kopf
func _sheet_edge() -> float:
	return (_sheet as RescueCloth).edge(value("sheet")) if _sheet is RescueCloth else 1.0


func _lay_sheet() -> void:
	_sheet.global_transform = frame("pat")
	(_sheet as RescueCloth).spread(value("sheet"))


func take_sheet() -> Node3D:
	var s := _sheet
	_sheet = null
	return s


## Ein Schritt ging nicht auf (gemerkt für die Prüfung)
func missed(a: RescueActor) -> void:
	misses += 1
	missed_steps.append("%s/%s %s" % [phase(), a.role, a.step()])


## So lange braucht die Trage höchstens für ihren Weg (für die Fristen der Schritte)
func way_time() -> float:
	return _way_len / B.BED_SLOW


# --- Trage ----------------------------------------------------------------------------------------------------------------

## Trage setzen: im Wagen, auf dem Weg heraus oder auf ihrem Weg zum Verletzten
func _place_bed() -> void:
	var rear := frame("rear")
	var s := value("slide")
	var bed := lerpf(B.BED_HIGH, B.BED_LOW, value("low"))
	stretcher.bed = bed
	if _way.size() > 1 and s >= 1.0:
		_bed_xf = _on_way(_gone)
	else:
		var z := lerpf(-1.25, B.BED_OUT, s)
		var p := rear * Vector3(0, 0, z)
		p.y = lerpf(rear.origin.y, _ground(rear * Vector3(0, 0, B.BED_OUT)), s)
		_bed_xf = Transform3D(rear.basis, p)
	stretcher.folded = 1.0 - smoothstep(0.52, 0.86, s)
	stretcher.global_transform = _bed_xf
	stretcher.visible = s > 0.0 or car.any_open()
	stretcher.pose()


func _on_way(d: float) -> Transform3D:
	var f := clampf(d / 0.1, 0.0, _way.size() - 1.001)
	var k := int(f)
	var p := _way[k].lerp(_way[k + 1], f - k)
	var yaw := lerp_angle(_yaws[k], _yaws[k + 1], f - k)
	return Transform3D(Basis(Vector3.UP, yaw), p)


func _advance_way(to: float, delta: float) -> void:
	var left := absf(_way_len * to - _gone)
	var top: float = B.BED_SPEED_LOADED if value("lift") > 0.5 else B.BED_SPEED
	# in der Kurve langsamer, und keiner lässt den anderen zurück
	var k := clampi(int(_gone / 0.1), 0, _yaws.size() - 2)
	var bend := 0.0
	for j in range(maxi(k - 3, 0), mini(k + 4, _yaws.size() - 1)):
		bend = maxf(bend, absf(angle_difference(_yaws[j], _yaws[j + 1])) / 0.1)
	top = minf(top, B.BED_TURN / maxf(bend, 0.01))
	var here := _on_way(_gone)
	var ahead := _on_way(_gone + 0.25 * signf(_way_len * to - _gone))
	for p: Vector3 in [Vector3(0, 0, 1.5), Vector3(0, 0, -1.5), Vector3(0.6, 0, 0.7), Vector3(0.6, 0, -0.7)]:
		var out := flat(here * p, ahead * p)
		if out > 0.262:                                       # hier wird geschwenkt
			top = minf(top, maxf(B.BED_STEP * 0.25 / out, 0.25))
	var lag := 0.0
	for a in crew:
		if not a.goal.is_empty():
			lag = maxf(lag, flat(a.ped.global_position, a.goal["at"]))
	top *= clampf(1.25 - lag * 1.6, 0.0, 1.0)
	top = minf(top, sqrt(2.0 * 0.7 * left) + 0.03)
	_tempo = move_toward(_tempo, top, (0.9 if top > _tempo else 2.5) * delta)
	_gone = move_toward(_gone, _way_len * to, _tempo * delta)
	things["way"] = _gone / maxf(_way_len, 0.01)
	if left < 0.004:
		force("way", to)


func _place_patient() -> void:
	if patient == null or not patient.ok():
		return
	var v := value("lift")
	if v <= 0.0:
		return
	if _bed_from == Transform3D.IDENTITY:
		_bed_from = patient.frame()
	var goal := stretcher.surface()
	var k := smoothstep(0.2, 0.8, v)
	var up := smoothstep(0.0, 0.35, v) * 0.16 * (1.0 - smoothstep(0.75, 1.0, v))
	var p := _bed_from.origin.lerp(goal.origin, k)
	p.y = lerpf(_bed_from.origin.y, goal.origin.y, smoothstep(0.0, 0.45, v)) + up
	patient.put(Transform3D(Basis(_bed_from.basis.get_rotation_quaternion().slerp(goal.basis.get_rotation_quaternion(), k)), p))
	if _sheet != null and value("sheet") >= 1.0:
		_lay_sheet()


## Weg der Trage planen: hinter dem Wagen heraus, am Wagen vorbei, neben den Verletzten. false = kein Platz.
func _plan_bed() -> bool:
	var rear := frame("rear")
	if patient == null or flat(rear.origin, _pat.origin) > B.SPOT_MAX_AWAY:
		return false
	var start := rear * Vector3(0, 0, B.BED_OUT)
	if not _bed_free(Transform3D(rear.basis, rear * Vector3(0, 0, B.BED_OUT + 0.3))):
		return false
	var lying := _lying_frame()
	var best := {}
	for s in [1.0, -1.0]:
		var park := lying * Transform3D(Basis.IDENTITY, Vector3(s * B.BED_SIDE, 0, 0))
		park.origin.y = _ground(park.origin)
		if not _bed_free(park):
			continue
		var points := route(start + rear.basis.z * 0.6, park.origin)
		points.insert(0, start)
		_sample(points, rear.basis.get_euler().y, park.basis.get_euler().y)
		var bad := 0
		for k in range(4, _way.size() - 6, 5):
			if not _bed_free(_on_way(k * 0.1)):
				bad += 1
		var cost := _way_len + bad * 6.0
		if bad <= 1 and (best.is_empty() or cost < float(best["cost"])):
			best = {"cost": cost, "side": s, "way": _way, "yaws": _yaws, "len": _way_len}
	if best.is_empty():
		_way = PackedVector3Array()
		return false
	side = best["side"]
	_way = best["way"]
	_yaws = best["yaws"]
	_way_len = best["len"]
	_gone = 0.0
	return true


## So wird er liegen, wenn er auf den Rücken gedreht ist (Hüfte bleibt, Kopf nach −Z)
func _lying_frame() -> Transform3D:
	var hips := patient.bone("DEF-hips")
	var head := patient.bone("DEF-head")
	var dir := Vector3(head.x - hips.x, 0, head.z - hips.z)
	var yaw := atan2(-dir.x, -dir.z) if dir.length() > 0.05 else patient.ped.look_yaw
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(hips.x, patient.ped.global_position.y, hips.z))


## Punkte alle 10 cm, dazu die Richtung der Trage: Sie zieht wie ein Wagen hinterher und schwenkt am Ende neben den Verletzten.
func _sample(points: PackedVector3Array, yaw0: float, yaw1: float) -> void:
	var smooth := points
	for turn in 2:
		var next := PackedVector3Array([smooth[0]])
		for k in smooth.size() - 1:
			next.append(smooth[k].lerp(smooth[k + 1], 0.25))
			next.append(smooth[k].lerp(smooth[k + 1], 0.75))
		next.append(smooth[smooth.size() - 1])
		smooth = next
	_way = PackedVector3Array([smooth[0]])
	var carry := 0.0
	for k in smooth.size() - 1:
		var a := smooth[k]
		var b := smooth[k + 1]
		var l := flat(a, b)
		var d := 0.1 - carry
		while d <= l:
			_way.append(a.lerp(b, d / maxf(l, 0.0001)))
			d += 0.1
		carry = fmod(carry + l, 0.1)
	_way.append(smooth[smooth.size() - 1])
	var n := _way.size()
	_way_len = (n - 1) * 0.1
	_yaws = PackedFloat32Array()
	_yaws.resize(n)
	var tail := _way[0] - Basis(Vector3.UP, yaw0).z * 0.9
	for k in n:
		var to := _way[k] - tail
		to.y = 0.0
		if to.length() > 0.01:
			tail = _way[k] - to.normalized() * 0.9
		_yaws[k] = atan2(to.x, to.z)
	var turn_len := clampf(absf(angle_difference(_yaws[n - 1], yaw1)) / 1.1, 1.0, 4.0)
	var from := maxi(n - 1 - int(turn_len / 0.1), 0)
	for k in range(from, n):
		_yaws[k] = lerp_angle(_yaws[k], yaw1, smoothstep(0.0, 1.0, float(k - from) / maxf(n - 1 - from, 1)))
	for k in n:
		_way[k].y = lerpf(_ground(_way[k] - Basis(Vector3.UP, _yaws[k]).z * 0.5), _ground(_way[k] + Basis(Vector3.UP, _yaws[k]).z * 0.5), 0.5)
	var ys := PackedFloat32Array()
	for k in n:
		var sum := 0.0
		for j in range(-4, 5):
			sum += _way[clampi(k + j, 0, n - 1)].y
		ys.append(sum / 9.0)
	for k in n:
		_way[k].y = ys[k]


func _bed_free(xf: Transform3D) -> bool:
	return _box_free(xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.72, 0)), Vector3(B.BED_HALF.x * 2.0, 0.7, B.BED_HALF.y * 2.0))


## Liegt der Verletzte vor oder neben dem Wagen, muss man auf wenigstens einer Seite an ihm vorbeikommen.
func _can_pass() -> bool:
	var xf: Transform3D = car_xf.call()
	var rear := frame("rear")
	var doors := false                                              # wenigstens eine Hecktür muss ganz aufgehen
	for s: float in [1.0, -1.0]:
		doors = doors or _box_free(rear * Transform3D(Basis.IDENTITY, Vector3(s * 1.2, 1.0, 0.55)), Vector3(0.5, 1.0, 0.6))
	if not doors:
		return false
	if (xf.affine_inverse() * _pat.origin).z > hl:
		return true
	for s: float in [1.0, -1.0]:
		var at := xf * Transform3D(Basis.IDENTITY, Vector3(s * (hw + 0.05 + B.PASS.x * 0.5), 0, 0))
		at.origin.y = _ground(at.origin) + 0.4 + B.PASS.y * 0.5
		if _box_free(at, Vector3(B.PASS.x, B.PASS.y, hl * 2.0)):
			return true
	return false


## Kann hier jemand stehen, ohne in etwas zu stecken?
func stand_free(at: Vector3) -> bool:
	var l: Vector3 = (car_xf.call() as Transform3D).affine_inverse() * at
	if absf(l.x) < hw + 0.2 and absf(l.z) < hl + 0.2:
		return false                                                # im eigenen Wagen
	return _box_free(Transform3D(Basis.IDENTITY, at + Vector3(0, 1.0, 0)), Vector3(0.4, 1.0, 0.4))


## Führt vom Heck ein Weg zum Verletzten? (Auf den Bahnsteig oder hinter einen Zaun kommt man oft nicht)
func _reachable() -> bool:
	var from := frame("rear").origin
	if flat(from, _pat.origin) < 6.0:
		return true
	var map := world.get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return true
	var p := NavigationServer3D.map_get_path(map, from, _pat.origin, true, Pedestrian.NAV_ALL)
	return p.size() > 1 and p[p.size() - 1].distance_to(_pat.origin) < 2.0


func _box_free(xf: Transform3D, size: Vector3) -> bool:
	var box := BoxShape3D.new()
	box.size = size
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.transform = xf
	q.collision_mask = 1 | 4
	var own: Variant = car_node.call()
	if own is CollisionObject3D:
		q.exclude = [(own as CollisionObject3D).get_rid()]
	return world.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


# --- Wege -----------------------------------------------------------------------------------------------------------------

## Weg zu Fuß: über das Netz, um den eigenen Wagen (und die Trage) herum statt hindurch
func route(from: Vector3, to: Vector3) -> PackedVector3Array:
	var pts := PackedVector3Array([from])
	if flat(from, to) > 4.0:
		var map := world.get_world_3d().navigation_map
		if NavigationServer3D.map_get_iteration_id(map) > 0:
			var p := NavigationServer3D.map_get_path(map, from, to, true, Pedestrian.NAV_ALL)
			if p.size() > 1 and flat(p[p.size() - 1], to) < 2.5:
				var inv := (car_xf.call() as Transform3D).affine_inverse()
				for k in range(1, p.size() - 1):                    # das Netz kennt den Wagen nicht: Punkte in ihm oder dicht daran fallen weg
					var l := inv * p[k]
					if absf(l.x) > hw + B.CAR_GAP or absf(l.z) > hl + B.CAR_GAP:
						pts.append(p[k])
	pts.append(to)
	var out := PackedVector3Array([pts[0]])
	for k in pts.size() - 1:
		for c in _around(out[out.size() - 1], pts[k + 1]):
			out.append(c)
		out.append(pts[k + 1])
	return out


## Ecken, um die man gehen muss, damit die Strecke nicht durch den Wagen führt
func _around(a: Vector3, b: Vector3) -> Array:
	var c: Transform3D = car_xf.call()
	var inv := c.affine_inverse()
	var la := inv * a
	var lb := inv * b
	var hx := hw + B.CAR_GAP
	var hz := hl + B.CAR_GAP
	var pa := Vector2(la.x, la.z)
	var pb := Vector2(lb.x, lb.z)
	if not _cuts(pa, pb, hx - 0.12, hz - 0.12):
		return []
	var corners: Array[Vector2] = [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]
	var best: Array = []
	var cost := INF
	for i in 4:
		for dir in [1, -1]:
			var chain: Array[Vector2] = []
			for n in 3:
				chain.append(corners[posmod(i + dir * n, 4)])
				var l := pa.distance_to(chain[0]) + chain[-1].distance_to(pb)
				for k in chain.size() - 1:
					l += chain[k].distance_to(chain[k + 1])
				if l < cost and not _cuts(pa, chain[0], hx - 0.12, hz - 0.12) and not _cuts(chain[-1], pb, hx - 0.12, hz - 0.12):
					cost = l
					best = chain.duplicate()
	var out: Array = []
	for p: Vector2 in best:
		out.append(c * Vector3(p.x, 0, p.y))
	return out


static func _cuts(a: Vector2, b: Vector2, hx: float, hz: float) -> bool:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	for ax in 2:
		var h := hx if ax == 0 else hz
		if absf(d[ax]) < 0.0001:
			if absf(a[ax]) >= h:
				return false
			continue
		var u := (-h - a[ax]) / d[ax]
		var v := (h - a[ax]) / d[ax]
		t0 = maxf(t0, minf(u, v))
		t1 = minf(t1, maxf(u, v))
	return t1 - t0 > 0.02


# --- Ende -----------------------------------------------------------------------------------------------------------------

func finish() -> void:
	if done:
		return
	done = true
	if patient != null:
		patient.release()                                         # ab hier gehört er wieder sich selbst (oder dem Tuch bis zum Abholen)
	if patient != null and value("lift") >= 1.0 and is_instance_valid(patient.ped):
		happened.emit("loaded", self)
	_clean(false)
	happened.emit("done", self)


## Abbruch: Alle sind frei, der Verletzte liegt wieder für sich, Gerät bleibt eine Weile liegen, der Wagen schließt sich.
func abort(why: String) -> void:
	if done:
		return
	done = true
	aborted = why
	if patient != null and is_instance_valid(patient.ped) and patient.ped.climber == patient:
		if value("lift") > 0.0:                               # von der Trage auf den Boden daneben
			var f := _bed_from if _bed_from != Transform3D.IDENTITY else patient.frame()
			f.origin.y = _ground(f.origin)
			patient.put(f)
			if _sheet != null and is_instance_valid(_sheet):
				_lay_sheet()
		patient.ped.remove_meta("ems_done")
		patient.release()
	_clean(true)
	happened.emit("aborted:" + why, self)


func _clean(keep: bool) -> void:
	if _zone != null and is_instance_valid(_zone):
		_zone.remove_from_group("road_obstacles")
		_zone.queue_free()
	for a in crew:
		for slot: String in a.pose.carry.keys():
			var n := a.pose.detach(slot)
			if n != null and keep:
				n.global_position.y = _ground(n.global_position)
		a.release()
	_drop_extras()
	if fire != null:
		fire.clean(keep)
	var left: Array = props.values()
	if stretcher != null:
		left.append(stretcher)
	if keep and _sheet_given:
		_sheet = null
	if _sheet != null:
		left.append(_sheet)
	for n: Variant in left:
		if n == null or not is_instance_valid(n):
			continue
		var node := n as Node3D
		var out := node.visible and node.global_position.y < 0.5 and flat(node.global_position, frame("rear").origin) > 0.9
		if keep and (out or (fire != null and flat(node.global_position, frame("side").origin) > 1.2 and node.visible and node.global_position.y < 0.5)):
			node.get_tree().create_timer(B.LOOSE_KEEP).timeout.connect(node.queue_free)
		else:
			node.queue_free()
	props.clear()
	stretcher = null
	if car != null and is_instance_valid(car):
		if keep and car.any_open():
			for d in car.open:
				car.set_open(d, 0.0)
		car.detach()


## Das Tuch bleibt nach der Abfahrt liegen: Der Einsatzleiter übernimmt es (bis zum Abholen)
func leave_sheet() -> Node3D:
	return take_sheet()
