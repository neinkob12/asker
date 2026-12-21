extends SceneTree
## Zahlen zu einer Schlagbahn (Auftrag 56): je 1/60 s Ort und Tempo der Faust, Winkel im Ellbogen, Richtung des Unterarms, Schulter.
##   godot --headless --path godot --script tools/probe_punch.gd -- hook,upper,over,body,jab,heavy [--daneben]

func _initialize() -> void:
	var landed := true
	var only := "hook,upper,over,body,jab,heavy"
	for a in OS.get_cmdline_user_args():
		if a == "--daneben":
			landed = false
		else:
			only = a
	for kind in only.split(","):
		var home := HandFight.resolve(HandFight.GUARD, 1)
		var sh := HandsBalance.SHOULDER
		print("%s  Treffer %.0f ms" % [kind, HandFight.hit_time(kind) * 1000.0])
		var last := Vector3.ZERO
		var n := int(HandFight.length(kind, landed) * 60.0)
		for i in n + 1:
			var t := i / 60.0
			var p := HandFight.strike_pose(kind, 1, t, landed, 0.0, home, sh, HandFight.vary())
			var e := HandFight.to_hands(p["e"])
			var f: Vector3 = (p["q"] as Quaternion) * Vector3.FORWARD
			var k: Vector3 = p["k"]
			var wrist := HandFight.to_hands(k) - f * 0.1 * float(p["s"])
			var ang := rad_to_deg(((p["sh"] as Vector3) - e).angle_to(wrist - e))
			print("%4.0f  Faust %5.2f %5.2f %5.2f  Tempo %5.1f %5.1f %5.1f  Ellbogen %4.0f°  (%5.2f %5.2f %5.2f)  Unterarm quer %4.0f° hoch %4.0f°  Schulter %5.2f %5.2f %5.2f" % [t * 1000.0, k.x, k.y, k.z,
				(k.x - last.x) * 60.0, (k.y - last.y) * 60.0, (k.z - last.z) * 60.0, ang, p["e"].x, p["e"].y, p["e"].z, rad_to_deg(atan2(-f.x, -f.z)), rad_to_deg(asin(clampf(f.y, -1, 1))), p["sh"].x, p["sh"].y, p["sh"].z])
			last = k
	quit()
