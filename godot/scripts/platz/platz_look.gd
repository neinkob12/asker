class_name PlatzLook
extends RefCounted
## Vorzeige-Platz (Auftrag 68, docs/platz.md): der Schalter für das neue, realistische Bild am Chlodwigplatz und die Grenze, wo es gilt.
## Hier hängt nichts vom Spiel ab, damit Shader-Helfer, Figuren und Prüfskripte es ohne Autoloads benutzen dürfen.
##
## Aus: Pausenmenü „Vorzeige-Platz“ oder `-- --platz=0`; Grafikstufe „niedrig“ (Güte 0) zeigt immer das alte Bild.

const CENTER := Vector3(-3.0, 0.0, 18.0)          # Mitte des Platzes (Welt)
const RADIUS := 95.0                              # bis hier gilt das neue Bild ganz
const FADE := 25.0                                # auf dieser Strecke blendet es ins alte über

static var wanted := true                         # Wahl des Spielers
static var quality := 2                           # Güte der Grafikstufe (2 hoch, 1 mittel, 0 niedrig)


## Gilt das neue Bild gerade?
static func on() -> bool:
	return wanted and quality > 0


## Wie sehr es an dieser Stelle gilt (0 bis 1); dieselbe Rechnung steht als `platz_maske` in shaders/platz.gdshaderinc.
static func mask(p: Vector3) -> float:
	if not on():
		return 0.0
	return 1.0 - smoothstep(RADIUS, RADIUS + FADE, Vector2(p.x - CENTER.x, p.z - CENTER.z).length())


static func push() -> void:
	RenderingServer.global_shader_parameter_set("platz_an", 1.0 if on() else 0.0)
	RenderingServer.global_shader_parameter_set("platz_kreis", Vector4(CENTER.x, CENTER.z, RADIUS, FADE))
