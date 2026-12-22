class_name UndergroundLook
extends RefCounted
## Aussehen der Station: ein Material für alles Feste (Licht vorausberechnet), eins fürs Glas, dazu die Bildstimmung unter der Erde.

const SHADER := preload("res://shaders/underground.gdshader")
const LAYER := 1 << 14                     # eigene Sichtebene: Sonne, Mond und die Lampen für Figuren lassen die Station aus
const AMBIENT := Color(0.8, 0.9, 0.94)     # Umgebungslicht für Figuren und Dinge unten (die Station rechnet es selbst)
const AMBIENT_ENERGY := 0.62
const FOG := Color(0.05, 0.062, 0.066)

var solid: ShaderMaterial
var glass: StandardMaterial3D


func _init(folder: String, station: String) -> void:
	solid = ShaderMaterial.new()
	solid.shader = SHADER
	solid.set_shader_parameter("licht", load("%s/%s_licht.png" % [folder, station]))
	solid.set_shader_parameter("schilder", load("%s/schilder.png" % folder))
	solid.set_shader_parameter("spiegel", load("%s/%s_spiegel.png" % [folder, station]))
	glass = StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.4, 0.5, 0.5, 0.07)
	glass.roughness = 0.08
	glass.metallic_specular = 0.7
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED


func set_sky(c: Color) -> void:
	solid.set_shader_parameter("himmel", Vector3(c.r, c.g, c.b))


## Spiegelbild der Lampen: Achsen der Station, Ausschnitt (u, v, Länge, Breite) und die Höhen der beiden Decken.
func set_mirror(o: Vector3, u: Vector3, v: Vector3, rect: Vector4, tops: Vector2) -> void:
	solid.set_shader_parameter("sp_u", Vector4(u.x, u.z, o.x, o.z))
	solid.set_shader_parameter("sp_v", Vector2(v.x, v.z))
	solid.set_shader_parameter("sp_rect", rect)
	solid.set_shader_parameter("sp_decke", tops)


## Was sich im Hallenboden und in der Decke spiegelt: die Leuchtwände auf dem Oval und die Stützen davor.
func set_glow(d: Dictionary, columns: Array) -> void:
	var o: Array = d["oval"]
	solid.set_shader_parameter("oval", Vector4(o[0], o[1], o[2], 0))
	solid.set_shader_parameter("wand_y", Vector2(d["y"][0], d["y"][1]))
	for side: String in ["west", "east"]:
		var out := PackedVector2Array()
		for r: Array in d[side]:
			out.append(Vector2(r[0], r[1]))
		solid.set_shader_parameter("wand_" + side, out)
	var c := PackedVector2Array()
	for p: Array in columns:
		c.append(Vector2(p[0], p[1]))
	solid.set_shader_parameter("stuetzen", c)


## Belichtung, Glühen und Dunst unter der Erde, mit `k` von 0 (oben) bis 1 (unten) eingemischt.
static func tone(env: Environment, k: float) -> void:
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = lerpf(env.tonemap_exposure, 1.05, k)
	env.glow_enabled = true
	env.glow_intensity = lerpf(env.glow_intensity, 0.55, k)
	env.glow_hdr_threshold = lerpf(env.glow_hdr_threshold, 1.15, k)
