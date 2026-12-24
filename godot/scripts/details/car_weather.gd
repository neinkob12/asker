extends Node3D
## Regen, Wischer und Schmutz an den Autos (Auftrag 67, docs/details.md). Schreibt zwei Werte für alle Shader (`wetter_nass`, `wetter_regen`), die
## Uhr der Wischer und je Auto in der Nähe zwei Werte: Schmutz und „wischt gerade“. Alles andere rechnen `paint`, `autoscheibe` und `autoplastik`.

const RANGE := 70.0
const WIPE := Vector2(1.7, 0.95)         # s je Zug bei Niesel und bei Guss
const DIRT_PER_KM := 0.05
const DIRT_WET := 3.0                    # so viel schneller auf nasser Straße, wenn es nicht mehr regnet
const RAIN_WASH := 0.004                 # Schmutz je Sekunde im Guss
const FOUNTAIN_WASH := 0.25              # je Sekunde in der Fontäne
const RAIN_FROM := 0.06                  # ab hier wischt man

var _sys: DetailsSystem
var _clock := 0.0
var _rain := 0.0
var _wet := 0.0
var _scan := 0.0
var _near: Array = []                    # Vehicle in der Nähe
var stats := {"wiping": 0}


func setup(sys: DetailsSystem) -> void:
	_sys = sys
	Events.on("weather_changed", _on_weather)
	Events.on("fire_douse", _on_douse)


func _exit_tree() -> void:
	Events.off("weather_changed", _on_weather)
	Events.off("fire_douse", _on_douse)
	_globals(0.0, 0.0)


func _on_weather(d: Dictionary) -> void:
	_rain = clampf(float(d.get("rain", 0.0)), 0.0, 1.0)
	_wet = clampf(float(d.get("wet", 0.0)), 0.0, 1.0)
	_globals(_wet, _rain)


static func _globals(wet: float, rain: float) -> void:
	RenderingServer.global_shader_parameter_set("wetter_nass", wet if DetailsSystem.level() < 3 else 0.0)
	RenderingServer.global_shader_parameter_set("wetter_regen", rain if DetailsSystem.level() < 3 else 0.0)


## Schmutz eines fahrbaren Autos, 0 bis 1.
static func dirt_of(car: Node) -> float:
	return float(car.get_meta("dirt", 0.35))


func wash(car: Node, amount: float) -> void:
	_set_dirt(car, dirt_of(car) - amount)


func _set_dirt(car: Node, value: float) -> void:
	car.set_meta("dirt", clampf(value, 0.0, 1.0))
	_write(car, "schmutz", snappedf(dirt_of(car), 0.01))


## Nur, was es noch gibt: Zwischen zwei Suchläufen kann ein Auto verschwinden, und schon das Zuweisen an eine getippte Variable wäre ein Fehler.
func _alive() -> Array:
	return _near.filter(func(c: Variant) -> bool: return is_instance_valid(c))


func _on_douse(d: Dictionary) -> void:
	if String(d.get("kind", "")) != "water":
		return
	for car: Node3D in _alive():
		if is_instance_valid(car) and car.global_position.distance_to(d["pos"]) < float(d.get("radius", 1.0)) + 1.6:
			wash(car, FOUNTAIN_WASH * float(d.get("amount", 1.0)))


## Karosserien eines Autos: das fahrbare hat eine, der Verkehr drei Stufen.
static func _meshes(car: Node) -> Array:
	var out: Array = []
	if car.get("body_mi") is MeshInstance3D:
		out.append(car.get("body_mi"))
	if car.get("_near") is Node3D:
		out.append_array((car.get("_near") as Node3D).find_children("*", "MeshInstance3D", false, false))
	for k: String in ["_mid", "_far"]:
		if car.get(k) is MeshInstance3D:
			out.append(car.get(k))
	return out


static func _write(car: Node, key: String, value: float) -> void:
	if car.get_meta("shown_" + key, -1.0) == value:
		return
	car.set_meta("shown_" + key, value)
	for m: MeshInstance3D in _meshes(car):
		m.set_instance_shader_parameter(key, value)


func tick(delta: float) -> void:
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.4
		_look(0.4)
	if _rain <= RAIN_FROM and stats["wiping"] == 0:
		return
	var before := _clock
	_clock = fposmod(_clock + delta / lerpf(WIPE.x, WIPE.y, _rain), 1000.0)
	for m: Dictionary in CarScreen.all_materials():
		(m["glass"] as ShaderMaterial).set_shader_parameter("w_uhr", _clock)
		(m["plastic"] as ShaderMaterial).set_shader_parameter("w_uhr", _clock)
	if floorf(before) != floorf(_clock):                 # nur in der Ruhelage an- und ausschalten, sonst springen die Blätter
		_switch()


func _switch() -> void:
	var n := 0
	for car: Node in _alive():
		var on := _rain > RAIN_FROM and _runs(car)
		_write(car, "wischen", 1.0 if on else 0.0)
		n += int(on)
	stats["wiping"] = n


static func _runs(car: Node) -> bool:
	var v: Variant = car.get("veh")
	if v != null:
		return v.state != "wreck"
	return bool(car.get("driven")) and not bool(car.get("wrecked"))


func _look(step: float) -> void:
	_near.clear()
	var me := _sys.player_pos()
	for c: Node3D in _sys.cars():
		if c.global_position.distance_to(me) < RANGE:
			var car := c
			var v: Variant = car.get("veh")
			_near.append(car)
			if not car.has_meta("dirt"):
				var z := randf() if v == null else fposmod(float(v.id) * 0.61803, 1.0)
				car.set_meta("dirt", 0.12 + 0.75 * z * z)
			var add := 0.0
			var speed := absf(float(car.get("speed"))) if car.get("speed") != null else 0.0
			if speed > 1.0:
				add += speed * step * 0.001 * DIRT_PER_KM * (DIRT_WET if _wet > 0.3 and _rain < 0.1 else 1.0)
			if _rain > 0.1:
				add -= RAIN_WASH * _rain * step
			_set_dirt(car, dirt_of(car) + add)


func cheats(add: Callable, _place: Callable) -> void:
	add.call("Details", "Autos waschen", func() -> String: return _all_near(0.0))
	add.call("Details", "Autos einsauen", func() -> String: return _all_near(1.0))


func clear() -> void:
	_near.clear()
	stats["wiping"] = 0


func _all_near(value: float) -> String:
	for car: Node in _alive():
		_set_dirt(car, value)
	return "%d Autos in der Nähe" % _near.size()
