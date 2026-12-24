extends SceneTree
## Einrichtung der Läden suchen (Auftrag 67): baut jeden Raum aus data/shop_rooms.json ohne Stadt mit mehreren Würfen (`salt`), misst nach
## (tools/shop_lab.gd) und merkt sich den besten, dazu den Laufweg fürs Wegenetz (`nav`). Aufruf immer über tools/plan_shops.py, das vier Teile zugleich
## rechnet und die Ergebnisse in data/shop_rooms.json einträgt.
##   godot --headless --path godot --script tools/plan_shops.gd -- --aus=<Datei> [--teil=1/4] [--nur=<Teil der Kennung oder Raumart>] [--wuerfe=8]

const Lab := preload("res://tools/shop_lab.gd")


func _initialize() -> void:
	_run.call_deferred()


func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return fallback


func _run() -> void:
	var only := _arg("nur", "")
	var part := _arg("teil", "1/1").split("/")
	var tries := int(_arg("wuerfe", "8"))
	ShopModels.warm()
	var out := {}
	var i := -1
	for s: Dictionary in ShopKinds.shops():
		var id := String(s["id"])
		var plan := RoomPlan.of(id)
		if plan.is_empty() or only != "" and not id.contains(only) and String(plan["kind"]) != only:
			continue
		i += 1
		if i % int(part[1]) != int(part[0]) - 1:
			continue
		var best := {}
		for salt in tries * 5:
			if salt >= tries and (best["bad"] as Array).is_empty():
				break                       # nur wer noch einen Fehler hat, wird weiter gewürfelt
			var r: Dictionary = Lab.build(s, plan, salt)
			var info: Dictionary = r["info"]
			var bad: Array[String] = Lab.faults(r, plan)
			var fill: float = Lab.filled(info)
			var cost := bad.size() * 10.0 + (info.get("missing", []) as Array).size() * 4.0 + (info.get("problems", []) as Array).size() * 1.5 - fill * 5.0
			if best.is_empty() or cost < float(best["cost"]):
				best = {"salt": salt, "cost": cost, "bad": bad, "missing": info.get("missing", []), "problems": info.get("problems", []), "fill": snappedf(fill, 0.01), "ms": snappedf(r["ms"], 0.1), "kind": plan["kind"], "hole": snappedf(info["hole"][1], 0.01),
						"nav": Lab.rects(info["path"], plan).map(func(q: Rect2) -> Array: return [snappedf(q.position.x, 0.001), snappedf(q.position.y, 0.001), snappedf(q.size.x, 0.001), snappedf(q.size.y, 0.001)]) if info.has("path") else []}
			(r["node"] as Node).free()
			if bad.is_empty() and (info["missing"] as Array).is_empty() and (info["problems"] as Array).is_empty() and salt >= (2 if fill > 0.5 else 5):
				break
		out[id] = best
	var f := FileAccess.open(_arg("aus", "user://plaene.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	quit(0)
