class_name AlltagDrops
extends Node3D
## Was auf dem Boden landet (Auftrag 69 H): Einkäufe, die herunterfallen und wegrollen, Kleckse, Krümel. Leichte Körper auf keiner Ebene:
## Sie liegen auf der Straße, stoßen aber niemanden an. Du trittst sie im Laufen weg, Autos fahren sie platt.

const B := preload("res://scripts/alltag/alltag_balance.gd")
## Modell -> Form ("ball" oder "box"), Klang beim Aufprall, `hart` = m/s, ab denen es kaputtgeht, `wird` = Modell danach, `rollt` = Bremse
const KINDS := {
	"orange": {"form": "ball", "ton": "frucht", "bremse": 0.35, "platt": Color(0.80, 0.42, 0.06)},
	"apfel": {"form": "ball", "ton": "frucht", "bremse": 0.6, "platt": Color(0.62, 0.66, 0.30)},
	"ei": {"form": "ball", "ton": "ei", "hart": 1.2, "wird": "ei_kaputt"},
	"dose_konserve_a": {"form": "rolle", "ton": "dose", "bremse": 0.5},
	"brot_laib_c": {"form": "box", "ton": "papier"},
	"tetra_milch": {"form": "box", "ton": "karton", "platt": Color(0.86, 0.86, 0.82)},
	"buch_offen": {"form": "box", "ton": "karton"},
	"tuete_papier_leer": {"form": "box", "ton": "tuete", "leicht": true},
	"tuete_papier": {"form": "box", "ton": "tuete"}, "tuete_plastik": {"form": "box", "ton": "tuete"}, "jutebeutel": {"form": "box", "ton": "tuete"},
	"handtasche": {"form": "box", "ton": "tuete"}, "orangennetz": {"form": "box", "ton": "tuete"},
	"schluesselbund": {"form": "box", "ton": "schluessel"}, "taschentuch": {"form": "box", "ton": "papier", "leicht": true},
	"handy": {"form": "box", "ton": "handy", "hart": 2.0, "wird": "handy_riss"}, "handy_riss": {"form": "box", "ton": "handy"},
	"kaffeebecher": {"form": "rolle", "ton": "becher", "bremse": 0.9, "klecks": Color(0.23, 0.13, 0.07)},
	"doener_fertig": {"form": "box", "ton": "matsch", "klecks": Color(0.80, 0.74, 0.62), "gross": 0.3},
	"brezel": {"form": "box", "ton": "papier"},
	"eis_a": {"form": "box", "ton": "matsch", "hart": 0.5, "wird": "eis_klecks"}, "eis_b": {"form": "box", "ton": "matsch", "hart": 0.5, "wird": "eis_klecks"},
	"pizzakarton": {"form": "box", "ton": "karton"}, "paket": {"form": "box", "ton": "paket"},
	"koffer_0": {"form": "box", "ton": "paket"}, "koffer_1": {"form": "box", "ton": "paket"}, "hackenporsche": {"form": "box", "ton": "paket"},
	"rollator": {"form": "box", "ton": "dose"}, "gehstock": {"form": "box", "ton": "stock"},
	"knaeuel_0": {"form": "ball", "ton": "papier", "bremse": 2.0, "leicht": true}, "knaeuel_1": {"form": "ball", "ton": "papier", "bremse": 2.0, "leicht": true},
	"kamelle_0": {"form": "box", "ton": "kamelle"}, "kamelle_1": {"form": "box", "ton": "kamelle"}, "kamelle_2": {"form": "box", "ton": "kamelle"},
	"strueusschen": {"form": "box", "ton": "papier"}, "zeitung_offen": {"form": "box", "ton": "papier"},
}

var sys: AlltagSystem
var things: Array = []                   # {body, node, key, t, owner (Kennung), landed, taken, vy}
var splats: Array = []                   # {node, t, life}
var crumbs: Array = []                   # {pos, t}: Futter für Spatzen und Ratten
var _shapes := {}
var _scan := 0.0
var _rain := 0.0


func setup(s: AlltagSystem) -> void:
	sys = s


## Ein Ding fällt aus `xf` mit Anfangstempo `vel`. `owner` hebt es später auf.
func drop(key: String, xf: Transform3D, vel: Vector3, owner_id := 0, tint := Color(0, 0, 0, 0)) -> Dictionary:
	if not AlltagModels.has(key):
		return {}
	var cap := int(B.DROP_MAX[AlltagSystem.level()])
	while things.size() >= cap:
		_remove(_oldest())
	var spec: Dictionary = KINDS.get(key, {"form": "box", "ton": "papier"})
	var body := RigidBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 1
	body.mass = 0.2
	body.continuous_cd = true
	body.angular_damp = float(spec.get("bremse", 1.2))
	body.linear_damp = 1.6 if spec.has("leicht") else 0.05
	body.physics_material_override = _material(spec)
	var box := AlltagModels.box(key)
	var cs := CollisionShape3D.new()
	cs.shape = _shape(key, box, spec)
	if spec["form"] == "rolle":
		cs.rotation.x = 0.0
	body.add_child(cs)
	var node := AlltagModels.make(key, tint, B.ITEM_REACH)
	node.position = -box.get_center()                       # Schwerpunkt in der Mitte
	body.add_child(node)
	add_child(body)
	body.global_transform = Transform3D(xf.basis.orthonormalized(), xf * box.get_center())
	body.linear_velocity = vel
	body.angular_velocity = Vector3(sys.rng.randf_range(-6, 6), sys.rng.randf_range(-4, 4), sys.rng.randf_range(-6, 6))
	var t := {"body": body, "node": node, "key": key, "t": 0.0, "owner": owner_id, "landed": false, "taken": false, "vy": vel.y, "tint": tint, "r": box.size.length() * 0.5}
	things.append(t)
	return t


func _shape(key: String, box: AABB, spec: Dictionary) -> Shape3D:
	if not _shapes.has(key):
		var s := box.size
		match String(spec["form"]):
			"ball":
				var b := SphereShape3D.new()
				b.radius = (s.x + s.y + s.z) / 6.0
				_shapes[key] = b
			"rolle":
				var c := CylinderShape3D.new()
				c.radius = minf(s.x, s.z) * 0.5
				c.height = s.y
				_shapes[key] = c
			_:
				var q := BoxShape3D.new()
				q.size = Vector3(maxf(s.x, 0.02), maxf(s.y, 0.02), maxf(s.z, 0.02))
				_shapes[key] = q
	return _shapes[key]


func _material(spec: Dictionary) -> PhysicsMaterial:
	var m := PhysicsMaterial.new()
	m.bounce = 0.35 if spec["form"] == "ball" else 0.08
	m.friction = 0.7
	return m


func splat(pos: Vector3, color: Color, size := 0.42, life := 70.0) -> void:
	while splats.size() >= B.SPLAT_MAX:
		(splats[0]["node"] as Node).queue_free()
		splats.remove_at(0)
	var y := sys.ground(pos)
	if is_nan(y):
		return
	var mi := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2.ONE * size
	mi.mesh = q
	mi.material_override = _splat_material()
	mi.visibility_range_end = 24.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = Vector3(pos.x, y + 0.012, pos.z)
	mi.rotation.y = sys.rng.randf() * TAU
	mi.set_instance_shader_parameter("farbe", color)
	mi.set_instance_shader_parameter("samen", sys.rng.randf() * 20.0)
	splats.append({"node": mi, "t": 0.0, "life": life})


static var _mat: ShaderMaterial
static func _splat_material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://shaders/alltag_klecks.gdshader")
	return _mat


func crumb(pos: Vector3) -> void:
	if crumbs.size() > 24:
		crumbs.remove_at(0)
	crumbs.append({"pos": pos, "t": 0.0})


func tick(delta: float) -> void:
	var pp := sys.player_pos()
	var quick := Vector2.ZERO
	if sys.on_foot():
		var pv: Vector3 = sys.game.player.velocity
		quick = Vector2(pv.x, pv.z)
	for t: Dictionary in things.duplicate():
		var body: RigidBody3D = t["body"]
		t["t"] = float(t["t"]) + delta
		if bool(t["taken"]):
			continue
		var p := body.global_position
		if p.y < pp.y - 25.0:
			_remove(t)
			continue
		var vy := body.linear_velocity.y
		if not bool(t["landed"]) and float(t["vy"]) < -0.7 and vy > float(t["vy"]) * 0.5:
			_land(t, absf(float(t["vy"])))
			if not things.has(t):
				continue
		t["vy"] = vy
		# wegtreten: wer hindurchläuft, schubst kleine Dinge vor sich her
		if quick.length() > 1.0 and Vector2(p.x - pp.x, p.z - pp.z).length() < 0.42 and absf(p.y - pp.y) < 0.5:
			var d := Vector3(quick.x, 0, quick.y) * 1.15 + Vector3(sys.rng.randf_range(-0.5, 0.5), 0.9, sys.rng.randf_range(-0.5, 0.5))
			body.sleeping = false
			body.linear_velocity = d
			body.angular_velocity = Vector3(d.z, 0, -d.x) * 6.0
			if float(t.get("kick", -9.0)) + 0.5 < float(t["t"]):
				sys.sound(String((KINDS.get(t["key"], {}) as Dictionary).get("ton", "papier")), p, -8.0)
				sys.count("kicked")
			t["kick"] = t["t"]
	_scan -= delta
	if _scan > 0.0:
		return
	_scan = 0.12
	_squash()
	for t: Dictionary in things.duplicate():
		var p := (t["body"] as Node3D).global_position
		var d := p.distance_to(pp)
		if not bool(t["taken"]) and (d > B.DROP_FAR or (float(t["t"]) > B.DROP_LIFE and not sys.in_view(p))):
			_remove(t)
	for s: Dictionary in splats.duplicate():
		s["t"] = float(s["t"]) + 0.12 * (1.0 + 3.0 * sys.rain())
		(s["node"] as GeometryInstance3D).set_instance_shader_parameter("alter", minf(float(s["t"]) / float(s["life"]), 1.0))
		if float(s["t"]) >= float(s["life"]):
			(s["node"] as Node).queue_free()
			splats.erase(s)
	for c: Dictionary in crumbs.duplicate():
		c["t"] = float(c["t"]) + 0.12
		if float(c["t"]) > 120.0:
			crumbs.erase(c)


func _land(t: Dictionary, speed: float) -> void:
	t["landed"] = true
	var spec: Dictionary = KINDS.get(t["key"], {})
	var body: RigidBody3D = t["body"]
	var p := body.global_position
	sys.sound(String(spec.get("ton", "papier")), p, -3.0)
	if spec.has("klecks"):
		splat(p, spec["klecks"], float(spec.get("gross", 0.5)))
	if spec.has("hart") and speed > float(spec["hart"]):
		_become(t, String(spec["wird"]))


## Aus dem Ding wird ein anderes (Ei zerbricht, Eis klatscht hin, Handy bekommt einen Riss)
func _become(t: Dictionary, key: String) -> void:
	var body: RigidBody3D = t["body"]
	var p := body.global_position
	var flat := key in ["ei_kaputt", "eis_klecks"]
	(t["node"] as Node).queue_free()
	var node := AlltagModels.make(key, t["tint"], B.ITEM_REACH)
	t["key"] = key
	t["node"] = node
	if flat:
		var y := sys.ground(p)
		body.freeze = true
		body.global_transform = Transform3D(Basis(Vector3.UP, sys.rng.randf() * TAU), Vector3(p.x, (y if not is_nan(y) else p.y) + 0.004, p.z))
		body.add_child(node)
		t["stuck"] = true
	else:
		node.position = -AlltagModels.box(key).get_center()
		body.add_child(node)
	sys.count("broken")


## Räder über Obst und Kartons
func _squash() -> void:
	if things.is_empty():
		return
	var cars: Array = []
	var own: Variant = sys.game.get("current_vehicle")
	if own != null and is_instance_valid(own):
		cars.append(own)
	cars.append_array(get_tree().get_nodes_in_group("traffic_vehicles"))
	var pp := sys.player_pos()
	for c: Node3D in cars:
		if not is_instance_valid(c) or c.global_position.distance_to(pp) > 40.0:
			continue
		for t: Dictionary in things.duplicate():
			var body: RigidBody3D = t["body"]
			var l := c.global_transform.affine_inverse() * body.global_position
			if bool(t["taken"]) or t.has("stuck") or absf(l.x) > 0.95 or absf(l.x) < 0.45 or absf(l.z) > 2.2 or l.y > 0.6 or l.y < -1.2:
				continue
			var spec: Dictionary = KINDS.get(t["key"], {})
			var p := body.global_position
			if spec.has("platt"):
				splat(p, spec["platt"], 0.36)
				sys.sound("matsch", p, 0.0)
				sys.count("squashed")
				_remove(t)
			elif not t.has("flat"):
				t["flat"] = true
				(t["node"] as Node3D).scale.y = 0.35
				sys.sound("karton", p, -2.0)


func of_owner(id: int) -> Array:
	return things.filter(func(t: Dictionary) -> bool: return t["owner"] == id and not t["taken"] and not t.has("stuck"))


func _oldest() -> Dictionary:
	for t: Dictionary in things:
		if not t["taken"]:
			return t
	return things[0]


func remove(t: Dictionary) -> void:
	_remove(t)


func _remove(t: Dictionary) -> void:
	things.erase(t)
	if is_instance_valid(t["body"]):
		(t["body"] as Node).queue_free()


func clear() -> void:
	for t: Dictionary in things.duplicate():
		_remove(t)
	for s: Dictionary in splats:
		(s["node"] as Node).queue_free()
	splats.clear()
	crumbs.clear()
