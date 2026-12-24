extends Node
## Vorzeige-Platz, Teil „Licht“ (Auftrag 68, docs/platz/licht.md): Himmel aus HDR-Aufnahmen, Sonne und Belichtung je Tageszeit, Licht, das
## zurückfällt, Farbkurve und Kanten. `DayNight.apply` rechnet wie immer das alte Bild und ruft danach `mood`; `GraphicsLevel.apply` ruft
## `level`. Aus heißt: beide rufen nichts auf, und `_restore` stellt alles zurück, was `DayNight` nicht selbst jedes Mal setzt.

## Stimmung nach Höhe der Sonne (Grad). sun = Stärke, col = Farbe der Sonne, exp = Belichtung, fog = Dunst, vol = Dunst im Raum.
static var MOODS := [
	{"at": 30.0, "sun": 4.8, "col": Color(1.0, 0.925, 0.80), "exp": 0.78, "fog": 0.0011, "vol": 0.0016, "sat": 1.06, "glow": 0.35},
	{"at": 14.0, "sun": 4.4, "col": Color(1.0, 0.84, 0.64), "exp": 0.86, "fog": 0.0014, "vol": 0.0022, "sat": 1.06, "glow": 0.4},
	{"at": 5.0, "sun": 3.0, "col": Color(1.0, 0.64, 0.36), "exp": 1.10, "fog": 0.0015, "vol": 0.0024, "sat": 1.05, "glow": 0.5},
	{"at": 0.0, "sun": 0.7, "col": Color(1.0, 0.47, 0.22), "exp": 1.7, "fog": 0.0019, "vol": 0.0030, "sat": 1.04, "glow": 0.6},
	{"at": -4.0, "sun": 0.0, "col": Color(1.0, 0.42, 0.22), "exp": 1.9, "fog": 0.0024, "vol": 0.0045, "sat": 1.04, "glow": 0.7},
	{"at": -13.0, "sun": 0.0, "col": Color(1.0, 0.42, 0.22), "exp": 1.5, "fog": 0.0024, "vol": 0.0042, "sat": 1.05, "glow": 0.8},
]
const Himmel := preload("res://scripts/platz/licht/himmel.gd")
const Regen := preload("res://scripts/platz/licht/regen.gd")
const Rueck := preload("res://scripts/platz/licht/rueck.gd")
const Laeden := preload("res://scripts/platz/licht/laeden.gd")
const MOON := 0.05
const LAMP := Color(1.0, 0.85, 0.67)      # Laternen: warmweißes LED statt Natrium-Orange
const LAMP_BUDGET := 32                  # so viele Laternen brennen wirklich (ohne Schatten, die Grafikkarte sortiert sie nach Feldern)
const LAMP_GAIN := 4.0
const WHITE := 8.0                       # AgX: ab hier ist es weiß
const CONTRAST := 1.45

var sys: Node
var dn: DayNight
var env: Environment
var sky := Sky.new()
var himmel: RefCounted = Himmel.new()
var regen: Node3D
var rueck: Node3D
var laeden: Node3D
var active := false
var _old_sky: Sky
var _old := {}
var _opts := {}
var _lamp_old := {}


func setup(s: Node) -> void:
	sys = s
	dn = s.game.day_night
	env = dn.env
	for a in OS.get_cmdline_user_args():     # nur zum Ausprobieren: `--licht_gi=voxel|aus|sdfgi`, `--licht_kante=msaa|taa|fsr`
		if String(a).begins_with("--licht_"):
			var kv := String(a).trim_prefix("--licht_").split("=", true, 1)
			_opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	himmel.setup()
	sky.sky_material = himmel.sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	regen = Regen.new()
	add_child(regen)
	regen.setup(s.game.systems.get("life"))
	rueck = Rueck.new()
	add_child(rueck)
	rueck.setup()
	laeden = Laeden.new()
	add_child(laeden)
	laeden.setup(s.game.systems.get("shops"))
	_old_sky = env.sky
	for k: String in ["tonemap_mode", "tonemap_agx_white", "tonemap_agx_contrast", "glow_bloom", "glow_hdr_scale", "glow_blend_mode", "glow_normalized", "glow_strength", "fog_sky_affect", "fog_aerial_perspective",
			"fog_sun_scatter", "ssao_intensity", "ssao_radius", "ssao_power", "ssao_light_affect", "ssil_radius", "ssil_intensity", "sdfgi_enabled", "volumetric_fog_length", "volumetric_fog_ambient_inject",
			"volumetric_fog_anisotropy", "volumetric_fog_gi_inject", "adjustment_saturation", "adjustment_contrast", "ambient_light_sky_contribution"]:
		_old[k] = env.get(k)


func apply(on: bool) -> void:
	active = on
	dn.look = self if on else null
	GraphicsLevel.look = self if on else null
	if on:
		env.sky = sky
		env.tonemap_mode = Environment.TONE_MAPPER_AGX
		env.tonemap_agx_white = WHITE
		env.tonemap_agx_contrast = CONTRAST
		env.glow_bloom = 0.0
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
		env.fog_sky_affect = 0.15
		env.fog_aerial_perspective = 0.75
		env.fog_sun_scatter = 0.15
		env.ssao_intensity = 2.0
		env.ssao_radius = 1.0
		env.ssao_power = 1.5
		env.ssao_light_affect = 0.0
		env.ssil_radius = 6.0
		env.ssil_intensity = 1.0
		env.volumetric_fog_length = 90.0
		env.volumetric_fog_ambient_inject = 0.6
		env.volumetric_fog_anisotropy = 0.55
		env.volumetric_fog_gi_inject = 0.6
	else:
		_restore()
	regen.apply(on)
	if not on:
		laeden.off()
		rueck.apply(false, false)
	for l: Light3D in _game().world.lights:
		if on:
			if not _lamp_old.has(l):
				_lamp_old[l] = l.light_color
			l.light_color = LAMP
		elif _lamp_old.has(l):
			l.light_color = _lamp_old[l]
	_game().world.lamp_budget.gain = LAMP_GAIN if on else 1.0
	if GraphicsLevel.current != null:
		GraphicsLevel.current.apply(GraphicsLevel.current.step)
	dn.apply()


func _game() -> Node:
	return sys.game


func tick(delta: float) -> void:
	if active:
		regen.licht = maxf(himmel.light * 0.9, 0.05)
		regen.tick(delta)
		laeden.night = clampf(dn.night * 1.3 - 0.1, 0.0, 1.0) * (1.0 - dn.under)
		laeden.tick(delta)
		rueck.tick(himmel.light + dn.sun.light_energy * 0.3)


func _restore() -> void:
	env.sky = _old_sky
	for k: String in _old:
		env.set(k, _old[k])


## Von `GraphicsLevel.apply`, nachdem die Stufe ihre Werte gesetzt hat.
func level(l: Dictionary, vp: Viewport) -> void:
	var high := int(l["guete"]) >= 2
	edges(String(_opts.get("kante", "msaa")), vp)
	var gi := String(_opts.get("gi", "voxel"))
	if high and env.ssr_enabled:
		env.ssr_max_steps = 96
	rueck.apply(true, high and gi == "voxel")
	RenderingServer.gi_set_use_half_resolution(true)
	env.sdfgi_enabled = gi == "sdfgi" and high
	if env.sdfgi_enabled:
		env.sdfgi_cascades = 5
		env.sdfgi_min_cell_size = 0.25
		env.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_100_PERCENT
		env.sdfgi_read_sky_light = true
		env.sdfgi_bounce_feedback = 0.4
		env.sdfgi_use_occlusion = String(_opts.get("occ", "0")) == "1"
		env.sdfgi_energy = float(_opts.get("gienergie", "1.0"))
	if high and _game().world.lamp_budget != null:
		_game().world.lamp_budget.budget = LAMP_BUDGET


## Kanten: `msaa` wie im Bestand, `taa`, oder `fsr` (FSR 2 in voller Auflösung).
func edges(how: String, vp: Viewport) -> void:
	vp.use_taa = how == "taa"
	if how != "msaa":
		vp.msaa_3d = Viewport.MSAA_DISABLED
	if how == "fsr":
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2


static func _mix(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var r := {}
	for n: String in a:
		r[n] = (a[n] as Color).lerp(b[n], k) if a[n] is Color else lerpf(a[n], b[n], k)
	return r


## Von `DayNight.apply`, nachdem das alte Bild gerechnet ist (vor der U-Bahn).
func mood(elev: float, wx: Dictionary) -> void:
	var i := 0
	while i < MOODS.size() - 2 and elev < float(MOODS[i + 1]["at"]):
		i += 1
	var m := _mix(MOODS[i], MOODS[i + 1], clampf(inverse_lerp(float(MOODS[i]["at"]), float(MOODS[i + 1]["at"]), elev), 0.0, 1.0))
	var cover := float(wx.get("gray", 0.0))
	var above := 1.0 - dn.under
	himmel.update(elev, dn.sun.rotation.y, dn.moon.rotation.y, clampf(cover * 1.15, 0.0, 1.0), float(wx.get("flash_ambient", 0.0)))
	var sun_energy := float(m["sun"]) * float(wx.get("sun_mul", 1.0)) * (1.0 - 0.85 * smoothstep(0.35, 0.9, cover)) + float(wx.get("flash_sun", 0.0))
	dn.sun.light_energy = sun_energy * above
	dn.sun.light_color = m["col"]
	dn.sun.light_angular_distance = lerpf(0.28, 2.0, cover)
	dn.sun.visible = dn.sun.light_energy > 0.01
	dn.moon.light_energy = MOON * (1.0 - smoothstep(-11.0, -3.0, elev)) * (1.0 - 0.7 * cover) * above
	dn.moon.visible = dn.moon.light_energy > 0.005
	env.background_energy_multiplier = above
	env.ambient_light_sky_contribution = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	# Bei geschlossener Decke fehlt die Sonne: Das Auge macht auf
	env.tonemap_exposure = float(m["exp"]) * lerpf(1.0, 1.55, cover * smoothstep(-2.0, 8.0, elev))
	env.adjustment_saturation = m["sat"]
	env.adjustment_contrast = 1.0
	env.glow_intensity = m["glow"]
	env.glow_hdr_threshold = 1.3
	var haze: float = himmel.light * 0.55
	env.fog_light_color = Color(0.86, 0.94, 1.0).lerp(Color(1.0, 0.86, 0.72), smoothstep(16.0, 2.0, elev) * 0.5)
	env.fog_light_energy = haze
	env.fog_density = float(m["fog"]) + float(wx.get("fog_add", 0.0)) * 0.4
	env.volumetric_fog_density = float(m["vol"]) + float(wx.get("fog_add", 0.0)) * 0.5
	env.volumetric_fog_albedo = Color(0.92, 0.95, 1.0)


func check() -> Array[String]:
	var bad: Array[String] = []
	var was := active
	apply(true)
	if env.sky != sky or env.tonemap_mode != Environment.TONE_MAPPER_AGX:
		bad.append("an: Himmel oder Farbkurve fehlen")
	apply(false)
	if env.sky != _old_sky or env.sdfgi_enabled:
		bad.append("aus: der alte Himmel ist nicht zurück")
	apply(was)
	return bad
