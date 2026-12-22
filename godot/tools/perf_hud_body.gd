extends Node
## Inhalt von `perf_hud.gd` (Auftrag 56, Strang hud). Läuft auch mit dem alten Stand vor Auftrag 56 (für den Vergleich dorthin kopieren).

class FakeRunner extends RefCounted:
	func is_active() -> bool:
		return true


class FakeSystem extends Node:
	var pos := Vector3(60, 0, 38)
	var yaw := 0.0
	var game: Node
	var runner := FakeRunner.new()
	var nav: Object
	var mode := ""
	func player_pos() -> Vector3:
		return pos
	func player_yaw() -> float:
		return yaw
	func player_mode() -> String:
		return mode


class FakeMenus extends RefCounted:
	func is_open() -> bool:
		return false


class FakeGame extends Node:
	var game_ready := true
	var menus := FakeMenus.new()


func run() -> void:
	var vp := get_viewport()
	var sys := FakeSystem.new()
	sys.game = FakeGame.new()
	add_child(sys)
	sys.add_child(sys.game)
	var cam := Camera3D.new()
	add_child(cam)
	var hud := Hud.new()
	add_child(hud)
	var layer := CanvasLayer.new()
	layer.layer = 9
	add_child(layer)
	var markers := Markers.new()
	add_child(markers)
	markers.setup(sys, layer)
	var map := Minimap.new()
	map.sys = sys
	map.markers = markers
	if hud.get("slot_minimap") != null:
		sys.nav = (load("res://scripts/game/navigator.gd") as GDScript).new()
		sys.nav.setup(sys, markers)
		map.set("nav", sys.nav)
		hud.get("slot_minimap").add_child(map)
	else:
		var p := Glass.panel(Glass.BG, 10, 4)
		p.add_child(map)
		hud.slot_top_right.add_child(p)
	for i in 45:
		Events.send("marker_add", {"id": "shop:%d" % i, "pos": Vector3(-120 + i * 6.3, 0, -80 + (i * 37) % 160), "label": "Laden %d" % i, "kind": "shop"})
	Events.send("marker_add", {"id": "mission:target", "pos": Vector3(-150, 0, 120), "label": "Übergabe", "kind": "mission"})
	var crime := CrimeHud.new()
	add_child(crime)
	crime.setup(hud)
	var wanted := WantedHud.new()
	add_child(wanted)
	wanted.setup(cam)
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	for state in ["steht", "läuft", "alles"]:
		var draws := 0.0
		var prims := 0.0
		var process := 0.0
		var cpu := 0.0
		var gpu := 0.0
		var n := 0
		for i in 190:
			if state != "steht":
				sys.pos += Vector3(-0.05, 0, 0.01)
				sys.yaw += 0.01
			if state == "alles":
				crime.set_weapon_bar(WeaponDefs.ORDER.duplicate(), "smg", true)
				crime.set_ammo(true, "Maschinenpistole", 30 - i % 30, 48, "", "9 mm", false)
				crime.set_reticle(true, 0.3, "cross")
				wanted.set_state(3, true, false)
				hud.set_hint("E  Ansprechen")
				hud.set_speed("%d km/h" % (i % 60))
			if sys.nav != null:
				sys.nav.tick(1.0 / 60.0)
			await get_tree().process_frame
			if i >= 40:
				n += 1
				process += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
				draws += vp.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
				prims += vp.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
				cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp.get_viewport_rid())
				gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
		print("%-6s Zeichenaufrufe 2D %5.0f · Dreiecke 2D %6.0f · Skripte je Bild %.2f ms · Zeichnen CPU %.2f ms, GPU %.2f ms" % [state, draws / n, prims / n, process / n, cpu / n, gpu / n])
	if map.get("view") != null:
		var v: Object = map.get("view")
		print("Karte: %d Neuzeichnungen in 570 Bildern, %d Zeichenaufrufe je Neuzeichnung" % [int(v.get("redraws")), (v as Viewport).get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)])
