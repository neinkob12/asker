class_name ClimbProbe
extends RefCounted
## Sucht vor jemandem (Füße, Richtung) eine Kante zum Klettern und misst sie mit Strahlen: vorn das Hindernis, von oben seine Oberseite, dahinter
## die Landung. Keine Autoloads, keine Knoten: Der Spieler, Verfolger und Prüfskripte fragen dasselbe.
##
## `find` gibt {} zurück oder: kind ("vault", "mantle", "high"), over (gleich drüber, oben ist kein Platz), front, edge (vordere Kante oben),
## n (waagerecht, vom Hindernis zum Kletternden), height, depth, stand (davor), land (Ziel der Füße), drop (tiefer als der Start), hands ([links,
## rechts] mit at, up), body (Körper), ped-tauglich ohne weiteres.

const B := preload("res://scripts/climb/climb_balance.gd")
const STEP := 0.05
const SCAN := 1.7
const RADIUS := 0.34                      # Kapsel des Spielers
const TALL := 1.76

static var last_fail := ""                # warum es nicht ging (Prüfung, Testmenü)


static func _no(why: String) -> Dictionary:
	last_fail = why
	return {}


static func _ray(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3, skip: Array[RID], inside := true) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, B.MASK, skip)
	q.hit_from_inside = inside
	q.collide_with_areas = false
	return space.intersect_ray(q)


## Höhe der Oberseite bei `p`, von `from_y` hinunter bis `to_y`. INF = steckt oben schon in etwas, −INF = nichts da.
static func _top(space: PhysicsDirectSpaceState3D, p: Vector3, from_y: float, to_y: float, skip: Array[RID]) -> Array:
	var h := _ray(space, Vector3(p.x, from_y, p.z), Vector3(p.x, to_y, p.z), skip)
	if h.is_empty():
		return [-INF, Vector3.UP, null]
	if (h["normal"] as Vector3) == Vector3.ZERO or from_y - (h["position"] as Vector3).y < 0.002:
		return [INF, Vector3.UP, h["collider"]]
	return [(h["position"] as Vector3).y, h["normal"], h["collider"]]


static func _capsule(r: float, tall: float) -> CapsuleShape3D:
	var c := CapsuleShape3D.new()
	c.radius = r
	c.height = tall
	return c


## Passt eine Figur mit den Füßen auf `feet` (4 cm angehoben)?
static func fits(space: PhysicsDirectSpaceState3D, feet: Vector3, skip: Array[RID], r := RADIUS, tall := TALL) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _capsule(r - 0.02, tall)
	q.transform = Transform3D(Basis.IDENTITY, feet + Vector3(0, 0.05 + tall * 0.5, 0))
	q.collision_mask = B.MASK
	q.exclude = skip
	return space.intersect_shape(q, 1).is_empty()


## Kommt eine Kapsel (Füße) geradeaus von `a` nach `b`?
static func _sweep(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3, r: float, tall: float, skip: Array[RID]) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _capsule(r, tall)
	q.transform = Transform3D(Basis.IDENTITY, a + Vector3(0, tall * 0.5, 0))
	q.motion = b - a
	q.collision_mask = B.MASK
	q.exclude = skip
	if not space.intersect_shape(q, 1).is_empty():
		return false
	return space.cast_motion(q)[1] >= 1.0


## Was sich bewegt oder wegrutscht, ist nichts zum Klettern.
static func solid_enough(body: Object) -> bool:
	if body == null or not is_instance_valid(body) or not body is Node3D:
		return false
	var node := body as Node3D
	if node is CharacterBody3D or node.is_in_group("trams") or node.is_in_group("transit_vehicles") or node.is_in_group("twowheelers"):
		return false
	if node is RigidBody3D:
		var rb := node as RigidBody3D
		if rb.linear_velocity.length() > B.SPEED_MAX or rb.angular_velocity.length() > 0.4:
			return false
		return rb.is_in_group("vehicles") or rb.mass >= B.PROP_MASS
	var sp: Variant = node.get("speed")
	if sp is float and absf(sp) > B.SPEED_MAX:
		return false
	var veh: Variant = node.get("veh")
	return not (veh is Object and String(veh.get("kind")) in ["bike", "scooter", "motorbike"])


## Boden hinter dem Hindernis, auf dem man wieder wegkommt (nicht im geschlossenen Hof, nicht im Gleisloch).
static func _good_ground(p: Vector3, feet: Vector3, map: RID) -> bool:
	if WorldDepth.is_below(p) != WorldDepth.is_below(feet) or p.y < WorldDepth.fall_limit(p) + 0.5:
		return false
	if WorldDepth.is_below(feet):
		return p.y > feet.y - 0.6                  # vom Bahnsteig unten klettert niemand ins Gleis
	if not map.is_valid() or not NavPoints.ready_for(map) or not _near_nav(feet, map, 2.5):
		return true                                # ohne Netz (Prüfraum) oder selbst abseits davon (eigener Hof, Laden)
	return _near_nav(p, map, B.NAV_REACH)


static func _near_nav(p: Vector3, map: RID, reach: float) -> bool:
	var c := NavPoints.closest_any(map, p)
	return Vector2(c.x - p.x, c.z - p.z).length() < reach and absf(c.y - p.y) < 1.0


## Ist der Punkt drinnen: ein Dach darüber (8 m) und ringsum Wände? Ein Wartehäuschen oder eine Markise ist an den Seiten offen.
static func _roofed(space: PhysicsDirectSpaceState3D, p: Vector3, skip: Array[RID]) -> bool:
	if _ray(space, p + Vector3(0, 0.3, 0), p + Vector3(0, 8.0, 0), skip).is_empty():
		return false
	var open := 0
	var eye := p + Vector3(0, 1.3, 0)
	for i in 8:
		open += int(_ray(space, eye, eye + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 8.0) * 6.0, skip).is_empty())
	return open < 2


## `feet` Füße, `dir` waagerechte Richtung, `opts`: skip (Array[RID]), speed, air, ground (Höhe des Absprungs), map (Navigationskarte),
## max (höchste Kante), vault_only, r und tall (Maße der Figur).
static func find(space: PhysicsDirectSpaceState3D, feet: Vector3, dir: Vector3, opts := {}) -> Dictionary:
	last_fail = ""
	var skip: Array[RID] = []
	skip.assign(opts.get("skip", []))
	var air := bool(opts.get("air", false))
	var ground := float(opts.get("ground", feet.y))
	var speed := float(opts.get("speed", 0.0))
	var most := float(opts.get("max", B.HIGH_MAX))
	var map: RID = opts.get("map", RID())
	var d := Vector3(dir.x, 0.0, dir.z)
	if d.length() < 0.1:
		return _no("keine Richtung")
	d = d.normalized()
	var lowest := B.MIN_HEIGHT_AIR if air else B.MIN_HEIGHT
	# 1. Das Nächste vor dem Körper: eine schmale Säule von Kniehöhe bis über den Kopf (so entgeht ihr auch keine dünne Stange)
	var q := PhysicsShapeQueryParameters3D.new()
	var col := BoxShape3D.new()
	var y0 := lowest - 0.04
	col.size = Vector3(0.2, 2.02 - y0, 0.04)
	q.shape = col
	q.collision_mask = B.MASK
	q.exclude = skip
	q.transform = Transform3D(Basis.looking_at(d), feet + Vector3(0, (2.02 + y0) * 0.5, 0))
	q.motion = d * (RADIUS + B.REACH + (speed * B.REACH_RUN))
	var cast := space.cast_motion(q)
	if cast[1] >= 1.0 or cast[1] <= 0.0:
		return _no("nichts davor")
	q.transform.origin += q.motion * cast[1] + d * 0.01
	q.motion = Vector3.ZERO
	var rest := space.get_rest_info(q)
	if rest.is_empty():
		return _no("nichts davor")
	var body := instance_from_id(int(rest["collider_id"]))
	if not solid_enough(body):
		return _no("bewegt sich oder zu leicht")
	# 2. Richtung der Vorderseite
	var n := -d
	var hy := clampf((rest["point"] as Vector3).y - 0.015, feet.y + y0, feet.y + 2.0)
	var from := Vector3(feet.x, hy, feet.z)
	var face := _ray(space, from, from + d * 2.6, skip, false)
	if not face.is_empty() and face["collider"] == body:
		var fn: Vector3 = face["normal"]
		fn.y = 0.0
		if fn.length() > 0.45:
			n = fn.normalized()
	if n.dot(-d) < B.FACING:
		return _no("zu schräg")
	var front_d := (Vector3((rest["point"] as Vector3).x, 0, (rest["point"] as Vector3).z) - Vector3(feet.x, 0, feet.z)).dot(d)
	var into := -n
	# 3. Oberseite abtasten, von vorn nach hinten. Decken begrenzen, von wo aus
	var high := feet.y + minf(most, B.HIGH_MAX) + 0.12
	if air:
		high = minf(high, ground + B.AIR_MAX + 0.12)
	var lid := _ray(space, feet + Vector3(0, 1.0, 0), Vector3(feet.x, high, feet.z), skip, false)
	if not lid.is_empty():
		high = (lid["position"] as Vector3).y - 0.03
	var base := feet + d * front_d
	var wall := _ray(space, Vector3(feet.x, high, feet.z), Vector3(base.x, high, base.z) + into * SCAN, skip, false)
	var clear := SCAN if wall.is_empty() else (Vector3(base.x, high, base.z) - (wall["position"] as Vector3)).dot(n) - 0.01
	var tops: Array = []
	var count := int(SCAN / STEP)
	for i in count:
		var s := -0.02 + i * STEP
		tops.append([INF, Vector3.UP, null] if s >= clear else _top(space, base + into * s, high, feet.y - B.DROP_OVER - 0.3, skip))
	var k := -1
	for i in 7:
		var y := float(tops[i][0])
		if y == INF:
			return _no("zu hoch")
		if y - feet.y >= lowest:
			k = i
			break
	if k < 0:
		return _no("keine Kante")
	# steigt es gleich dahinter noch weiter (Tür → Dach), gilt die obere Kante
	var again := true
	while again:
		again = false
		for j in range(k + 1, mini(k + 10, count)):
			if float(tops[j][0]) != INF and float(tops[j][0]) > float(tops[k][0]) + 0.2:
				k = j
				again = true
				break
	var top_y := float(tops[k][0])
	var lo := -0.02 + (k - 1) * STEP
	var hi := lo + STEP
	if k > 0:
		for _i in 4:                              # Kante auf 3 mm genau
			var mid := (lo + hi) * 0.5
			var t := _top(space, base + into * mid, high, feet.y - 1.0, skip)
			if absf(float(t[0]) - top_y) < 0.12:
				hi = mid
				top_y = float(t[0])
			else:
				lo = mid
	var body2: Object = tops[k][2]
	if not solid_enough(body2):
		return _no("bewegt sich oder zu leicht")
	if (tops[k][1] as Vector3).y < B.TOP_FLAT:
		return _no("oben zu schräg")
	var height := top_y - feet.y
	if height > most or (air and top_y - ground > B.AIR_MAX):
		return _no("zu hoch")
	var edge := Vector3(base.x, top_y, base.z) + into * hi
	var depth := 0.0
	var beyond := -INF
	for j in range(k + 1, count):
		beyond = float(tops[j][0])
		if absf(beyond - float(tops[j - 1][0])) > 0.16:
			break
		depth += STEP
	depth = maxf(depth + STEP * 0.5, 0.04)
	var rises := beyond > top_y + 0.3
	var out := {"front": Vector3(base.x, top_y, base.z), "edge": edge, "n": n, "height": height, "depth": depth, "body": body2, "over": false,
		"start": feet, "up": tops[k][1], "dir": d, "stand": Vector3(base.x, feet.y, base.z) + n * (RADIUS + 0.04), "drop": 0.0}
	var tall := float(opts.get("tall", TALL))
	var under_roof := _roofed(space, feet, skip)
	# 4. Drüberschwingen
	var deepest := lerpf(B.VAULT_DEPTH, B.VAULT_DEPTH_RUN, clampf((speed - 4.5) / 2.5, 0.0, 1.0))
	if height <= B.VAULT_MAX and depth <= deepest and not rises:
		var way := d if d.dot(into) > 0.75 else into
		var span := (depth + RADIUS + 0.18) / maxf(way.dot(into), 0.7)
		var at := Vector3(edge.x, feet.y, edge.z) + way * span
		var g := _top(space, at, top_y + 0.3, ground - B.DROP_VAULT, skip)
		var gy := float(g[0])
		if gy == -INF and bool(opts.get("wet", false)) and WorldDepth.over_water(at):      # übers Geländer in den Fluss (Auftrag 67)
			at += way * 0.4                                                                # frei von der Kaikante, dann fällt er
			out["wet"] = true
			g[1] = Vector3.UP
			gy = feet.y
		if gy != INF and gy != -INF and gy < top_y - 0.25 and (g[1] as Vector3).y > 0.7:
			var land := Vector3(at.x, gy, at.z)
			var over := Vector3(0, top_y + 0.07, 0)
			if fits(space, land, skip, RADIUS, tall) and (out.has("wet") or _good_ground(land, feet, map)) and (under_roof or not _roofed(space, land, skip)) \
					and _sweep(space, Vector3(feet.x, 0, feet.z) + over, Vector3(land.x, 0, land.z) + over, 0.26, 1.0, skip):
				out["kind"] = "vault"
				out["land"] = land
				out["way"] = way
				out["drop"] = feet.y - gy
				_hands(space, out, skip)
				return out
			last_fail = "dahinter kein Platz"
	if bool(opts.get("vault_only", false)):
		return _no("nur drüberschwingen")
	# 5. Hinauf: vor der Wand hoch, dann über die Kante
	out["kind"] = "mantle" if height <= B.MANTLE_MAX else "high"
	var above := Vector3.INF
	for more: float in [0.0, 0.1, 0.2, 0.3]:                # unten kann etwas vorstehen (Schweller, Sockel)
		var stand: Vector3 = (out["stand"] as Vector3) + n * more
		var lift := Vector3(stand.x, maxf(feet.y, ground) + 0.06, stand.z)
		var up_to := Vector3(stand.x, top_y + 0.05, stand.z)
		if lift.y >= up_to.y or _sweep(space, lift, up_to, 0.28, 1.2, skip):
			above = up_to
			out["stand"] = stand
			break
	if above == Vector3.INF:
		return _no("kein Platz nach oben")
	var land2 := Vector3.INF
	if depth >= B.STAND_DEPTH:
		for s: float in [clampf(depth * 0.5, 0.18, 0.42), 0.36, 0.55]:
			var p := edge + into * minf(s, depth)
			var ty := float(_top(space, p, top_y + 0.35, top_y - 0.3, skip)[0])
			if ty == INF or ty == -INF:
				continue
			p.y = ty
			if fits(space, p, skip, RADIUS, tall) and _sweep(space, above, p + Vector3(0, 0.06, 0), 0.26, 1.2, skip):
				land2 = p
				break
	if land2 == Vector3.INF and depth <= 0.9 and not rises:
		var at2 := Vector3(edge.x, feet.y, edge.z) + into * (depth + RADIUS + 0.14)
		var g2 := _top(space, at2, top_y + 0.3, ground - B.DROP_OVER, skip)
		var gy2 := float(g2[0])
		if gy2 != INF and gy2 != -INF and top_y - gy2 <= B.DROP_OVER and gy2 < top_y - 0.2:
			var p2 := Vector3(at2.x, gy2, at2.z)
			if fits(space, p2, skip, RADIUS, tall) and _good_ground(p2, feet, map) and _sweep(space, above, Vector3(p2.x, above.y, p2.z), 0.26, 1.2, skip):
				land2 = p2
				out["over"] = true
				out["drop"] = feet.y - gy2
	if land2 == Vector3.INF:
		return _no("oben kein Platz")
	if not under_roof and _roofed(space, land2, skip):
		return _no("unter einem Dach")
	if not bool(out["over"]) and not _good_top(space, land2, edge, into, depth, feet, map, skip):
		return _no("dahinter geht es nicht weiter")
	out["land"] = land2
	out["way"] = into
	if not _hands(space, out, skip):
		return _no("Kante zu schmal für zwei Hände")
	return out


## Wer oben auf einer Mauer steht, springt auf der anderen Seite hinunter: Dort darf kein geschlossener Hof liegen.
static func _good_top(space: PhysicsDirectSpaceState3D, land: Vector3, edge: Vector3, into: Vector3, depth: float, feet: Vector3, map: RID, skip: Array[RID]) -> bool:
	if depth > 1.4 or land.y - feet.y < 0.9:
		return true
	var g := _top(space, edge + into * (depth + 0.5), land.y + 0.3, feet.y - 4.0, skip)
	return float(g[0]) == INF or (float(g[0]) != -INF and _good_ground(Vector3(edge.x, float(g[0]), edge.z) + into * (depth + 0.5), feet, map))


## Wo die Hände liegen: 5 cm hinter der Kante, schulterbreit; auf schmalen Dingen enger. false = kein Platz für zwei.
static func _hands(space: PhysicsDirectSpaceState3D, out: Dictionary, skip: Array[RID]) -> bool:
	var edge: Vector3 = out["edge"]
	var into: Vector3 = -(out["n"] as Vector3)
	var right := into.cross(Vector3.UP)
	var inside := minf(0.055, float(out["depth"]) * 0.5)
	var res: Array = [null, null]
	var body: Object = out["body"]
	var model := CarProfile.model_of(body)
	for i in 2:
		var sx := -1.0 if i == 0 else 1.0
		for w: float in ([0.3, 0.21, 0.1, 0.0] if String(out.get("kind", "")) == "vault" else [0.21, 0.15, 0.09]):
			var t: Array = []
			var p := Vector3.ZERO
			for s: float in [inside, inside + 0.05, inside + 0.1]:
				p = edge + right * sx * w + into * s
				t = _top(space, p, edge.y + 0.25, edge.y - 0.25, skip)
				if float(t[0]) != -INF and float(t[0]) != INF and absf(float(t[0]) - edge.y) < 0.13:
					break
				t = []
			if t.is_empty():
				continue
			p.y = float(t[0])
			if model != "" and body.has_meta(CarProfile.META):
				# auf dem sichtbaren Blech, nicht auf dem groben Kasten
				var local := (body as Node3D).global_transform.affine_inverse() * p
				p.y += clampf(CarProfile.height_at(model, local.z) - local.y, -0.12, 0.12)
			res[i] = {"at": p, "up": t[1]}
			break
	if res[0] == null and res[1] == null:
		res = [{"at": edge + into * inside, "up": out["up"]}, null]
	out["hands"] = res
	return res[0] != null and res[1] != null
