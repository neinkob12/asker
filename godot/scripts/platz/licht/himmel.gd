extends RefCounted
## Der Himmel am Vorzeige-Platz: wählt zu Sonnenstand und Wetter die Aufnahmen und setzt die Werte für `himmel_sky.gdshader`.

const DIR := "res://assets/platz/licht/himmel_%s.res"
## Höhe der Sonne -> Aufnahme, Helligkeit der Halbkugel (Beleuchtung einer waagerechten Fläche), Höhe der Sonne in der Aufnahme
const STATES := [
	[17.0, "tag", 1.0, 47.9],
	[5.0, "gold", 0.62, 7.0],
	[-5.0, "blau", 0.17, 12.0],
	[-13.0, "nacht", 0.05, 18.0],
]
const TON := {"gold": Vector3(1.03, 1.02, 0.84), "blau": Vector3(0.86, 1.0, 1.22)}      # nimmt dem Abend den rosa Schleier
const GRAY := 0.62                       # Helligkeit der geschlossenen Decke am Tag (Teil von „tag“)
const STEP := 0.035                      # so weit darf sich der Himmel ändern, bevor die Spiegelung neu gerechnet wird

var sky_mat: ShaderMaterial
var light := 1.0                         # Beleuchtung durch den Himmel, wie sie gerade gilt
var gray := 0.0
var refreshes := 0
var _tex := {}
var _names := ["", ""]
var _last := PackedFloat32Array()
var _az := [0.0, 0.0]


func setup() -> void:
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/platz/himmel_sky.gdshader")
	for s: Array in STATES:
		_tex[s[1]] = load(DIR % s[1])
	_tex["grau"] = load(DIR % "grau")
	sky_mat.set_shader_parameter("bild_grau", _tex["grau"])


func _bend(want: float, has: float) -> float:
	return clampf(log(has / 90.0) / log(clampf(want, 2.0, 80.0) / 90.0), 0.7, 1.5)


## `elev` Höhe der Sonne in Grad, `sun_az`/`moon_az` Drehung der Lichter, `cover` 0 bis 1 Wolkendecke, `flash` Blitz.
func update(elev: float, sun_az: float, moon_az: float, cover: float, flash: float) -> void:
	var i := 0
	while i < STATES.size() - 2 and elev < float(STATES[i + 1][0]):
		i += 1
	var a: Array = STATES[i]
	var b: Array = STATES[i + 1]
	var k := smoothstep(0.0, 1.0, clampf(inverse_lerp(float(a[0]), float(b[0]), elev), 0.0, 1.0))
	if _names[0] != a[1]:
		_names = [a[1], b[1]]
		sky_mat.set_shader_parameter("bild_a", _tex[a[1]])
		sky_mat.set_shader_parameter("bild_b", _tex[b[1]])
		sky_mat.set_shader_parameter("ton_a", TON.get(a[1], Vector3.ONE))
		sky_mat.set_shader_parameter("ton_b", TON.get(b[1], Vector3.ONE))
		_last.clear()
	_az = [sun_az, moon_az if b[1] == "nacht" else sun_az]
	var show := maxf(elev, 1.0)
	light = lerpf(float(a[2]), float(b[2]), k)
	gray = cover
	var night := 1.0 - smoothstep(-12.0, -3.0, elev)
	var glow := 0.05 * night * (1.0 + 0.8 * cover)
	var deck := light * lerpf(GRAY, 1.15, night) + flash
	RenderingServer.global_shader_parameter_set("platz_himmel", Vector4(_az[0], _az[1], k, cover))
	RenderingServer.global_shader_parameter_set("platz_himmel_hell", Vector4(float(a[2]), float(b[2]), deck, glow))
	RenderingServer.global_shader_parameter_set("platz_himmel_hoch", Vector4(_bend(show, float(a[3])), _bend(48.0 if b[1] == "nacht" else show, float(b[3])),
			lerpf(1.0, 1.5, smoothstep(2.0, 16.0, elev) * (1.0 - cover)), 0.0))
	var e := deg_to_rad(elev)
	RenderingServer.global_shader_parameter_set("platz_sonne", Vector4(sin(sun_az) * cos(e), sin(e), cos(sun_az) * cos(e),
			(1.0 - cover) * smoothstep(-2.0, 1.0, elev)))
	var now := PackedFloat32Array([_az[0] * 0.5, _az[1] * 0.5, k, cover, light * 2.0, deck * 2.0])
	var moved := _last.is_empty()
	if not moved:
		for n in now.size():
			moved = moved or absf(now[n] - _last[n]) > STEP
	if moved:
		_last = now
		refreshes += 1
		sky_mat.set_shader_parameter("decke_farbe", Vector3.ONE.lerp(Vector3(1.06, 0.97, 0.90), night))
		sky_mat.set_shader_parameter("boden", Vector3(0.2, 0.19, 0.18))
		sky_mat.set_shader_parameter("stand", float(refreshes))
