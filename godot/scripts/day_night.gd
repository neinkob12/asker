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
var lamp_budget: StreamLights          # Laternen mit Lichtbudget (Auftrag 55); fehlt es, setzt `apply` alle Lichter selbst
## Wetter (Auftrag 55, Strang life): das Wetter-System legt hier fertige Werte ab (`set_weather`), `apply` mischt sie ein.
## Felder: sun_mul, gray (0 bis 1), gray_day, gray_night (Color), fog_add, fog_mix (0 bis 1), fog_color (Color), ambient_mul,
## flash_ambient, flash_sun, night_floor (Lampen und Fenster an, auch tagsüber), wet (Boden nass 0 bis 1). Leer = kein Wetter.
var weather := {}
var _wet_shown := -1.0
## Auftrag 56 (`tempo`): Himmel und Sonnenstand werden nur gesetzt, wenn man es sehen könnte. Jede Änderung am Himmel oder an der
## Sonne lässt Godot die Spiegelung des Himmels neu rechnen (Würfelbild mit allen Rauheitsstufen), vorher also in jedem Bild.
const SKY_STEP := 0.004                 # Farbschritt (1/255), ab dem der Himmel neu gesetzt wird
const SUN_STEP := 0.0012                # Winkelschritt der Sonne im Bogenmaß (0,07 Grad), etwa zwei bis drei Schritte pro Sekunde
const GOLD_SUN := 0.95                  # Auftrag 56 (`gefuehl`): so viel stärker scheint die Sonne kurz vor dem Untergang
const MOON := 0.4
const AMBIENT_NIGHT := 0.46             # Umgebungslicht nachts (vorher 0,34 und sehr blau)
var look: Node = null                   # Auftrag 68: Licht des Vorzeige-Platzes (scripts/platz/licht.gd), null = altes Bild
var under := 0.0                        # Auftrag 62: 0 oben, 1 in der U-Bahn-Station (kein Himmel, keine Sonne, Kunstlicht)
var sky_sets := 0                       # so oft wurde der Himmel neu gesetzt (Prüfung `check_perf_police`)
var _sky_top := Color(-1, -1, -1)
var _sky_hor := Color(-1, -1, -1)


func setup(world_env: WorldEnvironment, sun_light: DirectionalLight3D, moon_light: DirectionalLight3D) -> void:
	env = world_env.environment
	sky_mat = env.sky.sky_material
	# Spiegelung des Himmels in einem Bild statt über acht verteilt gerechnet: für diesen glatten Himmel sieht man keinen Unterschied, und
	# sie kostet gemessen rund ein Fünfzehntel (Auftrag 56, docs/leistung.md)
	env.sky.process_mode = Sky.PROCESS_MODE_REALTIME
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


## Wetterwerte setzen (siehe `weather`); leeres Dictionary schaltet das Wetter ab.
func set_weather(w: Dictionary) -> void:
	weather = w
	apply()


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


func _differs(a: Color, b: Color) -> bool:
	return maxf(maxf(absf(a.r - b.r), absf(a.g - b.g)), absf(a.b - b.b)) >= SKY_STEP


## Sonne oder Mond drehen, aber nur in Schritten, die man nicht sieht (Schatten wandern je Schritt höchstens rund einen Zentimeter je Meter Höhe).
func _aim(light: DirectionalLight3D, rot: Vector3) -> void:
	var now := light.rotation
	if absf(angle_difference(now.x, rot.x)) + absf(angle_difference(now.y, rot.y)) >= SUN_STEP:
		light.rotation = rot


func apply() -> void:
	var elev := _sun_elevation()
	var day_t := smoothstep(-4.0, 14.0, elev)               # 0 Nacht .. 1 Tag
	# Dämmerung: von knapp über dem Horizont bis weit darunter (breit, damit der Abend lange orange-blau bleibt)
	var glow_t := smoothstep(-16.0, -2.0, elev) * (1.0 - smoothstep(3.0, 18.0, elev))
	var new_night := 1.0 - smoothstep(-11.0, -1.0, elev)   # beim Start (Abend) erst ein Drittel Nacht
	var moon_night := new_night                            # der Mond hängt nur an der echten Nacht, nicht am Gewitterhimmel
	var wx := weather
	if not wx.is_empty():
		new_night = maxf(new_night, float(wx.get("night_floor", 0.0)))   # Gewitterhimmel: Lampen und Fenster gehen an
	var az := deg_to_rad(-100.0 + (hour - 7.0) * 15.0)
	# Die Sonne sitzt in der Dämmerung flach über dem Horizont (mindestens 7 Grad), damit Dächer, Wände und Autos noch
	# Licht und lange Schatten bekommen; ihre Stärke nimmt ab, wenn sie unter dem Horizont steht.
	_aim(sun, Vector3(deg_to_rad(-maxf(elev, 7.0)), az, 0))
	var day_energy := lerpf(0.0, 1.5, smoothstep(-2.0, 12.0, elev))
	var dusk_fill := 1.05 * glow_t * (1.0 - smoothstep(0.0, 10.0, elev))
	# Goldene Stunde (Auftrag 56, `gefuehl`): eine flache Sonne wirft warmes, kräftiges Licht statt eines matten Rests
	var gold_t := smoothstep(-3.0, 4.0, elev) * (1.0 - smoothstep(9.0, 20.0, elev))
	var sun_energy := maxf(day_energy, dusk_fill) + GOLD_SUN * gold_t
	if not wx.is_empty():
		sun_energy = sun_energy * float(wx["sun_mul"]) + float(wx["flash_sun"])
	sun_energy *= 1.0 - under
	if absf(sun_energy - sun.light_energy) >= SKY_STEP:      # auch die Stärke der Sonne geht in den Himmel ein
		sun.light_energy = sun_energy
	sun.visible = sun.light_energy > 0.02
	var sun_col := Color(1.0, 0.5, 0.25).lerp(Color(1.0, 0.93, 0.82), smoothstep(0.0, 25.0, elev))
	sun_col = sun_col.lerp(Color(1.0, 0.68, 0.48), glow_t * (1.0 - smoothstep(0.0, 12.0, elev)))
	sun_col = sun_col.lerp(Color(1.0, 0.66, 0.36), gold_t * 0.7)
	if _differs(sun_col, sun.light_color):
		sun.light_color = sun_col
	_aim(moon, Vector3(deg_to_rad(-48.0), az + PI, 0))
	moon_night *= 1.0 - under
	if absf(MOON * moon_night - moon.light_energy) >= SKY_STEP:
		moon.light_energy = MOON * moon_night
		moon.light_color = Color(0.74, 0.79, 0.94)          # Auftrag 56: blasser Mond statt Blaulicht
	moon.visible = moon_night > 0.05
	var top_day := Color(0.22, 0.42, 0.78)
	var hor_day := Color(0.62, 0.72, 0.85)
	var top_dusk := Color(0.17, 0.26, 0.52)        # kühles Blau oben
	var hor_dusk := Color(0.98, 0.56, 0.3)         # orangener Rest am Horizont
	var top_night := Color(0.03, 0.036, 0.07)
	var hor_night := Color(0.15, 0.115, 0.135)      # Auftrag 56: über der Stadt steht nachts warmer Dunst von den Laternen
	var top := top_night.lerp(top_day, day_t).lerp(top_dusk, glow_t * 0.85)
	var hor := hor_night.lerp(hor_day, day_t).lerp(hor_dusk, glow_t)
	if not wx.is_empty():
		# Wolkendecke: Himmel und Horizont gehen ins Graue (am Tag hell, nachts dunkel)
		var gcol: Color = (wx["gray_night"] as Color).lerp(wx["gray_day"] as Color, day_t)
		var gk := float(wx["gray"])
		top = top.lerp(gcol, gk)
		hor = hor.lerp(gcol.lightened(0.08), gk * (1.0 - glow_t * 0.4))
	if _differs(top, _sky_top) or _differs(hor, _sky_hor):
		_sky_top = top
		_sky_hor = hor
		sky_sets += 1
		GrafikProbe.set_sky(top, hor)
		sky_mat.sky_top_color = top
		sky_mat.sky_horizon_color = hor
		sky_mat.ground_horizon_color = hor.darkened(0.25)
		sky_mat.ground_bottom_color = hor.darkened(0.6)
		if sky_mat.sun_angle_max != 25.0:
			sky_mat.sun_angle_max = 25.0
	# Umgebungslicht: nachts bewusst nicht schwarz (Formen, Autos und Kleinkram bleiben lesbar), in der Dämmerung kühl
	env.ambient_light_energy = lerpf(AMBIENT_NIGHT, 0.85, smoothstep(0.0, 1.0, day_t * 1.3)) + 0.3 * glow_t
	env.ambient_light_color = Color(0.45, 0.43, 0.54).lerp(Color(0.62, 0.6, 0.58), day_t).lerp(Color(0.68, 0.55, 0.52), glow_t * 0.6)   # nachts nur noch leicht kühl
	if not wx.is_empty():
		env.ambient_light_energy = env.ambient_light_energy * float(wx["ambient_mul"]) + float(wx["flash_ambient"])
	env.background_energy_multiplier = lerpf(0.95, 1.0, day_t)
	env.fog_light_color = Color(0.125, 0.105, 0.125).lerp(Color(0.64, 0.7, 0.78), day_t).lerp(Color(0.74, 0.5, 0.4), glow_t * 0.6)
	env.fog_density = lerpf(0.0042, 0.0022, day_t)         # leichter Dunst
	if not wx.is_empty():
		env.fog_density += float(wx["fog_add"])
		env.fog_light_color = env.fog_light_color.lerp((wx["fog_color"] as Color) * lerpf(0.25, 1.0, day_t), float(wx["fog_mix"]))
	env.tonemap_exposure = lerpf(1.15, 1.0, day_t)
	env.glow_intensity = lerpf(0.85, 0.55, day_t)           # Lichter strahlen nachts etwas aus
	env.glow_hdr_threshold = lerpf(1.0, 1.1, day_t)
	if GrafikProbe.on:
		_probe_mood(day_t, glow_t, wx)
	else:
		env.adjustment_saturation = 1.08
		env.adjustment_contrast = 1.05
		env.ambient_light_sky_contribution = 0.55
	if look != null:
		look.mood(elev, wx)
	elif env.fog_light_energy != 1.0:
		_plain()
	if under > 0.0:
		_below()
	var n := new_night
	if absf(n - night) > 0.002:
		night = n
		Mats.set_night(night)
		if lamp_budget != null:
			lamp_budget.set_night(night, Mats.lamp_level(night))
		else:
			for l in lamp_lights:
				l.light_energy = Mats.lamp_level(night) * 3.0
		night_changed.emit(night)
	elif not running and absf(target_hour - hour) < 0.001:
		pass
	# Nasser Boden: die Nacht allein macht ihn schon etwas glänzend, Regen mehr
	var wet := maxf(night * 0.7, float(wx.get("wet", 0.0)))
	if absf(wet - _wet_shown) > 0.003:
		_wet_shown = wet
		Mats.set_wetness(wet)


## Werte, die nur der Vorzeige-Platz verstellt, zurück auf den Stand davor.
func _plain() -> void:
	env.fog_light_energy = 1.0
	sun.light_angular_distance = 0.0


## Unter der Erde (Auftrag 62): Umgebungslicht der Röhren statt Himmel, kaum Dunst, ruhige Belichtung; `under` mischt entlang der Treppe.
func _below() -> void:
	env.ambient_light_energy = lerpf(env.ambient_light_energy, UndergroundLook.AMBIENT_ENERGY, under)
	env.ambient_light_color = env.ambient_light_color.lerp(UndergroundLook.AMBIENT, under)
	env.ambient_light_sky_contribution = lerpf(env.ambient_light_sky_contribution, 0.0, under)
	env.fog_light_color = env.fog_light_color.lerp(UndergroundLook.FOG, under)
	env.fog_density = lerpf(env.fog_density, 0.0025, under)
	env.volumetric_fog_density = lerpf(env.volumetric_fog_density, 0.0, under)
	env.adjustment_saturation = lerpf(env.adjustment_saturation, 1.0, under)
	UndergroundLook.tone(env, under)


## Stimmung der Grafikprobe (Auftrag 57): Schatten am Tag weniger blau, abends wärmer, nachts mehr Kontrast bei gleicher Lesbarkeit; dazu
## Dunst im Raum (nur Stufe „hoch“), der bei Regen und Nebel dichter wird.
func _probe_mood(day_t: float, glow_t: float, wx: Dictionary) -> void:
	env.ambient_light_sky_contribution = lerpf(0.45, 0.22, day_t)
	env.ambient_light_color = env.ambient_light_color.lerp(Color(0.74, 0.68, 0.6), 0.75 * day_t * (1.0 - glow_t)).lerp(Color(0.6, 0.5, 0.46), 0.5 * (1.0 - day_t) * (1.0 - glow_t))
	if day_t < 0.5:
		env.ambient_light_energy *= 1.35
	env.volumetric_fog_density = lerpf(0.012, 0.0025, day_t) + 0.004 * glow_t + float(wx.get("fog_add", 0.0)) * 1.2
	env.volumetric_fog_albedo = env.fog_light_color.lightened(0.5)
	env.adjustment_saturation = lerpf(1.02, 1.05, day_t) + 0.06 * glow_t
	env.adjustment_contrast = lerpf(1.08, 1.06, day_t)
