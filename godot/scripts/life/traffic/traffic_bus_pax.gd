class_name TrafficBusPax
extends Node
## Fahrgäste an den Bushaltestellen (Auftrag 56): Wartende stehen am Bordstein, wenn ein Bus zur Haltestelle kommt, gehen bei
## offenen Türen zur vorderen Tür und steigen ein (die Figur verschwindet an der Tür); Aussteigende erscheinen an der Tür und
## gehen als Passanten in die Stadt. Der Bus zählt seine Fahrgäste an Bord (`TrafficVeh.pax_aboard`). Nur Figuren nahe am
## Betrachter (`NEAR`); ferne Halte laufen ohne Figuren, nur mit der Zahl. Jede Figur hat eine Frist (`LIFE_MAX`): wer festhängt,
## wird ausgeblendet, nichts bleibt für immer stehen. Figuren sind ganz normale `Pedestrian`.
## Stellwerte stehen unten; `--passengers=0` schaltet es ab.

const NEAR := 70.0                        # nur Halte näher am Betrachter bekommen Figuren
const WAIT_MAX := 3                       # so viele warten höchstens an einer Haltestelle
const ALIGHT_MAX := 3
const MAX_FIGURES := 10                   # insgesamt höchstens so viele Figuren (Wartende, Ein- und Aussteigende)
const APPROACH := 16.0                    # so weit vor dem Halt (Meter) stellen sich Wartende hin
const KERB := 2.3                         # Abstand der Wartenden von der Bus-Seitenwand (m)
const DOORS := [4.5, 0.0, -4.55]          # Türen (vorn, Mitte, hinten): so weit vor der Wagenmitte (negativ = dahinter)
const BOARD_REACH := 1.3                  # so nah an der Tür steigt jemand ein
const WALK := 1.6
const LIFE_MAX := 50.0                    # so lange darf eine Figur höchstens im Ablauf sein (s); danach weg
const STRAY_MIN := 6.0                    # Aussteigende laufen mindestens so lange herum, bevor sie verschwinden dürfen
const FREE_DIST := 45.0
const CAPACITY := 40

var system: Node
var enabled := true
var recs: Array = []
var stats := {"waited": 0, "boarded": 0, "alighted": 0, "freed": 0, "late": 0}

var force_wait := -1                      # Prüfungen: feste Zahl Wartender (-1 = gewürfelt)
var force_near := false                   # Prüfungen: Figuren auch weit vom Betrachter
var force_out := -1                       # Prüfungen: feste Zahl Aussteigender

var _next_seed := 0


func setup(sys: Node) -> void:
	system = sys
	var args: Dictionary = sys.game.get("args") if sys.game != null and sys.game.get("args") != null else {}
	enabled = String(args.get("passengers", "1")) != "0"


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
	for rec in recs.duplicate():
		_tick(rec, delta)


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
			if _near(v, viewer):
				_spawn_waiting(v, sd)
		return
	if v.state != "dwell" or v.dwell_total <= 0.0:
		return
	# Türen offen: aussteigen, dann einsteigen
	if v.pax_done or v.door_target() < 0.5 or v.dwell_total - v.dwell < 1.6:
		return
	v.pax_done = true
	var r := _rng_for(v, 1)
	var out_n := mini(r.randi_range(0, ALIGHT_MAX), v.pax_aboard) if force_out < 0 else force_out
	v.pax_aboard -= out_n
	if _near(v, viewer):
		for i in out_n:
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
	var rec := _add(ped, v, "alight")
	var away := v.pos + v.dir * (float(DOORS[door]) + r.randf_range(-6.0, 8.0)) + TrafficNet.right_of(v.dir) * (v.hw + 4.0 + r.randf_range(0.0, 3.0))
	rec["goal"] = Vector3(away.x, pos.y, away.y)
	ped.walk_path(PackedVector3Array([rec["goal"]]), WALK)
	stats["alighted"] += 1


func _make(pos: Vector3, look_dir: Vector2) -> Pedestrian:
	var ped := Pedestrian.new()
	ped.name = "Busgast%d" % _next_seed
	add_child(ped)
	ped.setup(33000 + _next_seed, {}, "civil")
	_next_seed += 1
	ped.global_position = pos
	var yaw := atan2(-look_dir.x, -look_dir.y)
	ped.rotation.y = yaw
	ped.look_yaw = yaw
	ped.stand_yaw = yaw
	return ped


func _add(ped: Pedestrian, v: TrafficVeh, mode: String) -> Dictionary:
	var rec := {"ped": ped, "bus": v.id, "mode": mode, "t": 0.0, "goal": ped.global_position, "spot": ped.global_position, "life": 0.0}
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
	if down:
		recs.erase(rec)          # gehört jetzt den anderen Systemen (Panik, Treffer): nicht mehr unser Ablauf
		return
	var pos := me.global_position
	var mode := String(rec["mode"])
	var bus := _bus_of(int(rec["bus"]))
	match mode:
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
		"stray":
			var cam := get_viewport().get_camera_3d()
			var far: bool = cam == null or cam.global_position.distance_to(pos) > FREE_DIST or not cam.is_position_in_frustum(pos + Vector3(0, 1, 0))
			if float(rec["t"]) > STRAY_MIN and far:
				_remove(rec)
	if float(rec["life"]) > LIFE_MAX and rec in recs:
		_remove(rec)


## Wer nicht mehr einsteigt, geht ein Stück weg und wird dann als Passant behandelt (`stray`).
func _leave(rec: Dictionary, me: Pedestrian) -> void:
	rec["mode"] = "stray"
	rec["t"] = 0.0
	me.state = Pedestrian.State.PAUSE
	me.pause_time = 1.0
