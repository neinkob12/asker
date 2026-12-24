extends Node3D
## Ziehende Wolken, Sonnenscheibe, Mond und Sterne (Auftrag 67, docs/details.md, „Himmel“). Alles in einem Bild je Bildpunkt des Himmels
## (`shaders/himmel.gdshader`), ohne den eigentlichen Himmel anzufassen: Jede Änderung an ihm rechnet die Spiegelungen neu.
## Wie bewölkt es ist, sagt das Wetter (`day_night.weather.gray`), dazu schwankt die Bewölkung über den Tag.

const DRIFT := 0.0035                    # Zug der Wolken bei wenig Wind (Einheiten je Sekunde), Wind macht sie schneller
const DRIFT_WIND := 0.012
const LAYERS := {1: 5, 2: 4, 3: 3}       # Feinheit je Grafikstufe
const DAYS_PER_MOON := 29.5

var cover := 0.35                        # Bewölkung, wie sie gerade zu sehen ist
var _sys: DetailsSystem
var _mat: ShaderMaterial
var _dome: MeshInstance3D
var _drift := Vector2.ZERO
var _wind := 0.2
var _since := 0.0


func setup(sys: DetailsSystem) -> void:
	_sys = sys
	_dome = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 24
	s.rings = 12
	s.is_hemisphere = true
	_dome.mesh = s
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/himmel.gdshader")
	_mat.render_priority = -100            # vor allem anderen Durchsichtigen
	_dome.material_override = _mat
	_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dome.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_dome.extra_cull_margin = 16000.0
	_dome.ignore_occlusion_culling = true
	add_child(_dome)
	Events.on("weather_changed", _on_weather)
	tick(0.0)


func _exit_tree() -> void:
	Events.off("weather_changed", _on_weather)


func _on_weather(d: Dictionary) -> void:
	_wind = float(d.get("wind", 0.2))


## Bewölkung ohne Wetter: langsam wechselnd, jeder Tag anders.
static func fair_cover(day: int, hour: float) -> float:
	var t := day * 24.0 + hour
	return clampf(0.30 + 0.20 * sin(t * 0.61 + 1.3) + 0.14 * sin(t * 1.73) + 0.10 * sin(t * 0.17), 0.04, 0.7)


## −1 (Vollmond) bis 1 (Neumond); nie ganz dunkel, damit immer eine Sichel steht.
static func moon_phase(day: int) -> float:
	return clampf(cos(TAU * (day + 11.0) / DAYS_PER_MOON), -1.0, 0.82)


func tick(delta: float) -> void:
	var dn: DayNight = _sys.game.get("day_night")
	if dn == null:
		return
	var show_it := dn.under < 0.5 and dn.look == null       # der Vorzeige-Platz bringt seinen eigenen Himmel mit
	if _dome.visible != show_it:
		_dome.visible = show_it
	if not show_it:
		return
	_drift += Vector2(1.0, 0.35) * (DRIFT + DRIFT_WIND * _wind) * delta
	_mat.set_shader_parameter("zug", _drift)
	_since += delta
	if delta > 0.0 and _since < 0.25:                # alles andere ändert sich langsam
		return
	delta = _since
	_since = 0.0
	var want := maxf(fair_cover(GameState.day, dn.hour), float(dn.weather.get("gray", 0.0)))
	cover = want if delta <= 0.0 else move_toward(cover, want, delta * 0.05)
	var elev := dn._sun_elevation()
	var az := dn.sun.rotation.y
	# Die sichtbare Scheibe geht wirklich unter, auch wenn das Licht zum Rechnen flach stehen bleibt
	var e := deg_to_rad(elev)
	var to_sun := Vector3(sin(az) * cos(e), sin(e), cos(az) * cos(e))
	var to_moon := dn.moon.global_basis.z.normalized()
	_mat.set_shader_parameter("sonne", to_sun)
	_mat.set_shader_parameter("mond", to_moon)
	_mat.set_shader_parameter("oben", dn.sky_mat.sky_top_color)
	_mat.set_shader_parameter("rand", dn.sky_mat.sky_horizon_color)
	_mat.set_shader_parameter("nacht", 1.0 - smoothstep(-11.0, -1.0, elev))
	_mat.set_shader_parameter("glut", smoothstep(-13.0, -3.0, elev) * (1.0 - smoothstep(5.0, 16.0, elev)))
	_mat.set_shader_parameter("decke", cover)
	_mat.set_shader_parameter("mondphase", moon_phase(GameState.day))
	_mat.set_shader_parameter("lagen", int(LAYERS[DetailsSystem.level()]))
