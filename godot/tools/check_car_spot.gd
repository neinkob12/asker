extends SceneTree
## Prüft, dass kein geladenes Auto in einer Mauer steckt und durch den Boden gedrückt wird (`CarSpot`); die Fälle stehen in `car_spot_checks.gd`.
##   godot --headless --path godot --fixed-fps 60 --script res://tools/check_car_spot.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var body := load("res://tools/car_spot_checks.gd") as GDScript
	if body == null or not body.can_instantiate():
		quit(1)
		return
	var c: Node = body.new()
	root.add_child(c)
	var bad: int = await c.run()
	quit(1 if bad > 0 else 0)
