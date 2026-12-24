class_name GrafikProbe
extends RefCounted
## Neue Grafik (Auftrag 57, docs/grafik.md): echte Materialien, Spiegelung, weicheres Licht, Schmutz und Dunst auf der ganzen Karte.
## Hier liegt der Schalter; gerechnet wird in den Shadern (`shaders/material.gdshaderinc`), das Licht setzen
## `GraphicsLevel` (Teures je Stufe) und `DayNight` (Farben). Aus (`-- --probe=0` oder Pausenmenü „Neue Grafik“) ist das Bild wie vorher.

const LAMP_SHINE := 2.2

static var on := true


static func setup(main: Node) -> void:
	on = String(main.args.get("probe", "1")) != "0"
	_push()
	_lamps(main)
	main.menus.add_pause_toggle("Neue Grafik", func() -> int: return 1 if on else 0, func(v: int) -> void: switch(main, v == 1), ["aus", "an"])


static func switch(main: Node, v: bool) -> void:
	on = v
	_push()
	GraphicsLevel.current.apply(GraphicsLevel.current.step)
	main.day_night.apply()
	_lamps(main)


## Laternen glänzen auf nassem Boden stärker (lange Lichtstreifen).
static func _lamps(main: Node) -> void:
	for l: Light3D in main.world.lights:
		l.light_specular = LAMP_SHINE if on else 0.5


static func _push() -> void:
	RenderingServer.global_shader_parameter_set("probe_an", 1.0 if on else 0.0)
	Wiese.switch(on)


## Himmelsfarben für die Spiegelbilder in Scheiben und Lack.
static func set_sky(top: Color, horizon: Color) -> void:
	var t := top.srgb_to_linear()
	var h := horizon.srgb_to_linear()
	RenderingServer.global_shader_parameter_set("probe_zenit", Vector3(t.r, t.g, t.b))
	RenderingServer.global_shader_parameter_set("probe_horizont", Vector3(h.r, h.g, h.b))
