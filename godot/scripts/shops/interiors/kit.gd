class_name RoomKit
extends RefCounted
## Bausteine für die Innenräume der Läden: Hülle mit Flächenmustern (Shader room_surface), Fenster zur Straße, Tür, Licht, Schrift.
## Die vielen Kleinteile sammelt RoomBatch (ein Netz je Raum), die Möbel stehen in RoomProps.
## Alles liegt auf der Sichtebene LAYER; Sonne und Mond sind drinnen davon ausgenommen (ShopSystem), damit nur das eigene Licht
## und das Umgebungslicht wirken. Koordinaten sind lokal zur Mitte des Raums: x quer, z in die Tiefe, die Tür liegt bei z = +Tiefe/2.

const LAYER := 1 << 19            # Sichtebene 20
const WORLD_LAYER := 1            # Kollisionsebene der Welt
const DOOR_HALF := 0.65           # halbe Breite von Tür samt Rahmen

static var _mats := {}
## Zusätzlicher Faktor auf alle Lampen des nächsten Raums. Das ShopSystem setzt ihn vor dem Bauen: Am Tag kommt viel
## Umgebungslicht dazu, dann leuchten die Lampen schwächer (sonst wird ein heller Raum weiß).
static var light_factor := 1.0
## Tageslicht draußen, 0 Nacht bis 1 Tag. Das ShopSystem setzt es vor dem Bauen (wie light_factor): Es bestimmt, wie das
## Schaufenster aussieht (heller Himmel oder dunkelblau mit Laternenschimmer) und wie viel Licht hereinfällt.
static var daylight := 0.0
## Shader hier nur mit `preload`: Räume im Haus baut ein Thread, und `load` eines Shaders wartet dort auf den Hauptthread.
## Auftrag 62: Plan des Raums, der gerade an seiner echten Stelle gebaut wird (`RoomPlan.of`), leer = alte Art. Dann passt sich die Hülle an
## (Breite, Tür, Öffnungen der Fenster), und die Körper sammeln sich in `solids`, denn gebaut wird in einem Thread.
static var plan := {}:
	get:
		return plan if OS.get_thread_caller_id() == plan_thread else {}      # nur für den, der gerade diesen Raum baut
static var plan_thread := -1
static var lock := Mutex.new()             # immer nur einer baut einen Raum (gemeinsame Materialien)
static var solids: Array = []              # [Maße (RoomBatch.shape_of), Transform3D]


## Die gesammelten Körper als ein fester Körper. Erst mit allen Formen in die Welt hängen: So baut die Physik ihn nur einmal.
static func body_of(list: Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Huelle"
	body.collision_layer = 1
	body.collision_mask = 0
	for s: Array in list:
		var cs := CollisionShape3D.new()
		cs.shape = RoomBatch.shape_of(s[0])
		cs.transform = s[1]
		body.add_child(cs)
	return body


static func add_solid(dims: Variant, x: Transform3D) -> void:
	solids.append([dims, x])


static func mat(c: Color, rough := 0.9) -> ShaderMaterial:
	var key := "%s|%s" % [c.to_html(), rough]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = Mats.shader("flat")
		m.set_shader_parameter("albedo", c)
		m.set_shader_parameter("use_vertex_color", 0.0)
		m.set_shader_parameter("roughness", rough)
		_mats[key] = m
	return _mats[key]


static func box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, collide := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	mi.layers = LAYER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	if not plan.is_empty():
		mi.set_instance_shader_parameter("room_at", Vector4(float(plan["x"]), float(plan["y"]), float(plan["z"]), float(plan["yaw"])))
		if collide:
			add_solid(size, Transform3D(Basis.IDENTITY, pos))
	elif collide:
		var sh := BoxShape3D.new()
		sh.size = size
		var cs := CollisionShape3D.new()
		cs.shape = sh
		cs.position = pos
		_body(parent).add_child(cs)
	return mi


## Ein gemeinsamer fester Körper je Raum für alle Kollisionsformen (spart Knoten).
static func _body(parent: Node3D) -> StaticBody3D:
	var b := parent.get_node_or_null("Fest") as StaticBody3D
	if b == null:
		b = StaticBody3D.new()
		b.name = "Fest"
		b.collision_layer = WORLD_LAYER
		b.collision_mask = 0
		parent.add_child(b)
	return b


static func lamp(parent: Node3D, pos: Vector3, color: Color, energy := 1.4, range_m := 8.0) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy * ShopBalance.LIGHT_SCALE * light_factor
	l.omni_range = range_m
	l.shadow_enabled = false
	if not plan.is_empty():
		l.light_cull_mask = LAYER                 # sonst schiene die Lampe durch die Wand auf die Straße
		l.set_meta("base", energy * ShopBalance.LIGHT_SCALE)
	parent.add_child(l)
	return l


static func text(parent: Node3D, txt: String, pos: Vector3, yaw: float, pixel := 0.006, color := Color(0.95, 0.9, 0.8), size := 48) -> Label3D:
	var l := Label3D.new()
	l.text = txt
	l.font_size = size
	l.pixel_size = pixel
	l.modulate = color
	l.shaded = false
	l.double_sided = false
	l.position = pos
	l.rotation.y = yaw
	l.layers = LAYER
	parent.add_child(l)
	return l


const GLASS_OUT := 0.06                    # so weit vor der Hauswand sitzt die Scheibe (die Ladenfront steht 24 cm davor)


static func glass(parent: Node3D, size: Vector3, pos: Vector3, collide := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(size.x, size.y)
	mi.mesh = quad
	mi.material_override = glass_material()
	mi.position = pos
	mi.layers = LAYER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_to_group("shop_glass")
	parent.add_child(mi)
	if collide:
		add_solid(size, Transform3D(Basis.IDENTITY, pos))
	return mi


static func glass_material() -> ShaderMaterial:
	if not _mats.has("scheibe"):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/shop_glass.gdshader")
		_mats["scheibe"] = m
	return _mats["scheibe"]


