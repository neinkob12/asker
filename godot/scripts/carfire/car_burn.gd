class_name CarBurn
extends RefCounted
## Was am brennenden Auto selbst passiert (Auftrag 66, docs/autobrand.md): Der Lack verkohlt vom Motorraum nach hinten, Scheiben und Reifen platzen,
## sobald das Feuer sie erreicht, die Haube springt auf, das Dach sackt ein. Ablauf als Daten in `wreck_balance.gd`; `advance` läuft mit der Zündschnur.

const W := preload("res://scripts/carfire/wreck_balance.gd")

var reach := 0.0                         # so weit ist das Feuer vom Motor aus (m)
var source := Vector3.ZERO
var wreck: CarWreck                      # wird im Hintergrund geschnitten, solange es noch brennt
var _skin: ShaderMaterial
var _step := 0
var _panes: Array = []                   # Scheiben, die noch heil sind
var _lights := true


func _init(v: Vehicle) -> void:
	source = Vector3(0.0, v.car_damage.hood_y, -v.size.z * 0.32)
	_panes = range(v.car_damage.glass.pane_count())
	_skin = CarFx.burn_skin(source)
	v.body_mi.material_overlay = _skin


static func reach_at(share: float) -> float:
	var pts: Array = W.REACH
	for i in range(1, pts.size()):
		var b: Vector2 = pts[i]
		if share <= b.x:
			var a: Vector2 = pts[i - 1]
			return lerpf(a.y, b.y, (share - a.x) / (b.x - a.x))
	return (pts[-1] as Vector2).y


## `t` = Sekunden Brand.
func advance(v: Vehicle, t: float) -> void:
	reach = maxf(reach, reach_at(t / PhysicsBalance.EXPLODE_DELAY) * v.size.z)
	_skin.set_shader_parameter("reach", reach)
	if _lights and reach > v.size.z * 0.18:
		_lights = false
		v._update_lights(0.0, 0.0)
	for i in v.wheels.size():
		if not v.wheel_flat[i] and _gone_past(v.wheels[i].position, v.size.z * W.TIRE_LAG):
			CarFx.burst_tire(v, i)
			CarFx.boom(CarFx.holder(v), v.wheels[i].global_position, 0.16)
	for p: int in _panes.duplicate():
		if _gone_past(v.car_damage.glass.center(p), v.size.z * W.PANE_LAG):
			_panes.erase(p)
			_break(v, p)
			break                                     # höchstens eine je Schritt: jede baut das Netz neu
	while _step < W.STEPS.size() and t >= float(W.STEPS[_step]["at"]):
		_do(v, W.STEPS[_step])
		_step += 1
	if wreck == null and t >= PhysicsBalance.EXPLODE_DELAY - PhysicsBalance.EXPLODE_WARN * 0.5:
		wreck = CarWreck.new(v)


## Gelöscht: nichts glimmt mehr, der Schaden bleibt.
func cool() -> void:
	_skin.set_shader_parameter("hot", 0.0)


func _gone_past(p: Vector3, lag: float) -> bool:
	return reach - (p - source).length() > lag


func _break(v: Vehicle, p: int) -> void:
	var g := v.car_damage.glass
	if g.laminated(p):
		g.hit(p, g.center(p), 0.9, false)
	if g.open(p):
		CarFx.crumbs(v, p)
	v.glass_level = maxi(v.glass_level, 2)
	CarFx.show_glass(v)


func _do(v: Vehicle, s: Dictionary) -> void:
	match String(s["what"]):
		"sag":
			var at := Vector3(0.0, v.car_damage.base_y + v.size.y * float(s["y"]), v.size.z * float(s["z"]))
			v.car_damage.dent(at, Vector3.DOWN, float(s["deep"]))
		"hood":
			v.car_damage.set_bend(1.0, v.car_damage._bend_rear, v._rng.randf_range(-1.0, 1.0))
			v.apply_impulse(Vector3.UP * v.mass * 0.5, v.global_basis * Vector3(0, 0, -v.size.z * 0.4))
	v.body_mi.mesh = v.car_damage.mesh
	if s.has("boom"):
		CarFx.boom(CarFx.holder(v), v.to_global(Vector3(0.0, v.car_damage.hood_y, -v.size.z * 0.36)), float(s["boom"]))
