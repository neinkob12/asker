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


## Breite des Raums: `standard` oder die aus dem Plan.
## Auftrag 65: Sitzt die Tür auf der Seite, auf der die Art ihre wichtigsten Möbel hat, steht der Raum seitenverkehrt (`plan["flip"]`). Gebaut wird
## er wie immer, mit gespiegelter Tür; beim Einbauen kommt jedes Stück an die gespiegelte Stelle, bleibt selbst aber richtig herum (Schrift!).
static func flipped() -> bool:
	return bool(plan.get("flip", false))


static func side(p: Vector3) -> Vector3:
	return Vector3(-p.x, p.y, p.z) if flipped() else p


static func side_xf(x: Transform3D) -> Transform3D:
	if not flipped():
		return x
	const M := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))
	return Transform3D(M * x.basis * M, Vector3(-x.origin.x, x.origin.y, x.origin.z))


static func add_solid(dims: Variant, x: Transform3D) -> void:
	solids.append([dims, side_xf(x)])


## Der Plan, wie ihn der Bau braucht: bei einem seitenverkehrten Raum mit gespiegelter Tür und gespiegelten Fenstern.
static func mirrored(p: Dictionary) -> Dictionary:
	if not bool(p.get("flip", false)):
		return p
	var q := p.duplicate()
	q["door_x"] = -float(p["door_x"])
	var spans := []
	for s: Array in p["spans"]:
		spans.push_front([-float(s[1]), -float(s[0])])
	q["spans"] = spans
	return q


static func width(standard: float) -> float:
	return float(plan["w"]) if not plan.is_empty() else standard


static func depth(standard: float) -> float:
	return float(plan["d"]) if not plan.is_empty() else standard


## Lage in der Tiefe, die zur Rückwand gehört (Theke): In einem Raum, der flacher ist als `standard`, rückt sie mit der Rückwand nach vorn.
static func from_back(z: float, standard: float) -> float:
	return z + (standard - depth(standard)) * 0.5


static func door_x() -> float:
	return float(plan["door_x"]) if not plan.is_empty() else 0.0


## Auftrag 65: Die Räume sind für ihre Standardgröße eingerichtet, im echten Haus sind sie schmaler oder breiter, und die Tür sitzt selten in
## der Mitte. Möbel, die den Weg von der Tür zur Theke versperren oder in der Wand steckten, stellt `ShopModels.put` deshalb gar nicht erst
## auf, was auf ihnen läge, fällt mit weg, ebenso ihr Warenfach und die Standplätze der Kunden davor.
static var gone: Array = []                 # weggelassene Möbel: [AABB (Raum), Modell]
const LANE_HALF := 0.5                      # halbe Breite des Wegs


## Freizuhalten (x, z): von der Tür gerade hinein bis zum Querweg, dann bis vor die Theke (Raummitte).
static func lanes() -> Array[Rect2]:
	var dx := door_x()
	var z := float(plan["lane_z"])
	var to := clampf(float(plan.get("to_x", 0.0)), -width(0.0) * 0.5 + 0.5, width(0.0) * 0.5 - 0.5)
	var out: Array[Rect2] = [Rect2(dx - LANE_HALF, z - 0.42, 2.0 * LANE_HALF, depth(0.0) * 0.5 - z + 0.42)]
	if absf(dx - to) > 0.1:
		out.append(Rect2(minf(dx, to) - 0.42, z - 0.42, absf(dx - to) + 0.84, 0.84))
	return out


## Darf dieser Kasten (Raumkoordinaten) hier stehen?
static func fits(box_: AABB) -> bool:
	if plan.is_empty():
		return true
	var r := Rect2(box_.position.x, box_.position.z, box_.size.x, box_.size.z)
	if not Rect2(-width(0.0) * 0.5, -depth(0.0) * 0.5, width(0.0), depth(0.0)).grow(0.07).encloses(r):
		return false
	if box_.position.y > 2.0:
		return true
	for lane in lanes():
		if lane.grow(-0.03).intersects(r):
			return false
	return true


## Lag dieser Punkt auf oder in einem weggelassenen Möbel?
static func is_gone(p: Vector3, slack := 0.05) -> bool:
	for g: Array in gone:
		var a: AABB = g[0]
		if p.x > a.position.x - slack and p.x < a.end.x + slack and p.z > a.position.z - slack and p.z < a.end.z + slack and p.y > a.position.y - 0.05 and p.y < a.end.y + 0.45:
			return true
	return false


## Ergebnis eines Raums aufräumen: Warenfächer und Standplätze, die es so nicht mehr gibt.
static func tidy(info: Dictionary) -> void:
	if plan.is_empty() or info.has("layout"):
		return
	var hx := width(0.0) * 0.5
	var hz := depth(0.0) * 0.5
	info["stations"] = (info.get("stations", []) as Array).filter(func(s: Dictionary) -> bool:
		var q: Vector3 = s["pos"]
		return absf(q.x) < hx and absf(q.z) < hz and not is_gone(q, 0.12))
	var door := lanes()[0].grow(0.1)
	info["spots"] = (info.get("spots", []) as Array).filter(func(s: Dictionary) -> bool:
		var q: Vector3 = s["pos"]
		var seen := q + Vector3(sin(float(s["yaw"])), 0.6, cos(float(s["yaw"]))) * Vector3(0.8, 1.0, 0.8)
		return absf(q.x) < hx - 0.25 and absf(q.z) < hz - 0.25 and not door.has_point(Vector2(q.x, q.z)) and not is_gone(seen, 0.1) and not is_gone(q + Vector3(0, 0.4, 0), 0.0))
	if flipped():
		for k: String in ["counter", "clerk"]:
			info[k] = side(info[k])
		info["clerk_yaw"] = -float(info["clerk_yaw"])
		var more: Array = [info["atm"]] if info.has("atm") else []
		for s: Dictionary in (info["stations"] as Array) + (info["spots"] as Array) + more:
			s["pos"] = side(s["pos"])
			s["yaw"] = -float(s["yaw"])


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


static func glow(c: Color, energy := 1.2) -> StandardMaterial3D:
	var key := "g|%s|%s" % [c.to_html(), energy]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = energy
		_mats[key] = m
	return _mats[key]


## Fläche mit Muster aus Weltkoordinaten. pattern siehe shaders/room_surface.gdshader.
static func surface(pattern: int, c1: Color, c2 := Color(0.5, 0.5, 0.5), c3 := Color(0.2, 0.2, 0.2), size := 0.3, trim_h := 1.2, rough := 0.8) -> ShaderMaterial:
	var key := "s|%d|%s|%s|%s|%s|%s|%s" % [pattern, c1.to_html(), c2.to_html(), c3.to_html(), size, trim_h, rough]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/room_surface.gdshader")
		m.set_shader_parameter("pattern", pattern)
		m.set_shader_parameter("c1", c1)
		m.set_shader_parameter("c2", c2)
		m.set_shader_parameter("c3", c3)
		m.set_shader_parameter("scale", size)
		m.set_shader_parameter("trim_h", trim_h)
		m.set_shader_parameter("roughness", rough)
		_mats[key] = m
	return _mats[key]


static func box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, collide := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = side(pos)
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
	l.position = side(pos)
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
	l.position = side(pos)
	l.rotation.y = -yaw if flipped() else yaw
	l.layers = LAYER
	parent.add_child(l)
	return l


## Hülle: Boden, Wände, Decke (alles schließt und kollidiert) mit Flächenmustern, Fußleiste, Tür in der +Z-Wand und Fenster
## zur Straße. `style`: "floor" und "wall" je als [pattern, c1, c2, c3, size, trim_h] (nach room_surface), "ceil" als Farbe
## oder gleiches Feld. Die Kleinteile (Leisten, Rahmen) kommen in `b`.
static func shell(parent: Node3D, b: RoomBatch, w: float, d: float, h: float, style: Dictionary, rng: RandomNumberGenerator) -> void:
	var t := 0.2
	var wall_c: Color = (style["wall"] as Array)[1]
	var sk := (style["trim"] as Color) if style.has("trim") else wall_c.darkened(0.45)
	var f := _surf(style["floor"])
	var wl := _surf(style["wall"])
	var cl: ShaderMaterial = _surf(style["ceil"]) if style["ceil"] is Array else mat(style["ceil"] as Color)
	if not plan.is_empty():
		_shell_in_house(parent, b, w, d, h, f, wl, cl, sk)
		return
	box(parent, Vector3(w + 2 * t, t, d + 2 * t), Vector3(0, -t / 2.0, 0), f, true)
	box(parent, Vector3(w + 2 * t, t, d + 2 * t), Vector3(0, h + t / 2.0, 0), cl, true)
	box(parent, Vector3(w + 2 * t, h, t), Vector3(0, h / 2.0, -d / 2.0 - t / 2.0), wl, true)
	box(parent, Vector3(w + 2 * t, h, t), Vector3(0, h / 2.0, d / 2.0 + t / 2.0), wl, true)
	box(parent, Vector3(t, h, d), Vector3(-w / 2.0 - t / 2.0, h / 2.0, 0), wl, true)
	box(parent, Vector3(t, h, d), Vector3(w / 2.0 + t / 2.0, h / 2.0, 0), wl, true)
	# Fußleisten und Deckenleiste
	_trim(b, w, d, h, sk)
	door(b, parent, d)
	windows(parent, b, w, d, h, rng)


static func _trim(b: RoomBatch, w: float, d: float, h: float, sk: Color) -> void:
	b.box(Vector3(w, 0.1, 0.03), Vector3(0, 0.05, -d / 2.0 + 0.015), sk)
	b.box(Vector3(0.03, 0.1, d), Vector3(-w / 2.0 + 0.015, 0.05, 0), sk)
	b.box(Vector3(0.03, 0.1, d), Vector3(w / 2.0 - 0.015, 0.05, 0), sk)
	b.box(Vector3(w, 0.07, 0.05), Vector3(0, h - 0.035, -d / 2.0 + 0.025), sk.lightened(0.1))
	b.box(Vector3(0.05, 0.07, d), Vector3(-w / 2.0 + 0.025, h - 0.035, 0), sk.lightened(0.1))
	b.box(Vector3(0.05, 0.07, d), Vector3(w / 2.0 - 0.025, h - 0.035, 0), sk.lightened(0.1))


## Hülle eines Raums, der wirklich im Haus steht (Auftrag 62): dünne Seitenwände, vorn eine Wand mit Tür und den echten Fenstern der
## Ladenfront. Türblätter und ihr Verhalten macht `ShopRoom`.
static func _shell_in_house(parent: Node3D, b: RoomBatch, w: float, d: float, h: float, f: Material, wl: Material, cl: Material, sk: Color) -> void:
	var t := RoomPlan.side
	var v := RoomPlan.wall
	var full := w + 2.0 * t
	var len_z := d + t + v
	var mid_z := (v - t) * 0.5
	# Man sieht den Boden 3 cm höher, als man darauf geht: Das Pflaster läuft unter den Häusern weiter, bis zu 2,5 cm hoch, und schiene sonst durch
	box(parent, Vector3(full, 0.2, len_z), Vector3(0, -0.07, mid_z), f)
	add_solid(Vector3(full, 0.2, len_z), Transform3D(Basis.IDENTITY, Vector3(0, -0.1, mid_z)))
	box(parent, Vector3(full, t, len_z), Vector3(0, h + t * 0.5, mid_z), cl, true)
	box(parent, Vector3(full, h, t), Vector3(0, h * 0.5, -d * 0.5 - t * 0.5), wl, true)
	for s: float in [-1.0, 1.0]:
		box(parent, Vector3(t, h, d), Vector3(s * (w + t) * 0.5, h * 0.5, 0), wl, true)
	add_solid(Vector3(float(plan["door_w"]), 0.2, 0.8), Transform3D(Basis.IDENTITY, RoomPlan.door(plan, v + 0.35) + Vector3(0, -0.1, 0)))      # Schwelle unter der Ladenfront
	# Vorderwand: Stücke zwischen den Öffnungen
	var sill := float(plan["sill"])
	var head := float(plan["head"])
	var z := d * 0.5 + v * 0.5
	box(parent, Vector3(full, h - head, v), Vector3(0, (h + head) * 0.5, z), wl, true)
	var gaps: Array = (plan["spans"] as Array).duplicate()
	gaps.append([float(plan["door_x"]) - float(plan["door_w"]) * 0.5, float(plan["door_x"]) + float(plan["door_w"]) * 0.5, true])
	gaps.sort_custom(func(p: Array, q: Array) -> bool: return float(p[0]) < float(q[0]))
	var x := -full * 0.5
	for g: Array in gaps + [[full * 0.5, full * 0.5]]:
		var x0 := float(g[0])
		var x1 := float(g[1])
		if x0 - x > 0.005:
			box(parent, Vector3(x0 - x, head, v), Vector3((x + x0) * 0.5, head * 0.5, z), wl, true)
			b.box(Vector3(x0 - x, 0.1, 0.03), Vector3((x + x0) * 0.5, 0.05, d * 0.5 - 0.015), sk)
		if g.size() == 2 and x1 - x0 > 0.05:
			box(parent, Vector3(x1 - x0, sill, v), Vector3((x0 + x1) * 0.5, sill * 0.5, z), wl, true)
			b.box(Vector3(x1 - x0 + 0.04, 0.04, v + 0.06), Vector3((x0 + x1) * 0.5, sill + 0.005, z - 0.03), sk.lightened(0.25))      # Fensterbank
			glass(parent, Vector3(x1 - x0, head - sill - 0.02, 0.02), Vector3((x0 + x1) * 0.5, (sill + head) * 0.5 + 0.01, d * 0.5 + v + GLASS_OUT))
		x = maxf(x, x1)
	_trim(b, w, d, h, sk)
	b.box(Vector3(float(plan["door_w"]) - 0.1, 0.02, 0.7), RoomPlan.door(plan, -0.42) + Vector3(0, 0.032, 0), Color(0.2, 0.2, 0.22), 0.0, false)   # Fußmatte


const GLASS_OUT := 0.06                    # so weit vor der Hauswand sitzt die Scheibe (die Ladenfront steht 24 cm davor)


static func glass(parent: Node3D, size: Vector3, pos: Vector3, collide := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(size.x, size.y)
	mi.mesh = quad
	mi.material_override = glass_material()
	mi.position = side(pos)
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


static func _surf(a: Array) -> ShaderMaterial:
	var c2: Color = a[2] if a.size() > 2 else Color(0.5, 0.5, 0.5)
	var c3: Color = a[3] if a.size() > 3 else Color(0.2, 0.2, 0.2)
	var size: float = a[4] if a.size() > 4 else 0.3
	var trim_h: float = a[5] if a.size() > 5 else 1.2
	return surface(int(a[0]), a[1], c2, c3, size, trim_h)


## Tür (nur Optik; der ansprechbare Körper kommt vom ShopSystem): dunkles Blatt mit Rahmen, Glas, Griff, Fußmatte.
static func door(b: RoomBatch, parent: Node3D, d: float) -> void:
	var z := d / 2.0 - 0.03
	var pane := Color(0.62, 0.78, 0.9)
	b.box(Vector3(1.1, 2.2, 0.04), Vector3(0, 1.1, z), Color(0.19, 0.13, 0.1))
	b.box(Vector3(0.6, 0.9, 0.05), Vector3(0, 1.55, z - 0.01), pane.lerp(Color(0.8, 0.88, 0.95), daylight), 0.25 + 0.5 * daylight)
	b.box(Vector3(1.3, 0.1, 0.06), Vector3(0, 2.25, z), Color(0.3, 0.25, 0.2))
	b.box(Vector3(0.09, 2.3, 0.06), Vector3(-DOOR_HALF + 0.02, 1.15, z), Color(0.3, 0.25, 0.2))
	b.box(Vector3(0.09, 2.3, 0.06), Vector3(DOOR_HALF - 0.02, 1.15, z), Color(0.3, 0.25, 0.2))
	b.box(Vector3(0.04, 0.3, 0.06), Vector3(0.42, 1.0, z - 0.04), Color(0.75, 0.75, 0.78))     # Griff
	b.box(Vector3(1.0, 0.02, 0.7), Vector3(0, 0.01, d / 2.0 - 0.4), Color(0.2, 0.2, 0.22), 0.0, false)   # Fußmatte
	text(parent, "Ausgang", Vector3(0, 2.5, z - 0.03), PI, 0.004, Color(0.6, 0.95, 0.65), 40)


## Schaufenster links und rechts der Tür: Scheibe (Shader room_window), Rahmen, Sims, dazu Licht. Der Tag fällt hell herein,
## nachts bleibt ein Schimmer Laternenlicht.
static func windows(parent: Node3D, b: RoomBatch, w: float, d: float, h: float, rng: RandomNumberGenerator) -> void:
	var x0 := 0.85
	var x1 := w / 2.0 - 0.2
	var ww := x1 - x0
	if ww < 0.6:
		return
	var y0 := 0.9
	var hh := minf(1.5, h - y0 - 0.4)
	var z := d / 2.0 - 0.04
	var frame := Color(0.2, 0.17, 0.15)
	var seed_base := float(rng.randi() % 100)
	for side in [-1.0, 1.0]:
		var cx: float = side * (x0 + x1) / 2.0
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/room_window.gdshader")
		m.set_shader_parameter("daylight", daylight)
		m.set_shader_parameter("seed", seed_base + (3.0 if side > 0.0 else 0.0))
		var pane := MeshInstance3D.new()
		var qm := BoxMesh.new()
		qm.size = Vector3(ww, hh, 0.03)
		pane.mesh = qm
		pane.material_override = m
		pane.position = Vector3(cx, y0 + hh / 2.0, z)
		pane.layers = LAYER
		pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(pane)
		b.box(Vector3(ww + 0.12, 0.06, 0.09), Vector3(cx, y0 + hh + 0.03, z - 0.03), frame)
		b.box(Vector3(ww + 0.12, 0.06, 0.09), Vector3(cx, y0 - 0.03, z - 0.03), frame)
		b.box(Vector3(0.06, hh, 0.09), Vector3(cx - ww / 2.0 - 0.03, y0 + hh / 2.0, z - 0.03), frame)
		b.box(Vector3(0.06, hh, 0.09), Vector3(cx + ww / 2.0 + 0.03, y0 + hh / 2.0, z - 0.03), frame)
		b.box(Vector3(0.04, hh, 0.07), Vector3(cx, y0 + hh / 2.0, z - 0.03), frame)                 # Sprosse
		b.box(Vector3(ww + 0.2, 0.04, 0.2), Vector3(cx, y0 - 0.08, z - 0.12), frame.lightened(0.15))   # Fensterbank
		if daylight > 0.05:
			lamp(parent, Vector3(cx, 1.9, d / 2.0 - 0.9), Color(0.85, 0.92, 1.0), 1.1 * daylight, 5.5)
		else:
			lamp(parent, Vector3(cx, 1.7, d / 2.0 - 0.7), Color(1.0, 0.72, 0.42), 0.35, 3.5)
