class_name BigMap
extends Control
## Die große Karte (Taste M, Auftrag 54, Gerüst): der ganze Kiez von oben, Norden oben, mit allen Markern (mit Namen), den
## Polizisten, dem Spieler als Pfeil und einer kurzen Legende darunter. Wird in einem Menü-Fenster gezeigt.

var sys: Node
var markers: Markers
var texture: Texture2D
var edge := 640.0


static func build(system: Node, marker_layer: Markers) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	var head := Glass.label("Karte · Chlodwigplatz und Südstadt", 24)
	box.add_child(head)
	var map := BigMap.new()
	map.sys = system
	map.markers = marker_layer
	var vp := system.get_viewport().get_visible_rect().size
	map.edge = clampf(minf(vp.y - 230.0, GameBalance.BIGMAP_MAX), 300.0, GameBalance.BIGMAP_MAX)
	map.custom_minimum_size = Vector2(map.edge, map.edge)
	map.size_flags_horizontal = Control.SIZE_SHRINK_CENTER       # bleibt quadratisch, sonst verzerrt das Bild
	map.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	box.add_child(map)
	box.add_child(Legend.new())
	box.add_child(Glass.label("M oder Esc schließt die Karte", 13, Glass.DIM))
	return box


func _init() -> void:
	clip_contents = true
	if ResourceLoader.exists("res://assets/ui/kiez_map.png"):
		texture = load("res://assets/ui/kiez_map.png") as Texture2D


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.06, 0.08, 1.0))
	if texture != null:
		draw_texture_rect(texture, Rect2(Vector2.ZERO, size), false)
	if sys == null:
		return
	var s := size.x / (2.0 * MapMath.WORLD_HALF)           # Pixel je Meter
	var font_size := 14
	for m in markers.all():
		var p := _to_map(m["pos"], s)
		var kind: String = m["kind"]
		MapDraw.marker(self, kind, p, 7.0)
		if String(m["label"]) != "":
			MapDraw.text(self, p + Vector2(11, 5), String(m["label"]), font_size, MapDraw.color_of(kind))
	for o in get_tree().get_nodes_in_group("officers"):
		MapDraw.marker(self, "police", _to_map((o as Node3D).global_position, s), 6.0)
	var pp := _to_map(sys.player_pos(), s)
	MapDraw.player(self, pp, -sys.player_yaw(), 8.0)


func _to_map(p: Vector3, s: float) -> Vector2:
	return Vector2((p.x + MapMath.WORLD_HALF) * s, (p.z + MapMath.WORLD_HALF) * s)


## Die Legende: je Art ein Zeichen mit Erklärung.
class Legend extends HBoxContainer:
	const ITEMS := [["mission", "Auftrag"], ["shop", "Laden"], ["police", "Polizei"], ["info", "Person"]]

	func _init() -> void:
		add_theme_constant_override("separation", 18)
		for it in ITEMS:
			var swatch := Swatch.new(String(it[0]))
			add_child(swatch)
			add_child(Glass.label(String(it[1]), 15, Glass.DIM))
		var me := Swatch.new("player")
		add_child(me)
		add_child(Glass.label("Du", 15, Glass.DIM))


class Swatch extends Control:
	var kind := ""

	func _init(k: String) -> void:
		kind = k
		custom_minimum_size = Vector2(22, 22)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		if kind == "player":
			MapDraw.player(self, c, 0.0, 7.0)
		else:
			MapDraw.marker(self, kind, c, 6.0)
