class_name Rooms
extends RefCounted
## Die Innenräume je Art (Auftrag 54, Teil Läden): aus Quadern und Zylindern im Code gebaut, nur solange der Spieler drin ist.
## Jede Funktion bekommt den Wurzelknoten des Raums, den Namen des Ladens und einen Zufall (fest aus der Kennung) und gibt
## {"w", "d", "counter" (Kasse), "clerk" (Standort des Verkäufers), "clerk_yaw"} zurück, alles lokal zur Raummitte.
## Neuer Raum: Funktion `room_<name>` schreiben, in `ROOMS` und in `build` eintragen und `"interior": "<name>"` an der Art in shop_kinds.json.
## Der Verkäufer steht hinter der Theke (kleineres z) und schaut zur Tür (+Z): clerk_yaw = PI.

const K = preload("res://scripts/shops/interiors/kit.gd")
const ROOMS := ["imbiss", "nudel", "kiosk", "baeckerei", "kneipe", "supermarkt", "waschsalon", "cafe"]
const WARM := Color(1.0, 0.82, 0.58)
const COOL := Color(0.86, 0.93, 1.0)


static func has_room(interior: String) -> bool:
	return ROOMS.has(interior)


static func build(interior: String, root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var info := _build(interior, root, title, rng, accent)
	# Füllicht in der Raummitte (Sonne und Mond sind drinnen aus, das Umgebungslicht ist nachts dunkel)
	if not info.is_empty():
		var fill := Color(1.0, 0.9, 0.75) if interior in ["kneipe", "nudel", "baeckerei", "cafe", "imbiss"] else COOL
		K.lamp(root, Vector3(0.0, ShopBalance.ROOM_HEIGHT - 0.5, 0.0), fill, 1.0, maxf(float(info["w"]), float(info["d"])) * 1.4)
	return info


static func _build(interior: String, root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	match interior:
		"imbiss":
			return room_imbiss(root, title, rng, accent)
		"nudel":
			return room_nudel(root, title, rng, accent)
		"kiosk":
			return room_kiosk(root, title, rng, accent)
		"baeckerei":
			return room_baeckerei(root, title, rng, accent)
		"kneipe":
			return room_kneipe(root, title, rng, accent)
		"supermarkt":
			return room_supermarkt(root, title, rng, accent)
		"waschsalon":
			return room_waschsalon(root, title, rng, accent)
		"cafe":
			return room_cafe(root, title, rng, accent)
	return {}


static func _result(w: float, d: float, counter: Vector3, clerk: Vector3) -> Dictionary:
	return {"w": w, "d": d, "counter": counter, "clerk": clerk, "clerk_yaw": PI}


## Namensschild über der Theke
static func _title(root: Node3D, title: String, pos: Vector3, accent: Color, width := 3.0) -> void:
	K.box(root, Vector3(width, 0.5, 0.06), pos, K.mat(accent.darkened(0.45)))
	K.text(root, title, pos + Vector3(0, 0, 0.04), 0.0, 0.0065, Color(0.97, 0.93, 0.82), 54)


static func _board(root: Node3D, pos: Vector3, lines: Array, yaw := 0.0) -> void:
	K.box(root, Vector3(1.6, 1.0, 0.05), pos, K.mat(Color(0.1, 0.12, 0.1)))
	K.text(root, "\n".join(lines), pos + Vector3(0, 0, 0.04), yaw, 0.0042, Color(0.92, 0.92, 0.85), 40)


static func _ceiling_lights(root: Node3D, w: float, d: float, h: float, color: Color, energy: float, nx := 2, nz := 2) -> void:
	for ix in nx:
		for iz in nz:
			var p := Vector3(-w / 2.0 + (float(ix) + 0.5) * w / float(nx), h - 0.04, -d / 2.0 + (float(iz) + 0.5) * d / float(nz))
			K.box(root, Vector3(0.7, 0.05, 0.35), p, K.glow(color, 1.5))
			K.lamp(root, p - Vector3(0, 0.3, 0), color, energy, 6.5)


static func room_imbiss(root: Node3D, title: String, _rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 6.0
	var d := 7.0
	var h := ShopBalance.ROOM_HEIGHT
	K.shell(root, w, d, h, Color(0.86, 0.8, 0.68), Color(0.32, 0.28, 0.26), Color(0.9, 0.9, 0.88))
	var cz := -1.6
	var reg := K.counter(root, Vector3(0.0, 0.0, cz), 4.6, Color(0.55, 0.2, 0.14), Color(0.8, 0.8, 0.78))
	# Kühltheke mit Glas, Spieß hinter der Theke
	K.box(root, Vector3(1.6, 0.5, 0.5), Vector3(-1.3, 1.35, cz + 0.02), K.glow(Color(0.7, 0.88, 0.95), 0.25))
	K.cyl(root, 0.22, 1.0, Vector3(1.0, 1.1, cz - 1.55), K.mat(Color(0.55, 0.3, 0.18)), true)
	K.box(root, Vector3(0.06, 1.0, 0.5), Vector3(0.62, 1.1, cz - 1.55), K.glow(Color(1.0, 0.45, 0.15), 1.6))
	K.box(root, Vector3(4.8, 1.0, 0.5), Vector3(0, 0.5, cz - 1.9), K.mat(Color(0.7, 0.7, 0.72)), true)
	_title(root, title, Vector3(0, 2.55, -d / 2.0 + 0.05), accent, 3.6)
	_board(root, Vector3(-1.9, 1.9, -d / 2.0 + 0.05), ["Döner  6,00", "Dürüm  7,00", "Pommes  3,50", "Ayran  2,00"])
	for i in 3:
		K.table(root, Vector3(-2.2 + i * 2.2, 0.0, 1.9), Vector2(0.7, 0.7), Color(0.75, 0.7, 0.62), true)
		K.stool(root, Vector3(-2.2 + i * 2.2 - 0.5, 0.0, 1.9), accent)
		K.stool(root, Vector3(-2.2 + i * 2.2 + 0.5, 0.0, 1.9), accent)
	_ceiling_lights(root, w, d, h, WARM, 1.5, 2, 2)
	return _result(w, d, reg, Vector3(-0.4, 0.0, cz - 0.95))


static func room_nudel(root: Node3D, title: String, _rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 6.5
	var d := 7.5
	var h := ShopBalance.ROOM_HEIGHT
	K.shell(root, w, d, h, Color(0.42, 0.14, 0.14), Color(0.22, 0.17, 0.14), Color(0.12, 0.09, 0.09))
	var cz := -2.0
	var reg := K.counter(root, Vector3(0.6, 0.0, cz), 4.2, Color(0.2, 0.14, 0.1), Color(0.55, 0.38, 0.22))
	# Küche hinter der Theke: Edelstahl, Wok mit Flamme
	K.box(root, Vector3(4.4, 1.0, 0.6), Vector3(0.6, 0.5, cz - 1.75), K.mat(Color(0.68, 0.7, 0.72)), true)
	K.box(root, Vector3(0.5, 0.06, 0.5), Vector3(-0.6, 1.03, cz - 1.75), K.mat(Color(0.1, 0.1, 0.1)))
	K.box(root, Vector3(0.3, 0.05, 0.3), Vector3(-0.6, 1.08, cz - 1.75), K.glow(Color(0.35, 0.6, 1.0), 2.0))
	_title(root, title, Vector3(0, 2.55, -d / 2.0 + 0.05), accent, 3.8)
	_board(root, Vector3(2.0, 1.9, -d / 2.0 + 0.05), ["Nudelsuppe  9,00", "Gebr. Nudeln  10,00", "Frühlingsrollen  4,50", "Grüner Tee  3,00"])
	# Hocker an der Theke und Tische mit Stühlen, rote Laternen
	for i in 4:
		K.stool(root, Vector3(-0.9 + i * 1.1, 0.0, cz + 0.85), Color(0.15, 0.1, 0.08))
	for i in 2:
		var x := -2.0 + i * 4.0
		K.table(root, Vector3(x, 0.0, 1.6), Vector2(1.2, 0.8), Color(0.5, 0.33, 0.2))
		K.chair(root, Vector3(x - 0.9, 0.0, 1.6), PI / 2.0, Color(0.15, 0.1, 0.08))
		K.chair(root, Vector3(x + 0.9, 0.0, 1.6), -PI / 2.0, Color(0.15, 0.1, 0.08))
	for i in 5:
		var p := Vector3(-2.4 + i * 1.2, h - 0.5, 0.2 + (i % 2) * 1.5)
		K.sphere(root, 0.2, p, K.glow(Color(0.95, 0.22, 0.15), 1.4))
		K.cyl(root, 0.01, 0.4, p + Vector3(0, 0.4, 0), K.mat(Color(0.1, 0.1, 0.1)))
	_ceiling_lights(root, w, d, h, Color(1.0, 0.7, 0.5), 1.2, 2, 2)
	return _result(w, d, reg, Vector3(1.4, 0.0, cz - 0.95))


static func room_kiosk(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 3.6
	var d := 3.4
	var h := 2.8
	K.shell(root, w, d, h, Color(0.78, 0.74, 0.62), Color(0.4, 0.38, 0.34), Color(0.9, 0.9, 0.86))
	var cz := -0.1
	var reg := K.counter(root, Vector3(-0.2, 0.0, cz), 2.4, Color(0.2, 0.34, 0.3), Color(0.8, 0.75, 0.6))
	var pal := [Color(0.85, 0.2, 0.2), Color(0.2, 0.5, 0.85), Color(0.9, 0.75, 0.2), Color(0.25, 0.65, 0.35), Color(0.9, 0.5, 0.15)]
	# Wand mit Flaschen und Süßem hinter der Theke, Kühlschrank mit Glastür an der Seite, Zeitungsständer
	K.shelf(root, Vector3(-0.2, 0.0, -d / 2.0 + 0.2), Vector3(3.0, 2.2, 0.35), 5, rng, pal)
	K.box(root, Vector3(0.7, 1.9, 0.6), Vector3(w / 2.0 - 0.4, 0.95, -0.6), K.mat(Color(0.85, 0.87, 0.9)), true)
	K.box(root, Vector3(0.5, 1.5, 0.04), Vector3(w / 2.0 - 0.4, 1.0, -0.28), K.glow(Color(0.7, 0.9, 1.0), 0.7))
	K.box(root, Vector3(0.12, 1.2, 0.6), Vector3(-w / 2.0 + 0.2, 0.6, 0.9), K.mat(Color(0.65, 0.2, 0.2)), true)
	_title(root, title, Vector3(-0.2, 2.45, -d / 2.0 + 0.05), accent, 2.6)
	_ceiling_lights(root, w, d, h, COOL, 1.3, 1, 1)
	return _result(w, d, reg, Vector3(-0.4, 0.0, cz - 0.8))


static func room_baeckerei(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 5.6
	var d := 5.8
	var h := ShopBalance.ROOM_HEIGHT
	K.shell(root, w, d, h, Color(0.93, 0.87, 0.74), Color(0.55, 0.38, 0.24), Color(0.95, 0.92, 0.86))
	var cz := -0.8
	var reg := K.counter(root, Vector3(0.0, 0.0, cz), 4.2, Color(0.5, 0.32, 0.18), Color(0.85, 0.82, 0.76))
	# Glasvitrine mit Kuchen und Brötchenkörben auf der Theke, Brotregal hinter dem Verkäufer
	K.box(root, Vector3(1.8, 0.45, 0.6), Vector3(-1.1, 1.3, cz), K.glow(Color(0.85, 0.92, 0.95), 0.2))
	for i in 5:
		K.cyl(root, 0.17, 0.12, Vector3(0.2 + i * 0.4 - 0.1, 1.16, cz + 0.12), K.mat(Color(0.7, 0.45, 0.2)))
	var loaf := [Color(0.62, 0.4, 0.18), Color(0.72, 0.5, 0.25), Color(0.5, 0.33, 0.15), Color(0.85, 0.7, 0.4)]
	K.shelf(root, Vector3(-0.6, 0.0, -d / 2.0 + 0.2), Vector3(3.8, 2.2, 0.35), 4, rng, loaf)
	K.box(root, Vector3(0.5, 0.5, 0.45), Vector3(1.9, 1.3, -d / 2.0 + 0.4), K.mat(Color(0.2, 0.2, 0.22)))     # Kaffeemaschine
	_title(root, title, Vector3(0, 2.6, -d / 2.0 + 0.05), accent, 3.2)
	for i in 2:
		K.table(root, Vector3(-1.6 + i * 3.2, 0.0, 1.6), Vector2(0.8, 0.8), Color(0.82, 0.72, 0.55))
		K.chair(root, Vector3(-1.6 + i * 3.2 - 0.6, 0.0, 1.6), PI / 2.0, Color(0.4, 0.28, 0.18))
		K.chair(root, Vector3(-1.6 + i * 3.2 + 0.6, 0.0, 1.6), -PI / 2.0, Color(0.4, 0.28, 0.18))
	_ceiling_lights(root, w, d, h, WARM, 1.4, 2, 2)
	return _result(w, d, reg, Vector3(0.9, 0.0, cz - 0.95))


static func room_kneipe(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 7.0
	var d := 9.0
	var h := ShopBalance.ROOM_HEIGHT
	K.shell(root, w, d, h, Color(0.46, 0.3, 0.19), Color(0.28, 0.2, 0.14), Color(0.22, 0.16, 0.12))
	# Tresen quer an der Rückwand, Zapfhähne, Gläser, Flaschenregal
	var cz := -2.6
	var reg := K.counter(root, Vector3(0.0, 0.0, cz), 5.4, Color(0.25, 0.14, 0.08), Color(0.42, 0.26, 0.14))
	for i in 3:
		K.cyl(root, 0.025, 0.28, Vector3(-0.8 + i * 0.3, 1.2, cz + 0.05), K.mat(Color(0.8, 0.8, 0.82)))
	for i in 6:
		K.cyl(root, 0.045, 0.14, Vector3(-1.6 + i * 0.28, 1.14, cz + 0.2), K.glow(Color(0.95, 0.78, 0.25), 0.5))
	var bottles := [Color(0.2, 0.45, 0.25), Color(0.55, 0.3, 0.12), Color(0.75, 0.7, 0.55), Color(0.3, 0.2, 0.1)]
	K.shelf(root, Vector3(0.0, 0.0, -d / 2.0 + 0.2), Vector3(5.2, 2.3, 0.35), 4, rng, bottles)
	_title(root, title, Vector3(0, 2.7, -d / 2.0 + 0.4), accent, 3.6)
	# Hocker am Tresen, Tische und Stühle, Fässer
	for i in 6:
		K.stool(root, Vector3(-2.0 + i * 0.8, 0.0, cz + 0.85), Color(0.35, 0.12, 0.1))
	for r in 2:
		for c in 2:
			var x := -2.0 + c * 4.0
			var z := 0.6 + r * 2.4
			K.table(root, Vector3(x, 0.0, z), Vector2(1.2, 0.9), Color(0.45, 0.3, 0.17))
			K.chair(root, Vector3(x - 0.9, 0.0, z), PI / 2.0, Color(0.3, 0.18, 0.1))
			K.chair(root, Vector3(x + 0.9, 0.0, z), -PI / 2.0, Color(0.3, 0.18, 0.1))
	K.cyl(root, 0.35, 0.8, Vector3(3.0, 0.4, -3.5), K.mat(Color(0.4, 0.25, 0.12)), true)
	K.cyl(root, 0.35, 0.8, Vector3(-3.0, 0.4, -3.5), K.mat(Color(0.4, 0.25, 0.12)), true)
	for i in 4:
		var p := Vector3(-2.6 + i * 1.75, h - 0.9, -0.5 + (i % 2) * 3.0)
		K.cyl(root, 0.18, 0.25, p, K.glow(Color(1.0, 0.7, 0.35), 1.2))
		K.lamp(root, p - Vector3(0, 0.3, 0), Color(1.0, 0.72, 0.42), 1.8, 7.0)
	return _result(w, d, reg, Vector3(0.3, 0.0, cz - 0.95))


static func room_supermarkt(root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 8.0
	var d := 9.0
	var h := ShopBalance.ROOM_HEIGHT
	K.shell(root, w, d, h, Color(0.78, 0.78, 0.74), Color(0.5, 0.5, 0.48), Color(0.84, 0.84, 0.84))
	var pal := [Color(0.85, 0.25, 0.2), Color(0.95, 0.8, 0.25), Color(0.25, 0.55, 0.85), Color(0.3, 0.7, 0.4), Color(0.9, 0.55, 0.2), Color(0.8, 0.8, 0.82)]
	# Regalgänge (Länge in z), Kühlwand hinten, Kasse links vorn
	for i in 3:
		K.shelf(root, Vector3(-2.4 + i * 2.2, 0.0, -0.4), Vector3(0.5, 1.7, 5.0), 4, rng, pal, PI / 2.0 * (1 if i % 2 == 0 else -1))
	K.box(root, Vector3(w - 0.4, 2.0, 0.6), Vector3(0, 1.0, -d / 2.0 + 0.4), K.mat(Color(0.8, 0.84, 0.88)), true)
	K.box(root, Vector3(w - 1.0, 1.6, 0.04), Vector3(0, 1.0, -d / 2.0 + 0.72), K.glow(Color(0.75, 0.92, 1.0), 0.5))
	var reg := K.counter(root, Vector3(-2.6, 0.0, 2.9), 2.0, Color(0.25, 0.3, 0.35), Color(0.85, 0.85, 0.85))
	K.box(root, Vector3(1.8, 0.04, 0.9), Vector3(-2.6, 1.02, 2.0), K.mat(Color(0.1, 0.1, 0.1)))    # Förderband
	_title(root, title, Vector3(2.0, 2.6, -d / 2.0 + 0.06), accent, 3.6)
	K.box(root, Vector3(2.4, 0.7, 0.8), Vector3(2.8, 0.35, 2.8), K.mat(Color(0.8, 0.6, 0.3)), true)   # Obstkisten
	_ceiling_lights(root, w, d, h, COOL, 1.6, 3, 3)
	return _result(w, d, reg, Vector3(-2.6, 0.0, 3.85))


static func room_waschsalon(root: Node3D, title: String, _rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 6.0
	var d := 8.0
	var h := ShopBalance.ROOM_HEIGHT
	K.shell(root, w, d, h, Color(0.68, 0.77, 0.83), Color(0.5, 0.53, 0.56), Color(0.82, 0.85, 0.88))
	# Reihen weißer Maschinen an den Seitenwänden, Trockner übereinander an der Rückwand
	for side in [-1, 1]:
		for i in 5:
			var p := Vector3(side * (w / 2.0 - 0.35), 0.45, -2.2 + i * 0.75 + (0.4 if i > 1 else 0.0))
			K.box(root, Vector3(0.65, 0.9, 0.65), p, K.mat(Color(0.93, 0.94, 0.96)), true)
			K.cyl(root, 0.24, 0.05, p + Vector3(-side * 0.33, 0.1, 0.0), K.glow(Color(0.2, 0.45, 0.7), 0.7)).rotation.z = PI / 2.0
	for i in 4:
		K.box(root, Vector3(0.75, 1.9, 0.7), Vector3(-1.4 + i * 0.95, 0.95, -d / 2.0 + 0.4), K.mat(Color(0.88, 0.89, 0.92)), true)
		K.cyl(root, 0.27, 0.05, Vector3(-1.4 + i * 0.95, 1.2, -d / 2.0 + 0.76), K.glow(Color(0.25, 0.5, 0.75), 0.7)).rotation.x = PI / 2.0
	# Tresen mit Wechselautomat vorn rechts, Bank und Falttisch
	var reg := K.counter(root, Vector3(1.2, 0.0, 1.8), 1.8, Color(0.25, 0.4, 0.55), Color(0.85, 0.88, 0.9))
	K.table(root, Vector3(-0.9, 0.0, 0.8), Vector2(1.6, 0.9), Color(0.8, 0.82, 0.84))
	K.box(root, Vector3(1.6, 0.06, 0.4), Vector3(-0.9, 0.45, 2.3), K.mat(Color(0.45, 0.35, 0.25)), true)
	_title(root, title, Vector3(0, 2.6, -d / 2.0 + 0.06), accent, 3.4)
	_ceiling_lights(root, w, d, h, COOL, 1.7, 2, 3)
	return _result(w, d, reg, Vector3(1.2, 0.0, 0.9))


static func room_cafe(root: Node3D, title: String, _rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	var w := 5.6
	var d := 6.6
	var h := ShopBalance.ROOM_HEIGHT
	K.shell(root, w, d, h, Color(0.82, 0.76, 0.66), Color(0.42, 0.3, 0.22), Color(0.92, 0.9, 0.86))
	var cz := -1.8
	var reg := K.counter(root, Vector3(-0.4, 0.0, cz), 3.4, Color(0.3, 0.2, 0.14), Color(0.88, 0.85, 0.8))
	K.box(root, Vector3(0.5, 0.45, 0.4), Vector3(-1.4, 1.32, cz - 0.1), K.mat(Color(0.7, 0.7, 0.72)))     # Espressomaschine
	K.box(root, Vector3(1.2, 0.4, 0.5), Vector3(0.6, 1.28, cz + 0.05), K.glow(Color(0.9, 0.93, 0.95), 0.2))  # Kuchenvitrine
	K.box(root, Vector3(2.4, 1.0, 0.04), Vector3(-0.4, 1.8, -d / 2.0 + 0.04), K.mat(Color(0.1, 0.13, 0.12)))
	K.text(root, "Kaffee  3,20\nKuchen  4,20", Vector3(-0.4, 1.8, -d / 2.0 + 0.08), 0.0, 0.005, Color(0.95, 0.95, 0.9), 44)
	_title(root, title, Vector3(-0.4, 2.65, -d / 2.0 + 0.05), accent, 3.0)
	for i in 3:
		var p := Vector3(-1.7 + i * 1.7, 0.0, 1.1 + (i % 2) * 1.5)
		K.table(root, p, Vector2(0.8, 0.8), Color(0.8, 0.72, 0.58))
		K.chair(root, p + Vector3(-0.6, 0, 0), PI / 2.0, Color(0.32, 0.4, 0.3))
		K.chair(root, p + Vector3(0.6, 0, 0), -PI / 2.0, Color(0.32, 0.4, 0.3))
	for p in [Vector3(-2.4, 0.0, 2.6), Vector3(2.4, 0.0, -1.0)]:
		K.cyl(root, 0.2, 0.5, p + Vector3(0, 0.25, 0), K.mat(Color(0.55, 0.3, 0.2)), true)
		K.sphere(root, 0.35, p + Vector3(0, 0.85, 0), K.mat(Color(0.2, 0.5, 0.25)))
	for i in 3:
		var p := Vector3(-1.7 + i * 1.7, h - 0.8, 1.1 + (i % 2) * 1.5)
		K.cyl(root, 0.16, 0.2, p, K.glow(Color(1.0, 0.8, 0.5), 1.3))
		K.lamp(root, p - Vector3(0, 0.25, 0), WARM, 1.0, 5.5)
	return _result(w, d, reg, Vector3(0.1, 0.0, cz - 0.95))
