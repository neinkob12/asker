extends Node3D
## Abfahrtstafeln an den Bahnsteigen (Auftrag 63): eine je Bahnsteig, quer über dem Bahnsteig, damit man sie von beiden Seiten schon aus
## der Ferne lesen kann. Weiße Schrift auf blauen Zeilen (nach Fotos des Spielers): oben Tag und Uhr, je Bahn Linie,
## Ziel und Minuten („Sofort“, wenn eine einfährt oder dasteht), unten eine Laufzeile.
##
## Den Platz hält die Welt frei (placement["stops"]["displays"]: [x, z, Richtung x, Richtung z, Oberkante], tools/stops.py), gebaut wird
## alles hier; wie hoch der Bahnsteig wirklich liegt, misst ein Strahl. Woher die Zeiten kommen, sagt `rows_of` (tram_system.gd, aus der
## Simulation). Weit entfernte Tafeln rechnen nicht und zeigen keine Schrift, und gezeichnet wird nur die Seite, die man gerade sieht.

const B := preload("res://scripts/life/tram/tram_balance.gd")

var boards: Array = []                  # {node, faces: [vorn, hinten], track, stop, key, level, pos}
var updates := 0                        # wie oft Zeiten geholt wurden (Prüfung)

var _night := -1.0
var _t := 0.0
var _screen: StandardMaterial3D
var _news := 0


func setup(displays: Array, rails: Array) -> void:
	var mesh := _case_mesh()
	var font := load(B.BOARD_FONT) as Font
	for d: Array in displays:
		var pos := Vector3(float(d[0]), float(d[4]), float(d[1]))
		var dir := Vector3(float(d[2]), 0.0, float(d[3])).normalized()
		var node := Node3D.new()
		node.name = "Tafel%d" % boards.size()
		add_child(node)
		# lokal: +Z = Fahrtrichtung, +X = zum Gleis hin (links der Fahrtrichtung, der Bahnsteig liegt rechts)
		node.global_transform = Transform3D(Basis(Vector3.UP.cross(dir), Vector3.UP, dir), pos)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.visibility_range_end = B.BOARD_CASE_RANGE
		node.add_child(mi)
		_add_body(node)
		var faces := []
		for sign_ in [1.0, -1.0]:
			var face := Node3D.new()
			face.position = Vector3(B.BOARD_SHIFT, B.BOARD_HEIGHT, sign_ * (B.BOARD_SIZE.z * 0.5 + 0.006))
			face.rotation.y = 0.0 if sign_ > 0.0 else PI
			node.add_child(face)
			var x0: float = -B.BOARD_SIZE.x * 0.5 + 0.09
			face.set_meta("line", _column(face, font, x0, HORIZONTAL_ALIGNMENT_LEFT))
			face.set_meta("dest", _column(face, font, x0 + B.BOARD_DEST_AT, HORIZONTAL_ALIGNMENT_LEFT))
			face.set_meta("time", _column(face, font, -x0, HORIZONTAL_ALIGNMENT_RIGHT))
			var inner := B.BOARD_SIZE.y - 0.08
			for part in [["head", inner * 0.5 - B.BOARD_HEAD * 0.5], ["foot", -inner * 0.5 + B.BOARD_FOOT * 0.5]]:
				var l := _column(face, font, x0, HORIZONTAL_ALIGNMENT_LEFT)
				l.pixel_size = B.BOARD_LETTER * 0.72 / float(B.BOARD_FONT_SIZE)
				l.position.y = part[1]
				face.set_meta(part[0], l)
			(face.get_meta("line") as Label3D).modulate = B.BOARD_LINE_COLOR
			(face.get_meta("line") as Label3D).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			(face.get_meta("line") as Label3D).position.x = x0 + B.BOARD_CHIP * 0.5 - 0.02
			faces.append(face)
		var place := _place(pos, rails)
		boards.append({"node": node, "faces": faces, "track": place.x, "stop": place.y, "key": "", "level": false, "pos": pos})


## Gleis und Halt, zu dem ein Platz gehört.
func _place(pos: Vector3, rails: Array) -> Vector2i:
	var best := Vector2i.ZERO
	var best_d := INF
	for i in rails.size():
		var pr: Vector3 = rails[i].project(pos, 40.0)
		if absf(pr.y) < best_d:
			best_d = absf(pr.y)
			best.x = i
	var s: float = rails[best.x].project(pos, 40.0).x
	best_d = INF
	for k in rails[best.x].stops.size():
		var st: Dictionary = rails[best.x].stops[k]
		var away := absf(s - (float(st["a"]) + float(st["b"])) * 0.5)
		if away < best_d:
			best_d = away
			best.y = k
	return best


func _column(face: Node3D, font: Font, x: float, align: HorizontalAlignment) -> Label3D:
	var l := Label3D.new()
	l.font = font
	l.font_size = B.BOARD_FONT_SIZE
	l.pixel_size = B.BOARD_LETTER / float(B.BOARD_FONT_SIZE)
	l.outline_size = 0
	l.line_spacing = B.BOARD_ROW / l.pixel_size - font.get_height(B.BOARD_FONT_SIZE)      # eine Zeile je blauem Streifen
	l.modulate = B.BOARD_COLOR
	l.shaded = false
	l.double_sided = false
	l.horizontal_alignment = align
	l.position = Vector3(x, (B.BOARD_FOOT - B.BOARD_HEAD) * 0.5, 0.0)
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l.visibility_range_end = B.BOARD_RANGE
	face.add_child(l)
	return l


## Mast, Ausleger, Gehäuse und schwarze Anzeigeflächen als ein Netz für alle Tafeln.
func _case_mesh() -> ArrayMesh:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.13, 0.14, 0.16)
	steel.metallic = 0.3
	steel.roughness = 0.55
	_screen = StandardMaterial3D.new()
	_screen.albedo_texture = _screen_image()
	_screen.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var sz: Vector3 = B.BOARD_SIZE
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.055
	pole.bottom_radius = 0.065
	pole.height = B.BOARD_HEIGHT + sz.y * 0.5
	pole.radial_segments = 10
	pole.rings = 0
	body.append_from(pole, 0, Transform3D(Basis.IDENTITY, Vector3(0, pole.height * 0.5, 0)))
	var foot := CylinderMesh.new()
	foot.top_radius = 0.12
	foot.bottom_radius = 0.14
	foot.height = 0.04
	foot.radial_segments = 10
	foot.rings = 0
	body.append_from(foot, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0)))
	_box(body, sz, Vector3(B.BOARD_SHIFT, B.BOARD_HEIGHT, 0))
	_box(body, Vector3(sz.x + 0.06, 0.035, sz.z + 0.16), Vector3(B.BOARD_SHIFT, B.BOARD_HEIGHT + sz.y * 0.5 + 0.0175, 0))      # Regendach
	body.set_material(steel)
	var mesh := body.commit()
	var front := SurfaceTool.new()
	front.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := QuadMesh.new()
	quad.size = Vector2(sz.x - 0.08, sz.y - 0.08)
	for turn in [0.0, PI]:
		front.append_from(quad, 0, Transform3D(Basis(Vector3.UP, turn), Vector3(B.BOARD_SHIFT, B.BOARD_HEIGHT, (sz.z * 0.5 + 0.003) * (1.0 if turn == 0.0 else -1.0))))
	front.set_material(_screen)
	return front.commit(mesh)


## Hintergrund der Anzeige: dunkle Kopf- und Fußzeile, dazwischen blaue Streifen im Wechsel mit einem weißen Feld für die Linie.
func _screen_image() -> ImageTexture:
	var w: float = B.BOARD_SIZE.x - 0.08
	var px := 200.0                                     # Bildpunkte je Meter
	var img := Image.create(roundi(w * px), roundi((B.BOARD_SIZE.y - 0.08) * px), true, Image.FORMAT_RGB8)
	img.fill(B.BOARD_BAND[0])
	for k in B.BOARD_ROWS:
		var y := roundi((B.BOARD_HEAD + B.BOARD_ROW * k) * px)
		img.fill_rect(Rect2i(0, y, img.get_width(), roundi(B.BOARD_ROW * px)), B.BOARD_BAND[(k + 1) % 2])
		img.fill_rect(Rect2i(roundi(0.03 * px), y + 3, roundi(B.BOARD_CHIP * px), roundi(B.BOARD_ROW * px) - 6), Color(0.93, 0.94, 0.96))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _box(st: SurfaceTool, size: Vector3, at: Vector3) -> void:
	var b := BoxMesh.new()
	b.size = size
	st.append_from(b, 0, Transform3D(Basis.IDENTITY, at))


## Am Mast bleibt man stehen; das Gehäuse hängt darüber (Kugeln und Geworfenes treffen es).
func _add_body(node: Node3D) -> void:
	var body := StaticBody3D.new()
	var mast := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.07
	cyl.height = B.BOARD_HEIGHT
	mast.shape = cyl
	mast.position.y = B.BOARD_HEIGHT * 0.5
	body.add_child(mast)
	var case := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = B.BOARD_SIZE
	case.shape = box
	case.position = Vector3(B.BOARD_SHIFT, B.BOARD_HEIGHT, 0)
	body.add_child(case)
	node.add_child(body)


## Auf die gemessene Höhe des Bahnsteigs setzen (einmal, sobald die Welt Körper hat).
func _level(b: Dictionary) -> void:
	var node: Node3D = b["node"]
	var from: Vector3 = (b["pos"] as Vector3) + (node.global_basis.x) * 0.35
	var q := PhysicsRayQueryParameters3D.create(from + Vector3(0, 1.2, 0), from + Vector3(0, -1.2, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		node.global_position.y = (hit["position"] as Vector3).y
		b["level"] = true


## Jede Sekunde vom System: Zeiten der nahen Tafeln. `rows_of(track, stop)` gibt [[Linie, Ziel, Sekunden], …].
func refresh(cam: Vector3, rows_of: Callable, night: float, clock := "") -> void:
	if absf(night - _night) > 0.02:
		_night = night
		var c: Color = B.BOARD_COLOR * lerpf(1.0, B.BOARD_NIGHT_GAIN, night)      # nachts heller als Weiß: Der Schein (Glow) greift
		c.a = 1.0
		for b in boards:
			for f: Node3D in b["faces"]:
				for m in ["head", "dest", "time", "foot"]:
					(f.get_meta(m) as Label3D).modulate = c
	_news = (_news + 3) % B.BOARD_NEWS.length()
	var news := (B.BOARD_NEWS + B.BOARD_NEWS).substr(_news, B.BOARD_NEWS_WIDTH)
	var font := load(B.BOARD_FONT) as Font
	var room: float = (B.BOARD_SIZE.x - 0.18) / (B.BOARD_LETTER * 0.72) * B.BOARD_FONT_SIZE
	while font.get_string_size(news, HORIZONTAL_ALIGNMENT_LEFT, -1, B.BOARD_FONT_SIZE).x > room:
		news = news.left(-1)
	for b in boards:
		if (b["pos"] as Vector3).distance_to(cam) > B.BOARD_RANGE + 10.0:
			continue
		if not b["level"]:
			_level(b)
		updates += 1
		for f: Node3D in b["faces"]:
			(f.get_meta("head") as Label3D).text = clock
			(f.get_meta("foot") as Label3D).text = news
		show_rows(b, rows_of.call(int(b["track"]), int(b["stop"])))


func show_rows(b: Dictionary, rows: Array) -> void:
	var line := PackedStringArray()
	var dest := PackedStringArray()
	var time := PackedStringArray()
	for r in rows:
		line.append(String(r[0]))
		dest.append(String(r[1]))
		time.append(minutes_label(float(r[2])))
	if rows.is_empty():
		dest.append("Kein Betrieb")
	while dest.size() < B.BOARD_ROWS:
		line.append(" ")
		dest.append(" ")
		time.append(" ")
	var key := "\n".join(line) + "|" + "\n".join(dest) + "|" + "\n".join(time)
	if key == String(b["key"]):
		return
	b["key"] = key
	for f: Node3D in b["faces"]:
		(f.get_meta("line") as Label3D).text = "\n".join(line)
		(f.get_meta("dest") as Label3D).text = "\n".join(dest)
		(f.get_meta("time") as Label3D).text = "\n".join(time)


static func minutes_label(seconds: float) -> String:
	if seconds < B.BOARD_NOW:
		return "Sofort"
	return "%d Min" % int(ceil(seconds / 60.0))


## Nur die Seite zeichnen, die zur Kamera zeigt.
func _process(delta: float) -> void:
	_t += delta
	if _t < 0.15:
		return
	_t = 0.0
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for b in boards:
		var node: Node3D = b["node"]
		var to := cam.global_position - node.global_position
		var near := to.length_squared() < (B.BOARD_RANGE + 5.0) * (B.BOARD_RANGE + 5.0)
		var front := node.global_basis.z.dot(to) > 0.0
		(b["faces"][0] as Node3D).visible = near and front
		(b["faces"][1] as Node3D).visible = near and not front


## Unsichtbare Schräge über den Stufen hinter den Bahnsteigen (Auftrag 63): Sie deckt alle Stufennasen knapp zu. An den echten Kanten blieben
## Leute mit Ziel stehen, und auch der Spieler hakte beim Heruntergehen ein. `stairs`: [oben x, z, unten x, z, Länge] aus `tools/stops.py`.
static func build_stair_ramps(host: Node3D, stairs: Array, curb: float, top: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Stufenschraege"
	body.collision_layer = 1
	body.collision_mask = 0
	for a: Array in stairs:
		var hi := Vector3(a[0], top, -float(a[1]))
		var lo := Vector3(a[2], curb, -float(a[3]))
		var out := Vector3(lo.x - hi.x, 0, lo.z - hi.z).normalized()
		lo += out * (B.STAIR_NOSE + 0.08)                  # knapp über den Nasen, sonst fängt sich die Figur an der Naht
		var knee := hi + out * 0.08
		var side := Vector3(-out.z, 0, out.x) * float(a[4]) * 0.5
		var shape := ConvexPolygonShape3D.new()
		shape.points = PackedVector3Array([hi + side, hi - side, knee + side, knee - side, lo + side, lo - side,
			Vector3(hi.x, curb - 0.1, hi.z) + side, Vector3(hi.x, curb - 0.1, hi.z) - side])
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
	host.add_child(body)
	return body
