extends Node3D
## System „Wucht“ (Auftrag 55, Strang `impact`): Autos und die Bahn fahren Passanten um und über sie.
## `main.gd` lädt es über `SYSTEMS` und ruft `setup(game)`. Aufbau, Stellwerte und Grenzen: docs/impact.md.
##
## Vier Quellen, ein Ablauf (`_hit_ped`): das Auto des Spielers (`game.current_vehicle`), Verkehrsautos und Busse
## (`game.systems["traffic"].sim.vehicles`), Bahnen (Gruppe `trams`) und der Spieler zu Fuß im Gleis. Die Wirkung hängt vom
## Annäherungstempo: schieben, Stoß mit Sturz, Wurf über die Haube, tödlich. Liegende (Ragdoll, K.O., Tote) werden von den
## Achsen überrollt. Folgen laufen über Ereignisse: `vehicle_hit_ped`, `blood_burst`, `crime`, `tram_hit`, `tram_crash`.
## Das System kennt andere Systeme nur über Gruppen, Ereignisse und `has_method`; es läuft auch allein.

const B = preload("res://scripts/impact/impact_balance.gd")
const Plate = preload("res://scripts/impact/impact_plate.gd")
const PlayerFall = preload("res://scripts/impact/player_fall.gd")
const TRAFFIC_KINDS := ["car", "bus", "police", "ambulance", "fire"]       # Zweiräder weichen Leuten aus, sie treffen nur den Spieler

var game: Node
var stats := {"hits": 0, "kills": 0, "overruns": 0, "player_car": 0, "traffic": 0, "tram": 0, "player_tram": 0, "player_hits": 0, "player_nudges": 0, "player_overruns": 0}
var _fright: Dictionary = {}              # Kennung einer Person -> {at, from}: erschrocken, rennt gleich los
var last_hit: Dictionary = {}              # der letzte Treffer (für Prüfskripte): `vehicle_hit_ped` samt `stage`

var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _slow_t := 0.0
var _player_tram_cd := 0.0
var _cool: Dictionary = {}                 # Instanz-ID des Passanten -> Zeit, bis er wieder getroffen werden kann
var _over: Dictionary = {}                 # Instanz-ID -> {lz, t, f, r}: Stand beim Überrollen (Achsen schon überfahren?)
var _carry: Array = []                     # {ped, car, glass}: Körper, die gerade vom Blech abprallen
var _plates: Dictionary = {}               # Instanz-ID des Fahrzeugs -> Blech (`impact_plate.gd`)
var _near: Array = []                      # Verkehr dicht vor jemandem: wird jeden Schritt geprüft statt alle `TRAFFIC_EVERY`
var _peds: Array = []                      # Passanten dieses Bildes
var _pos: Array = []                       # ihre Lage (Hüfte bei Liegenden)
var _down: Array = []                      # liegt (Ragdoll, K.O., tot)?
var _ped_serial := 0
var _ghosts: Dictionary = {}               # Instanz-ID -> {ped, layer}: Taumelnde/Aufstehende ohne Kapsel, solange das Auto bei ihnen ist
var _test_peds: Array = []                 # Passanten aus dem Testmenü (älteste zuerst), damit sie sich nicht anhäufen
var you: Node3D                            # der Sturz des Spielers (`player_fall.gd`, Auftrag 66)
var _audio: Node                           # Klänge (impact_audio.gd), `played` für Prüfungen


func setup(g: Node) -> void:
	game = g
	name = "System_impact"
	_rng.seed = B.SEED
	if B.ENABLED and B.TRAM_ENABLED and B.TRAM_PLAYER_ENABLED:
		add_to_group("impact_tram_player")        # sagt der Bahn: den Spieler im Gleis behandelt dieses System
	_audio = preload("res://scripts/impact/impact_audio.gd").new()
	_audio.name = "Audio"
	add_child(_audio)
	you = PlayerFall.new()
	add_child(you)
	you.call("setup", g)
	if B.ENABLED and B.PLAYER_FALL_ENABLED:
		add_to_group("impact_player")             # Verkehr, Fahrer (`riders`) und `Riding` geben ihre Stöße hier ab
	Events.on("cheats_collect", _on_cheats_collect)
	process_physics_priority = 100              # nach den Passanten und Fahrzeugen dieses Bildes, vor dem Schritt der Physik
	set_physics_process(B.ENABLED)


func _exit_tree() -> void:
	Events.off("cheats_collect", _on_cheats_collect)
	_release_ghosts()


# ====================================================================================================== Takt

func _physics_process(delta: float) -> void:
	_clock += delta
	_player_tram_cd = maxf(0.0, _player_tram_cd - delta)
	_step_carry()
	_step_plates(delta)
	if not _fright.is_empty():
		_step_fright()
	var car := game.get("current_vehicle") as Node3D
	var need_car := B.PLAYER_CAR_ENABLED and car != null
	if car == null and not _ghosts.is_empty():
		_release_ghosts()
	if need_car and not car.has_meta("impact_free"):
		_let_car_pass_bodies(car)
	_slow_t += delta
	var slow := _slow_t >= B.TRAFFIC_EVERY
	if slow:
		_slow_t = 0.0
	var ride: Object = game.get("riding")
	var bike: TwoWheeler = ride.get("mounted") if ride != null else null
	if bike != null and bike.speed < B.MIN_SPEED:
		bike = null
	if not need_car and bike == null and not slow and _near.is_empty():
		return
	_gather()
	if need_car:
		_ghost_rising(car)
		_check_player_car(car)
	elif bike != null:
		_check_player_bike(bike)
	if slow:
		if B.TRAFFIC_ENABLED:
			_check_traffic(true)
		if B.TRAM_ENABLED:
			_check_trams()
		_prune()
	elif not _near.is_empty() and B.TRAFFIC_ENABLED:
		_check_traffic(false)


## Das Auto des Spielers soll über Liegende fahren können, nicht an den (stehengebliebenen) Körpern der Ragdolls anstoßen:
## Ebene 16 (Ragdoll-Knochen) fliegt aus seiner Maske. Die Wirkung auf die Liegenden rechnet dieses System selbst (Überrollen).
func _let_car_pass_bodies(car: Node3D) -> void:
	car.set_meta("impact_free", true)
	var mask: Variant = car.get("collision_mask")
	if mask != null:
		car.set("collision_mask", int(mask) & ~16)


func _system(id: String) -> Node:
	var systems: Variant = game.get("systems")
	if systems == null:
		return null
	var s: Variant = (systems as Dictionary).get(id)
	return s as Node if s is Node and is_instance_valid(s) else null


## Alle Passanten dieses Bildes mit Lage und „liegt“. Geschützte Figuren (Hein, Händler, Kontakte) bleiben außen vor.
func _gather() -> void:
	_peds.clear()
	_pos.clear()
	_down.clear()
	for grp in ["pedestrians", "clerks"]:
		for n in get_tree().get_nodes_in_group(grp):
			var p := n as Pedestrian
			if p == null or not p.visible or not p.is_inside_tree() or p.is_protected():
				continue
			if grp == "clerks" and p.is_in_group("pedestrians"):
				continue
			if WorldDepth.is_below(p.global_position):          # unter der Straße fährt nichts (Auftrag 62)
				continue
			var down := _is_down(p)
			_peds.append(p)
			_down.append(down)
			_pos.append(_body_pos(p) if down else p.global_position)


static func _is_down(p: Pedestrian) -> bool:
	return p.state == Pedestrian.State.RAGDOLL or p.state == Pedestrian.State.KO or p.state == Pedestrian.State.DEAD


static func _is_busy_falling(p: Pedestrian) -> bool:
	return p.state == Pedestrian.State.STAGGER or p.state == Pedestrian.State.GETUP


## Wo die Hüfte eines Liegenden ist. Ragdoll: aus den Physik-Körpern. K.O. und Tote: aus der gehaltenen Pose (`blend.snapshot`,
## im Skelettraum, folgt dem Knoten); ohne gehaltene Pose liegt die Hüfte über dem Knoten (die Figur ist an die Hüfte gerückt).
static func _body_pos(p: Pedestrian) -> Vector3:
	if p.skeleton == null or p.hips_bone < 0:
		return p.global_position
	if p.state == Pedestrian.State.RAGDOLL:
		return p.call("_hips_world")
	if p.blend != null and p.hips_bone < p.blend.snapshot.size() and p.blend.amount > 0.5:
		return p.skeleton.global_transform * (p.blend.snapshot[p.hips_bone] as Transform3D).origin
	return p.global_position + Vector3(0.0, 0.15, 0.0)


func _prune() -> void:
	for id in _cool.keys():
		if float(_cool[id]) < _clock:
			_cool.erase(id)
	for id in _over.keys():
		if _clock - float((_over[id] as Dictionary)["t"]) > 1.0:
			_over.erase(id)


# ====================================================================================================== Aufstehende unter dem Auto

## Wer taumelt oder aufsteht, bekommt seine Kapsel (Ebene 8) von `Pedestrian` sofort zurück. Steht er dann unter oder dicht vor dem
## Auto, wirft die Physik das Auto aus dem Weg (es sprang in der Prüfung 1,3 m hoch). Darum: Kapsel aus, solange das Auto bei ihm ist.
func _ghost_rising(car: Node3D) -> void:
	if not B.GHOST_ENABLED:
		return
	var size_v: Variant = car.get("size")
	var vel_v: Variant = car.get("linear_velocity")
	if size_v == null:
		return
	var size := size_v as Vector3
	var speed := 0.0
	if vel_v != null:
		var vv := vel_v as Vector3
		speed = Vector2(vv.x, vv.z).length()
	var xf := car.global_transform
	var reach := B.GHOST_MARGIN + minf(speed * B.GHOST_SPEED_REACH, B.GHOST_REACH_MAX)
	for i in _peds.size():
		var ped: Pedestrian = _peds[i]
		var id := ped.get_instance_id()
		if _ghosts.has(id) or ped.collision_layer == 0 or not _is_busy_falling(ped):
			continue
		if _in_footprint(xf, size, ped.global_position, reach):
			_ghosts[id] = {"ped": ped, "layer": ped.collision_layer}
			ped.collision_layer = 0
	for id in _ghosts.keys():
		var g: Dictionary = _ghosts[id]
		var ped_v: Variant = g["ped"]
		if not is_instance_valid(ped_v):
			_ghosts.erase(id)
			continue
		var gp := ped_v as Pedestrian
		if _is_down(gp):
			_ghosts.erase(id)                      # wieder gefallen: Kapsel und Ebene regelt `Pedestrian` selbst
		elif not _in_footprint(xf, size, gp.global_position, reach + B.GHOST_RELEASE_EXTRA):
			gp.collision_layer = int(g["layer"])
			_ghosts.erase(id)


## Alle Kapseln zurückgeben (kein Auto mehr, System geht).
func _release_ghosts() -> void:
	for id in _ghosts.keys():
		var g: Dictionary = _ghosts[id]
		var ped_v: Variant = g["ped"]
		if is_instance_valid(ped_v) and not _is_down(ped_v as Pedestrian):
			(ped_v as Pedestrian).collision_layer = int(g["layer"])
	_ghosts.clear()


## Liegt der Punkt `p` im Fußabdruck des Autos (Draufsicht), aufgeweitet um `margin`?
static func _in_footprint(xf: Transform3D, size: Vector3, p: Vector3, margin: float) -> bool:
	var rel := p - xf.origin
	if absf(rel.y) > B.HEIGHT_RANGE:
		return false
	var fwd := -xf.basis.z
	fwd.y = 0.0
	var right := xf.basis.x
	right.y = 0.0
	if fwd.length() < 0.01 or right.length() < 0.01:
		return false
	return absf(rel.dot(right.normalized())) < size.x * 0.5 + margin and absf(rel.dot(fwd.normalized())) < size.z * 0.5 + margin


# ====================================================================================================== Spielerauto

func _check_player_car(car: Node3D) -> void:
	var vel_v: Variant = car.get("linear_velocity")
	var size_v: Variant = car.get("size")
	if vel_v == null or size_v == null:
		return
	var vel := vel_v as Vector3
	var size := size_v as Vector3
	var hv := Vector3(vel.x, 0.0, vel.z)
	var speed := hv.length()
	if speed < B.MIN_SPEED:
		return
	var xf := car.global_transform
	var fwd := -xf.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		return
	fwd = fwd.normalized()
	var right := xf.basis.x
	right.y = 0.0
	right = right.normalized()
	var dir := hv / speed
	var forward_moving := hv.dot(fwd) >= 0.0
	var look := speed * get_physics_process_delta_time() * 1.2       # genau der Weg bis zum nächsten Schritt: getroffen wird, wer berührt wird
	var hw := size.x * 0.5 + B.TOUCH_SIDE
	var hl := size.z * 0.5 + B.TOUCH_RADIUS
	var ax := size.z * B.AXLE_FRAC
	for i in _peds.size():
		var ped: Pedestrian = _peds[i]
		var p: Vector3 = _pos[i]
		var rel := p - xf.origin
		if rel.length_squared() > B.NEAR_RANGE * B.NEAR_RANGE or absf(rel.y) > B.HEIGHT_RANGE:
			continue
		var lz := rel.dot(fwd)
		var lx := rel.dot(right)
		if _down[i]:
			if B.OVERRUN_ENABLED and rel.y < B.OVERRUN_HEIGHT and speed >= B.OVERRUN_MIN_SPEED and absf(lx) < size.x * 0.5 + 0.1 and absf(lz) < size.z * 0.5:
				_track_overrun(ped, p, lz, lx, ax, "player", dir, speed, car)
			continue
		if _is_busy_falling(ped) or absf(lx) > hw:
			continue
		var lead := lz if forward_moving else -lz
		var reach := hl + look
		if lead < 0.0 or lead > reach:
			continue
		var closing := (hv - Vector3(ped.velocity.x, 0.0, ped.velocity.z)).dot(dir)
		if closing < B.MIN_SPEED:
			continue
		if closing < B.NUDGE_MAX:
			_nudge(ped, dir, closing, right * signf(lx))
		var res := _hit_ped(ped, p, "player", dir, closing, "car", car.global_position, car, lx / hw)
		if res.is_empty():
			continue
		stats["player_car"] += 1
		_hit_car_back(car, size, forward_moving, closing, res, lx)


## Rückwirkung auf das Auto: Tempo nach Massenverhältnis, Delle vorn (oder hinten), Wackeln.
func _hit_car_back(car: Node3D, size: Vector3, forward_moving: bool, closing: float, res: Dictionary, lx := 0.0, dent := 1.0) -> void:
	if str(res.get("stage", "")) == "shove":
		return
	var dir := Vector3(res["dir"])
	if car is RigidBody3D:
		(car as RigidBody3D).apply_central_impulse(-dir * B.PED_MASS * closing * B.CAR_DRAG_FACTOR)
	if car.has_method("apply_damage") and closing > B.CAR_DAMAGE_MIN_SPEED:
		var amount := (closing - B.CAR_DAMAGE_MIN_SPEED) * B.CAR_DAMAGE_PER_MS * dent
		var z := -size.z * 0.5 if forward_moving else size.z * 0.5
		car.call("apply_damage", amount, Vector3(clampf(lx, -size.x * 0.42, size.x * 0.42), 0.6, z))
	var shake: Variant = car.get("shake")
	if shake != null:
		car.set("shake", clampf(float(shake) + B.CAR_SHAKE, 0.0, 1.0))


# ====================================================================================================== Verkehr

## `wide` alle `TRAFFIC_EVERY` Sekunden über alle Fahrzeuge; dazwischen jeden Schritt nur die, vor denen gleich jemand steht (`_near`).
func _check_traffic(wide: bool) -> void:
	var traffic := _system("traffic")
	if traffic == null or _peds.is_empty():
		return
	var sim: Variant = traffic.get("sim")
	if sim == null:
		return
	var viewer: Vector3 = game.call("player_pos") if game.has_method("player_pos") else Vector3.ZERO
	var range_sq := B.TRAFFIC_RANGE * B.TRAFFIC_RANGE
	var list: Array = (sim.get("vehicles") as Array) if wide else _near.filter(func(v: Variant) -> bool: return v != null and (sim.get("vehicles") as Array).has(v))
	var near: Array = []
	var dt := get_physics_process_delta_time()
	for v in list:
		var kind := str(v.kind)
		if not kind in TRAFFIC_KINDS or float(v.speed) < B.TRAFFIC_MIN_SPEED or str(v.state) != "drive":
			continue
		var vpos: Vector2 = v.pos
		if (vpos.x - viewer.x) * (vpos.x - viewer.x) + (vpos.y - viewer.z) * (vpos.y - viewer.z) > range_sq:
			continue
		var vdir: Vector2 = v.dir
		var vspeed := float(v.speed)
		var perp := Vector2(-vdir.y, vdir.x)
		var look := minf(vspeed * maxf(B.LOOKAHEAD_S, B.TRAFFIC_EVERY * 1.5), B.LOOKAHEAD_MAX)
		var hw := float(v.hw) + B.TOUCH_SIDE
		var hl := float(v.hl) + B.TOUCH_RADIUS
		var touch := vspeed * dt * 1.2
		var node := v.get("node") as Node3D
		if node != null:
			vpos = Vector2(node.global_position.x, node.global_position.z)        # gezeichnet wird er etwas hinter der Rechnung
		for i in _peds.size():
			if _down[i]:
				continue
			var pp: Vector3 = _pos[i]
			var d := Vector2(pp.x, pp.z) - vpos
			if d.length_squared() > B.TRAFFIC_PED_RANGE * B.TRAFFIC_PED_RANGE:
				continue
			var lon := d.dot(vdir)
			if lon < 0.0 or lon > hl + look or absf(d.dot(perp)) > hw:
				continue
			var ped: Pedestrian = _peds[i]
			if _is_busy_falling(ped):
				continue
			if not near.has(v):
				near.append(v)
			if lon > hl + touch:
				continue
			var closing := vspeed - Vector2(ped.velocity.x, ped.velocity.z).dot(vdir)
			if closing < B.MIN_SPEED:
				continue
			var dir3 := Vector3(vdir.x, 0.0, vdir.y)
			var src := Vector3(vpos.x, pp.y, vpos.y)
			var res := _hit_ped(ped, pp, "traffic", dir3, closing, kind, src, node, d.dot(perp) / hw)
			if res.is_empty():
				continue
			stats["traffic"] += 1
			if traffic.has_method("brake_hit"):
				traffic.call("brake_hit", v, B.TRAFFIC_HOLD, B.TRAFFIC_HORN, B.BRAKE)
			elif traffic.has_method("hit_stop"):
				traffic.call("hit_stop", v, B.TRAFFIC_HOLD, B.TRAFFIC_HORN)
			break
	_near = near


# ====================================================================================================== Bahn

func _check_trams() -> void:
	var trams := get_tree().get_nodes_in_group("trams")
	if trams.is_empty():
		return
	var mode: String = game.call("player_mode") if game.has_method("player_mode") else ""
	var player := game.get("player") as Node3D
	for node in trams:
		var speed_v: Variant = node.get("speed")
		var parts_v: Variant = node.get("parts")
		if speed_v == null or parts_v == null:
			continue
		var speed := float(speed_v)
		var train: Variant = node.get("train")
		var track: Variant = node.get("track")
		if train == null or track == null or speed < B.MIN_SPEED:
			continue
		var tdir: Vector3 = track.call("dir_at", float(train.s))
		tdir.y = 0.0
		if tdir.length() < 0.01:
			continue
		tdir = tdir.normalized()
		var look := minf(speed * B.TRAFFIC_EVERY * 1.5, B.LOOKAHEAD_MAX)
		var crashed := false
		for part in (parts_v as Array):
			var body := (part as Dictionary).get("body") as Node3D
			if body == null:
				continue
			var xf := body.global_transform
			var hl := float(part["len"]) * 0.5
			var hw := maxf(float(part.get("half_w", B.TRAM_MIN_HALF_WIDTH)), B.TRAM_MIN_HALF_WIDTH)
			var right := xf.basis.x
			right.y = 0.0
			right = right.normalized()
			var lon_axis := xf.basis.z
			lon_axis.y = 0.0
			lon_axis = lon_axis.normalized()
			var reach := hl + 3.0
			# Passanten
			for i in _peds.size():
				var pp: Vector3 = _pos[i]
				var rel := pp - xf.origin
				if rel.length_squared() > reach * reach or rel.y < -0.6 or rel.y > 3.5:
					continue
				var lx := rel.dot(right)
				var lz := rel.dot(lon_axis)
				var ped: Pedestrian = _peds[i]
				if _down[i]:
					if B.OVERRUN_ENABLED and absf(lx) < hw and absf(lz) < hl:
						_overrun_tram(ped, pp, tdir, speed, node)
					continue
				if _is_busy_falling(ped) or absf(lx) > hw + B.TRAM_LATERAL_MARGIN:
					continue
				var front_ok := absf(lz) < hl + B.PED_RADIUS + look
				if not front_ok:
					continue
				var side := right * (signf(lx) if absf(lx) > 0.05 else 1.0)
				var throw_dir := (tdir + side * B.TRAM_SIDE_THROW).normalized()
				var res := _hit_ped(ped, pp, "tram", throw_dir, speed, "tram", xf.origin)
				if res.is_empty():
					continue
				stats["tram"] += 1
				crashed = true
				Events.send("tram_hit", {"target": ped, "speed": speed, "by": "tram", "pos": pp, "killed": bool(res["killed"])})
			# Spieler zu Fuß
			if B.TRAM_PLAYER_ENABLED and player != null and (mode == "" or (mode == "bike" and you.call("can_start"))) and _player_tram_cd <= 0.0 and speed >= B.MIN_SPEED \
					and not bool(GameState.down):
				var prel := player.global_position - xf.origin
				if prel.length_squared() <= reach * reach and prel.y > -0.6 and prel.y < 3.5:
					var plx := prel.dot(right)
					var plz := prel.dot(lon_axis)
					if absf(plx) < hw + B.PLAYER_RADIUS and absf(plz) < hl + B.PLAYER_RADIUS + look:
						_hit_player_by_tram(player, node, xf.origin, right, plx, hw, tdir, speed)
						crashed = true
		if crashed:
			Events.send("tram_crash", {"train": int(train.id), "hold": B.TRAM_HOLD, "brake": B.TRAM_BRAKE})


func _hit_player_by_tram(player: Node3D, _node: Node, from_pos: Vector3, right: Vector3, lx: float, hw: float, tdir: Vector3, speed: float) -> void:
	_player_tram_cd = B.TRAM_PLAYER_COOLDOWN
	var dmg := B.TRAM_PLAYER_DAMAGE_BASE + speed * B.TRAM_PLAYER_DAMAGE_PER_MS
	var side := right * (signf(lx) if absf(lx) > 0.05 else 1.0)
	if bool(you.call("active")):
		if bool(you.call("is_low")):                # sie fährt über den Liegenden: das überlebt niemand
			_overrun_player("tram", tdir, speed, B.LETHAL_DAMAGE)
			stats["player_tram"] += 1
			Events.send("tram_hit", {"target": player, "speed": speed, "damage": B.LETHAL_DAMAGE, "by": "tram", "pos": player.global_position, "overrun": true})
		return
	if B.PLAYER_FALL_ENABLED and speed * float(B.KIND_FACTOR["tram"]) >= B.PLAYER_FALL_FROM and bool(you.call("can_start")):
		_throw_player((tdir + side * B.TRAM_SIDE_THROW).normalized(), speed, "tram", null, 0.0, dmg)
		stats["player_tram"] += 1
		var hit := {"target": player, "speed": speed, "damage": dmg, "by": "tram", "pos": player.global_position}
		last_hit = hit.duplicate()
		last_hit["stage"] = "player"
		Events.send("tram_hit", hit)
		return
	player.global_position += side * maxf(hw + 0.6 - absf(lx), 0.2) + Vector3(0.0, 0.05, 0.0)
	if "velocity" in player:
		player.set("velocity", side * B.TRAM_PLAYER_THROW + Vector3(0.0, B.TRAM_PLAYER_LIFT, 0.0) + tdir * speed * B.TRAM_PLAYER_PUSH)
	if player.has_method("take_damage"):
		player.call("take_damage", dmg, from_pos)
	stats["player_tram"] += 1
	var info := {"target": player, "speed": speed, "damage": dmg, "by": "tram", "pos": player.global_position}
	last_hit = info.duplicate()
	last_hit["stage"] = "player"
	Events.send("tram_hit", info)
	Events.send("blood_burst", {"pos": player.global_position + Vector3(0, 1.0, 0), "dir": side + Vector3(0, 0.3, 0), "amount": 0.5, "stain": false})
	_sound("tram_hit", player.global_position + Vector3(0, 0.8, 0), B.SOUND_TRAM_DB)


## Die Bahn über Liegenden: alle `OVERRUN_REPEAT` Sekunden Blut und Schaden, Leichen rutschen mit.
func _overrun_tram(ped: Pedestrian, p: Vector3, tdir: Vector3, speed: float, node: Node) -> void:
	if not B.OVERRUN_ENABLED or speed < B.OVERRUN_MIN_SPEED:
		return
	var key := ped.get_instance_id()
	var st: Dictionary = _over.get(key, {})
	if not st.is_empty() and _clock - float(st.get("hit", -9.0)) < B.TRAM_OVERRUN_REPEAT:
		st["t"] = _clock
		return
	_over[key] = {"lz": 0.0, "t": _clock, "f": true, "r": true, "hit": _clock}
	var was_dead := ped.dead or ped.state == Pedestrian.State.DEAD
	_overrun(ped, p, "tram", tdir, speed, null, Vector3.ZERO)
	if was_dead:
		return                                  # eine Leiche wird überrollt, die Bahn bleibt deshalb nicht stehen
	Events.send("tram_hit", {"target": ped, "speed": speed, "by": "tram", "pos": p, "overrun": true})
	if node != null:
		Events.send("tram_crash", {"train": int(node.get("train").id), "hold": B.TRAM_HOLD * 0.5, "brake": B.TRAM_BRAKE})


# ====================================================================================================== Treffer

## Eine Stufe aus dem (gewichteten) Annäherungstempo.
static func stage_of(eff: float) -> String:
	if eff < B.SHOVE_MAX:
		return "shove"
	if eff < B.STUMBLE_MAX:
		return "stumble"
	if eff < B.HARD_MAX:
		return "hard"
	return "lethal"


## Schaden für ein gewichtetes Tempo (ohne Streuung).
static func damage_of(eff: float) -> float:
	match stage_of(eff):
		"shove":
			return 0.0
		"stumble":
			return eff * B.STUMBLE_DAMAGE_PER_MS
		"hard":
			return B.HARD_DAMAGE_BASE + (eff - B.STUMBLE_MAX) * B.HARD_DAMAGE_PER_MS
	return B.LETHAL_DAMAGE


## Ein Passant wird von einem Fahrzeug getroffen. `dir` ist die Richtung der Wucht (waagerecht, Länge 1), `closing` das
## Annäherungstempo, `kind` "car", "bus" oder "tram". Gibt leer zurück, wenn der Passant gerade nicht trefferbar ist.
func _hit_ped(ped: Pedestrian, p: Vector3, by: String, dir: Vector3, closing: float, kind: String, src_pos: Vector3, car: Node3D = null, off := 0.0) -> Dictionary:
	var id := ped.get_instance_id()
	if _clock < float(_cool.get(id, 0.0)):
		return {}
	_cool[id] = _clock + B.HIT_COOLDOWN
	var eff := closing * float(B.KIND_FACTOR.get(kind, 1.0))
	var stage := stage_of(eff)
	var res := {"ped": ped, "by": by, "speed": closing, "damage": 0.0, "killed": false, "stage": stage, "pos": p, "dir": dir,
			"overrun": false}
	if stage != "shove" and closing < B.NUDGE_MAX and (kind == "car" or TwoWheeler.SPECS.has(kind)):
		stage = "shove"
		res["stage"] = stage
	if stage == "shove":
		ped.panic(src_pos)
		last_hit = res
		return res
	var dmg := damage_of(eff) * _rng.randf_range(B.DAMAGE_JITTER.x, B.DAMAGE_JITTER.y)
	res["damage"] = dmg
	var health_max := Balance.PED_HEALTH
	ped.health -= dmg
	var killed := ped.health <= 0.0
	res["killed"] = killed
	ped.collision_layer = 0                    # die Kapsel des Getroffenen ist sofort weg: das Auto prallt nicht an ihr ab
	if stage == "stumble" and not killed:
		ped.call("_begin_stagger", dir)
		ped.stagger_vel = dir * closing * minf(1.0, float(B.KIND_FACTOR.get(kind, 1.0)))      # so schnell schiebt ihn der Wagen, er kommt nicht durch ihn hindurch
	else:
		_fling(ped, car, dir, closing * minf(1.0, float(B.KIND_FACTOR.get(kind, 1.0))), kind, off)
		if killed:
			_mark_dead(ped)
		elif dmg >= health_max * B.HARD_STAYS_DOWN_FROM:
			ped.stay_down = true
			ped.wounded = true
	if ped.role == "officer":
		ped.provoked.emit(src_pos)
	stats["hits"] += 1
	if killed:
		stats["kills"] += 1
	_after_hit(res, by)
	return res


## Der Stoß beginnt: Die Figur wird schlaff, die Beine (unter der Haubenkante) bekommen fast das Tempo des Wagens, der Oberkörper bleibt
## zurück. Alles Weitere macht die Physik: Er wickelt sich auf die Haube, schlägt auf die Scheibe, fliegt übers Dach oder nach vorn. Eine
## hohe Front (Bus, Transporter, Bahn) stößt den ganzen Körper auf einmal weg. `off` −1 bis 1: wie weit außen er getroffen wurde.
func _fling(ped: Pedestrian, car: Node3D, dir: Vector3, speed: float, kind: String, off: float) -> void:
	var base := Vector3(ped.velocity.x, 0.0, ped.velocity.z)
	var ground := ped.global_position.y
	ped.start_ragdoll(base.limit_length(5.0))
	var model := _model_of(car)
	var edge := 9.0
	if car != null and kind != "tram":
		var plate := _plate_for(car, kind, dir * speed)
		var forward := dir.dot(-car.global_transform.basis.z) >= 0.0
		edge = Plate.edge_of(model, plate.get_meta("half"), forward)
	var stops := kind != "car" or car == null         # nur was stehen bleibt, schiebt nicht nach: dann zählt der erste Stoß (der Verkehr bremst, Auftrag 66)
	Ragdoll.fling(ped.ragdoll, maxf(speed * B.CAP_FACTOR, B.CAP_MIN), Plate.LAYER if car != null else 0)
	var graze := signf(off) * smoothstep(0.55, 1.0, absf(off))
	for pb in Ragdoll.bodies(ped.ragdoll):
		var h := pb.global_position.y - ground
		var f := lerpf(B.LEG_FOLLOW, B.TORSO_FOLLOW, clampf((h - edge + 0.1) / 0.45, 0.0, 1.0))
		if edge > 1.25:
			f = B.FLAT_FOLLOW
		elif stops:
			f = maxf(f, 0.72)
		f *= 1.0 - 0.45 * absf(graze)
		var lift := lerpf(B.LEG_LIFT, B.HIP_LIFT, clampf(h / 0.8, 0.0, 1.0)) * speed * clampf((edge + 0.5 - h) / 0.3, 0.0, 1.0) if edge <= 1.25 else 0.0
		pb.linear_velocity = base * (1.0 - f) + dir * speed * f + Vector3(0.0, lift, 0.0)
		pb.angular_velocity += Vector3(0.0, -graze * speed * B.GRAZE_SPIN, 0.0)
	_carry.append({"ped": ped, "car": car.get_instance_id() if car != null else 0, "speed": speed, "glass": false, "on": 0.0, "side": signf(off) if absf(off) > 0.08 else (1.0 if _rng.randf() < 0.5 else -1.0)})


## Eigener Sturz vom Zweirad: Die Maschine bleibt hängen, der Fahrer fliegt mit seinem Tempo weiter, über den Lenker, gegen die Wand, auf
## oder über das Auto, und purzelt auf der Straße aus.
func _tumble(ped: Pedestrian, dir: Vector3, speed: float, crash: Dictionary) -> void:
	var ground := ped.global_position.y
	var backwards := bool(crash.get("back", false))
	ped.start_ragdoll((dir * speed).limit_length(5.0))
	var into: Node3D = crash["into"] if crash.get("into") is Node3D else null
	var car := into if into != null and (_model_of(into) != "" or into.is_in_group("traffic_vehicles") or into.is_in_group("vehicles")) else null
	if car != null:
		_plate_for(car, "bus" if _model_of(car) == "" else "car")
	Ragdoll.fling(ped.ragdoll, maxf(speed * B.CAP_FACTOR, B.CAP_MIN), (Plate.LAYER if car != null else 0) | FindsChunks.STREET_LAYER)
	var up := minf(B.TUMBLE_LIFT.x + speed * B.TUMBLE_LIFT.y, B.TUMBLE_LIFT_MAX) * (0.3 if backwards else 1.0)
	var turn := Vector3.UP.cross(dir) * minf(speed * B.TUMBLE_SPIN, B.TUMBLE_SPIN_MAX) * (-0.5 if backwards else 1.0)
	turn += Vector3.UP * minf(speed * B.TUMBLE_TWIST, B.TUMBLE_TWIST_MAX) * (1.0 if _rng.randf() < 0.5 else -1.0)
	var mid := Vector3(ped.global_position.x, ground + 0.95, ped.global_position.z)
	for pb in Ragdoll.bodies(ped.ragdoll):
		# Der ganze Körper dreht sich als ein Stück um die Hüfte: oben schneller als die Maschine, die Beine bleiben zurück
		pb.linear_velocity = dir * speed * B.TUMBLE_KEEP + Vector3(0.0, up, 0.0) + turn.cross(pb.global_position - mid)
		pb.angular_velocity = turn
	if car != null:
		_carry.append({"ped": ped, "car": car.get_instance_id(), "speed": speed, "glass": false, "on": 0.0, "side": 1.0 if _rng.randf() < 0.5 else -1.0})


## Modellname eines Autos (Spieler oder Verkehr), "" beim Bus und bei Unbekanntem.
static func _model_of(car: Node3D) -> String:
	if car == null:
		return ""
	var m: Variant = car.get("model_name")
	return String(m) if m != null else CarProfile.model_of(car)


func _plate_for(car: Node3D, kind: String, push := Vector3.ZERO) -> AnimatableBody3D:
	var id := car.get_instance_id()
	var p: AnimatableBody3D = _plates.get(id) if is_instance_valid(_plates.get(id)) else null
	if p == null:
		var half := Vector3(0.95, 0.75, 2.1)
		var veh: Variant = car.get("veh")
		if veh is Object:
			half = Vector3(float(veh.get("hw")), 1.45 if kind == "bus" else 0.75, float(veh.get("hl")))
		elif car.get("size") is Vector3:
			half = (car.get("size") as Vector3) * 0.5
		p = Plate.create(car, _model_of(car), half)
		p.set_meta("half", half)
		# Schon am richtigen Ort in den Baum: Sonst „fährt“ der Stoßkörper im ersten Schritt vom Ursprung dorthin und schlägt alles nieder
		p.transform = global_transform.affine_inverse() * car.global_transform.orthonormalized() * (p.get("offset") as Transform3D)
		add_child(p)
		_plates[id] = p
	p.set("left", B.PLATE_TIME)
	var vel: Vector3 = (car as RigidBody3D).linear_velocity if car is RigidBody3D else push
	p.call("follow", vel, Vector3.ZERO, get_physics_process_delta_time())     # gleich mit dem Tempo des Wagens, sonst steht im ersten Schritt eine Wand da
	return p


func _step_plates(dt: float) -> void:
	for id: int in _plates.keys():
		var p: Variant = _plates[id]
		var car: Variant = instance_from_id(id)
		if not is_instance_valid(p):
			_plates.erase(id)
			continue
		p.left -= dt
		if car == null or not (car as Node).is_inside_tree() or (car as Node).is_queued_for_deletion() or p.left <= 0.0:
			_plates.erase(id)
			(p as Node).queue_free()
			continue
		if car is RigidBody3D:
			p.follow((car as RigidBody3D).linear_velocity, (car as RigidBody3D).angular_velocity, dt)
		else:
			p.follow(Vector3.ZERO, Vector3.ZERO, dt)


## Langsamer Wagen: Er schiebt den Menschen vor sich her und zur Seite, statt durch ihn hindurchzufahren.
func _nudge(ped: Pedestrian, dir: Vector3, speed: float, side: Vector3) -> void:
	ped.move_and_collide((dir * speed * 1.15 + side * 0.6) * get_physics_process_delta_time())


# ====================================================================================================== Der Spieler (Auftrag 66)

func player_is_down() -> bool:
	return bool(you.call("active"))


func can_throw_player() -> bool:
	return is_physics_processing() and bool(you.call("can_start"))


## Schaden am Spieler (Gesundheit 100) bei diesem gewichteten Tempo.
static func player_damage(eff: float) -> float:
	return B.PLAYER_DAMAGE_BASE + B.PLAYER_DAMAGE_PER_V2 * eff * eff


## Ein Fahrzeug aus dem Verkehr berührt den Spieler (gerufen von `TrafficSystem._check_contacts`). `d`: vel (Tempo des Fahrzeugs), pos
## (seine Mitte), dir (Fahrtrichtung), hl, hw, kind, car (Darstellung). Gibt {damage, stage} zurück: "fall", "nudge", "over", "none".
func vehicle_hits_player(d: Dictionary) -> Dictionary:
	var player := game.get("player") as Node3D
	var kind := str(d["kind"])
	var dir := Vector3(d["dir"]).normalized()
	var vel: Vector3 = d["vel"]
	var factor := float(B.KIND_FACTOR.get(kind, 1.0))
	if player_is_down():
		var low := bool(you.call("is_low"))
		if not low or float(you.get("time")) < 1.0 or vel.length() < B.OVERRUN_MIN_SPEED or GameState.down:
			return {"damage": 0.0, "stage": "none"}
		if you.get("body").state == Pedestrian.State.GETUP and vel.length() * factor >= B.PLAYER_FALL_FROM:
			var again := player_damage(vel.length() * factor)
			_throw_player(dir, vel.length(), kind, d["car"], 0.0, again)
			return {"damage": again, "stage": "fall"}
		var over := B.OVERRUN_DAMAGE_BASE * 1.5 + vel.length() * B.OVERRUN_DAMAGE_PER_MS * 1.5
		_overrun_player("traffic", dir, vel.length(), over)
		return {"damage": over, "stage": "over"}
	var mine := _player_velocity()
	var closing := (vel - mine).dot(dir)
	var rel: Vector3 = player.global_position - Vector3(d["pos"])
	rel.y = 0.0
	var right := Vector3(-dir.z, 0.0, dir.x)
	var lat := rel.dot(right)
	var front := rel.dot(dir) > float(d["hl"]) - 0.6 - closing / 30.0 or absf(lat) < float(d["hw"]) - 0.05
	var away := dir
	var off := clampf(lat / (float(d["hw"]) + B.TOUCH_SIDE), -1.0, 1.0)
	if not front:                                  # nur gestreift: zur Seite, mit einem Teil des Tempos
		closing *= B.PLAYER_SIDE
		away = (right * signf(lat) + dir * 0.6).normalized()
		off = 0.0
	var eff := closing * factor
	if eff < B.PLAYER_NUDGE_FROM * minf(factor, 1.0) or closing <= 0.0:
		return {"damage": 0.0, "stage": "none"}
	if eff < B.PLAYER_FALL_FROM:
		var bump := eff * 1.5
		_nudge_player(away, closing, bump)
		return {"damage": bump, "stage": "nudge"}
	if not can_throw_player():
		return {}
	var dmg := player_damage(eff)
	_throw_player(away, closing * minf(1.0, factor), kind, d["car"] if front else null, off, dmg)
	return {"damage": dmg, "stage": "fall"}


func _player_velocity() -> Vector3:
	var riding: Object = game.get("riding")
	var node: Object = riding.get("mounted") if riding != null and riding.get("mounted") != null else game.get("player")
	var v: Variant = node.get("velocity") if node != null else null
	return Vector3(v.x, 0.0, v.z) if v is Vector3 else Vector3.ZERO


## Leichtes Anrempeln: ein Schubs, er bleibt auf den Beinen (oder auf dem Rad).
func _nudge_player(dir: Vector3, speed: float, dmg: float) -> void:
	stats["player_nudges"] += 1
	var player := game.get("player") as Node3D
	var riding: Object = game.get("riding")
	var w: Object = riding.get("mounted") if riding != null else null
	if w != null:
		(w as CharacterBody3D).move_and_collide(dir * 0.25)
		w.set("lean", clampf(float(w.get("lean")) + 0.25 * signf(dir.dot((w as Node3D).global_transform.basis.x)) * -1.0, -0.5, 0.5))
		w.set("speed", float(w.get("speed")) * 0.6)
	else:
		player.set("velocity", dir * minf(speed * 1.2, 5.0))
	player.call("take_damage", dmg, player.global_position - dir * 1.5)
	_sound("body_hit", player.global_position + Vector3(0, 0.8, 0), B.SOUND_BODY_DB - 4.0)


## Der Stoß: Der Spieler bekommt seinen Körper und dieselbe Physik wie jeder Passant, das Zweirad fliegt für sich weiter. Der Schaden wird
## genau einmal gebucht. `car` null: kein Blech, der Stoß trifft den ganzen Körper.
func _throw_player(dir: Vector3, speed: float, kind: String, car: Node3D, off: float, dmg: float, own := false, crash := {}) -> void:
	var player := game.get("player") as Node3D
	var ped: Pedestrian = you.get("body") if player_is_down() else null
	var lie := lerpf(B.PLAYER_LIE.x, B.PLAYER_LIE.y, clampf((speed - B.PLAYER_FALL_FROM) / 13.0, 0.0, 1.0))
	var mine := _player_velocity()
	if player_is_down():
		you.call("again", lie)
	else:
		var riding: Object = game.get("riding")
		var w: TwoWheeler = riding.get("mounted") if riding != null else null
		var pose: Array[Transform3D] = []
		var eye: Transform3D = player.get("camera").global_transform
		if w != null:
			pose = SeatPose.take(w)
			eye = riding.get("cam").global_transform
			var tilted := w.model.global_transform            # samt Neigung und Nicken: das Rad fliegt so weiter, wie es gerade steht
			riding.call("eject")
			var push := dir * speed * (0.35 if own else 0.8)
			if own and Vector3(crash["normal"]) != Vector3.ZERO:          # prallt zurück und rutscht am Hindernis entlang
				var n := Vector3(crash["normal"])
				mine = Vector3.ZERO
				push = (dir * speed).slide(n) * B.TUMBLE_BIKE.x - n * (dir * speed).dot(n) * B.TUMBLE_BIKE.y
			var handler := get_tree().get_first_node_in_group("riders_handler")
			if handler != null and handler.has_method("drop_bike"):
				var left: RigidBody3D = handler.call("drop_bike", w, tilted, mine * (0.4 if own else 1.0), push)
				left.set("tips", true)                              # niemand hält sie mehr
				if own and not bool(crash["back"]):                 # vorn steht sie, hinten kommt sie hoch
					left.angular_velocity += Vector3.UP.cross(dir) * minf(speed * B.TUMBLE_BIKE_SPIN, 3.2)
			else:
				w.tip_over(1.0 if dir.dot(w.global_transform.basis.x) < 0.0 else -1.0)
				w.skid(mine * 0.6 + push)
		ped = you.call("begin", pose, eye, dir * speed if own else mine, lie)
	stats["player_hits"] += 1
	if own:
		_tumble(ped, dir, speed, crash)
	else:
		_fling(ped, car, dir, speed, kind, off)
	GameState.hurt(dmg)
	if GameState.down:
		ped.dead = true
	last_hit = {"ped": null, "by": kind, "speed": speed, "damage": dmg, "killed": GameState.down, "stage": "player", "pos": player.global_position, "dir": dir}
	var hud: Object = game.get("hud")
	if hud != null and hud.has_method("damage_flash"):
		hud.call("damage_flash", clampf(dmg / 60.0, 0.25, 0.9))
	Sfx.play("hit", -2.0)
	_sound("tram_hit" if kind == "tram" else ("body_hit_hard" if speed > 6.0 else "body_hit"), player.global_position + Vector3(0, 0.8, 0), B.SOUND_HARD_DB if speed > 6.0 else B.SOUND_BODY_DB)
	if dmg >= 10.0:
		Events.send("blood_burst", {"pos": player.global_position + Vector3(0, 1.0, 0), "dir": dir + Vector3(0, 0.3, 0), "amount": clampf(dmg / 120.0, 0.15, 0.7), "stain": dmg > 40.0})
	Events.send("player_knocked_down", {"by": kind, "speed": speed, "damage": dmg, "pos": player.global_position, "own": own, "killed": GameState.down})


## Etwas rollt über den liegenden Spieler.
func _overrun_player(by: String, dir: Vector3, speed: float, dmg: float) -> void:
	stats["player_overruns"] += 1
	var ped: Pedestrian = you.get("body")
	var pos: Vector3 = you.call("hips")
	if ped.state == Pedestrian.State.RAGDOLL:
		for pb in Ragdoll.bodies(ped.ragdoll):
			pb.linear_velocity += dir * minf(speed * B.OVERRUN_DRAG, B.OVERRUN_DRAG_MAX)
	GameState.hurt(dmg)
	if GameState.down:
		ped.dead = true
	_sound("overrun", pos, B.SOUND_OVERRUN_DB)
	Events.send("blood_burst", {"pos": pos + Vector3(0, 0.1, 0), "dir": dir * 0.5 + Vector3(0, 0.6, 0), "amount": B.OVERRUN_BLOOD, "stain": by == "tram"})


## Der Spieler stürzt ohne fremdes Fahrzeug: gegen die Wand, im Drift, nach hinten vom Hinterrad. `vel` nimmt der Körper mit, `hard` ist das
## Tempo, das den Schaden macht. Gibt false zurück, wenn das gerade nicht geht (dann gilt das alte Absteigen).
## `into`: das Hindernis, `normal` seine Richtung (waagerecht, zum Fahrer). `why` "loop" = nach hinten übergeschlagen.
func player_crashes(vel: Vector3, hard: float, into: Object = null, normal := Vector3.ZERO, why := "") -> bool:
	if not can_throw_player():
		return false
	var flat := Vector3(vel.x, 0.0, vel.z)
	var dir := flat.normalized() if flat.length() > 0.3 else -(game.get("player") as Node3D).global_transform.basis.z
	_throw_player(dir, clampf(maxf(flat.length(), hard * 0.45), 1.5, 34.0), "own", null, 0.0, player_damage(hard) * B.PLAYER_CRASH_SHARE, true,
			{"into": into, "normal": normal, "back": why == "loop"})
	return true


## Das Zweirad des Spielers und die Leute (Auftrag 66): dieselbe Regel wie beim Auto. Getroffen wird, wen Lenker oder Vorderrad berührt, bei
## jedem Tempo; Liegende werden überrollt. Bis dahin hing alles an einem harten, geraden Zusammenstoß der Kollision.
func _check_player_bike(w: TwoWheeler) -> void:
	var dir := w.travel_dir()
	dir.y = 0.0
	dir = dir.normalized()
	var fwd := -w.global_transform.basis.z
	var right := w.global_transform.basis.x
	var look := w.speed * get_physics_process_delta_time() * 1.2
	var hw := float((w.spec["grip"] as Vector3).x) + B.BIKE_BAR + B.TOUCH_SIDE
	var half := float(w.spec.get("half_length", 0.86 if w.kind == "bike" else 0.62))
	for i in _peds.size():
		var rel: Vector3 = _pos[i] - w.global_position
		if rel.length_squared() > 16.0 + look * look or absf(rel.y) > B.HEIGHT_RANGE:
			continue
		var lz := rel.dot(fwd)
		var lx := rel.dot(right)
		if _down[i]:
			if B.OVERRUN_ENABLED and rel.y < B.OVERRUN_HEIGHT and absf(lx) < B.BIKE_WHEEL_SIDE:
				_roll_over(_peds[i], _pos[i], w, lz, lx, dir)
				if not w.mounted:
					return
			continue
		if _is_busy_falling(_peds[i]) or absf(lx) > hw or lz < 0.0 or lz > half + B.PED_RADIUS + 0.04 + look:
			continue
		if bike_meets(_peds[i], w, lx / hw) and not w.mounted:
			return


## Ein Zweirad des Spielers trifft `ped` (`off` −1 bis 1: wie weit außen). Der Getroffene bekommt den Stoß nach Masse und Tempo, der Fahrer
## verliert Tempo, schlingert oder stürzt. false: hier war nichts zu tun.
func bike_meets(ped: Pedestrian, w: TwoWheeler, off := 0.0) -> bool:
	if ped.is_protected():
		return false
	if _clock < float(_cool.get(ped.get_instance_id(), 0.0)):
		return true
	var dir := w.travel_dir()
	dir.y = 0.0
	dir = dir.normalized()
	var run := w.hit_velocity if w.hit_velocity.length() > w.speed else dir * w.speed
	w.hit_velocity = Vector3.ZERO
	var closing := (run - Vector3(ped.velocity.x, 0.0, ped.velocity.z)).dot(dir)
	if closing < B.MIN_SPEED:
		return false
	var res := _hit_ped(ped, ped.global_position, "player", dir, closing, w.kind, w.global_position, null, off)
	if res.is_empty():
		return true
	if res["stage"] == "shove":
		_nudge(ped, dir, closing, w.global_transform.basis.x * signf(off if off != 0.0 else 1.0))
		return true
	stats["player_bike"] = int(stats.get("player_bike", 0)) + 1
	var lost := closing * (1.0 - float(B.KIND_FACTOR.get(w.kind, 0.6))) * (1.0 - 0.45 * absf(off))
	var steady := float(B.BIKE_UPRIGHT[w.kind]) * (B.BIKE_UNSTEADY if w.wheelie.up() or w.drift.active() else 1.0)
	if lost <= steady or not can_throw_player():
		w.speed = maxf(run.length() - lost, 0.0)
		w.wheelie.wobble = maxf(w.wheelie.wobble, clampf(lost / steady, 0.25, 1.0))
		return true
	player_crashes(run * (1.0 - lost / maxf(closing, 0.1) * 0.6), lost + 2.0)
	return true


func _roll_over(ped: Pedestrian, p: Vector3, w: TwoWheeler, lz: float, lx: float, dir: Vector3) -> void:
	var before: int = stats["overruns"]
	_track_overrun(ped, p, lz, lx, float(w.spec["wheelbase"]) * 0.5, "player", dir, w.speed, w, float(B.BIKE_OVERRUN_WEIGHT[w.kind]))
	if int(stats["overruns"]) == before:
		return
	if w.speed > float(B.BIKE_OVERRUN_FALL[w.kind]) and can_throw_player():
		player_crashes(dir * w.speed * 0.85, w.speed * 0.6 + 1.5)
		return
	w.speed *= 0.9
	w.velocity.y = B.BIKE_OVERRUN_HOP
	w.kick = B.BIKE_OVERRUN_HOP
	w.wheelie.wobble = maxf(w.wheelie.wobble, 0.4)


## Der Spieler fährt mit einem Zweirad gegen einen anderen Fahrer (`Riding._on_crashed`, `target` aus dem Verkehr). Gibt zurück,
## wie viel Tempo die Maschine dabei verliert (m/s); unter 0: niemand wurde getroffen.
func bike_hits(target: Node3D, w: TwoWheeler, speed: float) -> float:
	var dir := w.travel_dir()
	dir.y = 0.0
	dir = dir.normalized()
	var share := float(B.KIND_FACTOR.get(w.kind, 0.6))
	if target.has_method("has_rider") and target.has_rider():
		var handler := get_tree().get_first_node_in_group("riders_handler")
		if handler == null:
			return -1.0
		var res: Dictionary = handler.call("knock_off", target, {"cause": "ram", "impulse": dir * speed * share * 0.6, "handover": true})
		if not bool(res.get("ok", false)):
			return -1.0
		_gather()
		_hit_ped(res["ped"], (res["ped"] as Node3D).global_position, "player", dir, speed, w.kind, w.global_position)
	else:
		return -1.0
	return speed * (1.0 - share)


## Das Auto des Spielers trifft jemanden auf einem Zweirad (`riders`): Er sitzt schon als Passant in der Haltung vom Rad da und bekommt
## denselben Stoß und denselben Schaden wie jemand, der steht.
func car_hits_rider(ped: Pedestrian, car: Node3D, vel: Vector3, closing: float) -> Dictionary:
	var dir := Vector3(vel.x, 0.0, vel.z).normalized()
	var off := 0.0
	var src := ped.global_position - dir * 2.0
	if car != null:
		var size: Variant = car.get("size")
		var half := (size as Vector3).x * 0.5 if size is Vector3 else 0.95
		off = clampf((ped.global_position - car.global_position).dot(car.global_transform.basis.x) / (half + B.TOUCH_SIDE), -1.0, 1.0)
		src = car.global_position
	_gather()
	var res := _hit_ped(ped, ped.global_position, "player", dir, closing, "car", src, car, off)
	if not res.is_empty() and car != null and car.get("size") is Vector3:
		stats["player_car"] += 1
		_hit_car_back(car, car.get("size"), vel.dot(-car.global_transform.basis.z) >= 0.0, closing, res,
				(ped.global_position - car.global_position).dot(car.global_transform.basis.x), B.RIDER_DENT)
	return res


func _mark_dead(ped: Pedestrian) -> void:
	ped.dead = true
	ped.health = 0.0
	ped.wounded = false
	ped.stay_down = true


## Eigener Klang (impact_audio.gd); fehlt die Datei, nimmt es die Klänge des Kerns als Ersatz.
func _sound(key: String, pos: Vector3, db: float) -> void:
	if _audio != null and _audio.call("play", key, pos, db, B.SOUND_UNIT):
		return
	Sfx.play_at("hit" if key != "overrun" else "thud", pos, B.SOUND_HIT_DB if key != "overrun" else B.SOUND_THUD_DB)


## Ereignisse, Blut, Ton, Panik, Polizei: alles, was nach einem Treffer folgt.
func _after_hit(res: Dictionary, by: String) -> void:
	var ped: Pedestrian = res["ped"]
	var p: Vector3 = res["pos"]
	var dmg := float(res["damage"])
	var killed := bool(res["killed"])
	last_hit = res.duplicate()
	var ev := {"ped": ped, "by": by, "speed": float(res["speed"]), "damage": dmg, "killed": killed, "pos": p}
	Events.send("vehicle_hit_ped", ev)
	if dmg > 0.0:
		var amount := clampf(dmg / Balance.PED_HEALTH, 0.2, 1.6)
		Events.send("blood_burst", {"pos": p + Vector3(0.0, 0.8, 0.0), "dir": Vector3(res["dir"]) + Vector3(0.0, 0.5, 0.0), "amount": amount})
		var heavy := str(res.get("stage", "")) in ["hard", "lethal"]
		if by == "tram":
			_sound("tram_hit", p + Vector3(0, 0.8, 0), B.SOUND_TRAM_DB)
		elif heavy:
			_sound("body_hit_hard", p + Vector3(0, 0.8, 0), B.SOUND_HARD_DB)
		else:
			_sound("body_hit", p + Vector3(0, 0.8, 0), B.SOUND_BODY_DB)
	_scare(p, ped)
	if by == "player" or by == "tram" and _player_drives_tram():
		var sev := B.KILL_SEVERITY if killed else B.CRIME_SEEN_SEVERITY
		Events.send("crime", {"kind": "kill" if killed else "run_over", "pos": p, "severity": sev})


## Sitzt der Spieler am Steuer einer Bahn (Auftrag 67)? Dann ist es seine Tat.
func _player_drives_tram() -> bool:
	var ride: Variant = game.player.get("ride")
	return ride != null and bool(ride.get("driving"))


## Umstehende erschrecken (rennen weg), mit kleiner Verzögerung nach Abstand.
func _scare(pos: Vector3, victim: Pedestrian) -> void:
	for i in _peds.size():
		var other: Pedestrian = _peds[i]
		if other == victim or _down[i]:
			continue
		var d := (_pos[i] as Vector3).distance_to(pos)
		if d > B.PANIC_RADIUS or _fright.has(other.get_instance_id()):
			continue
		var own := float(absi(hash("schreck:%d" % int(other.look.get("seed", 1)))) % 1000) / 1000.0      # die einen sind schneller als die anderen
		_fright[other.get_instance_id()] = {"at": _clock + B.FRIGHT_DELAY.x + d * B.FRIGHT_DELAY.y + own * B.FRIGHT_DELAY.z, "from": pos}


## Wer erschrocken ist, rennt nach seiner Reaktionszeit los (über die Kennung: Die Figur kann inzwischen weg sein).
func _step_fright() -> void:
	for id: int in _fright.keys():
		var f: Dictionary = _fright[id]
		if _clock < float(f["at"]):
			continue
		_fright.erase(id)
		var ped := instance_from_id(id) as Pedestrian
		if ped != null and ped.is_inside_tree():
			ped.panic(f["from"])


# ====================================================================================================== Überrollen

## Liegt jemand im Fußabdruck des Autos: beim Überfahren jeder Achse (Vorzeichenwechsel des Abstands) wird überrollt.
func _track_overrun(ped: Pedestrian, p: Vector3, lz: float, lx: float, ax: float, by: String, dir: Vector3, speed: float,
		car: Node3D, weight := 1.0) -> void:
	var key := ped.get_instance_id()
	var st: Dictionary = _over.get(key, {})
	if st.is_empty() or _clock - float(st["t"]) > 0.3:
		_over[key] = {"lz": lz, "t": _clock, "f": false, "r": false}
		return
	var prev := float(st["lz"])
	st["lz"] = lz
	st["t"] = _clock
	for axle in [["f", ax], ["r", -ax]]:
		var flag: String = axle[0]
		var at: float = axle[1]
		if not bool(st[flag]) and (prev - at) * (lz - at) <= 0.0 and absf(prev - lz) > 0.0001:
			st[flag] = true
			var local := Vector3(signf(lx) * B.OVERRUN_WHEEL_OFFSET, 0.0, -at)
			_overrun(ped, p, by, dir, speed, car as RigidBody3D, local, weight)
			if car.get("shake") != null:
				car.set("shake", clampf(float(car.get("shake")) + B.OVERRUN_SHAKE, 0.0, 1.0))


## Eine Achse (oder ein Drehgestell) rollt über `ped`: Schaden, Blut, Stoß, Leiche rutscht, das Auto holpert.
func _overrun(ped: Pedestrian, p: Vector3, by: String, dir: Vector3, speed: float, bump: RigidBody3D, bump_local: Vector3, weight := 1.0) -> void:
	var dmg := weight * (B.OVERRUN_DAMAGE_BASE + speed * B.OVERRUN_DAMAGE_PER_MS) * _rng.randf_range(B.DAMAGE_JITTER.x, B.DAMAGE_JITTER.y)
	var was_dead := ped.dead or ped.state == Pedestrian.State.DEAD
	var died := false
	if not was_dead:
		ped.health -= dmg
		if ped.health <= 0.0:
			died = true
			ped.die(dir)
			ped.stay_down = true
	var d3 := Vector3(dir.x, 0.0, dir.z)
	_drag(ped, d3, speed, bump, bump_local)
	if bump != null and speed >= 1.0:
		bump.apply_impulse(Vector3(0.0, bump.mass * B.OVERRUN_BUMP, 0.0), bump.global_transform.basis * bump_local)
	stats["overruns"] += 1
	if died:
		stats["kills"] += 1
	var res := {"ped": ped, "by": by, "speed": speed, "damage": 0.0 if was_dead else dmg, "killed": died, "stage": "overrun", "pos": p,
			"dir": d3, "overrun": true}
	last_hit = res.duplicate()
	Events.send("vehicle_hit_ped", {"ped": ped, "by": by, "speed": speed, "damage": res["damage"], "killed": died, "pos": p, "overrun": true})
	Events.send("blood_burst", {"pos": p + Vector3(0.0, 0.1, 0.0), "dir": d3 * 0.5 + Vector3(0.0, 0.6, 0.0), "amount": B.OVERRUN_BLOOD})
	_sound("overrun", p, B.SOUND_OVERRUN_DB)
	if by == "player" and not was_dead:
		Events.send("crime", {"kind": "kill" if died else "run_over", "pos": p, "severity": B.KILL_SEVERITY if died else B.CRIME_SEEN_SEVERITY})
	if not was_dead:
		_scare(p, ped)


# ====================================================================================================== Auf dem Blech

## Wer gerade vom Wagen abprallt: Kopf oder Brust auf der Scheibe lässt sie springen; wer unter den Wagen gerät, wird nicht mehr geschoben.
func _step_carry() -> void:
	if _carry.is_empty():
		return
	var keep: Array = []
	for c in _carry:
		var ped: Pedestrian = c["ped"] if is_instance_valid(c["ped"]) else null
		var car := instance_from_id(int(c["car"])) as Node3D if int(c["car"]) != 0 else null
		if ped == null or ped.state != Pedestrian.State.RAGDOLL or ped.ragdoll == null or car == null or not car.is_inside_tree():
			continue
		var plate: Variant = _plates.get(int(c["car"]))
		if not is_instance_valid(plate):
			continue
		plate.left = B.PLATE_TIME
		var inv := car.global_transform.affine_inverse()
		var hips := inv * (ped.call("_hips_world") as Vector3)
		var half: Vector3 = plate.get_meta("half")
		if hips.length() > half.z + 14.0:
			continue
		if hips.y < 0.32 and absf(hips.x) < half.x and absf(hips.z) < half.z - 0.25:
			Ragdoll.free_of(ped.ragdoll, Plate.LAYER)
			continue
		if hips.y > 0.7 and absf(hips.x) < half.x + 0.1 and absf(hips.z) < half.z + 0.3:         # liegt auf dem Wagen
			c["on"] = float(c["on"]) + get_physics_process_delta_time()
			if float(c["on"]) > B.SLIDE_OFF_AFTER:
				var off_dir := car.global_transform.basis.x * (float(c["side"]) if absf(hips.x) < 0.15 else signf(hips.x))
				for pb in Ragdoll.bodies(ped.ragdoll):
					pb.linear_velocity += off_dir * B.SLIDE_OFF * get_physics_process_delta_time()
		if not bool(c["glass"]) and car is Vehicle and float(c["speed"]) >= B.GLASS_FROM:
			var v := car as Vehicle
			for bn in ["DEF-head", "DEF-spine.002"]:
				var at := inv * Ragdoll.bone_world(ped.ragdoll, ped.skeleton, bn).origin
				if at.y > Plate.edge_of(v.model_name, half) + 0.12 and at.y < 1.75 and absf(at.z) < half.z * 0.6:
					c["glass"] = true
					CarFx.glass_crash(v, minf(float(c["speed"]) * 0.85, PhysicsBalance.GLASS_BREAK_IMPACT - 0.1), at)      # nur die Scheibe, auf der er liegt
					v.apply_damage(float(c["speed"]) * 0.35, at)
					_sound("body_hit_hard", car.to_global(at), B.SOUND_BODY_DB)
					break
		keep.append(c)
	_carry = keep


## Ein Rad geht über den Liegenden: Was darunter liegt, wird mitgezogen und verdreht, der Rest kommt über die Gelenke nach.
func _drag(ped: Pedestrian, dir: Vector3, speed: float, car: Node3D, wheel: Vector3) -> void:
	if not ped.wake_body():
		return
	Ragdoll.free_of(ped.ragdoll, Plate.LAYER)
	var pull := minf(speed * B.OVERRUN_DRAG, B.OVERRUN_DRAG_MAX)
	var at := car.global_transform * wheel if car != null else Vector3.ZERO
	var across := dir.cross(Vector3.UP)
	var mid: Vector3 = ped.call("_hips_world")
	var twist := clampf((mid - at).dot(across), -0.6, 0.6) * pull * 1.6 if car != null else 0.0
	for pb in Ragdoll.bodies(ped.ragdoll):
		var near := 1.0
		if car != null:
			near = clampf(1.25 - absf((pb.global_position - at).dot(across)) / 0.7, 0.55, 1.0)
		var turn := Vector3.UP.cross(pb.global_position - mid) * twist        # das Rad fasst nur eine Seite: Er dreht sich dabei
		pb.linear_velocity += dir * pull * near + turn + Vector3(0.0, 0.35 * near, 0.0)
		pb.angular_velocity += across * -pull * 1.6 * near
	ped.ragdoll.set_meta("age", 0.0)
	ped.state_time = minf(ped.state_time, 0.4)


# ====================================================================================================== Testmenü

func _on_cheats_collect(d: Dictionary) -> void:
	var add: Callable = d.get("add", Callable())
	if not add.is_valid():
		return
	add.call("Wucht", "Passant vor dir erzeugen", func() -> String:
		return "Passant steht %d m vor dir" % int(_spawn_ahead(7.0, 0.0)))
	add.call("Wucht", "Fünf Passanten in einer Reihe", func() -> String:
		for k in 5:
			_spawn_ahead(8.0 + k * 3.0, (k % 2) * 0.8 - 0.4)
		return "Fünf Passanten vor dir (zum Durchfahren)")
	var tram := _system("tram")
	if tram != null and tram.has_method("spawn_test_train"):
		add.call("Wucht", "Bahn losschicken (8 m/s)", func() -> String:
			tram.call("spawn_test_train", 0, 18.0, 8.0)
			return "Eine Bahn fährt auf Gleis 1 los")


## Ein Passant im Abstand `dist` vor dem Spieler (Blickrichtung), quer verschoben um `side`. Gibt den Abstand zurück.
func _spawn_ahead(dist: float, side: float) -> float:
	var peds_node := game.get("peds") as Node
	var pl := game.get("player") as Node3D
	if peds_node == null or pl == null:
		return 0.0
	_ped_serial += 1
	var ped := Pedestrian.new()
	peds_node.add_child(ped)
	ped.setup(55000 + _ped_serial, {}, "civil")
	var fwd := -pl.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var rightv := pl.global_transform.basis.x
	var at := pl.global_position + fwd * dist + rightv * side
	ped.global_position = at
	ped.stand_still(false)
	_test_peds.append(ped)
	while _test_peds.size() > B.TEST_PEDS_MAX:
		var old: Variant = _test_peds.pop_front()
		if is_instance_valid(old):
			(old as Node).queue_free()
	return dist
