extends SceneTree
## Prüfung: Ein Auto hängt schräg auf einem anderen und kommt mit Gas wieder frei (`Vehicle._slide_off`, Rückmeldung vom 22.12.2026).
## godot --headless --fixed-fps 60 --path godot --script tools/check_perched.gd

var _ok := 0
var _bad := 0
func _initialize() -> void:
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "none"}
	root.add_child(main)
	await process_frame
	var fl := StaticBody3D.new()
	var fcs := CollisionShape3D.new()
	var fb := BoxShape3D.new()
	fb.size = Vector3(3000, 2, 3000)
	fcs.shape = fb
	fl.add_child(fcs)
	fl.position = Vector3(0, -1, 3000)
	root.add_child(fl)
	for kind in ["Verkehr", "Auto"]:
		for side in ["Heck", "Bug"]:
			# weg vom anderen Auto: mit dem Heck darauf vorwärts, mit dem Bug darauf rückwärts
			for thr in [1.0 if side == "Heck" else -1.0]:
				var z := 3000.0
				var other: Node3D
				if kind == "Verkehr":
					other = AnimatableBody3D.new()
					var cs := CollisionShape3D.new()
					var b := BoxShape3D.new()
					b.size = Vector3(1.9, 0.95, 4.6)
					cs.shape = b
					cs.position.y = 0.48
					other.add_child(cs)
					other.set("collision_layer", 4)
					root.add_child(other)
					other.global_position = Vector3(0, 0, z)
				else:
					other = main.spawn_vehicle("suv", Color.WHITE, Transform3D(Basis.IDENTITY, Vector3(0, 0, z)))
				var tilt := -0.42 if side == "Heck" else 0.42
				var dz := -3.3 if side == "Heck" else 3.3
				var v = main.spawn_vehicle("kompakt", Color.GOLD, Transform3D(Basis(Vector3.RIGHT, tilt), Vector3(0.2, 1.0, z + dz)))
				main.enter_vehicle(v)
				v.global_transform = Transform3D(Basis(Vector3.RIGHT, tilt), Vector3(0.2, 1.0, z + dz))
				v.test_input = Vector2(0, 0)
				for i in 90:
					await physics_frame
				var p: Vector3 = v.global_position
				var s := "%s %s gas %d: ruht up=%.2f Räder=%d y=%.2f" % [kind, side, int(thr), v.global_transform.basis.y.y, v.contacts, p.y]
				v.test_input = Vector2(thr, 0)
				for t in 3:
					for i in 60:
						await physics_frame
					s += " | %ds %.1fm up %.2f" % [t + 1, v.global_position.distance_to(p), v.global_transform.basis.y.y]
				print(s)
				var free: bool = v.global_position.distance_to(p) > 3.0 and v.global_transform.basis.y.y > 0.98
				_ok += int(free)
				_bad += int(not free)
				if not free:
					print("FEHLER: hängt noch fest")
				v.test_input = Vector2(0, 0)
				v.global_position += Vector3(80, 0, 0)
				other.queue_free()
				await physics_frame
	print("check_perched: %d ok, %d Fehler" % [_ok, _bad])
	quit(1 if _bad > 0 else 0)
