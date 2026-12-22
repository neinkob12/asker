class_name HomeBuilder
extends RefCounted
## Baut Tor, Hof und Hülle der Wohnung (Auftrag 56, Strang `wohnung`): alles in lokalen Metern (siehe HomeBalance). `outside` steht immer
## (Tor, Mauer, feste Körper, Türen), `shell` und die Einrichtung (HomeRooms) entstehen erst in der Nähe.

const B := preload("res://scripts/home/home_balance.gd")
const M := preload("res://scripts/finds/finds_models.gd")
const Y := HomeBalance.FLOOR_Y
const GROUND := 0.14
const SILVER := Color(0.66, 0.68, 0.71)
const STEEL := Color(0.42, 0.44, 0.47)
const WALL := Color(0.86, 0.82, 0.74)
const HALL := Color(0.82, 0.79, 0.68)

const GATE_H := 2.6
const FOOT_LEAF := 1.5                   # Breite des Flügels für Fußgänger; der andere nimmt den Rest der Öffnung


## Lage des lokalen Systems in der Welt aus placement["home"].
static func frame(home: Dictionary) -> Transform3D:
	var ax: Array = home["ax"]
	var x := Vector3(float(ax[0]), 0.0, -float(ax[1])).normalized()
	return Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), Vector3(float(home["x"]), 0.0, -float(home["y"])))


static func body(parent: Node3D, node_name: String) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = node_name
	b.collision_layer = 1
	b.collision_mask = 0
	parent.add_child(b)
	return b


static func batch_node(b: RoomBatch, parent: Node3D, node_name: String, shadows := true) -> MeshInstance3D:
	var mi := b.commit(parent)
	if mi == null:
		return null
	mi.name = node_name
	mi.layers = 1
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func text(parent: Node3D, txt: String, pos: Vector3, yaw: float, pixel: float, color: Color, shaded := true) -> Label3D:
	var l := Label3D.new()
	l.text = txt
	l.font_size = 48
	l.pixel_size = pixel
	l.modulate = color
	l.outline_size = 0
	l.shaded = shaded
	l.double_sided = false
	l.position = pos
	l.rotation.y = yaw
	l.visibility_range_end = 22.0
	parent.add_child(l)
	return l


## Netz aus den Kleinteilen des Systems `finds` (Flaschen, Kartons, Matratze …): [[Teil, Ort, Drehung, Größe], …]
static func litter(parent: Node3D, key: String, list: Array, reach := 60.0) -> MeshInstance3D:
	if not M.load_all():
		return null
	var there := list.filter(func(e: Array) -> bool: return M.parts.has(e[0]))
	if there.is_empty():
		return null
	var mi := MeshInstance3D.new()
	mi.name = key
	mi.mesh = M.merged(key, there)
	mi.visibility_range_end = reach
	parent.add_child(mi)
	return mi


# ====================================================================================================== Draußen

## Mauer, Tor, Haustür, feste Körper der Wände, Dinge im Hof. Gibt {foot, wide, door, lights} zurück.
static func outside(root: Node3D, home: Dictionary) -> Dictionary:
	var out := {}
	var gx := float(home["gate_x"])
	var z0 := float(home["gate"][0])
	var z1 := float(home["gate"][1])
	var lot := float(home["lot"][1])
	var fixed := body(root, "Hofkoerper")
	var sh := HomeShell.new()
	# Mauer zur Straße, zwei Stücke mit Abdeckplatte
	for part: Array in [[0.02, z0 - 0.14], [z1 + 0.14, lot + 0.1]]:
		sh.box(Vector3(gx - 0.16, 0.0, part[0]), Vector3(gx + 0.16, 2.95, part[1]), HomeShell.P.CONCRETE, Color(0.7, 0.67, 0.6))
		sh.box(Vector3(gx - 0.22, 2.95, part[0]), Vector3(gx + 0.22, 3.04, part[1]), HomeShell.P.CONCRETE, Color(0.45, 0.44, 0.42))
		HomeShell.solid(fixed, Vector3(gx - 0.16, 0.0, part[0]), Vector3(gx + 0.16, 3.6, part[1]))
	# Hofpflaster 6 mm über dem Gehwegbelag
	sh.box(Vector3(gx + 0.1, 0.05, 0.0), Vector3(-5.5, GROUND + 0.006, lot), HomeShell.P.PAVING, Color(0.47, 0.44, 0.41))
	sh.box(Vector3(-5.5, 0.05, -0.02), Vector3(16.6, GROUND + 0.006, 5.3), HomeShell.P.PAVING, Color(0.47, 0.44, 0.41))
	sh.commit(root, "Hofmauer")

	var b := RoomBatch.new()
	# Torpfosten und Sturz aus Stahl
	for z: float in [z0 - 0.07, z1 + 0.07]:
		b.box(Vector3(0.16, 2.95, 0.14), Vector3(gx, 1.475, z), STEEL)
	b.box(Vector3(0.16, 0.18, z1 - z0 + 0.28), Vector3(gx, 3.04, (z0 + z1) * 0.5), STEEL)
	HomeShell.solid(fixed, Vector3(gx - 0.08, 2.95, z0), Vector3(gx + 0.08, 3.13, z1))
	# Klingelkasten und Hausnummer an der Mauer links vom Tor
	b.box(Vector3(0.04, 0.42, 0.3), Vector3(gx - 0.18, 1.42, 1.15), Color(0.72, 0.73, 0.75))
	for k in 4:
		b.box(Vector3(0.02, 0.045, 0.15), Vector3(gx - 0.205, 1.55 - k * 0.09, 1.11), Color(0.93, 0.92, 0.86), 0.12)
		b.cyl(0.014, 0.014, 0.012, Vector3(gx - 0.205, 1.55 - k * 0.09, 1.24), Color(0.25, 0.25, 0.27), 0.0, 6)
	b.box(Vector3(0.02, 0.24, 0.34), Vector3(gx - 0.175, 2.12, 1.15), Color(0.08, 0.16, 0.42))
	text(root, B.HOUSE_NUMBER, Vector3(gx - 0.19, 2.12, 1.15), -PI * 0.5, 0.0032, Color(0.95, 0.95, 0.92), false)
	# Vordach mit Lampe über der Haustür, Tritt, Klingel
	b.box(Vector3(1.5, 0.07, 0.75), Vector3(1.62, 2.55, 0.36), Color(0.3, 0.3, 0.32))
	b.box(Vector3(0.26, 0.09, 0.14), Vector3(1.62, 2.44, 0.12), Color(1.0, 0.86, 0.62), 2.2)
	b.box(Vector3(1.3, 0.04, 0.5), Vector3(1.62, GROUND + 0.02, 0.25), Color(0.4, 0.39, 0.37))
	b.box(Vector3(0.16, 0.24, 0.03), Vector3(2.42, 1.42, 0.015), Color(0.72, 0.73, 0.75))
	# Fensterbänke, Fallrohr
	for k: String in ["window_a", "window_b", "bath_window"]:
		var o: Array = home["openings"][k]
		b.box(Vector3(float(o[1]) - float(o[0]) + 0.12, 0.05, 0.16), Vector3((float(o[0]) + float(o[1])) * 0.5, float(o[2]) - 0.02, 0.05), Color(0.6, 0.58, 0.54))
	b.cyl(0.05, 0.05, 3.7, Vector3(0.35, GROUND, 0.1), Color(0.45, 0.46, 0.47), 0.0, 8)
	# Rinne und Gully in der Hofmitte
	b.box(Vector3(20.0, 0.012, 0.22), Vector3(-5.0, GROUND + 0.004, 4.4), Color(0.24, 0.24, 0.24))
	b.box(Vector3(0.4, 0.02, 0.4), Vector3(3.2, GROUND + 0.008, 4.4), Color(0.13, 0.13, 0.14))
	# Wandlampe hinten im Hof
	b.box(Vector3(0.12, 0.1, 0.2), Vector3(12.5, 2.9, 0.06), Color(1.0, 0.86, 0.62), 1.8)
	_yard_stuff(root, b, fixed)
	batch_node(b, root, "Hofteile")

	# Wände des Hauses im Erdgeschoss (nur Kollision, das Bild macht `shell`)
	for w: Array in walls(home):
		for part: Array in HomeShell.wall_boxes(w[0], w[1], int(w[2]), w[3]):
			HomeShell.solid(fixed, part[0], part[1])
	HomeShell.solid(fixed, Vector3(0.0, -0.1, -5.0), Vector3(9.3, Y, -0.0))
	HomeShell.solid(fixed, Vector3(0.0, B.HALL_H, -5.0), Vector3(B.FLAT_X0, B.HALL_H + 0.2, 0.0))
	HomeShell.solid(fixed, Vector3(B.HALL_X, B.FLAT_H, -5.0), Vector3(9.3, B.FLAT_H + 0.2, 0.0))
	for k: String in ["window_a", "window_b", "bath_window"]:
		var o: Array = home["openings"][k]
		HomeShell.solid(fixed, Vector3(float(o[0]), float(o[2]), -0.16), Vector3(float(o[1]), float(o[3]), -0.1))
	for st: Array in stairs():
		HomeShell.solid(fixed, st[0], st[1])
	HomeShell.solid(fixed, Vector3(1.19, Y + 1.62, -4.85), Vector3(1.24, Y + 2.6, -3.6))      # Geländer am Podest

	# Tor: schmaler Flügel für Fußgänger, breiter Flügel dazu fürs Auto; beide schwingen in den Hof
	var foot := HomeDoor.new()
	foot.name = "TorTuer"
	foot.title = "Tor"
	foot.position = Vector3(gx, GROUND + 0.04, z0)
	foot.rotation.y = -PI * 0.5
	root.add_child(foot)
	foot.build(FOOT_LEAF, GATE_H, 1.0, 100.0, 0.08)
	foot.speed = 1.5
	foot.sound = "gate"
	_leaf(foot, FOOT_LEAF, true)
	var wide := HomeDoor.new()
	wide.name = "TorBreit"
	wide.title = "Ganzes Tor"
	wide.position = Vector3(gx, GROUND + 0.04, z1)
	wide.rotation.y = -PI * 0.5
	root.add_child(wide)
	wide.build(z1 - z0 - FOOT_LEAF, GATE_H, -1.0, -96.0, 0.08)
	wide.speed = B.GATE_SPEED
	wide.sound = "gate"
	_leaf(wide, z1 - z0 - FOOT_LEAF, false)
	out["foot"] = foot
	out["wide"] = wide

	# Haustür: Holz mit Glasfeld, schwingt nach innen
	var od: Array = home["openings"]["house_door"]
	var door := HomeDoor.new()
	door.name = "Haustuer"
	door.title = "Haustür"
	door.position = Vector3(float(od[1]) - 0.03, Y + 0.01, -0.12)
	root.add_child(door)
	door.build(float(od[1]) - float(od[0]) - 0.06, float(od[3]) - Y - 0.04, -1.0, -88.0)
	door_blade(door, Color(0.19, 0.29, 0.24), true)
	out["door"] = door
	out["lights"] = [_yard_light(root, Vector3(1.62, 2.35, 0.55), 8.0), _yard_light(root, Vector3(12.5, 2.75, 0.5), 9.0), _yard_light(root, Vector3(gx + 0.5, 2.7, 1.1), 7.0)]
	return out


static func _yard_light(root: Node3D, pos: Vector3, reach: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = Color(1.0, 0.8, 0.55)
	l.omni_range = reach
	l.light_energy = 0.0
	l.shadow_enabled = false
	l.visible = false
	root.add_child(l)
	return l


## Ein Torflügel aus verzinktem Stahl: Rahmen, senkrechte Lamellen, Schloss, am breiten Flügel ein Schild.
static func _leaf(door: HomeDoor, w: float, foot: bool) -> void:
	var b := RoomBatch.new()
	var s := door.side
	var h := GATE_H
	for x: float in [0.04, w - 0.04]:
		b.box(Vector3(0.08, h, 0.07), Vector3(s * x, h * 0.5, 0), SILVER.darkened(0.12))
	for y: float in [0.05, h * 0.5, h - 0.05]:
		b.box(Vector3(w, 0.09, 0.066), Vector3(s * w * 0.5, y, 0), SILVER.darkened(0.12))
	var n := int((w - 0.16) / 0.155)
	var pitch := (w - 0.16) / float(n)
	for i in n:
		var tone := SILVER if i % 2 == 0 else SILVER.darkened(0.06)
		b.box(Vector3(pitch - 0.012, h - 0.16, 0.024), Vector3(s * (0.08 + (i + 0.5) * pitch), h * 0.5, 0.0), tone)
	for y: float in [0.35, h - 0.4]:
		b.cyl(0.045, 0.045, 0.2, Vector3(0.0, y, 0), STEEL, 0.0, 8)
	if foot:
		for z: float in [-1.0, 1.0]:
			b.box(Vector3(0.09, 0.26, 0.02), Vector3(s * (w - 0.13), 1.08, z * 0.045), Color(0.25, 0.26, 0.28))
			b.box(Vector3(0.16, 0.025, 0.03), Vector3(s * (w - 0.18), 1.13, z * 0.085), Color(0.12, 0.12, 0.13))
	else:
		b.box(Vector3(0.04, 0.7, 0.05), Vector3(s * (w - 0.05), 0.4, 0.06), STEEL.darkened(0.3))     # Bodenriegel
		for side: float in [-1.0, 1.0]:
			b.box(Vector3(0.62, 0.42, 0.015), Vector3(s * w * 0.5, 1.6, side * 0.045), Color(0.92, 0.92, 0.9))
			text(door, "Einfahrt\nfreihalten!", Vector3(s * w * 0.5, 1.6, side * 0.056), 0.0 if side > 0.0 else PI, 0.0026, Color(0.65, 0.08, 0.07), true)
	batch_node(b, door, "Blatt")


## Türblatt mit Klinke; `glass`: Glasfeld oben.
static func door_blade(door: HomeDoor, color: Color, glass := false) -> void:
	var b := RoomBatch.new()
	var w := door.width
	var h := door.height
	var s := door.side
	if glass:
		b.box(Vector3(w, h * 0.45, 0.045), Vector3(s * w * 0.5, h * 0.225, 0), color)
		b.box(Vector3(w, 0.14, 0.045), Vector3(s * w * 0.5, h - 0.07, 0), color)
		for x: float in [0.07, w - 0.07]:
			b.box(Vector3(0.14, h * 0.55, 0.044), Vector3(s * x, h * 0.7, 0), color)
		b.box(Vector3(w - 0.28, h * 0.49, 0.012), Vector3(s * w * 0.5, h * 0.68, 0), Color(0.55, 0.63, 0.62), 0.1)
		b.box(Vector3(0.03, h * 0.49, 0.03), Vector3(s * w * 0.5, h * 0.68, 0), color)
	else:
		b.box(Vector3(w, h, 0.04), Vector3(s * w * 0.5, h * 0.5, 0), color)
		for z: float in [-0.022, 0.022]:
			b.box(Vector3(w - 0.24, h * 0.36, 0.01), Vector3(s * w * 0.5, h * 0.74, z), color.darkened(0.1))
			b.box(Vector3(w - 0.24, h * 0.32, 0.01), Vector3(s * w * 0.5, h * 0.28, z), color.darkened(0.1))
	for z: float in [-1.0, 1.0]:
		b.box(Vector3(0.035, 0.17, 0.012), Vector3(s * (w - 0.07), 1.0, z * 0.028), Color(0.66, 0.6, 0.45))
		b.box(Vector3(0.12, 0.02, 0.02), Vector3(s * (w - 0.11), 1.03, z * 0.05), Color(0.7, 0.64, 0.48))
	batch_node(b, door, "Blatt")


## Mülltonnen, Sperrmüllecke, ein altes Rad: nicht viel.
static func _yard_stuff(root: Node3D, b: RoomBatch, fixed: StaticBody3D) -> void:
	# Tonnen an der rechten Wand der Baulücke: grau, grau, blau, gelb, braun
	var colors := [Color(0.2, 0.21, 0.22), Color(0.2, 0.21, 0.22), Color(0.1, 0.24, 0.5), Color(0.72, 0.6, 0.1), Color(0.3, 0.2, 0.12)]
	for i in colors.size():
		var x := -11.3 + i * 0.78
		_bin(b, Vector3(x, GROUND, 8.25), PI, colors[i], i == 2)
		HomeShell.solid(fixed, Vector3(x - 0.3, 0.0, 7.88), Vector3(x + 0.3, 1.1, 8.6))
	# Teppichstange, ohne die kein Hof auskommt
	for x: float in [13.0, 15.2]:
		b.cyl(0.04, 0.04, 2.0, Vector3(x, GROUND, 3.6), Color(0.35, 0.42, 0.38), 0.0, 8)
		HomeShell.solid(fixed, Vector3(x - 0.05, 0.0, 3.55), Vector3(x + 0.05, 2.1, 3.65))
	b.box(Vector3(2.28, 0.06, 0.06), Vector3(14.1, GROUND + 2.0, 3.6), Color(0.35, 0.42, 0.38))
	litter(root, "home_yard", [["mattress", Vector3(4.9, GROUND + 0.01, 0.75), 0.1, 1.0], ["old_tv", Vector3(6.35, GROUND, 0.6), 0.4, 1.0],
			["bike_black", Vector3(11.0, GROUND, 0.55), PI * 0.5, 1.0], ["sack_black0", Vector3(-7.2, GROUND, 8.3), 0.6, 1.0],
			["sack_yellow0", Vector3(-6.6, GROUND, 8.45), 2.0, 1.0], ["carton_flat", Vector3(-7.1, GROUND, 7.8), 0.3, 1.0],
			["bottle_brown_stand", Vector3(2.7, GROUND, 0.2), 0.0, 1.0], ["bottle_brown_stand", Vector3(2.82, GROUND, 0.26), 1.0, 1.0],
			["can1_lie", Vector3(3.3, GROUND, 0.7), 1.0, 1.0], ["news_ball", Vector3(-3.0, GROUND, 7.2), 0.0, 1.0], ["cigpack", Vector3(1.0, GROUND + 0.01, 0.9), 0.7, 1.0]])
	HomeShell.solid(fixed, Vector3(3.95, 0.0, 0.25), Vector3(5.85, 0.36, 1.2))
	HomeShell.solid(fixed, Vector3(6.05, 0.0, 0.35), Vector3(6.65, 0.6, 0.85))


static func _bin(b: RoomBatch, pos: Vector3, yaw: float, col: Color, bulging: bool) -> void:
	b.push(pos, yaw)
	b.box(Vector3(0.5, 0.78, 0.55), Vector3(0, 0.51, 0.02), col)
	b.box(Vector3(0.44, 0.12, 0.46), Vector3(0, 0.1, 0.02), col.darkened(0.25))
	b.push(Vector3(0, 0.95 + (0.07 if bulging else 0.0), 0.02), 0.0, 0.16 if bulging else 0.05)
	b.box(Vector3(0.56, 0.06, 0.62), Vector3.ZERO, Color(0.13, 0.3, 0.6) if bulging else col.darkened(0.12))
	b.pop()
	if bulging:
		b.box(Vector3(0.4, 0.12, 0.4), Vector3(0.0, 0.93, 0.05), Color(0.62, 0.48, 0.32))
	b.box(Vector3(0.44, 0.05, 0.06), Vector3(0, 0.88, -0.3), col.darkened(0.3))
	for x: float in [-0.2, 0.2]:
		b.box(Vector3(0.05, 0.18, 0.18), Vector3(x, 0.09, -0.22), Color(0.06, 0.06, 0.07))
	b.pop()


# ====================================================================================================== Hülle der Räume

## Wände: [Ecke unten, Ecke oben, Laufrichtung (0 x, 2 z), Öffnungen, Farbe, Muster, Sockelhöhe]
static func walls(home: Dictionary) -> Array:
	var o: Dictionary = home["openings"]
	var yard: Array = [o["house_door"], o["bath_window"], o["window_a"], o["window_b"]]
	var pl := HomeShell.P.PLASTER
	var bz := B.BACK_Z
	return [
		[Vector3(0.0, 0.0, -B.OUT_W), Vector3(9.28, B.HALL_H, -0.012), 0, yard, WALL, pl, 0.0],
		[Vector3(0.0, 0.0, bz), Vector3(0.25, B.HALL_H, -B.OUT_W), 2, [], HALL, HomeShell.P.SOCKEL, 1.45],
		[Vector3(0.0, 0.0, -5.0), Vector3(9.28, B.HALL_H, bz), 0, [], WALL, pl, 0.0],
		[Vector3(B.END_X, 0.0, bz), Vector3(9.28, B.FLAT_H, -B.OUT_W), 2, [], WALL, pl, 0.0],
		[Vector3(B.HALL_X, 0.0, bz), Vector3(B.FLAT_X0, B.HALL_H, -B.OUT_W), 2, [[-4.12, -3.22, 0.0, Y + 2.05]], WALL, pl, 0.0],
		[Vector3(B.FLAT_X0, 0.0, B.KITCHEN_Z0), Vector3(B.SPLIT_X, B.FLAT_H, B.BATH_Z), 0, [[2.72, 3.52, 0.0, Y + 2.02]], WALL, pl, 0.0],
		[Vector3(B.FLAT_X0, 0.0, B.ENTRY_Z0), Vector3(B.SPLIT_X, B.FLAT_H, B.KITCHEN_Z1), 0, [[2.72, 3.6, 0.0, Y + 2.1]], WALL, pl, 0.0],
		[Vector3(B.SPLIT_X, 0.0, bz), Vector3(B.ROOM_X0, B.FLAT_H, -B.OUT_W), 2, [[-4.3, -3.3, 0.0, Y + 2.1]], WALL, pl, 0.0],
	]


## Stufen und Podest im Treppenhaus: [Ecke, Ecke]
static func stairs() -> Array:
	var out: Array = []
	for i in 9:
		out.append([Vector3(0.25, 0.0, -1.35 - (i + 1) * 0.25), Vector3(1.22, Y + 0.18 * (i + 1), -1.35 - i * 0.25)])
	out.append([Vector3(0.25, 0.0, B.BACK_Z), Vector3(1.22, Y + 1.62, -3.6)])
	return out


static func shell(sh: HomeShell, home: Dictionary) -> void:
	for w: Array in walls(home):
		for part: Array in HomeShell.wall_boxes(w[0], w[1], int(w[2]), w[3]):
			sh.box(part[0], part[1], int(w[5]), w[4], float(w[6]))
	var bz := B.BACK_Z
	var mid := B.KITCHEN_Z1 - 0.05
	# Böden
	sh.box(Vector3(0.0, 0.02, bz), Vector3(B.HALL_X + 0.08, Y, -0.02), HomeShell.P.STONE, Color(0.52, 0.5, 0.46))
	sh.box(Vector3(B.HALL_X + 0.08, 0.02, bz), Vector3(9.0, Y, mid), HomeShell.P.PLANKS, Color(0.56, 0.4, 0.26))
	sh.box(Vector3(B.SPLIT_X + 0.05, 0.02, mid), Vector3(9.0, Y, -0.1), HomeShell.P.PLANKS, Color(0.56, 0.4, 0.26))
	sh.box(Vector3(B.HALL_X + 0.08, 0.02, mid), Vector3(B.SPLIT_X + 0.05, Y, -1.4), HomeShell.P.CHECKER, Color.WHITE)
	sh.box(Vector3(B.HALL_X + 0.08, 0.02, -1.4), Vector3(B.SPLIT_X + 0.05, Y, -0.1), HomeShell.P.STONE, Color(0.5, 0.56, 0.58))
	# Decken (dick, damit keine Sonne durchkommt)
	sh.box(Vector3(0.0, B.HALL_H, -5.0), Vector3(B.FLAT_X0, B.HALL_H + 0.12, -0.012), HomeShell.P.PLASTER, Color(0.88, 0.86, 0.8))
	sh.box(Vector3(B.HALL_X + 0.01, B.FLAT_H, -5.0), Vector3(9.28, B.FLAT_H + 0.15, -0.012), HomeShell.P.PLASTER, Color(0.9, 0.88, 0.83))
	# Treppenhaus: Ölsockel auch auf den übrigen Wänden
	var hx := B.HALL_X - 0.012
	sh.box(Vector3(hx, Y, -3.22), Vector3(B.HALL_X, B.HALL_H, -B.OUT_W), HomeShell.P.SOCKEL, HALL, 1.45)
	sh.box(Vector3(hx, Y, bz), Vector3(B.HALL_X, B.HALL_H, -4.12), HomeShell.P.SOCKEL, HALL, 1.45)
	sh.box(Vector3(hx, Y + 2.05, -4.12), Vector3(B.HALL_X, B.HALL_H, -3.22), HomeShell.P.PLASTER, HALL)
	sh.box(Vector3(0.25, Y, bz), Vector3(B.HALL_X, B.HALL_H, bz + 0.012), HomeShell.P.SOCKEL, HALL, 1.45)
	for st: Array in stairs():
		sh.box(st[0], st[1], HomeShell.P.STONE, Color(0.42, 0.41, 0.39))
	# Bad: Fliesen ringsum; Küche: Fliesenspiegel
	var tl := Color(0.86, 0.85, 0.8)
	var ti := HomeShell.P.TILES
	sh.box(Vector3(B.FLAT_X0, Y, B.BATH_Z), Vector3(B.FLAT_X0 + 0.012, B.FLAT_H, -B.OUT_W), ti, tl, 2.15)
	sh.box(Vector3(B.SPLIT_X - 0.012, Y, B.BATH_Z), Vector3(B.SPLIT_X, B.FLAT_H, -B.OUT_W), ti, tl, 2.15)
	sh.box(Vector3(3.6, Y, B.BATH_Z), Vector3(B.SPLIT_X, B.FLAT_H, B.BATH_Z + 0.012), ti, tl, 2.15)
	for part: Array in HomeShell.wall_boxes(Vector3(B.FLAT_X0, Y, -B.OUT_W - 0.012), Vector3(B.SPLIT_X, B.FLAT_H, -B.OUT_W), 0, [home["openings"]["bath_window"]]):
		sh.box(part[0], part[1], ti, tl, 2.15)
	sh.box(Vector3(B.SPLIT_X - 0.012, Y, B.KITCHEN_Z1), Vector3(B.SPLIT_X, B.FLAT_H, B.KITCHEN_Z0), ti, tl, 1.75)


## Fußleisten, Türrahmen, Geländer, Briefkästen.
static func trim(b: RoomBatch, home: Dictionary) -> void:
	var sk := Color(0.9, 0.88, 0.82)
	var bz := B.BACK_Z
	var y1 := Y + 0.07
	for e: Array in [[Vector3(B.ROOM_X0, Y, bz), Vector3(B.END_X, y1, bz + 0.014)], [Vector3(B.ROOM_X0, Y, -B.OUT_W - 0.014), Vector3(B.END_X, y1, -B.OUT_W)],
			[Vector3(B.END_X - 0.014, Y, bz), Vector3(B.END_X, y1, -B.OUT_W)], [Vector3(B.ROOM_X0, Y, -3.24), Vector3(B.ROOM_X0 + 0.014, y1, -B.OUT_W)],
			[Vector3(B.FLAT_X0, Y, bz), Vector3(B.SPLIT_X, y1, bz + 0.014)], [Vector3(B.FLAT_X0, Y, B.KITCHEN_Z1), Vector3(B.FLAT_X0 + 0.014, y1, B.KITCHEN_Z0)]]:
		var a: Vector3 = e[0]
		var c: Vector3 = e[1]
		b.box((c - a).abs(), (a + c) * 0.5, sk)
	# Türrahmen: [Mitte x, Mitte z, lichte Breite, Höhe, läuft in x?, Wanddicke]
	var fr := Color(0.87, 0.85, 0.79)
	for f: Array in [[3.12, -1.4, 0.8, 2.02, true, 0.1], [3.16, -3.1, 0.88, 2.1, true, 0.1], [4.45, -3.8, 1.0, 2.1, false, 0.1], [2.325, -3.67, 0.9, 2.05, false, 0.17]]:
		b.push(Vector3(f[0], Y, f[1]), 0.0 if f[4] else PI * 0.5)
		var w: float = f[2]
		var h: float = f[3]
		var d: float = float(f[5]) + 0.03
		for s: float in [-1.0, 1.0]:
			b.box(Vector3(0.02, h, d), Vector3(s * (w * 0.5 - 0.009), h * 0.5, 0), fr)
			for z: float in [-1.0, 1.0]:
				b.box(Vector3(0.07, h + 0.07, 0.014), Vector3(s * (w * 0.5 + 0.03), (h + 0.07) * 0.5, z * d * 0.5), fr)
		b.box(Vector3(w, 0.02, d), Vector3(0, h - 0.008, 0), fr)
		for z: float in [-1.0, 1.0]:
			b.box(Vector3(w, 0.07, 0.014), Vector3(0, h + 0.035, z * d * 0.5), fr)
		b.pop()
	# Rahmen der Haustür
	var od: Array = home["openings"]["house_door"]
	var dc := Color(0.15, 0.23, 0.19)
	for x: float in [float(od[0]) + 0.012, float(od[1]) - 0.012]:
		b.box(Vector3(0.03, float(od[3]) - Y, 0.12), Vector3(x, (float(od[3]) + Y) * 0.5, -0.12), dc)
	b.box(Vector3(float(od[1]) - float(od[0]), 0.03, 0.12), Vector3((float(od[0]) + float(od[1])) * 0.5, float(od[3]) - 0.012, -0.12), dc)
	# Geländer der Treppe
	var rail := Color(0.3, 0.17, 0.1)
	for i in 9:
		b.box(Vector3(0.022, 0.86, 0.022), Vector3(1.2, Y + 0.18 * (i + 1) + 0.43, -1.47 - i * 0.25), Color(0.16, 0.17, 0.18))
	b.push(Vector3(1.2, Y + 0.18 * 5 + 0.88, -2.47), 0.0, atan2(0.18, 0.25))
	b.box(Vector3(0.05, 0.045, 2.75), Vector3.ZERO, rail)
	b.pop()
	b.box(Vector3(0.05, 0.045, 1.25), Vector3(1.2, Y + 1.62 + 0.88, -4.22), rail)
	for z: float in [-3.75, -4.1, -4.45, -4.8]:
		b.box(Vector3(0.022, 0.88, 0.022), Vector3(1.2, Y + 1.62 + 0.44, z), Color(0.16, 0.17, 0.18))
	# Tür des Nachbarn auf dem Podest (zu)
	b.box(Vector3(0.05, 1.86, 0.84), Vector3(0.275, Y + 1.62 + 0.93, -4.25), Color(0.34, 0.22, 0.14))
	b.box(Vector3(0.03, 0.06, 0.06), Vector3(0.31, Y + 2.6, -3.92), Color(0.7, 0.62, 0.42))
	b.box(Vector3(0.02, 0.06, 0.14), Vector3(0.305, Y + 3.0, -4.25), Color(0.75, 0.68, 0.45))
	# Briefkästen rechts neben der Haustür, einer quillt über
	for i in 4:
		var z := -1.35 - (i % 2) * 0.36
		var y := Y + 1.42 - floorf(i / 2.0) * 0.34
		b.box(Vector3(0.12, 0.31, 0.34), Vector3(B.HALL_X - 0.075, y, z), Color(0.56, 0.58, 0.6))
		b.box(Vector3(0.01, 0.04, 0.24), Vector3(B.HALL_X - 0.138, y + 0.1, z), Color(0.12, 0.12, 0.13))
		b.box(Vector3(0.01, 0.035, 0.12), Vector3(B.HALL_X - 0.138, y + 0.02, z), Color(0.92, 0.91, 0.85))
	b.box(Vector3(0.1, 0.03, 0.2), Vector3(B.HALL_X - 0.16, Y + 1.52, -1.71), Color(0.85, 0.3, 0.2))
	b.box(Vector3(0.09, 0.03, 0.22), Vector3(B.HALL_X - 0.165, Y + 1.555, -1.7), Color(0.92, 0.9, 0.85))
	# Lampe im Treppenhaus, Fußmatten
	b.cyl(0.14, 0.11, 0.09, Vector3(1.6, B.HALL_H - 0.09, -2.3), Color(1.0, 0.9, 0.7), 1.6, 10)
	b.box(Vector3(0.5, 0.012, 0.72), Vector3(1.94, Y + 0.006, -3.67), Color(0.27, 0.22, 0.17))
	b.box(Vector3(0.9, 0.012, 0.5), Vector3(1.62, Y + 0.006, -0.62), Color(0.16, 0.16, 0.16))


## Fensterrahmen in `b`, die Scheiben einzeln an `root`.
static func windows(root: Node3D, b: RoomBatch, home: Dictionary) -> void:
	var white := Color(0.93, 0.93, 0.9)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.75, 0.85, 0.9, 0.12)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.08
	glass.metallic_specular = 0.6
	var milk := StandardMaterial3D.new()
	milk.albedo_color = Color(0.86, 0.9, 0.9, 0.86)
	milk.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	milk.roughness = 0.5
	for k: String in ["window_a", "window_b", "bath_window"]:
		var o: Array = home["openings"][k]
		var w := float(o[1]) - float(o[0])
		var h := float(o[3]) - float(o[2])
		var c := Vector3((float(o[0]) + float(o[1])) * 0.5, (float(o[2]) + float(o[3])) * 0.5, -0.13)
		for s: float in [-1.0, 1.0]:
			b.box(Vector3(0.06, h, 0.07), c + Vector3(s * (w * 0.5 - 0.03), 0, 0), white)
			b.box(Vector3(w, 0.06, 0.068), c + Vector3(0, s * (h * 0.5 - 0.03), 0), white)
		if w > 0.8:
			b.box(Vector3(0.07, h, 0.06), c, white)
			b.box(Vector3(0.03, 0.12, 0.05), c + Vector3(0.0, -0.1, -0.05), Color(0.7, 0.7, 0.72))
			b.box(Vector3(w + 0.1, 0.035, 0.22), Vector3(c.x, float(o[2]) - 0.017, -0.33), white)       # Fensterbank innen
		var pane := MeshInstance3D.new()
		var q := BoxMesh.new()
		q.size = Vector3(w - 0.1, h - 0.1, 0.01)
		pane.mesh = q
		pane.material_override = glass if w > 0.8 else milk
		pane.position = c
		pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(pane)
