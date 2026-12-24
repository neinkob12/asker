extends SceneTree
## Prüft die neuen Hausfassaden (Auftrag 61, docs/haeuser.md):
##   godot --headless --path godot --script res://tools/check_facades.gd
## 1. Jedes Bauteil sitzt an einem Haus (Strahl von draußen, bei Dachteilen von oben). 2. Fensterteile sitzen genau um die Öffnung, die der
## Shader aus der Wandtafel rechnet. 3. Nichts reicht in Ladenfronten. 4. Haustüren sind frei. 5. Auf Kopfhöhe ragt nichts in den Gehweg.
## 6. Balkone und Erker halten Abstand zu Laternen, Masten und Bäumen. 7. Umschalten alt/neu zeigt immer genau eine Fassung.
## 8. Sichtweiten liegen im Streaming-Radius, und die Welt baut mit beiden Fassungen.

const LAYER := 1 << 20
const ROOF := ["g_", "kamin", "antenne", "dachfenster", "lichtkuppel", "dachluke", "dachrohr", "solar"]
const ON_ROOF := ["dachfenster", "lichtkuppel", "dachluke", "dachrohr", "solar"]      # liegen genau auf der Dachfläche
const HEAD_LOW := 0.45                    # Kopfhöhe: dazwischen darf nichts weiter vorstehen als HEAD_OUT
const HEAD_HIGH := 2.5
const HEAD_OUT := 0.36
const FASCIA := 3.7
const NEAR_POST := {"b_": 0.25}

var ok := 0
var bad := 0
var _seen := {}


func _t(cond: bool, what: String, detail: String = "") -> void:
	if cond:
		ok += 1
		return
	bad += 1
	_seen[what] = int(_seen.get(what, 0)) + 1
	if int(_seen[what]) <= (1000 if "--alle" in OS.get_cmdline_user_args() else 4):
		print("FEHLER  %s  %s" % [what, detail])


func _starts(part: String, list: Array) -> bool:
	return list.any(func(p: String) -> bool: return part.begins_with(p))


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "none"}
	root.add_child(main)
	await process_frame
	await process_frame
	var w: Node3D = main.world
	var fas: Node3D = w.get_node("Fassaden")
	_t(fas.on, "neue Fassaden sind an")
	var info: Dictionary = fas.info
	var parts: Array = fas.read_parts()
	_t(parts.size() == int(info["anzahl"]) and parts.size() > 1000, "Bauteile gelesen", str(parts.size()))
	var kit := (load("res://assets/world/fassade_kit.glb") as PackedScene).instantiate()
	var boxes := {}
	for c in kit.get_children():
		boxes[String(c.name)] = (c as MeshInstance3D).mesh.get_aabb()

	# Körper aus den gezeichneten Netzen: Wände (mit Zuordnung Dreieck -> Tafelzeile) und alles
	var faces := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var body := StaticBody3D.new()
	body.collision_layer = LAYER
	var all := StaticBody3D.new()
	all.collision_layer = LAYER << 1
	for mi: MeshInstance3D in (fas.get_node("Neu") as Node3D).find_children("b_*_*", "MeshInstance3D", false, false):
		if not mi.visible:
			continue
		var whole := CollisionShape3D.new()
		whole.shape = mi.mesh.create_trimesh_shape()
		whole.transform = mi.transform
		all.add_child(whole)
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(s) != fas.material("fassade"):
				continue
			var a := mi.mesh.surface_get_arrays(s)
			for i: int in a[Mesh.ARRAY_INDEX]:
				faces.append(mi.transform * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)[i])
				uvs.append((a[Mesh.ARRAY_TEX_UV] as PackedVector2Array)[i])
				uv2s.append((a[Mesh.ARRAY_TEX_UV2] as PackedVector2Array)[i])
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	root.add_child(body)
	root.add_child(all)
	await physics_frame
	await physics_frame
	var space := root.world_3d.direct_space_state
	var raw := FileAccess.get_file_as_bytes("res://data/fassaden.bin")
	var walls := raw.decode_u32(0)
	var tab := raw.slice(8, 8 + walls * 128).to_float32_array()
	for i in uv2s.size():
		if absf(uv2s[i].x - roundf(uv2s[i].x)) > 0.2 or absf(uv2s[i].y - roundf(uv2s[i].y)) > 0.2 or _row(uv2s[i]) >= walls:
			_t(false, "Tafelzeile einer Wand lesbar", str(uv2s[i]))
			break

	# Hindernisse und Läden
	var posts: Array = []
	for e: Dictionary in w.placement["props"]:
		if e["model"] in ["lantern", "mast", "signal"]:
			posts.append(Vector2(e["x"], -float(e["y"])))
	for e: Dictionary in w.placement["trees"]:
		posts.append(Vector2(e["x"], -float(e["y"])))
	var shops: Array = []
	var sf: Node = w.get_node_or_null("ShopFronts")
	if sf != null:
		for it: Dictionary in sf.items:
			shops.append([Vector2(it["x"], it["z"]), float(it["yaw"]), float(it["w"]) * 0.5])
	_t(shops.size() > 100, "Ladenfronten bekannt", str(shops.size()))

	var doors: Array = []
	var fitted := 0
	for it: Dictionary in parts:
		var part: String = it["name"]
		var xf: Transform3D = it["xf"]
		var at := xf.origin
		var n := xf.basis.z.normalized()
		var tag := "%s %s" % [part, at.snapped(Vector3(0.1, 0.1, 0.1))]
		var box: AABB = xf * (boxes[part] as AABB)
		if _starts(part, ["t_"]):
			doors.append([at, n, xf])
		# 1 Haus dahinter
		if _starts(part, ROOF):
			var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 7.0 - n * 0.4, at + Vector3.DOWN * 5.0 - n * 0.4, LAYER << 1)
			_t(not space.intersect_ray(q).is_empty(), "Dachteil steht auf einem Dach", tag)
			if _starts(part, ON_ROOF):
				var flat := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.8, at + Vector3.DOWN * 0.8, LAYER << 1)
				var on := space.intersect_ray(flat)
				_t(not on.is_empty() and absf((on["position"] as Vector3).y - at.y) < 0.12, "Dachteil liegt auf der Dachfläche", "%s %s" % [tag, on.get("position", "nichts")])
		elif part != "franz" and part != "blumen_balkon" and not part.begins_with("sat"):
			var up := 0.15 if not part.begins_with("rohr_kopf") else 0.3
			var mid := at + xf.basis.x * (boxes[part] as AABB).get_center().x if part.begins_with("quader") else at      # Eckquader hängen an der Kante
			var q := PhysicsRayQueryParameters3D.create(mid + n * 1.0 + Vector3.UP * up, mid - n * 0.25 + Vector3.UP * up, LAYER)
			q.hit_back_faces = false
			var hit := space.intersect_ray(q)
			if part in ["erkerkonsole", "b_eisen", "b_stein", "b_beton", "b_konsole"]:
				q.from = at + n * 0.3 + Vector3.DOWN * 0.2
				q.to = at - n * 0.4 + Vector3.DOWN * 0.2
				hit = space.intersect_ray(q)
			_t(not hit.is_empty(), "Teil sitzt an einer Wand", tag)
			if not hit.is_empty():
				_t((hit["normal"] as Vector3).dot(n) > 0.9, "Teil schaut wie die Wand", tag)
				# 2 Öffnung der Wandtafel an derselben Stelle
				if part.begins_with("f_") and part != "f_bank":
					var o := _opening(tab, faces, uvs, uv2s, _face_at(faces, hit["position"]), at)
					_t(o.size() == 3 and absf(o[0]) < 0.012 and absf(o[1]) < 0.012, "Rahmung sitzt um die Öffnung", "%s %s Zeile %d, Wand %.2f m vor dem Teil" % [tag, o, _row(uv2s[maxi(_face_at(faces, hit["position"]), 0) * 3]), ((hit["position"] as Vector3) - at).dot(n)])
					if o.size() == 3:
						_t(absf(o[2] - 0.6 * xf.basis.x.length()) < 0.02, "Rahmung so breit wie die Öffnung", "%s %s" % [tag, o])
						fitted += 1
		# 5 Kopfhöhe
		if box.position.y < HEAD_HIGH and box.end.y > HEAD_LOW and not part.begins_with("t_"):
			var out := (boxes[part] as AABB).end.z
			_t(out <= HEAD_OUT, "auf Kopfhöhe frei", "%s ragt %.2f m vor" % [tag, out])
		# 3 Läden
		if box.position.y < FASCIA - 0.02:
			for sh: Array in shops:
				var d := Vector2(at.x, at.z) - (sh[0] as Vector2)
				if d.length_squared() > 400.0:
					continue
				var along := d.dot(Vector2(cos(sh[1]), -sin(sh[1])))
				var off := d.dot(Vector2(sin(sh[1]), cos(sh[1])))
				var half := (boxes[part] as AABB).size.x * xf.basis.x.length() * 0.5
				if absf(off) < 0.5 and n.dot(Vector3(sin(sh[1]), 0.0, cos(sh[1]))) > 0.9:
					_t(absf(along) + half < float(sh[2]) * 0.0 + 0.001 or absf(along) - half > float(sh[2]) - 0.12, "nichts vor einer Ladenfront", "%s, Laden %s" % [tag, sh[0]])
		# 6 Laternen und Bäume
		if part.begins_with("b_"):
			for p: Vector2 in posts:
				if p.distance_squared_to(Vector2(at.x, at.z)) < 16.0:
					_t(not box.grow(0.25).has_point(Vector3(p.x, box.get_center().y, p.y)), "Balkon frei von Laternen und Bäumen", tag)

	# 4 Haustüren: davor und in der Öffnung steht kein anderes Teil
	var by_cell := {}
	for it: Dictionary in parts:
		var o: Vector3 = (it["xf"] as Transform3D).origin
		(by_cell.get_or_add(Vector2i(floori(o.x / 8.0), floori(o.z / 8.0)), []) as Array).append(it)
	for d: Array in doors:
		var inv: Transform3D = (d[2] as Transform3D).affine_inverse()
		var near: Array = []
		for i in range(-1, 2):
			for j in range(-1, 2):
				near.append_array(by_cell.get(Vector2i(floori((d[0] as Vector3).x / 8.0) + i, floori((d[0] as Vector3).z / 8.0) + j), []))
		for it: Dictionary in near:
			if String(it["name"]).begins_with("t_") or (it["xf"] as Transform3D).origin.distance_squared_to(d[0]) > 36.0:
				continue
			var b: AABB = inv * ((it["xf"] as Transform3D) * (boxes[it["name"]] as AABB))
			_t(not b.intersects(AABB(Vector3(-0.55, 0.2, -0.1), Vector3(1.1, 2.1, 1.1))), "Haustür frei", "%s vor %s" % [it["name"], d[0]])
	print("  %d Bauteile, %d Rahmungen an ihrer Öffnung, %d Haustüren, %d Wände" % [parts.size(), fitted, doors.size(), walls])
	_t(fitted > 300 and doors.size() > 10, "genug geprüft")

	# 7 Umschalten
	for v: bool in [false, true, false, true]:
		fas.switch(v)
		await process_frame
		_t(fas.get_node("Neu").visible == v and fas.get_node("Alt").visible != v, "eine Fassung sichtbar")
		for mi: Node in fas.get_node("Neu").get_children():
			if mi is MeshInstance3D and String(mi.name).begins_with("b_"):
				_t((mi as MeshInstance3D).visible == v and (w.get_node("Buildings").get_node(NodePath(mi.name)) as Node3D).visible != v, "Kachel nur einmal sichtbar", mi.name)
	# 8 Sichtweiten
	for r: float in [fas.RANGE_BIG, fas.RANGE_MID, fas.RANGE_SMALL]:
		_t(r + 10.0 < 149.0, "Sichtweite im Streaming-Radius")
	print("check_facades: %d ok, %d Fehler %s" % [ok, bad, _seen if bad > 0 else ""])
	kit.free()
	quit(1 if bad > 0 else 0)


## Dreieck, auf dem der Punkt liegt (die Physik nennt es nicht).
var _grid := {}                           # Feld von 16 m -> Nummern der Flächen


func _face_at(faces: PackedVector3Array, p: Vector3) -> int:
	if _grid.is_empty():
		for f in floori(faces.size() / 3.0):
			var box := AABB(faces[f * 3], Vector3.ZERO).expand(faces[f * 3 + 1]).expand(faces[f * 3 + 2]).grow(0.05)
			for i in range(floori(box.position.x / 16.0), floori(box.end.x / 16.0) + 1):
				for j in range(floori(box.position.z / 16.0), floori(box.end.z / 16.0) + 1):
					(_grid.get_or_add(Vector2i(i, j), []) as Array).append(f)
	for f: int in _grid.get(Vector2i(floori(p.x / 16.0), floori(p.z / 16.0)), []):
		var a := faces[f * 3]
		var e1 := faces[f * 3 + 1] - a
		var e2 := faces[f * 3 + 2] - a
		var nn := e1.cross(e2)
		if absf((p - a).dot(nn.normalized())) > 0.01:
			continue
		var s := (p - a).cross(e2).dot(nn) / nn.length_squared()
		var t := e1.cross(p - a).dot(nn) / nn.length_squared()
		if s >= -0.001 and t >= -0.001 and s + t <= 1.002:
			return f
	return -1


## Zeile der Wandtafel, wie im Shader
func _row(uv2: Vector2) -> int:
	return int(roundf(uv2.x)) + 128 * (int(roundf(absf(uv2.y))) - 1)


## Abstand des Teils von der Öffnung nach der Wandtafel: [quer, hoch, halbe Breite]. Rechnet wie shaders/fassade.gdshader.
func _opening(tab: PackedFloat32Array, faces: PackedVector3Array, uvs: PackedVector2Array, uv2s: PackedVector2Array, face: int, at: Vector3) -> Array:
	if face < 0:
		return []
	var i := face * 3
	var a := faces[i]
	var e1 := faces[i + 1] - a
	var e2 := faces[i + 2] - a
	var p := at + Vector3.UP * 0.15
	var nn := e1.cross(e2)
	p -= nn.normalized() * (p - a).dot(nn.normalized())
	var area := nn.length_squared()
	var s := (p - a).cross(e2).dot(nn) / area
	var t := e1.cross(p - a).dot(nn) / area
	var uv := uvs[i] + (uvs[i + 1] - uvs[i]) * s + (uvs[i + 2] - uvs[i]) * t
	var o := _row(uv2s[i]) * 32
	var v := uv.y - 0.15
	if v < tab[o + 2]:
		var k := floorf((uv.x - tab[o + 22]) / tab[o + 20])
		return [uv.x - tab[o + 22] - (k + 0.5) * tab[o + 20], v - tab[o + 25], tab[o + 24]] if k >= 0.0 and k < tab[o + 21] else []
	var k := floorf((uv.x - tab[o + 6]) / tab[o + 4])
	var r := floorf((v - tab[o + 2]) / tab[o + 3])
	if k < 0.0 or k >= tab[o + 5] or r >= tab[o + 7]:
		return []
	var x := uv.x - tab[o + 6] - (k + 0.5) * tab[o + 4]
	if tab[o + 14] > 0.0:
		x -= signf(x) * tab[o + 14]
	return [x, v - tab[o + 2] - r * tab[o + 3] - tab[o + 9], tab[o + 8]]
