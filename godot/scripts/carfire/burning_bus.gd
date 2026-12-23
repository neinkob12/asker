extends StaticBody3D
## Ein brennender, dann ausgebrannter Bus (Auftrag 56, System `carfire`). Er hat den Verkehr verlassen und steht als Hindernis auf der
## Straße (Gruppe `road_obstacles`). Dieselben Felder wie `Vehicle` (`burning`, `has_exploded`, `fire_left`, `_extinguish`), damit
## Feuerwehr, Anzeige und Kettenreaktion beide gleich behandeln.

const W := preload("res://scripts/carfire/wreck_balance.gd")
const B := preload("res://scripts/carfire/carfire_balance.gd")

var burning := false
var wrecked := true
var has_exploded := false
var driven := false
var model_name := "bus_solo"
var hl := 6.0
var hw := 1.3
var fire: Blaze
var _t := 0.0
var _warned := false
var _mesh: MeshInstance3D
var _skin: ShaderMaterial
var _blast := 0                         # die Knalle nacheinander (Ablauf wie beim Auto, `WreckBalance.BLASTS`)
var _since := 0.0
var _wreck: BusWreck
var _paint := Color(0.5, 0.5, 0.5)


func setup(info: Dictionary) -> void:
	name = "Busbrand"
	hl = float(info["hl"])
	hw = float(info["hw"])
	model_name = String(info["model"])
	collision_layer = 4
	collision_mask = 0
	add_to_group("burn_wrecks")
	add_to_group("road_obstacles")
	var mesh := CarModels.merged(model_name)
	var a := mesh.get_aabb()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(hw * 2.0, a.end.y, hl * 2.0)
	cs.shape = box
	cs.position.y = a.end.y * 0.5
	add_child(cs)
	_mesh = MeshInstance3D.new()
	_mesh.mesh = mesh
	TrafficBody._paint_surfaces(_mesh, info["paint"])
	add_child(_mesh)
	if info["paint"] is Color:
		_paint = info["paint"]


## Der Motor eines Busses sitzt hinten.
func ignite(_sure := true) -> void:
	if burning or has_exploded:
		return
	burning = true
	_skin = CarFx.burn_skin(Vector3(0, 1.4, hl * 0.85))
	_mesh.material_overlay = _skin
	_make_fire()
	Events.send("vehicle_burning", {"vehicle": self, "pos": global_position})


func fire_left() -> float:
	return PhysicsBalance.EXPLODE_DELAY * 1.4 - _t if burning and not has_exploded else INF


func _physics_process(delta: float) -> void:
	if has_exploded:
		_since += delta
		while _blast < W.BLASTS.size() and _since >= float(W.BLASTS[_blast]["after"]):
			if _blast > 0:                          # der erste ist `_explode`
				var b: Dictionary = W.BLASTS[_blast]
				var at := global_transform * Vector3(0, 1.4, -hl * 0.7 * float(b["z"]))
				CarFx.boom(get_parent(), at, float(b["size"]) * B.BUS_SCALE)
				_wreck.burst(self, _blast, at, float(b["kick"]))
			_blast += 1
	if not burning:
		return
	if fire == null or not is_instance_valid(fire) or fire.state == "out":      # gelöscht oder ausgebrannt
		_extinguish()
		return
	if has_exploded:
		return
	if fire.fuse_runs():
		_t += delta
		_skin.set_shader_parameter("reach", CarBurn.reach_at(_t / (PhysicsBalance.EXPLODE_DELAY * 1.4)) * hl * 2.0)
	if fire_left() < PhysicsBalance.EXPLODE_WARN and not _warned:
		_warned = true
		_wreck = BusWreck.new(_mesh.mesh, hl, hw)
		fire.flare()
		CarFx.hiss(self, Vector3(0, 1.5, hl * 0.8))
		Events.send("vehicle_fire_warning", {"vehicle": self, "pos": global_position, "left": fire_left()})
	if fire_left() <= 0.0:
		_explode()


func _explode() -> void:
	has_exploded = true
	_t = maxf(_t, PhysicsBalance.EXPLODE_DELAY * 1.4)
	var pos := global_transform * Vector3(0, 1.4, hl * 0.35)
	CarFx.boom(get_parent(), pos, B.BUS_SCALE)
	if _wreck == null:
		_wreck = BusWreck.new(_mesh.mesh, hl, hw)
	_wreck.strip(_mesh, _paint)
	_wreck.burst(self, 0, pos, 1.1)
	_mesh.rotation.z = 0.02
	_mesh.position.y = -0.14                     # Reifen sind weg
	var box := AABB(Vector3(-hw, 0.0, -hl), Vector3(hw * 2.0, 2.9, hl * 2.0))
	Blast.run(self, pos, box, B.BUS_BLAST)
	burning = true
	if fire == null or not is_instance_valid(fire) or fire.state == "out":
		_make_fire()
	fire.after_blast(PhysicsBalance.FIRE_BURN_TIME)
	Events.send("vehicle_exploded", {"vehicle": self, "pos": pos, "scale": B.BUS_SCALE, "blast": B.BUS_BLAST, "box": box})


func _extinguish() -> void:
	burning = false
	if _skin != null:
		_skin.set_shader_parameter("hot", 0.0)
	if fire != null and is_instance_valid(fire):
		fire.kill()


## Heckmotor zuerst, dann das Dach, dann der ganze Innenraum.
func _make_fire() -> void:
	var top := 2.9
	fire = Blaze.start(self, [
		{"pos": Vector3(0, 1.4, hl - 0.2), "extent": Vector3(hw * 0.7, 0.4, 0.25), "size": 1.5, "zone": AABB(Vector3(-hw, 0, hl - 2.0), Vector3(hw * 2.0, top, 2.4))},
		{"pos": Vector3(0, 2.7, hl * 0.5), "extent": Vector3(hw * 0.7, 0.08, hl * 0.35), "size": 1.5, "after": 2.0, "zone": AABB(Vector3(-hw, 0, 0), Vector3(hw * 2.0, top, hl))},
		{"pos": Vector3(0, 1.7, -hl * 0.35), "extent": Vector3(hw * 1.0, 0.3, hl * 0.4), "size": 1.4, "after": 5.0, "zone": AABB(Vector3(-hw, 0, -hl), Vector3(hw * 2.0, top, hl * 2.0))}],
		Vector3(0, 3.0, hl * 0.5), 1.8)
	fire.fuse = fire_left


func obstacle_info() -> Dictionary:
	var fwd := -global_transform.basis.z
	return {"pos": Vector2(global_position.x, global_position.z), "dir": Vector2(fwd.x, fwd.z).normalized(), "hl": hl, "hw": hw, "kind": "wreck"}
