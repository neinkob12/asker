class_name PortraitPaint
extends RefCounted
## Gemaltes Brustbild einer Person (Auftrag 56, Strang hud): flächig mit Licht und Schatten wie auf einem Plakat, aus demselben Aussehen
## (`PersonLook.roll`) wie die Figur auf der Straße: Haut, Frisur, Hut, Bart, Brille, Kleidung. Die Stimmung (0 sauer bis 4 bestens, auch
## dazwischen) steckt in Brauen, Lidern, Wangen und Mund. Gezeichnet wird in ein Feld von 200 × 200, der Kopf sitzt um (100, 92).
## Aufrufer ist `HudPortrait` (hält das Bild und zeichnet nur bei Änderungen).

const C := Vector2(100, 92)
const LINE := Color(0.12, 0.06, 0.1)
const RIM := Color(1.0, 0.62, 0.36)                     # Abendlicht von links
const SHADE := Color(0.66, 0.55, 0.72)                  # Schatten: dunkler und kühler
## Hintergrund je Stimmung (oben, unten)
const BACK := [[Color(0.62, 0.1, 0.2), Color(0.24, 0.05, 0.16)], [Color(0.72, 0.3, 0.24), Color(0.28, 0.1, 0.24)], [Color(0.45, 0.3, 0.62), Color(0.18, 0.11, 0.32)],
	[Color(0.95, 0.47, 0.42), Color(0.42, 0.18, 0.48)], [Color(1.0, 0.62, 0.36), Color(0.78, 0.25, 0.5)]]
## je Stimmung: Braue innen (+ tief), Braue außen, Auge offen, Unterlid, Mundwinkel (+ hoch), Mund offen, Mundbreite, Kopf neigen
const MOODS := [[6.5, -3.0, 0.72, 0.28, -5.5, 0.55, 0.92, 0.03], [3.2, -0.5, 0.8, 0.12, -3.2, 0.0, 0.95, 0.015], [0.0, 0.0, 0.95, 0.0, 0.3, 0.0, 1.0, 0.0],
	[-1.2, 0.6, 0.95, 0.14, 4.4, 0.0, 1.12, -0.02], [-2.6, 1.5, 0.86, 0.34, 7.0, 0.85, 1.22, -0.045]]

const SIDES := ["bob", "long", "medium", "wavy", "curly_long", "braids", "pigtails"]

static var _ci: CanvasItem


static func paint(ci: CanvasItem, look: Dictionary, mood := 2.0, blink := 0.0, talk := 0.0) -> void:
	_ci = ci
	var m := _mix(mood)
	var cols: Dictionary = look["colors"]
	var skin: Color = cols["skin"]
	var fem := String(look["sex"]) == "f"
	var hat := String(look["hat"])
	var hair := String(look["hair"])
	var hc: Color = cols["hair"]
	var tilt := float(m[7])
	var head := _head(look)
	var head_xf := Transform2D(tilt, Vector2.ZERO)
	head_xf.origin = Vector2(100, 150) - head_xf * Vector2(100, 150)
	# hinter dem Kopf: langes Haar, Kapuze
	ci.draw_set_transform_matrix(head_xf)
	if hat == "hood_up":
		var hood: Color = cols["top"]
		_fill(_curve([[-54, -8], [-47, -48], [-22, -70], [6, -73], [34, -62], [53, -34], [56, 6], [50, 48], [30, 72], [-32, 72], [-50, 44]]), hood * SHADE)
	elif not hat in ["scarf"]:
		_hair_back(hair, hc, fem)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	_body(look, skin)
	ci.draw_set_transform_matrix(head_xf)
	_neck_shadow(skin)
	# Ohren
	if not (hair in ["bob", "long", "curly_long", "afro"] and fem) and hat not in ["hood_up", "scarf"]:
		for s in [-1.0, 1.0]:
			var tone: Color = skin * (SHADE if s > 0 else Color(0.93, 0.88, 0.9))
			_fill(_curve([[s * 39, -7], [s * 46, -11], [s * 49, -3], [s * 46, 10], [s * 39, 15]]), _solid(tone))
			_fill(_curve([[s * 41, -3], [s * 45, -6], [s * 45, 2], [s * 41, 8]]), _solid(skin * Color(0.62, 0.46, 0.5)))
	# Kopf mit Schattenseite und Lichtkante
	_fill(head, skin)
	_clip(head, _curve([[13, -70], [17, -20], [25, 2], [15, 18], [21, 36], [8, 62], [70, 70], [70, -70]]), _solid(skin * Color(0.82, 0.73, 0.82)))
	_clip(head, _curve([[33, -60], [30, -8], [35, 12], [22, 42], [10, 64], [70, 70], [70, -60]]), _solid(skin * SHADE))
	_clip(head, _curve([[-60, -20], [-34, -14], [-31, 10], [-37, 22], [-60, 24]]), Color(1.0, 0.86, 0.72, 0.16))
	# Wangen
	var warm := Color(0.86, 0.26, 0.26, 0.17 if float(m[4]) > 1.0 or mood < 0.8 else 0.09)
	for s in [-1.0, 1.0]:
		_clip(head, _oval(Vector2(s * 25, 17), 10, 7), warm)
	var old := float(look.get("wrinkle", 0.0))
	_beard_under(look, head, cols["stubble"], hc)
	_wrinkles(old, skin, m)
	_nose(skin, fem, String(look["face"]))
	_mouth(look, m, talk, skin)
	_beard_over(look, hc, m)
	for s in [-1.0, 1.0]:
		_eye(s, look, m, blink, skin)
		_brow(s, m, cols["brow"], fem, hair == "" and old > 0.6)
	if hat != "scarf":
		_hair_front(hair, hc, head, skin, hat != "" and hat != "headphones")
	_glasses(String(look["glasses"]), cols)
	_hat(hat, cols, head)
	# Lichtkante links am Gesicht
	var moved := PackedVector2Array()
	for p in head:
		moved.append(p + Vector2(2.4, 0.8))
	if hat not in ["hood_up", "scarf"] and not (hair in SIDES):
		for rest in Geometry2D.clip_polygons(_only_y(head, 88.0, 134.0), moved):
			_poly(rest, Color(RIM, 0.75))
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


static func background(ci: CanvasItem, mood: float, r: Rect2) -> void:
	var a := clampi(floori(mood), 0, 4)
	var b := mini(a + 1, 4)
	var top: Color = (BACK[a][0] as Color).lerp(BACK[b][0], mood - a)
	var low: Color = (BACK[a][1] as Color).lerp(BACK[b][1], mood - a)
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), PackedColorArray([top, top, low, low]))
	# schräge Lichtbahnen
	for i in 3:
		var x := r.position.x + r.size.x * (0.12 + 0.34 * i)
		var w := r.size.x * 0.13
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x + r.size.y * 0.28, r.position.y), Vector2(x + r.size.y * 0.28 + w, r.position.y), Vector2(x + w, r.end.y), Vector2(x, r.end.y)]), Color(1, 1, 1, 0.05))


# --- Werkzeug ---

static func _mix(mood: float) -> Array:
	mood = clampf(mood, 0.0, 4.0)
	var a := floori(mood)
	var b := mini(a + 1, 4)
	var out: Array = []
	for i in (MOODS[a] as Array).size():
		out.append(lerpf(float(MOODS[a][i]), float(MOODS[b][i]), mood - a))
	return out


static func _solid(c: Color) -> Color:
	return Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0), 1.0)


static func _dark(c: Color, f: float) -> Color:
	return Color(c.r * f, c.g * f * 0.96, minf(c.b * f * 1.06, 1.0))


static func _light(c: Color, f: float) -> Color:
	return c.lerp(Color(1.0, 0.85, 0.7), f)


## Weiche geschlossene Kurve durch die Punkte (Abstand von der Kopfmitte).
static func _curve(raw: Array, sub := 7) -> PackedVector2Array:
	var p: Array = []
	for q in raw:
		p.append(C + Vector2(q[0], q[1]))
	var out := PackedVector2Array()
	var n := p.size()
	for i in n:
		for k in sub:
			out.append((p[i] as Vector2).cubic_interpolate(p[(i + 1) % n], p[(i + n - 1) % n], p[(i + 2) % n], float(k) / sub))
	return out


static func _oval(at: Vector2, rx: float, ry: float, n := 24) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		out.append(C + at + Vector2(cos(TAU * i / n) * rx, sin(TAU * i / n) * ry))
	return out


static func _poly(pts: PackedVector2Array, c: Color) -> void:
	if pts.size() >= 3 and not Geometry2D.triangulate_polygon(pts).is_empty():
		_ci.draw_colored_polygon(pts, c)


static func _fill(pts: PackedVector2Array, c: Color) -> void:
	_poly(pts, c)


## `what` nur innerhalb von `mask`.
static func _clip(mask: PackedVector2Array, what: PackedVector2Array, c: Color) -> void:
	for part in Geometry2D.intersect_polygons(mask, what):
		_poly(part, c)


static func _only_y(pts: PackedVector2Array, y0: float, y1: float) -> PackedVector2Array:
	var box := PackedVector2Array([Vector2(0, y0), Vector2(100, y0), Vector2(100, y1), Vector2(0, y1)])
	var r := Geometry2D.intersect_polygons(pts, box)
	return r[0] if not r.is_empty() else pts


## Strich mit Bauch: an den Enden spitz.
static func _stroke(pts: Array, w: float, c: Color) -> void:
	var line: Array = []
	for i in pts.size() - 1:
		for k in 6:
			line.append((pts[i] as Vector2).cubic_interpolate(pts[i + 1], pts[maxi(i - 1, 0)], pts[mini(i + 2, pts.size() - 1)], k / 6.0))
	line.append(pts[pts.size() - 1])
	var a := PackedVector2Array()
	var b := PackedVector2Array()
	for i in line.size():
		var d: Vector2 = ((line[mini(i + 1, line.size() - 1)] as Vector2) - (line[maxi(i - 1, 0)] as Vector2)).normalized()
		var t := float(i) / (line.size() - 1)
		var h := w * 0.5 * (0.18 + 0.82 * sin(PI * clampf(0.06 + t * 0.88, 0.0, 1.0)))
		a.append(C + line[i] + Vector2(-d.y, d.x) * h)
		b.append(C + line[i] - Vector2(-d.y, d.x) * h)
	b.reverse()
	a.append_array(b)
	_poly(a, c)


# --- Kopf ---

static func _head(look: Dictionary) -> PackedVector2Array:
	var fem := String(look["sex"]) == "f"
	var face := String(look["face"])
	var heavy := String(look["build"]).ends_with("heavy")
	var h: Array
	if fem:
		h = [[0, -50], [23, -46], [37, -27], [39, -4], [36, 14], [28, 33], [13, 47], [0, 50]]
	else:
		h = [[0, -52], [24, -48], [38, -29], [41, -5], [39, 16], [33, 36], [18, 50], [0, 54]]
	if face.ends_with("2"):                       # kantiger
		h[5][0] += 3
		h[6][0] += 4
	elif face.ends_with("3"):                     # schmal, langes Kinn
		h[4][0] -= 2
		h[5][0] -= 4
		h[6][1] += 3
		h[7][1] += 4
	if heavy:
		h[4][0] += 3
		h[5][0] += 6
		h[6][0] += 7
	var pts: Array = h.duplicate()
	for i in range(h.size() - 2, 0, -1):
		pts.append([-float(h[i][0]), h[i][1]])
	return _curve(pts)


static func _neck_shadow(skin: Color) -> void:
	_fill(_curve([[-22, 40], [0, 52], [22, 40], [21, 62], [6, 68], [-18, 60]]), _solid(skin * Color(0.6, 0.48, 0.6)))


static func _eye(s: float, look: Dictionary, m: Array, blink: float, skin: Color) -> void:
	var fem := String(look["sex"]) == "f"
	var open := float(m[2]) * (1.0 - blink)
	var c := Vector2(s * 17.5, 0.5)
	var w := 9.6 if fem else 8.8
	var up := (6.4 if fem else 5.3) * open
	var low := (3.6 if fem else 3.2) * (1.0 - float(m[3])) * maxf(open, 0.1)
	# Augenhöhle
	_fill(_oval(c + Vector2(0, -2.5), 13.0, 8.5), Color(_dark(skin, 0.6), 0.28))
	var lid := _solid(skin * Color(0.84, 0.72, 0.76))
	_fill(_curve([[c.x - s * w, c.y + 1], [c.x - s * 4, c.y - up - 3.4], [c.x + s * 4, c.y - up - 3.2], [c.x + s * w, c.y - 1.2], [c.x, c.y + 1]]), lid)
	if up + low > 1.6:
		var white := _curve([[c.x - s * w, c.y + 1.4], [c.x - s * 4.6, c.y - up * 0.86], [c.x + s * 2, c.y - up], [c.x + s * w, c.y - 0.9], [c.x + s * 4, c.y + low * 0.92], [c.x - s * 4, c.y + low]])
		_fill(white, Color(0.95, 0.92, 0.9))
		var iris: Color = look["colors"]["iris"]
		var eye := c + Vector2(-0.8, -0.8)
		_clip(white, _oval(eye, 5.3, 5.5), _dark(iris, 0.55))
		_clip(white, _oval(eye + Vector2(0, 0.6), 4.3, 4.4), _light(iris, 0.12))
		_clip(white, _oval(eye, 2.3, 2.4), Color(0.03, 0.02, 0.04))
		_clip(white, _curve([[c.x - 11, c.y - 9], [c.x + 11, c.y - 9], [c.x + 11, c.y - up + 1.7], [c.x, c.y - up + 1.5], [c.x - 11, c.y - up + 1.9]]), Color(0.1, 0.05, 0.12, 0.4))
		_clip(white, _oval(eye + Vector2(-1.7, -1.9), 1.25, 1.25), Color.WHITE)
	# Oberlid als kräftiger Strich, bei Frauen mit Wimpern am äußeren Ende
	var y := c.y - up
	_stroke([Vector2(c.x - s * w, c.y + 1.4), Vector2(c.x - s * 4.6, c.y - up * 0.86), Vector2(c.x + s * 2, y), Vector2(c.x + s * (w + (2.2 if fem else 0.4)), c.y - (2.8 if fem else 0.9))], 3.2 if fem else 2.5, LINE)
	_stroke([Vector2(c.x - s * 5, c.y + low + 0.5), Vector2(c.x + s * 1, c.y + low + 1.0), Vector2(c.x + s * 7, c.y + low * 0.5 + 0.6)], 1.1, Color(LINE, 0.45))
	if float(m[3]) > 0.1:
		_stroke([Vector2(c.x - s * 7, c.y + 7), Vector2(c.x, c.y + 8.4), Vector2(c.x + s * 7, c.y + 6)], 1.3, Color(_dark(skin, 0.5), 0.5 * minf(float(m[3]) * 3.0, 1.0)))


static func _brow(s: float, m: Array, color: Color, fem: bool, bushy: bool) -> void:
	var inner := Vector2(s * 8.5, -13.0 + float(m[0]))
	var outer := Vector2(s * 28.5, -11.0 + float(m[1]))
	var mid := Vector2(s * 20.5, -16.5 + float(m[0]) * 0.22 + float(m[1]) * 0.9)
	_stroke([inner, inner.lerp(mid, 0.55) + Vector2(0, -0.6), mid, outer], 3.4 if fem else (6.2 if bushy else 5.0), _dark(color, 0.85))
	if float(m[0]) > 2.0:                          # Zornesfalte
		_stroke([Vector2(s * 3.4, -15), Vector2(s * 2.8, -11), Vector2(s * 3.6, -7)], 1.4, Color(LINE, 0.12 * float(m[0]) * 0.7))


static func _nose(skin: Color, fem: bool, face: String) -> void:
	var w := 7.0 if fem else (9.5 if face.ends_with("2") else 8.2)
	var y := 19.0 if fem else 21.0
	_fill(_curve([[2, -6], [5, 4], [w + 1.0, y - 3], [w * 0.6, y + 1.5], [1, y + 1.5], [3, y - 6], [1, 4]]), Color(_dark(skin, 0.62), 0.62))
	_fill(_curve([[-w, y - 1], [-w * 0.6, y - 4], [0, y - 1.5], [w * 0.6, y - 4], [w, y - 1], [w * 0.5, y + 1.8], [0, y + 3.0], [-w * 0.5, y + 1.8]]), Color(_dark(skin, 0.55), 0.85))
	_fill(_curve([[-3.0, -4], [-1.2, 4], [-0.6, y - 7], [-3.2, y - 4], [-3.6, y - 8]]), Color(1.0, 0.9, 0.8, 0.34))
	for s in [-1.0, 1.0]:
		_fill(_oval(Vector2(s * w * 0.46, y + 0.6), 1.9, 1.1, 12), Color(LINE, 0.8))


static func _mouth(look: Dictionary, m: Array, talk: float, skin: Color) -> void:
	var fem := String(look["sex"]) == "f"
	var lip: Color = look["colors"]["lip"]
	var y := 33.0 if fem else 35.5
	var w := (12.5 if fem else 13.5) * float(m[6])
	var curve := float(m[4])
	var open := maxf(float(m[5]), talk * 0.7) * 6.5
	var corner := y - curve * 0.62
	var mid := y + curve * 0.42
	if open > 0.8:
		var hole := _curve([[-w, corner], [-w * 0.5, lerpf(corner, mid, 0.75) - 1.0], [0, mid - 0.8], [w * 0.5, lerpf(corner, mid, 0.75) - 1.0], [w, corner],
			[w * 0.55, mid + open * 0.85], [0, mid + open * 1.15], [-w * 0.55, mid + open * 0.85]])
		_fill(_grow(hole, 1.6 if fem else 1.0), _solid(lip * Color(0.92, 0.86, 0.9)))
		_fill(hole, Color(0.2, 0.05, 0.08))
		_clip(hole, _curve([[-w, corner - 3], [0, mid - 5], [w, corner - 3], [w * 0.8, mid + open * 0.28], [0, mid + open * 0.5], [-w * 0.8, mid + open * 0.28]]), Color(0.96, 0.94, 0.9))
		_clip(hole, _oval(Vector2(0, mid + open * 1.2), w * 0.45, open * 0.42), Color(0.72, 0.28, 0.3))
		if curve < -3.0:                            # zusammengebissene Zähne
			_clip(hole, _curve([[-w, mid + open * 0.6], [0, mid + open * 0.55], [w, mid + open * 0.6], [w, mid + open * 2], [-w, mid + open * 2]]), Color(0.9, 0.87, 0.84))
			_stroke([Vector2(-w * 0.85, corner + 2.0), Vector2(0, mid + open * 0.55), Vector2(w * 0.85, corner + 2.0)], 1.0, Color(LINE, 0.7))
	else:
		var th := 1.0 if fem else 0.62
		_fill(_curve([[-w * 0.86, corner], [-w * 0.3, mid - 3.4 * th], [0, mid - 2.4 * th], [w * 0.3, mid - 3.4 * th], [w * 0.86, corner], [w * 0.4, mid + 4.2 * th], [0, mid + 5.0 * th], [-w * 0.4, mid + 4.2 * th]]), _solid(lip))
		_stroke([Vector2(-w, corner), Vector2(-w * 0.45, lerpf(corner, mid, 0.8)), Vector2(0, mid), Vector2(w * 0.45, lerpf(corner, mid, 0.8)), Vector2(w, corner)], 2.0, Color(LINE, 0.92))
		_stroke([Vector2(-w * 0.3, mid + 2.6 * th), Vector2(0, mid + 3.0 * th), Vector2(w * 0.25, mid + 2.6 * th)], 1.3, Color(1, 0.85, 0.8, 0.35))
	_stroke([Vector2(-6, y + 9.5 + open), Vector2(0, y + 10.8 + open), Vector2(6, y + 9.5 + open)], 1.8, Color(_dark(skin, 0.55), 0.4))
	if curve > 2.0:                                 # Lachfalten
		for s in [-1.0, 1.0]:
			_stroke([Vector2(s * 12, 20), Vector2(s * (w + 3.5), y - 7), Vector2(s * (w + 4.2), corner + 1)], 1.6, Color(_dark(skin, 0.5), 0.12 * curve * 0.55))


static func _grow(pts: PackedVector2Array, by: float) -> PackedVector2Array:
	var r := Geometry2D.offset_polygon(pts, by, Geometry2D.JOIN_ROUND)
	return r[0] if not r.is_empty() else pts


static func _wrinkles(old: float, skin: Color, m: Array) -> void:
	if old < 0.2:
		return
	var c := Color(_dark(skin, 0.5), 0.5 * old)
	for i in 2:
		_stroke([Vector2(-18, -27.0 - i * 6), Vector2(-4, -29.0 - i * 6), Vector2(16, -27.0 - i * 6)], 1.2, Color(c, c.a * 0.8))
	for s in [-1.0, 1.0]:
		_stroke([Vector2(s * 11, 21), Vector2(s * 15.5, 28), Vector2(s * 16, 36)], 1.6, c)
		_stroke([Vector2(s * 28, 1), Vector2(s * 33, 2.5 - float(m[4]) * 0.3)], 1.2, c)
		_stroke([Vector2(s * 10, 8), Vector2(s * 17, 10.5), Vector2(s * 24, 8)], 1.4, c)


# --- Bart ---

static func _beard_under(look: Dictionary, head: PackedVector2Array, stubble: Color, hc: Color) -> void:
	var b := String(look["beard"])
	var jaw := _curve([[-60, 2], [-37, 8], [-29, 25], [-17, 26], [0, 24], [17, 26], [29, 25], [37, 8], [60, 2], [60, 70], [-60, 70]])
	match b:
		"stubble":
			_clip(head, jaw, Color(_dark(stubble, 0.62), 0.42))
		"beard", "long":
			_clip(_grow(head, 1.6), jaw, _dark(hc, 0.92))
			_clip(head, _curve([[14, 18], [26, 30], [16, 46], [10, 62], [60, 70], [60, 0], [38, 6]]), _dark(hc, 0.7))
		"chinstrap":
			for part in Geometry2D.clip_polygons(jaw, _curve([[-33, -30], [-32, 14], [-24, 36], [0, 45], [24, 36], [32, 14], [33, -30]])):
				_clip(_grow(head, 0.8), part, _dark(hc, 0.9))
		"sideburns":
			for s in [-1.0, 1.0]:
				_clip(_grow(head, 0.8), _curve([[s * 44, -14], [s * 33, -12], [s * 31, 12], [s * 29, 26], [s * 44, 24]]), _dark(hc, 0.9))


static func _beard_over(look: Dictionary, hc: Color, m: Array) -> void:
	var b := String(look["beard"])
	var c := _dark(hc, 0.92)
	var lift := float(m[4]) * 0.35
	if b in ["mustache", "beard", "long", "goatee", "vandyke"]:
		var w := 17.0 if b == "mustache" else 14.0
		_fill(_curve([[0, 25.5], [-7, 24.5], [-w * 0.8, 29 - lift * 0.5], [-w - 1, 35 - lift], [-w * 0.6, 33.4 - lift * 0.3], [0, 31.4], [w * 0.6, 33.4 - lift * 0.3], [w + 1, 35 - lift], [w * 0.8, 29 - lift * 0.5], [7, 24.5]]), c)
		_fill(_curve([[0, 26], [-6, 25.4], [-w * 0.7, 29.6 - lift * 0.5], [-4, 28.2]]), Color(_light(hc, 0.35), 0.4))
	if b in ["goatee", "vandyke"]:
		_fill(_curve([[-10, 43], [0, 45.5], [10, 43], [9, 52], [0, 60 if b == "vandyke" else 56], [-9, 52]]), c)
	if b == "long":
		_fill(_curve([[-30, 34], [-18, 47], [0, 49], [18, 47], [30, 34], [27, 62], [12, 84], [0, 88], [-12, 84], [-27, 62]]), c)
		for x in [-12, -2, 9]:
			_stroke([Vector2(x, 54), Vector2(x * 0.9 + 1, 66), Vector2(x * 0.6, 78)], 1.8, _dark(hc, 0.68))


# --- Haar ---

static func _hair_back(h: String, c: Color, fem: bool) -> void:
	var d := _dark(c, 0.72)
	match h:
		"curly":
			_puff(c, 0.9, 58.0, -18.0, 12, 13.0)
		"long":
			_fill(_curve([[-44, -30], [-49, 6], [-52, 46], [-50, 82], [-20, 88], [22, 88], [51, 80], [52, 44], [48, 4], [44, -30], [0, -58]]), d)
		"wavy", "medium":
			var low := 46.0 if fem else 30.0
			_fill(_curve([[-44, -30], [-50, 2], [-49, low - 12], [-42, low], [-20, low - 4], [20, low - 4], [42, low], [50, low - 14], [49, 0], [44, -30], [0, -60]]), d)
		"bob":
			_fill(_curve([[-45, -28], [-52, 6], [-51, 34], [-43, 45], [-18, 40], [18, 40], [43, 45], [51, 34], [52, 6], [45, -28], [0, -60]]), d)
		"ponytail":
			_fill(_curve([[24, -46], [48, -40], [62, -12], [58, 24], [64, 52], [50, 44], [44, 12], [40, -16]]), d)
			_stroke([Vector2(52, -26), Vector2(55, 0), Vector2(54, 34)], 3.0, _dark(c, 0.95))
		"bun", "manbun":
			_fill(_oval(Vector2(3, -66), 17, 15), d)
			_fill(_oval(Vector2(0, -68), 12, 10), _dark(c, 0.95))
		"afro":
			_puff(c, 0.72, 62.0, -14.0, 14, 15.0)
		"curly_long":
			for s in [-1.0, 1.0]:
				for i in 6:
					_fill(_oval(Vector2(s * (47 - i * 0.6), -20 + i * 17), 15, 14), _dark(c, 0.66 + 0.06 * (i % 2)))
		"pigtails":
			for s in [-1.0, 1.0]:
				_fill(_curve([[s * 38, -30], [s * 58, -26], [s * 70, 2], [s * 64, 34], [s * 54, 30], [s * 52, 4]]), d)
				_fill(_oval(Vector2(s * 45, -27), 5, 5), Color(0.85, 0.25, 0.4))


static func _puff(c: Color, tone: float, r: float, y: float, n: int, blob: float) -> void:
	_fill(_oval(Vector2(0, y), r - blob * 0.5, r - blob * 0.7, 32), _dark(c, tone))
	for i in n:
		var a := PI * (0.9 + 1.2 * i / (n - 1.0))
		_fill(_oval(Vector2(cos(a) * (r - blob), y + sin(a) * (r - blob)), blob, blob, 18), _dark(c, tone + 0.05 * (i % 2)))


## Kappe aus Haar: außen um den Schädel, innen der Haaransatz.
static func _cap(outer: Array, line: Array, c: Color) -> PackedVector2Array:
	var all := outer.duplicate()
	all.append_array(line)
	var pts := _curve(all)
	_fill(pts, c)
	_clip(pts, _curve([[14, -80], [16, -42], [24, -30], [28, 10], [30, 60], [80, 60], [80, -80]]), _dark(c, 0.74))
	return pts


static func _strands(lines: Array, c: Color) -> void:
	for l in lines:
		var p: Array = []
		for q in l:
			p.append(Vector2(q[0], q[1]))
		_stroke(p, 2.0, c)


static func _hair_front(h: String, c: Color, head: PackedVector2Array, skin: Color, under_hat: bool) -> void:
	var base := _dark(c, 0.98)
	var hi := Color(_light(c, 0.35), 0.55)
	var lo := _dark(c, 0.62)
	if under_hat:                                   # nur die Schläfen schauen heraus
		if h in ["", "buzz"]:
			return
		for s in [-1.0, 1.0]:
			var y := 26.0 if h in ["medium", "bob", "long"] else 4.0
			_fill(_curve([[s * 44, -26], [s * 34, -24], [s * 35, -8], [s * 38, y], [s * 47, y - 4], [s * 47, -10]]), base if s < 0 else _dark(c, 0.74))
		return
	var line := [[37, -8], [35, -24], [20, -33], [0, -32], [-20, -33], [-35, -24], [-37, -8]]
	match h:
		"":
			_clip(head, _oval(Vector2(-13, -38), 11, 5), Color(1, 0.95, 0.88, 0.35))
		"balding":
			for s in [-1.0, 1.0]:
				_fill(_curve([[s * 46, 2], [s * 47, -16], [s * 41, -33], [s * 35, -28], [s * 37, -10], [s * 40, 6]]), base if s < 0 else _dark(c, 0.74))
			_clip(head, _oval(Vector2(-12, -39), 12, 5), Color(1, 0.95, 0.88, 0.35))
		"buzz":
			_clip(_grow(head, 0.8), _curve([[-60, -6], [-37, -8], [-35, -25], [-18, -34], [0, -33], [18, -34], [35, -25], [37, -8], [60, -6], [60, -80], [-60, -80]]), Color(skin.lerp(c, 0.72), 1.0))
		"crop":
			_cap([[-42, -4], [-45, -26], [-34, -50], [-12, -59], [12, -59], [34, -50], [45, -26], [42, -4]], [[37, -8], [34, -26], [24, -28], [12, -31], [0, -28], [-12, -31], [-24, -28], [-34, -26], [-37, -8]], base)
			_strands([[[-22, -52], [-20, -42], [-16, -33]], [[-6, -56], [-5, -44], [-3, -32]], [[8, -56], [9, -44], [8, -33]]], lo)
			_strands([[[-32, -44], [-22, -53], [-8, -56]]], hi)
		"short":
			_cap([[-42, -4], [-46, -26], [-36, -52], [-10, -63], [16, -61], [37, -49], [46, -26], [42, -4]], line, base)
			_strands([[[-30, -46], [-14, -55], [6, -57]], [[-24, -40], [-8, -48], [14, -50]]], hi)
			_strands([[[6, -36], [18, -44], [32, -44]]], lo)
		"quiff":
			_cap([[-42, -4], [-45, -26], [-38, -50], [-26, -70], [0, -77], [26, -70], [40, -50], [45, -26], [42, -4]], [[37, -8], [35, -26], [26, -37], [6, -36], [-16, -41], [-32, -32], [-37, -8]], base)
			_strands([[[-26, -44], [-24, -60], [-8, -71]], [[-12, -42], [-8, -58], [8, -70]], [[4, -40], [10, -55], [24, -62]]], lo)
			_strands([[[-32, -46], [-26, -62], [-12, -72]]], hi)
		"slick", "ponytail", "bun", "manbun":
			_cap([[-42, -4], [-45, -26], [-35, -50], [-12, -60], [12, -60], [35, -50], [45, -26], [42, -4]], [[37, -8], [34, -27], [18, -38], [0, -36], [-18, -38], [-34, -27], [-37, -8]], base)
			_strands([[[-28, -32], [-24, -46], [-10, -57]], [[-12, -38], [-8, -49], [0, -58]], [[8, -38], [9, -49], [10, -57]], [[24, -34], [24, -46], [18, -54]]], lo)
			_strands([[[-36, -30], [-30, -46], [-18, -55]]], hi)
		"sidepart", "undercut":
			if h == "undercut":
				_clip(_grow(head, 0.8), _curve([[-60, -4], [-37, -6], [-34, -34], [34, -34], [37, -6], [60, -4], [60, -80], [-60, -80]]), Color(skin.lerp(c, 0.55), 1.0))
				_cap([[-37, -32], [-40, -52], [-20, -68], [10, -70], [36, -56], [39, -34]], [[30, -30], [10, -37], [-12, -40], [-26, -34]], base)
			else:
				_cap([[-42, -4], [-46, -28], [-36, -54], [-10, -65], [18, -62], [39, -48], [46, -24], [42, -2]], [[37, -8], [36, -22], [22, -27], [4, -33], [-16, -44], [-31, -34], [-37, -8]], base)
			_strands([[[-16, -44], [0, -50], [24, -44], [36, -30]], [[-14, -50], [6, -58], [28, -52]]], lo)
			_strands([[[-24, -52], [-6, -61], [14, -61]]], hi)
		"curly", "afro":
			_clip(head, PackedVector2Array([Vector2(-60, -90), Vector2(60, -90), Vector2(60, -24), Vector2(0, -36), Vector2(-60, -24)]), base)      # Ansatz, sonst wirkt die Stirn wie ein Band
			var y := -34.0
			for i in 8:
				var x := -33.0 + i * 9.4
				_fill(_oval(Vector2(x, y - 5.0 + absf(x) * 0.22), 9.5, 9.0, 18), _dark(c, 0.95 if x < 8 else 0.76))
			for q in [[-26, -46], [-8, -54], [-36, -32]]:
				_fill(_oval(Vector2(q[0], q[1]), 4.5, 3.2, 14), Color(hi, 0.35))
		"braids":
			_cap([[-42, 0], [-46, -26], [-36, -50], [-12, -60], [12, -60], [36, -50], [46, -26], [42, 0]], [[36, -10], [33, -28], [16, -38], [0, -44], [-16, -38], [-33, -28], [-36, -10]], base)
			_strands([[[0, -44], [0, -58]]], _dark(skin, 0.8))
			for s in [-1.0, 1.0]:
				for i in 6:
					_fill(_oval(Vector2(s * (45 + (i % 2) * 2.5), 8 + i * 12), 7.5, 7.5, 16), base if s < 0 else _dark(c, 0.76))
				_fill(_oval(Vector2(s * 46, 76), 4.5, 3.5, 12), Color(0.9, 0.7, 0.3))
		"pigtails":
			_cap([[-42, -4], [-46, -26], [-36, -51], [-12, -61], [12, -61], [36, -51], [46, -26], [42, -4]], [[37, -8], [33, -22], [20, -25], [0, -23], [-20, -25], [-33, -22], [-37, -8]], base)
			_strands([[[-18, -52], [-16, -38], [-14, -26]], [[0, -56], [1, -40], [0, -25]], [[16, -52], [16, -38], [14, -26]]], lo)
		"bob":
			_cap([[-47, 34], [-51, 4], [-46, -32], [-30, -56], [0, -64], [30, -56], [46, -32], [51, 4], [47, 34]], [[38, 30], [38, -2], [33, -18], [12, -20], [-12, -20], [-33, -18], [-38, -2], [-38, 30]], base)
			_strands([[[-26, -50], [-24, -34], [-22, -21]], [[-6, -58], [-6, -38], [-7, -21]], [[14, -56], [14, -38], [12, -21]], [[-44, -10], [-45, 10], [-43, 28]]], lo)
			_strands([[[-38, -34], [-26, -50], [-8, -57]]], hi)
		"long", "curly_long", "medium", "wavy":
			var low := 62.0 if h in ["long", "curly_long"] else 20.0
			_cap([[-46, low], [-50, 2], [-46, -32], [-30, -57], [-4, -65], [28, -58], [46, -34], [50, 2], [47, low]], [[41, low - 6], [38, -4], [30, -24], [8, -38], [-8, -46], [-24, -28], [-37, -6], [-40, low - 6]], base)
			_strands([[[-8, -48], [-26, -36], [-40, -12], [-43, minf(low - 8, 30)]], [[-6, -50], [14, -42], [34, -24], [43, 4]]], lo)
			_strands([[[-34, -44], [-20, -55], [-4, -58]], [[-44, -20], [-46, 0], [-44, minf(low - 12, 26)]]], hi)
		_:
			_cap([[-42, -4], [-46, -26], [-36, -52], [-10, -62], [16, -60], [37, -49], [46, -26], [42, -4]], line, base)


# --- Brille, Hut, Kleidung ---

static func _glasses(g: String, cols: Dictionary) -> void:
	if g == "":
		return
	var f: Color = cols["frame"]
	var dark := g in ["shades", "aviator"]
	var glass := Color(0.05, 0.04, 0.08, 0.9) if dark else Color(0.8, 0.9, 1.0, 0.16)
	var w := 2.8 if g in ["thick", "square", "cateye", "shades"] else 1.8
	for s in [-1.0, 1.0]:
		var pts: PackedVector2Array
		match g:
			"round":
				pts = _oval(Vector2(s * 17.5, 1.5), 13, 12.5)
			"aviator":
				pts = _curve([[s * 6, -5], [s * 18, -8], [s * 30, -5], [s * 29, 7], [s * 20, 14], [s * 10, 10]])
			"cateye":
				pts = _curve([[s * 6, -4], [s * 18, -8], [s * 33, -11], [s * 30, 6], [s * 18, 10], [s * 8, 7]])
			_:
				pts = _curve([[s * 5.5, -7], [s * 17, -8.5], [s * 29, -7.5], [s * 30, 1], [s * 27, 10], [s * 17, 11.5], [s * 8, 10], [s * 5, 1]])
		_fill(pts, glass)
		_clip(pts, _curve([[s * 17.5 - 12, 12], [s * 17.5 - 3, -12], [s * 17.5 + 2, -12], [s * 17.5 - 6, 12]]), Color(1, 1, 1, 0.22))
		pts.append(pts[0])
		_ci.draw_polyline(pts, f, w, true)
		_ci.draw_line(C + Vector2(s * 30, -3), C + Vector2(s * 42, -4), f, w, true)
	_ci.draw_polyline(PackedVector2Array([C + Vector2(-5.5, -1), C + Vector2(0, -3), C + Vector2(5.5, -1)]), f, w, true)


static func _hat(h: String, cols: Dictionary, head: PackedVector2Array) -> void:
	if h == "":
		return
	var c: Color = cols["hat"]
	c = Color(maxf(c.r, 0.1), maxf(c.g, 0.1), maxf(c.b, 0.12))
	var c2: Color = cols["hat2"]
	var hi := Color(_light(c, 0.3), 0.5)
	match h:
		"headphones":
			_ci.draw_arc(C + Vector2(0, -14), 49, PI * 1.02, PI * 1.98, 40, c, 6.5, true)
			_ci.draw_arc(C + Vector2(0, -14), 50.5, PI * 1.1, PI * 1.5, 24, hi, 1.8, true)
			for s in [-1.0, 1.0]:
				_fill(_curve([[s * 42, -18], [s * 53, -15], [s * 55, 0], [s * 52, 14], [s * 42, 16]]), c if s < 0 else _dark(c, 0.7))
		"hood_up":
			var ring := _curve([[-51, 40], [-54, 0], [-44, -42], [-18, -63], [6, -66], [30, -56], [47, -30], [52, 4], [48, 42], [34, 58], [38, 10], [33, -22], [16, -42], [-2, -46], [-20, -41], [-35, -18], [-38, 12], [-34, 56]])
			var top: Color = cols["top"]
			_fill(ring, top)
			_clip(ring, _curve([[14, -80], [18, -40], [34, -10], [36, 70], [80, 70], [80, -80]]), _dark(top, 0.7))
			_strands([[[-46, -30], [-26, -54], [0, -60]]], Color(_light(top, 0.3), 0.6))
		"scarf":
			# rund ums Gesicht: unten und oben getrennt, ein Loch lässt sich nicht als eine Fläche füllen
			var upper := _curve([[-46, 26], [-48, -14], [-38, -46], [-14, -62], [14, -62], [38, -46], [48, -14], [46, 26], [35, 24], [33, -10], [22, -30], [0, -36], [-22, -30], [-33, -10], [-35, 24]])
			_fill(_curve([[-46, 22], [-35, 20], [-27, 36], [-12, 50], [0, 53], [12, 50], [27, 36], [35, 20], [46, 22], [44, 52], [34, 76], [0, 84], [-34, 76], [-44, 52]]), _dark(c, 0.88))
			_fill(upper, c)
			_clip(upper, _curve([[16, -80], [20, -40], [32, -10], [34, 40], [80, 40], [80, -80]]), _dark(c, 0.7))
			_strands([[[-42, -24], [-28, -46], [-6, -55]], [[-32, 40], [-16, 58], [10, 64]], [[-40, 30], [-28, 56], [-6, 72]]], hi)
		"beanie":
			var b := _curve([[-44, -18], [-44, -44], [-26, -70], [0, -77], [26, -70], [44, -44], [44, -18], [0, -24]])
			_fill(b, c)
			_clip(b, _curve([[14, -90], [18, -20], [80, -10], [80, -90]]), _dark(c, 0.7))
			var band := _curve([[-46, -12], [-47, -28], [0, -36], [47, -28], [46, -12], [0, -21]])
			_fill(band, _light(c, 0.14))
			for i in 11:
				var x := -40.0 + i * 8
				_stroke([Vector2(x, -15.0 - 6.0 * (1.0 - absf(x) / 46.0)), Vector2(x, -30.0 - 5.0 * (1.0 - absf(x) / 46.0))], 1.6, _dark(c, 0.62))
		"bucket":
			var b := _curve([[-36, -22], [-34, -50], [-26, -64], [0, -68], [26, -64], [34, -50], [36, -22]])
			_fill(b, c)
			_clip(b, _curve([[12, -90], [16, -16], [80, -10], [80, -90]]), _dark(c, 0.72))
			_fill(_curve([[-37, -32], [0, -40], [37, -32], [56, -8], [48, -5], [0, -20], [-48, -5], [-56, -8]]), _light(c, 0.08))
			_fill(_curve([[12, -38], [37, -32], [56, -8], [48, -5], [18, -17]]), _dark(c, 0.76))
			_stroke([Vector2(-37, -33), Vector2(0, -41), Vector2(37, -33)], 2.0, _dark(c, 0.55))
		"beret":
			_fill(_curve([[-44, -24], [-54, -44], [-36, -66], [2, -72], [40, -62], [50, -42], [42, -24], [0, -33]]), c)
			_fill(_curve([[12, -70], [40, -62], [50, -42], [42, -24], [16, -31], [24, -48]]), _dark(c, 0.72))
			_stroke([Vector2(0, -71), Vector2(3, -78)], 3.0, c)
			_strands([[[-46, -46], [-30, -60], [-6, -65]]], hi)
		_:                                          # Kappen aller Art
			var crown := _curve([[-44, -18], [-45, -42], [-30, -66], [0, -73], [30, -66], [45, -42], [44, -18], [0, -27]])
			_fill(crown, c)
			_clip(crown, _curve([[12, -90], [17, -20], [80, -10], [80, -90]]), _dark(c, 0.72))
			_strands([[[0, -73], [-3, -52], [-3, -32]], [[-22, -68], [-28, -48], [-28, -28]]], _dark(c, 0.66))
			_strands([[[-38, -44], [-26, -60], [-8, -67]]], hi)
			if h == "capback":
				_fill(_curve([[-46, -16], [-46, -28], [0, -37], [46, -28], [46, -16], [0, -26]]), c2)
				_fill(_oval(Vector2(0, -38), 11, 7), _dark(cols["skin"], 0.85))
				_stroke([Vector2(-13, -31), Vector2(0, -33), Vector2(13, -31)], 3.4, c2)
			else:
				var peak := _curve([[-42, -24], [0, -36], [42, -24], [48, -10], [26, -13], [0, -16], [-26, -13], [-48, -10]])
				_fill(peak, _dark(c2 if h != "flatcap" else c, 0.95))
				_strands([[[-40, -20], [0, -31], [40, -20]]], hi)
				_clip(head, _curve([[-46, -14], [0, -19], [46, -14], [40, -4], [0, -9], [-40, -4]]), Color(0.1, 0.03, 0.1, 0.32))


static func _body(look: Dictionary, skin: Color) -> void:
	var cols: Dictionary = look["colors"]
	var top := String(look["top"])
	var layer := String(look["layer"])
	var tc: Color = cols["top"]
	tc = Color(maxf(tc.r, 0.1), maxf(tc.g, 0.1), maxf(tc.b, 0.12))
	var fem := String(look["sex"]) == "f"
	var w := 78.0 if fem else 90.0
	if String(look["build"]).ends_with("heavy") or String(look["build"]).ends_with("broad"):
		w += 9.0
	var sh := [[-23, 60], [-44, 69], [-w + 12, 78], [-w, 96], [-w - 4, 125], [w + 4, 125], [w, 96], [w - 12, 78], [44, 69], [23, 60]]
	var body := _curve(sh)
	if top == "tank":
		_fill(body, _dark(skin, 0.96))
		_clip(body, _curve([[18, 50], [30, 130], [120, 130], [120, 50]]), _solid(skin * SHADE))
	else:
		_fill(body, tc)
		_clip(body, _curve([[18, 50], [26, 76], [40, 130], [120, 130], [120, 50]]), _dark(tc, 0.68))
	# Hals
	_fill(_curve([[-20, 30], [-21, 58], [-27, 68], [0, 82], [27, 68], [21, 58], [20, 30]]), _solid(skin * Color(0.86, 0.77, 0.82)))
	_fill(_curve([[6, 44], [20, 36], [21, 58], [27, 68], [8, 80]]), _solid(skin * SHADE))
	match top:
		"tank":
			_fill(_curve([[-34, 66], [-27, 67], [-20, 88], [0, 94], [20, 88], [27, 67], [34, 66], [46, 125], [-46, 125]]), tc)
		"hoodie":
			_fill(_curve([[-26, 56], [-42, 60], [-46, 74], [-24, 90], [0, 95], [24, 90], [46, 74], [42, 60], [26, 56], [20, 74], [0, 84], [-20, 74]]), _light(tc, 0.1))
			_fill(_curve([[26, 56], [42, 60], [46, 74], [24, 90], [6, 95], [8, 83], [20, 74]]), _dark(tc, 0.74))
			for s in [-1.0, 1.0]:
				_stroke([Vector2(s * 11, 88), Vector2(s * 12, 98), Vector2(s * 11, 112)], 2.6, Color(0.92, 0.9, 0.86))
		"shirt", "vest":
			var cc: Color = cols["top2"] if top == "vest" else _light(tc, 0.16)
			if top == "vest":                         # Hemd unter der Weste
				_fill(_curve([[-26, 62], [0, 80], [26, 62], [20, 125], [-20, 125]]), cc)
			for s in [-1.0, 1.0]:
				_fill(PackedVector2Array([C + Vector2(s * 20, 54), C + Vector2(s * 29, 63), C + Vector2(s * 21, 88), C + Vector2(0, 80)]), _light(cc, 0.12) if s < 0 else _dark(cc, 0.8))
			_stroke([Vector2(0, 80), Vector2(0, 100), Vector2(0, 124)], 1.6, _dark(cc, 0.55))
		"coat":
			_fill(_curve([[-22, 64], [0, 78], [22, 64], [18, 125], [-18, 125]]), _light(cols["top2"], 0.1))
			for s in [-1.0, 1.0]:
				_fill(PackedVector2Array([C + Vector2(s * 21, 54), C + Vector2(s * 44, 66), C + Vector2(s * 38, 92), C + Vector2(s * 9, 125), C + Vector2(s * 6, 112), C + Vector2(s * 22, 80)]), _light(tc, 0.12) if s < 0 else _dark(tc, 0.8))
		_:
			var trim := _light(tc, 0.2) if top != "bomber" else _dark(tc, 0.6)
			_stroke([Vector2(-27, 64), Vector2(-17, 77), Vector2(0, 83), Vector2(17, 77), Vector2(27, 64)], 7.0 if top in ["sweater", "bomber"] else 4.6, trim)
			if top == "bomber":
				_stroke([Vector2(0, 84), Vector2(0, 104), Vector2(0, 126)], 2.4, Color(0.75, 0.75, 0.78))
	if layer in ["jacket", "puffer", "hivis"]:
		var lc: Color = cols["layer"]
		lc = Color(maxf(lc.r, 0.11), maxf(lc.g, 0.11), maxf(lc.b, 0.13))
		for s in [-1.0, 1.0]:
			var side := _curve([[s * 24, 58], [s * 48, 68], [s * (w - 6), 77], [s * (w + 4), 98], [s * (w + 8), 126], [s * 17, 126], [s * 22, 96], [s * 27, 76]])
			_fill(side, lc if s < 0 else _dark(lc, 0.7))
			if layer == "puffer":
				for i in 3:
					_clip(side, _curve([[s * 14, 84 + i * 15], [s * 50, 80 + i * 15], [s * 104, 88 + i * 15], [s * 104, 91 + i * 15], [s * 50, 84 + i * 15], [s * 14, 88 + i * 15]]), _dark(lc, 0.55))
			_fill(_curve([[s * 22, 50], [s * 31, 56], [s * 35, 76], [s * 26, 86], [s * 22, 72]]), _light(lc, 0.14) if s < 0 else _dark(lc, 0.85))
	elif layer == "apron":
		_fill(_curve([[-24, 86], [24, 86], [32, 126], [-32, 126]]), cols["layer"])
	if bool(look["scarf"]):
		var a: Color = cols["acc"]
		_fill(_curve([[-32, 54], [-38, 68], [-26, 84], [0, 91], [26, 84], [38, 68], [32, 54], [18, 66], [0, 70], [-18, 66]]), a)
		_fill(_curve([[12, 68], [32, 54], [38, 68], [26, 84], [10, 90]]), _dark(a, 0.7))
		_fill(_curve([[-20, 78], [-4, 84], [-6, 126], [-26, 126]]), _light(a, 0.1))
		_strands([[[-32, 64], [-18, 76], [0, 80]]], _dark(a, 0.6))
	# Abendlicht auf der linken Schulter
	var moved := PackedVector2Array()
	for p in body:
		moved.append(p + Vector2(1.5, 3.0))
	for rest in Geometry2D.clip_polygons(_only_y(body, 150.0, 200.0), moved):
		_poly(rest, Color(RIM, 0.6))
