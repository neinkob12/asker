extends SceneTree
## Prüft das Rauchen im Spiel (Auftrag 66):  godot --headless --path godot --script res://tools/check_smoke.gd  (unter einer Minute)
## Heilung kommt Zug für Zug und ist zusammen so groß wie immer, Abbruch durch Waffe und Treffer heilt nur die getanen Züge,
## am Boden geht es kürzer, die Kippe heilt nicht, der Rausch im Bild lässt sich abschalten, die Kippe am Boden verschwindet.

var main: Node
var GS: Node
var failures := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
	print("  %s %s" % ["OK     " if cond else "FEHLER ", what])


func secs(t: float) -> void:
	await create_timer(t, true, true).timeout


func _initialize() -> void:
	_run.call_deferred()


func _until(cond: Callable, limit: float) -> bool:
	var n := 0
	while not cond.call() and n < limit * 60.0:
		await physics_frame
		n += 1
	return cond.call()


func _run() -> void:
	GS = root.get_node("GameState")
	GS.save_path = "user://check_smoke_save.json"
	GS.autosave_enabled = false
	GS.delete_save()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "game,crime,feel,wheel", "new": "1", "stunde": "14"}
	root.add_child(main)
	await _until(func() -> bool: return main.game_ready, 25.0)
	await secs(0.3)
	var pl: Node = main.player
	var h: Node = pl.hands
	var wheel: Node = main.systems.get("wheel")
	var smoke: Object = h.smoke
	var haze: Node = main.get_node("Rausch")
	ok(wheel != null and haze != null, "Auswahlrad und Rausch im Bild sind da")
	print("== Im Stehen")
	GS.joints = 9
	GS.health = 40.0
	var gains: Array[float] = []
	# Nebenher erholt man sich von selbst: Gezählt wird nur, was im Bild des Zuges dazukommt
	var note := func(_n: int, _of: int) -> void:
		var was: float = GS.health
		(func() -> void: gains.append(GS.health - was)).call_deferred()
	smoke.dragged.connect(note)
	ok(wheel.smoke() and GS.joints == 8 and GS.health < 40.5, "Anzünden kostet einen Joint, geheilt ist noch nichts")
	ok(not wheel.smoke() and GS.joints == 8, "Zwei auf einmal gehen nicht")
	var from: Vector3 = pl.global_position
	Input.action_press("move_forward")
	await secs(1.0)
	Input.action_release("move_forward")
	ok(smoke.active() and pl.global_position.distance_to(from) > 0.8, "Beim Gehen raucht er weiter (%.1f m)" % pl.global_position.distance_to(from))
	await _until(func() -> bool: return not smoke.active(), 10.0)
	ok(gains.size() == 3 and gains.min() > 10.0, "Drei Züge, jeder heilt ein Stück %s" % [gains])
	ok(absf(gains[0] + gains[1] + gains[2] - 35.0) < 0.6, "Zusammen so viel wie vorher (35, hier %.1f)" % (gains[0] + gains[1] + gains[2]))
	ok(haze.shown > 0.3, "Rausch im Bild ist da (%.2f)" % haze.shown)
	var scr: GDScript = haze.get_script()
	scr.set("enabled", false)
	await secs(2.5)
	ok(not haze._rect.visible, "Schalter aus: das Bild bleibt klar")
	scr.set("enabled", true)
	haze.clear()
	print("== Abbruch")
	GS.health = 40.0
	gains.clear()
	wheel.smoke()
	await _until(func() -> bool: return gains.size() == 1, 6.0)
	var before: float = GS.health
	pl.invuln_left = 0.0
	pl.take_damage(5.0, pl.global_position + Vector3(0, 0, 2))
	ok(not smoke.active() and not h.prop_joint.visible, "Ein Treffer schlägt ihn aus der Hand")
	await secs(1.0)
	ok(absf(gains[0] - 35.0 / 3.0) < 0.3 and gains.size() == 1 and GS.health < before, "Nur der eine Zug hat geheilt (%.1f)" % gains[0])
	await secs(1.0)
	gains.clear()
	wheel.smoke()
	await secs(1.0)
	h.set_weapon("pistol")
	ok(not smoke.active() and not h.prop_lighter.visible, "Waffe ziehen bricht ab")
	h.set_weapon("")
	await secs(0.5)
	var touch: Object = main.systems.get("feel").parts["touch"]
	haze.clear()
	touch.cigs = 5
	gains.clear()
	ok(touch.smoke() and touch.cigs == 4, "Kippe angezündet")
	await _until(func() -> bool: return gains.size() >= 1, 5.0)
	await secs(0.2)
	ok(gains.size() == 1 and absf(gains[0]) < 0.2 and haze.level < 0.01, "Kippe heilt nicht und berauscht nicht")
	h.stop_smoke()
	print("== Am Boden")
	GS.hurt(500.0)
	await _until(func() -> bool: return pl.down_t > 0.95, 5.0)
	main._do_joint()
	ok(not GS.down and smoke.active() and absf(GS.health - 35.0) < 1.0, "J: sofort wieder da, mit 35 %")
	ok(h.is_visible_in_tree(), "Die Hände sind dabei zu sehen")
	ok(await _until(func() -> bool: return not smoke.active() and pl.can_act(), 6.0), "Danach steht er und ist frei")
	ok(absf(GS.health - 35.0) < 2.5, "Der Zug am Boden heilt nicht doppelt (%.0f)" % GS.health)
	var stubs: Array = main.get_tree().root.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is SmokeFx.Stub)
	ok(stubs.size() >= 1 and stubs.size() <= 6, "Kippen liegen herum, höchstens sechs (%d)" % stubs.size())
	print("Ergebnis: %d Prüfungen, %d Fehler" % [checks, failures])
	GS.delete_save()
	main.queue_free()
	await process_frame
	await process_frame
	quit(1 if failures > 0 else 0)
