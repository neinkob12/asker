extends RefCounted
## Lenkspur vom Parkplatz auf die Spur (Auftrag 69): ein Stück zurück, dann zwei Bögen mit dem Wendekreis eines Pkw. Umgekehrt gefahren ist es das
## Einparken rückwärts. Reine Rechnung; gefahren wird sie in `TrafficSim` (`TrafficVeh.track`), im festen Schritt wie der übrige Verkehr.

const STEP := 0.12
const RADII := [6.4, 5.6, 5.0, 4.6]       # Halbmesser der Hinterachsmitte (m)
const BACK := [0.0, 0.3, 0.6, 1.0, 1.5, 2.1]
const ROOM := 0.07                        # so viel Luft bleibt zu den Nachbarn (m)
const SIDE := Vector2(1.95, 4.2)          # so weit neben der Spurmitte darf der Platz liegen


## `at`, `dir`: Mitte und Fahrtrichtung des geparkten Autos. `others`: [[Mitte, Richtung, hl, hw], …]. {} = von dort kommt er nicht heraus.
## Sonst {pos, dir, rev, s, lat, lane, ways}: Punkte vom Platz zur Spur; `rev`: dieses Stück fährt er rückwärts.
static func make(net: TrafficNet, lane: int, s: float, at: Vector2, dir: Vector2, hl: float, hw: float, arm: float, others: Array) -> Dictionary:
	if net.is_arc[lane]:
		return {}
	var d := net.dir_at(lane, s)
	var n := TrafficNet.right_of(d)
	var side := n.dot(at - net.pos_at(lane, s))
	if absf(side) < SIDE.x or absf(side) > SIDE.y or d.dot(dir) < 0.998:
		return {}
	for r: float in RADII:
		for b: float in BACK:
			var t := _try(net, lane, s, at, dir, hl, hw, arm, others, r, b, side)
			if not t.is_empty():
				return t
	return {}


static func _try(net: TrafficNet, lane: int, s: float, at: Vector2, dir: Vector2, hl: float, hw: float, arm: float, others: Array, r: float, b: float, side: float) -> Dictionary:
	var pos := PackedVector2Array([at])
	var dirs := PackedVector2Array([dir])
	var rev: Array[bool] = [false]
	var rear := at - dir * arm
	var turn := -signf(side)                                  # Godot: +Winkel dreht nach rechts (y zeigt nach unten)
	var most := acos(clampf(1.0 - absf(side) / (2.0 * r), -1.0, 1.0))
	if most > 0.95:
		return {}
	var f := dir
	var way := 0.0
	while way < b - 0.001:
		var k := minf(STEP, b - way)
		rear -= f * k
		way += k
		pos.append(rear + f * arm)
		dirs.append(f)
		rev.append(true)
	for part in 2:
		var left := most
		while left > 0.0001:
			var w := minf(STEP / r, left)
			var half := f.rotated(turn * w * 0.5 * (1.0 if part == 0 else -1.0))
			rear += half * w * r
			f = f.rotated(turn * w * (1.0 if part == 0 else -1.0))
			left -= w
			pos.append(rear + f * arm)
			dirs.append(f)
			rev.append(false)
	# der kleine Rest (Auto stand schief, Spur biegt leicht) verteilt sich über den ganzen Weg
	var d0 := net.dir_at(lane, s)
	var s_end := s + d0.dot(pos[-1] - net.pos_at(lane, s))
	if s_end + hl > net.length[lane] - 3.0 or s_end < hl:
		return {}
	var miss := net.pos_at(lane, s_end) - pos[-1]
	var bent := dirs[-1].angle_to(net.dir_at(lane, s_end))
	if miss.length() > 0.5 or absf(bent) > 0.09:
		return {}
	var on := PackedFloat32Array()
	var lat := PackedFloat32Array()
	var ways := PackedFloat32Array([0.0])
	for i in pos.size():
		var k := PoseLib.smooth01(float(i) / (pos.size() - 1))
		pos[i] += miss * k
		dirs[i] = dirs[i].rotated(bent * k)
		if i > 0:
			ways.append(ways[i - 1] + pos[i].distance_to(pos[i - 1]))
		var along := s + d0.dot(pos[i] - net.pos_at(lane, s))
		on.append(along)
		lat.append(TrafficNet.right_of(net.dir_at(lane, along)).dot(pos[i] - net.pos_at(lane, along)))
		for o: Array in others:
			if TrafficSim.obb_gap(pos[i], dirs[i], hl + ROOM, hw + ROOM, o[0], o[1], o[2], o[3]) < 0.0:
				return {}
	return {"pos": pos, "dir": dirs, "rev": rev, "s": on, "lat": lat, "lane": lane, "len": ways, "side": side}


## Dieselbe Spur andersherum: von der Fahrbahn in die Lücke.
static func inbound(t: Dictionary) -> Dictionary:
	var out := {"lane": t["lane"], "side": t["side"]}
	for k: String in ["pos", "dir", "s", "lat"]:
		var a: Variant = t[k].duplicate()
		a.reverse()
		out[k] = a
	var n: int = t["rev"].size()
	var total: float = t["len"][n - 1]
	var rev: Array[bool] = []
	var ways := PackedFloat32Array()
	for i in n:
		rev.append(not t["rev"][mini(n - i, n - 1)])
		ways.append(total - t["len"][n - 1 - i])
	out["rev"] = rev
	out["len"] = ways
	return out
