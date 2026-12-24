class_name WalkBlocks
extends RefCounted
## Was Leuten zu Fuß im Weg steht (Auftrag 63): ein Raster aus Strecken mit Radius (Tonne = Punkt, Container oder Fahrrad = Strecke). `Pedestrian`
## fragt vor jedem Schritt `steer`: Liegt etwas auf den nächsten anderthalb Metern, geht die Figur auf der freien Seite daran vorbei.
## Das Netz der Wege bleibt, wie es ist. Zwei Lagen: Festes und Kleinleben (`put`/`drop` je Besitzer) und Bewegtes (`set_moving`, alle 0,2 s neu).
## Keine Autoloads und keine fremden Klassen: Passanten laufen auch in Prüfskripten.

const CELL := 4.0
const LOOK := 1.5                        # so weit voraus wird geschaut (m)
const BODY := 0.3                        # halbe Breite einer Figur plus etwas Luft
const REACH := LOOK + BODY + 0.1         # so weit um ein Ding herum gehört eine Zelle zu ihm
const TURNS: Array[float] = [0.3, 0.6, 0.9, 1.2, 1.5, 1.9, 2.3, 2.7]
const SIDE_HOLD := 900                   # ms: so lange bleibt eine Figur bei ihrer Seite
const STUCK_TIME := 500                  # ms ohne Fortschritt (auf dieser Seite steht eine Wand): dann andersherum …
const STUCK_STEP := 0.25                 # … gemessen an so vielen Metern
const WALLS := 1 | 4                     # Hauswände und parkende Autos: Sie stehen nicht im Raster, bei der Wahl der Seite fragt ein Strahl danach
const WALL_Y := 0.6
const CORNER := 0.04                      # so weit (m) darf eine Ecke über den Umriss ragen
const STAY_LOOK := 1.0                   # so weit voraus bleibt der Bogen auf dem Gehweg und aus dem Gleis (m)
const WATCH_TIME := 1800                 # ms …
const ORBIT_TIME := 4000                 # ms
const WATCH_STEP := 1.6                  # … auf so wenigen Metern: hängt fest
const FLIP_HOLD := 3000                  # ms: so lange gilt die andere Seite mindestens

static var enabled := true
static var _fixed := {}                  # Vector2i -> Array[PackedFloat32Array [ax, az, bx, bz, r]]
static var _moving := {}
static var _owners := {}                 # Besitzer -> Array[[Zelle, Eintrag]]


static func clear() -> void:
	_fixed.clear()
	_moving.clear()
	_owners.clear()


## Eine Hülle (Quader im Raum des Dings) als Strecke mit Radius.
static func from_box(xf: Transform3D, box: AABB, shrink := Vector3.ONE) -> PackedFloat32Array:
	var c := xf * box.get_center()
	var ax := xf.basis.x * (box.size.x * 0.5 * shrink.x)
	var az := xf.basis.z * (box.size.z * 0.5 * shrink.z)
	var ay := xf.basis.y * (box.size.y * 0.5 * shrink.y)
	# die zwei längsten Achsen am Boden (ein umgefallenes Ding liegt auf seiner Höhe)
	var ax2: Array[Vector2] = [Vector2(ax.x, ax.z), Vector2(az.x, az.z), Vector2(ay.x, ay.z)]
	ax2.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.length_squared() > q.length_squared())
	var r := maxf(ax2[1].length(), 0.05)
	var half := maxf(ax2[0].length() - r, 0.0)
	# Die Ecken eines Kastens stehen über die runde Hülle hinaus: halb länger, halb dicker, bis keine mehr als `CORNER` herausragt
	var l := ax2[0].length()
	half = minf(half + r * 0.3, l)
	r = maxf(r, Vector2(l - half, r).length() - CORNER)
	var d := ax2[0].normalized() * half
	return PackedFloat32Array([c.x - d.x, c.z - d.y, c.x + d.x, c.z + d.y, r])


static func _spread(grid: Dictionary, e: PackedFloat32Array, note: Array) -> void:
	var m := REACH + e[4]
	for x in range(floori((minf(e[0], e[2]) - m) / CELL), floori((maxf(e[0], e[2]) + m) / CELL) + 1):
		for z in range(floori((minf(e[1], e[3]) - m) / CELL), floori((maxf(e[1], e[3]) + m) / CELL) + 1):
			var k := Vector2i(x, z)
			if not grid.has(k):
				grid[k] = []
			(grid[k] as Array).append(e)
			note.append([k, e])


## Feste Dinge eines Besitzers (die Welt, eine Zelle des Kleinlebens); ersetzt, was er vorher hatte.
static func put(owner: Variant, list: Array) -> void:
	drop(owner)
	var note: Array = []
	for e: PackedFloat32Array in list:
		_spread(_fixed, e, note)
	_owners[owner] = note


static func drop(owner: Variant) -> void:
	for n in _owners.get(owner, []):
		var list: Array = _fixed.get(n[0], [])
		for i in range(list.size() - 1, -1, -1):
			if is_same(list[i], n[1]) or list[i] == n[1]:
				list.remove_at(i)
				break
	_owners.erase(owner)


static func set_moving(list: Array) -> void:
	_moving.clear()
	var note: Array = []
	for e: PackedFloat32Array in list:
		_spread(_moving, e, note)


## Kürzester Abstand der Strecke p→q zur Strecke des Dings (waagerecht), ohne dessen Radius.
static func _gap(p: Vector2, q: Vector2, e: PackedFloat32Array) -> float:
	var a := Vector2(e[0], e[1])
	var b := Vector2(e[2], e[3])
	if a.is_equal_approx(b):
		return Geometry2D.get_closest_point_to_segment(a, p, q).distance_to(a)
	var c := Geometry2D.get_closest_points_between_segments(p, q, a, b)
	return c[0].distance_to(c[1])


## Die Richtung, in die `who` gehen soll, um nach `dir` (waagerecht, Länge 1) zu kommen. `goal`: der nächste Wegpunkt; was ihn selbst
## umgibt (und zwar das Ziel des ganzen Wegs), ist kein Hindernis (sich setzen, eine Tonne durchsuchen, ins Auto steigen).
static func steer(who: Node3D, dir: Vector3, goal: Vector3) -> Vector3:
	if not enabled or dir == Vector3.ZERO:
		return dir
	if not dir.is_finite() or not goal.is_finite() or not who.global_position.is_finite():
		return Vector3.ZERO                    # ungültige Zahlen (ein Körper ist aus der Physik geflogen): Damit fände `_walled` nie ein Ende
	if who.has_meta("detour"):                # hing fest und hat einen Umweg bekommen (`WalkDetour`)
		var round_ := WalkDetour.follow(who)
		if round_ != Vector3.ZERO:
			return round_
	var pos := who.global_position
	var k := Vector2i(floori(pos.x / CELL), floori(pos.z / CELL))
	var a: Array = _fixed.get(k, [])
	var b: Array = _moving.get(k, [])
	if a.is_empty() and b.is_empty():
		return dir
	if pos.y < -2.0 or pos.y > 3.0:
		return dir                          # U-Bahn oder oben im Haus
	var p := Vector2(pos.x, pos.z)
	var d := Vector2(dir.x, dir.z)
	var g := Vector2(goal.x, goal.z)
	var reach := minf(LOOK, p.distance_to(g))
	var end := WalkDetour.target_of(who, goal)      # Wegpunkte des Netzes liegen auch mitten in einem Aufsteller: Ausgenommen ist nur, was das wirkliche Ziel umgibt
	var e2 := Vector2(end.x, end.z)
	var near: Array = []
	var out := Vector2.ZERO                 # steckt schon in etwas: zuerst hinaus
	for list: Array in [a, b]:
		for e: PackedFloat32Array in list:
			var hit := e[4] + BODY
			var now := _gap(p, p, e)
			if now > hit + LOOK or _gap(e2, e2, e) < hit - 0.05:
				continue
			if now < hit - 0.06:
				var at := Geometry2D.get_closest_point_to_segment(p, Vector2(e[0], e[1]), Vector2(e[2], e[3]))
				var off := p - at
				out += off.normalized() if off.length() > 0.01 else Vector2(-d.y, d.x)
			near.append([e, minf(hit, now - 0.002)])
	if near.is_empty():
		return dir
	if WalkDetour.active != null:
		if p.distance_to(g) < 7.0 and g.distance_to(e2) > 0.5 and _covered(g):
			WalkDetour.active.ask(who, dir, goal)      # der nächste Wegpunkt steckt im Hindernis: Dort kommt er nie an, er liefe im Kreis darum
		_watch(who, p, dir, goal, e2)
	if _free(p, d, reach, near):
		return dir if out == Vector2.ZERO else _flat((d + out * 0.8).normalized())
	var now_ms := floori(Engine.get_physics_frames() * 1000.0 / Engine.physics_ticks_per_second)      # Spielzeit, nicht Wanduhr
	var side: int = who.get_meta("walk_side", 0)
	if side != 0 and now_ms > int(who.get_meta("walk_side_until", 0)):
		side = 0
		who.remove_meta("walk_from")
	if side != 0:
		var from: Vector3 = who.get_meta("walk_from", Vector3.INF)
		if from == Vector3.INF or from.distance_to(pos) > STUCK_STEP:
			who.set_meta("walk_from", pos)
			who.set_meta("walk_from_at", maxi(int(who.get_meta("walk_from_at", 0)), now_ms))      # nach dem Umkehren zählt es erst später wieder
		elif now_ms - int(who.get_meta("walk_from_at", 0)) > STUCK_TIME:
			side = -side
			who.set_meta("walk_from_at", now_ms + FLIP_HOLD)
			who.set_meta("walk_side_until", now_ms + FLIP_HOLD)
			who.set_meta("walk_side", side)
	# Der Bogen führt niemanden vor die Bahn: Ins Gleis geht nur, wer dort schon ist oder ohnehin hinüber will. Ebenso bleibt er auf dem
	# Gehweg, solange dort Platz ist; erst wenn nicht, geht es kurz über die Kante
	var guard := Crossings.active
	if guard != null and (guard.in_clearance(pos) or guard.in_clearance(pos + dir * LOOK)):
		guard = null
	var walk := NavPoints.on_walk(pos) and NavPoints.on_walk(pos + dir * STAY_LOOK)
	var sides: Array[int] = [side]
	if side == 0:
		# zwischen Ding und Hauswand liefe sie in eine Ecke: Ist nur eine Seite offen, nimmt sie die
		sides = [1, -1]
		var shut := [_walled(who, p, d, 1, near, guard, walk), _walled(who, p, d, -1, near, guard, walk)]
		if shut[0] != shut[1]:
			sides.remove_at(0 if shut[0] else 1)
	var best := Vector2.ZERO
	for stay: bool in ([true, false] if walk else [false]):
		for t in TURNS:
			for s: int in sides:
				var v := d.rotated(t * s)
				if _free(p, v, LOOK, near) and _allowed(pos + _flat(v) * STAY_LOOK, guard, stay):
					best = v
					# beide Seiten frei: die behalten, auf der die Figur schon geht
					who.set_meta("walk_side", s)
					who.set_meta("walk_side_until", maxi(int(who.get_meta("walk_side_until", 0)), now_ms + SIDE_HOLD))
					break
			if best != Vector2.ZERO:
				break
		if best != Vector2.ZERO:
			break
	if best == Vector2.ZERO and side != 0:
		who.set_meta("walk_side", -side)         # auf dieser Seite ist alles zu
	if best == Vector2.ZERO:
		best = out.normalized() if out != Vector2.ZERO else d      # ringsum zu: lieber hindurch als für immer stehen
	elif out != Vector2.ZERO:
		best = (best + out * 0.8).normalized()
	return _flat(best)


## Wer neben einem Hindernis `WATCH_TIME` lang kaum vom Fleck kommt (auch wer hin und her läuft) oder seinem Ziel `ORBIT_TIME` lang nicht näher (er läuft
## im Kreis um einen Wegpunkt, an den er nicht herankommt), bekommt einen Umweg gerechnet
static func _watch(who: Node3D, p: Vector2, dir: Vector3, goal: Vector3, end: Vector2) -> void:
	var t := WalkDetour.now()
	var seen: int = who.get_meta("watch_t", -10000)
	if t - int(who.get_meta("watch_last", -10000)) > 400 or (who.get_meta("watch_p", Vector2.INF) as Vector2).distance_to(p) > WATCH_STEP:
		seen = t
		who.set_meta("watch_t", t)
		who.set_meta("watch_p", p)
	who.set_meta("watch_last", t)
	var best: Array = who.get_meta("watch_best", [Vector2.INF, INF, t])      # [Ziel, bester Abstand, seit wann]
	var d := p.distance_to(end)
	if best[0] != end or d < float(best[1]) - 0.5 or t - int(best[2]) > ORBIT_TIME * 3:
		who.set_meta("watch_best", [end, d, t])
	elif t - int(best[2]) > ORBIT_TIME:
		best[2] = t
		WalkDetour.active.ask(who, dir, goal)
	if t - seen > WATCH_TIME:
		who.set_meta("watch_t", t)
		WalkDetour.active.ask(who, dir, goal)


## Steckt dieser Punkt in einem Hindernis?
static func _covered(g: Vector2) -> bool:
	var k := Vector2i(floori(g.x / CELL), floori(g.y / CELL))
	for grid: Dictionary in [_fixed, _moving]:
		for e: PackedFloat32Array in grid.get(k, []):
			if _gap(g, g, e) < e[4] + BODY * 0.8:
				return true
	return false


## Alles, was in diesem Rechteck wirklich steht, ohne die Riegel aus `FrontBlocks` (für `WalkDetour`)
static func within(from: Vector2, to: Vector2) -> Array:
	var out: Array = []
	for grid: Dictionary in [_fixed, _moving]:
		var seen := {}
		for x in range(floori(from.x / CELL), floori(to.x / CELL) + 1):
			for z in range(floori(from.y / CELL), floori(to.y / CELL) + 1):
				for e: PackedFloat32Array in grid.get(Vector2i(x, z), []):
					if e.size() < 6 and not seen.has(e):
						seen[e] = true
						out.append(e)
	return out


## Versperrt auf dieser Seite eine Wand, ein parkendes Auto, das Gleis oder die Bordsteinkante den Bogen um das, was im Weg steht? Gerechnet wird, wie weit man zur Seite muss (steht
## daneben gleich das Nächste, entsprechend weiter), gefragt mit zwei Strahlen: dorthin und daran entlang. Nur bei der Wahl der Seite, nicht in jedem Bild.
static func _walled(who: Node3D, p: Vector2, d: Vector2, side: int, near: Array, guard: Crossings, walk: bool) -> bool:
	if not who.is_inside_tree():
		return false
	var s := d.rotated(PI * 0.5 * side)
	var off := 0.0
	var from := LOOK
	var to := 0.0
	var grew := true
	var rounds := near.size() + 1             # jedes Ding schiebt den Bogen höchstens einmal weiter
	while grew and rounds > 0:
		rounds -= 1
		grew = false
		for n: Array in near:
			var e: PackedFloat32Array = n[0]
			var a := Vector2(e[0], e[1]) - p
			var b := Vector2(e[2], e[3]) - p
			var r := e[4] + BODY
			if maxf(a.dot(d), b.dot(d)) + r < 0.0 or minf(a.dot(s), b.dot(s)) - r > off or maxf(a.dot(s), b.dot(s)) + r <= off + 0.01:
				continue
			off = maxf(a.dot(s), b.dot(s)) + r
			from = minf(from, maxf(minf(a.dot(d), b.dot(d)) - r, 0.0))
			to = maxf(to, maxf(a.dot(d), b.dot(d)) + r)      # bis er ganz daran vorbei ist: Auch gleich dahinter darf keine Wand stehen
			grew = true
	off += BODY                              # auch die Schulter auf der anderen Seite braucht Platz
	var space := who.get_world_3d().direct_space_state
	var up := Vector3(0, who.global_position.y + WALL_Y, 0)
	var path: Array[Vector2] = [p, p + d * from + s * off, p + d * maxf(to, from) + s * off]
	for i in 2:
		if not _allowed(_flat(path[i + 1]) + up, guard, walk):
			return true
		if not path[i].is_equal_approx(path[i + 1]) and not space.intersect_ray(PhysicsRayQueryParameters3D.create(_flat(path[i]) + up, _flat(path[i + 1]) + up, WALLS)).is_empty():
			return true
	return false


## Darf der Bogen durch diesen Punkt? `guard`: nicht ins Gleis, `walk`: nicht vom Gehweg herunter.
static func _allowed(q: Vector3, guard: Crossings, walk: bool) -> bool:
	return (guard == null or not guard.in_clearance(q)) and (not walk or NavPoints.on_walk(q))


static func _flat(v: Vector2) -> Vector3:
	return Vector3(v.x, 0.0, v.y)


static func _free(p: Vector2, d: Vector2, reach: float, near: Array) -> bool:
	var q := p + d * reach
	for n in near:
		if _gap(p, q, n[0]) < n[1]:
			return false
	return true
