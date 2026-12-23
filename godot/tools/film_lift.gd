extends "res://tools/film_koerper.gd"
## Ein liegendes Zweirad aufheben, aus den Augen des Spielers, ohne die Stadt (Auftrag 66). Aufruf wie `film_hits.gd`, Skript tools/film_lift.gd:
##   --art=bike,scooter,moped,motorbike  --seite=1|-1 (Seite, auf der es liegt)  --von=nah|fern  --jedes=8 --bilder=16
## Legt je Fall `lift_<art>_<seite>_<von>.png` ab.

const HitLab = preload("res://tools/hit_lab.gd")


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame
	lab = HitLab.new()
	await lab.full(self, true)
	_scene()
	for kind in o("art", "bike,scooter,moped,motorbike").split(","):
		for side in o("seite", "1").split(","):
			for from in o("von", "nah").split(","):
				await _lift(kind, float(side), from)
				await lab.clear()
	quit()


func _lift(kind: String, side: float, from: String) -> void:
	var w = lab.riding._make_wheeler(kind, Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0)))
	w.set_meta("own", true)
	w.lay_down(side)
	var x := -side * (1.0 if from == "nah" else -1.0) * 1.7
	lab.player.global_position = Vector3(x, 0.05, 0.2)
	lab.player.rotation.y = atan2(x, 0.2)
	lab.player.pitch = -0.6
	if not lab.player.active:
		lab.player.set_active(true)
	for i in 20:
		await physics_frame
	lab.player.camera.make_current()
	var t: Dictionary = lab.riding.reachable()
	print("Bild %s %s: %s" % [kind, from, t.get("hint", "nichts in Reichweite")])
	lab.riding.use(t)
	var i := 0
	while shots.size() < int(o("bilder", "16")) and i < 600:
		if i % int(o("jedes", "8")) == 0:
			await _snap()
		await physics_frame
		i += 1
	await _sheet("lift_%s_%d_%s" % [kind, int(side), from])
