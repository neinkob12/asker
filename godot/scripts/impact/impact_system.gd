extends Node
## System „Wucht“ (Auftrag 55, Strang `impact`): Autos und die Bahn fahren Passanten um und über sie.
## `main.gd` lädt es über `SYSTEMS` und ruft `setup(game)`. Aufbau, Stellwerte und Grenzen: docs/impact.md.
##
## Vier Quellen, ein Ablauf (`_hit_ped`): das Auto des Spielers (`game.current_vehicle`), Verkehrsautos und Busse
## (`game.systems["traffic"].sim.vehicles`), Bahnen (Gruppe `trams`) und der Spieler zu Fuß im Gleis. Die Wirkung hängt vom
## Annäherungstempo: schieben, Stoß mit Sturz, Wurf über die Haube, tödlich. Liegende (Ragdoll, K.O., Tote) werden von den
## Achsen überrollt. Folgen laufen über Ereignisse: `vehicle_hit_ped`, `blood_burst`, `crime`, `tram_hit`, `tram_crash`.
## Das System kennt andere Systeme nur über Gruppen, Ereignisse und `has_method`; es läuft auch allein.

const B = preload("res://scripts/impact/impact_balance.gd")

var game: Node
var stats := {"hits": 0, "kills": 0, "overruns": 0, "player_car": 0, "traffic": 0, "tram": 0, "player_tram": 0}
var last_hit: Dictionary = {}              # der letzte Treffer (für Prüfskripte): `vehicle_hit_ped` samt `stage`

var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _slow_t := 0.0
var _player_tram_cd := 0.0
var _cool: Dictionary = {}                 # Instanz-ID des Passanten -> Zeit, bis er wieder getroffen werden kann
var _over: Dictionary = {}                 # Instanz-ID -> {lz, t, f, r}: Stand beim Überrollen (Achsen schon überfahren?)
var _carry: Array = []                     # {ped, vel, up, left}: Körper, die noch auf der Haube mitrutschen
var _peds: Array = []                      # Passanten dieses Bildes
var _pos: Array = []                       # ihre Lage (Hüfte bei Liegenden)
var _down: Array = []                      # liegt (Ragdoll, K.O., tot)?
var _ped_serial := 0
var _ghosts: Dictionary = {}               # Instanz-ID -> {ped, layer}: Taumelnde/Aufstehende ohne Kapsel, solange das Auto bei ihnen ist
var _test_peds: Array = []                 # Passanten aus dem Testmenü (älteste zuerst), damit sie sich nicht anhäufen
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
	if not need_car and not slow:
		return
	_gather()
	if need_car:
		_ghost_rising(car)
		_check_player_car(car)
	if slow:
		if B.TRAFFIC_ENABLED:
			_check_traffic()
		if B.TRAM_ENABLED:
			_check_trams()
		_prune()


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
	var look := minf(speed * B.LOOKAHEAD_S, B.LOOKAHEAD_MAX)
	var hw := size.x * 0.5 + B.PED_RADIUS
	var hl := size.z * 0.5 + B.PED_RADIUS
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
			if B.OVERRUN_ENABLED and speed >= B.OVERRUN_MIN_SPEED and absf(lx) < size.x * 0.5 + 0.1 and absf(lz) < size.z * 0.5:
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
		var res := _hit_ped(ped, p, "player", dir, closing, "car", car.global_position)
		if res.is_empty():
			continue
		stats["player_car"] += 1
		_hit_car_back(car, size, forward_moving, closing, res)


## Rückwirkung auf das Auto: Tempo nach Massenverhältnis, Delle vorn (oder hinten), Wackeln.
func _hit_car_back(car: Node3D, size: Vector3, forward_moving: bool, closing: float, res: Dictionary) -> void:
	if str(res.get("stage", "")) == "shove":
		return
	var dir := Vector3(res["dir"])
	if car is RigidBody3D:
		(car as RigidBody3D).apply_central_impulse(-dir * B.PED_MASS * closing * B.CAR_DRAG_FACTOR)
	if car.has_method("apply_damage") and closing > B.CAR_DAMAGE_MIN_SPEED:
		var amount := (closing - B.CAR_DAMAGE_MIN_SPEED) * B.CAR_DAMAGE_PER_MS
		var z := -size.z * 0.5 if forward_moving else size.z * 0.5
		car.call("apply_damage", amount, Vector3(0.0, 0.6, z))
	var shake: Variant = car.get("shake")
	if shake != null:
		car.set("shake", clampf(float(shake) + B.CAR_SHAKE, 0.0, 1.0))


# ====================================================================================================== Verkehr

func _check_traffic() -> void:
	var traffic := _system("traffic")
	if traffic == null or _peds.is_empty():
		return
	var sim: Variant = traffic.get("sim")
	if sim == null:
		return
	var viewer: Vector3 = game.call("player_pos") if game.has_method("player_pos") else Vector3.ZERO
	var range_sq := B.TRAFFIC_RANGE * B.TRAFFIC_RANGE
	for v in (sim.get("vehicles") as Array):
		var kind := str(v.kind)
		if (kind != "car" and kind != "bus") or float(v.speed) < B.TRAFFIC_MIN_SPEED or str(v.state) != "drive":
			continue
		var vpos: Vector2 = v.pos
		if (vpos.x - viewer.x) * (vpos.x - viewer.x) + (vpos.y - viewer.z) * (vpos.y - viewer.z) > range_sq:
			continue
		var vdir: Vector2 = v.dir
		var vspeed := float(v.speed)
		var perp := Vector2(-vdir.y, vdir.x)
		var look := minf(vspeed * maxf(B.LOOKAHEAD_S, B.TRAFFIC_EVERY * 1.5), B.LOOKAHEAD_MAX)
		var hw := float(v.hw) + B.PED_RADIUS
		var hl := float(v.hl) + B.PED_RADIUS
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
			var closing := vspeed - Vector2(ped.velocity.x, ped.velocity.z).dot(vdir)
			if closing < B.MIN_SPEED:
				continue
			var dir3 := Vector3(vdir.x, 0.0, vdir.y)
			var src := Vector3(vpos.x, pp.y, vpos.y)
			var res := _hit_ped(ped, pp, "traffic", dir3, closing, kind, src)
			if res.is_empty():
				continue
			stats["traffic"] += 1
			if traffic.has_method("hit_stop"):
				traffic.call("hit_stop", v, B.TRAFFIC_HOLD, B.TRAFFIC_HORN)
			break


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
			if B.TRAM_PLAYER_ENABLED and player != null and mode == "" and _player_tram_cd <= 0.0 and speed >= B.MIN_SPEED \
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
func _hit_ped(ped: Pedestrian, p: Vector3, by: String, dir: Vector3, closing: float, kind: String, src_pos: Vector3) -> Dictionary:
	var id := ped.get_instance_id()
	if _clock < float(_cool.get(id, 0.0)):
		return {}
	_cool[id] = _clock + B.HIT_COOLDOWN
	var eff := closing * float(B.KIND_FACTOR.get(kind, 1.0))
	var stage := stage_of(eff)
	var res := {"ped": ped, "by": by, "speed": closing, "damage": 0.0, "killed": false, "stage": stage, "pos": p, "dir": dir,
			"overrun": false}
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
	var side := dir.cross(Vector3.UP).normalized() * (1.0 if _rng.randf() < 0.5 else -1.0)
	ped.collision_layer = 0                    # die Kapsel des Getroffenen ist sofort weg: das Auto prallt nicht an ihr ab
	if stage == "stumble" and not killed:
		ped.call("_begin_stagger", dir)
	else:
		var launch := _launch_velocity(dir, eff, kind)
		ped.start_ragdoll(launch + side * 0.3)
		_carry.append({"ped": ped, "vel": Vector3(dir.x, 0.0, dir.z) * closing * B.CARRY_FOLLOW, "up": launch.y, "left": B.CARRY_TIME})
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


## Anfangsgeschwindigkeit des Körpers beim Wurf: nach vorn mit Anteil am Tempo, nach oben nach Tempo (Ragdoll begrenzt auf 7 m/s).
static func _launch_velocity(dir: Vector3, eff: float, _kind: String) -> Vector3:
	var up := minf(B.LAUNCH_UP_BASE + eff * B.LAUNCH_UP_PER_MS, B.LAUNCH_UP_MAX)
	var fwd := Vector3(dir.x, 0.0, dir.z).normalized() * eff * B.LAUNCH_FORWARD
	return fwd + Vector3(0.0, up, 0.0)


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
	if by == "player":
		var sev := B.KILL_SEVERITY if killed else B.CRIME_SEEN_SEVERITY
		Events.send("crime", {"kind": "kill" if killed else "run_over", "pos": p, "severity": sev})


## Umstehende erschrecken (rennen weg), mit kleiner Verzögerung nach Abstand.
func _scare(pos: Vector3, victim: Pedestrian) -> void:
	for i in _peds.size():
		var other: Pedestrian = _peds[i]
		if other == victim or _down[i]:
			continue
		var d := (_pos[i] as Vector3).distance_to(pos)
		if d > B.PANIC_RADIUS:
			continue
		other.panic(pos)


# ====================================================================================================== Überrollen

## Liegt jemand im Fußabdruck des Autos: beim Überfahren jeder Achse (Vorzeichenwechsel des Abstands) wird überrollt.
func _track_overrun(ped: Pedestrian, p: Vector3, lz: float, lx: float, ax: float, by: String, dir: Vector3, speed: float,
		car: Node3D) -> void:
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
			_overrun(ped, p, by, dir, speed, car as RigidBody3D, local)
			if car.get("shake") != null:
				car.set("shake", clampf(float(car.get("shake")) + B.OVERRUN_SHAKE, 0.0, 1.0))


## Eine Achse (oder ein Drehgestell) rollt über `ped`: Schaden, Blut, Stoß, Leiche rutscht, das Auto holpert.
func _overrun(ped: Pedestrian, p: Vector3, by: String, dir: Vector3, speed: float, bump: RigidBody3D, bump_local: Vector3) -> void:
	var dmg := (B.OVERRUN_DAMAGE_BASE + speed * B.OVERRUN_DAMAGE_PER_MS) * _rng.randf_range(B.DAMAGE_JITTER.x, B.DAMAGE_JITTER.y)
	var was_dead := ped.dead or ped.state == Pedestrian.State.DEAD
	var died := false
	if not was_dead:
		ped.health -= dmg
		if ped.health <= 0.0:
			died = true
			ped.die(dir)
			ped.stay_down = true
	var d3 := Vector3(dir.x, 0.0, dir.z)
	if ped.state == Pedestrian.State.RAGDOLL and ped.ragdoll != null:
		Ragdoll.push(ped.ragdoll, Vector3(d3.x, -0.5, d3.z), B.OVERRUN_PUSH)
	else:
		ped.global_position += d3 * B.OVERRUN_SLIDE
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


# ====================================================================================================== Mitnehmen auf der Haube

func _step_carry() -> void:
	if _carry.is_empty():
		return
	var keep: Array = []
	var dt := get_physics_process_delta_time()
	for c in _carry:
		var ped: Pedestrian = c["ped"] if is_instance_valid(c["ped"]) else null
		if ped == null or ped.state != Pedestrian.State.RAGDOLL or ped.ragdoll == null:
			continue
		c["left"] = float(c["left"]) - dt
		if float(c["left"]) <= 0.0:
			continue
		var first: bool = not c.has("started")
		c["started"] = true
		for bn in B.CARRY_BONES:
			var pb := Ragdoll.body(ped.ragdoll, bn)
			if pb == null:
				continue
			var v := pb.linear_velocity
			var target: Vector3 = c["vel"]
			pb.linear_velocity = Vector3(lerpf(v.x, target.x, B.CARRY_GRIP), float(c["up"]) if first else v.y, lerpf(v.z, target.z, B.CARRY_GRIP))
		keep.append(c)
	_carry = keep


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
