extends SceneTree
## Wer stirbt, bleibt so liegen, wie er gefallen ist:  godot --headless --path godot --fixed-fps 60 --script tools/check_lying.gd
## Viele Tote auf einmal: aus allen Richtungen erschossen, im Stehen und im Gehen, auf freiem Platz, an einer Wand, in einer Ecke, auf Stufen
## und am Bordstein. Gemessen wird die Lage beim Ende des Falls und zwei Sekunden später: Kein Körperteil darf sich danach noch verschieben.
## `--zahl=12` je Ort, `--liste` zeigt jeden.

const Lab = preload("res://tools/koerper_lab.gd")
const BONES := ["DEF-hips", "DEF-spine.002", "DEF-head", "DEF-hand.L", "DEF-hand.R", "DEF-shin.L", "DEF-shin.R", "DEF-foot.L", "DEF-foot.R"]
const PLACES := ["frei", "wand", "ecke", "stufen", "bordstein"]
var lab
var opts := {}
var checks := 0
var failures := 0


func ok(c: bool, text: String) -> void:
	checks += 1
	failures += 0 if c else 1
	print("  ", "OK     " if c else "FEHLER ", text)


func _wall(at: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	lab._box(b, size, at + Vector3(0, size.y * 0.5, 0))
	root.add_child(b)


func _pose(p) -> Dictionary:
	var out := {}
	for b in BONES:
		out[b] = Lab.bone(p, b)
	return out


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame
	lab = Lab.new()
	await lab.setup(self, false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 6501
	var n := int(opts.get("zahl", "12"))
	var all: Array = []
	for pi in PLACES.size():
		for k in n:
			var at := Vector3(-40.0 + k * 7.0, 0, -30.0 + pi * 12.0)
			match PLACES[pi]:
				"wand": _wall(at + Vector3(0, 0, -rng.randf_range(0.45, 1.3)), Vector3(5, 3, 0.2))
				"ecke":
					_wall(at + Vector3(0, 0, -0.7), Vector3(3, 3, 0.2))
					_wall(at + Vector3(0.8, 0, 0), Vector3(0.2, 3, 3))
				"stufen": lab.add_steps(at + Vector3(0, 0, -0.5))
				"bordstein": _wall(at + Vector3(0, 0, -1.3), Vector3(5, 0.14, 2.0))
			var p = lab.ped(at, rng.randf() * TAU, 9400 + pi * 100 + k)
			all.append({"p": p, "at": at, "place": PLACES[pi], "from": rng.randf() * TAU, "t": 20 + (k % 6) * 25 + pi * 5, "end": {}, "last": {}, "why": "", "move": 0.0})
	for i in 900:
		await physics_frame
		for e in all:
			var p = e["p"]
			if i == int(e["t"]):
				var a: float = e["from"]
				if e["place"] in ["wand", "ecke"]:
					a = sin(a) * 1.2                       # der Schütze steht vor der Wand
				var from: Vector3 = p.global_position + Vector3(sin(a), 0, cos(a)) * 5.0 + Vector3(0, 1.6, 0)
				var hit: Vector3 = p.global_position + Vector3(0, rng.randf_range(0.9, 1.6), 0)
				p.take_shot((hit - from).normalized(), 500.0, from, hit)
			if p.state == p.State.RAGDOLL:
				e["last"] = _pose(p)
				e["speed"] = Ragdoll.max_speed(p.ragdoll)
				e["nat"] = LyingCheck.is_natural(p.ragdoll, p.skeleton)
			elif p.state == p.State.DEAD and (e["end"] as Dictionary).is_empty():
				e["end"] = e["last"]
				e["dur"] = (i - int(e["t"])) / 60.0
				e["laid"] = p.settling
				e["i"] = i
			if not (e["end"] as Dictionary).is_empty() and i == int(e.get("i", 0)) + 120:
				var now := _pose(p)
				for b in BONES:
					e["move"] = maxf(e["move"], ((now[b] as Vector3) - (e["end"][b] as Vector3)).length())
				e["low"] = 9.0
				for b in BONES:
					e["low"] = minf(e["low"], (now[b] as Vector3).y)
				e["done"] = true
	for place in PLACES:
		var list := all.filter(func(e: Dictionary) -> bool: return e["place"] == place)
		var laid := list.filter(func(e: Dictionary) -> bool: return e.get("laid", false))
		var worst := 0.0
		var low := 9.0
		for e in list:
			worst = maxf(worst, e["move"])
			low = minf(low, e.get("low", 9.0))
			if opts.has("liste") or e.get("laid", false):
				print("     %-9s Dauer %.1f s, zuletzt %.2f m/s, natürlich %s, danach verschoben %.2f m, Hüfte %.2f Kopf %.2f Füße %.2f %.2f" % [place, e.get("dur", -1.0), e.get("speed", -1.0), e.get("nat"), e["move"],
						(e["end"].get("DEF-hips", Vector3.ZERO) as Vector3).y, (e["end"].get("DEF-head", Vector3.ZERO) as Vector3).y, (e["end"].get("DEF-foot.L", Vector3.ZERO) as Vector3).y, (e["end"].get("DEF-foot.R", Vector3.ZERO) as Vector3).y])
		ok(list.all(func(e: Dictionary) -> bool: return e.get("done", false)), "%s: alle %d liegen still" % [place, list.size()])
		ok(worst < 0.06 and laid.is_empty(), "%s: jeder bleibt, wie er gefallen ist (nachträglich hingelegt %d, größte Verschiebung %.2f m)" % [place, laid.size(), worst])
		ok(low > -0.12, "%s: nichts steckt im Boden (tiefster Punkt %.2f m)" % [place, low])
	print("%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)
