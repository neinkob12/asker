extends Node
## Laternen (Auftrag 69, docs/betrieb.md): In der Dämmerung zünden sie nacheinander mit kurzem Flackern (Schein und Kegel im Shader `zuendung.gdshaderinc`, das
## echte Licht hier mit derselben Rechnung), rund jede sechzigste ist kaputt und flackert die ganze Nacht, um die nächste kreisen Motten.

const MOTHS := 12
const MOTH_REACH := 16.0

var sys: BetriebSystem
var stats := {"ignited": 0}
var broken := 1.0                        # Helligkeit der kaputten Laternen gerade eben
var _near: Array = []
var _mats: Array = []
var _pick := 0.0
var _t := 0.0
var _burst := 0.0
var _moths: MultiMeshInstance3D
var _moth_mat: ShaderMaterial


func setup(s: BetriebSystem) -> void:
	sys = s
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(0.045, 0.045)
	mm.mesh = q
	mm.instance_count = MOTHS
	for i in MOTHS:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(fmod(i * 0.618, 1.0), fmod(i * 0.37 + 0.2, 1.0), fmod(i * 0.71 + 0.5, 1.0), 0.0))
	_moth_mat = ShaderMaterial.new()
	_moth_mat.shader = preload("res://shaders/betrieb_motten.gdshader")
	_moths = MultiMeshInstance3D.new()
	_moths.multimesh = mm
	_moths.material_override = _moth_mat
	_moths.custom_aabb = AABB(Vector3(-1.5, -1.5, -1.5), Vector3(3, 3, 3))
	_moths.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_moths.visible = false
	add_child(_moths)


## Wie hell eine Laterne an dieser Stelle beim Stand `level` brennt (wie `zuendung` im Shader).
static func gate(p: Vector3, level: float, defekt: float) -> float:
	var ph := 0.5 + 0.34 * sin(p.x * 0.023 + p.z * 0.017) + 0.16 * sin(p.x * 1.31 + p.z * 2.17)
	var t := (level - ph * 0.45) / 0.05
	var an := 0.0 if t <= 0.0 else (1.0 if t >= 1.0 else (0.3 + 0.6 * t if fmod(t * 3.0, 1.0) > 0.45 else 0.05))
	return an * (defekt if is_broken(p) else 1.0)


static func is_broken(p: Vector3) -> bool:
	return sin(p.x * 3.7 + p.z * 5.3) > 0.9985


func tick(delta: float) -> void:
	var level := Mats.lamp_level(sys.game.day_night.night)
	var budget: StreamLights = sys.game.day_night.lamp_budget
	if level <= 0.0:
		_moths.visible = false
		return
	_t += delta
	_flicker(delta)
	_pick -= delta
	if _pick <= 0.0:
		_pick = 0.5
		_choose(budget, level)
	for l: Dictionary in _near:
		if not is_instance_valid(l["light"]):
			continue
		var g := gate(l["pos"], level, broken)
		var old := float(l.get("gate", 1.0))
		if absf(g - old) > 0.01:
			l["gate"] = g
			budget.call("_apply", l)
			if old <= 0.0 and g > 0.0:
				stats["ignited"] += 1
				sys.play("knopf", l["pos"], -13.0, 26.0, 0.5)


## Kaputte Röhre: meist an, dann ein Schauer kurzer Aussetzer, manchmal eine ganze Weile dunkel.
func _flicker(delta: float) -> void:
	_burst -= delta
	if _burst < -4.0:
		_burst = randf_range(0.6, 3.2)
	var was := broken
	if _burst <= 0.0:
		broken = 0.92
	elif _burst > 2.6:
		broken = 0.04
	else:
		broken = 0.12 if sin(_t * 47.0) + sin(_t * 31.0) > 0.35 else 0.85
	if broken != was:
		for m: ShaderMaterial in _mats:
			m.set_shader_parameter("defekt", broken)


func _choose(budget: StreamLights, level: float) -> void:
	if _mats.is_empty():
		for m: Variant in Mats._glows:
			if m is ShaderMaterial and (m.shader as Shader).resource_path.get_file() in ["lampglow.gdshader", "lichtkegel.gdshader"]:
				_mats.append(m)
	if budget == null:
		return
	_near = budget.lamps.filter(func(l: Dictionary) -> bool: return bool(l["on"]) or float(l["w"]) > 0.0)
	var me := sys.player_pos()
	var best := MOTH_REACH
	var at := Vector3.INF
	for l: Dictionary in _near:
		var d := (l["pos"] as Vector3).distance_to(me)
		if d < best and gate(l["pos"], level, 1.0) >= 1.0:
			best = d
			at = l["pos"]
	var wet := float(sys.game.day_night.weather.get("wet", 0.0))
	_moths.visible = at != Vector3.INF and wet < 0.3 and level > 0.6
	if _moths.visible:
		_moths.global_position = at


func clear() -> void:
	_pick = 0.0


func cheats(add: Callable, place: Callable) -> void:
	add.call("Stadtbetrieb", "Zur kaputten Laterne", func() -> String:
		var best: Vector3 = Vector3.INF
		for l: Dictionary in sys.game.day_night.lamp_budget.lamps:
			if is_broken(l["pos"]) and (l["pos"] as Vector3).distance_to(sys.player_pos()) < best.distance_to(sys.player_pos()):
				best = l["pos"]
		if best == Vector3.INF:
			return "Keine gefunden"
		place.call(Vector3(best.x + 2.0, 0.3, best.z + 2.0), best)
		return "Nachts flackert sie")
