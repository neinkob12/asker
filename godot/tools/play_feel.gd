extends SceneTree
## Spielt das Spiel mit echten Eingaben (Tasten, Blickrichtung) und schreibt mit, was ein Spieler dabei erlebt (Auftrag 56, Strang `gefuehl`):
##   godot --headless --path godot --fixed-fps 60 --script res://tools/play_feel.gd -- --weg=anfang|streunen|aerger|erstertag [--sekunden=240]
## Mit Grafik (xvfb und Vulkan) und `--bild=/abs/ordner` entstehen an den Stationen Bilder. Ausgabe je Station: Leute in 20 m, hörbare Klänge
## in 25 m, Hinweise, Ereignisse; am Ende die stillen und leeren Strecken. Kein Test, sondern die Grundlage der Mängelliste
## (docs/auftraege/56-gefuehl.md).

var main: Node
var pl: Node
var opts := {}
var t := 0.0
var events := {}
var log_t := 0.0
var samples: Array = []
var toasts: Array = []
var shot_n := 0


var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)          # ohne Fenster ist es sonst winzig und die Maus trifft keinen Knopf
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://play_feel_%d.json" % OS.get_process_id()
	gs.autosave_enabled = false
	gs.delete_save()
	root.get_node("Events").fired.connect(_on_event)
	gs.toast.connect(func(text: String, _k: String) -> void: note("Mitteilung: " + text))
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "home": "1" if opts.get("weg", "anfang") in ["anfang", "erstertag"] else "0"}
	for k in ["hour", "systems", "weather", "feel"]:
		if opts.has(k):
			main.args[k] = opts[k]
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	pl = main.player
	for i in 260:
		await step()
	match String(opts.get("weg", "anfang")):
		"anfang":
			await way_start()
		"streunen":
			await way_stroll()
		"aerger":
			await way_trouble()
		"erstertag":
			await way_first_day()
	report()
	quit()


func note(text: String) -> void:
	toasts.append(text)
	print("  %6.1f s  %s" % [t, text])


func _on_event(ev: StringName, d: Dictionary) -> void:
	if ev in [&"marker_add", &"marker_remove", &"weather_changed", &"wanted_level", &"tram_arrived", &"tram_departed"]:
		return
	events[ev] = int(events.get(ev, 0)) + 1
	if int(events[ev]) <= 3:
		print("  %6.1f s  [%s] %s" % [t, ev, str(d).left(110)])


func step() -> void:
	await physics_frame
	t += 1.0 / 60.0
	log_t -= 1.0 / 60.0
	if String(opts.get("weg", "")) == "erstertag":
		_watch_steps()
	if log_t <= 0.0:
		log_t = 1.0
		sample()


func sample() -> void:
	var p: Vector3 = main.player_pos()
	var near := 0
	for n in get_nodes_in_group("pedestrians"):
		if is_instance_valid(n) and (n as Node3D).global_position.distance_to(p) < 20.0:
			near += 1
	samples.append([t, p, near, heard(p).size(), String(pl.focus)])


func heard(p: Vector3) -> Array:
	var out: Array = []
	for n in root.find_children("*", "AudioStreamPlayer3D", true, false):
		var a := n as AudioStreamPlayer3D
		if a.playing and a.global_position.distance_to(p) < 25.0:
			out.append(a.name)
	return out


func key(code: Key, frames := 3) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		for i in frames:
			await step()


func look_at(p: Vector3) -> void:
	var from: Vector3 = pl.global_position + Vector3(0, 1.68, 0)
	var to := p - from
	pl.rotation.y = atan2(-to.x, -to.z)
	pl.pitch = atan2(to.y, Vector2(to.x, to.z).length())


## Läuft den Straßen entlang zu einem Punkt, mit Vorwärtstaste; klemmt er, springt er und geht seitlich.
func travel(to: Vector3, reach := 2.5, limit := 120.0, run := true) -> bool:
	var flat: Node = main.systems["home"]
	if flat.inside and not flat.in_lot(flat.to_local(to)):
		await out_of_flat()                  # unterwegs gestorben oder verhaftet: im Bett aufgewacht
	var net: Object = main.systems["game"].nav.net
	var here: Vector3 = main.player_pos()
	# Zu Fuß auf den Gehwegen (Netz der Passanten); nur wo das nicht hinführt, auf der Linie der Karte
	var map: RID = main.peds.region.get_world_3d().navigation_map
	var walk := NavigationServer3D.map_get_path(map, here, to, true)
	if walk.size() > 1 and walk[walk.size() - 1].distance_to(to) < maxf(reach, 3.0) and walk[0].distance_to(here) < 6.0:
		var steps := PackedVector2Array()
		for q in walk:
			steps.append(Vector2(q.x, q.z))
		steps.append(Vector2(to.x, to.z))
		return await follow(steps, reach, limit, run)
	var line: PackedVector2Array = net.route(Vector2(here.x, here.z), Vector2(to.x, to.z))
	line.append(Vector2(to.x, to.z))
	return await follow(line, reach, limit, run)


func follow(line: PackedVector2Array, reach := 1.2, limit := 60.0, run := true) -> bool:
	Input.action_press("move_forward")
	if run:
		Input.action_press("sprint")
	var i := 0
	var start := t
	var last: Vector3 = pl.global_position
	var stuck := 0.0
	var jams := 0
	var looked := line.size() > 1 and line[0].distance_to(line[1]) < 0.5      # schon ein Rasterweg
	var mark: Vector3 = last               # wer in drei Sekunden keinen Meter weiter ist, dreht sich im Kreis
	var mark_t := t
	while t - start < limit and i < line.size():
		if pl.get_node("/root/GameState").down:
			Input.action_release("move_forward")
			print("  %6.1f s  GESTORBEN unterwegs" % t)
			await hold(3.0)
			await key(KEY_ENTER)
			await hold(8.0)
			break
		if jams >= 4 and not looked:
			looked = true
			# der fernste Punkt des Wegs in 14 m, sonst ein Punkt in dieser Richtung; ab da geht es auf dem alten Weg weiter
			var me := Vector2(pl.global_position.x, pl.global_position.z)
			var next := i
			while next + 1 < line.size() and line[next + 1].distance_to(me) < 14.0:
				next += 1
			var goal := me + (line[next] - me).limit_length(14.0)
			var way := around_things(Vector3(goal.x, 0.0, goal.y))
			if way.size() > 1:
				await follow(way, 0.6, 20.0, false)
				Input.action_press("move_forward")
				i = next
				jams = 0
				looked = false
				mark_t = t
				continue
		var p: Vector3 = pl.global_position
		var d := line[i] - Vector2(p.x, p.z)
		if d.length() < (reach if i == line.size() - 1 or reach < 1.0 else (0.45 if looked and line[i].distance_to(line[i - 1 if i > 0 else 1]) < 0.5 else 2.0)):
			i += 1
			continue
		d = around(d)
		pl.rotation.y = atan2(-d.x, -d.y)
		await step()
		if pl.global_position.distance_to(last) > 20.0:
			print("  %6.1f s  VERSETZT nach %s" % [t, pl.global_position.snappedf(0.1)])
			await hold(4.0)
			break
		if pl.global_position.distance_to(last) < 0.02:
			stuck += 1.0 / 60.0
		else:
			stuck = maxf(0.0, stuck - 0.05)
		last = pl.global_position
		if t - mark_t > 3.0:
			if last.distance_to(mark) < 1.0:
				stuck = 1.0
				jams = maxi(jams, 3)
			mark = last
			mark_t = t
		if stuck > 0.8:
			stuck = 0.0
			print("  %6.1f s  KLEMMT bei %s auf dem Weg nach %s an %s" % [t, pl.global_position.snappedf(0.1), line[i], blockers()])
			jams += 1
			if jams > 25:
				break
			Input.action_press("move_left" if int(t) % 2 == 0 else "move_right")
			await key(KEY_SPACE)
			for k in 40:
				if jams >= 3 and k % 10 == 0:          # hängt länger: ein Stück in irgendeine Richtung, wie jemand, der außen herum geht
					pl.rotation.y += _rng.randf_range(-1.2, 1.2) + (PI * 0.7 if k == 0 else 0.0)
				await step()
			Input.action_release("move_left")
			Input.action_release("move_right")
	Input.action_release("move_forward")
	Input.action_release("sprint")
	print("  %6.1f s  %s bei %s" % [t, "angekommen" if i >= line.size() else "NICHT angekommen", pl.global_position.snappedf(0.1)])
	if i < line.size():
		print("           an %s, Leute nah: %s" % [blockers(), near_people()])
	return i >= line.size()


## Weicht aus, wie jemand, der hinsieht: die freie Richtung, die dem Ziel am nächsten liegt.
var _side := 1.0
func around(d: Vector2) -> Vector2:
	if d.length() < 1.0:
		return d
	var from: Transform3D = pl.global_transform
	from.origin.y += 0.32
	var far := minf(d.length(), 1.6)
	for deg in [0.0, 25.0, 50.0, 75.0, 100.0]:
		for side in [_side, -_side]:
			var w := d.normalized().rotated(deg_to_rad(deg * side))
			if not pl.test_move(from, Vector3(w.x, 0, w.y) * far):
				if deg > 0.0:
					_side = side
				return w
	return d


## Woran der Spieler gerade hängt: Name, Meta und Modell der Körper, die er berührt.
func blockers() -> Array:
	var out: Array = []
	for i in pl.get_slide_collision_count():
		var c: KinematicCollision3D = pl.get_slide_collision(i)
		var o: Object = c.get_collider()
		if o == null or absf(c.get_normal().y) > 0.7:
			continue
		var shape: Object = c.get_collider_shape()
		out.append("%s/%s %s Form %s bei %s" % [(o as Node).get_parent().name, o.name, o.get_meta_list(), shape.name if shape is Node else "", c.get_position().snappedf(0.1)])
	return out


## Ein Weg um Hindernisse herum auf den letzten Metern (Raster 0,4 m, Breitensuche): das, was ein Mensch mit den Augen macht.
func around_things(to: Vector3) -> PackedVector2Array:
	const CELL := 0.4
	const N := 45
	var space: PhysicsDirectSpaceState3D = pl.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var body := CylinderShape3D.new()
	body.radius = 0.38
	body.height = 1.1
	q.shape = body
	q.collision_mask = 1
	var from: Vector3 = pl.global_position
	var came := {Vector2i.ZERO: Vector2i.ZERO}
	var todo: Array[Vector2i] = [Vector2i.ZERO]
	var best := Vector2i.ZERO
	var best_d := INF
	while not todo.is_empty():
		var c: Vector2i = todo.pop_front()
		var d := Vector2(from.x + c.x * CELL - to.x, from.z + c.y * CELL - to.z).length()
		if d < best_d:
			best_d = d
			best = c
		if d < 1.4:
			break
		for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := c + o
			if came.has(n) or absi(n.x) > N or absi(n.y) > N:
				continue
			q.transform = Transform3D(Basis(), Vector3(from.x + n.x * CELL, from.y + 1.0, from.z + n.y * CELL))
			came[n] = c
			if space.intersect_shape(q, 1).is_empty():
				todo.append(n)
	var line := PackedVector2Array()
	while best != Vector2i.ZERO:
		line.insert(0, Vector2(from.x + best.x * CELL, from.z + best.y * CELL))
		best = came[best]
	return line


func near_people() -> Array:
	var out: Array = []
	for n in get_nodes_in_group("pedestrians"):
		var d: float = n.global_position.distance_to(pl.global_position)
		if d < 3.0:
			out.append("%s %.1f m Zustand %d %s" % [n.name, d, n.state, n.get_meta_list()])
	return out


func use(p: Vector3) -> String:
	look_at(p)
	for i in 30:
		await step()
		if i > 5 and String(pl.focus) != "":
			break
	var hint := String(pl.focus)
	print("  %6.1f s  Hinweis: „%s“" % [t, hint])
	if hint != "" and not hint.ends_with("schließen"):
		await key(KEY_E)
	return hint


func shot(label: String) -> void:
	var p: Vector3 = main.player_pos()
	print("STATION %s  %s  %s  Leute %d  Klänge %s" % [label, main.day_night.clock_text(), p.snappedf(0.1), samples[-1][2], heard(p)])
	if not opts.has("bild"):
		return
	for i in 12:
		await process_frame
	DirAccess.make_dir_recursive_absolute(String(opts["bild"]))
	root.get_viewport().get_texture().get_image().save_png("%s/%02d_%s.png" % [opts["bild"], shot_n, label])
	shot_n += 1


func hold(sec: float) -> void:
	var a := t
	while t - a < sec:
		await step()


## 1. Aufwachen, Wohnung, Hof, Büdchen, Hein, erster Kunde.
func way_start() -> void:
	var home: Node = main.systems["home"]
	await shot("aufwachen")
	for q in [["bett", home.spot_pos("bed")]]:
		await use(q[1])
		await key(KEY_ESCAPE)
	var w := func(x: float, z: float) -> Vector2:
		var v: Vector3 = home.to_world(Vector3(x, 0, z))
		return Vector2(v.x, v.z)
	var gx := float(home.home["gate_x"])
	await follow(PackedVector2Array([w.call(5.6, -3.6), w.call(5.0, -3.75), w.call(3.4, -3.7)]), 0.4, 15.0, false)
	await use(home.to_world(Vector3(2.33, 1.2, -3.67)))
	await hold(1.2)
	await follow(PackedVector2Array([w.call(1.75, -3.7), w.call(1.65, -1.0)]), 0.35, 15.0, false)
	await use(home.to_world(Vector3(1.62, 1.2, -0.1)))
	await hold(1.2)
	await follow(PackedVector2Array([w.call(1.62, 1.4)]), 0.4, 15.0, false)
	await shot("hof")
	await follow(PackedVector2Array([w.call(-1.0, 2.6), w.call(gx + 1.3, 2.6)]), 0.5, 25.0, false)
	await use(home.to_world(Vector3(gx, 1.2, 2.6)))
	await hold(1.5)
	await follow(PackedVector2Array([w.call(gx - 2.0, 2.6)]), 0.5, 15.0, false)
	await shot("strasse")
	await travel(main.respawn_point, 2.0, 150.0)
	await shot("buedchen")
	await use(main.hein.global_position + Vector3(0, 1.3, 0))
	await hold(0.5)
	await key(KEY_ESCAPE)
	if not main.customers.active.is_empty():
		var c: Node3D = main.customers.active[0]
		await travel(c.global_position, 1.8, 60.0)
		await use(c.global_position + Vector3(0, 1.3, 0))
		await shot("kunde")
		await key(KEY_ESCAPE)


const STROLL := [[-4.0, 31.0], [-7.0, 23.0], [21.0, 8.0], [40.0, 60.0], [8.0, 58.0], [-26.0, 50.0], [-60.0, 60.0], [-20.0, -90.0], [-10.0, -170.0],
		[90.0, 60.0], [150.0, 30.0]]


## 2. Nur herumstreunen: elf Punkte zwischen Platz, Severinstraße, Ring und Bonner Straße.
func way_stroll() -> void:
	var limit := float(opts.get("sekunden", "260"))
	for i in STROLL.size():
		var s: Array = STROLL[i]
		if t > limit:
			break
		await travel(Vector3(s[0], 0, s[1]), 4.0, 70.0, i % 2 == 0)
		await hold(2.0)
		await shot("weg%d" % i)


## 3. Ärger: Schlägerei, gezogene Waffe, Autoklau.
func way_trouble() -> void:
	await travel(Vector3(0, 0, 40), 4.0, 40.0)
	var peds: Array = get_nodes_in_group("pedestrians").filter(func(n): return n.get("role") == "civil")
	peds.sort_custom(func(a, b): return a.global_position.distance_to(pl.global_position) < b.global_position.distance_to(pl.global_position))
	if not peds.is_empty():
		var v: Node3D = peds[0]
		for i in 5:
			pl.global_position = v.global_position + Vector3(0, 0.1, 1.2)
			look_at(v.global_position + Vector3(0, 1.4, 0))
			pl.punch_now()
			await hold(0.8)
	await shot("schlaegerei")
	await hold(6.0)
	main.systems["crime"].armory.call("give", "pistol") if main.systems["crime"].armory.has_method("give") else null
	await key(KEY_Q)
	await hold(4.0)
	await shot("waffe")
	await hold(12.0)
	await shot("danach")
	await hold(float(opts.get("sekunden", "60")))


# ------------------------------------------------------------------------------------------------ 4. Der erste Tag am Stück

var _step_at := -1
var _step_t := 0.0
var times: Array = []
var dead := false


func runner() -> Object:
	return main.systems["game"].runner


## Merkt sich, wie lange jeder Schritt der Mission dauert, und druckt den Satz, den der Spieler liest.
func _watch_steps() -> void:
	var r: Object = runner()
	var now: int = r.step_index if r.is_active() else -1
	if now == _step_at:
		return
	if _step_at >= 0:
		times.append([_step_at, t - _step_t])
		print("  %6.1f s  SCHRITT %d fertig nach %.0f s" % [t, _step_at + 1, t - _step_t])
	_step_at = now
	_step_t = t
	if now >= 0:
		var mark: Variant = r.current_type().target(main.systems["game"], r.current_step(), r.st)
		print("  %6.1f s  ZIEL %d: „%s“  Marker %s" % [t, now + 1, r._last_text, mark.global_position.snappedf(0.1) if mark is Node3D else mark])


func goal_pos() -> Vector3:
	var r: Object = runner()
	if not r.is_active():
		return Vector3.INF
	var m: Variant = r.current_type().target(main.systems["game"], r.current_step(), r.st)
	return (m as Node3D).global_position if m is Node3D else (m if m is Vector3 else Vector3.INF)


func click(b: Control) -> void:
	var at := b.get_global_rect().get_center()
	if b.get_viewport() == root:
		at = b.get_global_transform_with_canvas() * (b.size * 0.5)
	var m := InputEventMouseMotion.new()
	m.position = at
	m.global_position = at
	root.push_input(m, true)
	await process_frame
	print("  %6.1f s  Klick „%s“ bei %s, darunter %s" % [t, (b as Button).text, at.round(), root.gui_get_hovered_control()])
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		root.push_input(e, true)
		await process_frame


func button_with(text: String) -> Button:
	for b in root.find_children("*", "Button", true, false):
		if (b as Button).is_visible_in_tree() and not (b as Button).disabled and (b as Button).text.contains(text):
			return b
	return null


func want(index: int, what: String) -> bool:
	if runner().is_active() and runner().step_index > index or not runner().is_active() and _step_at < 0 and not times.is_empty():
		return true
	if String(opts.get("fall", "")) == "vorher" and index in [3, 4]:
		return true                          # hier kommt der Schritt erst später dran
	dead = true
	print("  %6.1f s  SACKGASSE nach „%s“, Schritt %d, bei %s, Hinweis „%s“, Menü „%s“" % [t, what, runner().step_index + 1, main.player_pos().snappedf(0.1), pl.focus, main.menus.kind])
	return false


func way_first_day() -> void:
	var fall := String(opts.get("fall", ""))
	var parts := {"raus": out_of_flat, "hin": to_kiosk, "kauf": buy, "deal": sell, "bier": drink, "bahn": by_tram, "auto": steal, "weg": lose_them, "heim": go_home}
	var order := ["raus", "hin", "kauf", "deal", "bier", "bahn", "auto", "weg", "heim"]
	if fall == "vorher":
		order = ["raus", "hin", "deal", "bier", "kauf", "bahn", "auto", "weg", "heim"]
	elif fall == "ohneauto":
		order = ["raus", "hin", "kauf", "deal", "bier", "bahn", "heim"]
	for id: String in order:
		await trouble(fall, id)
		await (parts[id] as Callable).call()
		if dead or String(opts.get("bis", "")) == id:
			break
	print("--- Zeiten je Schritt: ", times.map(func(a: Array) -> String: return "%d: %.0f s" % [a[0] + 1, a[1]]))
	print("--- Mission geschafft: ", main.systems["game"].is_done("erster_tag"), " nach %.0f s" % t)


## Was schiefgehen kann, unmittelbar vor einem Abschnitt (`--fall=tot|haft|laden|pleite|vorher|ohneauto`).
func trouble(fall: String, before: String) -> void:
	var gs: Node = root.get_node("GameState")
	match [fall, before]:
		["tot", "deal"], ["tot", "bahn"], ["tot", "auto"]:
			print("  %6.1f s  FALL: gestorben vor „%s“" % [t, before])
			gs.hurt(999.0)
			await hold(3.0)
			for i in 20:
				if not gs.down and not main.busy_scene:
					break
				await key(KEY_ENTER)
				await hold(1.0)
			await hold(1.0)
		["haft", "deal"], ["haft", "bahn"], ["haft", "weg"]:
			print("  %6.1f s  FALL: verhaftet vor „%s“" % [t, before])
			gs.arrest()
			await hold(6.0)
		["pleite", "kauf"], ["pleite", "deal"]:
			print("  %6.1f s  FALL: pleite und ohne Ware vor „%s“" % [t, before])
			gs.stock.clear()
			gs.dirty = 0.0
			gs.clean = 0.0
			gs.changed.emit()
		["laden", "hin"], ["laden", "deal"], ["laden", "bahn"], ["laden", "auto"], ["laden", "weg"], ["laden", "heim"]:
			await reload(before)


## Speichert, wirft die ganze Szene weg und lädt den Stand wie beim nächsten Start.
func reload(before: String) -> void:
	var gs: Node = root.get_node("GameState")
	var step_was: int = runner().step_index
	print("  %6.1f s  FALL: gespeichert und neu geladen vor „%s“: %s, Schritt %d" % [t, before, gs.save(), step_was + 1])
	main.queue_free()
	for i in 6:
		await process_frame
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	pl = main.player
	await hold(2.0)
	print("  %6.1f s  geladen: Schritt %d „%s“ bei %s" % [t, runner().step_index + 1, runner()._last_text, pl.global_position.snappedf(0.1)])


func flat_way(pts: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector2 in pts:
		var v: Vector3 = main.systems["home"].to_world(Vector3(p.x, 0, p.y))
		out.append(Vector2(v.x, v.z))
	return out


func out_of_flat() -> void:
	var home: Node = main.systems["home"]
	var gx := float(home.home["gate_x"])
	if main.menus.is_open():
		await key(KEY_ESCAPE)
	while main.busy_scene:
		await step()
	await follow(flat_way([Vector2(5.6, -3.6), Vector2(5.0, -3.75), Vector2(3.4, -3.7)]), 0.4, 15.0, false)
	await use(home.to_world(Vector3(2.33, 1.2, -3.67)))
	await hold(1.2)
	await follow(flat_way([Vector2(1.75, -3.7), Vector2(1.65, -1.0)]), 0.35, 15.0, false)
	await use(home.to_world(Vector3(1.62, 1.2, -0.1)))
	await hold(1.2)
	await follow(flat_way([Vector2(1.62, 1.4), Vector2(-1.0, 2.6), Vector2(gx + 1.3, 2.6)]), 0.5, 25.0, false)
	await use(home.to_world(Vector3(gx, 1.2, 2.6)))
	await hold(1.5)
	await follow(flat_way([Vector2(gx - 2.0, 2.6)]), 0.5, 15.0, false)
	want(0, "aus der Wohnung")


func to_kiosk() -> void:
	for i in 3:
		if runner().step_index == 1:
			await travel(goal_pos(), 4.0, 200.0)
	await hold(0.4)
	want(1, "zum Büdchen")


func buy() -> void:
	await approach(main.hein, 1.9)
	await use(main.hein.global_position + Vector3(0, 1.3, 0))
	await hold(0.6)
	for i in 10:
		var plus := button_with("+")
		if plus != null:
			await click(plus)
	var b: Button = button_with("Kaufen")
	if b != null:
		await click(b)
	await hold(0.4)
	if main.menus.is_open():
		await key(KEY_ESCAPE)
	await hold(0.4)
	want(2, "eingekauft")


func approach(n: Node3D, reach: float) -> void:
	for tries in 4:
		if not is_instance_valid(n) or Vector2(n.global_position.x - pl.global_position.x, n.global_position.z - pl.global_position.z).length() <= reach + 0.4:
			return
		await travel(n.global_position, reach, 40.0)


func sell() -> void:
	for tries in 8:
		if root.get_node("GameState").total_grams() == 0:
			print("  %6.1f s  Ohne Ware: zurück zu Hein („%s“)" % [t, runner()._last_text])
			await travel(goal_pos(), 3.0, 200.0)
			await hold(1.5)
			if root.get_node("GameState").total_grams() == 0:
				await buy()
		var c: Variant = main.systems["feel"].parts["first_day"].waiting_customer()
		if c == null:
			await hold(4.0)
			continue
		while is_instance_valid(c) and c.state == 7:
			await step()                     # kommt gerade erst
		if not is_instance_valid(c):
			continue
		await approach(c, 1.8)
		if not is_instance_valid(c):
			continue
		await use(c.global_position + Vector3(0, 1.3, 0))
		await hold(0.6)
		for k in 6:
			if not main.menus.is_open():
				break
			await key(KEY_ENTER)
			await hold(0.5)
			await key(KEY_SPACE)
			await hold(0.5)
		if main.menus.is_open():
			await key(KEY_ESCAPE)
		await hold(1.0)
		if runner().step_index > 3 or root.get_node("GameState").sales_count > 0:
			break
	want(3, "verkauft")


func drink() -> void:
	if goal_pos().distance_to(pl.global_position) > 4.0:
		await travel(main.respawn_point, 3.0, 200.0)      # vor die Theke, nicht hinter das Büdchen
	for i in 3:
		if goal_pos().distance_to(pl.global_position) > 4.0:
			await travel(goal_pos(), 2.6, 90.0)
	for p: Dictionary in main.systems["feel"].parts["touch"].points:
		if p["kind"] == "koelsch":
			await follow(PackedVector2Array([Vector2(p["pos"].x, p["pos"].z)]), 1.7, 8.0, false)
			await use(p["pos"])
			break
	await hold(1.0)
	want(4, "Kölsch")


func by_tram() -> void:
	for i in 3:
		if goal_pos().distance_to(pl.global_position) > 4.0:
			await travel(goal_pos(), 1.2, 120.0)
	print("  %6.1f s  am Bahnsteig %s, Höhe %.2f" % [t, pl.global_position.snappedf(0.1), pl.global_position.y])
	var since := t
	while t - since < 260.0 and pl.ride == null:
		await step()
		var best: Node3D = null
		for v: Node3D in get_nodes_in_group("transit_vehicles"):
			if v.door >= 0.6 and v.speed < 0.1 and v.distance_to_point(pl.global_position) < 25.0:
				if best == null or v.distance_to_point(pl.global_position) < best.distance_to_point(pl.global_position):
					best = v
		if best == null:
			continue
		# zur nächsten Tür laufen und hinein, wie ein Spieler: Tür ansehen, vorwärts
		var q: Vector3 = best.to_lane(pl.global_position, best.phys)
		var z := float(best.lay["doors"][0])
		for x in best.lay["doors"]:
			if absf(float(x) - q.z) < absf(z - q.z):
				z = float(x)
		var side := float(best.door_side)
		var outside: Vector3 = best.to_world(Vector3(side * (float(best.lay["hw"]) + 0.9), 0.4, z), best.phys)
		var inside: Vector3 = best.to_world(Vector3(0, 0.4, z), best.phys)
		await follow(PackedVector2Array([Vector2(outside.x, outside.z)]), 0.4, 9.0)
		if signf(q.x) == side and pl.ride == null:
			look_at(inside + Vector3(0, 1.2, 0))
			Input.action_press("move_forward")
			for i in 90:
				await step()
				if pl.ride != null:
					break
			for i in 25:
				await step()
			Input.action_release("move_forward")
	print("  %6.1f s  gewartet %.0f s, an Bord: %s" % [t, t - since, pl.ride != null])
	if not want(5, "eingestiegen"):
		return
	var ride: Node = pl.ride
	while pl.ride != null and ride.vehicle != null and (ride.vehicle.speed < 3.0 or ride.vehicle.door > 0.1):
		await step()                         # anfahren lassen
	since = t
	while t - since < 200.0 and pl.ride != null:
		await step()
		var v: Node3D = ride.vehicle
		if v == null or v.door < 0.7 or v.speed > 0.1:
			continue
		var side := float(v.door_side)
		var z := float(v.lay["doors"][0])
		for x in v.lay["doors"]:
			if absf(float(x) - ride.lp.z) < absf(z - ride.lp.z):
				z = float(x)
		Input.action_press("move_forward")
		for i in 240:
			if pl.ride == null:
				break
			var to := Vector3(0.0, 0, z) if absf(ride.lp.z - z) > 0.25 else Vector3(side * 3.0, 0, z)
			var w: Vector3 = v.to_world(to, v.phys)
			var d: Vector3 = w - pl.global_position
			pl.rotation.y = atan2(-d.x, -d.z)
			await step()
		Input.action_release("move_forward")
	print("  %6.1f s  Fahrt %.0f s, draußen bei %s" % [t, t - since, pl.global_position.snappedf(0.1)])
	await hold(2.0)
	want(6, "ausgestiegen")


func steal() -> void:
	for tries in 4:
		var car: Variant = main.systems["feel"].parts["first_day"].nearest_car()
		if car == null:
			print("  %6.1f s  kein Auto in der Nähe" % t)
			return
		await travel(car.global_position, 2.6, 60.0)
		await use(car.global_position + Vector3(0, 0.8, 0))
		await hold(3.0)
		if main.current_vehicle != null:
			break
	want(7, "Auto geklaut")


func drive(to: Vector3, reach: float, limit: float) -> bool:
	var v: Node3D = main.current_vehicle
	if v == null:
		return false
	var net: Object = main.systems["game"].nav.net
	var line: PackedVector2Array = net.route(Vector2(v.global_position.x, v.global_position.z), Vector2(to.x, to.z), true)
	var i := 0
	var since := t
	var slow := 0.0
	while t - since < limit and i < line.size() and main.current_vehicle != null:
		var p: Vector3 = v.global_position
		var d := line[i] - Vector2(p.x, p.z)
		if d.length() < (reach if i == line.size() - 1 else 6.0):
			i += 1
			continue
		var fwd: Vector3 = -v.global_transform.basis.z
		var a := Vector2(fwd.x, fwd.z).angle_to(d)
		var speed: float = v.linear_velocity.length() if "linear_velocity" in v else v.velocity.length()
		slow = slow + 1.0 / 60.0 if speed < 0.6 else 0.0
		var back := slow > 1.6
		drive_keys(-1.0 if back else (1.0 if speed < (5.0 if absf(a) > 0.5 else 10.0) else 0.0), clampf(a * (-3.0 if back else 3.0), -1.0, 1.0))
		if back:
			for k in 70:
				await step()
			slow = 0.0
		await step()
	drive_keys(0.0, 0.0)
	return i >= line.size()


func drive_keys(gas: float, steer: float) -> void:
	for k in [["move_forward", gas], ["move_back", -gas], ["move_right", steer], ["move_left", -steer]]:
		if k[1] > 0.05:
			Input.action_press(k[0], k[1])
		else:
			Input.action_release(k[0])


func lose_them() -> void:
	var home: Vector3 = main.systems["game"].resolve({"at": "zuhause"})
	print("  %6.1f s  Sterne %d, Fahrt nach Hause %.0f m" % [t, main.systems["wanted"].level, main.player_pos().distance_to(home)])
	var ok := await drive(home, 12.0, 240.0)
	print("  %6.1f s  Fahrt %s bei %s, Sterne %d" % [t, "angekommen" if ok else "nicht angekommen", main.player_pos().snappedf(0.1), main.systems["wanted"].level])
	var since := t
	while t - since < 60.0 and runner().step_index <= 8:
		await step()
	want(8, "abgehängt")


func go_home() -> void:
	if main.current_vehicle != null:
		drive_keys(-1.0, 0.0)
		await hold(1.5)
		drive_keys(0.0, 0.0)
		await hold(1.0)
		await key(KEY_E)
		await hold(1.5)
	var home: Node = main.systems["home"]
	var gx := float(home.home["gate_x"])
	for i in 3:
		if runner().step_index <= 9:
			await travel(main.systems["game"].resolve({"at": "zuhause"}), 2.0, 300.0)
	if String(opts.get("fall", "")) == "ohneauto" and goal_pos() == Vector3.INF:
		await hold(1.0)
	want(9, "vor der Tür")
	await follow(flat_way([Vector2(gx - 1.6, 2.6)]), 0.5, 15.0, false)
	await use(home.to_world(Vector3(gx, 1.2, 2.6)))
	await hold(1.5)
	await follow(flat_way([Vector2(gx + 1.3, 2.6), Vector2(-1.0, 2.6), Vector2(1.62, 1.4)]), 0.5, 25.0, false)
	await use(home.to_world(Vector3(1.62, 1.2, -0.1)))
	await hold(1.2)
	await follow(flat_way([Vector2(1.65, -1.2), Vector2(1.75, -3.7)]), 0.35, 15.0, false)
	await use(home.to_world(Vector3(2.33, 1.2, -3.67)))
	await hold(1.2)
	await follow(flat_way([Vector2(3.4, -3.7)]), 0.4, 15.0, false)
	await hold(1.0)
	want(10, "in der Wohnung")


func report() -> void:
	print("--- Ereignisse: ", events)
	var empty := 0
	var silent := 0
	var talk := {}
	for s in samples:
		empty += int(s[2] == 0)
		silent += int(s[3] == 0)
		if s[4] != "":
			talk[s[4]] = int(talk.get(s[4], 0)) + 1
	print("--- %d s gespielt, niemand in 20 m: %d s, kein Klang in 25 m: %d s, Mitteilungen: %d" % [samples.size(), empty, silent, toasts.size()])
	print("--- Hinweise unterwegs: ", talk)
