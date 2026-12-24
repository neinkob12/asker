class_name HelferDing
extends RefCounted
## Werkzeug der Leute vor den Läden (Auftrag 69): Besen, Kanne, Sprühflasche, Eimer, Kehrhaufen. Gebaut aus Drehkörpern und Stangen (`ClerkProps`), einmal je Art.

const WOOD := Color(0.62, 0.45, 0.27)
## Wie kleine Dinge in der rechten Hand liegen
const HOLD := {
	"zigarette": Transform3D(Basis(Vector3(0, 0, 1), Vector3(-0.35, 0.94, 0), Vector3(-0.94, -0.35, 0)), Vector3(-0.030, 0.150, 0.030)),
	"telefon": Transform3D(Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)), Vector3(-0.048, 0.115, 0.0)),
	"tasse": Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0)), Vector3(-0.066, 0.085, -0.045)),
}
static var _made := {}
static var _mat: StandardMaterial3D


static func mesh(kind: String) -> ArrayMesh:
	if _made.has(kind):
		return _made[kind]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		"besen":
			_broom(st)
		"kanne":
			_can(st)
		"flasche":
			_bottle(st)
		"eimer":
			_bucket(st)
		"haufen":
			_heap(st)
		"zigarette":                                         # Filter unten, Glut oben
			ClerkProps._rod(st, Vector3(0, -0.024, 0), Vector3(0, 0.0, 0), 0.0041, Color(0.80, 0.55, 0.28), 8)
			ClerkProps._rod(st, Vector3(0, 0.0, 0), Vector3(0, 0.050, 0), 0.0040, Color(0.94, 0.93, 0.90), 8)
			ClerkProps._rod(st, Vector3(0, 0.050, 0), Vector3(0, 0.056, 0), 0.0039, Color(0.95, 0.30, 0.08), 8)
		"telefon":
			ClerkProps._box(st, Vector3(0.072, 0.150, 0.008), Vector3.ZERO, Color(0.06, 0.06, 0.07))
			ClerkProps._box(st, Vector3(0.066, 0.142, 0.001), Vector3(0, 0, 0.0046), Color(0.13, 0.16, 0.22))
		"tasse":                                             # steht mit dem Boden auf dem Ursprung
			ClerkProps._lathe(st, [Vector2(0.001, 0), Vector2(0.034, 0), Vector2(0.040, 0.012), Vector2(0.041, 0.092), Vector2(0.037, 0.092), Vector2(0.036, 0.078), Vector2(0.001, 0.078)],
				Vector3.ZERO, Color(0.86, 0.84, 0.78), 18)
			var last := Vector3(0.040, 0.074, 0)
			for i in 8:
				var a := PI * (i + 1) / 8.0
				var q := Vector3(0.040 + 0.028 * sin(a), 0.048 + 0.026 * cos(a), 0)
				ClerkProps._rod(st, last, q, 0.0045, Color(0.86, 0.84, 0.78), 6)
				last = q
		"decke":
			_blanket(st)
	st.generate_normals()
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.62
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(_mat)
	_made[kind] = st.commit()
	return _made[kind]


## Stiel entlang +Y, Borsten am Boden, das Brett liegt längs in Z.
static func _broom(st: SurfaceTool) -> void:
	ClerkProps._rod(st, Vector3(0, 0.12, 0), Vector3(0, 1.42, 0), 0.0135, WOOD, 10, 0.012)
	ClerkProps._ball(st, Vector3(0, 1.42, 0), Vector3(0.0125, 0.010, 0.0125), WOOD.darkened(0.1), 10)
	ClerkProps._lathe(st, [Vector2(0.022, 0.105), Vector2(0.020, 0.16), Vector2(0.0145, 0.175)], Vector3.ZERO, Color(0.55, 0.10, 0.09), 12)
	# Brett mit runden Enden
	var n := 14
	for i in n:
		var a := -1.0 + 2.0 * i / n
		var b := -1.0 + 2.0 * (i + 1) / n
		var wa := 0.030 * sqrt(maxf(1.0 - pow(absf(a), 8.0), 0.02))
		var wb := 0.030 * sqrt(maxf(1.0 - pow(absf(b), 8.0), 0.02))
		for s: float in [1.0, -1.0]:
			ClerkProps._quad(st, Vector3(s * wa, 0.078, a * 0.20), Vector3(s * wb, 0.078, b * 0.20), Vector3(s * wb * 0.7, 0.112, b * 0.198), Vector3(s * wa * 0.7, 0.112, a * 0.198), WOOD.darkened(0.12))
		ClerkProps._quad(st, Vector3(wa * 0.7, 0.112, a * 0.198), Vector3(wb * 0.7, 0.112, b * 0.198), Vector3(-wb * 0.7, 0.112, b * 0.198), Vector3(-wa * 0.7, 0.112, a * 0.198), WOOD)
	# Borstenbüschel, jedes ein schmales, leicht gespreiztes Bündel
	var rng := RandomNumberGenerator.new()
	rng.seed = 69
	for i in 19:
		for k in 3:
			var z := (i - 9) * 0.0205
			var x := (k - 1) * 0.017
			var out := Vector3(x * 1.7 + rng.randf_range(-0.006, 0.006), 0.0, z * 1.07 + rng.randf_range(-0.004, 0.004))
			var c := Color(0.20, 0.13, 0.09).lerp(Color(0.38, 0.27, 0.17), rng.randf())
			ClerkProps._rod(st, Vector3(x, 0.08, z), out, 0.0060, c, 5, 0.0085)


## Griff in der Hand (Ursprung), Bauch davor und darunter, Tülle nach vorn.
static func _can(st: SurfaceTool) -> void:
	var tin := Color(0.20, 0.42, 0.30)
	var at := Vector3(0, -0.27, 0.02)
	ClerkProps._lathe(st, [Vector2(0.001, 0), Vector2(0.105, 0.0), Vector2(0.112, 0.02), Vector2(0.104, 0.17), Vector2(0.088, 0.20), Vector2(0.060, 0.205)], at, tin, 20)
	var last := Vector3(0, 0.055, -0.115) + at + Vector3(0, 0.02, 0)
	for i in 9:                                             # Bügel über dem Bauch
		var a := PI * (i + 1) / 9.0
		var q := at + Vector3(0, 0.12 + 0.155 * sin(a), -0.105 * cos(a))
		ClerkProps._rod(st, last, q, 0.0085, tin.darkened(0.2), 8)
		last = q
	ClerkProps._rod(st, at + Vector3(0, 0.045, 0.095), at + Vector3(0, 0.215, 0.33), 0.020, tin, 10, 0.012)
	ClerkProps._rod(st, at + Vector3(0, 0.212, 0.325), at + Vector3(0, 0.238, 0.358), 0.013, tin.lightened(0.1), 12, 0.036)


## Sprühflasche: Boden bei −Y, Düse nach +Z, die Faust sitzt am Hals.
static func _bottle(st: SurfaceTool) -> void:
	var blue := Color(0.16, 0.38, 0.62)
	ClerkProps._lathe(st, [Vector2(0.001, -0.19), Vector2(0.036, -0.19), Vector2(0.038, -0.18), Vector2(0.037, -0.07), Vector2(0.016, -0.02), Vector2(0.014, 0.02)], Vector3.ZERO, blue, 16)
	ClerkProps._lathe(st, [Vector2(0.0385, -0.16), Vector2(0.0385, -0.09)], Vector3.ZERO, Color(0.90, 0.90, 0.86), 16)
	ClerkProps._box(st, Vector3(0.022, 0.030, 0.085), Vector3(0, 0.040, 0.018), Color(0.86, 0.86, 0.84))
	ClerkProps._rod(st, Vector3(0, 0.043, 0.058), Vector3(0, 0.043, 0.076), 0.009, Color(0.75, 0.14, 0.12), 10)
	ClerkProps._rod(st, Vector3(0, 0.030, 0.040), Vector3(0, -0.020, 0.052), 0.005, Color(0.75, 0.14, 0.12), 6)


static func _bucket(st: SurfaceTool) -> void:
	var red := Color(0.62, 0.13, 0.11)
	ClerkProps._lathe(st, [Vector2(0.001, 0.0), Vector2(0.105, 0.0), Vector2(0.142, 0.25), Vector2(0.150, 0.252), Vector2(0.150, 0.262), Vector2(0.138, 0.262), Vector2(0.122, 0.17)], Vector3.ZERO, red, 24)
	ClerkProps._lathe(st, [Vector2(0.124, 0.18), Vector2(0.001, 0.182)], Vector3.ZERO, Color(0.55, 0.62, 0.64), 24)
	var last := Vector3(0.150, 0.245, 0)
	for i in 10:                                            # Henkel liegt schräg auf dem Rand
		var a := PI * (i + 1) / 10.0
		var q := Vector3(0.150 * cos(a), 0.245 + 0.045 * sin(a), 0.150 * sin(a))
		ClerkProps._rod(st, last, q, 0.0032, Color(0.65, 0.65, 0.63), 6)
		last = q


## Decke, an den oberen Ecken gehalten (Ursprung in der Mitte der Oberkante), hängt vor der Bank herunter und wirft Falten.
static func _blanket(st: SurfaceTool) -> void:
	var at := func(i: int, j: int) -> Vector3:
		var u := float(i) / 14.0 - 0.5
		var v := float(j) / 12.0
		return Vector3(u * (0.62 + 0.30 * v), -0.95 * v - 0.05 * sin(PI * (u + 0.5)) * (1.0 - v), 0.05 + 0.045 * sin(u * 21.0) * (0.3 + v) + 0.10 * sin(v * 5.0) * v)
	for i in 14:
		for j in 12:
			var stripe := j % 6 == 1
			ClerkProps._quad(st, at.call(i, j), at.call(i + 1, j), at.call(i + 1, j + 1), at.call(i, j + 1), Color(0.78, 0.74, 0.66) if stripe else Color(0.30, 0.38, 0.52))


## Zusammengefegtes: Staub, Blätter, ein paar Kippen und Zettel.
static func _heap(st: SurfaceTool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6969
	ClerkProps._lathe(st, [Vector2(0.24, 0.001), Vector2(0.17, 0.014), Vector2(0.08, 0.034), Vector2(0.001, 0.042)], Vector3.ZERO, Color(0.27, 0.24, 0.20), 13)
	for i in 34:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 0.25
		var at := Vector3(cos(a) * r, 0.046 * (1.0 - r / 0.26) + 0.006, sin(a) * r)
		var turn := Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5)))
		if i % 6 == 0:
			ClerkProps._rod(st, at, at + turn * Vector3(0.026, 0, 0), 0.0038, Color(0.86, 0.80, 0.68), 6)
		elif i % 11 == 1:
			ClerkProps._quad(st, at + turn * Vector3(-0.03, 0, -0.02), at + turn * Vector3(0.03, 0.006, -0.02), at + turn * Vector3(0.03, 0, 0.02), at + turn * Vector3(-0.03, 0.004, 0.02), Color(0.84, 0.83, 0.78))
		else:
			var c := Color(0.45, 0.30, 0.12).lerp(Color(0.55, 0.46, 0.18), rng.randf())
			var s := rng.randf_range(0.016, 0.032)
			for q: Array in [[Vector3(-s, 0, 0), Vector3(0, 0.004, -s * 0.55), Vector3(s, 0, 0), Vector3(0, 0.004, s * 0.55)]]:
				ClerkProps._quad(st, at + turn * (q[0] as Vector3), at + turn * (q[1] as Vector3), at + turn * (q[2] as Vector3), at + turn * (q[3] as Vector3), c)
