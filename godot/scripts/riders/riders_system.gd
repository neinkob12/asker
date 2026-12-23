class_name RidersSystem
extends Node
## System „Zweiradfahrer“ (Auftrag 55, Strang „riders“): Rad- und Rollerfahrer im Verkehr lassen sich vom Rad holen (E), schlagen
## und erschießen, das Auto des Spielers wirft sie ab. Danach liegt das Rad als echtes Physikobjekt (`FallenBike`) auf der Straße
## und wird zu einem Rad, das der Spieler wieder aufheben kann; der Fahrer fällt als Ragdoll, steht wieder auf und flieht, pöbelt,
## ruft die Polizei oder geht auf den Spieler los. Stellwerte: `RidersBalance`; Beschreibung: docs/zweiraeder.md.
##
## Andockstellen (alles über Gruppen, Ereignisse und `has_method`, nichts über fremde Klassen):
##   Gruppe `riders_handler`   dieses System; `TrafficBody` fragt hier `hint_for`, `pull_rider`, `punch_rider`, `shoot_rider`
##   Ereignis `rider_rammed`   vom Verkehr, wenn das Spielerauto ein Zweirad rammt (`handled` wird auf true gesetzt)
##   Ereignis `rider_knocked_off` (neu) `rider` (Pedestrian), `bike` (FallenBike), `cause` ("pull", "punch", "shot", "ram", "test"), `dead`
##   Ereignis `rider_bike_landed` (neu) `bike` (TwoWheeler), wenn ein gestürztes Rad liegt und aufsteigbar ist
##   Ereignis `crime` `assault`, wenn der Spieler jemanden vom Rad holt oder schlägt, und wenn der Fahrer die Polizei ruft
##   Ereignis `cheats_collect` Testmenü, Gruppe „Zweiräder“
## Der Verkehr gibt ein Rad über `TrafficSystem.detach_two_wheeler` frei; der Fahrer wird ein `Pedestrian` in `game.peds`.

const B := preload("res://scripts/riders/riders_balance.gd")
const SAVE_ID := "riders"

var game: Node
var enabled := false
var stats := {"pulled": 0, "punched": 0, "shot": 0, "killed": 0, "rammed": 0, "thrown": 0, "stood_up": 0, "bikes_down": 0, "bikes_landed": 0}
var riders: Array = []                 # {ped, phase, t, delay, punched, reaction, react_t, dead_t}
var bikes: Array = []                  # FallenBike, solange sie rutschen
var landed: Array = []                 # {two: TwoWheeler, t}: liegende Räder, die der Spieler aufheben kann
var _rng := RandomNumberGenerator.new()
var _clean_t := 0.0


func setup(g: Node) -> void:
	game = g
	var args: Dictionary = g.get("args") if g.get("args") != null else {}
	if not B.ENABLED or String(args.get("riders", "1")) == "0":
		print("Zweiradfahrer: aus")
		set_physics_process(false)
		return
	_rng.seed = B.SEED
	enabled = true
	add_to_group("riders_handler")
	Events.on("rider_rammed", _on_rammed)
	Events.on("cheats_collect", _on_cheats_collect)
	if GameState.has_method("register_section"):
		GameState.call("register_section", SAVE_ID, Callable(self, "_save_section"), Callable(self, "_load_section"), Callable(self, "_reset_section"))


func _exit_tree() -> void:
	Events.off("rider_rammed", _on_rammed)
	Events.off("cheats_collect", _on_cheats_collect)


# ====================================================================================================== Fragen des Verkehrs

## Hinweistext, wenn der Spieler diesen Fahrer ansieht („E  Runterziehen“), sonst leer.
func hint_for(body: Node, player: Node) -> String:
	if not enabled or not _can_pull(body, player):
		return ""
	return "E  Runterziehen"


## Der Fahrer, den der Spieler gerade greifen kann, ohne ihn genau anzusehen (Auftrag 63): Ein Rad fährt in einer halben Sekunde vorbei, der
## Blickstrahl trifft es kaum.
func rider_in_reach(player: Node3D) -> Node:
	if not enabled:
		return null
	var fwd := -player.global_transform.basis.z
	fwd = Vector3(fwd.x, 0.0, fwd.z).normalized()
	var best: Node = null
	var best_d := B.PULL_RANGE
	for n in get_tree().get_nodes_in_group("traffic_vehicles"):
		var body := n as Node3D
		if body == null or body.global_position.distance_squared_to(player.global_position) > 64.0 or not _can_pull(body, player):
			continue
		var to := body.global_position - player.global_position
		to.y = 0.0
		var d := to.length()
		if d < best_d and (d < 1.0 or fwd.dot(to / d) > B.REACH_CONE):
			best_d = d
			best = body
	return best


func _can_pull(body: Node, player: Node) -> bool:
	if body == null or not is_instance_valid(body) or not body.has_method("has_rider") or not body.has_rider():
		return false
	if player == null or not is_instance_valid(player):
		return false
	return (player as Node3D).global_position.distance_to((body as Node3D).global_position) <= B.PULL_RANGE


## E: der Spieler zieht den Fahrer vom Rad.
func pull_rider(body: Node, player: Node) -> Dictionary:
	if not enabled or not _can_pull(body, player):
		return {}
	var away := (body as Node3D).global_position - (player as Node3D).global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.05 else -(player as Node3D).global_transform.basis.z
	var res := knock_off(body, {"impulse": away * (B.PULL_SPEED_BOOST + 1.5), "cause": "pull", "damage": B.PULL_DAMAGE,
			"from": (player as Node3D).global_position})
	if bool(res["ok"]):
		stats["pulled"] += 1
		Sfx.play(B.SOUND_PULL, -4.0)
		_report_assault((body as Node3D).global_position if is_instance_valid(body) else (player as Node3D).global_position)
	return res


## Faustschlag: wirft den Fahrer meistens vom Rad, sonst wackelt er und wird langsamer.
func punch_rider(body: Node, direction: Vector3, damage: float, from_pos: Vector3) -> void:
	if not enabled or not B.PUNCH_ON or body == null or not body.has_method("has_rider") or not body.has_rider():
		return
	stats["punched"] += 1
	var pos := (body as Node3D).global_position
	_report_assault(pos)
	var d := Vector3(direction.x, 0.0, direction.z)
	d = d.normalized() if d.length() > 0.05 else Vector3.FORWARD
	if _rng.randf() < B.PUNCH_KNOCKDOWN_CHANCE:
		knock_off(body, {"impulse": d * B.PUNCH_PUSH, "cause": "punch", "damage": damage * 0.5, "from": from_pos, "punched": true})
	else:
		var veh = body.get("veh")
		if veh != null:
			veh.speed *= B.PUNCH_WOBBLE_SLOW


## Schuss auf einen Fahrer (aus `Shot.apply`): gibt {zone, damage, killed, ped, rider_hit} zurück, oder ein leeres Dictionary.
func shoot_rider(body: Node, direction: Vector3, damage: float, shooter_pos: Vector3, hit_pos: Vector3, zones := {}) -> Dictionary:
	if not enabled or not B.SHOT_ON or body == null or not body.has_method("has_rider") or not body.has_rider():
		return {}
	var part_zone := String(body.get_meta("shot_zone", ""))      # von `Shot.apply`: Körperteil, das der Strahl getroffen hat
	var ground_y := (body as Node3D).global_position.y
	var rel := hit_pos.y - ground_y
	var d := Vector3(direction.x, 0.0, direction.z)
	d = d.normalized() if d.length() > 0.05 else Vector3.FORWARD
	stats["shot"] += 1
	if part_zone == "" and rel < B.BIKE_ZONE_BELOW:            # `part_zone`: der Schuss traf nachweislich den Menschen (`BodyHit`)
		# Rad oder Roller getroffen: meistens fällt der Fahrer, ohne ernsthaft verletzt zu sein
		if _rng.randf() < B.BIKE_HIT_FALL:
			var r := knock_off(body, {"impulse": d * B.SHOT_PUSH * 0.5, "cause": "shot", "damage": B.BIKE_SHOT_DAMAGE,
					"from": shooter_pos, "zone": "legs"})
			return {"zone": "legs", "damage": B.BIKE_SHOT_DAMAGE, "killed": false, "ped": r.get("ped"), "rider_hit": bool(r["ok"])}
		return {"zone": "bike", "damage": 0.0, "killed": false, "ped": null, "rider_hit": false}
	var zone := part_zone if part_zone != "" else ("head" if rel >= B.HEAD_ZONE_FROM else "torso")
	var mult: float = float(zones.get(zone, B.ZONE_MULT[zone]))
	var dealt := damage * mult
	var veh = body.get("veh")
	var fall := _fall_damage(float(veh.speed) if veh != null else 0.0)
	var killed := dealt + fall >= B.RIDER_HEALTH
	var res := knock_off(body, {"impulse": d * B.SHOT_PUSH, "cause": "shot", "damage": dealt, "from": shooter_pos, "zone": zone, "kill": killed})
	if not bool(res["ok"]):
		return {}
	if killed:
		stats["killed"] += 1
	return {"zone": zone, "damage": dealt, "killed": killed, "ped": res.get("ped"), "rider_hit": true}


func _on_rammed(d: Dictionary) -> void:
	if not enabled or not B.RAM_ON:
		return
	var body: Node = d.get("body") as Node
	if body == null or not is_instance_valid(body) or not body.has_method("has_rider") or not body.has_rider():
		return
	var vel: Vector3 = d.get("velocity", Vector3.ZERO)
	var spd := float(d.get("speed", vel.length()))
	# Auftrag 66: Wer fährt, bekommt genau denselben Stoß wie jemand, der steht (System `impact`); hier kommt er nur vom Rad
	var impact := get_tree().get_first_node_in_group("impact_player")
	if impact != null and spd >= B.RAM_HANDOVER_FROM:
		var r := knock_off(body, {"impulse": (Vector3(vel.x, 0.0, vel.z) * B.RAM_PUSH).limit_length(B.RAM_MAX_PUSH), "cause": "ram", "handover": true})
		if bool(r["ok"]):
			var hit: Dictionary = impact.call("car_hits_rider", r["ped"], game.get("current_vehicle"), vel, spd)
			r["dead"] = bool(hit.get("killed", false))
			stats["rammed"] += 1
			d["handled"] = true
		return
	var dmg := clampf(spd * B.RAM_DAMAGE_PER_MS, 8.0, 90.0)
	var push := Vector3(vel.x, 0.0, vel.z) * B.RAM_PUSH
	push = push.limit_length(B.RAM_MAX_PUSH)
	var res := knock_off(body, {"impulse": push, "cause": "ram", "damage": dmg, "kill": dmg >= B.RAM_KILL_DAMAGE})
	if bool(res["ok"]):
		stats["rammed"] += 1
		d["handled"] = true


# ====================================================================================================== Abwurf

func _fall_damage(speed_now: float) -> float:
	return minf(speed_now * B.FALL_DAMAGE_PER_MS, B.FALL_DAMAGE_MAX)


## Wirft den Fahrer von seinem Rad. `body` ist der Verkehrskörper (`TrafficBody`). Optionen: `impulse` (Vector3, m/s zusätzlich zum Tempo
## des Rades), `cause`, `damage` (Schaden vor dem Sturz), `from` (Ort des Angreifers), `kill` (stirbt), `zone`, `punched`.
## Gibt {ok, ped, bike, dead} zurück. Das Rad verlässt den Verkehr (kein Geisterfahrzeug, kein Hindernis-Rest), wird ein Starrkörper
## und nach dem Liegenbleiben ein Rad zum Aufsteigen; der Fahrer wird ein Passant, der als Ragdoll fällt.
func knock_off(body: Node, opt: Dictionary = {}) -> Dictionary:
	var res := {"ok": false, "ped": null, "bike": null, "dead": false}
	if not enabled or body == null or not is_instance_valid(body) or not body.has_method("has_rider") or not body.has_rider():
		return res
	var veh = body.get("veh")
	var peds_node: Node = game.get("peds")
	if veh == null or peds_node == null:
		return res
	var xf: Transform3D = (body as Node3D).global_transform
	var fwd := Vector3(veh.dir.x, 0.0, veh.dir.y)
	var vel := fwd * float(veh.speed)
	var kind: String = veh.kind
	var seed_value: int = veh.seed_value
	var veh_id: int = veh.id
	var cause := String(opt.get("cause", "test"))
	var two: TwoWheeler = body.call("take_two")
	if two == null:
		return res
	var seat := SeatPose.take(two)              # so saß er eben noch (Auftrag 66): genau so beginnt sein Sturz
	# Der sitzende Fahrer verschwindet sofort vom Rad: Es gibt nur eine Figur, die Ragdoll des Passanten (kein Doppel-Fahrer)
	if two.rider != null:
		two.rider.visible = false
	two.clear_rider()
	var traffic: Node = body.get("system")
	if traffic != null and traffic.has_method("detach_two_wheeler"):
		traffic.call("detach_two_wheeler", body, "rider_" + cause)
	else:
		(body as Node).queue_free()
	var impulse: Vector3 = opt.get("impulse", Vector3.ZERO)
	var kill := bool(opt.get("kill", false))
	var from_pos: Vector3 = opt.get("from", xf.origin - fwd * 3.0)
	# Welche Seite: der Wurf geht in Richtung des Stoßes
	var push := Vector3(impulse.x, 0.0, impulse.z)
	var side := 1.0 if push.dot(xf.basis.x) < 0.0 else -1.0
	if push.length() < 0.2:
		side = 1.0 if _rng.randf() < 0.5 else -1.0
	# das Rad
	var bike := FallenBike.new()
	_bike_parent().add_child(bike)
	bike.setup(two, kind, Transform3D(xf.basis.orthonormalized(), xf.origin), vel + push * 0.4, side)
	bike.settled.connect(_on_bike_settled)
	bikes.append(bike)
	stats["bikes_down"] += 1
	# der Fahrer
	var ped := Pedestrian.new()
	ped.name = "Radfahrer%d" % veh_id
	peds_node.add_child(ped)
	ped.setup(seed_value)
	ped.global_position = xf.origin
	ped.rotation.y = atan2(-fwd.x, -fwd.z) + PI
	ped.pause_time = 6.0
	ped.can_get_up_always = true
	ped.set_meta("rider", true)
	ped.visible = false                         # bis die Ragdoll startet (zwei Bilder), sonst stünde er kurz neben dem Rad
	var dmg := float(opt.get("damage", 0.0)) + _fall_damage(float(veh.speed))
	ped.health = maxf(Balance.PED_HEALTH - dmg, 1.0)
	ped.flee_from = from_pos
	var zone := String(opt.get("zone", ""))
	if kill:
		ped.dead = true
		ped.shot_down = true
		ped.health = 0.0
		ped.last_zone = zone if zone != "" else "torso"
	elif cause == "shot":
		ped.wounded = true
		ped.last_zone = zone
		if (zone == "legs" and ped.health < Balance.PED_HEALTH * B.RIDER_LEG_COLLAPSE and dmg > B.BIKE_SHOT_DAMAGE + 5.0) \
				or ped.health < Balance.PED_HEALTH * 0.15:
			ped.stay_down = true
	var launch := vel * B.LAUNCH_KEEP_SPEED + push + Vector3(0, B.LAUNCH_UP, 0)
	var seated := SeatPose.give(ped, seat)
	var handover := bool(opt.get("handover", false))
	if handover:                                # den Stoß und den Schaden rechnet gleich `impact`, wie bei jedem Fußgänger
		ped.health = Balance.PED_HEALTH
		ped.velocity = vel
		ped.visible = true
	elif seated:
		ped.start_ragdoll(launch)
		ped.visible = true
	riders.append({"ped": ped, "phase": "down" if seated or handover else "delay", "t": 0.0, "delay": B.START_DELAY_FRAMES, "punched": bool(opt.get("punched", false)),
			"reaction": "", "react_t": 0.0, "dead_t": 0.0, "launch": launch, "dir": push})
	Sfx.play_at(B.SOUND_FALL, xf.origin, -4.0)
	res = {"ok": true, "ped": ped, "bike": bike, "dead": kill}
	Events.send("rider_knocked_off", {"rider": ped, "bike": bike, "cause": cause, "dead": kill, "pos": xf.origin})
	_trim()
	return res


## Das Zweirad des Spielers fliegt ohne ihn weiter (Auftrag 66): derselbe Starrkörper wie bei jedem anderen Fahrer. `vel` eigenes Tempo,
## `push` der Stoß. Liegt es, kann er es wieder aufheben.
func drop_bike(two: TwoWheeler, xf: Transform3D, vel: Vector3, push: Vector3) -> Node:
	var riding: Object = game.get("riding")
	two.clear_rider()
	if riding != null and riding.has_method("lend"):
		riding.call("lend", two)
	two.set_physics_process(false)
	two.set_process(false)
	two.collision_layer = 0
	two.collision_mask = 0
	two.remove_from_group("twowheelers")
	two.model.transform = Transform3D.IDENTITY
	var bike := FallenBike.new()
	_bike_parent().add_child(bike)
	bike.setup(two, two.kind, Transform3D(Basis(xf.basis), xf.origin), vel + push, 1.0 if push.dot(xf.basis.x) < 0.0 else -1.0)
	bike.settled.connect(_on_bike_settled)
	bikes.append(bike)
	return bike


func _bike_parent() -> Node:
	var root: Node = game.get("world")
	return root if root != null else game


func _report_assault(pos: Vector3) -> void:
	Events.send("crime", {"kind": "assault", "pos": pos, "severity": B.ASSAULT_SEVERITY})


# ====================================================================================================== Takt

func _physics_process(delta: float) -> void:
	if not enabled:
		return
	_tick_riders(delta)
	_clean_t -= delta
	if _clean_t <= 0.0:
		_clean_t = 1.0
		_cleanup()
	for l in landed:
		l["t"] = float(l["t"]) + delta


func _tick_riders(delta: float) -> void:
	for e in riders.duplicate():
		# erst ungetypt lesen: einen freigegebenen Knoten einer getypten Variable zuzuweisen ist ein Skriptfehler
		var ped_v = e["ped"]
		if not is_instance_valid(ped_v):
			riders.erase(e)
			continue
		var ped: Pedestrian = ped_v
		e["t"] = float(e["t"]) + delta
		match String(e["phase"]):
			"delay":
				e["delay"] = int(e["delay"]) - 1
				if int(e["delay"]) <= 0:
					# Hat ihn ein zweiter Treffer in den zwei Bildern schon zu Boden gebracht, fällt er nicht noch einmal an
					if not ped.state in [Pedestrian.State.RAGDOLL, Pedestrian.State.DEAD, Pedestrian.State.KO, Pedestrian.State.STAGGER, Pedestrian.State.GETUP]:
						ped.start_ragdoll(e["launch"])
					ped.visible = true
					e["phase"] = "down"
					e["t"] = 0.0
			"down":
				if ped.dead or ped.state == Pedestrian.State.DEAD:
					e["phase"] = "dead"
					e["dead_t"] = 0.0
				elif ped.state == Pedestrian.State.GETUP:
					e["phase"] = "up"
				elif ped.state == Pedestrian.State.KO and float(e["t"]) > 1.0:
					e["phase"] = "dead" if ped.dead else "ko"
					e["dead_t"] = 0.0
			"up":
				if ped.state != Pedestrian.State.GETUP:
					stats["stood_up"] += 1
					_react(e, ped)
			"react":
				_tick_reaction(e, ped, delta)
			"dead", "ko":
				e["dead_t"] = float(e["dead_t"]) + delta
				if not ped.dead and String(e["phase"]) == "dead":
					riders.erase(e)           # `Pedestrian` hat ihn schon ersetzt (neue Person an anderer Stelle)
		if ped.dead and String(e["phase"]) != "dead" and String(e["phase"]) != "delay":
			e["phase"] = "dead"
			e["dead_t"] = 0.0


## Der Fahrer steht wieder: würfelt, was er tut.
func _react(e: Dictionary, ped: Pedestrian) -> void:
	var pl_pos: Vector3 = game.call("player_pos") if game.has_method("player_pos") else ped.global_position
	var r := _rng.randf()
	var fight_p := B.REACT_FIGHT + (B.FIGHT_BONUS_PUNCHED if bool(e["punched"]) else 0.0)
	e["phase"] = "react"
	e["react_t"] = 0.0
	if r < fight_p:
		e["reaction"] = "fight"
		ped.confront(pl_pos, true)
	elif r < fight_p + B.REACT_CALL:
		e["reaction"] = "call"
		ped.begin_act("call")
	elif r < fight_p + B.REACT_CALL + B.REACT_SWEAR:
		e["reaction"] = "swear"
		ped._begin_gawk()
		ped.gawk_left = B.SWEAR_TIME + 5.0
	else:
		e["reaction"] = "flee"
		ped.confront(pl_pos, false)


func _tick_reaction(e: Dictionary, ped: Pedestrian, delta: float) -> void:
	e["react_t"] = float(e["react_t"]) + delta
	match String(e["reaction"]):
		"swear":
			if float(e["react_t"]) >= B.SWEAR_TIME:
				var pl_pos: Vector3 = game.call("player_pos") if game.has_method("player_pos") else ped.global_position
				ped.watch_player = false
				ped.confront(pl_pos, false)
				e["reaction"] = "flee"
		"call":
			if float(e["react_t"]) >= B.CALL_TIME:
				Events.send("crime", {"kind": "assault", "pos": ped.global_position, "severity": B.ASSAULT_SEVERITY, "witness": true})
				var pl_pos2: Vector3 = game.call("player_pos") if game.has_method("player_pos") else ped.global_position
				ped.confront(pl_pos2, false)
				e["reaction"] = "flee"


# ====================================================================================================== Das Rad liegt

func _on_bike_settled(bike: FallenBike) -> void:
	bikes.erase(bike)
	if not is_instance_valid(bike):
		return
	var riding: Node = game.get("riding")
	var two: TwoWheeler = bike.two
	var xf := bike.global_transform
	var side := bike.lying_side()
	var fwd := -xf.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.05 else Vector3.FORWARD
	var pos := Vector3(xf.origin.x, _ground_y(xf.origin), xf.origin.z)
	var t := Transform3D(Basis(Vector3.UP, atan2(-fwd.x, -fwd.z)), pos)
	bike.remove_child(two)
	bike.remove_from_group("road_obstacles")
	bike.remove_from_group("physprops")
	bike.queue_free()
	if riding == null or not riding.has_method("adopt"):
		two.queue_free()
		return
	two.set_meta("own", true)              # der Überfall auf den Fahrer ist schon gemeldet
	riding.call("adopt", two, t, side)
	landed.append({"two": two, "t": 0.0})
	stats["bikes_landed"] += 1
	Events.send("rider_bike_landed", {"bike": two, "pos": pos})


func _ground_y(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.5, 0), p + Vector3(0, -3.0, 0), 1)
	var hit := (game as Node3D).get_world_3d().direct_space_state.intersect_ray(q)
	return (hit["position"] as Vector3).y if not hit.is_empty() else maxf(p.y - 0.1, 0.0)


# ====================================================================================================== Aufräumen

func _player_pos() -> Vector3:
	return game.call("player_pos") if game.has_method("player_pos") else Vector3.ZERO


func _cleanup() -> void:
	var me := _player_pos()
	var riding: Node = game.get("riding")
	# liegende Räder: nach `BIKE_LINGER` weg, wenn niemand nah ist; zu viele: das älteste weit weg zuerst
	for l in landed.duplicate():
		var two_v = l["two"]
		if not is_instance_valid(two_v):
			landed.erase(l)
			continue
		var two: TwoWheeler = two_v
		if riding != null and riding.get("mounted") == two:
			l["t"] = 0.0
			continue
		var far := two.global_position.distance_to(me) > B.LINGER_NEAR
		if (float(l["t"]) > B.BIKE_LINGER and far) or two.global_position.distance_to(me) > B.FAR_REMOVE:
			_free_landed(l)
	while landed.size() > B.MAX_BIKES:
		var removed := false
		for l in landed:
			var two2 = l["two"]
			if is_instance_valid(two2) and (two2 as Node3D).global_position.distance_to(me) > B.LINGER_NEAR and (riding == null or riding.get("mounted") != two2):
				_free_landed(l)
				removed = true
				break
		if not removed:
			break
	# Fahrer
	for e in riders.duplicate():
		var ped_v = e["ped"]
		if not is_instance_valid(ped_v):
			riders.erase(e)
			continue
		var ped: Pedestrian = ped_v
		var d := ped.global_position.distance_to(me)
		var phase := String(e["phase"])
		var done := d > B.FAR_REMOVE        # gleich in welcher Phase: wer weit weg liegt oder steht, wird nicht mehr gebraucht
		if phase == "react" and float(e["react_t"]) > 25.0 and d > B.LINGER_NEAR * 2.0:
			done = true
		if phase == "dead" or phase == "ko":
			done = done or (float(e["dead_t"]) > B.DEAD_LINGER and d > B.LINGER_NEAR)
		if done:
			riders.erase(e)
			ped.queue_free()
	while riders.size() > B.MAX_RIDER_PEDS:
		var oldest: Dictionary = riders[0]
		var op = oldest["ped"]
		if is_instance_valid(op) and (op as Node3D).global_position.distance_to(me) < B.LINGER_NEAR:
			break
		riders.erase(oldest)
		if is_instance_valid(op):
			(op as Node).queue_free()


## Dieses Rad verwaltet gerade jemand anderes (`ObstaclesSystem`): nicht mehr wegräumen.
func forget(two: TwoWheeler) -> void:
	for l in landed.duplicate():
		if is_instance_valid(l["two"]) and l["two"] == two:
			landed.erase(l)


func _free_landed(l: Dictionary) -> void:
	var two = l["two"]
	landed.erase(l)
	if not is_instance_valid(two):
		return
	var riding: Node = game.get("riding")
	if riding != null and riding.has_method("release"):
		riding.call("release", two)
	else:
		(two as Node).queue_free()


## Zu viele Räder im Fall (Prüfungen, Testmenü): die ältesten Starrkörper werden zu Rädern am Boden.
func _trim() -> void:
	while bikes.size() > B.MAX_BIKES:
		var old = bikes[0]
		if is_instance_valid(old) and not (old as FallenBike).is_settled:
			(old as FallenBike).is_settled = true
			(old as FallenBike).settled.emit(old)
		else:
			bikes.pop_front()


# ====================================================================================================== Aufstellen (Prüfungen, Testmenü)

## Stellt einen Fahrer der Art `kind` ("bike" oder "scooter") auf die Straße nahe `pos` und gibt seinen Verkehrskörper zurück.
## `dir` (waagerecht): gewünschte Fahrtrichtung, Vector3.ZERO = egal. `speed_now` < 0: der Verkehr entscheidet.
func spawn_rider(kind: String, pos: Vector3, dir := Vector3.ZERO, speed_now := -1.0) -> Node:
	var systems: Dictionary = game.get("systems") if game.get("systems") != null else {}
	var traffic: Node = systems.get("traffic")
	if traffic == null or not traffic.get("enabled") or traffic.get("sim") == null:
		return null
	var v = traffic.sim.spawn_at(kind, Vector2(pos.x, pos.z), Vector2(dir.x, dir.z), speed_now)
	if v == null:
		return null
	traffic.call("_sync_bodies")
	return (traffic.bodies as Dictionary).get(v.id)


## Der Fahrer im Verkehr, der `pos` am nächsten ist (bis `radius`), sonst null.
func nearest_rider(pos: Vector3, radius := 60.0) -> Node:
	var best: Node = null
	var best_d := radius
	for n in get_tree().get_nodes_in_group("traffic_vehicles"):
		if not n.has_method("has_rider") or not n.has_rider():
			continue
		var d := (n as Node3D).global_position.distance_to(pos)
		if d < best_d:
			best_d = d
			best = n
	return best


# ====================================================================================================== Testmenü

func _on_cheats_collect(d: Dictionary) -> void:
	var add: Callable = d.get("add", Callable())
	if add.is_valid():
		add.call("Zweiräder", "Radfahrer vor dir erzeugen", func() -> String: return _cheat_spawn("bike"))
		add.call("Zweiräder", "Roller-Fahrer vor dir erzeugen", func() -> String: return _cheat_spawn("scooter"))
		add.call("Zweiräder", "Motorradfahrer vor dir erzeugen", func() -> String: return _cheat_spawn("motorbike"))
		add.call("Zweiräder", "Motorrad vor dich stellen", _cheat_motorbike)
		add.call("Zweiräder", "Nächsten Fahrer vom Rad werfen", func() -> String:
			var b := nearest_rider(_player_pos())
			if b == null:
				return "Kein Fahrer in der Nähe"
			var res := knock_off(b, {"impulse": Vector3.FORWARD, "cause": "test"})
			return "Fahrer abgeworfen" if bool(res["ok"]) else "Das ging nicht")
	if add.is_valid():
		# riders3: Gänge am Fahrrad ausprobieren
		add.call("Zweiräder", "Gang höher (Fahrrad)", func() -> String: return _cheat_gear(1), false)
		add.call("Zweiräder", "Gang tiefer (Fahrrad)", func() -> String: return _cheat_gear(-1), false)
		add.call("Zweiräder", "Rad mit Gängen testen (Anzeige)", func() -> String: return _cheat_gear_test())
	var place: Callable = d.get("place", Callable())
	if place.is_valid():
		var b2 := nearest_rider(_player_pos(), 200.0)
		if b2 != null:
			place.call("Zum nächsten Radfahrer", b2)


func _riding() -> Node:
	return game.get("riding") as Node


func _cheat_gear(d: int) -> String:
	var r := _riding()
	if r == null or r.get("mounted") == null:
		return "Erst aufs Fahrrad steigen (oder „Rad mit Gängen testen“)"
	var g: int = int(r.call("shift_gear", d))
	if g == 0:
		return "Dieses Fahrzeug hat keine Gänge"
	return String(r.call("speed_text"))


## Steigt aufs nächste Fahrrad (oder holt eines vor den Spieler) und zeigt die Gangs-Anzeige.
func _cheat_gear_test() -> String:
	var r := _riding()
	if r == null:
		return "Kein Fahrsystem"
	if r.get("mounted") == null:
		var best: Node3D = null
		var bd := 1e9
		var me := _player_pos()
		for w in r.get("wheelers"):
			if is_instance_valid(w) and w.get("kind") == "bike" and not w.get("mounted"):
				var dd := (w as Node3D).global_position.distance_to(me)
				if dd < bd:
					bd = dd
					best = w
		if best == null:
			return "Kein Fahrrad in der Nähe"
		(best as Node3D).global_position = me + Vector3(0, 0.1, 0)
		r.call("mount", best)
	return String(r.call("speed_text")) + "  (C/X, Bild hoch/runter, Mausrad)"


## Ein leeres Motorrad quer vor den Spieler, zum Aufsteigen mit E.
func _cheat_motorbike() -> String:
	var r := _riding()
	var pl: Node3D = game.get("player") as Node3D
	if r == null or pl == null or r.get("mounted") != null:
		return "Steig erst ab"
	var fwd := -pl.global_transform.basis.z
	fwd.y = 0.0
	var at := pl.global_position + fwd.normalized() * 1.9
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3(0, 1.2, 0), at + Vector3(0, -2.0, 0), 1)
	var hit := pl.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return "Hier ist kein Boden"
	r.call("_make_wheeler", "motorbike", Transform3D(Basis(Vector3.UP, pl.rotation.y + PI * 0.5), hit["position"]))
	return "Motorrad steht vor dir (E  Aufsteigen)"


func _cheat_spawn(kind: String) -> String:
	var pl: Node3D = game.get("player") as Node3D
	var fwd := -pl.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	for dist in [12.0, 8.0, 18.0, 5.0, 25.0]:
		var b := spawn_rider(kind, pl.global_position + fwd * dist)
		if b != null:
			return "%s auf der Straße (E zieht ihn vom Rad, Faust oder Pistole werfen ihn ab)" % {"bike": "Radfahrer", "motorbike": "Motorradfahrer"}.get(kind, "Roller-Fahrer")
	return "Hier ist keine Straße in der Nähe (oder kein Platz). Geh näher an die Fahrbahn."


# ====================================================================================================== Speichern

func _save_section() -> Dictionary:
	return stats.duplicate()


func _reset_section() -> void:
	for k in stats:
		stats[k] = 0
	_clear_all()


## Neues Spiel (qa): gestürzte Räder, liegende Räder und ihre Fahrer bleiben nicht in der neuen Welt zurück
## (vorher blieben `fallen_bikes` und die Fahrerliste nach F9 bestehen).
func _clear_all() -> void:
	for l in landed.duplicate():
		_free_landed(l)
	landed.clear()
	for b in bikes:
		if is_instance_valid(b):
			(b as Node).queue_free()
	bikes.clear()
	for n in get_tree().get_nodes_in_group("fallen_bikes"):
		if is_instance_valid(n) and not (n as Node).is_queued_for_deletion():
			(n as Node).queue_free()
	for e in riders:
		var ped_v = e["ped"]
		if is_instance_valid(ped_v):
			(ped_v as Node).queue_free()
	riders.clear()


func _load_section(data: Dictionary) -> void:
	for k in stats:
		stats[k] = int(data.get(k, stats[k]))
