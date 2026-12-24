class_name HomeRooms
extends RefCounted
## Einrichtung der Wohnung (Auftrag 56, Runde 3 nach einem Video des Spielers): Zimmer mit Schrankwand, Schreibtisch und Bett, Küche mit
## Schachbrettboden, Bad. Kleinteile je Raum in einem Netz (RoomBatch), Pfand und Müll aus den Modellen des Systems `finds`.
## Benutzbares meldet `spots` dem System: Name -> [Größe, Mitte]. Alles in lokalen Metern (HomeBalance).

const B := preload("res://scripts/home/home_balance.gd")
const Y := HomeBalance.FLOOR_Y
const WORN := 0.4                        # Gebrauchsspuren: bewohnt, aber geputzt
const DOOR_SHINE := 0.35                  # Spiegelung an Türen (sie stehen halb im Haus, halb im Hof)
const NAMES := {"room": "Zimmer", "kitchen": "Kueche", "bath": "Bad", "bau": "Bauteile"}
## Küche und Bad sind in eigenen Maßen gezeichnet und stehen um 90° gedreht im Haus (`at_kitchen`): x von der Wand mit der Zeile (KX0) zur
## Fensterwand (KX1), z von der Tür zum Zimmer (KZ1) zur Wand mit der Badtür (KZ0), dahinter das Bad (TZ1 bis TZ0).
const KX0 := 25.25
const KX1 := 28.05
const KZ1 := -0.55
const KZ0 := -3.85
const TZ1 := -4.0
const TZ0 := -5.65

## Feste, benutzbare Dinge: Name -> [Größe, Mitte] (die Form steht auch als Kollision)
const SPOTS := {
	"bed": [Vector3(1.46, 0.6, 2.08), Vector3(20.75, Y + 0.3, -1.53)],
	"pc": [Vector3(1.6, 1.25, 0.66), Vector3(20.87, Y + 0.625, 1.66)],
	"stash": [Vector3(2.36, 2.1, 0.55), Vector3(23.27, Y + 1.05, -2.32)],
	"weapons": [Vector3(0.42, 0.42, 0.8), Vector3(20.24, Y + 0.21, 0.2)],
	"clothes": [Vector3(0.8, 0.3, 0.8), Vector3(21.95, Y + 0.15, -1.3)],
	"fridge": [Vector3(0.6, 1.85, 0.62), Vector3(25.62, Y + 0.925, -0.08)],
	"kitchen": [Vector3(3.26, 0.92, 0.6), Vector3(26.91, Y + 0.46, -2.26)],
	"shower": [Vector3(0.4, 1.1, 0.08), Vector3(29.45, Y + 1.3, -2.51)],
	"sink": [Vector3(0.42, 0.3, 0.52), Vector3(30.12, Y + 0.76, -0.82)],
	"light_room": [Vector3(0.22, 0.22, 0.03), Vector3(21.85, 1.3, 1.98)],
	"light_kitchen": [Vector3(0.03, 0.22, 0.22), Vector3(25.27, 1.3, -0.62)],
	"light_bath": [Vector3(0.03, 0.22, 0.22), Vector3(28.53, 1.3, -0.37)],
}
## Leere Flaschen: Lage der einzelnen Stücke im Zimmer (Reihenfolge wie HomeBalance.PFAND_CENT), unter dem Fenster und neben dem Schreibtisch
const BOTTLES := [Vector3(23.95, 0.16, 1.45), Vector3(24.1, 0.16, 1.28), Vector3(24.26, 0.16, 1.18), Vector3(24.38, 0.16, 1.0), Vector3(24.55, 0.16, 0.86),
		Vector3(21.82, 0.16, 1.85), Vector3(21.94, 0.16, 1.72), Vector3(21.8, 0.16, 1.62)]
const BOTTLE_MODELS := ["bottle_brown_stand", "bottle_pet", "bottle_pet", "bottle_green_stand", "bottle_brown_stand", "bottle_pet", "bottle_brown_stand", "bottle_green_stand"]

const ROOM_LITTER := [
		["can2_stand", Vector3(21.5, Y + 0.76, 1.52), 1.0, 1.0], ["glass_stand", Vector3(20.2, Y + 0.76, 1.6), 0.0, 1.0], ["cigpack", Vector3(20.4, Y + 0.76, 1.46), 0.6, 1.0],
		["receipt", Vector3(23.6, Y + 0.008, 0.9), 0.8, 1.0]]
const KITCHEN_LITTER := [["can0_stand", Vector3(27.29, Y + 0.76, -0.81), 0.0, 1.0], ["can2_stand", Vector3(26.86, Y + 0.76, -0.28), 1.0, 1.0], ["bottle_brown_stand", Vector3(27.16, Y + 0.76, -0.11), 0.0, 1.0],
			["bottle_brown_stand", Vector3(26.94, Y + 0.76, 0.09), 0.0, 1.0], ["bottle_green_stand", Vector3(27.36, Y + 0.76, 0.01), 0.0, 1.0], ["glass_stand", Vector3(26.94, Y + 0.76, -0.68), 0.0, 1.0],
			["glass_stand", Vector3(27.40, Y + 0.76, -0.43), 0.0, 1.0], ["cup_stand", Vector3(27.38, Y + 0.76, -0.21), 0.0, 1.0], ["napkin", Vector3(27.12, Y + 0.77, -0.53), 0.5, 1.0],
			["cigpack", Vector3(27.26, Y + 0.76, -0.61), 0.9, 1.0], ["lighter", Vector3(27.14, Y + 0.76, -0.71), 1.2, 1.0], ["can3_stand", Vector3(27.30, Y + 0.9, -2.10), 0.0, 1.0]]


## Von den Maßen der Küche in die des Hauses
static func at_kitchen(v: Vector3) -> Vector3:
	return Vector3(B.KITCHEN_X0 - (v.z - KZ1), v.y, B.KITCHEN_Z0 + v.x - KX0)


## Ort und Größe eines benutzbaren Dings im Haus: [Größe, Mitte]
static func spot(id: String) -> Array:
	var e: Array = SPOTS[id]
	return [(B.FLAT.basis * (e[0] as Vector3)).abs(), B.FLAT * (e[1] as Vector3)]


static func bottle(i: int) -> Vector3:
	return B.FLAT * (BOTTLES[i] as Vector3)


## Kleinteile aus den Maßen der Wohnung ins Haus
static func _placed(list: Array) -> Array:
	return list.map(func(e: Array) -> Array: return [e[0], B.FLAT * (e[1] as Vector3), float(e[2]) - PI * 0.5, e[3]])


## Baut einen Raum abseits des Baums, auch im Thread: [Knoten mit den Modellen, RoomBatch mit den Körpern]. `at`: "room", "kitchen", "bath",
## "bau" (Leisten, Rahmen, Treppe) oder "lamp_<raum>_on" / "lamp_<raum>_off".
static func make(at: String, home := {}) -> Array:
	var b := RoomBatch.new()
	var m := ShopModels.new(b)
	m.home = true
	m.worn = WORN
	var key := at.trim_prefix("lamp_").trim_suffix("_on").trim_suffix("_off")
	if key != "bau":
		HomeBuilder.flat_push(b)
		m.push(B.FLAT.origin, -PI * 0.5)
	if key == "kitchen" or key == "bath":
		b.push(at_kitchen(Vector3.ZERO), -PI * 0.5)
		m.push(at_kitchen(Vector3.ZERO), -PI * 0.5)
	if at.begins_with("lamp_"):
		var on := at.ends_with("_on")
		match key:
			"room": HomeZimmer.lamp(m, b, on)
			"kitchen": HomeKueche.lamp(m, b, on)
			"bath": HomeBad.lamp(m, b, on)
	else:
		match key:
			"room": HomeZimmer.fill(m, b)
			"kitchen": HomeKueche.fill(m, b)
			"bath": HomeBad.fill(m, b)
			"bau": HomeBau.fill(m, home)
	var node := Node3D.new()
	node.name = NAMES.get(at, at)
	m.commit(node)
	return [node, b]


## Hängt einen fertigen Raum in den Baum (Hauptthread).
static func add(made: Array, parent: Node3D, shadows := true) -> Node3D:
	var node: Node3D = made[0]
	parent.add_child(node)
	HomeBuilder.batch_node(made[1], node, "Einfach", shadows)
	if shadows:
		cast_home(node)
	return node


## Für die Lampen der Wohnung werfen nur Wände, Möbel und Türen Schatten, nicht der ganze Häuserblock: der wäre je Lampe sechsmal zu zeichnen.
const HOME_SHADOW := 1 << 15


static func cast_home(node: Node3D) -> void:
	for g: GeometryInstance3D in ([node] if node is GeometryInstance3D else []) + node.find_children("*", "GeometryInstance3D", true, false):
		g.layers |= HOME_SHADOW


## Wie viel vom hellen Laden sich in Chrom und Lack spiegelt: abends ohne Lampe fast nichts, sonst leuchten die Kanten im Dunkeln.
static func reflect(node: Node3D, amount: float) -> void:
	for g: GeometryInstance3D in node.find_children("*", "GeometryInstance3D", true, false):
		if g.material_override is ShaderMaterial or g is MultiMeshInstance3D:
			g.set_instance_shader_parameter("umgebung", amount)


## Gelbe Lichtbögen der kleinen Lampe auf dem Kühlschrank an Wand und Decke (shaders/home_surface.gdshader)
static func bows(shell: GeometryInstance3D, on: bool) -> void:
	shell.set_instance_shader_parameter("boegen", 0.75 if on else 0.0)


## Orte für den Shader der Wände: Dusche (kleine Fliesen), Küche und Lampe
static func places(m: ShaderMaterial) -> void:
	var box := func(key: String, a: Vector3, b: Vector3) -> void:
		m.set_shader_parameter(key + "_von", a.min(b))
		m.set_shader_parameter(key + "_bis", a.max(b))
	box.call("dusche", B.FLAT * at_kitchen(Vector3(KX0 - 0.1, 0.0, TZ1 + 0.1)), B.FLAT * at_kitchen(Vector3(KX0 + 0.80, 2.95, TZ0 - 0.1)))
	box.call("kueche", B.FLAT * Vector3(B.KITCHEN_X0 - 0.06, 1.4, B.KITCHEN_Z0 - 0.05), B.FLAT * Vector3(B.KITCHEN_X1 + 0.06, B.FLAT_H + 0.05, B.KITCHEN_Z1 + 0.05))
	m.set_shader_parameter("bogen_lampe", B.FLAT * at_kitchen(Vector3(27.62, 2.12, -0.95)))


static func reflection(on: bool, night: float) -> float:
	return maxf(lerpf(0.5, 0.05, night), 0.75 if on else 0.0)


## Lampen (Licht) der Räume: Name -> [OmniLight3D]
static func lamps(parent: Node3D) -> Dictionary:
	var warm := Color(1.0, 0.8, 0.58)
	var out := {
		"room": [_lamp(parent, B.FLAT * Vector3(22.75, 2.4, -0.2), warm, 1.6, 7.0, true), _lamp(parent, B.FLAT * Vector3(21.2, 2.2, -0.4), warm, 0.35, 3.6, false)],
		"screen": [_lamp(parent, B.FLAT * Vector3(20.87, 1.3, 1.25), Color(0.7, 0.78, 1.0), 0.4, 2.4, false)],
		"kitchen": [_lamp(parent, B.FLAT * at_kitchen(Vector3(26.7, 2.7, -2.2)), Color(1.0, 0.76, 0.42), 0.9, 4.6, true), _lamp(parent, B.FLAT * at_kitchen(Vector3(25.75, 1.62, -1.29)), Color(1.0, 0.95, 0.75), 0.4, 1.6, false),
				_lamp(parent, B.FLAT * at_kitchen(Vector3(27.6, 2.78, -0.95)), Color(1.0, 0.68, 0.14), 0.3, 1.1, false)],
		"bath": [_lamp(parent, B.FLAT * at_kitchen(Vector3(26.9, 2.35, -4.85)), Color(1.0, 0.98, 0.94), 0.8, 3.0, false)],
		"hall": [_lamp(parent, Vector3(19.55, 3.9, -1.35), Color(1.0, 0.84, 0.58), 1.15, 5.8, true), _lamp(parent, Vector3(18.75, 5.6, -3.0), Color(1.0, 0.84, 0.58), 0.8, 4.5, false),
				_lamp(parent, Vector3(18.5, 1.7, -1.7), Color(1.0, 0.86, 0.64), 0.35, 3.2, false)],
	}
	return out


static func _lamp(parent: Node3D, pos: Vector3, color: Color, energy: float, reach: float, shadow: bool) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.shadow_enabled = shadow
	l.shadow_caster_mask = HOME_SHADOW
	l.shadow_bias = 0.08
	l.shadow_normal_bias = 2.0
	l.visible = false
	parent.add_child(l)
	return l


## Drinnen gilt nicht das Licht des Himmels: Sonden (Zimmer in drei Stücken, Küche mit Bad, Treppenhaus) mit eigener, dunkler Grundhelligkeit.
static func probes(parent: Node3D) -> Array[ReflectionProbe]:
	var corner := HomeBuilder.dark_room(parent, Vector3.ZERO, Vector3(B.SLANT_LEN, 3.6, 1.2), 0.3)          # Ecke an der Schräge
	corner.transform = HomeBuilder.slant_frame() * Transform3D(Basis.IDENTITY, Vector3(B.SLANT_LEN * 0.5, 1.7, -0.5))
	return [corner, HomeBuilder.dark_room(parent, B.FLAT * Vector3(21.8, 1.7, -0.35), Vector3(4.85, 3.6, 3.85), 0.3), HomeBuilder.dark_room(parent, B.FLAT * Vector3(24.45, 1.7, -1.05), Vector3(3.4, 3.6, 1.5), 0.3),
			HomeBuilder.dark_room(parent, B.FLAT * Vector3(27.85, 1.7, -1.17), Vector3(3.0, 3.6, 5.3), 0.3), HomeBuilder.dark_room(parent, Vector3(19.15, 3.2, -3.2), Vector3(3.9, 6.5, 5.7), 0.3)]


## Dinge aus den Modellen von `finds` und Schilder: kleine Schritte für den Haupt-Thread (teilen sich dort einen Speicher).
static func extras(root: Node3D) -> Array[Callable]:
	return [
		func() -> void: HomeBuilder.litter(root, "home_room", _placed(ROOM_LITTER), 26.0),
		func() -> void: HomeBuilder.litter(root, "home_kitchen", _placed(KITCHEN_LITTER), 20.0),
	]


## Alles fertig auf einmal, ohne das System (tools/shot_block.gd).
static func preview(node: Node3D, home: Dictionary, night: float, lights := "") -> void:
	var sh := HomeShell.new()
	HomeBuilder.shell(sh, home)
	var walls := sh.commit(node, "Huelle")
	cast_home(walls)
	var lit := lights.is_empty() or lights == "an"
	bows(walls, lit)
	HomeBau.windows(node, home)
	for k: String in ["room", "kitchen", "bath", "bau", "lamp_room_", "lamp_kitchen_", "lamp_bath_"]:
		var lamp := k.begins_with("lamp_")
		var part := add(make(k + (("on" if lit else "off") if lamp else ""), home), node, not lamp)
		reflect(part, reflection(lit, night))
	for c: Callable in extras(node):
		c.call()
	for i in BOTTLES.size():
		var mi := HomeBuilder.litter(node, "home_b_" + String(BOTTLE_MODELS[i]), [[BOTTLE_MODELS[i], Vector3.ZERO, 0.0, 1.0]], 18.0)
		if mi != null:
			mi.position = bottle(i)
	for p in probes(node):
		p.ambient_color_energy = lerpf(0.34, 0.13, night)
	var l := lamps(node)
	for k: String in l:
		for o: OmniLight3D in l[k]:
			o.visible = lit
	(HomeBuilder.inner_doors(node)["kitchen"] as HomeDoor).set_open(true, true)
