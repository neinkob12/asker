extends StaticBody3D
## Ein brennender, dann ausgebrannter Bus (Auftrag 56, System `carfire`). Er hat den Verkehr verlassen und steht als Hindernis auf der
## Straße (Gruppe `road_obstacles`). Dieselben Felder wie `Vehicle` (`burning`, `has_exploded`, `fire_left`, `_extinguish`), damit
## Feuerwehr, Anzeige und Kettenreaktion beide gleich behandeln.

const B := preload("res://scripts/carfire/carfire_balance.gd")

var burning := false
var wrecked := true
var has_exploded := false
var driven := false
var model_name := "bus_solo"
var hl := 6.0
var hw := 1.3
var _t := 0.0
var _warned := false
var _mesh: MeshInstance3D
var _flames: Array = []
var _smoke: CPUParticles3D
var _light: OmniLight3D
var _sound: AudioStreamPlayer3D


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


## Der Motor eines Busses sitzt hinten.
func ignite(_sure := true) -> void:
	if burning or has_exploded:
		return
	burning = true
	var back := Vector3(0, 1.5, hl - 0.25)
	_flames.append(CarFx.make_flames(self, back, Vector3(hw * 0.7, 0.4, 0.2), 1.5))
	_flames.append(CarFx.make_flames(self, Vector3(0, 2.9, hl * 0.5), Vector3(hw * 0.6, 0.05, hl * 0.35), 1.5))
	_smoke = CarFx.make_smoke(self, Vector3(0, 3.1, hl * 0.6))
	CarFx.smoke_stage(_smoke, 3)
	_light = CarFx.make_fire_light(self, back + Vector3(0, 0.8, 0.8))
	_sound = CarFx.make_fire_sound(self, back)
	Events.send("vehicle_burning", {"vehicle": self, "pos": global_position})


func fire_left() -> float:
	return PhysicsBalance.EXPLODE_DELAY * 1.4 - _t if burning and not has_exploded else INF


func _physics_process(delta: float) -> void:
	if not burning:
		return
	_t += delta
	if _light != null:
		_light.light_energy = 2.6 + sin(_t * 17.0) * 0.5 + sin(_t * 9.3) * 0.4
	if has_exploded:
		if _t > PhysicsBalance.EXPLODE_DELAY * 1.4 + PhysicsBalance.FIRE_BURN_TIME:
			_extinguish()
		return
	if fire_left() < PhysicsBalance.EXPLODE_WARN and not _warned:
		_warned = true
		CarFx.hiss(self, Vector3(0, 1.5, hl * 0.8))
		Events.send("vehicle_fire_warning", {"vehicle": self, "pos": global_position, "left": fire_left()})
	if fire_left() <= 0.0:
		_explode()


func _explode() -> void:
	has_exploded = true
	_t = maxf(_t, PhysicsBalance.EXPLODE_DELAY * 1.4)
	var pos := global_transform * Vector3(0, 1.4, hl * 0.35)
	CarFx.boom(get_parent(), pos, B.BUS_SCALE)
	_mesh.material_override = CarFx.char_material()
	_mesh.rotation.z = 0.02
	_mesh.position.y = -0.14                     # Reifen sind weg
	CarFx.blast(self, pos, B.BUS_RADIUS, 1.2)
	Events.send("vehicle_exploded", {"vehicle": self, "pos": pos, "scale": B.BUS_SCALE})


func _extinguish() -> void:
	burning = false
	for f in _flames:
		(f as CPUParticles3D).emitting = false
	if _smoke != null:
		CarFx.smoke_stage(_smoke, 2)
	if _light != null:
		_light.visible = false
	if _sound != null:
		_sound.queue_free()
		_sound = null


func obstacle_info() -> Dictionary:
	var fwd := -global_transform.basis.z
	return {"pos": Vector2(global_position.x, global_position.z), "dir": Vector2(fwd.x, fwd.z).normalized(), "hl": hl, "hw": hw, "kind": "wreck"}
