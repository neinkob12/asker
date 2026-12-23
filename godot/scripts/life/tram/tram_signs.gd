extends Node3D
## Stationsschilder an den Bahnsteigen (nach Fotos des Spielers, 23.12.2026): rote Tafel mit weißem Rand und dem Namen des Halts zwischen
## zwei Pfosten, darunter ein heller Streifen mit der Linie und ihrem Weg, unten ein Geländer. Es steht längs an der Rückseite des
## Bahnsteigs, ein Stück hinter der Abfahrtstafel (deren Platz aus `placement["stops"]["displays"]` gibt die Lage vor).
## Wer einen Bahnsteig umbaut, prüft mit `check_stops --nur=schilder`, dass davor Platz zum Gehen bleibt.

const B := preload("res://scripts/life/tram/tram_balance.gd")

var signs: Array = []                   # {node, name}


## `boards`: Einträge aus `tram_boards.gd` (Platz, Gleis, Halt), `name_of(track, stop)`: Name des Halts.
func setup(boards: Array, name_of: Callable) -> void:
	var mesh := _mesh()
	var font := load(B.BOARD_FONT) as Font
	var blocks := []
	for b: Dictionary in boards:
		var from: Node3D = b["node"]
		var node := Node3D.new()
		node.name = "Schild%d" % signs.size()
		add_child(node)
		node.global_transform = from.global_transform.translated(-from.global_basis.z * B.SIGN_BACK)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.visibility_range_end = B.BOARD_CASE_RANGE
		node.add_child(mi)
		var stop := String(name_of.call(int(b["track"]), int(b["stop"])))
		var way := PackedStringArray()
		for n: String in B.SIGN_WAY[int(b["track"]) % 2]:
			if n != stop:
				way.append(n)
			else:
				way.clear()                          # was davor liegt, hat die Bahn hier schon hinter sich
		for side in [1.0, -1.0]:
			var y: float = B.SIGN_TOP - B.SIGN_SIZE.y * 0.5
			_text(node, font, stop, 0.25, B.SIGN_SIZE.x - 0.16, Vector3(0.0, y, 0.0), side, Color(0.95, 0.94, 0.9), HORIZONTAL_ALIGNMENT_CENTER)
			y = B.SIGN_TOP - B.SIGN_SIZE.y - 0.03 - B.SIGN_STRIP * 0.5
			_text(node, font, String(B.LINES[0 if int(b["track"]) % 2 == 0 else 1][0]), 0.15, 0.2, Vector3(-B.SIGN_SIZE.x * 0.5 + 0.13, y, 0.0), side, Color(0.95, 0.95, 0.95), HORIZONTAL_ALIGNMENT_CENTER)
			_text(node, font, _two_lines(way), 0.075, B.SIGN_SIZE.x - 0.32, Vector3(0.11, y, 0.0), side, Color(0.08, 0.08, 0.09), HORIZONTAL_ALIGNMENT_CENTER)
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.08, B.SIGN_TOP, B.SIGN_SIZE.x + 0.08)
		shape.shape = box
		shape.position.y = B.SIGN_TOP * 0.5
		body.add_child(shape)
		node.add_child(body)
		var half: Vector3 = node.global_basis.z * (B.SIGN_SIZE.x * 0.5)
		var p := node.global_position
		blocks.append(PackedFloat32Array([p.x - half.x, p.z - half.z, p.x + half.x, p.z + half.z, 0.06]))
		signs.append({"node": node, "name": stop, "track": b["track"]})
	WalkBlocks.put("Stationsschilder", blocks)


func _exit_tree() -> void:
	WalkBlocks.drop("Stationsschilder")


func _two_lines(way: PackedStringArray) -> String:
	var half := ceili(way.size() / 2.0)
	return " – ".join(way.slice(0, half)) + " –\n" + " – ".join(way.slice(half))


## Schrift auf einer Seite; `at.x` läuft dabei in Leserichtung längs des Schilds. Zu lange Namen werden schmaler.
func _text(node: Node3D, font: Font, text: String, height: float, room: float, at: Vector3, side: float, color: Color, align: HorizontalAlignment) -> void:
	var l := Label3D.new()
	l.font = font
	l.font_size = 64
	var wide := 0.0
	for line in text.split("\n"):
		wide = maxf(wide, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x)
	l.pixel_size = minf(height / 64.0, room / maxf(wide, 1.0))
	l.text = text
	l.outline_size = 0
	l.line_spacing = -14.0
	l.modulate = color
	l.shaded = true
	l.double_sided = false
	l.horizontal_alignment = align
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.visibility_range_end = B.SIGN_RANGE
	node.add_child(l)
	l.rotation.y = PI * 0.5 * side                       # schaut nach ±X (zum Gleis bzw. zum Gehweg)
	l.position = Vector3(0.024 * side, at.y, -at.x * side)


func _mesh() -> ArrayMesh:
	var mesh: ArrayMesh = null
	var w: float = B.SIGN_SIZE.x
	var y: float = B.SIGN_TOP - B.SIGN_SIZE.y * 0.5
	var strip: float = B.SIGN_TOP - B.SIGN_SIZE.y - 0.03 - B.SIGN_STRIP * 0.5
	# je Material: Farbe, Metall, Rauheit, Quader [Größe, Mitte]
	var steel := []
	for z in [-1.0, 1.0]:
		steel.append([Vector3(0.06, B.SIGN_TOP + 0.02, 0.06), Vector3(0, (B.SIGN_TOP + 0.02) * 0.5, z * (w * 0.5 + 0.03))])
	for h in [0.5, 1.02]:
		steel.append([Vector3(0.04, 0.04, w), Vector3(0, h, 0)])
	steel.append([Vector3(0.03, 1.02, 0.03), Vector3(0, 0.51, 0)])
	var chips := []
	for side in [-1.0, 1.0]:
		chips.append([Vector3(0.004, B.SIGN_STRIP - 0.03, 0.2), Vector3(0.018 * side, strip, (w * 0.5 - 0.13) * side)])
	for spec in [
			[Color(0.55, 0.57, 0.6), 0.6, 0.4, steel],
			[Color(0.86, 0.85, 0.81), 0.0, 0.5, [[Vector3(0.03, B.SIGN_SIZE.y, w), Vector3(0, y, 0)], [Vector3(0.03, B.SIGN_STRIP, w), Vector3(0, strip, 0)]]],
			[B.SIGN_RED, 0.0, 0.45, [[Vector3(0.036, B.SIGN_SIZE.y - 0.05, w - 0.05), Vector3(0, y, 0)]]],
			[Color(0.05, 0.05, 0.06), 0.0, 0.5, chips]]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = spec[0]
		mat.metallic = spec[1]
		mat.roughness = spec[2]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for q: Array in spec[3]:
			var box := BoxMesh.new()
			box.size = q[0]
			st.append_from(box, 0, Transform3D(Basis.IDENTITY, q[1]))
		st.set_material(mat)
		mesh = st.commit(mesh)
	return mesh
