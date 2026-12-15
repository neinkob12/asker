class_name DayNight
extends Node
## Tageszeit: Himmel, Sonne, Mond, Nebel, Nachtfaktor. `hour` läuft von 0 bis 24; N springt zur nächsten Voreinstellung.

signal night_changed(amount: float)

const PRESETS := [["Tag", 14.0], ["Abend", 18.7], ["Nacht", 23.5]]

var env: Environment
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var sky_mat: ProceduralSkyMaterial
var hour := 18.7
var target_hour := 18.7
var hold := false               # Zustand gerade von außen geändert (Aufgeben): Uhr nicht überschreiben, bis load_from_state kommt
var running := true             # Die Uhr läuft im Spiel (Balance.HOURS_PER_SECOND); T hält sie an
var preset_index := 1
var night := 0.0
var lamp_lights: Array = []


func setup(world_env: WorldEnvironment, sun_light: DirectionalLight3D, moon_light: DirectionalLight3D) -> void:
	env = world_env.environment
	sky_mat = env.sky.sky_material
	sun = sun_light
	moon = moon_light
	apply()


## Uhr um Stunden vorstellen (Aufgeben: 6 Stunden später); zählt Tage und Wochentag mit.
func advance_hours(hours: float) -> void:
	var h := hour + hours
	while h >= 24.0:
		h -= 24.0
		_next_day()
	hour = h
	target_hour = h
	apply()
	_sync_state()


func _next_day() -> void:
	GameState.day += 1
	GameState.weekday = posmod(GameState.weekday + 1, 7)


func _sync_state() -> void:
	if hold:
		return
	GameState.hour = hour


## Uhrzeit und Tag aus dem Spielzustand übernehmen (nach dem Laden).
func load_from_state() -> void:
	hold = false
	hour = GameState.hour
	target_hour = hour
	apply()


func cycle() -> void:
	preset_index = (preset_index + 1) % PRESETS.size()
	advance_hours(fposmod(float(PRESETS[preset_index][1]) - hour, 24.0))


func _process(delta: float) -> void:
	if running and not hold:
		var nh := hour + delta * Balance.HOURS_PER_SECOND
		if nh >= 24.0:
			_next_day()
		hour = fposmod(nh, 24.0)
		target_hour = hour
	elif absf(target_hour - hour) > 0.001:
		var diff := fposmod(target_hour - hour + 12.0, 24.0) - 12.0
		hour = fposmod(hour + signf(diff) * minf(absf(diff), delta * 3.2 + absf(diff) * delta * 1.5), 24.0)
	apply()
	_sync_state()


func clock_text() -> String:
	var h := int(hour)
	var m := int((hour - h) * 60.0)
	return "%02d:%02d" % [h, m]


func _sun_elevation() -> float:
	# 6 Uhr Aufgang, 12 Uhr höchster Stand (im Spätherbst flach), 18 Uhr Untergang; leicht verschoben für den Herbst
	return 36.0 * sin(PI * (hour - 7.2) / 11.0) - 3.0 if hour > 7.2 and hour < 18.2 else -20.0 * absf(sin(PI * (hour - 18.2) / 13.0)) - 2.0


func apply() -> void:
	var elev := _sun_elevation()
	var day_t := smoothstep(-4.0, 14.0, elev)               # 0 Nacht .. 1 Tag
	var glow_t := smoothstep(-10.0, 0.0, elev) * (1.0 - smoothstep(4.0, 22.0, elev))   # Dämmerung
	var new_night := 1.0 - smoothstep(-7.0, 3.0, elev)
	var az := deg_to_rad(-100.0 + (hour - 7.0) * 15.0)
	sun.rotation = Vector3(deg_to_rad(-maxf(elev, -2.0)), az, 0)
	sun.visible = elev > -3.0
	sun.light_energy = lerpf(0.0, 1.5, smoothstep(-2.0, 12.0, elev))
	sun.light_color = Color(1.0, 0.5, 0.25).lerp(Color(1.0, 0.93, 0.82), smoothstep(0.0, 25.0, elev))
	moon.rotation = Vector3(deg_to_rad(-48.0), az + PI, 0)
	moon.light_energy = 0.22 * new_night
	moon.visible = new_night > 0.05
	var top_day := Color(0.22, 0.42, 0.78)
	var hor_day := Color(0.62, 0.72, 0.85)
	var top_dusk := Color(0.16, 0.2, 0.42)
	var hor_dusk := Color(0.95, 0.5, 0.28)
	var top_night := Color(0.012, 0.02, 0.05)
	var hor_night := Color(0.04, 0.05, 0.1)
	var top := top_night.lerp(top_day, day_t).lerp(top_dusk, glow_t * 0.8)
	var hor := hor_night.lerp(hor_day, day_t).lerp(hor_dusk, glow_t)
	sky_mat.sky_top_color = top
	sky_mat.sky_horizon_color = hor
	sky_mat.ground_horizon_color = hor.darkened(0.25)
	sky_mat.ground_bottom_color = hor.darkened(0.6)
	sky_mat.sun_angle_max = 25.0
	env.ambient_light_energy = lerpf(0.17, 0.85, smoothstep(0.0, 1.0, day_t * 1.3 + glow_t * 0.25))
	env.ambient_light_color = Color(0.3, 0.38, 0.62).lerp(Color(0.62, 0.6, 0.58), day_t)   # nachts kühles Blau
	env.background_energy_multiplier = lerpf(0.9, 1.0, day_t)
	env.fog_light_color = Color(0.05, 0.06, 0.1).lerp(Color(0.64, 0.7, 0.78), day_t).lerp(Color(0.85, 0.5, 0.35), glow_t * 0.7)
	env.fog_density = lerpf(0.0055, 0.0022, day_t)
	env.tonemap_exposure = lerpf(1.1, 1.0, day_t)
	var n := new_night
	if absf(n - night) > 0.002:
		night = n
		Mats.set_night(night)
		Mats.set_wetness(night * 0.7)
		for l in lamp_lights:
			l.light_energy = night * 3.2
		night_changed.emit(night)
	elif not running and absf(target_hour - hour) < 0.001:
		pass
