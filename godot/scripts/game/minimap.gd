class_name Minimap
extends Control
## Minikarte oben rechts (Auftrag 54, Gerüst): zeigt einen Ausschnitt von `kiez_map.png`, gedreht mit der Blickrichtung (vorne
## ist oben), dazu den Spieler als Pfeil, die Marker (Missions-Marker, die außerhalb liegen, kleben am Rand) und die
## Polizisten (Gruppe `officers`). Im Fahrzeug zoomt sie etwas heraus. Alle Lagen kommen aus `MapMath`.

var sys: Node
var markers: Markers
var texture: Texture2D
var view_meters := GameBalance.MINIMAP_VIEW_FOOT          # aktuell gezeigte Kantenlänge in Metern
var _refresh := 0.0

const PANEL_BG := Color(0.05, 0.06, 0.08, 0.92)


func _init() -> void:
	custom_minimum_size = Vector2(GameBalance.MINIMAP_SIZE, GameBalance.MINIMAP_SIZE)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists("res://assets/ui/kiez_map.png"):
		texture = load("res://assets/ui/kiez_map.png") as Texture2D


func _process(delta: float) -> void:
	var goal := GameBalance.MINIMAP_VIEW_CAR if (sys != null and sys.player_mode() == "car") else GameBalance.MINIMAP_VIEW_FOOT
	if sys != null and sys.player_mode() == "bike":
		goal = lerpf(GameBalance.MINIMAP_VIEW_FOOT, GameBalance.MINIMAP_VIEW_CAR, 0.5)
	view_meters = lerpf(view_meters, goal, clampf(delta * GameBalance.MINIMAP_ZOOM_SPEED, 0.0, 1.0))
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = GameBalance.MINIMAP_REFRESH
		queue_redraw()


func px_per_meter() -> float:
	return size.x / view_meters


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PANEL_BG)
	if sys == null:
		return
	var player: Vector3 = sys.player_pos()
	var yaw: float = sys.player_yaw()
	var ppm := px_per_meter()
	var center := size * 0.5
	if texture != null:
		var k := ppm / MapMath.IMAGE_PER_METER                       # Bildschirmpixel je Bildpixel
		var origin := MapMath.world_to_image(player.x, player.z)
		draw_set_transform(center, MapMath.map_rotation(yaw), Vector2(k, k))
		draw_texture(texture, -origin)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var rim := size * 0.5 - Vector2(10, 10)
	var shown := {}
	for m in markers.all():
		var v := MapMath.to_view(m["pos"], player, yaw, ppm, center)
		var kind: String = m["kind"]
		var off := v - center
		if absf(off.x) > rim.x or absf(off.y) > rim.y:
			if kind != "mission":
				continue
			var t := minf(rim.x / maxf(absf(off.x), 0.001), rim.y / maxf(absf(off.y), 0.001))
			v = center + off * t
		shown[m["id"]] = true
		MapDraw.marker(self, kind, v, 5.5)
	for o in get_tree().get_nodes_in_group("officers"):
		var op := (o as Node3D).global_position
		var v := MapMath.to_view(op, player, yaw, ppm, center)
		var off := v - center
		if absf(off.x) <= rim.x and absf(off.y) <= rim.y:
			MapDraw.marker(self, "police", v, 4.5)
	MapDraw.player(self, center, 0.0, 6.0)
	# Norden am Rand
	var north := MapMath.to_view(player + Vector3(0, 0, -100.0), player, yaw, 1.0, Vector2.ZERO).normalized()
	var np := center + north * (size.x * 0.5 - 12.0)
	MapDraw.text(self, np + Vector2(-4, 5), "N", 13, Color(1, 1, 1, 0.7))
