extends SceneTree
## Feste Spielsitzung für tools/check_log.sh: godot --headless --path godot --script tools/session_run.gd
## Fünf Minuten Spielzeit mit Kunden, Passanten und Polizeistreife: der Spieler geht zu mehreren Orten, öffnet und schließt das
## Pausenmenü, fährt ein Auto, steigt auf ein Fahrrad. Das Skript prüft nichts selbst, es zählt nur die Meldungen des Motors
## (Warnungen, Fehler), die check_log.sh aus der Ausgabe liest. Der Spielstand wird nicht angefasst.

const MINUTES := 5.0
const STOPS := [Vector3(-4, 0.5, 31.5), Vector3(-6.5, 0.5, 8.0), Vector3(-17.5, 0.5, -3.0), Vector3(-17.5, 0.5, -25.0),
		Vector3(20, 0.5, 60), Vector3(52, 0.5, 80), Vector3(8, 0.5, 100), Vector3(-30, 0.5, 20)]

var main: Node


func _wait(sec: float) -> void:
	for i in int(sec * 60.0):
		await physics_frame


func _initialize() -> void:
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://check_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 600:
		await physics_frame
		n += 1
	print("SESSION bereit")
	var elapsed := 0.0
	var step := 0
	while elapsed < MINUTES * 60.0:
		var p: Vector3 = STOPS[step % STOPS.size()]
		main.player.global_position = p
		main.player.velocity = Vector3.ZERO
		await _wait(8.0)
		elapsed += 8.0
		if step == 1:
			main.menus.open_pause()
			await _wait(1.0)
			main.menus.close()
			await _wait(1.0)
			elapsed += 2.0
		if step == 3:
			var v = main.spawn_vehicle("van", Color(0.1, 0.25, 0.5), Transform3D(Basis.IDENTITY, Vector3(-4, 0.0, 31.5)))
			main.enter_vehicle(v)
			v.test_input = Vector2(1, 0.3)
			await _wait(8.0)
			v.test_input = Vector2(-1, 0)
			await _wait(3.0)
			main.exit_vehicle()
			elapsed += 11.0
		if step == 5 and not main.riding.wheelers.is_empty():
			var w = main.riding.wheelers[0]
			main.player.global_position = w.global_position
			main.riding.mount(w)
			await _wait(4.0)
			main.riding.dismount()
			elapsed += 4.0
		step += 1
	print("SESSION fertig nach %.0f s Spielzeit" % elapsed)
	gs.delete_save()
	quit()
