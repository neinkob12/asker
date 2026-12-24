class_name AutoFein
extends Node
## Feine Netze an fahrenden und fahrbaren Autos (Auftrag 68, docs/platz/natur.md): dieselben wie bei den geparkten, damit der Stil nicht springt,
## sobald eines losfährt. Das alte Netz bleibt, wo es ist, und trägt weiter Schatten, Scheiben (samt Sprüngen, Leuten und Blut) und Wischer; seine
## übrigen Flächen werden unsichtbar überschrieben. Darüber liegt das feine: Beulen, Knicke und offene Türen rechnet `platz/teile.gdshaderinc` aus
## denselben Werten wie `CarDamage`. Brennt oder explodiert ein Auto, gilt wieder ganz das alte Netz.

const KINDS := ["door_l", "door_r", "door_rl", "door_rr", "hood", "trunk", "back_l", "back_r"]      # Nummer 1 bis 8 (tools/platz/build_autos.py)
const WHEELS := 1 << 11
const WIPERS := 1 << 12
const RANGE := {2: 32.0, 1: 14.0}            # m bis zur Kamera
const LEAVE := 5.0                           # so viel weiter weg geht es wieder zurück
const MOST := {2: 8, 1: 3}
const DENTS := 12                            # wie `BEULEN` im Shader

static var _hide: ShaderMaterial             # wirft nur Schatten
static var _gone: ShaderMaterial             # gar nichts

var on := false
var worn := {}                               # Karosserie (Instanznummer) -> Kleid
var _scan := 0.0
var _count := -1


func _init() -> void:
	process_priority = 100                   # nach allem, was in diesem Bild noch ein Netz tauscht


static func hide_material(shadow: bool) -> ShaderMaterial:
	if _hide == null:
		_hide = ShaderMaterial.new()
		_hide.shader = load("res://shaders/platz/verborgen.gdshader")
		_gone = _hide.duplicate()
		_gone.set_shader_parameter("schatten", 0.0)
	return _hide if shadow else _gone


func apply(v: bool) -> void:
	on = v
	if not on:
		for id: int in worn:
			(worn[id] as Kleid).take_off()
		worn.clear()
	_scan = 0.0


func _process(delta: float) -> void:
	if not on:
		return
	_scan -= delta
	var n := get_tree().get_node_count_in_group("vehicles") + get_tree().get_node_count_in_group("traffic_vehicles")
	if _scan <= 0.0 or n != _count:
		_scan = 0.25
		_count = n
		_choose()
	for id: int in worn.keys():
		var k: Kleid = worn[id]
		if not k.update(_scan == 0.25):
			k.take_off()
			worn.erase(id)


## Welche Autos es gerade tragen: die nächsten, höchstens `MOST`.
func _choose() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	var reach: float = RANGE.get(PlatzLook.quality, 0.0)
	var list: Array = []
	for car: Node3D in get_tree().get_nodes_in_group("vehicles") + get_tree().get_nodes_in_group("traffic_vehicles"):
		var view := view_of(car)
		if view == null:
			continue
		var d := car.global_position.distance_to(at)
		if d < reach + (LEAVE if worn.has(view.get_instance_id()) else 0.0):
			list.append([d, car, view])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	list.resize(mini(list.size(), int(MOST.get(PlatzLook.quality, 0))))
	var keep := {}
	for e: Array in list:
		var id: int = (e[2] as Node).get_instance_id()
		keep[id] = true
		if not worn.has(id):
			worn[id] = Kleid.new(e[1], e[2])
	for id: int in worn.keys():
		if not keep.has(id):
			(worn[id] as Kleid).take_off()
			worn.erase(id)


## Karosserie eines Autos, das ein feines Netz tragen kann, sonst null.
static func view_of(car: Node3D) -> MeshInstance3D:
	if not is_instance_valid(car) or not car.is_inside_tree() or not car.is_visible_in_tree():
		return null
	var view := car.get("body_mi" if car is Vehicle else "_body_mi") as MeshInstance3D
	if view == null or view.mesh == null or not view.is_visible_in_tree() or not AutoLook.has(model_of(car)):
		return null
	if view.material_overlay != null or view.material_override != null or car is Vehicle and (car as Vehicle).has_exploded:
		return null
	return view


static func model_of(car: Node3D) -> String:
	if car is Vehicle:
		return (car as Vehicle).model_name
	var veh: Variant = car.get("veh")
	return String(veh.model) if veh != null else ""


## Ein Auto im feinen Kleid.
class Kleid:
	extends RefCounted
	var car: Node3D
	var view: MeshInstance3D
	var fine: MeshInstance3D
	var leaves := {}                         # Teil -> MeshInstance3D am Türblatt
	var brakes: Array[MeshInstance3D] = []
	var ground: MeshInstance3D               # weicher Schatten am Boden
	var model := ""
	var own: Array = []                      # eigene Materialien, sobald das Auto verbeult ist
	var _old := {}                           # MeshInstance3D -> {Fläche: Material}, wie es vorher war
	var _sign := ""
	var _dirt := -1.0
	var _lamps := Vector3(-1, 0, 0)
	var _em: Node                            # `TrafficEmergency` eines Einsatzwagens, sonst null
	var _labels := {}                        # Aufschrift -> x, wie es vorher war

	func _init(c: Node3D, v: MeshInstance3D) -> void:
		car = c
		view = v
		model = AutoFein.model_of(c)
		fine = _layer(view)
		_em = car.get_node_or_null("Einsatz")
		if _em == null:
			_em = view.get_node_or_null("Einsatz")
		ground = MeshInstance3D.new()
		ground.name = "FeinSchatten"
		ground.mesh = AutoLook.shadow(model)
		ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		car.add_child(ground)
		_wheels(true)

	## Der Schatten liegt dort, wo die Reifen stehen; in der Luft und auf dem Dach gibt es keinen.
	func _shade() -> void:
		var up := car.global_basis.y.normalized()
		var low := 0.0
		var n := 0
		for w in _views():
			low += (car.to_local((w.spin_node as Node3D).global_position)).y - float(w._spec["radius"])
			n += 1
		var stands := n > 0 and up.y > 0.8
		if car is Vehicle:
			stands = stands and (car as Vehicle).wheels.any(func(w: VehicleWheel3D) -> bool: return w.is_in_contact())
			if (car as Vehicle).freeze or (car as Vehicle).sleeping:
				stands = up.y > 0.8
		ground.visible = stands
		if stands:
			ground.position.y = low / n

	func _layer(parent: Node3D) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.name = "Fein"
		mi.mesh = AutoLook.mesh(model)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF          # den Schatten wirft weiter das alte Netz
		mi.lod_bias = 64.0                        # gerechnete Stufen reißen an den Fugen der Türen auf
		parent.add_child(mi)
		for s in mi.mesh.get_surface_count():
			if (mi.mesh as ArrayMesh).surface_get_name(s) in ["glass", "schatten"]:
				mi.set_surface_override_material(s, AutoFein.hide_material(false))
		return mi

	## Falsch, wenn das Auto sein Kleid ablegen muss (weg, verbrannt, unsichtbar).
	func update(slow: bool) -> bool:
		if not is_instance_valid(car) or not is_instance_valid(view) or not is_instance_valid(fine) or AutoFein.view_of(car) != view:
			return false
		_cover(view)
		var mask := AutoFein.WHEELS | AutoFein.WIPERS
		var rig := view.get_node_or_null("Klappen") as PanelRig
		var open: Dictionary = rig.panels if rig != null else {}
		for kind: String in open:
			var at := AutoFein.KINDS.find(kind) + 1
			var leaf := open[kind]["mi"] as MeshInstance3D
			if at == 0 or leaf.mesh == null:
				continue
			mask |= 1 << at
			_cover(leaf)
			if not leaves.has(kind) or not is_instance_valid(leaves[kind]) or (leaves[kind] as Node).get_parent() != leaf:
				leaves[kind] = _layer(leaf)
				(leaves[kind] as MeshInstance3D).set_instance_shader_parameter("teile", -float(at))
				_sign = ""
		for kind: String in leaves.keys():
			if not open.has(kind):
				if is_instance_valid(leaves[kind]):
					(leaves[kind] as Node).queue_free()
				leaves.erase(kind)
		if car is Vehicle:
			for kind: String in (car as Vehicle).lost_parts:
				if kind in AutoFein.KINDS:
					mask |= 1 << (AutoFein.KINDS.find(kind) + 1)
		_materials(mask)
		_light()
		_shade()
		_foil(true)
		if slow:
			var dirt: Variant = view.get_instance_shader_parameter("schmutz")
			if dirt != null and float(dirt) != _dirt:
				_dirt = float(dirt)
				for mi in _all():
					mi.set_instance_shader_parameter("schmutz", _dirt)
			_wheels(true)
		return true

	func _all() -> Array[MeshInstance3D]:
		var out: Array[MeshInstance3D] = [fine]
		for k: String in leaves:
			if is_instance_valid(leaves[k]):
				out.append(leaves[k])
		return out

	## Versteckt die Flächen des alten Netzes, die das feine zeichnet. Das Netz oder seine Materialien können jederzeit neu gesetzt werden.
	func _cover(mi: MeshInstance3D) -> void:
		var mesh := mi.mesh as ArrayMesh
		for s in mesh.get_surface_count():
			var part := mesh.surface_get_name(s)
			if part in ["glass", "splitter", "liner", "plastic"]:
				continue
			var now := mi.get_surface_override_material(s)
			if now == AutoFein.hide_material(true):
				return                                    # noch alles, wie wir es gelassen haben
			if not _old.has(mi):
				_old[mi] = {}
				mi.set_instance_shader_parameter("teile", -100.0)      # vom alten Kunststoff nur noch die Wischer
			_old[mi][part] = now
			mi.set_surface_override_material(s, AutoFein.hide_material(true))

	func _uncover(mi: MeshInstance3D) -> void:
		mi.set_instance_shader_parameter("teile", 0.0)
		var mesh := mi.mesh as ArrayMesh
		if mesh == null:
			return
		for s in mini(mesh.get_surface_count(), mi.get_surface_override_material_count()):
			if mi.get_surface_override_material(s) == AutoFein.hide_material(true):
				mi.set_surface_override_material(s, (_old[mi] as Dictionary).get(mesh.surface_get_name(s)))

	## Streifen und Aufschrift der Einsatzwagen sind am alten Blech gemessen und lägen im neuen: Den Streifen zeichnet der Lack, die Schrift rückt vor.
	func _foil(dress: bool) -> void:
		if not is_instance_valid(_em):
			return
		for node: Variant in _em.get("coat"):
			if not is_instance_valid(node):
				continue
			if node is Label3D:
				var x: float = _labels.get_or_add(node, (node as Label3D).position.x)
				(node as Label3D).position.x = x + signf(x) * 0.035 if dress else x
			elif node is MeshInstance3D:
				(node as MeshInstance3D).visible = not dress
				for kind: String in leaves:                       # der Anteil auf einer offenen Tür (`PanelRig._take_coat`)
					if is_instance_valid(leaves[kind]):
						for c in (leaves[kind] as Node).get_parent().get_children():
							if c is MeshInstance3D and (c as MeshInstance3D).material_override == (node as MeshInstance3D).material_override:
								(c as MeshInstance3D).visible = not dress

	func _stripe() -> StandardMaterial3D:
		if is_instance_valid(_em):
			for node: Variant in _em.get("coat"):
				if is_instance_valid(node) and node is MeshInstance3D:
					return (node as MeshInstance3D).material_override as StandardMaterial3D
		return null

	func _paint() -> Material:
		if car is Vehicle:
			var list: Array = (car as Vehicle).car_damage.paints()
			return list[0] if not list.is_empty() else null
		return (_old.get(view, {}) as Dictionary).get("paint")

	func _materials(mask: int) -> void:
		var d: CarDamage = (car as Vehicle).car_damage if car is Vehicle else null
		var lost: Dictionary = (car as Vehicle).lost_parts if d != null else {}
		var paint := _paint()
		var sig := "%d|%s|" % [mask, paint.get_instance_id() if paint != null else 0]
		if d != null:
			sig += "%d|%.3f|%.3f|%s|%s" % [d.dents.size(), d._bend_front, d._bend_rear, d._bend_side, lost.keys()]
		if sig == _sign:
			return
		_sign = sig
		fine.set_instance_shader_parameter("teile", float(mask))
		var broken := d != null and (not d.dents.is_empty() or d._bend_front > 0.001 or d._bend_rear > 0.001 or lost.has("bumper_f") or lost.has("bumper_r"))
		var mesh := fine.mesh as ArrayMesh
		var stripe := _stripe()
		own.clear()
		for s in mesh.get_surface_count():
			var part := mesh.surface_get_name(s)
			if part in ["glass", "schatten"]:
				own.append(AutoFein.hide_material(false))
				continue
			var m: Material = paint if part == "paint" else mesh.surface_get_material(s)
			if broken and m is ShaderMaterial and part != "gummi":
				m = m.duplicate()
				_dents(m, d, lost)
			if stripe != null and part == "paint" and m is ShaderMaterial:
				m = m if broken else m.duplicate()
				(m as ShaderMaterial).set_shader_parameter("streifen", Vector4(TrafficEmergency.STRIPE_Y, 0.1, view.get_aabb().size.z * 0.5 * TrafficEmergency.STRIPE_LENGTH * 0.5, 1.0))
				(m as ShaderMaterial).set_shader_parameter("streifen_farbe", stripe.albedo_color)
			own.append(m)
		for mi in _all():
			for s in own.size():
				mi.set_surface_override_material(s, own[s])

	func _dents(m: ShaderMaterial, d: CarDamage, lost: Dictionary) -> void:
		var list := d.dents
		if list.size() > AutoFein.DENTS:              # die tiefsten, in ihrer Reihenfolge
			var deep := list.map(func(e: Array) -> float: return e[3])
			deep.sort()
			var least: float = deep[deep.size() - AutoFein.DENTS]
			list = list.filter(func(e: Array) -> bool: return e[3] >= least)
			list.resize(AutoFein.DENTS)
		var at := PackedVector4Array()
		var way := PackedVector4Array()
		for e: Array in list:
			at.append(Vector4(e[0].x, e[0].y, e[0].z, e[2]))
			way.append(Vector4(e[1].x, e[1].y, e[1].z, e[3]))
		var count := at.size()
		at.resize(AutoFein.DENTS)
		way.resize(AutoFein.DENTS)
		m.set_shader_parameter("kaputt", 1.0)
		m.set_shader_parameter("beulen", count)
		m.set_shader_parameter("beule_ort", at)
		m.set_shader_parameter("beule_weg", way)
		m.set_shader_parameter("beule_max", d._max_dent)
		m.set_shader_parameter("knick", Vector4(d._bend_front, d._bend_rear, d._bend_side, d._rear_side))
		m.set_shader_parameter("knick_lage", Vector4(d.hood_back_z, d.trunk_front_z, d.hood_y, d.trunk_y))
		m.set_shader_parameter("wagen", Vector4(d.size.x, d.size.y, d.size.z, d.base_y))
		m.set_shader_parameter("ohne_stange", Vector2(1.0 if lost.has("bumper_f") else 0.0, 1.0 if lost.has("bumper_r") else 0.0))
		var plates := AutoLook.plates(model)
		m.set_shader_parameter("schild_vorn", plates[0])
		m.set_shader_parameter("schild_hinten", plates[1])

	## Scheinwerfer und Rücklichter leuchten wie die des alten Netzes.
	func _light() -> void:
		var v := Vector3.ZERO
		if car is Vehicle:
			var d := (car as Vehicle).car_damage
			v = Vector3(_glow(d.light_materials[0]), _glow(d.light_materials[1]), _glow(d.rear_material))
		else:
			var mesh := view.mesh as ArrayMesh
			for s in mesh.get_surface_count():
				match mesh.surface_get_name(s):
					"light_front":
						v.x = _glow(mesh.surface_get_material(s))
						v.y = v.x
					"light_rear":
						v.z = _glow(mesh.surface_get_material(s))
			var brake := car.get("_brake") as Node3D
			if brake != null and brake.visible:
				v.z = 3.2
				for box in brake.get_children():
					(box as Node3D).visible = false
		if v.is_equal_approx(_lamps):
			return
		_lamps = v
		for mi in _all():
			mi.set_instance_shader_parameter("lampen", v)

	static func _glow(m: Material) -> float:
		var sm := m as StandardMaterial3D
		return sm.emission_energy_multiplier if sm != null and sm.emission_enabled else 0.0

	## Räder: Der Gummi eines platten Reifens und ein verbranntes Rad bleiben das alte Netz.
	func _wheels(dress: bool) -> void:
		var meshes := AutoLook.meshes(model)
		if dress and brakes.is_empty():
			for w in _views():
				var side := "l" if bool(w._spec["left"]) else "r"
				var b := MeshInstance3D.new()
				b.mesh = meshes["bremse_" + side]
				b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				w.steer_node.add_child(b)
				brakes.append(b)
		for w in _views():
			var good: Mesh = meshes["rad_l" if bool(w._spec["left"]) else "rad_r"]
			if dress and w.spin_node.mesh == w._spec["mesh"] and w.steer_node.scale.is_equal_approx(Vector3.ONE):
				w.spin_node.mesh = good
				w.spin_node.lod_bias = 8.0
			elif not dress and w.spin_node.mesh == good:
				w.spin_node.mesh = w._spec["mesh"]
				w.spin_node.lod_bias = 1.0

	func _views() -> Array:
		if car is Vehicle:
			return (car as Vehicle).wheel_views
		return (car.get("_wheels") as Array).map(func(w: Dictionary) -> Node: return w["node"])

	func take_off() -> void:
		_foil(false)
		for mi: Variant in _old:
			if is_instance_valid(mi):
				_uncover(mi)
		for mi: Variant in [fine, ground] + leaves.values() + brakes:
			if is_instance_valid(mi):
				for i in (mi as MeshInstance3D).get_surface_override_material_count():      # sonst sterben die eigenen Materialien vor dem Netz
					(mi as MeshInstance3D).set_surface_override_material(i, null)
				(mi as Node).queue_free()
		if is_instance_valid(car):
			_wheels(false)
			var brake := car.get("_brake") as Node3D if not car is Vehicle else null
			if brake != null:
				for box in brake.get_children():
					(box as Node3D).visible = true
