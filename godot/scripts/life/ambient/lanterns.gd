extends Node
## Laternenbrummen (Auftrag 55, Strang `life`): Nachts brummen die nächsten Laternen leise (höchstens `LANTERN_HUM_SLOTS` Spieler
## gleichzeitig, die zu den nächsten Laternen wandern). Die Orte kommen aus der Platzierung der Welt (`lantern`); jede Sekunde wird neu
## verteilt. Tagsüber und ohne Datei bleibt es still.

const B := preload("res://scripts/life/ambient/life_balance.gd")

var system: Node
var game: Node
var lanterns: Array = []                  # Vector3 (Welt, Lampenkopf)
var slots: Array = []                     # AudioStreamPlayer3D
var _stream: AudioStream
var _timer := 0.0


func setup(sys: Node) -> void:
	system = sys
	game = sys.game
	name = "Laternen"
	_stream = sys.sound.loop_stream("lantern_hum") if sys.sound != null else null
	var placement: Dictionary = game.world.placement if game.get("world") != null and game.world != null else {}
	for p in placement.get("props", []):
		if p["model"] == "lantern":
			lanterns.append(Vector3(float(p["x"]), B.LANTERN_HEIGHT, -float(p["y"])))
	if _stream == null or lanterns.is_empty():
		set_process(false)
		return
	for i in B.LANTERN_HUM_SLOTS:
		var pl := AudioStreamPlayer3D.new()
		pl.stream = _stream
		pl.bus = "Effects" if AudioServer.get_bus_index("Effects") != -1 else "Master"
		pl.volume_db = B.LANTERN_HUM_DB
		pl.max_distance = 12.0
		pl.unit_size = 2.0
		pl.autoplay = false
		add_child(pl)
		slots.append(pl)


func _burning(h: float) -> bool:
	var a: float = B.LANTERN_HOURS[0]
	var b: float = B.LANTERN_HOURS[1]
	return h >= a or h < b - 24.0


func _process(delta: float) -> void:
	if game == null or not game.game_ready:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 1.0
	var on: bool = _burning(GameState.hour) and system.sound != null and system.sound.enabled
	var pp: Vector3 = game.call("player_pos") if game.has_method("player_pos") else Vector3.ZERO
	var near := []
	if on:
		for l: Vector3 in lanterns:
			var d := Vector2(l.x - pp.x, l.z - pp.z).length()
			if d < B.LANTERN_HUM_RANGE:
				near.append([d, l])
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in slots.size():
		var pl: AudioStreamPlayer3D = slots[i]
		if i < near.size():
			var pos: Vector3 = near[i][1]
			if not pl.playing or pl.global_position.distance_to(pos) > 0.1:
				pl.global_position = pos
			if not pl.playing:
				pl.play()
		elif pl.playing:
			pl.stop()


func playing_count() -> int:
	var n := 0
	for pl: AudioStreamPlayer3D in slots:
		if pl.playing:
			n += 1
	return n
