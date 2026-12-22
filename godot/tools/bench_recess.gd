extends SceneTree
## Vergleich für die Fenstertiefe (Auftrag 61, docs/haeuser.md): dieselbe Wand mit 8 x 5 Fenstern bildfüllend gezeichnet,
##   a) shaders/fassade.gdshader (Tiefe gerechnet, 2 Dreiecke), b) echte Öffnungen als Netz (Laibung, Rahmen, Flügel, Scheibe, Gardine),
##   c) die bisherige Fassade (gemalte Fenster) als Bezug. Misst die Zeichenzeit des Bildes, zählt Dreiecke und Speicher.
##   xvfb-run … godot --path godot --rendering-driver vulkan --resolution 960x540 --script res://tools/bench_recess.gd [-- --ordner=/abs]
## Ohne Grafikkarte ist das nur ein Verhältnis (Software-Renderer), keine Bildrate.

const COLS := 8
const ROWS := 5
const BAY := 2.0
const FH := 3.3


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var dir := ""
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--ordner="):
			dir = String(a).get_slice("=", 1)
	RenderingServer.global_shader_parameter_set("probe_an", 1.0)
	RenderingServer.global_shader_parameter_set("probe_guete", 2)
	var world := Node3D.new()
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	world.add_child(sun)
	sun.look_at_from_position(Vector3(-4, 7, 6), Vector3.ZERO)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.look_at_from_position(Vector3(3.0, 7.0, 9.0), Vector3(8.0, 9.5, 0.0))
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.65, 0.75)
	world.add_child(env)
	var makers := {"a_gerechnet": _shader_wall(sun), "b_echte_oeffnungen": _real_wall(), "c_bisher_gemalt": _old_wall()}
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	for key: String in makers.keys() + makers.keys():          # zweimal: der erste Durchgang wärmt Shader und Speicher vor
		var m: Mesh = makers[key]
		var mi := MeshInstance3D.new()
		mi.mesh = m
		world.add_child(mi)
		for i in 6:
			await process_frame
		var sum := 0.0
		var t0 := Time.get_ticks_usec()
		for i in 12:
			await process_frame
			sum += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		var tris := 0
		var bytes := 0
		for s in m.get_surface_count():
			var arr := m.surface_get_arrays(s)
			var n_v: int = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			tris += ((arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() if arr[Mesh.ARRAY_INDEX] != null else n_v) / 3
			bytes += n_v * 40
		print("%s: %.1f ms Zeichenzeit (Software), %.1f ms je Bild, %d Dreiecke, %.1f KB je %d Fenster" % [key, sum / 12.0, (Time.get_ticks_usec() - t0) / 12000.0, tris, bytes / 1024.0, COLS * ROWS])
		if dir != "":
			root.get_viewport().get_texture().get_image().save_png("%s/bench_%s.png" % [dir, key])
		mi.queue_free()
		await process_frame
	print("fertig")
	OS.kill(OS.get_process_id())


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color, uvs := []) -> void:
	var order := [0, 1, 2, 0, 2, 3]
	if (b - a).cross(c - a).dot(n) > 0.0:             # Godot: im Uhrzeigersinn ist vorn
		order = [0, 2, 1, 0, 3, 2]
	var p := [a, b, c, d]
	for i: int in order:
		st.set_color(col)
		st.set_normal(n)
		if not uvs.is_empty():
			st.set_uv(uvs[i][0])
			st.set_uv2(uvs[i][1])
		st.add_vertex(p[i])


func _plane(uv2: Vector2, col: Color, mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := COLS * BAY + 1.0
	var h := 4.0 + ROWS * FH + 0.3
	_quad(st, Vector3(0, 0, 0), Vector3(w, 0, 0), Vector3(w, h, 0), Vector3(0, h, 0), Vector3.BACK, col,
			[[Vector2(0, 0), uv2], [Vector2(w, 0), uv2], [Vector2(w, h), uv2], [Vector2(0, h), uv2]])
	st.set_material(mat)
	return st.commit()


func _shader_wall(sun: Node3D) -> Mesh:
	var row := PackedFloat32Array([0.37, 21.0, 4.0, FH, BAY, COLS, 0.5, ROWS, 0.58, 0.75, 2.7, 0.2, 0, 0, 0, 0, 0, 0, 0, 0, BAY, COLS, 0.5, -1, 0.6, 1.1, 2.8, 1080,
			0xECE6D6, 0xE2E0D8, 0x2E463A, 0])
	var px := row.to_byte_array()
	px.resize(256 * 128)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/fassade.gdshader")
	m.set_shader_parameter("tafel", ImageTexture.create_from_image(Image.create_from_data(2048, 1, false, Image.FORMAT_RGBAF, px)))
	m.set_shader_parameter("sonne", sun.global_basis.z)
	return _plane(Vector2(0, 1), Color(0.6, 0.5, 0.38), m)


func _old_wall() -> Mesh:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/facade.gdshader")
	return _plane(Vector2(0.3706, COLS * BAY + 1.0), Color(0.6, 0.5, 0.38, 21.0 / 32.0), m)


## Echte Öffnungen: Wand in Streifen um jedes Fenster, Laibung, Blendrahmen, zwei Flügel mit Oberlicht, Scheibe, Gardine dahinter.
func _real_wall() -> Mesh:
	var wall := SurfaceTool.new()
	wall.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := Color(0.6, 0.5, 0.38, 21.0 / 32.0)
	var w := COLS * BAY + 1.0
	var strip := func(x0: float, y0: float, x1: float, y1: float) -> void:
		var u2 := Vector2(0.3706, 1.0)               # Wandlänge 1 m: der alte Shader malt dann keine Fenster
		_quad(wall, Vector3(x0, y0, 0), Vector3(x1, y0, 0), Vector3(x1, y1, 0), Vector3(x0, y1, 0), Vector3.BACK, col,
				[[Vector2(x0, y0), u2], [Vector2(x1, y0), u2], [Vector2(x1, y1), u2], [Vector2(x0, y1), u2]])
	strip.call(0.0, 0.0, w, 4.0)
	strip.call(0.0, 4.0 + ROWS * FH, w, 4.3 + ROWS * FH)
	var inner := SurfaceTool.new()
	inner.begin(Mesh.PRIMITIVE_TRIANGLES)
	var white := Color(0.75, 0.74, 0.7)
	for r in ROWS:
		var y := 4.0 + r * FH
		strip.call(0.0, y, w, y + 0.75)
		strip.call(0.0, y + 2.7, w, y + FH)
		var last := 0.0
		for k in COLS:
			var x := 0.5 + (k + 0.5) * BAY
			var a := Vector3(x - 0.58, y + 0.75, 0)
			var b := Vector3(x + 0.58, y + 2.7, 0)
			strip.call(last, a.y, a.x, b.y)
			last = b.x
			var d := Vector3(0, 0, -0.2)
			var c10 := Vector3(b.x, a.y, 0)
			var c01 := Vector3(a.x, b.y, 0)
			_quad(inner, a, a + d, c01 + d, c01, Vector3.RIGHT, col)
			_quad(inner, c10, c10 + d, b + d, b, Vector3.LEFT, col)
			_quad(inner, a, c10, c10 + d, a + d, Vector3.UP, white)
			_quad(inner, c01, b, b + d, c01 + d, Vector3.DOWN, col)
			for bar: Array in [[a.x, a.y, a.x + 0.06, b.y], [b.x - 0.06, a.y, b.x, b.y], [a.x, a.y, b.x, a.y + 0.06], [a.x, b.y - 0.06, b.x, b.y], [x - 0.045, a.y, x + 0.045, b.y], [a.x, a.y + 1.32, b.x, a.y + 1.41]]:
				var z := -0.2
				_quad(inner, Vector3(bar[0], bar[1], z), Vector3(bar[2], bar[1], z), Vector3(bar[2], bar[3], z), Vector3(bar[0], bar[3], z), Vector3.BACK, white)
				_quad(inner, Vector3(bar[2], bar[1], z), Vector3(bar[2], bar[1], z - 0.04), Vector3(bar[2], bar[3], z - 0.04), Vector3(bar[2], bar[3], z), Vector3.RIGHT, white)
				_quad(inner, Vector3(bar[0], bar[3], z), Vector3(bar[2], bar[3], z), Vector3(bar[2], bar[3], z - 0.04), Vector3(bar[0], bar[3], z - 0.04), Vector3.UP, white)
			_quad(inner, a + d * 1.2, c10 + d * 1.2, b + d * 1.2, c01 + d * 1.2, Vector3.BACK, Color(0.03, 0.035, 0.05))
		strip.call(last, y + 0.75, w, y + 2.7)
	var old := ShaderMaterial.new()
	old.shader = load("res://shaders/facade.gdshader")
	wall.set_material(old)
	var mesh := wall.commit()
	var flat := ShaderMaterial.new()
	flat.shader = load("res://shaders/flat.gdshader")
	inner.set_material(flat)
	inner.commit(mesh)
	return mesh
