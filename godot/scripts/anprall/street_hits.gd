extends Node
## Was die Möbel der Straße beim Umfahren außerdem tun: Der Parkautomat spuckt Münzen, der Schaltkasten nimmt der Straße das Licht, die Bank ist kein
## Sitzplatz mehr, aus dem Glascontainer kommen Scherben, der Pflanzkasten verliert Erde und Grün. Explosionen treffen alles im Umkreis.

const B := preload("res://scripts/anprall/anprall_balance.gd")
const COINS := [[200, 3], [100, 5], [50, 5], [20, 4]]
const MODELS := {200: "coin_eur", 100: "coin_eur", 50: "coin_gold", 20: "coin_gold"}

var stats := {"coins": 0, "boxes": 0, "benches": 0, "blasts": 0, "goods": 0}
var _sys: AnprallSystem


func setup(sys: AnprallSystem) -> void:
	_sys = sys
	Events.on("pole_broken", _on_pole)
	Events.on("vehicle_exploded", _on_blast)
	Events.on("vehicle_blast", _on_blast)
	Events.on("vehicle_crashed", _on_crash)


func _exit_tree() -> void:
	Events.off("pole_broken", _on_pole)
	Events.off("vehicle_exploded", _on_blast)
	Events.off("vehicle_blast", _on_blast)
	Events.off("vehicle_crashed", _on_crash)


func _on_pole(d: Dictionary) -> void:
	var at: Vector3 = d["pos"]
	var masts := _sys.masts()
	var p := masts.pole_at(at) if masts != null else {}
	var tear := String(d["stage"]) == "tear"
	match String(d["kind"]):
		"ticket":
			if tear:
				coins(at)
		"cabinet":
			_power_off(at)
		"bench", "bench_grid", "bench_grid_red":
			Seats.close_near(at, true)
			stats["benches"] += 1
		"glasscont":
			var w := _sys.wreck_fx()
			if w != null:
				for i in 3:
					w.glass(at + Vector3(randf_range(-0.7, 0.7), 0.9, randf_range(-0.7, 0.7)), at.y)
		"planterbox":
			_sys.fx.leaves(at + Vector3(0, 0.8, 0), 0.7, 34, at.y, Color(0.62, 0.95, 0.5))
			_sys.fx.play("laub", at, 0.0)
			if GunFx.current != null:
				for i in 5:
					GunFx.current.impact("earth", at + Vector3(randf_range(-0.6, 0.6), 0.6, randf_range(-0.3, 0.3)), Vector3.UP, Vector3.DOWN, 1.4, false)
	_sys.tell(String(d["kind"]), at, Vector3.ZERO, float(d["speed"]), "car")
	if not p.is_empty() and _sys.parts.has("crew"):
		p["site"] = true                               # repariert der Bautrupp, nicht mehr das Weggehen
		_sys.report(String(d["kind"]), at, func() -> void:
			p.erase("site")
			masts.repair(p)
			Seats.close_near(at, false))


## Kleingeld aus dem Automaten: rund 13 Euro, zum Einsammeln durch Drüberlaufen
func coins(at: Vector3) -> void:
	_sys.fx.play("muenzen", at, 2.0)
	var finds := _sys.other("finds")
	if finds == null or finds.get("pickups") == null:
		return
	var w := _sys.wreck_fx()
	for c: Array in COINS:
		for i in int(c[1]):
			var a := randf() * TAU
			var q := at + Vector3(cos(a), 0, sin(a)) * randf_range(0.4, 2.2)
			q.y = (w.floor_under(q, at.y + 0.2) if w != null else at.y) + 0.004
			finds.pickups.add_extra("coin", MODELS[c[0]], c[0], q)
			stats["coins"] += 1


func _power_off(at: Vector3) -> void:
	stats["boxes"] += 1
	var details := _sys.other("details")
	var street: Node = details.parts.get("street") if details != null and details.get("parts") is Dictionary else null
	if street != null:
		var boxes: Array = street.get("_boxes")
		for i in boxes.size():
			if (boxes[i] as Vector3).distance_to(at) < 0.6 and not (street.get("_dead_boxes") as Dictionary).has(i):
				street.call("blow_box", i)
	Events.send("stromausfall", {"pos": at, "radius": 60.0})


func _on_blast(d: Dictionary) -> void:
	stats["blasts"] += 1
	var k := float(d.get("blast", 1.0))
	var at: Vector3 = d["pos"]
	var masts := _sys.masts()
	if masts != null:
		masts.blast(at, B.BLAST_NEAR * k, B.BLAST_FAR * k)
	if _sys.parts.has("trees"):
		for t: Dictionary in _sys.parts["trees"].around(at, B.BLAST_FAR * k * 1.3):
			_sys.parts["trees"].shake(t, (t["pos"] as Vector3) - at, clampf(16.0 * k / maxf(1.0, (t["pos"] as Vector3).distance_to(at) * 0.4), 2.0, 14.0))


## Durch die Ladenfront: Ware aus den Regalen dahinter fliegt mit heraus.
func _on_crash(d: Dictionary) -> void:
	if float(d["impact"]) < 6.0:
		return
	var at: Vector3 = d["pos"]
	var v := d["vehicle"] as Vehicle
	for s: Dictionary in _sys.game.world.placement["shop_slots"]:
		var front := Vector3(s["x"], WorldBuilder.CURB, -float(s["y"]))
		var out := Vector3(s["n"][0], 0, -float(s["n"][1]))
		var to := at - front
		if absf(to.dot(out)) < 1.2 and absf(to.dot(out.cross(Vector3.UP))) < float(s["w"]) * 0.5:
			var w := _sys.wreck_fx()
			if w != null and v != null:
				stats["goods"] += 1
				w.scatter([["bottle_brown_lie", 3], ["bottle_green_lie", 2], ["can0_lie", 5], ["can2_lie", 4], ["pizza_shut", 2]], at + Vector3(0, 0.9, 0) - out * 0.3, out * 2.6)
			return


func cheats(add: Callable, _place: Callable) -> void:
	add.call("Gegenfahren", "Explosion in der Nähe (nur Wirkung)", func() -> String:
		var p: Vector3 = _sys.eye() - _sys.game.player.global_transform.basis.z * 7.0
		Events.send("vehicle_blast", {"vehicle": null, "pos": p, "blast": 1.0, "box": AABB(p, Vector3.ZERO)})
		return "Bumm")
