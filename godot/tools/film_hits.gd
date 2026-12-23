extends "res://tools/film_koerper.gd"
## „Angefahren werden“ im Bild, ohne die Stadt (Auftrag 66). Aufruf wie `film_koerper.gd`, Skript tools/film_hits.gd:
##   --wer=du,du:bike,ped:scooter,…  --tempo=50  --sicht=spiel|seite (Kamera des Spiels oder feste Seitenansicht)  --auto=car:klein|bus:bus_solo
##   --jedes=6 --bilder=16 --vorher=3 (Bilder vor dem Treffer) --quer=0 --weg=7 --winkel=0
## Legt je Fall `hit_<wer>_<tempo>_<sicht>.png` als Bildbogen ab.

const HitLab = preload("res://tools/hit_lab.gd")


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame
	lab = HitLab.new()
	await lab.full(self, true)
	_scene()
	for who in o("wer", "du").split(","):
		for t in o("tempo", "50").split(","):
			for s in o("sicht", "spiel").split(","):
				await _one(who, float(t), s)
				await lab.clear()
	quit()


func _one(who: String, kmh: float, sight: String) -> void:
	var v0 := kmh / 3.6
	var kind := who.get_slice(":", 1) if ":" in who else ""
	var you := who.begins_with("du")
	var p = null
	var r = null
	if you:
		lab.seat_player(kind, Vector3.ZERO, deg_to_rad(float(o("dreh", "90"))))
	elif kind == "":
		p = lab.ped(Vector3.ZERO, PI * 0.5, int(o("seed", "9311")))
	else:
		r = lab.rider(kind, Vector3.ZERO, 0.0, Vector2(-1, 0))
	for i in 30:
		await physics_frame
	lab.gs.health = 100.0
	var auto := o("auto", "car:klein").split(":")
	var half := Vector2(1.27, 6.0) if auto[0] == "bus" else Vector2(0.95, 1.965)
	var start := Vector3(float(o("quer", "0")), 0, half.y + 0.5 + v0 * 0.7)
	var c = lab.traffic_vehicle(auto[0], auto[1], start, v0, half) if you else lab.car(auto[1], start + Vector3(0, 0.05, 0), v0)
	if sight == "seite":
		cam.make_current()
	else:
		(lab.riding.cam if kind != "" else lab.player.camera).make_current()
	var before: Array = lab.game.peds.get_children()
	var hit := -1
	var i := 0
	var every := int(o("jedes", "6"))
	while shots.size() < int(o("bilder", "16")) and i < 1200:
		if not you:
			if hit < 0:
				Lab.keep(c, v0)
			else:
				c.test_input = Vector2(-1.0 if c.linear_velocity.z < -0.4 else 0.0, 0.0)
		await physics_frame
		i += 1
		if hit < 0:
			if you and lab.gs.health < 99.0:
				hit = i
			elif kind == "" and not you and p.state != p.State.STAND:
				hit = i
			elif not you and kind != "":
				for q in lab.game.peds.get_children():
					if not before.has(q):
						p = q
						hit = i
		var z: float = c.pos.y if you else c.global_position.z
		if (hit < 0 and z - half.y < v0 * 0.25 and shots.size() < int(o("vorher", "3")) and i % 3 == 0) or (hit >= 0 and (i - hit) % every == 1):
			if sight == "seite":
				var at := Vector3.ZERO
				if you:
					at = lab.player.global_position
				elif p != null:
					at = Lab.hips(p)
				_view(Vector3(at.x, 0, at.z), float(o("weg", "7")), 1.7, deg_to_rad(float(o("winkel", "0"))))
			await _snap()
	await _sheet("hit_%s_%d_%s" % [who.replace(":", "_"), int(kmh), sight])
