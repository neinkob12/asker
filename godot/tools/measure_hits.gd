extends SceneTree
## Tabelle „Angefahren werden“ (Auftrag 66), ohne die Stadt:
##   godot --headless --path godot --fixed-fps 60 --script tools/measure_hits.gd -- [--tempo=15,30,50,80] [--wer=ped,ped:bike,…,du,du:bike,…]
## Gleiches Auto (klein), gleiches Tempo; jeweils Flugweite, größte Höhe der Hüfte, Schaden, Zeit bis zum Aufstehen.
## Personen trifft das Auto des Spielers (Vollbremsung nach dem Treffer), den Spieler ein Auto aus dem Verkehr.

const Lab = preload("res://tools/hit_lab.gd")
var lab
var opts := {}


func o(k: String, d: String) -> String:
	return String(opts.get(k, d))


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame
	lab = Lab.new()
	await lab.full(self)
	print("wer | km/h | Weite m | Höhe m | Schaden | tot | steht nach s")
	for who in o("wer", "ped,ped:bike,ped:scooter,ped:motorbike,du,du:bike,du:scooter,du:moped,du:motorbike").split(","):
		for t in o("tempo", "15,30,50,80").split(","):
			var r: Dictionary = await one(who, float(t))
			print("%-14s | %3d | %5.1f | %4.2f | %5.1f | %-4s | %s" % [who, int(t), r["w"], r["h"], r["d"], "tot" if r["dead"] else "", "bleibt" if r["up"] < 0.0 else "%.1f" % r["up"]])
			await lab.clear()
	quit()


func one(who: String, kmh: float) -> Dictionary:
	var kind := who.get_slice(":", 1) if ":" in who else ""
	if who.begins_with("du"):
		return await you(kind, kmh)
	return await person(kind, kmh)


func person(kind: String, kmh: float) -> Dictionary:
	var v0 := kmh / 3.6
	var p = null
	var before: Array = []
	if kind == "":
		p = lab.ped(Vector3.ZERO, PI * 0.5, 9311)
	else:
		lab.rider(kind, Vector3.ZERO, 0.0, Vector2(-1, 0))
		before = lab.game.peds.get_children()
	var c = lab.car("klein", Vector3(0, 0.05, 2.5 + v0 * 0.8), v0)
	var hit := -1
	var top := 0.0
	var up := -1.0
	var health0 := 55.0
	var hurt := 0.0
	for i in 1100:
		if hit < 0:
			Lab.keep(c, v0)
			if kind == "" and p.state != p.State.STAND:
				hit = i
			elif kind != "":
				for q in lab.game.peds.get_children():
					if not before.has(q):
						p = q
						hit = i
		else:
			c.test_input = Vector2(-1.0 if c.linear_velocity.z < -0.4 else 0.0, 0.0)
		await physics_frame
		if hit >= 0 and p != null and is_instance_valid(p):
			if hurt == 0.0:
				hurt = health0 - p.health
			if p.state == p.State.RAGDOLL:
				top = maxf(top, Lab.hips(p).y)
			if i > hit + 5 and p.state == p.State.GETUP and up < 0.0:
				up = (i - hit) / 60.0
				break
			if p.state in [p.State.KO, p.State.DEAD]:
				break
	if p == null:
		return {"w": 0.0, "h": 0.0, "d": 0.0, "dead": false, "up": -1.0}
	var e: Vector3 = Lab.hips(p)
	return {"w": Vector2(e.x, e.z).length(), "h": top, "d": hurt, "dead": p.dead, "up": up}


func you(kind: String, kmh: float) -> Dictionary:
	var v0 := kmh / 3.6
	lab.seat_player(kind, Vector3.ZERO)
	for i in 20:
		await physics_frame
	lab.gs.health = 100.0
	lab.traffic_vehicle("car", "klein", Vector3(0, 0, 2.5 + v0 * 0.8), v0)
	var at: Vector3 = lab.player.global_position
	var top := 0.0
	var hit := -1
	var up := -1.0
	var hurt := 0.0
	for i in 1100:
		await physics_frame
		if hit < 0 and lab.gs.health < 99.0:
			hit = i
		if hit >= 0:
			hurt = maxf(hurt, 100.0 - lab.gs.health)
			var body = lab.impact.get("you")
			var pos: Vector3 = lab.player.global_position + Vector3(0, 0.95, 0)
			if body != null and body.active():
				pos = body.hips()
			top = maxf(top, pos.y)
			if i > hit + 5 and lab.player.can_act():
				up = (i - hit) / 60.0
				break
			if lab.gs.down and i > hit + 420:
				break
	var e: Vector3 = lab.player.global_position
	return {"w": Vector2(e.x - at.x, e.z - at.z).length(), "h": top, "d": hurt, "dead": lab.gs.down, "up": up}
