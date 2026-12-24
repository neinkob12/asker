class_name HomeStairs
extends RefCounted
## Gebogene Treppe im Treppenhaus (nach dem Video des Spielers): vor der Haustür geradeaus hoch, eine halbe Drehung nach links um ein offenes
## Auge, außen eine runde Wand, oben zurück zur Hofseite auf ein Podest. Hier entstehen Wände, Wange, Untersicht und Kollision; Stufen, Geländer
## und Kammertür sind Modelle (tools/home_bau.py, dort stehen dieselben Zahlen: beide zusammen ändern, Prüfung `check_home_models`).

const B := preload("res://scripts/home/home_balance.gd")
const Y := HomeBalance.FLOOR_Y
const INNER := 0.45                      # Radius des Auges
const OUTER := 1.80                      # Radius der runden Wand
const LOW := 4                           # Auftritte unten gerade, im Bogen, oben gerade
const BEND := 10
const HIGH := 4
const GOING := 0.27
const RISE := 0.175
const LANDING := 1.73                    # Tiefe des Podests bis zur Hofwand
const MID := Vector2(19.15, -3.23)       # Mitte des Bogens im Haus (x, z)
const STEPS := LOW + BEND + HIGH
const TOP := 6.3                         # Decke über der Treppe
const SKIRT := 1.3                       # Höhe des Ölsockels über Boden bzw. Stufen
const CREAM := Color(0.93, 0.895, 0.80)
const PLASTER := Color(0.92, 0.905, 0.865)


## Punkt (x, z) im Haus nach `u` Auftritten im Abstand `r` von der Mitte des Auges.
static func at(u: float, r: float) -> Vector2:
	if u <= LOW:
		return MID + Vector2(r, (LOW - u) * GOING)
	if u <= LOW + BEND:
		var a := PI * (u - LOW) / BEND
		return MID + Vector2(cos(a), -sin(a)) * r
	return MID + Vector2(-r, (u - LOW - BEND) * GOING)


## Richtung vom Auge weg an dieser Stelle.
static func out_dir(u: float) -> Vector2:
	var a := PI * clampf((u - LOW) / BEND, 0.0, 1.0)
	return Vector2(cos(a), -sin(a))


## Untersicht der Treppe über dem Boden.
static func under(u: float) -> float:
	return minf(u, STEPS) * RISE - 0.14


## Oberkante des Sockels: folgt den Stufen und schwingt weich um, wo der Bogen beginnt und endet.
static func dado(u: float) -> float:
	var sum := 0.0
	for i in 9:
		sum += clampf(u + (i - 4) * 0.8, 0.0, STEPS + 1.0)
	return Y + SKIRT + sum / 9.0 * RISE


## Die Untersicht bekommt ihr Licht vom hellen Flur: Richtung halb nach unten, halb zum Auge.
static func lit(u: float) -> Vector3:
	return (_v(-out_dir(u), 0.0) * 0.6 + Vector3(0, -0.76, 0.3)).normalized()


static func _v(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


## Runde Außenwand von der Nische der Wohnungstür bis zum Podest: [Punkt, Richtung in den Raum, Auftritt]
static func wall_path() -> Array:
	var out: Array = [[Vector2(B.HALL_X1, B.FLAT_DOOR.x - 0.11), Vector2.LEFT, 0.0], [at(0.0, OUTER), Vector2.LEFT, 0.0]]
	for i in range(1, LOW * 2 + 1):
		out.append([at(i * 0.5, OUTER), Vector2.LEFT, i * 0.5])
	for i in range(1, BEND * 2 + 1):
		var u := LOW + i * 0.5
		out.append([at(u, OUTER), -out_dir(u), u])
	return out


static func shell(sh: HomeShell) -> void:
	var P := HomeShell.P
	# Außenwand
	var w := wall_path()
	for i in w.size() - 1:
		var a: Array = w[i]
		var b: Array = w[i + 1]
		sh.quad4([_v(a[0], 0.0), _v(b[0], 0.0), _v(b[0], TOP), _v(a[0], TOP)], [_v(a[1], 0.0), _v(b[1], 0.0), _v(b[1], 0.0), _v(a[1], 0.0)], P.DADO, CREAM,
				[dado(a[2]), dado(b[2])])
	# linke Wand über dem oberen Lauf und dem Podest (darunter gehört sie zum Flur)
	var x0 := B.HALL_X0 + 0.004
	var zs := MID.y + HIGH * GOING
	var t1 := dado(STEPS + 1)
	var n := Vector3.RIGHT
	for i in HIGH:
		var u := float(LOW + BEND + i)
		var za := MID.y + i * GOING
		sh.quad4([Vector3(x0, Y + under(u), za), Vector3(x0, Y + under(u + 1.0), za + GOING), Vector3(x0, TOP, za + GOING), Vector3(x0, TOP, za)], [n, n, n, n], P.DADO, CREAM, [dado(u), dado(u + 1.0)])
	sh.quad4([Vector3(x0, Y + under(STEPS), zs), Vector3(x0, Y + under(STEPS), B.HALL_Z1), Vector3(x0, TOP, B.HALL_Z1), Vector3(x0, TOP, zs)], [n, n, n, n], P.DADO, CREAM, [dado(STEPS), t1])
	# Wange am Auge: weiß, oben gezackt unter den Stufenenden
	for i in STEPS:
		var k := 3 if i >= LOW and i < LOW + BEND else 1
		for j in k:
			var u0 := i + float(j) / k
			var u1 := i + float(j + 1) / k
			var hang := i >= LOW + BEND
			var y1 := Y + (i + 1) * RISE - 0.036
			var d0 := _v(-out_dir(u0), 0.0)
			var d1 := _v(-out_dir(u1), 0.0)
			sh.quad4([_v(at(u0, INNER), Y + under(u0) if hang else 0.0), _v(at(u1, INNER), Y + under(u1) if hang else 0.0), _v(at(u1, INNER), y1), _v(at(u0, INNER), y1)], [d0, d1, d1, d0], P.PLASTER, PLASTER)
	# Untersicht: geschwungene Fläche, dann das Podest
	for i in range(LOW * 2, STEPS * 2):
		var u0 := i * 0.5
		var u1 := u0 + 0.5
		sh.quad4([_v(at(u0, INNER), Y + under(u0)), _v(at(u1, INNER), Y + under(u1)), _v(at(u1, OUTER), Y + under(u1)), _v(at(u0, OUTER), Y + under(u0))], [lit(u0), lit(u1), lit(u1), lit(u0)], P.PLASTER, PLASTER)
	var yu := Y + under(STEPS)
	var dn := lit(STEPS)
	sh.quad4([Vector3(B.HALL_X0, yu, zs), Vector3(MID.x - INNER, yu, zs), Vector3(MID.x - INNER, yu, B.HALL_Z1), Vector3(B.HALL_X0, yu, B.HALL_Z1)], [dn, dn, dn, dn], P.PLASTER, PLASTER)
	var ys := Y + (STEPS + 1) * RISE - 0.036
	var side := MID.x - INNER
	sh.quad4([Vector3(side, yu, zs), Vector3(side, yu, B.HALL_Z1), Vector3(side, ys, B.HALL_Z1), Vector3(side, ys, zs)], [n, n, n, n], P.PLASTER, PLASTER)
	# weiße Verkleidung vor der Kammer
	sh.box(Vector3(B.HALL_X0, 0.0, MID.y - 0.06), Vector3(MID.x - INNER, Y + under(LOW + BEND) + 0.01, MID.y), P.PLASTER, PLASTER)


static func models(m: ShopModels) -> void:
	var mid := Vector3(MID.x, Y, MID.y)
	m.put("bau_treppe", mid)
	m.put("bau_gelaender", mid)
	m.put("bau_kammertuer", Vector3(MID.x - (INNER + OUTER) * 0.5, Y, MID.y))
	# Tür der Nachbarn auf dem Podest (zu)
	var at_door := Vector3(B.HALL_X0, Y + (STEPS + 1) * RISE, B.HALL_Z1 - 0.72)
	m.put("bau_zarge_nachbar", at_door, PI * 0.5)
	m.put("bau_tuer_nachbar", at_door + Vector3(0.012, 0.01, 0.43), PI * 0.5)


## Feste Körper: Stufen, runde Wand, Kammer, Auge und Geländer.
static func solids(fixed: StaticBody3D) -> void:
	for i in STEPS:
		var y0 := Y + (i * RISE - 0.14 if i >= LOW + BEND else -0.1)
		var y1 := Y + (i + 1) * RISE
		if i < LOW or i >= LOW + BEND:
			var a := at(i, INNER)
			var b := at(i + 1, OUTER)
			HomeShell.solid(fixed, Vector3(minf(a.x, b.x), y0, minf(a.y, b.y)), Vector3(maxf(a.x, b.x), y1, maxf(a.y, b.y)))
			continue
		var pts := PackedVector3Array()
		for q: Vector2 in [at(i, INNER), at(i + 1, INNER), at(i, OUTER + 0.03), at(i + 0.5, OUTER + 0.03), at(i + 1, OUTER + 0.03)]:
			pts.append(_v(q, y0))
			pts.append(_v(q, y1))
		var hull := ConvexPolygonShape3D.new()
		hull.points = pts
		var cs := CollisionShape3D.new()
		cs.shape = hull
		fixed.add_child(cs)
	var top := Y + (STEPS + 1) * RISE
	var zs := MID.y + HIGH * GOING
	HomeShell.solid(fixed, Vector3(B.HALL_X0, Y + under(STEPS), zs), Vector3(MID.x - INNER, top, B.HALL_Z1))
	HomeShell.solid(fixed, Vector3(MID.x - INNER - 0.06, top, zs), Vector3(MID.x - INNER, top + 0.95, B.HALL_Z1))
	HomeShell.solid(fixed, Vector3(MID.x - INNER - 0.05, 0.0, MID.y - INNER), Vector3(MID.x + INNER + 0.05, top + 0.9, MID.y))      # Auge im Bogen
	HomeShell.solid(fixed, Vector3(MID.x + INNER, 0.0, MID.y), Vector3(MID.x + INNER + 0.05, Y + LOW * RISE + 1.0, MID.y + LOW * GOING))      # Geländer unten
	HomeShell.solid(fixed, Vector3(MID.x - INNER - 0.05, Y + under(LOW + BEND) + 0.1, MID.y), Vector3(MID.x - INNER, top + 0.9, zs))      # und oben
	HomeShell.solid(fixed, Vector3(B.HALL_X0, 0.0, MID.y - 0.06), Vector3(MID.x - INNER, Y + under(LOW + BEND), MID.y))
	var w := wall_path()
	for i in w.size() - 1:
		var a: Vector2 = w[i][0]
		var b: Vector2 = w[i + 1][0]
		var d := b - a
		if d.length() < 0.01:
			continue
		var back := -((w[i][1] as Vector2) + (w[i + 1][1] as Vector2)).normalized()
		var x_axis := _v(d.normalized(), 0.0)
		var z_axis := x_axis.cross(Vector3.UP)
		var side := 1.0 if z_axis.dot(_v(back, 0.0)) > 0.0 else -1.0
		HomeShell.solid(fixed, Vector3(-0.02, 0.0, 0.0), Vector3(d.length() + 0.02, TOP, side * 0.2), Transform3D(Basis(x_axis, Vector3.UP, z_axis), _v(a, 0.0)))
