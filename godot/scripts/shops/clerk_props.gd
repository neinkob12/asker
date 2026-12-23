class_name ClerkProps
extends RefCounted
## Dinge in den Händen und auf der Theke der Mitarbeiter (Auftrag 64): im Code gebaute Netze, je Ding ein Netz mit Farben an den Eckpunkten,
## also ein Zeichenaufruf. Handdinge liegen im Handknochen (Y zu den Fingern, Z zum Daumen, Handfläche bei −X rechts, +X links),
## Dinge auf der Theke stehen auf y = 0 und zeigen mit +Z zur Kundschaft. Alles einmal gebaut und geteilt.

const STEEL := Color(0.66, 0.67, 0.69)
const DARK := Color(0.10, 0.10, 0.11)
const WOOD := Color(0.50, 0.33, 0.19)

static var _meshes := {}
static var _solid: StandardMaterial3D
static var _clear: StandardMaterial3D


static func mesh(kind: String) -> ArrayMesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build(st, kind)
	st.generate_normals()
	st.set_material(_material(kind == "glass"))
	var m := st.commit()
	_meshes[kind] = m
	return m


static func _material(clear: bool) -> StandardMaterial3D:
	if _solid == null:
		_solid = StandardMaterial3D.new()
		_solid.vertex_color_use_as_albedo = true
		_solid.vertex_color_is_srgb = true
		_solid.roughness = 0.55
		_solid.metallic_specular = 0.4
		_solid.cull_mode = BaseMaterial3D.CULL_DISABLED
		_clear = _solid.duplicate()
		_clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_clear.roughness = 0.08
		_clear.metallic_specular = 0.8
	return _clear if clear else _solid


## Wie das Ding in der Hand liegt. `side`: −1 rechte, +1 linke Hand.
static func hold(kind: String, side: float) -> Transform3D:
	var tool := Basis(Vector3(1, 0, 0), deg_to_rad(-32.0))         # Griff quer durch die Faust, nach vorn gekippt
	match kind:
		"cloth":
			return Transform3D(Basis.IDENTITY.scaled(Vector3(-side, 1, 1)), Vector3(side * 0.028, 0.105, 0.0))
		"knife", "doener_knife", "wrench":
			return Transform3D(tool, Vector3(side * 0.034, 0.088, 0.0))
		"scissors":
			return Transform3D(Basis(Vector3(1, 0, 0), deg_to_rad(-62.0)), Vector3(side * 0.036, 0.105, 0.022))
		"pen":
			return Transform3D(Basis(Vector3(1, 0, 0), deg_to_rad(-118.0)) * Basis(Vector3(0, 1, 0), 0.0), Vector3(side * 0.040, 0.150, 0.030))
		"glass", "cup":
			return Transform3D(Basis(Vector3(1, 0, 0), PI / 2.0), Vector3(side * 0.062, 0.088, -0.05))
		"flowers":
			return Transform3D(Basis(Vector3(1, 0, 0), PI / 2.0), Vector3(side * 0.036, 0.085, -0.12))
		"terminal":
			# liegt auf der offenen Hand, das Tastenfeld zeigt von der Handfläche weg
			return Transform3D(Basis(Vector3(0, 0, side), Vector3(side, 0, 0), Vector3(0, 1, 0)).orthonormalized(), Vector3(side * 0.030, 0.095, 0.0))
		"bills":
			return Transform3D(Basis(Vector3(0, 0, side), Vector3(side, 0, 0), Vector3(0, 1, 0)).orthonormalized(), Vector3(side * 0.036, 0.120, 0.010))
		"pack", "box":
			return Transform3D(Basis(Vector3(1, 0, 0), PI / 2.0), Vector3(side * 0.055, 0.100, -0.06))
		"scanner":
			return Transform3D(Basis(Vector3(1, 0, 0), deg_to_rad(-8.0)), Vector3(side * 0.034, 0.080, 0.0))
		"specs":
			return Transform3D(Basis(Vector3(1, 0, 0), PI / 2.0), Vector3(side * 0.045, 0.145, 0.02))
	return Transform3D.IDENTITY


# --- Bausteine -------------------------------------------------------------------------------------------------------------------

static func _box(st: SurfaceTool, size: Vector3, at: Vector3, col: Color, turn := Basis.IDENTITY) -> void:
	var h := size * 0.5
	for a in 3:
		var b := (a + 1) % 3
		var d := (a + 2) % 3
		for s: float in [1.0, -1.0]:
			var q := []
			for c: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
				var p := Vector3.ZERO
				p[a] = h[a] * s
				p[b] = h[b] * c.x * s
				p[d] = h[d] * c.y
				q.append(at + turn * p)
			_quad(st, q[3], q[2], q[1], q[0], col)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	st.set_smooth_group(-1)
	for p: Vector3 in [a, b, c, a, c, d]:
		st.set_color(col)
		st.add_vertex(p)


## Drehkörper um Y: Profil aus (Radius, Höhe).
static func _lathe(st: SurfaceTool, prof: Array, at: Vector3, col: Color, n := 12, turn := Basis.IDENTITY) -> void:
	st.set_smooth_group(1)
	for i in prof.size() - 1:
		var p: Vector2 = prof[i]
		var q: Vector2 = prof[i + 1]
		for k in n:
			var a := TAU * k / n
			var b := TAU * (k + 1) / n
			var v := [Vector3(sin(a) * p.x, p.y, cos(a) * p.x), Vector3(sin(b) * p.x, p.y, cos(b) * p.x), Vector3(sin(b) * q.x, q.y, cos(b) * q.x), Vector3(sin(a) * q.x, q.y, cos(a) * q.x)]
			for t: int in [0, 2, 1, 0, 3, 2]:
				st.set_color(col)
				st.add_vertex(at + turn * (v[t] as Vector3))


static func _rod(st: SurfaceTool, a: Vector3, b: Vector3, r: float, col: Color, n := 7, r2 := -1.0) -> void:
	var d := b - a
	var y := d.normalized()
	var x := y.cross(Vector3(0.21, 0.13, 0.97)).normalized()
	_lathe(st, [Vector2(0.0001, 0), Vector2(r, 0), Vector2(r if r2 < 0.0 else r2, d.length()), Vector2(0.0001, d.length())], a, col, n, Basis(x, y, x.cross(y)))


static func _ball(st: SurfaceTool, at: Vector3, r: Vector3, col: Color, n := 10) -> void:
	var prof := []
	for i in 7:
		var t := PI * i / 6.0
		prof.append(Vector2(maxf(sin(t), 0.001), -cos(t)))
	_lathe(st, prof, at, col, n, Basis.from_scale(r))


## Klinge: flach, oben Rücken, unten Schneide, vorn spitz. Läuft in +Z, Schneide nach −Y.
static func _blade(st: SurfaceTool, z0: float, length: float, height: float, col: Color) -> void:
	var t := 0.0014
	var pts := [Vector2(z0, height * 0.35), Vector2(z0 + length * 0.72, height * 0.33), Vector2(z0 + length, -height * 0.25), Vector2(z0 + length * 0.80, -height * 0.60), Vector2(z0, -height * 0.65)]
	for s: float in [1.0, -1.0]:
		for i in range(1, pts.size() - 1):
			for k: int in ([0, i, i + 1] if s > 0.0 else [0, i + 1, i]):
				st.set_smooth_group(-1)
				st.set_color(col.lightened(0.18) if k > 1 else col)
				st.add_vertex(Vector3(s * (t if k < 2 else 0.0003), pts[k].y, pts[k].x))


static func _build(st: SurfaceTool, kind: String) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	match kind:
		"cloth":
			# zerknülltes Tuch: Wellen quer zu den Fingern, Rand hängt
			var n := 11
			var col := Color(0.70, 0.74, 0.76)
			var f := func(i: int, k: int) -> Vector3:
				var u := float(i) / n * 2.0 - 1.0
				var v := float(k) / n * 2.0 - 1.0
				var r := 1.0 + 0.07 * sin(u * 4.0 + v * 3.0) - 0.16 * u * u * v * v
				return Vector3(0.007 * sin(u * 8.0 + v * 2.0) + 0.006 * sin(v * 9.0) - 0.004, v * 0.064 * r, u * 0.072 * r)
			for i in n:
				for k in n:
					var c := col.darkened(0.16 if (k == 1 or k == n - 2) else 0.0)
					st.set_smooth_group(1)
					var a: Vector3 = f.call(i, k)
					var b: Vector3 = f.call(i + 1, k)
					var d: Vector3 = f.call(i + 1, k + 1)
					var e: Vector3 = f.call(i, k + 1)
					for p: Vector3 in [a, b, d, a, d, e]:
						st.set_color(c)
						st.add_vertex(p)
		"knife", "doener_knife":
			var long := kind == "doener_knife"
			_box(st, Vector3(0.018, 0.026, 0.115), Vector3(0, 0, -0.005), DARK)
			_box(st, Vector3(0.021, 0.028, 0.010), Vector3(0, 0, 0.056), STEEL)
			_blade(st, 0.060, 0.27 if long else 0.19, 0.034 if long else 0.044, Color(0.78, 0.79, 0.81))
		"wrench":
			_box(st, Vector3(0.007, 0.020, 0.20), Vector3(0, 0, 0.03), STEEL)
			for s: float in [1.0, -1.0]:
				_box(st, Vector3(0.009, 0.012, 0.034), Vector3(0, s * 0.017, 0.148), STEEL.lightened(0.08), Basis(Vector3.RIGHT, s * 0.25))
			_box(st, Vector3(0.010, 0.040, 0.018), Vector3(0, 0, 0.130), STEEL)
			_box(st, Vector3(0.010, 0.032, 0.030), Vector3(0, 0, -0.076), STEEL)
		"scissors":
			for s: float in [1.0, -1.0]:
				_blade_thin(st, s)
				for k in 8:
					var a := TAU * k / 8.0
					var b := TAU * (k + 1) / 8.0
					var c := Vector3(0, s * 0.020, -0.045)
					_rod(st, c + Vector3(0, sin(a) * 0.013, cos(a) * 0.017), c + Vector3(0, sin(b) * 0.013, cos(b) * 0.017), 0.0032, DARK, 5)
			_rod(st, Vector3(-0.004, 0, 0.0), Vector3(0.004, 0, 0.0), 0.004, STEEL, 6)
		"pen":
			_rod(st, Vector3(0, 0, -0.055), Vector3(0, 0, 0.060), 0.0045, Color(0.10, 0.16, 0.34), 7)
			_rod(st, Vector3(0, 0, 0.060), Vector3(0, 0, 0.076), 0.0042, STEEL, 7, 0.0008)
		"glass":
			var g := Color(0.80, 0.88, 0.90, 0.30)
			_lathe(st, [Vector2(0.001, 0.0), Vector2(0.024, 0.0), Vector2(0.027, 0.02), Vector2(0.034, 0.145)], Vector3.ZERO, g, 16)
			_lathe(st, [Vector2(0.0315, 0.145), Vector2(0.025, 0.026), Vector2(0.001, 0.024)], Vector3.ZERO, g, 16)
			_lathe(st, [Vector2(0.0315, 0.145), Vector2(0.0327, 0.148), Vector2(0.034, 0.145)], Vector3.ZERO, Color(0.95, 0.98, 1.0, 0.75), 16)
			_lathe(st, [Vector2(0.001, 0.003), Vector2(0.0245, 0.003), Vector2(0.0255, 0.022), Vector2(0.001, 0.022)], Vector3.ZERO, Color(0.86, 0.93, 0.95, 0.55), 16)
		"cup":
			var w := Color(0.88, 0.87, 0.84)
			_lathe(st, [Vector2(0.001, 0.0), Vector2(0.024, 0.0), Vector2(0.036, 0.022), Vector2(0.041, 0.075), Vector2(0.038, 0.075), Vector2(0.032, 0.02), Vector2(0.001, 0.012)], Vector3(0, 0.02, 0), w, 16)
			for k in 5:
				var a := -1.2 + 2.4 * k / 5.0
				var b := -1.2 + 2.4 * (k + 1) / 5.0
				_rod(st, Vector3(0.036 + cos(a) * 0.022, 0.062 + sin(a) * 0.020, 0), Vector3(0.036 + cos(b) * 0.022, 0.062 + sin(b) * 0.020, 0), 0.0045, w, 6)
		"terminal":
			_box(st, Vector3(0.076, 0.022, 0.150), Vector3(0, 0.011, 0), Color(0.14, 0.15, 0.17))
			_box(st, Vector3(0.062, 0.004, 0.050), Vector3(0, 0.024, 0.040), Color(0.46, 0.74, 0.66))
			for r in 4:
				for c in 3:
					_box(st, Vector3(0.015, 0.005, 0.012), Vector3((c - 1) * 0.020, 0.024, -0.002 - r * 0.017), [Color(0.80, 0.80, 0.78), Color(0.80, 0.80, 0.78), Color(0.80, 0.80, 0.78), [Color(0.72, 0.20, 0.17), Color(0.80, 0.66, 0.18), Color(0.22, 0.56, 0.30)][c]][r])
			_box(st, Vector3(0.056, 0.001, 0.045), Vector3(0, 0.014, 0.094), Color(0.93, 0.92, 0.88), Basis(Vector3.RIGHT, -0.35))
		"bills":
			for i in 7:
				_box(st, Vector3(0.068, 0.0012, 0.135), Vector3(rng.randf_range(-0.004, 0.004), i * 0.0018, rng.randf_range(-0.006, 0.006)), [Color(0.62, 0.42, 0.34), Color(0.44, 0.54, 0.64), Color(0.72, 0.52, 0.30)][i % 3], Basis(Vector3.UP, rng.randf_range(-0.07, 0.07)))
			_box(st, Vector3(0.030, 0.0006, 0.022), Vector3(0.008, 0.0125, 0.030), Color(0.86, 0.80, 0.70))
		"pack":
			_box(st, Vector3(0.070, 0.115, 0.045), Vector3(0, 0.06, 0), Color(0.24, 0.45, 0.52))
			_box(st, Vector3(0.071, 0.040, 0.046), Vector3(0, 0.065, 0), Color(0.88, 0.86, 0.78))
			_box(st, Vector3(0.030, 0.018, 0.0465), Vector3(0.015, 0.022, 0), Color(0.93, 0.93, 0.91))
			for i in 7:
				_box(st, Vector3(0.0016, 0.014, 0.047), Vector3(0.004 + i * 0.0036, 0.022, 0), DARK)
		"box":
			_box(st, Vector3(0.110, 0.140, 0.060), Vector3(0, 0.06, 0), Color(0.60, 0.46, 0.30))
			_box(st, Vector3(0.111, 0.030, 0.061), Vector3(0, 0.075, 0), Color(0.80, 0.74, 0.62))
		"scanner":
			_box(st, Vector3(0.028, 0.036, 0.120), Vector3(0, 0, -0.01), Color(0.16, 0.17, 0.19))
			_box(st, Vector3(0.050, 0.105, 0.045), Vector3(0, 0.030, 0.070), Color(0.22, 0.23, 0.26), Basis(Vector3.RIGHT, 0.25))
			_box(st, Vector3(0.042, 0.010, 0.030), Vector3(0, 0.086, 0.082), Color(0.72, 0.10, 0.09), Basis(Vector3.RIGHT, 0.25))
		"flowers":
			var tones := [Color(0.76, 0.30, 0.34), Color(0.86, 0.72, 0.42), Color(0.80, 0.55, 0.62), Color(0.88, 0.85, 0.80), Color(0.56, 0.36, 0.56)]
			for i in 13:
				var a := i * 2.4
				var r := 0.026 * sqrt(float(i))
				var foot := Vector3(sin(a) * -0.10 * r / 0.09, 0.0, cos(a) * -0.10 * r / 0.09)
				var head := Vector3(sin(a) * r, 0.30 - r * 0.55 + rng.randf_range(-0.015, 0.02), cos(a) * r)
				_rod(st, foot * 0.35, head, 0.0024, Color(0.22, 0.38, 0.17), 4)
				if i % 4 == 3:
					_ball(st, head, Vector3(0.013, 0.036, 0.020), Color(0.26, 0.42, 0.22), 6)
				else:
					var c: Color = tones[rng.randi() % 5]
					_ball(st, head, Vector3(0.026, 0.017, 0.026), c.darkened(0.18), 7)
					_ball(st, head + Vector3(0, 0.009, 0), Vector3(0.017, 0.015, 0.017), c.lightened(0.10), 6)
			for i in 6:
				var a := i * 1.05
				_ball(st, Vector3(sin(a) * 0.075, 0.215, cos(a) * 0.075), Vector3(0.022, 0.050, 0.010), Color(0.20, 0.36, 0.17), 6)
			_lathe(st, [Vector2(0.017, 0.085), Vector2(0.014, 0.11), Vector2(0.017, 0.135)], Vector3.ZERO, Color(0.72, 0.62, 0.42), 9)
		"specs":
			for s: float in [1.0, -1.0]:
				for k in 10:
					var a := TAU * k / 10.0
					var b := TAU * (k + 1) / 10.0
					_rod(st, Vector3(s * 0.033 + cos(a) * 0.023, sin(a) * 0.019, 0), Vector3(s * 0.033 + cos(b) * 0.023, sin(b) * 0.019, 0), 0.0021, Color(0.20, 0.13, 0.09), 5)
				_rod(st, Vector3(s * 0.057, 0.006, 0), Vector3(s * 0.062, 0.004, -0.11), 0.0021, Color(0.20, 0.13, 0.09), 5)
			_rod(st, Vector3(-0.010, 0.004, 0), Vector3(0.010, 0.004, 0), 0.0021, Color(0.20, 0.13, 0.09), 5)
		# --- auf der Theke ---
		"board_bread", "board_meat", "board_greens":
			_box(st, Vector3(0.36, 0.022, 0.24), Vector3(0, 0.011, 0), WOOD)
			_box(st, Vector3(0.34, 0.002, 0.22), Vector3(0, 0.0232, 0), WOOD.lightened(0.10))
			if kind == "board_bread":
				_ball(st, Vector3(0.085, 0.060, 0.0), Vector3(0.075, 0.046, 0.062), Color(0.60, 0.36, 0.17), 14)
				for i in 4:
					_ball(st, Vector3(-0.035 - i * 0.030, 0.034 + i * 0.004, 0.012 * (i % 2)), Vector3(0.010, 0.036, 0.052), Color(0.82, 0.68, 0.47), 12)
			elif kind == "board_meat":
				for i in 26:
					_box(st, Vector3(0.050, 0.005, 0.016), Vector3(rng.randf_range(-0.12, 0.03), 0.027 + i * 0.0011, rng.randf_range(-0.05, 0.06)), Color(0.48, 0.26, 0.14).lightened(rng.randf_range(-0.1, 0.18)), Basis(Vector3.UP, rng.randf() * 3.0) * Basis(Vector3.BACK, rng.randf_range(-0.3, 0.3)))
				_ball(st, Vector3(0.105, 0.040, 0.0), Vector3(0.055, 0.022, 0.075), Color(0.82, 0.68, 0.45), 12)
			else:
				for i in 6:
					_rod(st, Vector3(0.02 + i * 0.004, 0.030 + (i % 3) * 0.010, -0.06 + i * 0.018), Vector3(0.155, 0.032 + (i % 3) * 0.010, -0.05 + i * 0.020), 0.007, Color(0.34, 0.55, 0.22) if i % 2 else Color(0.74, 0.80, 0.62), 6)
				for i in 26:
					_lathe(st, [Vector2(0.0085, 0.0), Vector2(0.0085, 0.004), Vector2(0.004, 0.004)], Vector3(rng.randf_range(-0.13, -0.03), 0.024 + rng.randf() * 0.008, rng.randf_range(-0.06, 0.06)), Color(0.42, 0.62, 0.26).lightened(rng.randf() * 0.3), 6)
		"form":
			_box(st, Vector3(0.24, 0.008, 0.33), Vector3(0, 0.004, 0), Color(0.30, 0.22, 0.15))
			_box(st, Vector3(0.21, 0.002, 0.29), Vector3(0, 0.0092, 0.006), Color(0.92, 0.91, 0.87))
			_box(st, Vector3(0.09, 0.012, 0.022), Vector3(0, 0.013, 0.150), STEEL)
			for i in 9:
				_box(st, Vector3(0.15 if i % 3 else 0.09, 0.0006, 0.003), Vector3(-0.012 if i % 3 else -0.042, 0.0106, 0.110 - i * 0.024), Color(0.40, 0.42, 0.47))
		"book":
			var paper := Color(0.90, 0.86, 0.76)
			_box(st, Vector3(0.31, 0.006, 0.225), Vector3(0, 0.003, 0), Color(0.42, 0.13, 0.13))
			for s: float in [1.0, -1.0]:
				for i in 5:
					var x0 := 0.146 * i / 5.0
					var x1 := 0.146 * (i + 1) / 5.0
					var h0 := 0.008 + 0.020 * sqrt(maxf(1.0 - pow(1.0 - minf(i / 2.0, 1.0), 2.0), 0.0)) * (1.0 - 0.45 * i / 5.0)
					var h1 := 0.008 + 0.020 * sqrt(maxf(1.0 - pow(1.0 - minf((i + 1) / 2.0, 1.0), 2.0), 0.0)) * (1.0 - 0.45 * (i + 1) / 5.0)
					var q := [Vector3(s * x0, h0, -0.105), Vector3(s * x1, h1, -0.105), Vector3(s * x1, h1, 0.105), Vector3(s * x0, h0, 0.105)]
					_quad(st, q[0], q[1], q[2], q[3], paper.darkened(0.12 if i == 0 else 0.0))
					for z: float in [-0.105, 0.105]:
						_quad(st, Vector3(s * x0, 0.006, z), Vector3(s * x1, 0.006, z), Vector3(s * x1, h1, z), Vector3(s * x0, h0, z), paper.darkened(0.2))
				for r in 12:
					_box(st, Vector3(0.082, 0.0006, 0.0028), Vector3(s * 0.090, 0.0265, 0.082 - r * 0.0145), Color(0.46, 0.44, 0.42), Basis(Vector3.BACK, s * -0.055))
		"shirt":
			var c := Color(0.40, 0.50, 0.56)
			for i in 3:
				_box(st, Vector3(0.27, 0.020, 0.30), Vector3(rng.randf_range(-0.006, 0.006), 0.010 + i * 0.021, rng.randf_range(-0.005, 0.005)), [Color(0.72, 0.68, 0.60), Color(0.30, 0.32, 0.36), c][i], Basis(Vector3.UP, rng.randf_range(-0.03, 0.03)))
			for s: float in [1.0, -1.0]:
				_box(st, Vector3(0.062, 0.010, 0.030), Vector3(s * 0.034, 0.067, 0.118), c.lightened(0.10), Basis(Vector3.UP, s * 0.42))
			_box(st, Vector3(0.022, 0.004, 0.215), Vector3(0, 0.0645, -0.025), c.lightened(0.07))
			for i in 4:
				_lathe(st, [Vector2(0.0055, 0.0), Vector2(0.0055, 0.002), Vector2(0.0005, 0.002)], Vector3(0, 0.0665, 0.055 - i * 0.052), Color(0.90, 0.89, 0.86), 8)
		"hub":
			# Tretlager und Kettenblatt auf einem Lappen
			_box(st, Vector3(0.32, 0.004, 0.24), Vector3(0, 0.002, 0), Color(0.45, 0.17, 0.14), Basis(Vector3.UP, 0.08))
			_lathe(st, [Vector2(0.001, 0.010), Vector2(0.098, 0.010), Vector2(0.104, 0.013), Vector2(0.098, 0.016), Vector2(0.075, 0.016), Vector2(0.075, 0.013)], Vector3(0.015, 0, 0.01), Color(0.24, 0.24, 0.25), 26)
			for k in 26:
				var a := TAU * k / 26.0
				_box(st, Vector3(0.010, 0.004, 0.010), Vector3(0.015 + sin(a) * 0.106, 0.013, 0.01 + cos(a) * 0.106), STEEL, Basis(Vector3.UP, a))
			_box(st, Vector3(0.028, 0.018, 0.175), Vector3(-0.045, 0.030, 0.065), STEEL, Basis(Vector3.UP, -0.75))
			_lathe(st, [Vector2(0.026, 0.010), Vector2(0.026, 0.045), Vector2(0.012, 0.045), Vector2(0.012, 0.055), Vector2(0.001, 0.055)], Vector3(0.015, 0, 0.01), STEEL, 6)
			for p: Vector3 in [Vector3(0.12, 0.004, -0.085), Vector3(0.13, 0.004, -0.060), Vector3(0.105, 0.004, -0.070)]:
				_lathe(st, [Vector2(0.008, 0), Vector2(0.008, 0.007), Vector2(0.004, 0.007)], p, STEEL.darkened(0.2), 6)
		"wig":
			# Übungskopf mit halb geschnittenem Haar
			var skin := Color(0.76, 0.60, 0.48)
			_lathe(st, [Vector2(0.001, 0), Vector2(0.075, 0), Vector2(0.070, 0.014), Vector2(0.020, 0.022), Vector2(0.018, 0.075)], Vector3.ZERO, DARK, 14)
			_lathe(st, [Vector2(0.050, 0.070), Vector2(0.046, 0.12), Vector2(0.048, 0.16)], Vector3.ZERO, skin, 12)
			_ball(st, Vector3(0, 0.215, 0.006), Vector3(0.066, 0.092, 0.080), skin, 14)
			_ball(st, Vector3(0, 0.200, 0.088), Vector3(0.010, 0.018, 0.012), skin, 6)
			_ball(st, Vector3(0, 0.243, -0.010), Vector3(0.077, 0.082, 0.086), Color(0.24, 0.13, 0.07), 14)
			for i in 15:
				var a := deg_to_rad(55.0 + i * 18.0)
				var low := 0.085 if i < 8 else 0.135
				_rod(st, Vector3(sin(a) * 0.070, 0.255, cos(a) * 0.076 - 0.010), Vector3(sin(a) * 0.078, low, cos(a) * 0.080 - 0.014), 0.017, Color(0.24, 0.13, 0.07).lightened(0.05 * (i % 3)), 5, 0.009)


static func _blade_thin(st: SurfaceTool, s: float) -> void:
	var c := Color(0.80, 0.81, 0.83)
	var a := Vector3(s * 0.0012, s * 0.010, -0.030)
	var b := Vector3(s * 0.0012, s * -0.004, 0.0)
	var tip := Vector3(s * 0.0012, s * 0.009, 0.095)
	_rod(st, a, b, 0.0040, c, 5)
	_rod(st, b, tip, 0.0046, c, 5, 0.0006)
