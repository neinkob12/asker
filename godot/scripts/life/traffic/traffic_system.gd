class_name TrafficSystem
extends Node3D
## Straßenverkehr (Auftrag 54): Autos, Busse, Räder und Roller fahren von allein. Dieses System verbindet die Rechnung
## (`TrafficSim`, reine Daten, feste Schritte) mit der Welt: Fahrzeug-Körper (`TrafficBody`), Hindernisse (Spieler, Passanten,
## Spielerauto), Bahn-Abfrage, Hupe und Motorbrummen, Autodiebstahl (`take_over`) und Zusammenstöße.
## Eingehängt von `main.gd` über `SYSTEMS`; Start-Argumente: `--traffic=0` (aus), `--traffic_seed=7`.
## Aufbau, Stellwerte und Grenzen: docs/verkehr.md.

const B := preload("res://scripts/life/traffic/traffic_balance.gd")
const ENGINE_VOICES := 4                  # so viele Motoren brummen gleichzeitig (die nächsten)
const ENGINE_RANGE := 28.0
const PED_SCAN := 0.2                     # Passanten als Hindernisse alle so viele Sekunden einlesen
const PED_RANGE := 100.0                 # weiter als `ImpactBalance.TRAFFIC_RANGE`: Wen ein Wagen trifft, den muss sein Fahrer auch sehen können
const PED_AHEAD := 1.0                    # so weit (s) denkt ein Fahrer den Weg eines Menschen auf der Fahrbahn voraus
const HOLD_RANGE := 110.0                # Übergänge, an denen jemand geht, gelten weiter als einzelne Leute (es sind wenige)
const CROSS_SCAN := 70.0                 # so weit schaut, wer über die Straße will (Auftrag 56)
const CAR_RANGE := 160.0                   # stehen gelassene Autos des Spielers zählen so weit
const HIT_SPEED := 3.0                    # ab diesem Tempo trifft ein Fahrzeug den Spieler zu Fuß
const HIT_DAMAGE_PER_MS := 6.0            # Schaden je m/s
const HIT_COOLDOWN := 1.2
static var RAM_LIGHT := ContactRules.from("car", "rider", "throw")    # Räder und Roller halten nie ein Auto auf (Auftrag 65)
const RAM_LOOK := 2.6                     # so viele Physikschritte vor der Berührung fallen sie
static var RAM_SPEED := ContactRules.from("car", "car", "dent")       # so viel Annäherungstempo braucht ein Stoß des Spielerautos, damit der Wagen liegen bleibt
const DRIVER_ATTACK_SHARE := 0.62         # so viele Fahrer gehen auf den Dieb los, der Rest flucht und rennt
const SEEN_RANGE := 130.0                  # m
const REFRESH_TRAM := 1.0
const SAVE_ID := "traffic"

var game: Node
var net: TrafficNet
var sim: TrafficSim
var enabled := false
var bus_pax: TrafficBusPax                # Fahrgäste an den Bushaltestellen (Auftrag 56)
const SHOT_AT_PACE := 1.4                 # Auftrag 67: so viel schneller fährt, wer beschossen wurde
const PANIC_BRAKE := 7.0                  # m/s²: ein getroffener Fahrer steigt voll auf die Bremse
const PANIC_TIME := 0.7                   # frühestens so lange nach dem Treffer springt jemand heraus (s)
var bodies_out: Array[int] = []           # Kennungen der Toten, die aus Autos gezogen wurden (Auftrag 67, für Prüfungen)
var _shaken := {}                         # Fahrzeug-Kennung -> {veh, t, from}: getroffen, die Überlebenden wollen heraus
var hail: RideHail                        # Fahrdienste mit Fahrgästen (Auftrag 66)
var bodies: Dictionary = {}               # Fahrzeug-Kennung -> TrafficBody
var stats := {"driver_out": 0, "rammed": 0, "run_over": 0, "honks": 0}
var bodies_dropped := 0                  # wie oft ein ferner Körper freigegeben wurde (Zählwerk)
var body_streaming := true             # Körper nur nahe am Betrachter (Auftrag 55, Teil B; Prüfungen können es abschalten)
var sirens: TrafficSirens                 # alle Sirenen in einem Takt (Auftrag 56)
var stolen: TrafficStolen                 # vom Spieler geklaute Einsatzwagen (Auftrag 56)
var horn: TrafficHorn                     # Hupe (Auftrag 63)
var held_drivers: Dictionary = {}         # Fahrzeug-Kennung -> Pedestrian: unter Waffengewalt ausgestiegen, das Auto steht noch (Auftrag 55)

var _root: Node3D
var _acc := 0.0
var _ped_timer := 0.0
var _lod_timer := 0.0
var _tram_timer := 0.0
var _blink := 0.0
var _hit_cd: Dictionary = {}
var _hazard_until: Dictionary = {}        # TrafficVeh -> Simulationszeit, bis der Warnblinker nach einem Treffer ausgeht (Auftrag 55)
var _ped_obstacles: Array = []
var _engines: Array = []
var _horns: Array = []
var _door_player: AudioStreamPlayer3D     # Türklang der Busse (Auftrag 56)
var _chime_stream: AudioStream
var _beep_stream: AudioStream
var _engine_stream: AudioStream
var _horn_streams: Array = []
var _step_cost_us := 0.0
var _step_count := 0
var _rng := RandomNumberGenerator.new()


var _last_outside := Vector2.ZERO


func setup(g: Node) -> void:
	game = g
	var args: Dictionary = g.get("args") if g.get("args") != null else {}
	if String(args.get("traffic", "1")) == "0":
		print("Verkehr: aus (--traffic=0)")
		set_process(false)
		set_physics_process(false)
		return
	body_streaming = String(args.get("stream", "1")) != "0" and String(args.get("akteure", "1")) != "0"   # `-- --stream=0` und `--akteure=0` schalten Teil B ab (Auftrag 55)
	net = TrafficNet.new()
	if not net.load_net():
		push_warning("Verkehr: data/lanes.json fehlt (tools/build_lanes.py ausführen)")
		set_process(false)
		set_physics_process(false)
		return
	var seed_value := int(String(args.get("traffic_seed", "7")))
	sim = TrafficSim.new()
	sim.setup(net, seed_value)
	_rng.seed = seed_value + 99
	_root = Node3D.new()
	_root.name = "Fahrzeuge"
	add_child(_root)
	_remove_parked_bus()
	_make_audio()
	if g.get("day_night") != null:
		sim.hour = float(g.day_night.hour)
	sim.viewer = _viewer()
	sim.window = B.WINDOW                      # Auftrag 56: Verkehr um den Betrachter
	sim.fill_initial()
	_sync_bodies()
	_build_templates()
	_register_save()
	bus_pax = TrafficBusPax.new()
	bus_pax.name = "Busgaeste"
	add_child(bus_pax)
	bus_pax.setup(self)
	hail = RideHail.new()
	hail.name = "Fahrdienste"
	add_child(hail)
	hail.setup(self)
	sim.seen_fn = _in_view
	sirens = TrafficSirens.new()
	add_child(sirens)
	sirens.setup(self)
	stolen = TrafficStolen.new()
	add_child(stolen)
	stolen.setup(self)
	horn = TrafficHorn.new()
	add_child(horn)
	horn.setup(self)
	enabled = true
	print("Verkehr: %d Spuren, %d Fahrzeuge am Start (Seed %d)" % [net.count, sim.vehicles.size(), seed_value])


# ====================================================================================================== Takt

func _physics_process(delta: float) -> void:
	if not enabled:
		return
	var t0 := Time.get_ticks_usec()
	if game.get("day_night") != null:
		sim.hour = float(game.day_night.hour)
	sim.viewer = _sim_viewer()
	_refresh_tram(delta)
	_refresh_obstacles(delta)
	_acc += delta
	var n := 0
	while _acc >= B.STEP and n < B.MAX_FRAME_STEPS:
		sim.step(B.STEP)
		_acc -= B.STEP
		n += 1
		_step_count += 1
	if n == B.MAX_FRAME_STEPS:
		_acc = fmod(_acc, B.STEP)
	if n == 0:
		# Zwischen zwei Schritten: den nächsten in zwei Hälften vorrechnen (Auftrag 56, Leistung)
		if not sim.is_stepping():
			sim.begin_step(B.STEP)
			sim.drive_some(ceili(sim.work_left() * 0.5))
		else:
			sim.drive_some(sim.work_left())
	_handle_events()
	_release_hazards()
	_tick_shaken(delta)
	_sync_bodies()
	var alpha := clampf(_acc / B.STEP, 0.0, 1.0)
	for id in bodies:
		(bodies[id] as TrafficBody).apply_pose(alpha)
	_check_contacts()
	_step_cost_us += float(Time.get_ticks_usec() - t0)


func _process(delta: float) -> void:
	if not enabled:
		return
	_blink += delta
	var blink_on := fmod(_blink, 0.8) < 0.4
	_lod_timer -= delta
	var relod := _lod_timer <= 0.0
	if relod:
		_lod_timer = 0.4
	for id in bodies:
		var b: TrafficBody = bodies[id]
		if relod:
			b.set_lod(b._wanted_lod())
		b.update_visual(delta, blink_on)
	if relod:
		_update_engines()


## Mittlere Rechenzeit (Mikrosekunden) je Physikbild seit dem Start, nur zum Messen.
func frame_cost_us() -> float:
	return _step_cost_us / maxf(float(Engine.get_physics_frames()), 1.0)


func _viewer() -> Vector2:
	var p: Vector3 = game.call("player_pos") if game.has_method("player_pos") else Vector3.ZERO
	return Vector2(p.x, p.z)


## Der Betrachter für die Simulation: Im Innenraum eines Ladens (weit abseits der Karte) bleibt es der letzte Punkt draußen, sonst leerte
## sich die Straße vor der Tür (Auftrag 56).
func _sim_viewer() -> Vector2:
	var p := _viewer()
	if not WorldArea.is_indoors(Vector3(p.x, 0.0, p.y)):
		_last_outside = p
	return _last_outside


## Sieht der Spieler diese Stelle gerade (grob: vor der Kamera und nicht weiter als `SEEN_RANGE`)? Dort verschwindet kein Fahrzeug
## (Auftrag 56).
func _in_view(p: Vector2) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	var to := p - Vector2(cam.global_position.x, cam.global_position.z)
	var fwd := -cam.global_transform.basis.z
	var f := Vector2(fwd.x, fwd.z)
	return to.length() < SEEN_RANGE and (to.length() < 12.0 or (f.length() > 0.1 and f.normalized().dot(to.normalized()) > 0.45))


# ====================================================================================================== Bahn und Hindernisse

func _refresh_tram(delta: float) -> void:
	_tram_timer -= delta
	if _tram_timer > 0.0:
		return
	_tram_timer = REFRESH_TRAM
	var systems: Dictionary = game.get("systems") if game.get("systems") != null else {}
	var tram: Node = systems.get("tram")
	if tram != null and tram.has_method("blocked_in"):
		if not sim.tram_probe.is_valid() or sim.tram_probe.get_object() != tram:
			sim.tram_probe = Callable(tram, "blocked_in")
	else:
		sim.tram_probe = Callable()


func _refresh_obstacles(delta: float) -> void:
	_ped_timer -= delta
	if _ped_timer <= 0.0:
		_ped_timer = PED_SCAN
		_ped_obstacles.clear()
		var me := _viewer()
		for n in get_tree().get_nodes_in_group("pedestrians"):
			var ped := n as Node3D
			if ped == null or not ped.visible or WorldDepth.is_below(ped.global_position):      # in der U-Bahn (Auftrag 62)
				continue
			var p := Vector2(ped.global_position.x, ped.global_position.z)
			if p.distance_squared_to(me) > PED_RANGE * PED_RANGE:
				continue
			var info := {"pos": p, "dir": Vector2.RIGHT, "hl": 0.35, "hw": 0.35, "kind": "ped"}
			# Wer schon auf der Fahrbahn geht, geht weiter: Der Fahrer rechnet mit dem Weg der nächsten Sekunde, nicht nur mit dem Ort jetzt
			var vel: Vector3 = ped.get("velocity")
			var pace := Vector2(vel.x, vel.z)
			if pace.length_squared() > 0.5 and NavPoints.on_road(ped.global_position):
				var way := pace * PED_AHEAD
				info["pos"] = p + way * 0.5
				info["dir"] = pace.normalized()
				info["hl"] = 0.35 + way.length() * 0.5
			_ped_obstacles.append(info)
		# Liegende Räder und Dinge auf der Fahrbahn (Gruppe `road_obstacles`, Auftrag 55): wer `obstacle_info()` hat, liefert
		# {pos, dir, hl, hw, kind}; leer = gerade kein Hindernis
		for n in get_tree().get_nodes_in_group("road_obstacles"):
			if not is_instance_valid(n) or not n.has_method("obstacle_info"):
				continue
			var info: Dictionary = n.call("obstacle_info")
			if info.is_empty() or (info["pos"] as Vector2).distance_squared_to(me) > HOLD_RANGE * HOLD_RANGE:
				continue
			_ped_obstacles.append(info)
		# Autos, die der Spieler stehen gelassen hat (Auftrag 56): Vorher fuhr der Verkehr hindurch oder stand dahinter für immer
		for n in get_tree().get_nodes_in_group("vehicles"):
			var car := n as Node3D
			if car == null or car == game.get("current_vehicle") or car.get("size") == null:
				continue
			var at := Vector2(car.global_position.x, car.global_position.z)
			if at.distance_squared_to(me) > CAR_RANGE * CAR_RANGE:
				continue
			_ped_obstacles.append(_obstacle_of(car, float(car.get("size").z) * 0.5, float(car.get("size").x) * 0.5))
	sim.obstacles.clear()
	sim.obstacles.append_array(_ped_obstacles)
	var cv: Node3D = game.get("current_vehicle") as Node3D
	var riding: Object = game.get("riding")
	if cv != null:
		sim.obstacles.append(_obstacle_of(cv, float(cv.get("size").z) * 0.5 if cv.get("size") != null else 2.2,
				float(cv.get("size").x) * 0.5 if cv.get("size") != null else 1.0))
	elif riding != null and riding.get("mounted") != null:
		sim.obstacles.append(_obstacle_of(riding.mounted as Node3D, 0.9, 0.3))
	else:
		var pl: Node3D = game.get("player") as Node3D
		if pl != null and pl.get("ride") == null and not WorldDepth.is_below(pl.global_position):          # an Bord von Bus oder Bahn ist er kein Hindernis (Auftrag 56)
			sim.obstacles.append({"pos": Vector2(pl.global_position.x, pl.global_position.z), "dir": Vector2.RIGHT,
					"hl": 0.4, "hw": 0.4, "kind": "player"})


## Auftrag 56 (Übergänge): Kann jemand in `need` Sekunden von `a` nach `b` über die Straße? 2 = es ist frei, 1 = es kommen Autos, aber alle
## können bequem anhalten (nur mit `may_stop`), 0 = warten.
func can_cross(a: Vector2, b: Vector2, need: float, may_stop: bool) -> int:
	if not enabled or sim == null:
		return 2
	var mid := (a + b) * 0.5
	var ab := (b - a).normalized()
	var half := a.distance_to(b) * 0.5
	var best := 2
	for v: TrafficVeh in sim.vehicles:
		if v.pos.distance_squared_to(mid) > CROSS_SCAN * CROSS_SCAN:
			continue
		var room := TrafficSim.obb_gap(v.pos, v.dir, v.hl, v.hw + 0.3, mid, ab, half, 1.0)
		if room < 0.3:
			# Er steht oder fährt gerade darauf. Ragt ein Wartender nur knapp heran (ein Bus hält 1 m davor), ist noch Platz zum Gehen:
			# Sonst wartete er auf den Fußgänger und der Fußgänger auf ihn
			if v.speed > 0.2 or v.still < 1.0 or v.siren or TrafficSim.obb_gap(v.pos, v.dir, v.hl, v.hw, mid, ab, half, 0.45) < 0.1:
				return 0
		var to := mid - v.pos
		if to.dot(v.dir) < -(half * absf(ab.dot(v.dir)) + 1.0) and v.rev_left <= 0.0:
			continue                                   # schon vorbei (auch wenn er gleich dahinter in der Schlange steht)
		var dist := maxf(to.length() - half - v.hl, room)
		if v.speed < 0.4 and v.still > 1.0 and not v.siren:
			best = mini(best, 1)                       # wartet schon (hinter anderen, an einem Übergang)
			continue
		if dist > maxf(v.speed, 3.0) * (need + 0.5):
			continue
		if not may_stop or v.is_emergency() or v.siren or v.passing or dist < v.stopping_distance() + v.speed * 0.3 + 3.5:
			return 0
		best = 1
	if best == 1 and not may_stop:
		return 0
	var cv: Node3D = game.get("current_vehicle") as Node3D          # der Spieler am Steuer: vor ihm nur in eine echte Lücke
	if cv != null:
		var vel: Vector3 = cv.get("linear_velocity") if cv.get("linear_velocity") is Vector3 else Vector3.ZERO
		var rel := mid - Vector2(cv.global_position.x, cv.global_position.z)
		var closing := Vector2(vel.x, vel.z).dot(rel.normalized())
		if rel.length() < half + 3.0 or closing > 1.0 and (rel.length() - half) / closing < need + 1.0:
			return 0
	return best


func _obstacle_of(node: Node3D, hl: float, hw: float) -> Dictionary:
	var fwd := -node.global_transform.basis.z
	var d := Vector2(fwd.x, fwd.z)
	if d.length() < 0.01:
		d = Vector2.RIGHT
	return {"pos": Vector2(node.global_position.x, node.global_position.z), "dir": d.normalized(), "hl": hl, "hw": hw, "kind": "player"}


# ====================================================================================================== Körper

func _sync_bodies() -> void:
	# Auftrag 55 (Teil B): Körper nur für Fahrzeuge nahe am Betrachter; die Rechnung läuft für alle weiter (`ActorBalance`)
	var streaming := body_streaming and ActorBalance.ENABLED and ActorBalance.TRAFFIC_ENABLED
	var me := _viewer()
	var inside_room := absf(me.x) > ActorBalance.VIEW_LIMIT or absf(me.y) > ActorBalance.VIEW_LIMIT
	if inside_room and streaming:
		# Betrachter im Innenraum eines Ladens: weder abbauen noch bauen (kein Aufbau-Stoß beim Betreten); nur Einsatzfahrzeuge bekommen
		# ihren Körper (die Fahndung hängt eine Markierung daran)
		for v: TrafficVeh in sim.vehicles:
			if v.is_emergency() and (v.node == null or not is_instance_valid(v.node)):
				_make_body(v)
		return
	var allowed := {}
	if streaming:
		allowed = _bodies_allowed(me)
	var built := 0
	for v: TrafficVeh in sim.vehicles:
		var has_body: bool = v.node != null and is_instance_valid(v.node)
		if has_body:
			if streaming and not allowed.has(v):
				_drop_body(v)
			continue
		if streaming:
			if not allowed.has(v) or built >= ActorBalance.TRAFFIC_BUILD_PER_FRAME:
				continue
		_make_body(v)
		built += 1


## Wer ein Fahrzeug von außen bestellt (Testwagen, Einsatzfahrzeug), bekommt den Körper sofort, auch wenn die Warteschlange voll ist.
func _ensure_body(v: TrafficVeh) -> void:
	if v != null and (v.node == null or not is_instance_valid(v.node)):
		_make_body(v)


## Auftrag 56 (`tempo`): je Einsatzwagen ein versteckter Körper beim Laden. Damit liegen Karosserie, Dachmaße, Lack, Blaulicht, Schrift und
## der Sirenenklang (44.100 Werte) bereit, und das Aufwärmen (`StreamWarmup`) zeichnet sie einmal; der erste Streifenwagen kostete sonst
## über 30 ms in einem Bild. Sie gehören nicht zum Verkehr (keine Gruppe, keine Kollision, keine Rechenzeit).
func _build_templates() -> void:
	var holder := Node3D.new()
	holder.name = "Vorlagen"
	holder.visible = false
	holder.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(holder)
	for entry: Array in [["police", B.EM_MODEL["police"]], ["police", B.TEAM_MODEL], ["ambulance", B.EM_MODEL["ambulance"]], ["fire", B.EM_MODEL["fire"]]]:
		var kind_name := String(entry[0])
		var v := TrafficVeh.new()
		v.kind = kind_name
		v.model = String(entry[1])
		v.paint = B.EM_PAINT[kind_name]
		var dims: Array = B.DIMS[v.model]
		v.hl = float(dims[0])
		v.hw = float(dims[1])
		v.id = -1
		var body := TrafficCarBody.new()
		holder.add_child(body)
		body.build(v, self)
		body.name = "Vorlage_%s" % v.model
		body.remove_from_group("traffic_vehicles")
		body.collision_layer = 0
		body.position = Vector3(0.0, -60.0, 0.0)


func _make_body(v: TrafficVeh) -> void:
	var body: TrafficBody
	# Autos und Einsatzfahrzeuge (Streife, Rettung, Feuerwehr) sind Fahrzeuge zum Klauen (`hijack`), Busse und Zweiräder nicht
	if v.kind == "car" or v.is_emergency():
		body = TrafficCarBody.new()
	else:
		body = TrafficBody.new()
	_root.add_child(body)
	body.build(v, self)
	v.node = body
	bodies[v.id] = body
	body.resnap()        # sofort am Ort: Mit `sync_to_physics` läge der Körper sonst bis zum nächsten Physikschritt im Nullpunkt der Karte


## Welche Fahrzeuge einen Körper haben dürfen: alle im Radius (mit Hysterese für die, die schon einen haben) und mindestens die
## nächsten `TRAFFIC_MIN_BODIES`. Wer gerade Teil von etwas ist (festgehalten, Wrack, Warnblinker nach einem Treffer), behält ihn.
func _bodies_allowed(me: Vector2) -> Dictionary:
	var out := {}
	var order: Array = []
	for v: TrafficVeh in sim.vehicles:
		var d := v.pos.distance_to(me)
		var has_body: bool = v.node != null and is_instance_valid(v.node)
		var radius := ActorBalance.TRAFFIC_BODY_RADIUS + (ActorBalance.TRAFFIC_BODY_HYST if has_body else 0.0)
		if d <= radius or held_drivers.has(v.id) or v.state == "wreck" or _hazard_until.has(v) or v.is_emergency() or v.alarm:
			out[v] = true
		else:
			order.append([d, v])
	if out.size() < ActorBalance.TRAFFIC_MIN_BODIES:
		order.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
		for e in order:
			if out.size() >= ActorBalance.TRAFFIC_MIN_BODIES:
				break
			out[e[1]] = true
	return out


## Der Körper eines fernen Fahrzeugs wird freigegeben; die Rechnung (`TrafficVeh`) bleibt.
func _drop_body(v: TrafficVeh) -> void:
	var b := v.node as TrafficBody
	bodies.erase(v.id)
	v.node = null
	bodies_dropped += 1
	if b != null and is_instance_valid(b):
		b.remove_from_group("traffic_vehicles")
		for c in b.get_children():
			if c.is_in_group("service_rig"):              # bewegliche Teile eines Dienstwagens gehören der Fahrt und kommen an den nächsten Körper
				b.remove_child(c)
		b.queue_free()


func _handle_events() -> void:
	for id: int in held_drivers.keys():
		if not is_instance_valid(held_drivers[id]):       # Fahrer inzwischen weggeräumt: Das Auto gilt nicht länger als festgehalten
			held_drivers.erase(id)
	for e in sim.events:
		var v: TrafficVeh = e["veh"]
		match String(e["type"]):
			"removed":
				held_drivers.erase(v.id)
				if bodies.has(v.id):
					var b: TrafficBody = bodies[v.id]
					bodies.erase(v.id)
					if is_instance_valid(b):
						b.queue_free()
				v.node = null
			"honk":
				_honk(v)
			"bump":                                 # ohne Fahrer auf den Vordermann gerollt (Auftrag 67)
				Sfx.play_at("hit", _xf_of(v) * Vector3(0.0, 0.6, -v.hl), -4.0)
	sim.events.clear()


## Ein Fahrzeug hat jemanden getroffen (Auftrag 55, System `impact`): Es steht sofort, Warnblinker, hupt, der Fahrer bleibt
## sitzen, nach `hold` Sekunden fährt es weiter. Aufruf nur von außen; die Rechnung selbst kennt keinen Treffer.
func hit_stop(v: TrafficVeh, hold := 6.0, honk := true) -> void:
	if not enabled or v == null or not sim.vehicles.has(v):
		return
	v.speed = 0.0
	if v.state == "drive":
		v.state = "dwell"                  # Wartezustand der Rechnung (Bus an der Haltestelle): steht `dwell` Sekunden
		v.dwell = hold
		v.dwell_total = 0.0                # Türen bleiben zu (`TrafficVeh.door_target`)
		v.next_stop -= 1                   # das Ende des Wartens zählt eine Haltestelle weiter, hier war keine
	v.hazard = true
	_hazard_until[v] = sim.time + hold
	if honk:
		_honk(v)


## Wie `hit_stop`, aber glaubhaft (Auftrag 66): Der Fahrer macht eine Vollbremsung mit `decel` (m/s²) und steht erst dann.
func brake_hit(v: TrafficVeh, hold := 6.0, honk := true, decel := 8.5) -> void:
	if not enabled or v == null or not sim.vehicles.has(v):
		return
	if v.state != "drive" or v.speed < 0.3:
		hit_stop(v, hold, honk)
		return
	v.halt = decel
	v.halt_hold = hold
	v.hazard = true
	_hazard_until[v] = sim.time + hold + v.speed / decel
	if honk:
		_honk(v)


## Gefahr im Bus (Auftrag 67, `traffic_bus_alarm.gd`): zügig bremsen, auch auf der Strecke die Türen auf. Lebt der Fahrer, geht es nach
## `BUS_ALARM_WAIT` Sekunden weiter; ein herrenloser Bus rollt aus und bleibt liegen. Jeder weitere Schuss verlängert das Warten.
func bus_alarm(v: TrafficVeh) -> void:
	if not enabled or v == null or not sim.vehicles.has(v):
		return
	v.alarm = true
	v.hazard = true
	_hazard_until.erase(v)                   # der Warnblinker gehört jetzt dem Alarm
	if v.state == "wreck":
		return
	if v.speed > 0.3:
		v.halt = B.BUS_ROLL_OUT if v.no_driver else maxf(v.halt, B.BRAKE_BUS)
		v.halt_hold = B.BUS_ALARM_WAIT
	elif v.no_driver:
		sim.wreck(v)
	elif v.state == "dwell":
		v.dwell = maxf(v.dwell, B.BUS_ALARM_WAIT)
	else:
		hit_stop(v, B.BUS_ALARM_WAIT, false)
		_hazard_until.erase(v)


## Der Fahrer lässt den Bus stehen und rennt durch die vordere Tür hinaus (verletzt, Auftrag 67).
func bus_driver_leaves(body: TrafficBody, from: Vector3) -> void:
	var t: Node3D = body.transit
	var state: Dictionary = (t.driver_state as Dictionary).duplicate()
	if t.riders == null or not t.riders.send_out(t.driver_seed(), t.driver_seat(), state):
		bus_pax.fled(t.driver_seed(), _bus_front_door(body), from)
	t.leave_driver()
	body.veh.no_driver = true
	stats["driver_out"] += 1
	bus_alarm(body.veh)


## Der Spieler setzt sich ans Steuer (Auftrag 67). Der begehbare Wagen zieht mit allem, was darin ist, in ein fahrbares Auto um
## (`bus_vehicle.gd`), aus dem Verkehr verschwindet der Bus. Sitzt noch jemand am Steuer, wird er herausgezogen und steht draußen: ob er
## flieht oder sich wehrt, entscheidet der Autoraub (`traffic_driver_out`).
func take_bus(body: TrafficBody) -> Node3D:
	var v := body.veh
	if v == null or not sim.vehicles.has(v) or body.transit == null:
		return null
	var xf := body.global_transform
	var cabin: Node3D = body.transit
	var info := {"model": v.model, "paint": v.paint, "transform": xf, "kind": v.kind, "velocity": Vector3(v.dir.x, 0.0, v.dir.y) * v.speed}
	if cabin.has_driver():
		_driver_out(v, false, xf)
	var pl: Node = game.get("player")
	if pl != null and pl.get("ride") != null:
		pl.get("ride").leave(false)
	var gone: Array[RID] = [body.get_rid()]
	body.collision_layer = 0
	body.alarm.queue_free()
	body.alarm = null
	body.transit = null
	held_drivers.erase(v.id)
	bodies.erase(v.id)
	v.node = null
	sim.remove_vehicle(v, "hijack")
	var bus: Node3D = game.spawn_vehicle(v.model, v.paint, xf, info["velocity"], gone, cabin)
	body.queue_free()
	bus.set_meta("stolen_from", "traffic")
	stats["bus_taken"] = int(stats.get("bus_taken", 0)) + 1
	game.enter_vehicle(bus)
	Events.send("vehicle_entered", {"vehicle": bus, "source": "traffic", "first_time": true, "info": info})
	return bus


## Punkt auf der Straße neben der vorderen Tür.
func _bus_front_door(body: TrafficBody) -> Vector3:
	return body.global_transform * Vector3(body.veh.hw + 0.8, 0.1, _bus_door_z(body, 0))


func _release_hazards() -> void:
	for v in _hazard_until.keys():
		if sim.time >= float(_hazard_until[v]):
			_hazard_until.erase(v)
			if v != null and v.state != "wreck":
				v.hazard = false


## Dienste für das Mitfahren im Bus (Auftrag 56, `TransitRide`).
func bus_way_left(v: TrafficVeh) -> float:
	return sim.way_left(v)


func turn_bus(v: TrafficVeh) -> bool:
	if not sim.turn_bus(v):
		return false
	_handle_events()
	var b := v.node as TrafficBody
	if b != null and is_instance_valid(b):
		b.resnap()
		b.update_signs()
	return true


## Punkt auf dem Gehweg der Haltestelle, die der Bus als Nächstes anfährt (oder der letzten seiner Linie).
func bus_stop_point(v: TrafficVeh) -> Vector3:
	return bus_pax.stop_point(v) if bus_pax != null else Vector3.INF


func _remove_parked_bus() -> void:
	var world: Node = game.get("world")
	if world == null:
		return
	var bus := world.get_node_or_null("Bus")
	if bus != null:
		bus.queue_free()


## Anzahl lebender Fahrzeuge einer Art (für Prüfungen).
func count_of(kinds: Array) -> int:
	return sim.count_kind(kinds)


# ====================================================================================================== Zusammenstöße

func _check_contacts() -> void:
	var cv: Node3D = game.get("current_vehicle") as Node3D
	var now := Time.get_ticks_msec() * 0.001
	if cv != null:
		_check_rams(cv)
		return
	var riding: Object = game.get("riding")
	var pl_pos: Vector3
	var pl_hl := 0.35
	var pl_dir := Vector2.RIGHT
	if riding != null and riding.get("mounted") != null:
		var m := riding.mounted as Node3D
		pl_pos = m.global_position
		pl_hl = 0.8
		var f := -m.global_transform.basis.z
		pl_dir = Vector2(f.x, f.z).normalized() if Vector2(f.x, f.z).length() > 0.01 else Vector2.RIGHT
	else:
		var pl: Node3D = game.get("player") as Node3D
		if pl == null or pl.get("ride") != null:
			return
		pl_pos = pl.global_position
	var me := Vector2(pl_pos.x, pl_pos.z)
	var impact: Node = get_tree().get_first_node_in_group("impact_player") if is_inside_tree() else null
	var down: bool = impact != null and impact.player_is_down()
	for v: TrafficVeh in sim.vehicles.duplicate():
		if v.speed < HIT_SPEED or v.pos.distance_squared_to(me) > maxf(100.0, pow(v.hl + 4.0, 2.0)):
			continue
		if down and v.halt > 0.0:
			continue                             # der ihn gerade getroffen hat, bremst schon: kein zweiter Treffer
		if TrafficSim.obb_gap(v.pos, v.dir, v.hl, v.hw, me, pl_dir, pl_hl, 0.35) > 0.05:
			continue
		if now < float(_hit_cd.get(v.id, 0.0)):
			continue
		_hit_cd[v.id] = now + HIT_COOLDOWN
		# Auftrag 66: derselbe Stoß wie bei jedem Passanten, der Wagen bremst glaubhaft; ohne das System `impact` bleibt es beim Alten
		if impact != null and (down or impact.can_throw_player()):
			var dir3 := Vector3(v.dir.x, 0.0, v.dir.y)
			var was := v.speed
			var res: Dictionary = impact.vehicle_hits_player({"vel": dir3 * v.speed, "pos": Vector3(v.pos.x, pl_pos.y, v.pos.y), "dir": dir3,
					"hl": v.hl, "hw": v.hw, "kind": v.kind, "car": v.node})
			if not res.is_empty():
				if str(res["stage"]) == "none":
					continue
				_after_player_hit(v, str(res["stage"]))
				stats["run_over"] += 1
				Events.send("traffic_hit_player", {"vehicle_kind": v.kind, "speed": was, "damage": res["damage"], "stage": res["stage"]})
				continue
		var amount := clampf(v.speed * HIT_DAMAGE_PER_MS, 8.0, 80.0)
		var pl_node: Node = game.get("player")
		if pl_node != null and pl_node.has_method("take_damage"):
			pl_node.call("take_damage", amount, Vector3(v.pos.x, 0.0, v.pos.y))
		# Auf dem Rad: der Stoß wirft den Spieler ab (Auftrag 55, `Riding.throw_rider`)
		if riding != null and riding.get("mounted") != null and riding.has_method("throw_rider"):
			riding.call("throw_rider", Vector3(v.dir.x, 0.0, v.dir.y) * v.speed, amount)
		var hit_speed := v.speed                 # Auftrag 56: vor dem Anhalten merken, sonst meldet das Ereignis immer 0
		v.speed = 0.0
		stats["run_over"] += 1
		Events.send("traffic_hit_player", {"vehicle_kind": v.kind, "speed": hit_speed, "damage": amount})


## Wer den Spieler getroffen hat: Autos bremsen voll und warten, ein Rad- oder Rollerfahrer stürzt selbst.
func _after_player_hit(v: TrafficVeh, stage: String) -> void:
	if v.kind in B.TWO_WHEELERS and stage == "fall" and bodies.has(v.id):
		var riders := get_tree().get_first_node_in_group("riders_handler")
		if riders != null:
			riders.knock_off(bodies[v.id], {"cause": "crash", "impulse": Vector3(v.dir.x, 0.0, v.dir.y) * -0.3 * v.speed})
			return
	if stage == "nudge":
		v.speed *= 0.4
		return
	brake_hit(v, ImpactBalance.PLAYER_HOLD if not v.is_emergency() else 1.0, not v.is_emergency(), ImpactBalance.BRAKE)


## Das Spielerauto rammt Verkehr: wer hart getroffen wird, bleibt mit Warnblinker stehen, der Fahrer steigt aus.
func _check_rams(cv: Node3D) -> void:
	var vel: Vector3 = cv.get("linear_velocity") if cv.get("linear_velocity") != null else Vector3.ZERO
	if vel.length() < RAM_LIGHT:
		return
	var look := vel.length() * get_physics_process_delta_time() * RAM_LOOK
	var size: Vector3 = cv.get("size") if cv.get("size") != null else Vector3(1.9, 1.4, 4.4)
	var pd := Vector2((-cv.global_transform.basis.z).x, (-cv.global_transform.basis.z).z)
	if pd.length() < 0.01:
		return
	pd = pd.normalized()
	var pp := Vector2(cv.global_position.x, cv.global_position.z)
	for v: TrafficVeh in sim.vehicles:
		if v.state == "wreck" or v.pos.distance_squared_to(pp) > maxf(100.0, pow(v.hl + size.z * 0.5 + 3.0, 2.0)):
			continue
		# Räder und Roller schon kurz vor der Berührung und auch im Schritttempo (Auftrag 65): Ihr Kasten hielte das Auto sonst fest
		var light: bool = v.kind in B.TWO_WHEELERS
		if TrafficSim.obb_gap(v.pos, v.dir, v.hl, v.hw, pp, pd, size.z * 0.5, size.x * 0.5) > (maxf(0.15, look) if light else 0.15):
			continue
		if light and not _touches_rider(cv, v, get_physics_process_delta_time() * 1.5):
			continue                             # knapp vorbei ist vorbei (Auftrag 66, docs/kontakt.md)
		var rel := vel - Vector3(v.dir.x, 0.0, v.dir.y) * v.speed
		if rel.length() < (RAM_LIGHT if light else RAM_SPEED):
			continue
		if light and vel.dot(Vector3(v.pos.x - pp.x, 0.0, v.pos.y - pp.y)) <= 0.0:
			continue                             # er fährt hinter oder neben uns, wir entfernen uns
		# Rad und Roller: `riders` wirft den Fahrer ab und nimmt das Rad aus dem Verkehr (Auftrag 55)
		if v.kind in B.TWO_WHEELERS and bodies.has(v.id):
			var ram := {"body": bodies[v.id], "velocity": vel, "speed": rel.length(), "handled": false}
			Events.send("rider_rammed", ram)
			if bool(ram["handled"]):
				stats["rammed"] += 1
				Events.send("traffic_rammed", {"vehicle_kind": v.kind, "speed": rel.length()})
				continue
		if v.is_emergency() and rel.length() < B.EM_RAM_SPEED:
			continue                             # ein Rempler hält keinen Einsatzwagen auf (Auftrag 56)
		sim.wreck(v)
		stats["rammed"] += 1
		Events.send("traffic_rammed", {"vehicle_kind": v.kind, "speed": rel.length()})
		if v.is_emergency():
			_crew_out(v, "ram", _xf_of(v))
			continue
		if v.kind == "car" or v.kind == "bus":
			_driver_out(v, true)


## Berührt das Blech des Spielerautos auf dem nächsten Stück Weg wirklich das Zweirad oder den, der darauf sitzt?
func _touches_rider(cv: Node3D, v: TrafficVeh, ahead: float) -> bool:
	var model := String(cv.get("model_name")) if cv.get("model_name") != null else ""
	if CarOutline.bands(model).is_empty() or not bodies.has(v.id) or bodies[v.id]._two == null:
		return true                              # keine genaue Form: der grobe Kasten entscheidet
	var body: TrafficBody = bodies[v.id]
	var at: Transform3D = body.global_transform
	var then := Transform3D(at.basis, at.origin + Vector3(v.dir.x, 0.0, v.dir.y) * v.speed * ahead)
	return not ContactShape.touch(model, cv.global_transform, ContactShape.ahead(cv, ahead), ContactShape.of(body._two, true), at, then).is_empty()


# ====================================================================================================== Fahrer und Diebstahl

## Der Spieler nimmt ein Auto (`TrafficCarBody.hijack`): Wagen aus dem Verkehr, Fahrer steigt aus.
func take_over(body: TrafficBody) -> Dictionary:
	var v := body.veh
	if v == null or not sim.vehicles.has(v):
		return {}
	var xf := body.global_transform
	var info := {
		"model": v.model, "paint": v.paint, "transform": xf, "kind": v.kind,
		"velocity": Vector3(v.dir.x, 0.0, v.dir.y) * v.speed, "siren": v.siren, "crew": v.crew, "hail": v.hail,
	}
	if v.glass != null and v.glass.damaged() and (v.glass.level() > 0 or not v.glass.spats.is_empty()):
		info["glass"] = v.glass.capture()              # Auftrag 67: Einschüsse bleiben in der Scheibe
		if not blood_shown():
			(info["glass"] as Dictionary).erase("blood")
	if v.is_emergency():
		_crew_out(v, "theft", xf)
	else:
		_driver_out(v, false, xf)
	_pull_out_dead(v, body, xf)
	bodies.erase(v.id)
	v.node = null
	sim.remove_vehicle(v, "hijack")
	body.queue_free()
	return info


## Türmitte `i` des Busses entlang der Wagenachse; die Türen stehen im Bauplan des begehbaren Wagens (`transit_vehicle.gd`).
func _bus_door_z(body: TrafficBody, i: int) -> float:
	if body.transit == null:
		return 0.0
	var doors: Array = body.transit.lay["doors"]
	return (body.transit.transform * Vector3(0.0, 0.0, float(doors[i % doors.size()]))).z


## Auftrag 56 (`carfire`): Ein brennendes Auto oder ein Bus verlässt den Verkehr, ohne dass noch jemand aussteigt (die Insassen sind
## schon raus). Gibt {model, paint, transform, kind, velocity, hl, hw} zurück, leer, wenn es das Fahrzeug nicht mehr gibt.
func burn_out(body: TrafficBody) -> Dictionary:
	var v := body.veh
	if v == null or not sim.vehicles.has(v) or v.service != "" and not CarModels.SPECS.has(v.model):
		return {}
	var info := {
		"model": v.model, "paint": v.paint, "transform": body.global_transform, "kind": v.kind, "hl": v.hl, "hw": v.hw, "hail": v.hail,
		"velocity": Vector3(v.dir.x, 0.0, v.dir.y) * v.speed,
	}
	if v.kind == "bus" and body.transit != null and body.transit.riders != null:
		empty_bus(body, body.global_position)        # wer noch drin ist, kommt im letzten Moment hinaus (Auftrag 67)
	held_drivers.erase(v.id)
	bodies.erase(v.id)
	v.node = null
	sim.remove_vehicle(v, "burnt")
	body.queue_free()
	return info


## Auftrag 56 (`carfire`): Das Fahrzeug bleibt stehen, `count` Insassen steigen aus und rennen vor `from` weg (Bus: aus den Türen
## rechts, sonst neben der Fahrertür). Gibt die Passanten zurück.
func evacuate(body: TrafficBody, count: int, from: Vector3) -> Array:
	var v := body.veh
	var out: Array = []
	if v == null or not sim.vehicles.has(v):
		return out
	var held := held_drivers.has(v.id)
	if v.kind == "bus" and body.transit != null and body.transit.riders != null and body.transit.riders.active:
		# Die Leute darin rennen selbst durch die Türen (Auftrag 67), der Fahrer auch
		for r: Dictionary in body.transit.riders.recs:
			if r["mode"] != "dead":
				out.append(r)
		if body.transit.has_driver():
			out.append(body.transit.driver_state)
			body.alarm.flee_driver()
		body.alarm.alarm(from)
		return out
	sim.wreck(v)
	var xf := body.global_transform
	for i in count:
		var ped: Pedestrian = null
		if v.kind == "bus":
			ped = _spawn_driver(v, xf * Vector3(v.hw + 0.8 + 0.5 * floorf(i / 3.0), 0.1, _bus_door_z(body, i)))
			if ped != null:
				ped.name = "Fahrgast%d_%d" % [v.id, i]
		elif i == 0:
			ped = exit_driver(body)
		if ped == null:
			continue
		out.append(ped)
		if held and v.kind != "bus":
			continue                            # steht schon draußen (Autoraub), der bestimmt selbst
		ped.temper = "flee"
		ped.flee_from = from
		ped.flee_min = 45.0
		ped.call("_begin_flee")
	return out


## Wer noch lebend im Bus ist, steht draußen neben den Türen und flieht (der Wagen verschwindet gleich aus dem Verkehr).
func empty_bus(body: TrafficBody, from: Vector3) -> void:
	var t: Node3D = body.transit
	var seeds: Array = []
	for r: Dictionary in t.riders.recs:
		if r["mode"] != "dead":
			seeds.append(r["seed"])
	if t.has_driver():
		seeds.append(t.driver_seed())
		t.leave_driver()
	for i in seeds.size():
		bus_pax.fled(int(seeds[i]), body.global_transform * Vector3(body.veh.hw + 0.8 + 0.6 * floorf(i / 3.0), 0.1, _bus_door_z(body, i)), from)


## Ein Rad oder Roller verlässt den Verkehr, weil sein Fahrer abgeworfen wurde (Auftrag 55, `riders`): raus aus der Rechnung
## (Fahrzeug, Reservierungen und Hindernisse sind weg, nichts fährt als Geist weiter) und der leere Körper wird entfernt. Das
## Modell hat `riders` vorher mit `TrafficBody.take_two()` herausgenommen.
func detach_two_wheeler(body: TrafficBody, reason := "rider_off") -> void:
	if body == null or not is_instance_valid(body):
		return
	var v := body.veh
	if v != null:
		bodies.erase(v.id)
		v.node = null
		if sim.vehicles.has(v):
			sim.remove_vehicle(v, reason)
	body.queue_free()


## Tür des Fahrers (Weltpunkt, 0,7 m neben dem Wagen).
func _door_of(v: TrafficVeh, xf: Transform3D) -> Vector3:
	return xf * Vector3(-(v.hw + 0.7), 0.1, -v.hl * 0.12)


func _xf_of(v: TrafficVeh) -> Transform3D:
	var yaw := atan2(-v.dir.x, -v.dir.y)
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(v.pos.x, 0.0, v.pos.y))


## Ein neuer Passant als Fahrer an der Tür (ohne Verhalten; das entscheidet der Aufrufer).
func _spawn_driver(v: TrafficVeh, door: Vector3, seed_value := -1) -> Pedestrian:
	var peds_node: Node = game.get("peds")
	if peds_node == null:
		return null
	var driver := Pedestrian.new()
	driver.name = "Fahrer%d" % v.id
	peds_node.add_child(driver)
	driver.setup(v.seed_value ^ 0x5bd1e995 if seed_value < 0 else seed_value)
	driver.global_position = door
	Events.send("car_door", {"node": v.node, "kinds": ["door_l"], "hold": 1.6})      # Auftrag 67
	return driver


## Der Fahrer steigt an der Fahrertür aus. `rammed`: nach einem Rammen; sonst nach einem Diebstahl. Mit dem System `carjack`
## (Auftrag 55) entscheidet dieses über sein Verhalten: Das Ereignis `traffic_driver_out` trägt `claimed`, und setzt der Zuhörer
## es auf true, tut der Verkehr nichts weiter. Ohne `carjack` gilt das alte Verhalten (sauer, wehrt sich oder rennt weg).
func _driver_out(v: TrafficVeh, rammed: bool, xf := Transform3D.IDENTITY) -> void:
	if xf == Transform3D.IDENTITY:
		xf = _xf_of(v)
	var door := _door_of(v, xf)
	if game.get("peds") == null or v.no_driver:
		return                                     # tot oder längst geflohen (Bus, Auftrag 67)
	var seed_value: int = v.seed_value ^ 0x5bd1e995
	if v.kind == "bus":
		# Er kommt aus der vorderen Tür, und es ist der, der eben noch am Steuer saß
		v.no_driver = true
		var bus := v.node as TrafficBody
		if bus != null and is_instance_valid(bus) and bus.transit != null:
			door = _bus_front_door(bus)
			seed_value = bus.transit.driver_seed()
			bus.transit.leave_driver()
			if rammed and bus.alarm != null:
				bus.alarm.alarm(xf.origin - xf.basis.z * v.hl)
	var driver: Pedestrian = null
	var was_held := false
	var kept: Variant = held_drivers.get(v.id)
	var alive := driver_alive(v)
	var hurt := v.people.driver() if v.people != null and alive else null
	_passengers_out(v, xf)
	v.vacant = true
	if not alive and (kept == null or not is_instance_valid(kept)):
		held_drivers.erase(v.id)
		return                                     # Auftrag 67: tot oder längst ausgestiegen
	if kept != null and is_instance_valid(kept):
		driver = kept as Pedestrian
		was_held = true
	else:
		driver = _spawn_driver(v, door, seed_value)
		_carry_wounds(driver, hurt)
		stats["driver_out"] += 1
	held_drivers.erase(v.id)
	if driver == null:
		return
	var pl_pos: Vector3 = game.call("player_pos") if game.has_method("player_pos") else door
	var claim := {"driver": driver, "pos": door, "model": v.model, "vehicle_id": v.id, "seed": v.seed_value,
			"rammed": rammed, "held": was_held, "claimed": false, "xf": xf}
	Events.send("traffic_driver_out", claim)
	if bool(claim["claimed"]):
		return
	var fights := _rng.randf() < DRIVER_ATTACK_SHARE
	if driver.has_method("confront"):
		driver.call("confront", pl_pos, fights)
	elif fights:
		driver.temper = "fight"
		driver.state = Pedestrian.State.FIGHT
		driver.state_time = 0.0
		driver.fight_time = 0.0
		driver.fight_cd = 0.8
	else:
		driver.temper = "flee"
		driver.flee_from = pl_pos
		driver.flee_min = 60.0
		driver.call("_begin_flee")


## Die Besatzung eines Einsatzwagens steigt aus (Auftrag 56): `reason` "theft" (der Spieler nimmt den Wagen), "ram" (gerammt) oder
## "threat" (er zielt auf sie). Das System `wanted` stellt Beamte, Sanitäter oder Feuerwehrleute aus seinem Vorrat hin und sagt, was
## sie tun (`claimed`). Ohne dieses System steigen Leute in Uniform aus: Beamte und Feuerwehr wehren sich, Sanitäter weichen zurück.
func _crew_out(v: TrafficVeh, reason: String, xf: Transform3D) -> void:
	var count := v.crew
	v.crew = 0
	held_drivers.erase(v.id)
	if count <= 0 or game.get("peds") == null:
		return                                     # leer abgestellt: niemand steigt aus
	stats["driver_out"] += count
	var d := {"kind": v.kind, "model": v.model, "count": count, "veh": v, "vehicle_id": v.id, "xf": xf, "hl": v.hl, "hw": v.hw,
			"reason": reason, "claimed": false}
	Events.send("traffic_crew_out", d)
	if bool(d["claimed"]):
		return
	var pl_pos: Vector3 = game.call("player_pos") if game.has_method("player_pos") else xf.origin
	for k in mini(count, 2):
		var who := Pedestrian.new()
		who.name = "Besatzung%d_%d" % [v.id, k]
		game.get("peds").add_child(who)
		who.setup((v.seed_value ^ 0x5bd1e995) + k * 101, {}, "officer" if v.kind == "police" else "civil")
		who.global_position = xf * Vector3((v.hw + 0.7) * (-1.0 if k == 0 else 1.0), 0.1, -v.hl * 0.12)
		if v.kind == "police":
			who.build_gun()
			who.aim_at(pl_pos + Vector3(0, 1.2, 0))
		else:
			who.confront(pl_pos, v.kind == "fire")


## Jemand bedroht einen Einsatzwagen mit der Waffe: Er hält an, die Besatzung steigt aus (Beamte schießen zurück).
func crew_alarm(body: TrafficBody) -> bool:
	var v := body.veh if body != null else null
	if v == null or not v.is_emergency() or not sim.vehicles.has(v) or v.crew <= 0:
		return false
	if v.state == "drive" and not v.arrived:
		sim.arrive(v, true)
	_crew_out(v, "threat", body.global_transform)
	return true


# ------------------------------------------------------------------------------------------------ Auftrag 55: Autoraub

## Ein fahrendes Auto hält an (jemand zielt mit der Waffe auf den Fahrer): es steht ohne Warnblinker und wird nicht aufgeräumt,
## solange `keep_held` es auffrischt. Gibt false zurück, wenn es das Fahrzeug nicht (mehr) gibt.
func hold_vehicle(body: TrafficBody) -> bool:
	var v := body.veh if body != null else null
	if v == null or not driver_alive(v) or not sim.vehicles.has(v) or not (v.kind == "car" or v.is_emergency()):
		return false
	sim.wreck(v)
	v.hazard = false
	return true


func keep_held(body: TrafficBody) -> void:
	if body != null and body.veh != null:
		body.veh.wreck_age = 0.0


## Das Auto darf weiterfahren (der Fahrer ist wieder drin oder es ist herrenlos geworden und fährt aus der Welt).
func release_vehicle(body: TrafficBody) -> void:
	var v := body.veh if body != null else null
	if v == null or not sim.vehicles.has(v) or v.limp:
		return
	v.state = "drive"
	v.hazard = false
	v.wreck_age = 0.0
	v.vacant = false


## Der Fahrer eines angehaltenen Autos steigt aus (ohne Diebstahl). Das Auto bleibt im Verkehr; nimmt der Spieler es später,
## ist dieser Fahrer der, der aussteigt (`held_drivers`).
func exit_driver(body: TrafficBody) -> Pedestrian:
	var v := body.veh if body != null else null
	if v == null or not sim.vehicles.has(v):
		return null
	var kept: Variant = held_drivers.get(v.id)
	if kept != null and is_instance_valid(kept):
		return kept as Pedestrian
	if not driver_alive(v):
		return null
	var hurt := v.people.driver() if v.people != null else null
	var driver := _spawn_driver(v, _door_of(v, body.global_transform))
	if driver != null:
		_carry_wounds(driver, hurt)
		_passengers_out(v, body.global_transform)
		v.vacant = true
		held_drivers[v.id] = driver
		stats["driver_out"] += 1
	return driver


## Testmenü und Prüfungen (Auftrag 55): ein stehendes Auto (Panne mit Warnblinker) auf der freien Spur, die `near` am nächsten
## liegt, mindestens 5 m davon entfernt. Gibt den Körper zurück oder null, wenn nirgends Platz ist.
func spawn_standing_car(near: Vector3) -> TrafficBody:
	if sim == null or net == null:
		return null
	var me := Vector2(near.x, near.z)
	var cand: Array = []
	for lane in net.lanes_near(me, 90.0):
		var length: float = net.length[lane]
		var s := 5.0
		while s < length - 5.0:
			var p: Vector2 = net.pos_at(lane, s)
			cand.append([p.distance_to(me), lane, s])
			s += 4.0
	cand.sort_custom(func(a, b): return a[0] < b[0])
	var tried := 0
	for c in cand:
		if tried >= 40:
			break
		tried += 1
		var v := sim._try_place(int(c[1]), float(c[2]), "car")
		if v == null:
			continue
		sim.wreck(v)
		_sync_bodies()
		_ensure_body(v)          # der Aufrufer braucht den Körper sofort (Auftrag 55, Teil B: die Warteschlange der Körper darf ihn nicht aufhalten)
		return v.node as TrafficBody
	return null


## Das Auto fährt wieder: der Fahrer ist eingestiegen (sein Passant verschwindet).
func take_back_driver(body: TrafficBody) -> void:
	if body == null or body.veh == null:
		return
	held_drivers.erase(body.veh.id)
	Events.send("car_door", {"node": body, "kinds": ["door_l"], "hold": 0.5})
	body.veh.vacant = false


# ------------------------------------------------------------------------------------------------ Auftrag 67: Leute im Auto

## Sitzt ein lebender Fahrer am Steuer? (Bus: solange er nicht ausgestiegen ist.)
func driver_alive(v: TrafficVeh) -> bool:
	if v == null or v.vacant or v.limp:
		return false
	var crew := CarPeople.of(v)
	if crew == null:
		return true
	crew.sync(v, guest_aboard(v))
	var p := crew.driver()
	return p != null and not p.dead


func guest_aboard(v: TrafficVeh) -> bool:
	return hail != null and v.hail != "" and hail.aboard(v)


func _gore() -> Node:
	var systems: Variant = game.get("systems") if game != null else null
	var crime: Node = (systems as Dictionary).get("crime") if systems is Dictionary else null
	return crime.get("gore") as Node if crime != null else null


func blood_shown() -> bool:
	var g := _gore()
	return g != null and int(g.get("level")) > 0


## Glas eines Verkehrsautos bekommt einen Einschuss (`amount` 5) oder fällt heraus (0).
func glass_crumbs(body: TrafficBody, glass: CarGlass, pane: int, amount: int, at: Vector3) -> void:
	var v := body.veh
	if v.kind == "car" and not v.limp:
		v.pace = maxf(v.pace, SHOT_AT_PACE)            # wer beschossen wird, gibt Gas
	if body.is_inside_tree():
		CarFx.crumbs_of(body, glass, body.global_transform, CarFx.holder(body), Vector3(v.dir.x, 0.0, v.dir.y) * v.speed, pane, amount, at)
		if amount == 0:
			Sfx.play_at("hit", body.global_transform * (glass.layout["panes"][pane]["center"] as Vector3), -4.0)


## Ein Insasse wurde getroffen (`CarOccupant`). Toter Fahrer: Der Wagen rollt aus (`TrafficSim.let_roll`). Lebt der Fahrer noch, bremst er
## voll. Steht der Wagen, steigen alle aus, die noch leben, und rennen; die Besatzung eines Einsatzwagens wehrt sich (`crew_alarm`).
func person_struck(body: TrafficBody, p: CarPeople.Person, local_dir: Vector3, from: Vector3) -> void:
	var v := body.veh
	if v == null or not sim.vehicles.has(v):
		return
	if p.dead:
		if v.is_emergency():
			v.crew = maxi(v.crew - 1, 0)
		if p.guest:
			hail.lose_guest(v)
		if p.seat == 0:
			_hazard_until.erase(v)
			if v.speed > 2.0 and v.seed_value % 3 == 0:
				_honk(v)                               # er sackt aufs Lenkrad
			sim.let_roll(v, -1.0 if absf(local_dir.x) > 0.3 and local_dir.x < 0.0 else 1.0)
	if not _shaken.has(v.id):
		_shaken[v.id] = {"veh": v, "t": 0.0, "from": from}


## Schlag oder Stich durch ein offenes Fenster: Meldung und etwas Blut.
func hit_through_window(at: Vector3, dir: Vector3, killed: bool) -> void:
	Events.send("crime", {"kind": "assault", "pos": at, "severity": 30})
	if killed:
		Events.send("crime", {"kind": "kill", "pos": at, "severity": 100})
	var g := _gore()
	if g != null:
		g.call("spurt_in", at, dir * 0.3 + Vector3(0, 0.2, 0))


func _tick_shaken(delta: float) -> void:
	for id: int in _shaken.keys():
		var e: Dictionary = _shaken[id]
		var v: TrafficVeh = e["veh"]
		e["t"] = float(e["t"]) + delta
		if not sim.vehicles.has(v) or v.vacant or v.people == null or v.people.living().is_empty():
			_shaken.erase(id)
			continue
		if v.state == "drive" and not v.limp and v.halt <= 0.0 and v.speed > 0.2:
			v.halt = PANIC_BRAKE                       # voll in die Bremse, danach steht er, bis alle draußen sind
			v.halt_hold = 30.0
		if v.speed > 0.2 or float(e["t"]) < PANIC_TIME:
			continue
		_shaken.erase(id)
		_bail_out(v, e["from"])


## Alle, die noch leben, steigen aus und rennen weg.
func _bail_out(v: TrafficVeh, from: Vector3) -> void:
	if v.is_emergency():
		if v.node != null and is_instance_valid(v.node):
			crew_alarm(v.node as TrafficBody)
		return
	var xf := (v.node as Node3D).global_transform if v.node != null and is_instance_valid(v.node) else _xf_of(v)
	var p := v.people.driver()
	if p != null and not p.dead:
		var ped := _person_out(v, p, xf)
		if ped != null:
			stats["driver_out"] += 1
			_run_away(ped, from)
	_passengers_out(v, xf, from)
	v.vacant = true
	sim.wreck(v)


## Beifahrer und Fahrgäste, die noch leben, springen auf ihrer Seite heraus.
func _passengers_out(v: TrafficVeh, xf: Transform3D, from := Vector3.INF) -> void:
	if v.vacant or v.people == null or v.is_emergency() or game.get("peds") == null:
		return
	if from == Vector3.INF:
		from = game.call("player_pos") if game.has_method("player_pos") else xf.origin
	for p in v.people.living():
		if p.seat == 0:
			continue
		if p.guest:
			hail.lose_guest(v)
		var ped := _person_out(v, p, xf)
		if ped != null:
			_run_away(ped, from)


func _run_away(ped: Pedestrian, from: Vector3) -> void:
	ped.temper = "flee"
	ped.flee_from = from
	ped.flee_min = 45.0
	ped.call("_begin_flee")
	hail.adopt(ped)


## Die Person `p` steht neben ihrer Tür (Weltpunkt nach Platz und Seite; ist es dort zu eng, auf der anderen Seite).
func _person_out(v: TrafficVeh, p: CarPeople.Person, xf: Transform3D) -> Pedestrian:
	var peds_node: Node = game.get("peds")
	if peds_node == null:
		return null
	var seat := v.people.head_of(p.seat)
	var at := xf * Vector3(signf(seat.x) * (v.hw + 0.6), 0.1, seat.z)
	if not _door_free(at, v):
		var other := xf * Vector3(-signf(seat.x) * (v.hw + 0.6), 0.1, seat.z + 0.9)
		if _door_free(other, v):
			at = other
	var ped := Pedestrian.new()
	ped.name = "Insasse%d_%d" % [v.id, p.seat]
	peds_node.add_child(ped)
	ped.setup(p.seed_value, {"outfit": p.role}, "officer" if p.role == "officer" else "civil")
	ped.global_position = at
	_carry_wounds(ped, p)
	return ped


func _door_free(at: Vector3, v: TrafficVeh) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.25
	q.shape = ball
	q.transform = Transform3D(Basis.IDENTITY, at + Vector3(0.0, 0.8, 0.0))
	q.collision_mask = 1 | 4
	if v.node != null and is_instance_valid(v.node):
		q.exclude = [(v.node as CollisionObject3D).get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Wer im Wagen schon getroffen wurde, kommt verletzt heraus.
func _carry_wounds(ped: Pedestrian, p: CarPeople.Person) -> void:
	if ped == null or p == null or p.dead or p.wounds.is_empty() and p.health >= CarPeople.HEALTH:
		return
	ped.health = clampf(p.health, 1.0, ped.health)
	ped.wound_count = maxi(ped.wound_count, 1)
	ped.call("_start_bleeding")


## Der Spieler zieht die Toten heraus und legt sie neben den Wagen; das ist kein Autoraub, niemand wehrt sich.
func _pull_out_dead(v: TrafficVeh, _body: TrafficBody, xf: Transform3D) -> void:
	if v.people == null or game.get("peds") == null:
		return
	for p in v.people.list.duplicate():
		if not p.dead:
			continue
		var ped := _person_out(v, p, xf)
		if ped == null:
			continue
		var out := (ped.global_position - xf * v.people.head_of(p.seat))
		out.y = 0.0
		ped.face(atan2(out.x, out.z))
		ped.role = "occupant"                                 # verschwindet später ganz, statt als neuer Passant wiederzukommen
		ped.dead = true
		ped.shot_down = true
		ped.health = 0.0
		ped.start_ragdoll(out.normalized() * 1.3 + Vector3(0.0, -0.6, 0.0))
		bodies_out.append(ped.get_instance_id())
		v.people.list.erase(p)


# ------------------------------------------------------------------------------------------------ Auftrag 55: Einsatzfahrzeuge

## Ein Einsatzfahrzeug (`police`, `ambulance`, `fire`) fährt von einer Einfahrt am Rand zu `target` (Weltpunkt), hält dort und
## wartet (`veh.arrived`), bis `emergency_release` es wegschickt. Gibt die Fahrzeugdaten zurück (der Körper steht in `veh.node`)
## oder null, wenn es keinen Weg oder Platz gibt. `opts`: `job`, `stop`, `away` (siehe `TrafficSim.spawn_emergency`).
func emergency_dispatch(kind_name: String, target: Vector3, opts := {}) -> TrafficVeh:
	if not enabled or sim == null:
		return null
	var v := sim.spawn_emergency(kind_name, Vector2(target.x, target.z), opts)
	if v != null:
		_sync_bodies()
		_ensure_body(v)
	return v


## Das Einsatzfahrzeug fährt zur Ausfahrt; `siren_off`: Sirene und Blaulicht gehen aus.
func emergency_release(v: TrafficVeh, siren_off := true) -> void:
	if enabled and v != null:
		sim.release_emergency(v, siren_off)


## Das Einsatzfahrzeug bleibt als Sperre stehen. `keep_block` frischt es auf, solange die Sperre gelten soll.
func emergency_block(v: TrafficVeh) -> void:
	if enabled and v != null:
		sim.block_here(v)


## Der Gesuchte ist weitergefahren: neues Ziel für einen Wagen, der noch unterwegs ist (Auftrag 56).
func emergency_retarget(v: TrafficVeh, target: Vector3) -> bool:
	return enabled and v != null and sim.retarget_emergency(v, Vector2(target.x, target.z))


## Ein angekommener Wagen fährt mit Blaulicht weiter, die Besatzung ist wieder eingestiegen (Auftrag 56).
func emergency_resume(v: TrafficVeh, target: Vector3) -> bool:
	return enabled and v != null and sim.resume_emergency(v, Vector2(target.x, target.z))


func keep_block(v: TrafficVeh) -> void:
	if v != null:
		v.wreck_age = 0.0


## Alle Einsatzfahrzeuge im Verkehr.
func emergency_vehicles() -> Array:
	var out: Array = []
	if sim != null:
		for v: TrafficVeh in sim.vehicles:
			if v.is_emergency():
				out.append(v)
	return out


# ====================================================================================================== Klang

func _make_audio() -> void:
	var dir := "res://assets/audio/traffic/"
	if ResourceLoader.exists(dir + "engine.wav"):
		var s := (load(dir + "engine.wav") as AudioStreamWAV).duplicate() as AudioStreamWAV
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.data.size() / 2.0)
		_engine_stream = s
	for n in ["horn_0", "horn_1", "horn_bus"]:
		if ResourceLoader.exists(dir + n + ".wav"):
			_horn_streams.append(load(dir + n + ".wav"))
	if _engine_stream != null:
		for i in ENGINE_VOICES:
			var p := AudioStreamPlayer3D.new()
			p.stream = _engine_stream
			p.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
			p.unit_size = 6.0
			p.max_distance = ENGINE_RANGE + 6.0
			p.volume_db = -14.0
			p.autoplay = false
			add_child(p)
			_engines.append({"player": p, "veh": null})
	if ResourceLoader.exists(dir + "bus_chime.wav"):
		_chime_stream = load(dir + "bus_chime.wav")
		_beep_stream = load(dir + "bus_beep.wav") if ResourceLoader.exists(dir + "bus_beep.wav") else null
		_door_player = AudioStreamPlayer3D.new()
		_door_player.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
		_door_player.unit_size = 8.0
		_door_player.max_distance = 45.0
		_door_player.volume_db = -6.0
		add_child(_door_player)
	for i in 2:
		var h := AudioStreamPlayer3D.new()
		h.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
		h.unit_size = 10.0
		h.max_distance = 90.0
		h.volume_db = -4.0
		add_child(h)
		_horns.append(h)


func _update_engines() -> void:
	if _engines.is_empty():
		return
	var me := _viewer()
	var cand: Array = []
	for v: TrafficVeh in sim.vehicles:
		if v.kind == "bike" or v.kind == "scooter":
			continue
		var d := v.pos.distance_to(me)
		if d < ENGINE_RANGE:
			cand.append([d, v])
	cand.sort_custom(func(a, b): return a[0] < b[0])
	for i in _engines.size():
		var e: Dictionary = _engines[i]
		var p: AudioStreamPlayer3D = e["player"]
		if i < cand.size():
			var v: TrafficVeh = cand[i][1]
			e["veh"] = v
			if not p.playing:
				p.play(_rng.randf() * 0.9)
		else:
			e["veh"] = null
			if p.playing:
				p.stop()
	_follow_engines()


func _follow_engines() -> void:
	for e in _engines:
		var v: TrafficVeh = e["veh"]
		var p: AudioStreamPlayer3D = e["player"]
		if v == null or v.node == null or not is_instance_valid(v.node):
			if p.playing:
				p.stop()
			continue
		p.global_position = (v.node as Node3D).global_position + Vector3(0, 0.6, 0)
		var base := 0.7 if v.kind == "bus" else 0.9
		p.pitch_scale = base + clampf(v.speed / 13.0, 0.0, 1.0) * 0.9
		p.volume_db = -16.0 + clampf(v.speed / 13.0, 0.0, 1.0) * 5.0 + (3.0 if v.kind == "bus" else 0.0)


## Türklang eines Busses (Auftrag 56): „Ding-dong“ beim Öffnen, Piepen beim Schließen; nur nahe am Betrachter.
func door_sound(body: Node3D, opening: bool) -> void:
	if _door_player == null:
		return
	var me := _viewer()
	if body.global_position.distance_to(Vector3(me.x, 0.0, me.y)) > 40.0:
		return
	var st: AudioStream = _chime_stream if opening else _beep_stream
	if st == null or _door_player.playing:
		return
	_door_player.stream = st
	_door_player.global_position = body.global_position + Vector3(0, 1.8, 0)
	_door_player.play()


func horn_streams() -> Array:
	return _horn_streams


func _honk(v: TrafficVeh) -> void:
	if v.node == null or not is_instance_valid(v.node):
		return
	stats["honks"] += 1
	var at := (v.node as Node3D).global_position
	var h: AudioStreamPlayer3D = null
	for p in _horns:
		if h == null and not p.playing:
			h = p
	if h != null and not _horn_streams.is_empty():
		h.stream = _horn_streams[2] if (v.kind == "bus" and _horn_streams.size() > 2) else _horn_streams[_rng.randi() % mini(2, _horn_streams.size())]
		var riding: Object = game.get("riding")
		if v.kind == "bike" and riding != null and riding.has_method("_bell_stream"):
			h.stream = riding.call("_bell_stream")          # ein Rad klingelt
		h.global_position = at + Vector3(0, 1.0, 0)
		h.play()
	Events.send("traffic_honk", {"vehicle_kind": v.kind})
	# Auftrag 63: dieselbe Wirkung wie beim Spieler (Leute und Autos davor)
	var way := v.dir
	if v.block_kind == "ped" and v.block_at != Vector2.INF and v.block_at.distance_to(v.pos) < 25.0:
		way = (v.block_at - v.pos).normalized()          # in der Kurve steht er nicht geradeaus vor der Nase
	Events.send("horn", {"pos": at, "dir": Vector3(way.x, 0.0, way.y), "hl": v.hl, "hw": v.hw, "speed": v.speed,
			"who": "bus" if v.kind == "bus" else "traffic", "id": v.id})


# ====================================================================================================== Speichern

## Der Verkehr selbst wird nicht gespeichert (er ergibt sich neu); nur die Zähler, damit Missionen sie lesen können.
func _register_save() -> void:
	if not GameState.has_method("register_section"):
		return
	GameState.call("register_section", SAVE_ID, Callable(self, "_save_section"), Callable(self, "_load_section"), Callable(self, "_reset_section"))


func _save_section() -> Dictionary:
	return stats.duplicate()


func _reset_section() -> void:
	for k in stats:
		stats[k] = 0


func _load_section(data: Dictionary) -> void:
	for k in stats:
		stats[k] = int(data.get(k, stats[k]))
