class_name HomeBuilder
extends RefCounted
## Baut Tor, Hof, Treppenhaus und Hülle der Wohnung (Auftrag 56, Runde 3 nach einem Video des Spielers; die Häuser selbst: HomeBlock): alles in lokalen Metern (siehe HomeBalance). `outside` steht immer
## (Häuserblock, Tor, feste Körper, Türen), `shell` und die Einrichtung (HomeRooms) entstehen erst in der Nähe.

const B := preload("res://scripts/home/home_balance.gd")
const M := preload("res://scripts/finds/finds_models.gd")
const Y := HomeBalance.FLOOR_Y
const GROUND := 0.14
const STEEL := Color(0.42, 0.44, 0.47)
const GATE := Color(0.42, 0.485, 0.525)
const WALL := Color(0.91, 0.895, 0.86)
const HALL := Color(0.87, 0.78, 0.57)
const KITCHEN := Color(0.93, 0.84, 0.67)
const WHITE := Color(0.9, 0.905, 0.9)
const HALL_DOOR := Color(0.56, 0.54, 0.49)       # Türen und Rahmen im Treppenhaus
const DOOR_BROWN := Color(0.17, 0.115, 0.085)
const RIBBED := Color(0.72, 0.62, 0.4)

const GATE_H := 2.44
const FOOT_LEAF := 1.31                  # Breite des Flügels für Fußgänger; der andere nimmt den Rest der Öffnung
const HOUSE_LEAF := 0.9                  # aufgehender Flügel der Haustür
const DOOR_Z := -0.405                   # Ebene der Haustür
const STAIR_X := 18.65                   # rechte Kante der Treppe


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

## Häuserblock, Tor, Haustür, Hofboden, feste Körper der Wände. Gibt {foot, wide, door, lights, always} zurück.
static func outside(root: Node3D, home: Dictionary) -> Dictionary:
	var out := {}
	var gx := float(home["gate_x"])
	var z0 := float(home["gate"][0]) + 0.09          # Rahmen des Tors
	var z1 := float(home["gate"][1]) - 0.09
	var fixed := body(root, "Hofkoerper")
	HomeBlock.build(root)
	# Nasser Asphalt im Hof: derselbe Belag wie auf der Straße (Pfützen, Regenringe)
	var ground := MeshInstance3D.new()
	ground.name = "Hofboden"
	var pm := PlaneMesh.new()
	pm.size = Vector2(26.7, 14.2)
	ground.mesh = pm
	ground.material_override = Mats.ground("asphalt")
	ground.position = Vector3(7.72, GROUND + 0.005, 7.06)
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ground)
	var nook := ground.duplicate() as MeshInstance3D          # der Hof springt vor der Küche ein Stück zurück
	nook.name = "Hofecke"
	var nm := PlaneMesh.new()
	nm.size = Vector2(1.83, 5.55)
	nook.mesh = nm
	nook.position = Vector3(21.985, GROUND + 0.005, 2.735)
	root.add_child(nook)
	_solids(fixed, home)

	# Tor: links der Flügel für Fußgänger, rechts der zweite dazu fürs Auto; beide schwingen in die Durchfahrt
	var foot := HomeDoor.new()
	foot.name = "TorTuer"
	foot.title = "Tor"
	foot.position = Vector3(gx, GROUND + 0.025, z0)
	foot.rotation.y = -PI * 0.5
	root.add_child(foot)
	foot.build(FOOT_LEAF, GATE_H, 1.0, 91.0, 0.07)
	foot.speed = 1.5
	foot.sound = "gate"
	_leaf(foot, FOOT_LEAF, true)
	var wide := HomeDoor.new()
	wide.name = "TorBreit"
	wide.title = "Ganzes Tor"
	wide.position = Vector3(gx, GROUND + 0.025, z1)
	wide.rotation.y = -PI * 0.5
	root.add_child(wide)
	wide.build(z1 - z0 - FOOT_LEAF, GATE_H, -1.0, -91.0, 0.07)
	wide.speed = B.GATE_SPEED
	wide.sound = "gate"
	_leaf(wide, z1 - z0 - FOOT_LEAF, false)
	out["foot"] = foot
	out["wide"] = wide

	# Haustür im Bogen: dunkelbraun, zwei Flügel mit Riffelglas, der linke geht auf
	var od: Array = home["openings"]["house_door"]
	var x0 := float(od[0])
	var x1 := float(od[1])
	var b := RoomBatch.new()
	var top := float(od[3])
	for x: float in [x0 + 0.02, x1 - 0.02]:
		b.box(Vector3(0.05, top - Y, 0.09), Vector3(x, (top + Y) * 0.5, DOOR_Z), DOOR_BROWN)
	b.box(Vector3(x1 - x0, 0.09, 0.08), Vector3((x0 + x1) * 0.5, Y + 2.27, DOOR_Z), DOOR_BROWN)
	b.box(Vector3(x1 - x0, 0.2, 0.07), Vector3((x0 + x1) * 0.5, top - 0.08, DOOR_Z), DOOR_BROWN)
	b.box(Vector3(x1 - x0 - 0.06, 0.36, 0.012), Vector3((x0 + x1) * 0.5, Y + 2.46, DOOR_Z), RIBBED, 0.18)
	b.box(Vector3(0.04, 0.4, 0.05), Vector3((x0 + x1) * 0.5, Y + 2.46, DOOR_Z), DOOR_BROWN)
	b.push(Vector3(x1 - 0.04, Y + 0.01, DOOR_Z))
	_glass_leaf(b, x1 - x0 - 0.08 - HOUSE_LEAF, 2.21, -1.0)
	b.pop()
	HomeShell.solid(fixed, Vector3(x0 + 0.04 + HOUSE_LEAF, Y, DOOR_Z - 0.03), Vector3(x1, Y + 2.2, DOOR_Z + 0.03))
	# Gummimatte mit Löchern, Klingeln, Hausnummer, Schrift auf der Scheibe
	b.box(Vector3(0.95, 0.022, 0.5), Vector3(19.25, GROUND + 0.016, 0.36), Color(0.05, 0.05, 0.052))
	for i in 10:
		for k in 5:
			b.cyl(0.026, 0.026, 0.002, Vector3(18.83 + i * 0.093, GROUND + 0.0265, 0.18 + k * 0.09), Color(0.17, 0.17, 0.165), 0.0, 6)
	b.box(Vector3(0.12, 0.26, 0.03), Vector3(18.55, 1.42, 0.015), Color(0.72, 0.73, 0.75))
	for i in 5:
		b.box(Vector3(0.07, 0.025, 0.01), Vector3(18.54, 1.51 - i * 0.045, 0.032), Color(0.92, 0.91, 0.85))
	batch_node(b, root, "Hofteile")
	var face := gx - 0.15
	text(root, B.HOUSE_NUMBER, Vector3(face - 0.022, 2.55, 5.305), -PI * 0.5, 0.0017, Color(0.93, 0.93, 0.9))
	for t: Array in [["Hundesalon", 2.62, 0.0068, 0], ["Flocke", 2.33, 0.0076, 1], ["Pflege aller Rassen", 2.09, 0.0036, 0], ["Termine nach Absprache", 1.93, 0.0027, 0]]:
		var l := text(root, t[0], Vector3(gx + 0.02, t[1], 3.58), -PI * 0.5, t[2], Color(0.93, 0.93, 0.9))
		l.font = _shop_font(t[3] == 1)
		l.visibility_range_end = 45.0

	var door := HomeDoor.new()
	door.name = "Haustuer"
	door.title = "Haustür"
	door.position = Vector3(x0 + 0.045, Y + 0.01, DOOR_Z)
	root.add_child(door)
	door.build(HOUSE_LEAF, 2.21, 1.0, 88.0)
	var db := RoomBatch.new()
	_glass_leaf(db, HOUSE_LEAF, 2.21, 1.0)
	batch_node(db, door, "Blatt")
	out["door"] = door

	# Laternen im Hof (nachts); in der Durchfahrt brennt immer etwas Licht, dort ist es auch mittags dunkel
	out["lights"] = [_yard_light(root, Vector3(18.35, 2.45, 0.6), 8.0), _yard_light(root, Vector3(-5.0, 2.9, 3.1), 9.0), _yard_light(root, Vector3(20.4, 3.3, 7.4), 8.0)]
	out["always"] = [_yard_light(root, Vector3(-13.9, 2.3, 5.75), 5.0), _yard_light(root, Vector3(-8.3, 2.3, 5.75), 5.0)]
	dark_room(root, Vector3(-11.3, 1.75, 6.8), Vector3(11.0, 3.5, 2.9), 0.55)
	dark_room(root, Vector3(23.9, 1.4, 9.8), Vector3(5.6, 2.7, 3.0), 0.3)
	return out


## Unter Dach gilt nicht das Licht des Himmels: Sonde mit eigener Grundhelligkeit.
static func dark_room(parent: Node3D, mid: Vector3, size: Vector3, energy: float) -> ReflectionProbe:
	var p := ReflectionProbe.new()
	p.position = mid
	p.size = size
	p.interior = true
	p.enable_shadows = false
	p.cull_mask = 0
	p.intensity = 0.0
	p.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	p.ambient_color = Color(0.8, 0.75, 0.66)
	p.ambient_color_energy = energy
	p.update_mode = ReflectionProbe.UPDATE_ONCE
	parent.add_child(p)
	return p


static func _shop_font(slanted: bool) -> Font:
	var f := FontVariation.new()
	f.base_font = ThemeDB.fallback_font
	f.variation_embolden = 1.1
	if slanted:
		f.variation_transform = Transform2D(Vector2(1.0, 0.18), Vector2(0.0, 1.0), Vector2.ZERO)
	return f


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


## Körper: Vorderhaus über und neben der Durchfahrt, Garage, Tonnen, Räder, Wände der Wohnung. Die Häuser selbst stehen in der Weltkollision.
static func _solids(fixed: StaticBody3D, home: Dictionary) -> void:
	var front := -17.0
	var back := -5.6
	for s: Array in [
			[Vector3(front, 0, 8.25), Vector3(back, 13.7, 8.75)], [Vector3(front, 3.35, 5.35), Vector3(back, 13.7, 8.25)],
			[Vector3(front, 0, 5.3), Vector3(front + 0.3, 3.4, 5.49)], [Vector3(front, 0, 8.11), Vector3(front + 0.3, 3.4, 8.3)],
			[Vector3(front + 0.05, 2.62, 5.35), Vector3(front + 0.22, 3.4, 8.25)],
			[Vector3(-11.4, 0, 5.3), Vector3(-11.05, 3.4, 5.51)], [Vector3(-11.4, 0, 8.09), Vector3(-11.05, 3.4, 8.3)], [Vector3(-11.4, 3.0, 5.35), Vector3(-11.05, 3.4, 8.25)],
			[Vector3(back - 0.38, 0, 5.3), Vector3(back, 3.4, 5.47)], [Vector3(back - 0.38, 0, 8.13), Vector3(back, 3.4, 8.3)],
			# Garage am Ende: zugemauerte Teile um die offene Bucht
			[Vector3(21.05, 0, 5.5), Vector3(22.8, 3.75, 6.6)], [Vector3(21.05, 0, 6.55), Vector3(27.0, 3.75, 8.3)], [Vector3(21.05, 0, 11.3), Vector3(27.0, 3.75, 13.95)], [Vector3(21.05, 0, 10.7), Vector3(21.35, 3.75, 11.3)],
			[Vector3(21.05, 0, 8.3), Vector3(21.35, 3.75, 8.5)], [Vector3(26.6, 0, 8.3), Vector3(27.0, 3.75, 11.3)], [Vector3(21.35, 2.7, 8.3), Vector3(26.6, 3.75, 11.3)],
			[Vector3(21.05, 2.45, 8.5), Vector3(21.35, 3.75, 10.7)],
			# Wand und weißer Bau hinter den Containern
			[Vector3(-5.6, 0, 14.15), Vector3(-1.4, 3.2, 19.0)],
			# altes Mauerstück links, Dach der Garage über dem Bad (`check_yard_solid`)
			[Vector3(-5.6, 0, -0.1), Vector3(0.02, 4.22, 0.12)], [Vector3(B.WING_X, 3.3, 5.5), Vector3(27.0, 3.67, 6.65)],
			# Räder, Tonnen, Container
			[Vector3(0.9, 0, 0.3), Vector3(11.6, 1.0, 1.55)], [Vector3(21.1, 0, 2.3), Vector3(22.65, 1.0, 5.25)], [Vector3(16.7, 0, 0.3), Vector3(17.35, 1.0, 1.7)],
			[Vector3(-5.3, 0, 0.35), Vector3(-2.6, 1.2, 1.08)], [Vector3(-5.4, 0, 12.8), Vector3(-0.85, 1.5, 13.9)], [Vector3(-1.45, 0, 10.05), Vector3(-0.6, 1.2, 11.95)],
			# Boden, Decken
			[Vector3(17.2, -0.1, -6.1), Vector3(21.4, Y, -0.03)], [Vector3(20.95, -0.1, -4.2), Vector3(26.3, Y, -0.4)], [Vector3(22.8, -0.1, -0.5), Vector3(26.3, Y, 6.6)],
			[Vector3(17.2, B.HALL_H, -6.1), Vector3(21.4, 14.2, -0.03)], [Vector3(21.05, B.FLAT_H, -4.2), Vector3(26.4, 14.2, -0.17)], [Vector3(B.WING_X, B.FLAT_H, -0.2), Vector3(26.4, 14.2, 5.5)],
			# Nachbarräume
			[Vector3(21.4, 0, -6.0), Vector3(26.4, 14.2, -4.2)]]:
		HomeShell.solid(fixed, s[0], s[1])
	# Vordach aus Blech vor den beiden Garagen rechts: fällt zum Hof hin ab
	HomeShell.solid(fixed, Vector3(-3.2, -0.06, -0.59), Vector3(3.2, 0.0, 0.59), Transform3D(Basis(Vector3.RIGHT, -atan2(0.27, 1.15)), Vector3(4.9, 2.815, 13.325)))
	HomeShell.solid(fixed, Vector3(B.BATH_X0, B.BATH_H, B.KITCHEN_Z0), Vector3(B.END_X, B.FLAT_H, B.KITCHEN_Z1), B.FLAT)
	var slant := slant_frame()          # Ecke an der Schräge: Boden, Decke und die Wand darüber
	HomeShell.solid(fixed, Vector3(0, -0.1, -1.1), Vector3(B.SLANT_LEN, Y, 0.3), slant)
	HomeShell.solid(fixed, Vector3(-0.1, B.FLAT_H, -1.6), Vector3(B.SLANT_LEN + 0.1, 14.2, 0.35), slant)
	for w: Array in walls(home):
		for part: Array in HomeShell.wall_boxes(w[0], w[1], int(w[2]), w[3]):
			HomeShell.solid(fixed, part[0], part[1], w[7])
	for e: Array in [["room", slant, 0.0], ["kitchen", B.FLAT, B.KITCHEN_Z1]]:
		var o: Array = home["openings"][e[0]]
		HomeShell.solid(fixed, Vector3(float(o[0]), float(o[2]), float(e[2]) + 0.17), Vector3(float(o[1]), float(o[3]), float(e[2]) + 0.27), e[1])
	for st: Array in stairs():
		HomeShell.solid(fixed, st[0], st[1])
	HomeShell.solid(fixed, Vector3(STAIR_X, Y + 1.8, B.HALL_Z0), Vector3(STAIR_X + 0.05, Y + 2.8, -4.4))      # Geländer am Podest
	for i in 10:
		HomeShell.solid(fixed, Vector3(STAIR_X, Y + 0.18 * i, -2.15 - i * 0.25), Vector3(STAIR_X + 0.05, Y + 0.18 * i + 1.1, -1.9 - i * 0.25))


## Ein Torflügel: graublaues Blech in einem Winkelrahmen, Naht auf Hüfthöhe, Drücker, unten Rost, am zweiten Flügel ein Schild.
static func _leaf(door: HomeDoor, w: float, foot: bool) -> void:
	var b := RoomBatch.new()
	var s := door.side
	var h := GATE_H
	b.box(Vector3(w - 0.02, h, 0.03), Vector3(s * w * 0.5, h * 0.5, 0), GATE)
	for z: float in [-0.022, 0.022]:
		for x: float in [0.035, w - 0.035]:
			b.box(Vector3(0.05, h, 0.014), Vector3(s * x, h * 0.5, z), GATE.darkened(0.08))
		for y: float in [0.03, 0.86, h - 0.03]:
			b.box(Vector3(w - 0.03, 0.045 if y != 0.86 else 0.02, 0.012), Vector3(s * w * 0.5, y, z), GATE.darkened(0.1))
	b.box(Vector3(w - 0.1, 0.3, 0.004), Vector3(s * w * 0.5, 0.21, -0.018), GATE.lerp(Color(0.5, 0.47, 0.43), 0.35))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 if foot else 8
	for i in (5 if foot else 14):            # Rost und abgeplatzter Lack
		var r := rng.randf_range(0.012, 0.05)
		b.box(Vector3(r * 2.0, r * rng.randf_range(0.6, 1.4), 0.003), Vector3(s * rng.randf_range(0.15, w - 0.15), rng.randf_range(0.07, 0.34), -0.0205), Color(0.42, 0.22, 0.13).lightened(rng.randf() * 0.1))
	for y: float in [0.3, 1.2, h - 0.3]:
		b.cyl(0.022, 0.022, 0.16, Vector3(0.0, y, 0.0), GATE.darkened(0.25), 0.0, 8)
	if foot:
		for z: float in [-1.0, 1.0]:
			b.box(Vector3(0.05, 0.27, 0.012), Vector3(s * (w - 0.06), 1.02, z * 0.034), Color(0.72, 0.71, 0.66))
			b.box(Vector3(0.12, 0.022, 0.022), Vector3(s * (w - 0.1), 1.08, z * 0.07), Color(0.76, 0.75, 0.7))
			b.box(Vector3(0.02, 0.02, 0.04), Vector3(s * (w - 0.05), 1.08, z * 0.05), Color(0.76, 0.75, 0.7))
	else:
		b.box(Vector3(0.32, 0.27, 0.006), Vector3(s * w * 0.58, 1.72, -0.021), Color(0.93, 0.93, 0.9))
		b.box(Vector3(0.03, 0.62, 0.03), Vector3(s * (w - 0.06), 0.34, 0.035), STEEL.darkened(0.3))     # Bodenriegel
		text(door, "Ausfahrt\nTag u. Nacht\nfreihalten", Vector3(s * w * 0.58, 1.72, -0.026), PI, 0.00115, Color(0.12, 0.12, 0.14), true)
	batch_node(b, door, "Blatt")


## Flügel der Haustür: dunkles Holz, zwei hohe Felder aus gelblichem Riffelglas, unten eine Füllung.
static func _glass_leaf(b: RoomBatch, w: float, h: float, s: float) -> void:
	var c := DOOR_BROWN
	b.box(Vector3(w - 0.12, h - 0.75, 0.012), Vector3(s * w * 0.5, 0.65 + (h - 0.75) * 0.5, 0), RIBBED, 0.18)
	for i in int((w - 0.16) / 0.035):
		b.box(Vector3(0.012, h - 0.78, 0.018), Vector3(s * (0.09 + i * 0.035), 0.65 + (h - 0.75) * 0.5, 0), RIBBED.lightened(0.08), 0.14)
	for x: float in [0.05, w - 0.05]:
		b.box(Vector3(0.1, h, 0.05), Vector3(s * x, h * 0.5, 0), c)
	b.box(Vector3(w, 0.66, 0.045), Vector3(s * w * 0.5, 0.33, 0), c)
	b.box(Vector3(w - 0.24, 0.42, 0.055), Vector3(s * w * 0.5, 0.35, 0), c.lightened(0.04))
	for y: float in [1.42, h - 0.05]:
		b.box(Vector3(w, 0.08 if y < 2.0 else 0.1, 0.046), Vector3(s * w * 0.5, y, 0), c)
	if w > 0.7:
		for z: float in [-1.0, 1.0]:
			b.box(Vector3(0.035, 0.2, 0.01), Vector3(s * (w - 0.05), 1.05, z * 0.03), Color(0.62, 0.55, 0.36))
			b.box(Vector3(0.12, 0.02, 0.02), Vector3(s * (w - 0.1), 1.09, z * 0.055), Color(0.7, 0.62, 0.42))
		b.box(Vector3(0.21, 0.29, 0.003), Vector3(s * w * 0.45, 1.75, -0.011), Color(0.93, 0.92, 0.88))          # Aushang
		b.box(Vector3(0.15, 0.1, 0.003), Vector3(s * w * 0.45, 1.8, -0.013), Color(0.55, 0.55, 0.55))


## Türen in der Wohnung: Wohnungstür (ins Zimmer, Angel rechts wie im Video), Küchentür (in die Küche, vor das Ende der Zeile), Badtür (ins Bad).
static func inner_doors(rooms: Node3D) -> Dictionary:
	var out := {}
	for e: Array in [
			["flat", "Wohnungstuer", "Wohnungstür", Vector3(B.WALL_X - 0.035, Y + 0.01, B.FLAT_DOOR.y - 0.022), -PI * 0.5, B.FLAT_DOOR.y - B.FLAT_DOOR.x - 0.044, 2.09, -1.0, -88.0, HALL_DOOR.lightened(0.1)],
			["kitchen", "Kuechentuer", "Küchentür", B.FLAT * Vector3(B.KITCHEN_X0 - 0.025, Y + 0.01, B.KITCHEN_DOOR.x + 0.022), -PI, B.KITCHEN_DOOR.y - B.KITCHEN_DOOR.x - 0.044, 2.07, 1.0, 88.0, Color(0.93, 0.92, 0.88)],
			["bath", "Badtuer", "Badtür", B.FLAT * Vector3(B.BATH_X0 - 0.025, Y + 0.01, B.BATH_DOOR.x + 0.022), -PI, B.BATH_DOOR.y - B.BATH_DOOR.x - 0.044, 2.045, 1.0, 96.0, Color(0.95, 0.86, 0.68)]]:
		var d := HomeDoor.new()
		d.name = e[1]
		d.title = e[2]
		d.position = e[3]
		d.rotation.y = e[4]
		rooms.add_child(d)
		d.build(e[5], e[6], e[7], e[8])
		door_blade(d, e[9], e[0] != "bath")
		out[e[0]] = d
	return out


## Türblatt mit vier Füllungen und Klinke (Altbau).
static func door_blade(door: HomeDoor, color: Color, panels := true) -> void:
	var b := RoomBatch.new()
	var w := door.width
	var h := door.height
	var s := door.side
	b.box(Vector3(w, h, 0.036), Vector3(s * w * 0.5, h * 0.5, 0), color)
	if panels:
		var pw := (w - 0.36) * 0.5
		for z: float in [-1.0, 1.0]:
			for x: float in [0.12 + pw * 0.5, w - 0.12 - pw * 0.5]:
				for p: Array in [[h * 0.68, h * 0.46], [h * 0.235, h * 0.29]]:
					b.box(Vector3(pw, p[1], 0.006), Vector3(s * x, p[0], z * 0.0185), color.darkened(0.16))
					b.box(Vector3(pw - 0.05, float(p[1]) - 0.05, 0.012), Vector3(s * x, p[0], z * 0.0185), color.lightened(0.03))
	for z: float in [-1.0, 1.0]:
		b.box(Vector3(0.035, 0.2, 0.01), Vector3(s * (w - 0.06), 1.0, z * 0.024), Color(0.62, 0.62, 0.62))
		b.cyl(0.009, 0.009, 0.045, Vector3(s * (w - 0.06), 1.03, z * 0.045), Color(0.7, 0.7, 0.7), 0.0, 6)
		b.box(Vector3(0.12, 0.018, 0.018), Vector3(s * (w - 0.11), 1.05, z * 0.062), Color(0.7, 0.7, 0.71))
	batch_node(b, door, "Blatt")


# ====================================================================================================== Hülle der Räume

static func _wide(o: Array, by := 0.02) -> Array:
	return [float(o[0]) - by, float(o[1]) + by, float(o[2]) - by, float(o[3]) + by]


## Eigene Maße der Schräge mit dem Fenster: x an der Wand entlang (von der Wohnungstür zur Küchenwand), z nach außen in den Hof.
static func slant_frame() -> Transform3D:
	return B.FLAT * Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(B.SLANT.x, 0, B.SLANT.y))


## Wände: [Ecke unten, Ecke oben, Laufrichtung (0 x, 2 z), Öffnungen, Farbe, Muster, Sockelhöhe, Lage]
static func walls(home: Dictionary) -> Array:
	var o: Dictionary = home["openings"]
	var pl := HomeShell.P.PLASTER
	var ti := HomeShell.P.TILES
	var hd: Array = o["house_door"]
	var fd := [B.FLAT_DOOR.x, B.FLAT_DOOR.y, 0.0, Y + 2.12]
	var kd := [B.KITCHEN_DOOR.x, B.KITCHEN_DOOR.y, 0.0, Y + 2.1]
	var bd := [B.BATH_DOOR.x, B.BATH_DOOR.y, 0.0, Y + 2.05]
	var here := Transform3D.IDENTITY
	var out := B.KITCHEN_Z1 + 0.33          # Außenseite der Küchenwand
	return [
		[Vector3(17.2, 0, B.HALL_Z1), Vector3(21.06, B.HALL_H, -0.03), 0, [[float(hd[0]) - 0.02, float(hd[1]) + 0.02, 0.0, float(hd[3]) + 0.02]], HALL, pl, 0.0, here],
		[Vector3(17.2, 0, B.HALL_Z0), Vector3(B.HALL_X0, B.HALL_H, B.HALL_Z1), 2, [], HALL, pl, 0.0, here],
		[Vector3(17.2, 0, B.HALL_Z0 - 0.15), Vector3(B.WALL_X, B.HALL_H, B.HALL_Z0), 0, [], HALL, pl, 0.0, here],
		[Vector3(B.HALL_X1, 0, B.HALL_Z0), Vector3(B.WALL_X, B.HALL_H, -0.03), 2, [fd], HALL, pl, 0.0, here],
		# ab hier in den Maßen der Wohnung
		[Vector3(-0.2, 0, 0), Vector3(B.SLANT_LEN + 0.2, B.FLAT_H, 0.32), 0, [_wide(o["room"])], WALL, pl, 0.0, slant_frame()],
		[Vector3(B.ROOM_X0 - 0.15, 0, B.ROOM_Z0 - 0.15), Vector3(B.KITCHEN_X0, B.FLAT_H, B.ROOM_Z0), 0, [], WALL, pl, 0.0, B.FLAT],
		[Vector3(B.ROOM_X0 - 0.15, 0, B.ROOM_Z0), Vector3(B.ROOM_X0, B.FLAT_H, B.ROOM_Z1 + 0.3), 2, [], WALL, pl, 0.0, B.FLAT],
		[Vector3(B.SPLIT_X, 0, B.ROOM_Z0), Vector3(B.KITCHEN_X0, B.FLAT_H, out), 2, [kd], WALL, pl, 0.0, B.FLAT],
		[Vector3(B.KITCHEN_X0, 0, B.KITCHEN_Z0 - 0.15), Vector3(B.END_X + 0.2, B.FLAT_H, B.KITCHEN_Z0), 0, [], KITCHEN, pl, 0.0, B.FLAT],
		[Vector3(B.KITCHEN_X0, 0, B.KITCHEN_Z1), Vector3(B.END_X + 0.2, B.FLAT_H, out - 0.02), 0, [_wide(o["kitchen"])], KITCHEN, pl, 0.0, B.FLAT],
		[Vector3(B.KITCHEN_X1, 0, B.KITCHEN_Z0), Vector3(B.BATH_X0, B.FLAT_H, B.KITCHEN_Z1), 2, [bd], KITCHEN, pl, 0.0, B.FLAT],
		[Vector3(B.END_X, 0, B.KITCHEN_Z0), Vector3(B.END_X + 0.2, B.BATH_H, B.KITCHEN_Z1), 2, [], WHITE, ti, 3.0, B.FLAT],
	]


## Stufen und Podest im Treppenhaus: [Ecke, Ecke]
static func stairs() -> Array:
	var out: Array = []
	for i in 10:
		out.append([Vector3(B.HALL_X0, 0.0, -1.9 - (i + 1) * 0.25), Vector3(STAIR_X, Y + 0.18 * (i + 1), -1.9 - i * 0.25)])
	out.append([Vector3(B.HALL_X0, 0.0, B.HALL_Z0), Vector3(STAIR_X, Y + 1.8, -4.4)])
	return out


static func shell(sh: HomeShell, home: Dictionary) -> void:
	var P := HomeShell.P
	for w: Array in walls(home):
		sh.xf = w[7]
		for part: Array in HomeShell.wall_boxes(w[0], w[1], int(w[2]), w[3]):
			sh.box(part[0], part[1], int(w[5]), w[4], float(w[6]))
	# Dünne Schichten, wo eine Wand auf der anderen Seite anders aussieht: Zimmer, Küche, Fliesen im Bad
	var fd := [B.FLAT_DOOR.x, B.FLAT_DOOR.y, 0.0, Y + 2.12]
	var kd := [B.KITCHEN_DOOR.x, B.KITCHEN_DOOR.y, 0.0, Y + 2.1]
	var bd := [B.BATH_DOOR.x, B.BATH_DOOR.y, 0.0, Y + 2.05]
	sh.xf = Transform3D.IDENTITY
	for part: Array in HomeShell.wall_boxes(Vector3(B.WALL_X, Y, B.FLAT.origin.z + B.ROOM_X0), Vector3(B.WALL_X + 0.01, B.FLAT_H, B.FLAT.origin.z + B.SLANT.x + 0.01), 2, [fd]):
		sh.box(part[0], part[1], P.PLASTER, WALL)
	sh.xf = B.FLAT
	for l: Array in [
			[Vector3(B.KITCHEN_X0, Y, B.KITCHEN_Z0), Vector3(B.KITCHEN_X0 + 0.01, B.FLAT_H, B.KITCHEN_Z1), 2, [kd], KITCHEN, P.PLASTER],
			[Vector3(B.BATH_X0, Y, B.KITCHEN_Z0), Vector3(B.BATH_X0 + 0.01, B.BATH_H, B.KITCHEN_Z1), 2, [bd], WHITE, P.TILES],
			[Vector3(B.BATH_X0, Y, B.KITCHEN_Z0), Vector3(B.END_X, B.BATH_H, B.KITCHEN_Z0 + 0.01), 0, [], WHITE, P.TILES],
			[Vector3(B.BATH_X0, Y, B.KITCHEN_Z1 - 0.01), Vector3(B.END_X, B.BATH_H, B.KITCHEN_Z1), 0, [], WHITE, P.TILES],
			[Vector3(B.KITCHEN_X0, Y + 0.85, B.KITCHEN_Z0), Vector3(B.KITCHEN_X1, Y + 1.62, B.KITCHEN_Z0 + 0.012), 0, [], WHITE, P.TILES],
			[Vector3(B.KITCHEN_X0 + 0.01, Y + 0.85, B.KITCHEN_Z0), Vector3(B.KITCHEN_X0 + 0.02, Y + 1.62, B.KITCHEN_Z0 + 0.64), 2, [], WHITE, P.TILES]]:
		for part: Array in HomeShell.wall_boxes(l[0], l[1], int(l[2]), l[3]):
			sh.box(part[0], part[1], int(l[5]), l[4], 3.0)
	# Böden und Decken der Wohnung (Decken dick, damit keine Sonne durchkommt); die Ecke an der Schräge als Dreieck
	var white := Color(0.93, 0.92, 0.89)
	var s0 := B.SLANT
	var s1 := Vector2(B.SPLIT_X, B.SLANT.y - (B.SPLIT_X - B.SLANT.x))
	for e: Array in [[0.02, Y, P.PLANKS, Color(0.55, 0.33, 0.23)], [B.FLAT_H, B.FLAT_H + 0.15, P.PLASTER, white]]:
		sh.box(Vector3(B.ROOM_X0 - 0.1, e[0], B.ROOM_Z0 - 0.1), Vector3(s0.x, e[1], B.ROOM_Z1 + 0.2), e[2], e[3])
		sh.box(Vector3(s0.x, e[0], B.ROOM_Z0 - 0.1), Vector3(25.18, e[1], s1.y), e[2], e[3])
		sh.wedge(s0, s1, Vector2(s0.x, s1.y), e[0], e[1], e[2], e[3])
	sh.box(Vector3(25.18, 0.02, B.KITCHEN_Z0), Vector3(B.KITCHEN_X1 + 0.08, Y, B.KITCHEN_Z1), P.CHECKER, Color.WHITE)
	sh.box(Vector3(B.KITCHEN_X1 + 0.08, 0.02, B.KITCHEN_Z0), Vector3(B.END_X, Y, B.KITCHEN_Z1), P.TILES, WHITE.darkened(0.06), 3.0)
	sh.box(Vector3(25.18, B.FLAT_H, B.KITCHEN_Z0 - 0.15), Vector3(B.END_X + 0.2, B.FLAT_H + 0.15, B.KITCHEN_Z1 + 0.3), P.PLASTER, white)
	sh.box(Vector3(B.KITCHEN_X1 + 0.1, B.BATH_H, B.KITCHEN_Z0 - 0.05), Vector3(B.END_X + 0.1, B.BATH_H + 0.12, B.KITCHEN_Z1 + 0.05), P.PLASTER, Color(0.93, 0.93, 0.91))
	# Treppenhaus
	sh.xf = Transform3D.IDENTITY
	sh.box(Vector3(17.2, 0.02, B.HALL_Z0), Vector3(21.3, Y, -0.04), P.TERRAZZO, Color(0.62, 0.58, 0.52))
	sh.box(Vector3(17.2, B.HALL_H, -6.15), Vector3(B.WALL_X, B.HALL_H + 0.15, -0.03), P.PLASTER, HALL.lightened(0.3))
	for st: Array in stairs():
		sh.box(st[0], st[1], P.TERRAZZO, Color(0.5, 0.46, 0.4))
	# Schwelle im Bogen
	sh.box(Vector3(18.75, 0.1, -0.4), Vector3(20.25, Y - 0.004, 0.02), P.TERRAZZO, Color(0.66, 0.63, 0.57))


## Ab hier in den Maßen der Wohnung bzw. (danach) der Schräge zeichnen; mit `b.pop()` zurück.
static func flat_push(b: RoomBatch) -> void:
	b.push(B.FLAT.origin, -PI * 0.5)


static func slant_push(b: RoomBatch) -> void:
	b.push(Vector3(B.SLANT.x, 0, B.SLANT.y), PI * 0.25)


## Fußleisten, Türrahmen, Geländer, Briefkästen.
static func trim(b: RoomBatch, home: Dictionary) -> void:
	var sk := Color(0.92, 0.91, 0.87)
	var y1 := Y + 0.12
	var t := 0.018
	flat_push(b)
	for e: Array in [
			[Vector3(B.ROOM_X0, Y, B.ROOM_Z0), Vector3(B.SPLIT_X, y1, B.ROOM_Z0 + t)], [Vector3(B.ROOM_X0, Y, B.ROOM_Z0), Vector3(B.ROOM_X0 + t, y1, B.ROOM_Z1)],
			[Vector3(B.ROOM_X0, Y, B.ROOM_Z1 - t), Vector3(B.FLAT_DOOR.x - B.FLAT.origin.z - 0.1, y1, B.ROOM_Z1)],
			[Vector3(B.FLAT_DOOR.y - B.FLAT.origin.z + 0.1, Y, B.ROOM_Z1 - t), Vector3(B.SLANT.x, y1, B.ROOM_Z1)],
			[Vector3(B.SPLIT_X - t, Y, B.ROOM_Z0), Vector3(B.SPLIT_X, y1, B.KITCHEN_DOOR.x - 0.1)], [Vector3(B.SPLIT_X - t, Y, B.KITCHEN_DOOR.y + 0.1), Vector3(B.SPLIT_X, y1, 0.58)],
			[Vector3(B.KITCHEN_X1 - t, Y, B.KITCHEN_Z0), Vector3(B.KITCHEN_X1, y1, B.BATH_DOOR.x - 0.1)], [Vector3(B.KITCHEN_X1 - t, Y, B.BATH_DOOR.y + 0.1), Vector3(B.KITCHEN_X1, y1, B.KITCHEN_Z1)],
			[Vector3(B.KITCHEN_X0, Y, B.KITCHEN_Z1 - t), Vector3(B.KITCHEN_X1, y1, B.KITCHEN_Z1)], [Vector3(B.KITCHEN_X0, Y, B.KITCHEN_DOOR.y + 0.1), Vector3(B.KITCHEN_X0 + t, y1, B.KITCHEN_Z1)]]:
		var a: Vector3 = e[0]
		var c: Vector3 = e[1]
		b.box((c - a).abs(), (a + c) * 0.5, sk)
	slant_push(b)
	b.box(Vector3(B.SLANT_LEN, 0.12, t), Vector3(B.SLANT_LEN * 0.5, Y + 0.06, -t * 0.5), sk)
	b.pop()
	b.pop()
	# Türrahmen: [Mitte x, Mitte z, lichte Breite, Höhe, in den Maßen des Hauses?, Wanddicke, Farbe]
	var fr := Color(0.92, 0.91, 0.87)
	var f0 := (B.FLAT_DOOR.x + B.FLAT_DOOR.y) * 0.5
	var k0 := (B.KITCHEN_DOOR.x + B.KITCHEN_DOOR.y) * 0.5
	var b0 := (B.BATH_DOOR.x + B.BATH_DOOR.y) * 0.5
	for f: Array in [[(B.KITCHEN_X1 + B.BATH_X0) * 0.5, b0, B.BATH_DOOR.y - B.BATH_DOOR.x, 2.05, false, 0.17, Color(0.93, 0.84, 0.66)], [(B.SPLIT_X + B.KITCHEN_X0) * 0.5, k0, B.KITCHEN_DOOR.y - B.KITCHEN_DOOR.x, 2.1, false, 0.17, fr],
			[(B.HALL_X1 + B.WALL_X) * 0.5, f0, B.FLAT_DOOR.y - B.FLAT_DOOR.x, 2.12, true, 0.47, HALL_DOOR]]:
		if f[4]:                         # Wohnungstür: Maße des Hauses
			b.push(Vector3(f[0], Y, f[1]), PI * 0.5)
		else:
			b.push(B.FLAT * Vector3(f[0], Y, f[1]), 0.0)
		var w: float = f[2]
		var h: float = f[3]
		var d: float = float(f[5]) + 0.02
		for s: float in [-1.0, 1.0]:
			b.box(Vector3(0.02, h, d), Vector3(s * (w * 0.5 - 0.009), h * 0.5, 0), f[6])
			for z: float in [-1.0, 1.0]:
				b.box(Vector3(0.11, h + 0.11, 0.022), Vector3(s * (w * 0.5 + 0.05), (h + 0.11) * 0.5, z * d * 0.5), f[6])
		b.box(Vector3(w, 0.02, d), Vector3(0, h - 0.008, 0), f[6])
		for z: float in [-1.0, 1.0]:
			b.box(Vector3(w, 0.11, 0.022), Vector3(0, h + 0.055, z * d * 0.5), f[6])
		b.pop()
	# Geländer: dünne Stäbe, schwarzer Handlauf, unten in einem Bogen auslaufend
	var iron := Color(0.2, 0.19, 0.17)
	for i in 20:
		var z := -1.96 - i * 0.125
		var y := Y + 0.18 * (floorf(i * 0.5) + 1.0)
		b.box(Vector3(0.014, 0.9 - 0.045 * (1 - i % 2) + 0.05, 0.014), Vector3(STAIR_X - 0.03, y + 0.46, z), iron)
	b.rod(Vector3(STAIR_X - 0.03, Y + 1.02, -1.85), Vector3(STAIR_X - 0.03, Y + 1.8 + 0.98, -4.36), 0.022, 0.022, Color(0.07, 0.06, 0.055), 8)
	b.rod(Vector3(STAIR_X - 0.03, Y + 1.02, -1.85), Vector3(STAIR_X - 0.03, Y + 0.72, -1.68), 0.022, 0.018, Color(0.07, 0.06, 0.055), 8)
	b.rod(Vector3(STAIR_X - 0.03, Y + 0.72, -1.68), Vector3(STAIR_X - 0.03, Y, -1.72), 0.016, 0.016, iron, 8)
	b.rod(Vector3(STAIR_X - 0.03, Y + 2.78, -4.36), Vector3(STAIR_X - 0.03, Y + 2.78, B.HALL_Z0), 0.022, 0.022, Color(0.07, 0.06, 0.055), 8)
	for i in 13:
		b.box(Vector3(0.014, 0.98, 0.014), Vector3(STAIR_X - 0.03, Y + 1.8 + 0.49, -4.42 - i * 0.125), iron)
	for i in 10:          # Kantenschutz der Stufen
		b.box(Vector3(STAIR_X - B.HALL_X0, 0.012, 0.03), Vector3((STAIR_X + B.HALL_X0) * 0.5, Y + 0.18 * (i + 1) + 0.002, -1.915 - i * 0.25), Color(0.2, 0.17, 0.14))
	# Tür des Nachbarn auf dem Podest und hinten im Gang (zu)
	for p: Array in [[Vector3(18.0, Y + 1.8 + 1.0, B.HALL_Z0 + 0.03), 0.0], [Vector3(19.9, Y + 1.0, B.HALL_Z0 + 0.03), 0.0]]:
		b.push(p[0], p[1])
		b.box(Vector3(1.06, 2.12, 0.04), Vector3(0, 0.03, -0.01), HALL_DOOR)
		b.box(Vector3(0.86, 2.0, 0.05), Vector3.ZERO, HALL_DOOR.darkened(0.12))
		for x: float in [-0.2, 0.2]:
			b.box(Vector3(0.28, 0.9, 0.012), Vector3(x, 0.4, 0.028), HALL_DOOR.darkened(0.03))
			b.box(Vector3(0.28, 0.55, 0.012), Vector3(x, -0.55, 0.028), HALL_DOOR.darkened(0.03))
		b.box(Vector3(0.12, 0.02, 0.03), Vector3(0.33, 0.02, 0.05), Color(0.7, 0.62, 0.42))
		b.pop()
	# Briefkästen an der Hofwand rechts neben der Haustür
	for i in 6:
		var at := Vector3(20.38 + (i % 2) * 0.33, Y + 1.5 - floorf(i / 2.0) * 0.3, B.HALL_Z1 - 0.07)
		b.box(Vector3(0.31, 0.28, 0.13), at, Color(0.55, 0.57, 0.58))
		b.box(Vector3(0.22, 0.03, 0.01), at + Vector3(0, 0.07, -0.068), Color(0.12, 0.12, 0.13))
		b.box(Vector3(0.12, 0.03, 0.01), at + Vector3(0, -0.02, -0.068), Color(0.92, 0.91, 0.85))
	# Lampe, Fußmatte vor der Wohnungstür
	b.cyl(0.13, 0.17, 0.1, Vector3(19.5, B.HALL_H - 0.1, -2.4), Color(1.0, 0.86, 0.6), 1.7, 14)
	b.box(Vector3(0.42, 0.015, 0.72), Vector3(20.68, Y + 0.008, f0), Color(0.22, 0.19, 0.16))


## Fenster: Scheiben, Fensterbänke, Griffe (die Rahmen gehören zum Häuserblock).
static func windows(root: Node3D, b: RoomBatch, home: Dictionary) -> void:
	var white := Color(0.93, 0.93, 0.9)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.75, 0.85, 0.9, 0.13)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.08
	glass.metallic_specular = 0.6
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var milk := glass.duplicate() as StandardMaterial3D
	milk.albedo_color = Color(0.8, 0.88, 0.93, 0.8)
	milk.roughness = 0.5
	# [Öffnung, Lage, Innenseite der Wand (z)]: das Fenster in der Schräge des Zimmers und das der Küche, unten Milchglas
	for e: Array in [["room", slant_frame(), 0.0], ["kitchen", B.FLAT, B.KITCHEN_Z1]]:
		var o: Array = home["openings"][e[0]]
		var w := float(o[1]) - float(o[0])
		var h := float(o[3]) - float(o[2])
		var mid := (float(o[0]) + float(o[1])) * 0.5
		var z: float = e[2]
		flat_push(b)
		if e[0] == "room":
			slant_push(b)
		b.push(Vector3(mid, 0, z), PI * 0.5)        # nach innen: +x'
		b.box(Vector3(0.24, 0.035, w + 0.12), Vector3(-0.04, float(o[2]) - 0.01, 0), white)
		b.box(Vector3(0.03, 0.11, 0.022), Vector3(-0.17, float(o[2]) + h * 0.36, 0.02), Color(0.75, 0.75, 0.77))
		b.pop()
		if e[0] == "room":
			b.pop()
		b.pop()
		for part: Array in ([[0.7, 0.0, milk], [0.3, 0.7, glass]] if e[0] == "kitchen" else [[1.0, 0.0, glass]]):
			var pane := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2(w - 0.06, h * float(part[0]) - 0.06)
			pane.mesh = q
			pane.material_override = part[2]
			pane.transform = (e[1] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(mid, float(o[2]) + h * float(part[1]) + 0.03 + q.size.y * 0.5, z + 0.22))
			pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(pane)
