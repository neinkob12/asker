extends SceneTree
## Nachrichten und Spielstand-Abschnitte über einen Szenenwechsel hinweg: Zuhörer, deren Besitzer weg ist, dürfen nie wieder
## angefasst werden (bei Lambdas gab es dabei selten einen Absturz mit Signal 11), lebende hören weiter zu.
##   godot --headless --path godot --script res://tools/check_events.gd

var bad := 0
var total := 0


func ok(cond: bool, what: String) -> void:
	total += 1
	if not cond:
		bad += 1
	print("  %s %s" % ["OK    " if cond else "FEHLER", what])


class Ear extends Node:
	var heard := 0
	func hear(_d: Dictionary) -> void:
		heard += 1
	func hear_as(_d: Dictionary, by: int) -> void:
		heard += by
	func attach(ev: Node, gs: Node) -> void:
		ev.on("probe", hear)
		ev.on("probe", hear)
		ev.on("probe", hear_as.bind(10))
		ev.on("probe", func(_d: Dictionary) -> void: heard += 100)
		gs.register_section("probe", func() -> Dictionary: return {"n": heard}, func(_d: Dictionary) -> void: pass, func() -> void: heard = 0)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ev: Node = root.get_node("Events")
	var gs: Node = root.get_node("GameState")
	gs.autosave_enabled = false
	gs.save_path = "user://check_events_save.json"
	var alive := Ear.new()
	root.add_child(alive)
	alive.attach(ev, gs)
	ev.send("probe")
	ok(alive.heard == 111, "Methode (nur einmal), gebundene Methode und Lambda hören zu (%d)" % alive.heard)
	for i in 300:
		var e := Ear.new()
		root.add_child(e)
		e.attach(ev, gs)
		e.free()
		var junk: Array = []            # belegt den freigegebenen Speicher neu
		for k in 20:
			junk.append(PackedByteArray([k, i % 256, 7, 9]).duplicate())
		ev.send("probe")
	ok(alive.heard == 111 * 301, "300 tote Besitzer stören niemanden (%d)" % alive.heard)
	ok((ev._listeners["probe"] as Array).size() == 3, "tote Zuhörer sind ausgetragen")
	var d: Dictionary = gs.to_dict()
	ok(not (d["sections"] as Dictionary).has("probe"), "der Abschnitt eines toten Systems wird nicht mehr gerufen")
	ev.off("probe", alive.hear)
	ev.off("probe", alive.hear_as.bind(10))
	ev.send("probe")
	ok(alive.heard == 111 * 301 + 100, "abgemeldete Zuhörer sind still, auch gebundene (%d)" % (alive.heard - 111 * 301))
	print("%d Prüfungen, %d Fehler" % [total, bad])
	quit(1 if bad > 0 else 0)
