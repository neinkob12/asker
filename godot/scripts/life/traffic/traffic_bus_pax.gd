class_name TrafficBusPax
extends Node
## Fahrgäste an den Bushaltestellen (Auftrag 56): Wartende stehen am Bordstein, wenn ein Bus zur Haltestelle kommt, gehen bei
## offenen Türen zur vorderen Tür und steigen ein (die Figur verschwindet an der Tür); Aussteigende erscheinen an der Tür und
## gehen als Passanten in die Stadt. Der Bus zählt seine Fahrgäste an Bord (`TrafficVeh.pax_aboard`). Nur Figuren nahe am
## Betrachter (`NEAR`); ferne Halte laufen ohne Figuren, nur mit der Zahl. Jede Figur hat eine Frist (`LIFE_MAX`): wer festhängt,
## wird ausgeblendet, nichts bleibt für immer stehen. Figuren sind ganz normale `Pedestrian`.
## Stellwerte stehen unten; `--passengers=0` schaltet es ab.

const B := preload("res://scripts/life/traffic/traffic_balance.gd")
const FigureReserve := preload("res://scripts/wanted/figure_reserve.gd")
const NEAR := 70.0                        # nur Halte näher am Betrachter bekommen Figuren
const WAIT_MAX := 3                       # so viele warten höchstens an einer Haltestelle
const ALIGHT_MAX := 3
const MAX_FIGURES := 10                   # insgesamt höchstens so viele Figuren (Wartende, Ein- und Aussteigende)
const MAX_FLED := 24                      # mit Leuten, die aus dem Bus rennen (Auftrag 67), höchstens so viele
const FLED_AWAY := 45.0                   # so weit rennen sie weg (m)
const APPROACH := 16.0                    # so weit vor dem Halt (Meter) stellen sich Wartende hin
const KERB := 2.3                         # Abstand der Wartenden von der Bus-Seitenwand (m)
const DOORS := [4.64, 0.10, -3.98]        # Türen (vorn, Mitte, hinten): so weit vor der Wagenmitte (negativ = dahinter)
const BOARD_REACH := 1.3                  # so nah an der Tür steigt jemand ein
const WALK := 1.6
const LIFE_MAX := 50.0                    # so lange darf eine Figur höchstens im Ablauf sein (s); danach weg
const STRAY_MIN := 6.0                    # Aussteigende laufen mindestens so lange herum, bevor sie verschwinden dürfen
const FREE_DIST := 45.0
const CAPACITY := 40
const SITE_NEAR := 60.0                   # Dauerwartende stehen, solange der Betrachter näher ist (Streaming-Radius)
const SITE_FAR := 90.0                    # weiter weg werden sie wieder entfernt (Haltestelle ruht)
const SITE_GROUP_MAX := 3                 # Gruppengröße 1 bis 3, fest je Haltestelle
const SITE_RESPAWN := 40.0                # so lange bleibt eine Haltestelle leer, nachdem alle eingestiegen oder gegangen sind (s)
const SITE_MERGE := 4.0                   # Haltepunkte näher als so viel zählen als eine Haltestelle
const BUS_HW := 1.30                      # halbe Busbreite für die Aufstellung am Bordstein
const BUS_FRONT_DOOR := 1.5               # vordere Tür liegt so weit hinter dem Haltepunkt (Front des Busses)

var system: Node
var enabled := true
var recs: Array = []
var stats := {"waited": 0, "boarded": 0, "alighted": 0, "freed": 0, "late": 0, "fled": 0}

var force_wait := -1                      # Prüfungen: feste Zahl Wartender (-1 = gewürfelt)
var force_near := false                   # Prüfungen: Figuren auch weit vom Betrachter
var force_out := -1                       # Prüfungen: feste Zahl Aussteigender

var sites: Array = []                     # Haltestellen: {pos, dir, spawned, cooldown, cycle}
var site_of: Dictionary = {}              # "linie:nummer" -> Index in `sites`
var force_site_near := false              # Prüfungen: Dauerwartende unabhängig vom Betrachter

var _next_seed := 0


func setup(sys: Node) -> void:
	system = sys
	var args: Dictionary = sys.game.get("args") if sys.game != null and sys.game.get("args") != null else {}
	enabled = String(args.get("passengers", "1")) != "0"
	_build_sites()
	if enabled:
		FigureReserve.register(system.game, "busgast", self, 4, 33000)


## Haltestellen aus den Buslinien des Netzes: Haltepunkt (Front des Busses) als Ort und Fahrtrichtung.
func _build_sites() -> void:
	sites.clear()
	site_of.clear()
	var net: TrafficNet = system.sim.net if system != null and system.sim != null else null
	if net == null:
		return
	for b in net.buses:
		var stops: Array = b["stops"]
		var lanes: Array = b["lanes"]
		for si in stops.size():
			var d := float(stops[si])
			var acc := 0.0
			for k in lanes:
				var lane_len := float(net.length[int(k)])
				if d < acc + lane_len:
					var s := d - acc
					var pos := net.pos_at(int(k), s)
					var dir := net.dir_at(int(k), s)
					var idx := -1
					for i in sites.size():
						if (sites[i]["pos"] as Vector2).distance_to(pos) < SITE_MERGE:
							idx = i
							break
					if idx < 0:
						sites.append({"pos": pos, "dir": dir, "spawned": false, "cooldown": 0.0, "cycle": 0, "pull": -1.0})
						idx = sites.size() - 1
					var c := float(stops[si]) - float(B.DIMS["bus_solo"][0])
					var kerbs: Array = b.get_or_add("kerbs", [])
					kerbs.append({"c": c, "pull": 0.0, "in": clampf(s - float(B.DIMS["bus_solo"][0]) - 1.0, 1.0, B.BUS_KERB_RAMP),
						"out": clampf(lane_len - (s - float(B.DIMS["bus_solo"][0])) - 1.0, 1.0, B.BUS_KERB_OUT), "site": idx, "lane": int(k), "s": s})
					site_of["%s:%d" % [String(b["id"]), si]] = idx
					break
				acc += lane_len


func count() -> int:
	return recs.size()


func _physics_process(delta: float) -> void:
	if not enabled or system == null or system.sim == null:
		return
	var viewer: Vector2 = system.sim.viewer
	for v: TrafficVeh in system.sim.vehicles:
		if v.kind != "bus":
			continue
		_watch_bus(v, viewer)
	_tick_sites(viewer, delta)
	for rec in recs.duplicate():
		_tick(rec, delta)
	_update_holds()


## Dauerwartende: Jede Haltestelle hat eine kleine Gruppe (1 bis 3, fest aus dem Haltestellen-Index), solange der Betrachter
## im Streaming-Radius ist. Sie stehen am Bordstein, blicken zur Straße und setzen sich nie.
func _tick_sites(viewer: Vector2, delta: float) -> void:
	for i in sites.size():
		var site: Dictionary = sites[i]
		var d: float = (site["pos"] as Vector2).distance_to(viewer)
		if float(site["pull"]) < 0.0 and (Engine.get_physics_frames() + i) % 7 == 0:     # gleich nach dem Start, einmal je Halt
			_measure_kerb(i)
		var alive := _site_recs(i)
		if bool(site["spawned"]):
			if alive.is_empty():
				site["spawned"] = false              # alle eingestiegen oder gegangen
				site["cooldown"] = SITE_RESPAWN
			elif d > SITE_FAR and not force_site_near:
				for rec in alive:
					if rec["mode"] == "idle":
						_remove(rec)
				site["spawned"] = false
				site["cooldown"] = 0.0
			continue
		site["cooldown"] = maxf(0.0, float(site["cooldown"]) - delta)
		if (d < SITE_NEAR or force_site_near) and float(site["cooldown"]) <= 0.0:
			_spawn_site_group(i)


## Wie weit muss der Bus nach rechts, damit die Türen am Bordstein stehen? Gemessen einmal je Haltestelle an der echten Welt: seitlich
## nach der ersten Stufe über 8 cm suchen, an fünf Stellen längs des Busses, die nächste zählt. Steht im Streifen ein geparktes
## Auto oder ein Mast, zieht der Bus nur so weit, wie Platz ist (oder gar nicht).
func _measure_kerb(idx: int) -> void:
	for v: TrafficVeh in system.sim.vehicles:
		if v.kind == "bus" and v.pos.distance_to(sites[idx]["pos"]) < 45.0:
			return                                   # nicht unter einem Bus verstellen, der gerade hier ist
	var space: PhysicsDirectSpaceState3D = system.get_world_3d().direct_space_state
	var net: TrafficNet = system.sim.net
	var hw: float = B.DIMS["bus_solo"][1]
	var hl: float = B.DIMS["bus_solo"][0]
	var site: Dictionary = sites[idx]
	for b in net.buses:
		for k in b.get("kerbs", []):
			if int(k["site"]) != idx:
				continue
			var best := INF
			var found := 0
			for e in 5:
				var s: float = float(k["s"]) - 0.4 - float(e) * (hl * 2.0 - 1.2) / 4.0
				var p := net.pos_at(int(k["lane"]), s)
				var r := TrafficNet.right_of(net.dir_at(int(k["lane"]), s))
				var base := _hit_y(space, p)
				if base == INF:
					continue
				found += 1
				var x := hw + 0.05
				while x < hw + B.BUS_KERB_MAX + 0.6:
					var y := _hit_y(space, p + r * x)
					if y != INF and y > base + 0.08:
						best = minf(best, x)
						break
					x += 0.05
			if found < 5:
				return                                 # Welt hier noch nicht geladen: später noch einmal
			var pull := 0.0
			if best < INF:
				pull = clampf(best - hw - B.BUS_KERB_GAP, 0.0, B.BUS_KERB_MAX)
			# der Übergang (Smoothstep) ist in der Mitte 1,5-mal so steil wie im Mittel
			pull = minf(pull, minf(float(k["in"]), float(k["out"])) * B.BUS_KERB_SLOPE)
			pull = _clear_of_parked(space, net, k, pull)
			k["pull"] = pull if pull > 0.15 else 0.0
			site["pull"] = float(k["pull"])
	if float(site["pull"]) < 0.0:
		site["pull"] = 0.0


## Geparkte Autos neben Anfahrt, Halt und Ausfahrt: so weit nach rechts, dass überall 25 cm Luft bleiben.
func _clear_of_parked(space: PhysicsDirectSpaceState3D, net: TrafficNet, k: Dictionary, pull: float) -> float:
	var hl: float = B.DIMS["bus_solo"][0]
	var hw: float = B.DIMS["bus_solo"][1]
	var lane := int(k["lane"])
	var mid := float(k["s"]) - hl
	var d := -float(k["in"]) - hl
	while d < float(k["out"]) + hl:
		var s := mid + d
		var span: float = k["in"] if d < 0.0 else k["out"]
		var t := 1.0 - maxf(0.0, absf(d) - hl) / span
		d += 0.7
		if s < 0.0 or s > float(net.length[lane]) or t <= 0.05:
			continue
		var f := t * t * (3.0 - 2.0 * t)
		var p := net.pos_at(lane, s)
		var r := TrafficNet.right_of(net.dir_at(lane, s))
		var a := Vector3(p.x, 0.75, p.y)
		var q := PhysicsRayQueryParameters3D.create(a, a + Vector3(r.x, 0, r.y) * (hw + pull + 0.4), 4)
		var hit := space.intersect_ray(q)
		if hit.is_empty() or "veh" in hit["collider"]:
			continue
		pull = minf(pull, maxf(0.0, a.distance_to(hit["position"]) - hw - 0.25) / f)
	return pull


func _hit_y(space: PhysicsDirectSpaceState3D, p: Vector2) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 2.4, p.y), Vector3(p.x, -1.0, p.y), 1)
	var hit := space.intersect_ray(q)
	return float(hit["position"].y) if not hit.is_empty() else INF


## Gehwegpunkt der Haltestelle, die `v` als Nächstes anfährt; hat die Linie keine mehr, die letzte.
func stop_point(v: TrafficVeh) -> Vector3:
	var i: int = int(site_of.get("%s:%d" % [v.line_id, clampi(v.next_stop, 0, maxi(0, v.stops.size() - 1))], -1))
	if i < 0:
		if sites.is_empty():
			return Vector3.INF
		i = 0
	var site: Dictionary = sites[i]
	var p: Vector2 = (site["pos"] as Vector2) - (site["dir"] as Vector2) * 3.0 \
			+ TrafficNet.right_of(site["dir"]) * (BUS_HW + maxf(0.0, float(site["pull"])) + KERB - 0.4)
	return Vector3(p.x, 0.2, p.y)


func _site_recs(idx: int) -> Array:
	var out: Array = []
	for rec in recs:
		if int(rec.get("site", -1)) == idx:
			out.append(rec)
	return out


func _spawn_site_group(idx: int) -> void:
	var site: Dictionary = sites[idx]
	var r := RandomNumberGenerator.new()
	r.seed = hash(["busstop", idx, int(site["cycle"])])
	site["cycle"] = int(site["cycle"]) + 1
	var n := r.randi_range(1, SITE_GROUP_MAX)
	var dir: Vector2 = site["dir"]
	var right := TrafficNet.right_of(dir)
	for i in n:
		if recs.size() >= MAX_FIGURES:
			break
		var jitter := (float(i) - 0.5 * float(n - 1)) * 1.2 + r.randf_range(-0.3, 0.3)
		var p: Vector2 = (site["pos"] as Vector2) - dir * (BUS_FRONT_DOOR - jitter) + right * (BUS_HW + maxf(0.0, float(site["pull"])) + KERB - 0.8 * signf(maxf(0.0, float(site["pull"]))) + r.randf_range(0.0, 0.7))
		var ped := _make(Vector3(p.x, _ground_y(p), p.y), dir)
		ped.begin_act("phone" if r.randf() < 0.45 else "look")
		var rec := _add(ped, null, "idle")
		rec["site"] = idx
		rec["spot"] = ped.global_position
		stats["waited"] += 1
	site["spawned"] = true


## Der Bus wartet nicht ab, solange jemand zur Tür geht (Frist `BUS_HOLD_MAX` in der Simulation).
func _update_holds() -> void:
	for v: TrafficVeh in system.sim.vehicles:
		if v.kind == "bus":
			v.pax_hold = false
	for rec in recs:
		if rec["mode"] == "board":
			var v := _bus_of(int(rec["bus"]))
			if v != null:
				v.pax_hold = true


func _near(v: TrafficVeh, viewer: Vector2) -> bool:
	return force_near or v.pos.distance_to(viewer) < NEAR


func _rng_for(v: TrafficVeh, salt: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([v.seed_value, v.next_stop, salt])
	return r


func _door_point(v: TrafficVeh, ahead := 0.0, lat := 0.0, door := 0) -> Vector3:
	var p := v.pos + v.dir * (float(DOORS[door]) + ahead) + TrafficNet.right_of(v.dir) * (v.hw + lat)
	return Vector3(p.x, _ground_y(p), p.y)


func _ground_y(p: Vector2) -> float:
	var y := 0.0
	var space: PhysicsDirectSpaceState3D = system.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 1.5, p.y), Vector3(p.x, -2.0, p.y), 1)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		y = float(hit["position"].y)
	return y + 0.02


# ------------------------------------------------------------------------------------------------ Busse beobachten

func _watch_bus(v: TrafficVeh, viewer: Vector2) -> void:
	# Anfahrt: Wartende stellen sich an den Bordstein
	if v.state == "drive" and v.next_stop < v.stops.size() and v.pax_wait != v.next_stop:
		var sd: float = float(v.stops[v.next_stop]) - v.front()
		if sd > 0.0 and sd < APPROACH:
			v.pax_wait = v.next_stop
			var si := int(site_of.get("%s:%d" % [v.line_id, v.next_stop], -1))
			var had := 0
			if si >= 0:
				for rec in _site_recs(si):
					if rec["mode"] == "idle":
						rec["mode"] = "wait"
						rec["bus"] = v.id
						rec["life"] = 0.0
						had += 1
			if had == 0 and _near(v, viewer):
				_spawn_waiting(v, sd)
		return
	if v.state != "dwell" or v.dwell_total <= 0.0 or v.extra_stop:
		return
	# Türen offen: aussteigen, dann einsteigen
	if v.pax_done or v.door_target() < 0.5 or v.dwell_total - v.dwell < 1.6:
		return
	v.pax_done = true
	var r := _rng_for(v, 1)
	var out_n := mini(r.randi_range(0, ALIGHT_MAX), v.pax_aboard) if force_out < 0 else force_out
	v.pax_aboard -= out_n
	if _near(v, viewer):
		var riders := _riders_of(v)
		for i in out_n:
			# in der Nähe geht jemand sichtbar von seinem Platz zur mittleren oder hinteren Tür
			if riders != null and riders.alight(1 + i % 2, 1, _stepped_out.bind(v)):
				stats["alighted"] += 1
			else:
				_spawn_alighting(v, r, i)
	var inside := 0
	for rec in recs:
		if rec["bus"] == v.id and rec["mode"] == "wait":
			inside += 1
			rec["mode"] = "board"
			rec["t"] = 0.0
			var ped: Pedestrian = rec["ped"]
			rec["goal"] = _door_point(v, 0.0, 0.5)
			ped.walk_path(PackedVector3Array([rec["goal"]]), WALK)
	# Ohne sichtbare Wartende steigen in der Ferne trotzdem ein paar zu (nur die Zahl)
	if inside == 0 and not _near(v, viewer):
		v.pax_aboard = mini(CAPACITY, v.pax_aboard + r.randi_range(0, 3))


func _riders_of(v: TrafficVeh) -> Node3D:
	var body := v.node as TrafficBody
	return body.transit.riders if body != null and is_instance_valid(body) and body.transit != null else null


func _stepped_out(seed_value: int, _door: int, pos: Vector3, v: TrafficVeh) -> void:
	if not is_inside_tree() or recs.size() >= MAX_FIGURES + 2:
		return
	_send_off(_make(Vector3(pos.x, _ground_y(Vector2(pos.x, pos.z)), pos.z), TrafficNet.right_of(v.dir), seed_value), v, _rng_for(v, 3 + seed_value))


## Aus dem Bus gerannt (Auftrag 67): steht jetzt draußen und flieht vor `from`. Dieselbe Person wie eben drinnen.
func fled(seed_value: int, pos: Vector3, from: Vector3) -> Pedestrian:
	if not is_inside_tree() or recs.size() >= MAX_FLED:
		return null
	var out := pos - from
	var ped := _make(Vector3(pos.x, _ground_y(Vector2(pos.x, pos.z)), pos.z), Vector2(out.x, out.z), seed_value)
	_add(ped, null, "fled")
	ped.temper = "flee"
	ped.flee_from = from
	ped.flee_min = FLED_AWAY
	ped.call("_begin_flee")
	stats["fled"] += 1
	return ped


## Ausgestiegen: vom Bus weg auf den Gehweg und als Passant weiter.
func _send_off(ped: Pedestrian, v: TrafficVeh, r: RandomNumberGenerator) -> void:
	var rec := _add(ped, v, "alight")
	var pos := ped.global_position
	var away := Vector2(pos.x, pos.z) + v.dir * r.randf_range(-6.0, 8.0) + TrafficNet.right_of(v.dir) * (3.0 + r.randf_range(0.0, 2.0))
	rec["goal"] = Vector3(away.x, pos.y, away.y)
	ped.walk_path(PackedVector3Array([rec["goal"]]), WALK)


func _spawn_waiting(v: TrafficVeh, sd: float) -> void:
	var r := _rng_for(v, 2)
	var n := r.randi_range(0, WAIT_MAX) if force_wait < 0 else force_wait
	for i in n:
		if recs.size() >= MAX_FIGURES:
			return
		var jitter := (float(i) - 0.5 * float(n - 1)) * 1.2 + r.randf_range(-0.3, 0.3)
		var base := _door_point(v, sd + jitter, KERB + r.randf_range(0.0, 0.7))
		var ped := _make(base, v.dir)
		ped.begin_act("phone" if r.randf() < 0.45 else "look")
		var rec := _add(ped, v, "wait")
		rec["spot"] = base
		stats["waited"] += 1


func _spawn_alighting(v: TrafficVeh, r: RandomNumberGenerator, i: int) -> void:
	if recs.size() >= MAX_FIGURES:
		return
	var door := i % 2                         # aus der vorderen oder der mittleren Tür
	var pos := _door_point(v, 0.35 * float(i >> 1), 0.15, door)
	var ped := _make(pos, TrafficNet.right_of(v.dir))
	_send_off(ped, v, r)
	stats["alighted"] += 1


## Fertig aus dem Vorrat (Auftrag 56, `tempo`); wer gerade noch sichtbar im Wagen saß (`seed_value`), wird mit demselben Aussehen gebaut.
func _make(pos: Vector3, look_dir: Vector2, seed_value := -1) -> Pedestrian:
	var ped: Pedestrian
	if seed_value >= 0:
		ped = Pedestrian.new()
		add_child(ped)
		ped.setup(seed_value, {}, "civil")
		ped.global_position = pos
	else:
		ped = FigureReserve.civilian(system.game, "busgast", self, 33000 + _next_seed, pos)
	ped.name = "Busgast%d" % _next_seed
	ped.set_meta("seed", int(ped.rng.seed))
	_next_seed += 1
	var yaw := atan2(-look_dir.x, -look_dir.y)
	ped.rotation.y = yaw
	ped.look_yaw = yaw
	ped.stand_yaw = yaw
	return ped


func _add(ped: Pedestrian, v: TrafficVeh, mode: String) -> Dictionary:
	var rec := {"ped": ped, "bus": v.id if v != null else -1, "mode": mode, "t": 0.0, "goal": ped.global_position, "spot": ped.global_position, "life": 0.0}
	recs.append(rec)
	return rec


# ------------------------------------------------------------------------------------------------ eine Figur

func _bus_of(id: int) -> TrafficVeh:
	for v: TrafficVeh in system.sim.vehicles:
		if v.id == id:
			return v
	return null


func _remove(rec: Dictionary) -> void:
	var ped = rec["ped"]
	if is_instance_valid(ped):
		(ped as Node).queue_free()
		stats["freed"] += 1
	recs.erase(rec)


func _xz(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _tick(rec: Dictionary, delta: float) -> void:
	var ped = rec["ped"]
	if not is_instance_valid(ped):
		recs.erase(rec)
		return
	var me: Pedestrian = ped
	rec["t"] = float(rec["t"]) + delta
	rec["life"] = float(rec["life"]) + delta
	var st: int = me.state
	var down: bool = me.dead or me.knocked_out or st in [Pedestrian.State.RAGDOLL, Pedestrian.State.GETUP, Pedestrian.State.KO, Pedestrian.State.STAGGER, Pedestrian.State.DEAD, Pedestrian.State.FLEE, Pedestrian.State.THREAT, Pedestrian.State.FIGHT, Pedestrian.State.AIM]
	if rec["mode"] == "fled" and st == Pedestrian.State.FLEE and not me.dead:
		return
	if down:
		recs.erase(rec)          # gehört jetzt den anderen Systemen (Panik, Treffer): nicht mehr unser Ablauf
		return
	var pos := me.global_position
	var mode := String(rec["mode"])
	var bus := _bus_of(int(rec["bus"]))
	match mode:
		"idle":
			# Bleibt am Bordstein: kein Weglaufen, kein Hinsetzen (nach einer Pause wieder stehen und zur Straße blicken)
			rec["life"] = 0.0
			if st == Pedestrian.State.PAUSE or st == Pedestrian.State.SIT:
				var back := _xz(pos, rec["spot"])
				if back > 0.8:
					me.walk_path(PackedVector3Array([rec["spot"]]), WALK)
				else:
					me.begin_act("look" if int(rec["t"]) % 2 == 0 else "phone")
					me.stand_yaw = me.look_yaw
			elif st == Pedestrian.State.ORDER and _xz(pos, rec["spot"]) > 6.0:
				me.walk_path(PackedVector3Array([rec["spot"]]), WALK)
		"wait":
			# Der Bus fährt ohne uns weiter (kam nicht zum Halt): nach einer Weile verschwinden
			if bus == null or (bus.state == "drive" and bus.next_stop > int(bus.pax_wait)) or float(rec["life"]) > 45.0:
				_leave(rec, me)
		"board":
			if bus == null or bus.state != "dwell" or bus.dwell < TrafficVeh.DOOR_CLOSE_LEAD:
				stats["late"] += 1
				_leave(rec, me)
				return
			var goal := _door_point(bus, 0.0, 0.5)
			rec["goal"] = goal
			var dist := _xz(pos, goal)
			if dist < BOARD_REACH or (float(rec["t"]) > 3.0 and dist < 3.0 and me.state != Pedestrian.State.ORDER):
				bus.pax_aboard = mini(CAPACITY, bus.pax_aboard + 1)
				stats["boarded"] += 1
				var riders := _riders_of(bus)
				if riders != null:
					riders.board(int(me.get_meta("seed", 33000)), pos, 0)      # steigt vorn ein und sucht sich drinnen einen Platz
				_remove(rec)
				return
			if me.state != Pedestrian.State.ORDER and float(rec["t"]) > 0.6:
				me.walk_path(PackedVector3Array([goal]), WALK)
			if float(rec["t"]) > 20.0:
				_leave(rec, me)
		"alight":
			if _xz(pos, rec["goal"]) < 2.0 or (float(rec["t"]) > 3.0 and me.state != Pedestrian.State.ORDER):
				rec["mode"] = "stray"
				rec["t"] = 0.0
				me.state = Pedestrian.State.PAUSE
				me.pause_time = 1.5
		"fled":
			rec["mode"] = "stray"                # ausgerannt: ab jetzt ein Passant, der verschwindet, wenn niemand hinsieht
			rec["t"] = 0.0
			rec["fled"] = true
		"stray":
			var cam := get_viewport().get_camera_3d()
			var far: bool = cam == null or cam.global_position.distance_to(pos) > FREE_DIST or not cam.is_position_in_frustum(pos + Vector3(0, 1, 0))
			if float(rec["t"]) > STRAY_MIN and far:
				_remove(rec)
	if float(rec["life"]) > LIFE_MAX and rec in recs and not rec.has("fled"):
		_remove(rec)


## Wer nicht mehr einsteigt, geht ein Stück weg und wird dann als Passant behandelt (`stray`).
func _leave(rec: Dictionary, me: Pedestrian) -> void:
	rec["mode"] = "stray"
	rec["t"] = 0.0
	me.state = Pedestrian.State.PAUSE
	me.pause_time = 1.0
