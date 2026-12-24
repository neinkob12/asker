class_name LooseBirds
extends Node
## Tauben und Geworfenes (Auftrag 69): Schlägt nah bei ihnen etwas auf, fliegen sie weg. Liegt ein Brötchen da, kommen sie angetrippelt und
## picken, bis nur Krümel übrig sind. Die Tauben gehören `life` (`pigeons.gd`), hier bekommen sie nur Richtung und Pick.

const B := preload("res://scripts/loses/loses_balance.gd")
const TICK := 0.3

var scared := 0
var pecks := {}                          # Kennung des Brötchens → wie oft daran gepickt wurde
var eaten := 0
var _sys: Node
var _t := 0.0


func setup(sys: Node) -> void:
	_sys = sys
	var ev := get_node("/root/Events")
	ev.call("on", "throwable_landed", _on_landed)
	ev.call("on", "throwable_shattered", _on_landed)
	ev.call("on", "thing_kicked", _on_landed)


func _exit_tree() -> void:
	var ev := get_node("/root/Events")
	ev.call("off", "throwable_landed", _on_landed)
	ev.call("off", "throwable_shattered", _on_landed)
	ev.call("off", "thing_kicked", _on_landed)


func _pigeons() -> Node:
	var systems: Variant = _sys.get("game").get("systems")
	var life: Variant = (systems as Dictionary).get("life") if systems is Dictionary else null
	return (life.get("parts") as Dictionary).get("pigeons") if life != null else null


func _on_landed(d: Dictionary) -> void:
	var p := _pigeons()
	if p == null or not (d.get("pos") is Vector3):
		return
	scared += int(p.call("scatter_all", d["pos"], B.BIRD_BREAD_SCARE if String(d.get("kind", "")) == "bread" else B.BIRD_SCARE))


func step(delta: float) -> void:
	_t += delta
	if _t < TICK:
		return
	_t = 0.0
	var p := _pigeons()
	if p == null or not bool(p.get("enabled_now")):
		return
	for n in get_tree().get_nodes_in_group("throwables"):
		var t := n as Throwable
		if t == null or not t.spec.has("food") or not t.thrown or t.linear_velocity.length() > 0.3:
			continue
		_feed(t, p)


func _feed(t: Throwable, p: Node) -> void:
	var at := t.global_position
	var id := t.get_instance_id()
	for b: Object in p.get("birds"):
		if int(b.get("mode")) != 0 or bool(b.get("crow")):
			continue
		var pos: Vector3 = b.get("pos")
		var to := Vector2(at.x - pos.x, at.z - pos.z)
		if to.length() > B.BIRD_SMELL or absf(at.y - pos.y) > 0.5:
			continue
		b.set("timer", 0.8)
		if to.length() > 0.24:
			b.set("walk_dir", to.normalized())
			continue
		b.set("walk_dir", Vector2.ZERO)
		b.set("heading", atan2(to.x, to.y))
		if float(b.get("peck")) < 0.1:
			b.set("peck", 1.0)
			pecks[id] = int(pecks.get(id, 0)) + 1
	if int(pecks.get(id, 0)) >= B.BIRD_PECKS:
		pecks.erase(id)
		eaten += 1
		if Splats.current != null:
			var row: Dictionary = ThrowList.MESS["kruemel"]
			Splats.current.put("kruemel", at, Vector3.UP, row["color"], row["core"], null, row)
		t.queue_free()


func clear() -> void:
	pecks.clear()
