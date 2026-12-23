extends SceneTree
## Prüft den genauen Innenraum von Bahn und Bus (assets/vehicles/transit_innen.glb, docs/bahn.md „Innenraum“) am fertigen Netz gegen
## data/transit_layout.json: Sitzflächen und Lehnen dort, wo Fahrgäste sitzen, Halt in Reichweite der Stehplätze, Türen und Gang frei,
## Hindernisse im Bild vorhanden, nichts schwebt, Budget, Umschalten nach Abstand.
##
##   godot --headless --path godot --script tools/check_transit_inside.gd

const Vehicle := preload("res://scripts/life/transit/transit_vehicle.gd")
const Models := preload("res://scripts/life/transit/transit_models.gd")
const TB := preload("res://scripts/life/transit/transit_balance.gd")

const BUDGET := {"tram_nf_cab": 55000, "tram_nf_mid": 13000, "bus_solo": 49000, "transit_bellows": 1500}
const SEAT_TOP := 0.46                  # Oberkante des Polsters über dem Boden (darauf sitzen die Figuren)
const REACH := 0.95                     # so weit greift jemand im Stehen
const BODY := Vector3(0.30, 1.52, 0.30) # so viel Platz braucht, wer durch den Gang geht (darüber pendeln die Schlaufen)
const AIR := 0.0045                     # näher als das gilt als verbunden

var good := 0
var bad := 0


func _initialize() -> void:
	_run.call_deferred()


func ok(what: String, yes: bool, detail := "") -> void:
	good += int(yes)
	bad += int(not yes)
	print("  %s %s%s" % ["ok  " if yes else "FEHL", what, "  (%s)" % detail if detail != "" else ""])


func _run() -> void:
	for kind in ["tram", "bus"]:
		await _vehicle(kind)
	await _levels()
	print("Innenraum: %d ok, %d Fehler" % [good, bad])
	quit(1 if bad > 0 else 0)


## Ein Netz als feste Fläche in der Physik; Dreieck k des Netzes hat dieselbe Nummer in `face_index`.
func _solid(mesh: ArrayMesh, xf: Transform3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(mesh.get_faces())
	cs.shape = sh
	body.add_child(cs)
	root.add_child(body)
	body.global_transform = xf
	return body


## Dasselbe, aber jedes zusammenhängende Stück eine eigene Form: Der Treffer sagt dann, welches Stück es war (`shape`).
func _solid_pieces(faces: PackedVector3Array, own: PackedInt32Array, xf: Transform3D) -> Dictionary:
	var sets := {}
	for t in own.size():
		var l: Array = sets.get_or_add(own[t], [])
		l.append_array([faces[t * 3], faces[t * 3 + 1], faces[t * 3 + 2]])
	var body := StaticBody3D.new()
	var ids := []
	for o in sets:
		var sh := ConcavePolygonShape3D.new()
		sh.backface_collision = true
		sh.set_faces(PackedVector3Array(sets[o]))
		var cs := CollisionShape3D.new()
		cs.shape = sh
		body.add_child(cs)
		ids.append(o)
	root.add_child(body)
	body.global_transform = xf
	return {"body": body, "ids": ids}


func _ray(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b)
	q.hit_back_faces = true
	return space.intersect_ray(q)


func _box(space: PhysicsDirectSpaceState3D, lo: Vector3, hi: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var b := BoxShape3D.new()
	b.size = hi - lo
	q.shape = b
	q.margin = 0.0
	q.transform.origin = (lo + hi) * 0.5
	return not space.intersect_shape(q, 1).is_empty()


func _vehicle(kind: String) -> void:
	var lay := Models.layout(kind)
	print("== ", kind)
	var bodies := []
	var grips := PackedVector3Array()             # gelbe Ecken in Greifhöhe
	var floor_y: float = lay["floor"]
	for p: Dictionary in lay["parts"]:
		var mesh := Models.inside(p["model"])
		var tris := mesh.get_faces().size() / 3
		ok("%s: eine Fläche, höchstens %d Dreiecke" % [p["model"], BUDGET[p["model"]]], mesh.get_surface_count() == 1 and tris <= BUDGET[p["model"]], str(tris))
		var xf := Transform3D(Basis(Vector3.UP, PI if p["flip"] else 0.0), Vector3(0, 0, float(p["front"]) + float(p["len"]) * 0.5))
		bodies.append(_solid(mesh, xf))
		var arr := mesh.surface_get_arrays(0)
		var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var col: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		for i in pos.size():
			var c := col[i]
			if c.r > 0.5 and c.r > c.b * 3.0 and c.g > c.r * 0.6 and pos[i].y > floor_y + 0.9 and pos[i].y < floor_y + 2.0:
				grips.append(xf * pos[i])
	await physics_frame
	await physics_frame
	var space := root.world_3d.direct_space_state
	# ------------------------------------------------------------------ Sitze
	var worst := 0.0
	var back_bad := 0
	var miss := 0
	for s: Array in lay["seats"]:
		var y0: float = floor_y + float(s[3])
		for o in [Vector2(0, 0), Vector2(0.1, 0.06), Vector2(-0.1, 0.06), Vector2(0, -0.1)]:
			var at := Vector3(float(s[0]) + o.x, y0, float(s[1]) + o.y * float(s[2]))
			var h := _ray(space, at + Vector3(0, 0.80, 0), at)
			if h.is_empty():
				miss += 1
			else:
				worst = maxf(worst, absf(h["position"].y - y0 - SEAT_TOP))
		var from := Vector3(float(s[0]), y0 + 0.80, float(s[1]))
		var b := _ray(space, from, from + Vector3(0, 0, 0.5 * float(s[2])))
		if b.is_empty() or absf(b["position"].z - from.z) < 0.15 or absf(b["position"].z - from.z) > 0.25:
			back_bad += 1
	ok("%d Sitze: Polster auf %.2f m" % [lay["seats"].size(), SEAT_TOP], miss == 0 and worst < 0.02, "größte Abweichung %.1f cm, %d ohne Fläche" % [worst * 100.0, miss])
	ok("Rückenlehnen hinter den Sitzen", back_bad == 0, "%d daneben" % back_bad)
	# ------------------------------------------------------------------ Halt
	var far_stands := []
	for s: Array in lay["stands"]:
		var hand := Vector3(float(s[0]), floor_y + 1.45, float(s[1]))
		var near := 99.0
		for g in grips:
			near = minf(near, hand.distance_to(g))
		if near > REACH:
			far_stands.append("(%.1f, %.1f): %.2f m" % [s[0], s[1], near])
	ok("%d Stehplätze haben eine Stange in Reichweite" % lay["stands"].size(), far_stands.is_empty(), ", ".join(far_stands))
	# ------------------------------------------------------------------ Türen
	var w: float = float(lay["door_w"]) * 0.5
	for d: float in lay["doors"]:
		for side: float in lay["door_sides"]:
			var x0 := side * (float(lay["inner"]) - 0.30)
			var x1 := side * float(lay["hw"])
			var blocked := _box(space, Vector3(minf(x0, x1), floor_y + 0.02, d - w + 0.05), Vector3(maxf(x0, x1), float(lay["door_top"]) - 0.02, d + w - 0.05))
			var sill := _ray(space, Vector3((x0 + x1) * 0.5, floor_y + 0.5, d), Vector3((x0 + x1) * 0.5, floor_y - 0.2, d))
			var frame := _ray(space, Vector3(side * (float(lay["hw"]) - 0.07), floor_y + 1.0, d), Vector3(side * (float(lay["hw"]) - 0.07), floor_y + 1.0, d + w + 0.1))
			ok("Tür bei %.2f %s frei, Schwelle auf Bodenhöhe, Laibung am Rand" % [d, "rechts" if side > 0.0 else "links"], not blocked and not sill.is_empty()
					and absf(sill["position"].y - floor_y) < 0.012 and not frame.is_empty() and absf(frame["position"].z - d - w) < 0.03,
					"%s, Schwelle %+.1f mm" % ["verstellt" if blocked else "frei", (float(sill["position"].y) - floor_y) * 1000.0 if not sill.is_empty() else NAN])
	# ------------------------------------------------------------------ Gang: Wo das Layout frei ist, steht auch im Bild nichts; Hindernisse sind zu sehen
	var solids: Array = lay["solids"]
	var stuck := []
	var cells := 0
	var z := 0.6
	while z < float(lay["len"]) - 0.6:
		var x := -float(lay["inner"]) + 0.30
		while x <= float(lay["inner"]) - 0.30:
			var free := true
			for q: Array in solids:
				if x > float(q[0]) - TB.RIDE_RADIUS and x < float(q[1]) + TB.RIDE_RADIUS and z > float(q[2]) - TB.RIDE_RADIUS and z < float(q[3]) + TB.RIDE_RADIUS:
					free = false
					break
			if free:
				cells += 1
				var lo := Vector3(x - BODY.x * 0.5, floor_y + 0.03, z - BODY.z * 0.5)
				if _box(space, lo, lo + BODY):
					stuck.append(Vector2(x, z))
			x += 0.05
		z += 0.1
	var ghosts := 0
	for q: Array in solids:                       # nur, was wirklich im Fahrzeug liegt
		var lo := Vector3(maxf(float(q[0]), -float(lay["inner"])), floor_y + 0.03, maxf(float(q[2]), 0.3))
		var hi := Vector3(minf(float(q[1]), float(lay["inner"])), floor_y + 1.2, minf(float(q[3]), float(lay["len"]) - 0.3))
		if hi.x > lo.x and hi.z > lo.z and not _box(space, lo, hi):
			ghosts += 1
	var poles := _only_poles(stuck, grips)
	ok("Gang frei, wo das Layout keinen Gegenstand kennt", poles.is_empty(), "%d Stellen geprüft, %d an Haltestangen, daneben: %s" % [cells, stuck.size() - poles.size(), str(poles.slice(0, 6))])
	ok("jedes Hindernis des Layouts ist zu sehen", ghosts == 0, "%d von %d leer" % [ghosts, solids.size()])
	# ------------------------------------------------------------------ Schweben
	for b in bodies:
		(b as Node).queue_free()
	await physics_frame
	var done := {}
	for p: Dictionary in lay["parts"]:
		if not done.has(p["model"]):
			done[p["model"]] = true
			await _floating(space, p["model"])
	await physics_frame


## Stellen, die nicht an einer senkrechten Haltestange liegen (die sind dünn und stehen mit Absicht im Gang; man geht an ihnen vorbei).
func _only_poles(stuck: Array, grips: PackedVector3Array) -> Array:
	var out := []
	for s: Vector2 in stuck:
		var pole := false
		for g in grips:
			if absf(g.x - s.x) < 0.20 and absf(g.z - s.y) < 0.20:
				pole = true
				break
		if not pole:
			out.append(s)
	return out


# ------------------------------------------------------------------------------------------------ nichts schwebt

var _up := PackedInt32Array()


func _find(a: int) -> int:
	while _up[a] != a:
		_up[a] = _up[_up[a]]
		a = _up[a]
	return a


## Zusammenhängende Netze bestimmen und über kurze Strahlen (Kanten und Ecken) verbinden, was sich berührt oder durchdringt.
func _floating(space: PhysicsDirectSpaceState3D, model: String) -> void:
	var f := Models.inside(model).get_faces()
	var ids := {}
	var vert := PackedInt32Array()
	vert.resize(f.size())
	_up = PackedInt32Array()
	for i in f.size():
		var key := Vector3i((f[i] * 20000.0).round())
		if not ids.has(key):
			ids[key] = _up.size()
			_up.append(_up.size())
		vert[i] = ids[key]
	for t in range(0, f.size(), 3):
		_up[_find(vert[t])] = _find(vert[t + 1])
		_up[_find(vert[t + 1])] = _find(vert[t + 2])
	var own := PackedInt32Array()                 # Netz je Dreieck, bevor verbunden wird
	own.resize(f.size() / 3)
	for t in own.size():
		own[t] = _find(vert[t * 3])
	var pieces := {}
	for o in own:
		pieces[o] = int(pieces.get(o, 0)) + 1
	var made := _solid_pieces(f, own, Transform3D.IDENTITY)
	var shapes: Array = made["ids"]
	await physics_frame
	await physics_frame
	var seen := {}
	for t in own.size():
		var a := f[t * 3]
		var b := f[t * 3 + 1]
		var c := f[t * 3 + 2]
		var n := (b - a).cross(c - a).normalized()
		if not n.is_finite() or n == Vector3.ZERO:
			continue
		for e in [[a, b], [b, c], [c, a]]:
			var k := Vector3i(((e[0] + e[1]) * 5000.0).round())
			if seen.has(k):
				continue
			seen[k] = true
			var d: Vector3 = (e[1] - e[0]).normalized() * AIR
			_link(space, e[0] - d, e[1] + d, own[t], shapes)
		for q: Vector3 in [a, (a + b + c) / 3.0, (a + b) * 0.5]:
			_link(space, q + n * AIR, q - n * AIR, own[t], shapes)
	(made["body"] as Node).queue_free()
	var groups := {}
	for o in pieces:
		var g := _find(o)
		groups[g] = int(groups.get(g, 0)) + int(pieces[o])
	var top := 0
	for g in groups:
		top = maxi(top, groups[g])
	var loose := []
	for g in groups:
		if groups[g] != top:
			for t in own.size():
				if _find(own[t]) == g:
					loose.append("%d Dreiecke bei (%.2f, %.2f, %.2f)" % [groups[g], f[t * 3].x, f[t * 3].y, f[t * 3].z])
					break
	ok("%s: nichts schwebt (%d Stücke)" % [model, pieces.size()], loose.is_empty(), "; ".join(loose.slice(0, 12)))


func _link(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3, me: int, ids: Array) -> void:
	var d := (b - a).normalized() * 0.0002
	for i in 12:
		var h := _ray(space, a, b)
		if h.is_empty():
			return
		var other: int = ids[h["shape"]]
		if other != me:
			_up[_find(other)] = _find(me)
		a = h["position"] + d
		if (b - a).dot(d) <= 0.0:
			return


# ------------------------------------------------------------------------------------------------ Stufen

func _levels() -> void:
	print("== Stufen")
	for kind in ["tram", "bus"]:
		var v: Node3D = Vehicle.new()
		root.add_child(v)
		v.build(kind, 3)
		var xfs := []
		for p: Dictionary in v.lay["parts"]:
			xfs.append(Transform3D(Basis.IDENTITY, Vector3(0, 0, float(p["front"]) + float(p["len"]) * 0.5)))
		v.snap(xfs)
		v.front_lit = false                       # ohne Figur am Steuer
		var inside := Vector3(0, 2.0, 2.0)
		v.update_visual(inside, 1.0, false, 0.016)
		var nd: Dictionary = v._nodes[0]
		ok(kind + ": innen steht der genaue Raum, der einfache wirft nur Schatten", v._is_fine(0)
				and (nd["fine"] as MeshInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				and (nd["plain"] as MeshInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				and (nd["solid"] as MeshInstance3D).mesh == Models.part(nd["model"], "Body")["solid"])
		if kind == "tram":
			ok("der hintere Wagenteil bleibt einfach", not v._is_fine(2))
		v.update_visual(Vector3(TB.INNER_RANGE_OUT + 4.0, 2.0, 5.0), 1.0, false, 0.016)
		var whole := (nd["solid"] as MeshInstance3D).mesh
		ok("draußen ab %.0f m ein Netz mit einfachem Innenraum" % TB.INNER_RANGE_OUT, not v._is_fine(0) and not (nd["plain"] as Node3D).visible and v.level == 0
				and whole == Models.whole(nd["model"]) and whole.get_surface_count() == 1)
		v.update_visual(Vector3(TB.NEAR_LOD * 1.5, 2.0, 5.0), 1.0, false, 0.016)
		ok("weit weg nur die grobe Stufe", v.level == 1 and not v._is_fine(0) and (nd["far"] as Node3D).visible and not (nd["solid"] as Node3D).visible)
		v.queue_free()
		await process_frame
