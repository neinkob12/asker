extends "res://tools/ui_input_checks.gd"
## Rumpf von `shot_look.gd`. Bedienung (Tasten, Maus) kommt aus `ui_input_checks.gd`.

const TIMES := {"tag": [13.0, false], "nacht": [23.0, false], "regen": [22.0, true]}
const WALK := [Vector3(-25.0, 0.2, -42.0), Vector3(-34.5, 2.6, -104.0)]
const ROAD := [Vector3(30.0, 0.2, 69.6), Vector3(-30.0, 1.6, 74.5)]

var _time := "tag"
var _back: TextureRect


func run() -> int:
	out = arg("out", "/tmp/look")
	DirAccess.make_dir_recursive_absolute(out)
	_time = arg("zeit", "tag")
	only = arg("nur", "spiel,rad,pause,handy,karte,auto,menue").split(",", false)
	GameState.save_path = "user://shot_look.json"
	GameState.autosave_enabled = false
	GameState.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "home": "0", "menu": "0", "nopatrol": "1", "hour": str(TIMES[_time][0]), "grafik": arg("stufe", "hoch")}
	get_tree().root.add_child(main)
	get_viewport().disable_3d = true
	while not main.game_ready:
		await get_tree().process_frame
	print("geladen")
	main.day_night.running = false
	main.day_night.hour = float(TIMES[_time][0])
	main.day_night.target_hour = main.day_night.hour
	main.day_night.apply()
	GameState.hour = main.day_night.hour
	GameState.tips_enabled = false
	GameState.invulnerable = true
	GameState.dirty = 2480.0
	GameState.clean = 640.0
	GameState.joints = 3
	GameState.health = 72.0
	var life: Node = main.systems["life"]
	life.set_weather("shower" if TIMES[_time][1] else "clear", true)
	if not TIMES[_time][1]:
		life.model.wet = 0.0
		life.model.puddle = 0.0
	var layer := CanvasLayer.new()
	layer.layer = -50
	layer.name = "Hintergrundbild"
	_back = TextureRect.new()
	_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	layer.add_child(_back)
	add_child(layer)
	process_mode = Node.PROCESS_MODE_ALWAYS

	var a: Armory = main.systems["crime"].armory
	for id in ["pistol", "revolver", "smg", "knife", "bat", "shotgun"]:
		a.give(id)
	a.draw("pistol")
	main.systems["game"].nav.set_waypoint(Vector2(-60.0, -230.0))
	var deal: Node = main.systems["deal"]
	GameState.stock = {"Gras": 34, "Hopfengold": 18, "Rosenmontag": 6}
	deal.orders.new_order(1)
	var agreed: Dictionary = deal.orders.new_order(6)
	deal.orders.accept(int(agreed["id"]))
	deal.orders.new_order(8)
	deal.orders.say("n:info", deal.market.rumor_text())
	await _scene("fuss", WALK)
	await wait(6.0)                          # Mitteilungen dazu ausblenden lassen
	main.hud.show_all = true                 # wie Z gehalten: Geld, Ware und Waffe sind mit im Bild
	if only.has("spiel"):
		await _save_shot("spiel")
	if only.has("rad"):
		await hold_tab()
		for i in 6:
			move(Vector2(0, -25))
			await frames(1)
		await _save_shot("rad")
		await tap(KEY_ESCAPE)
		key(KEY_TAB, false)
		await wait(0.5)
	if only.has("handy"):
		await tap(KEY_P)
		await wait(0.6)
		await _save_shot("handy")
		deal.phone.show_app("map")
		await _save_shot("handykarte")
		await tap(KEY_ESCAPE)
		await wait(0.4)
	if only.has("pause"):
		await tap(KEY_ESCAPE)
		await wait(0.3)
		await _save_shot("pause")
		await tap(KEY_ESCAPE)
		await wait(0.2)
	if only.has("karte"):
		await tap(KEY_M)
		await wait(0.4)
		await _save_shot("karte")
		await tap(KEY_M)
	if only.has("auto"):
		a.holster()
		await _look(ROAD[0], ROAD[1])
		var v := await _put_car()
		await _scene("auto", [])
		v.set_physics_process(false)
		v.linear_velocity = -v.global_basis.z * 15.0
		await _save_shot("auto")
	if only.has("menue"):
		var saves: Node = main.systems["saves"]
		saves.main_menu = MainMenu.new(saves)
		saves.add_child(saves.main_menu)
		a.holster()
		main.hud.show_all = false
		await wait(7.0)                      # Waffe und Hinweise ausblenden lassen, im Spiel kommt das Menü vor allem anderen
		saves.main_menu.open()
		await wait(1.0)
		await _scene("menue", [])
		await _save_shot("menue")
	print("fertig")
	return 0


## Einmal die Straße zeichnen (ohne Anzeige) oder das Bild vom letzten Mal nehmen.
func _scene(name: String, view: Array) -> void:
	if not view.is_empty():
		await _look(view[0], view[1])
	var file := "%s/welt_%s_%s.png" % [out, _time, name]
	if not FileAccess.file_exists(file):
		_back.visible = false
		var hidden := []
		for i in 200:                      # Fronten, Lichter und Kleinkram laden nach und nach
			await get_tree().process_frame
		for c: CanvasLayer in get_tree().root.find_children("*", "CanvasLayer", true, false):
			if c.visible:
				c.visible = false
				hidden.append(c)
		get_viewport().disable_3d = false
		await frames(7)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(file)
		get_viewport().disable_3d = true
		for c: CanvasLayer in hidden:
			c.visible = true
		_back.visible = true
		print("Straße ", file)
	_back.texture = ImageTexture.create_from_image(Image.load_from_file(file))
	await frames(4)


func _save_shot(state: String) -> void:
	await frames(4)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, _time, state])
	print("Bild ", state)
