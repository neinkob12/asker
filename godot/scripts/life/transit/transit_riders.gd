extends Node3D
## Fahrgäste an Bord eines Fahrzeugs (Auftrag 56): Figuren ohne Verstand und ohne Physik, die im Gang des `transit_vehicle` sitzen,
## stehen und durch die Türen gehen. Sie entstehen nur in der Nähe (`RIDER_RANGE`), höchstens eine alle paar Bilder, und
## verschwinden wieder in der Ferne; wer wo sitzt, bleibt dabei gleich (der Plan `recs` lebt weiter, nur die Figur geht).
##
## Übergabe mit den Leuten draußen: `board()` nimmt eine Person an ihrem Ort vor der Tür auf (gleicher Seed = gleiches Aussehen),
## `alight()` schickt jemanden zur Tür und ruft dann `done(seed, tür, ort)`, dort entsteht der Passant.

const B := preload("res://scripts/life/transit/transit_balance.gd")
const TransitVehicle := preload("res://scripts/life/transit/transit_vehicle.gd")

const FLEE_SPEED := 2.7                # Panik: so schnell drängen sie durch den Wagen (m/s)
const FEAR_TIME := 45.0                # so lange bleibt die Angst nach dem letzten Schuss

const SEAT_FORWARD := 0.22             # so weit vorn sitzen die Figuren, damit der Rücken nicht in der Lehne steckt

var v: Node3D                          # transit_vehicle.gd
var recs: Array = []                   # {seed, spot, mode (sit|stand|in|out), fig, ap, lp, yaw, path, done, door, lean}
var spots: Array = []                  # {pos: Vector3 (Gang), yaw, sit, reach}
var active := false                    # Figuren sichtbar (nah genug)
var player_spot := -1                  # auf diesem Platz sitzt der Spieler
var fear := 0.0                        # > 0: Panik an Bord (Auftrag 67)
var fear_d := 0.0                      # die Gefahr ist hier im Gang (Meter hinter der Nase)
signal alarmed                         # jemand hat die Notbremse gezogen
signal struck(info: Dictionary)        # ein Fahrgast ist getroffen: {killed, damage, zone, shooter, dir, person}
signal fled(seed_value: int, pos: Vector3)      # ist hinausgerannt und steht jetzt draußen
var player_lp := Vector3.INF           # Spieler an Bord (Gang): Stehende machen Platz

var _rng := RandomNumberGenerator.new()
var _make_t := 0.0


func setup(vehicle: Node3D, seed_value: int) -> void:
	v = vehicle
	v.riders = self
	_rng.seed = seed_value * 733 + 11
	var fl: float = v.lay["floor"]
	for s in v.lay["seats"]:
		spots.append({"pos": Vector3(float(s[0]), fl + float(s[3]), float(s[1]) - SEAT_FORWARD * float(s[2])), "yaw": PI if float(s[2]) > 0.0 else 0.0, "sit": true, "reach": float(s[3]) < 0.1})
	for s in v.lay["stands"]:
		# im schmalen Mittelgang steht nur, wer muss; bevorzugt in den Einstiegsräumen
		var side := absf(float(s[0])) > 0.35
		spots.append({"pos": Vector3(float(s[0]), fl, float(s[1])), "yaw": (-PI * 0.5 if float(s[0]) > 0.0 else PI * 0.5) if side else 0.0, "sit": false, "reach": side})


## Besetzt einen Anteil der Plätze (0..1); Stehende erst, wenn es voll ist.
func fill(share: float) -> void:
	var seats := []
	var stands := []
	for i in spots.size():
		if spots[i]["sit"]:
			seats.append(i)
		elif spots[i]["reach"]:
			stands.append(i)
	_shuffle(seats)
	_shuffle(stands)
	var n := int(round(seats.size() * share))
	for i in mini(n, seats.size()):
		_plan(seats[i])
	for i in mini(int(round(stands.size() * maxf(0.0, share - 0.15))), stands.size()):
		_plan(stands[i])


func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t


func _plan(spot: int) -> Dictionary:
	var s: Dictionary = spots[spot]
	var rec := {"seed": 52000 + _rng.randi_range(0, 9000), "spot": spot, "mode": "sit" if s["sit"] else "stand", "fig": null, "ap": null,
		"lp": s["pos"], "yaw": float(s["yaw"]), "path": [], "done": Callable(), "door": -1, "lean": 0.0, "k": 1.0, "state": {}}
	recs.append(rec)
	return rec


func count() -> int:
	return recs.size()


func figures() -> int:
	var n := 0
	for r in recs:
		if r["fig"] != null:
			n += 1
	return n


func taken(spot: int) -> bool:
	if spot == player_spot:
		return true
	for r in recs:
		if int(r["spot"]) == spot:
			return true
	return false


func _free_spot(near_d: float) -> int:
	var best := -1
	var best_c := INF
	for i in spots.size():
		if not spots[i]["reach"] or taken(i):
			continue
		var c := absf((spots[i]["pos"] as Vector3).z - near_d) + _rng.randf_range(0.0, 5.0) + (0.0 if spots[i]["sit"] else 3.0)
		if c < best_c:
			best_c = c
			best = i
	return best


# ------------------------------------------------------------------------------------------------ Ein- und Aussteigen

## Eine Person steht vor Tür `door` (Weltpunkt `from`) und kommt herein. Gibt false zurück, wenn es hier keine Figuren gibt oder alles voll ist.
func board(seed_value: int, from: Vector3, door: int) -> bool:
	if not active or recs.size() >= B.RIDER_MAX:
		return false
	var d: float = v.lay["doors"][door]
	var spot := _free_spot(d)
	if spot < 0:
		return false
	var rec := _plan(spot)
	rec["seed"] = seed_value
	rec["mode"] = "in"
	var lp: Vector3 = v.to_lane(from, v.draw)
	rec["lp"] = lp
	var fl: float = v.lay["floor"]
	var sp: Vector3 = spots[spot]["pos"]
	var side := signf(lp.x)
	rec["path"] = [Vector3(side * (float(v.lay["hw"]) + 0.25), lp.y, d), Vector3(side * 0.55, fl, d), Vector3(_aisle(d), fl, d), Vector3(_aisle(sp.z), fl, sp.z), sp]
	rec["yaw"] = PI * 0.5 * -side
	_make_figure(rec)
	return true


## Jemand steigt durch Tür `door` auf der Seite `side` aus. false, wenn niemand da ist, der es rechtzeitig schafft.
func alight(door: int, side: int, done: Callable) -> bool:
	if not active:
		return false
	var d: float = v.lay["doors"][door]
	var best := {}
	var best_c: float = B.RIDER_ALIGHT_REACH
	for r in recs:
		if r["fig"] == null or not (r["mode"] in ["sit", "stand"]) or not spots[r["spot"]]["reach"]:
			continue
		var c := absf((r["lp"] as Vector3).z - d)
		if c < best_c:
			best_c = c
			best = r
	if best.is_empty():
		return false
	var fl: float = v.lay["floor"]
	var lp: Vector3 = best["lp"]
	best["mode"] = "out"
	best["spot"] = -1
	best["door"] = door
	best["done"] = done
	best["path"] = [Vector3(_aisle(lp.z), fl, lp.z), Vector3(_aisle(d), fl, d), Vector3(side * 0.55, fl, d), Vector3(side * (float(v.lay["hw"]) + 0.5), fl - 0.03, d)]
	_anim(best, "Walk")
	return true


## Mitte des Gangs (Bus und Bahn haben ihn in der Wagenmitte).
func _aisle(_d: float) -> float:
	return 0.0


# ------------------------------------------------------------------------------------------------ Figuren

func _make_figure(rec: Dictionary) -> void:
	if rec["fig"] != null:
		return
	var walk: bool = rec["mode"] in ["in", "out"]
	var anim := "Walk" if walk else ("Sitting_Idle" if rec["mode"] == "sit" else "gait/Stand")
	var fig: Node3D = TransitVehicle.figure(rec["seed"], anim)
	add_child(fig)
	rec["fig"] = fig
	rec["ap"] = fig.find_child("AnimationPlayer", true, false)
	var body := SeatedPerson.attach(fig, v, rec["state"])
	body.struck.connect(_on_struck.bind(rec))
	rec["k"] = float((fig.get_meta("look") as Dictionary).get("scale", 1.0)) if fig.has_meta("look") else 1.0


func _free_figure(rec: Dictionary) -> void:
	if rec["fig"] != null and is_instance_valid(rec["fig"]):
		(rec["fig"] as Node).queue_free()
	rec["fig"] = null
	rec["ap"] = null


func _anim(rec: Dictionary, anim: String) -> void:
	var ap := rec["ap"] as AnimationPlayer
	if ap != null and ap.has_animation(anim) and ap.current_animation != anim:
		ap.play(anim, 0.25)


## Jedes Bild vom Fahrzeug gerufen, solange es in der Nähe ist. `dist` = Abstand der Kamera zur Außenhaut.
func tick(delta: float, dist: float) -> void:
	var want: bool = dist < (B.RIDER_RANGE if not active else B.RIDER_RANGE * 1.25)
	if want != active:
		active = want
		visible = want
		if not want:
			for r in recs.duplicate():
				_free_figure(r)
				if r["mode"] == "out" or r["mode"] == "hide":
					recs.erase(r)
				elif r["mode"] == "in":
					_settle(r)
	if fear > 0.0:
		_tick_fear(delta)
	if not active:
		return
	# neue Figuren verteilt anlegen, sonst ruckelt die Einfahrt
	_make_t -= delta
	if _make_t <= 0.0:
		for r in recs:
			if r["fig"] == null:
				_make_figure(r)
				_make_t = B.RIDER_MAKE_EVERY
				break
	for r in recs.duplicate():
		if r["fig"] == null:
			continue
		if not (r["path"] as Array).is_empty():
			_walk(r, delta)
			if r["fig"] == null:
				continue
		elif r["mode"] == "stand":
			_make_room(r, delta)
		_pose(r)


func _pose(r: Dictionary) -> void:
	var lp: Vector3 = r["lp"]
	var xf: Transform3D = v.frame_at(lp.z, v.draw)
	(r["fig"] as Node3D).global_transform = xf * Transform3D(Basis(Vector3.UP, float(r["yaw"])).scaled(Vector3.ONE * float(r["k"])), Vector3(lp.x + float(r["lean"]), lp.y, 0.0))


func _walk(r: Dictionary, delta: float) -> void:
	var path: Array = r["path"]
	var lp: Vector3 = r["lp"]
	var goal: Vector3 = path[0]
	# Steht jemand (oder der Spieler) direkt im Weg, kurz warten statt hindurchzulaufen
	var to := goal - lp
	var flat := Vector2(to.x, to.z)
	if player_lp != Vector3.INF and flat.length() > 0.05 and fear <= 0.0:
		var pd := Vector2(player_lp.x - lp.x, player_lp.z - lp.z)
		if pd.length() < 0.6 and pd.dot(flat) > 0.0 and float(r.get("wait", 0.0)) < 2.5:
			r["wait"] = float(r.get("wait", 0.0)) + delta
			_anim(r, "gait/Stand")
			return
	_anim(r, "Jog_Fwd" if fear > 0.0 else "Walk")
	var step := (FLEE_SPEED if fear > 0.0 else B.RIDER_WALK) * delta
	if flat.length() <= step + 0.02:
		r["lp"] = goal
		path.pop_front()
		if path.is_empty():
			_arrived(r)
		return
	var dir := flat.normalized()
	r["lp"] = Vector3(lp.x + dir.x * step, move_toward(lp.y, goal.y, 0.6 * delta), lp.z + dir.y * step)
	r["yaw"] = lerp_angle(float(r["yaw"]), atan2(dir.x, dir.y), clampf(delta * 9.0, 0.0, 1.0))
	# Türen zu, bevor die Person draußen ist: drinnen bleiben
	if r["mode"] == "out" and path.size() <= 2 and v.door < 0.55 and absf(lp.x) < float(v.lay["hw"]) - 0.2:
		_stay(r)


func _stay(r: Dictionary) -> void:
	var spot := _free_spot((r["lp"] as Vector3).z)
	if spot < 0:
		r["path"] = []
		r["mode"] = "stand"
		_anim(r, "gait/Stand")
		return
	var sp: Vector3 = spots[spot]["pos"]
	r["spot"] = spot
	r["mode"] = "in"
	r["path"] = [Vector3(_aisle(sp.z), sp.y, (r["lp"] as Vector3).z), Vector3(_aisle(sp.z), sp.y, sp.z), sp]


func _arrived(r: Dictionary) -> void:
	if r["mode"] == "out":
		var done: Callable = r["done"]
		var pos: Vector3 = v.to_world(r["lp"], v.draw)
		_free_figure(r)
		recs.erase(r)
		if done.is_valid():
			done.call(int(r["seed"]), int(r["door"]), pos)
		else:
			fled.emit(int(r["seed"]), pos)
		return
	_settle(r)


func _settle(r: Dictionary) -> void:
	r["path"] = []
	if r["mode"] == "hide":
		_anim(r, "Crouch_Idle")
		return
	if int(r["spot"]) < 0:
		r["mode"] = "stand"
		return
	var s: Dictionary = spots[r["spot"]]
	r["lp"] = s["pos"]
	r["yaw"] = s["yaw"]
	r["mode"] = "sit" if s["sit"] else "stand"
	_anim(r, "Sitting_Idle" if s["sit"] else "gait/Stand")


## Stehende machen dem Spieler Platz.
func _make_room(r: Dictionary, delta: float) -> void:
	var goal := 0.0
	if player_lp != Vector3.INF:
		var lp: Vector3 = r["lp"]
		var dz := absf(player_lp.z - lp.z)
		if dz < 0.75:
			var dx := lp.x - player_lp.x
			if absf(dx) < 0.55:
				goal = (0.55 - absf(dx)) * (1.0 if dx >= 0.0 else -1.0)
				var lim := float(v.lay["inner"]) - 0.25
				goal = clampf(lp.x + goal, -lim, lim) - lp.x
	r["lean"] = move_toward(float(r["lean"]), goal, 1.6 * delta)


# ------------------------------------------------------------------------------------------------ Treffer und Panik (Auftrag 67)

func _on_struck(info: Dictionary, r: Dictionary) -> void:
	if info["killed"]:
		r["mode"] = "dead"
		r["path"] = []
		r["spot"] = -1
	info["person"] = r["fig"]
	struck.emit(info)
	scare(v.to_lane(info["shooter"], v.draw).z)


## Schuss oder Angriff an Bord bei `d` (Gang): Alle springen auf und drängen weg davon, ducken sich, und rennen hinaus, sobald eine Tür offen
## steht. Jemand zieht die Notbremse (`alarmed`).
func scare(d := -1.0) -> void:
	if d >= 0.0:
		fear_d = d
	var fresh := fear <= 0.0
	fear = FEAR_TIME
	if not fresh:
		return
	alarmed.emit()
	for r in recs:
		if _calm(r):
			_hide(r)


func _calm(r: Dictionary) -> bool:
	return r["mode"] in ["sit", "stand", "in"] and not bool((r["state"] as Dictionary).get("dead", false))


## Weg von der Gefahr, dort ducken.
func _hide(r: Dictionary) -> void:
	var lp: Vector3 = r["lp"]
	var fl: float = v.lay["floor"]
	var away := 1.0 if lp.z >= fear_d else -1.0
	var z := clampf(lp.z + away * _rng.randf_range(2.0, 6.0), 3.4, float(v.lay["len"]) - (3.4 if v.kind == "tram" else 1.9))
	r["mode"] = "hide"
	r["spot"] = -1
	r["path"] = [Vector3(_aisle(lp.z), fl, lp.z), Vector3(_aisle(z), fl, z), Vector3(_rng.randf_range(-0.3, 0.3), fl, z)]


func _tick_fear(delta: float) -> void:
	fear -= delta
	if fear <= 0.0:
		fear = 0.0
		for r in recs:
			if r["mode"] == "hide":
				r["mode"] = "stand"
				_anim(r, "gait/Stand")
		return
	if v.door < 0.55 or v.speed > 0.1:
		return
	# Türen offen: hinaus, jeder zur nächsten; durch eine Tür passt etwa jede halbe Sekunde jemand
	for r in recs:
		if r["fig"] == null or bool((r["state"] as Dictionary).get("dead", false)) or r["mode"] == "out":
			continue
		r["wait_out"] = float(r.get("wait_out", _rng.randf_range(0.0, 1.6))) - delta
		if float(r["wait_out"]) <= 0.0:
			_run_out(r)


## Noch jemand rennt aus dem Wagen: der Fahrer von seinem Platz `lp` aus. false, wenn es hier gerade keine Figuren gibt.
func send_out(seed_value: int, lp: Vector3, state: Dictionary) -> bool:
	if not active:
		return false
	fear = maxf(fear, FEAR_TIME * 0.5)
	var rec := {"seed": seed_value, "spot": -1, "mode": "out", "fig": null, "ap": null, "lp": lp, "yaw": PI, "path": [], "done": Callable(), "door": -1,
		"lean": 0.0, "k": 1.0, "state": state}
	recs.append(rec)
	_run_out(rec)
	_make_figure(rec)
	return true


## Lebende an Bord.
func living() -> int:
	return recs.size() - dead_count()


func _run_out(r: Dictionary) -> void:
	var lp: Vector3 = r["lp"]
	var fl: float = v.lay["floor"]
	var door := 0
	for i in v.lay["doors"].size():
		if absf(float(v.lay["doors"][i]) - lp.z) < absf(float(v.lay["doors"][door]) - lp.z):
			door = i
	var d: float = v.lay["doors"][door]
	var side: int = v.door_side
	r["mode"] = "out"
	r["spot"] = -1
	r["door"] = door
	r["done"] = Callable()
	r["path"] = [Vector3(_aisle(lp.z), fl, lp.z), Vector3(_aisle(d), fl, d), Vector3(side * 0.55, fl, d), Vector3(side * (float(v.lay["hw"]) + 0.6), fl - 0.03, d)]


## Tote im Wagen.
func dead_count() -> int:
	var n := 0
	for r in recs:
		n += 1 if r["mode"] == "dead" else 0
	return n
