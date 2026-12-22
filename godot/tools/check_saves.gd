extends SceneTree
## Prüft Spielstände, Ladeseite und automatisches Speichern (Auftrag 56); was genau, steht in `saves_checks.gd`.
##   godot --headless --path godot --fixed-fps 60 --script res://tools/check_saves.gd [-- --only=dateien,laeufe,stande,seite] [--nur=boss] [--sekunden=20]
## Mit `--fixed-fps 60` vergehen die 20 Sekunden je Stand so schnell, wie der Rechner kann.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var body := load("res://tools/saves_checks.gd") as GDScript
	if body == null or not body.can_instantiate():
		quit(1)
		return
	var c: Node = body.new()
	root.add_child(c)
	var bad: int = await c.run()
	quit(1 if bad > 0 else 0)
