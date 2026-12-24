class_name ServiceRound
extends WorkJob
## Eine Dienstfahrt (Auftrag 69): ein echter Wagen im Verkehr (`TrafficVeh.service`), der zu einem Ziel fährt, dort in zweiter Reihe mit Warnblinker
## hält, die Arbeit abwartet und weiterfährt. Die Arbeit steht in den Unterklassen (`round_*.gd`): `find_target`, `arrive`, `work`, `target_done`.
## Gehalten wird nur, wo andere vorbeikommen, sonst nur kurz; wartet hinter ihm jemand zu lange, kürzt `rush` die Arbeit ab.

const Hail := preload("res://scripts/life/traffic/ride_hail.gd")

var kind := ""
var service: Node                        # `service.gd`
var traffic: TrafficSystem
var v: TrafficVeh
var phase := "to"                        # to, work, leave, over
var time := 0.0
var phase_t := 0.0
var target := {}                         # {"lane", "s", "at": Vector3, …}
var stops := 0
var rush := false
var rigs := {}                           # Name -> Node3D, das am Wagen hängt (bewegliche Teile)
var _rig_xf := {}
var _on: Node3D
var _retry := 0.0


func setup(s: Node, k: String, veh: TrafficVeh, first: Dictionary) -> void:
	service = s
	sys = s.sys
	traffic = s.traffic
	world = traffic
	kind = k
	v = veh
	hl = v.hl
	hw = v.hw
	target = first
	_follow()
	begin()


## Einmal am Anfang: Teile anhängen, Leute einteilen.
func begin() -> void:
	pass


## Ziel in der Nähe von `from` (Vector2) oder {}. Mindestens {"at": Vector3, "lane": int, "s": float}.
func find_target(_from: Vector2) -> Dictionary:
	return {}


## Setzt den Wagen ein. null = gerade nirgends Platz.
func spawn(t: Dictionary, seen: bool) -> TrafficVeh:
	return service._spawn(kind, t, seen)


func arrive() -> void:
	pass


## Bei der Arbeit, jedes Bild. true = fertig, weiterfahren.
func work(_delta: float) -> bool:
	return true


## Unterwegs, jedes Bild.
func cruise(_delta: float) -> void:
	pass


## Wer am Ende noch draußen ist, geht seiner Wege und verschwindet ungesehen.
func over() -> void:
	pass


func near() -> bool:
	return v.pos.distance_to(traffic.sim.viewer) < BetriebBalance.WATCH


func gone() -> bool:
	return not traffic.sim.vehicles.has(v)


# ------------------------------------------------------------------------------------------------------ Der Wagen

func _follow() -> void:
	var node: Node3D = v.node if v.node != null and is_instance_valid(v.node) else null
	if node != null:
		car_xf = node.global_transform
	else:
		car_xf = Transform3D(Basis(Vector3.UP, atan2(-v.dir.x, -v.dir.y)), Vector3(v.pos.x, 0.0, v.pos.y))
	if node != _on:
		_on = node
		for n: String in rigs:
			var r: Node3D = rigs[n]
			if r.get_parent() != null:
				r.get_parent().remove_child(r)
			if node != null:
				node.add_child(r)
				r.transform = _rig_xf[n]


## Ein bewegliches Teil des Wagens. Es zieht um, wenn der Körper des Wagens in der Ferne verschwindet und wiederkommt.
func attach(n: String, node: Node3D, xf := Transform3D.IDENTITY) -> Node3D:
	rigs[n] = node
	node.add_to_group("service_rig")
	_rig_xf[n] = xf
	if _on != null:
		_on.add_child(node)
	node.transform = xf                                   # auch ohne Wagen im Bild: Manche Fahrt liest die Lage gleich wieder
	return node


## Schickt den Wagen zum Ziel. `at_s`: Bogenlänge der Wagenmitte. false = dort geht es nicht.
func drive_to(lane: int, at_s: float, dwell: float) -> bool:
	if lane != v.lane or at_s < v.s + v.stopping_distance() + 7.0 or v.route[v.route.size() - 1] != lane:
		if not traffic.sim.pursuit.reroute(v, lane, at_s):
			return false
	v.target_rs = -1.0
	var i := v.route.rfind(lane)
	v.hail_lat = lat_at(traffic, v, lane, at_s)
	v.hail_stop = v.rstart[i] + at_s + v.hl
	v.service_dwell = dwell
	return true


## So weit rechts darf er dort stehen; < 0 = kein Halteplatz. Ist nichts geladen (Kollision fern), gilt die Spurmitte.
static func lat_at(sim_of: TrafficSystem, veh: TrafficVeh, lane: int, s: float) -> float:
	var net := sim_of.sim.net
	var dir := net.dir_at(lane, s)
	var mid := net.pos_at(lane, s)
	return sim_of.hail._clear_lat(sim_of.get_world_3d().direct_space_state, veh, mid, dir, TrafficNet.right_of(dir), sim_of.sim.pursuit.lat_range(veh, lane, sim_of.sim.B.HAIL_KERB, false).y)


## Halteplatz auf `lane` nahe `s`: gerade Spur, weg von Kreuzung und Gleis, und andere kommen vorbei. {} = keiner.
static func stop_near(sim_of: TrafficSystem, veh: TrafficVeh, lane: int, s: float, spread: Array, strict := true) -> Dictionary:
	var net := sim_of.sim.net
	if net.is_arc[lane] or net.ring[lane] >= 0 or strict and not sim_of.sim.pursuit.can_be_passed(veh, lane):
		return {}
	var most: float = net.length[lane] - BetriebBalance.EDGE - veh.hl
	for off: float in spread:
		var at := s + off
		if at < BetriebBalance.EDGE + veh.hl or at > most or Hail._in_zone(net, lane, at, veh.hl):
			continue
		if lat_at(sim_of, veh, lane, at) >= 0.0:
			return {"lane": lane, "s": at}
	return {}


## Stelle auf den Spuren nahe `at`: [[Abstand, Spur, Bogenlänge], …], nächste zuerst.
static func lanes_at(net: TrafficNet, at: Vector2, r: float) -> Array:
	var out: Array = []
	for lane in net.lanes_near(at, r):
		if net.is_arc[lane]:
			continue
		var best := INF
		var bs := 0.0
		var s := 1.0
		while s < net.length[lane]:                      # grob suchen, dann um den besten Punkt fein
			var d := net.pos_at(lane, s).distance_to(at)
			if d < best:
				best = d
				bs = s
			s += 6.0
		if best > r + 6.0:
			continue
		s = maxf(bs - 4.5, 1.0)
		var last := minf(bs + 4.6, net.length[lane])
		while s < last:
			var d := net.pos_at(lane, s).distance_to(at)
			if d < best:
				best = d
				bs = s
			s += 1.5
		if best <= r:
			out.append([best, lane, bs])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out


## So lange (s) steht schon jemand hinter ihm und kommt nicht vorbei.
func behind() -> float:
	var worst := 0.0
	for o: TrafficVeh in traffic.sim.vehicles:
		if o != v and o.lead == v and not o.passing and o.speed < 0.5 and o.pos.distance_to(v.pos) < 25.0:
			worst = maxf(worst, o.still)
	return worst


func depart() -> void:
	if v.state == "dwell":
		v.dwell = 0.0
	v.hail_stop = -1.0
	v.hazard = false


func set_phase(p: String) -> void:
	phase = p
	phase_t = 0.0


## Ein Bild. false = die Fahrt ist vorbei und kann weg.
func tick(delta: float) -> bool:
	time += delta
	phase_t += delta
	if gone() or rigs.values().any(func(r: Variant) -> bool: return not is_instance_valid(r)):      # auch: Wagen gesprengt oder geklaut, Teile weg
		if not gone():
			depart()
		over()
		for n: String in rigs:
			if is_instance_valid(rigs[n]):
				(rigs[n] as Node).queue_free()
		return false
	_follow()
	tick_rides(delta)
	tick_hauls(delta)
	if v.state == "wreck" or v.limp or aborted != "":
		if phase != "over":
			set_phase("over")
			over()
			depart()
		return true
	match phase:
		"to":
			cruise(delta)
			if v.state == "dwell" and v.hail_stop >= 0.0:
				stops += 1
				rush = false
				set_phase("work")
				arrive()
			elif v.hail_stop < 0.0 and v.state == "drive":
				_retry -= delta
				if _retry <= 0.0:
					_retry = 1.0
					_next()
		"work":
			if v.state != "dwell":                       # jemand hat ihn verdrängt oder die Zeit ist um
				rush = true
			else:
				v.dwell = maxf(v.dwell, 1.0)
			if fmod(phase_t, 0.5) < delta and not rush:
				rush = behind() > BetriebBalance.BEHIND_MAX
			if work(delta) or phase_t > 150.0:
				depart()
				set_phase("to")
				_retry = 0.0
		"leave", "roam":
			cruise(delta)
	return true


func _next() -> void:
	if target.is_empty():
		target = find_target(v.pos)
	if target.is_empty() or not drive_to(int(target["lane"]), float(target["s"]), 150.0):
		target = {}
		if phase_t > 4.0:
			traffic.sim.pursuit.reroute(v, -1, 0.0)
			set_phase("leave")
