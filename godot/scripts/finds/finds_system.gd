class_name FindsSystem
extends Node
## Kleinleben (Auftrag 56, Beschreibung godot/docs/kleinleben.md): Müllsäcke, Becher, Kippen, Laub, Graffiti, abgestellte Räder und
## was sonst zur Südstadt gehört, dazu Münzen, Scheine, Pfand und seltene Funde zum Aufheben. Teile:
##   `FindsGround` (Boden, Bordstein, Hauskanten), `FindsPlan` (was wo liegt), `FindsChunks` (Netze je Zelle),
##   `FindsBodies` (treten, umfahren, Wind), `FindsPickups` (Funde), hier Geld, Hinweise, Tageswechsel und Spielstand.
## Das System kennt nur den Kern und redet über `Events`: sendet `find_picked {kind, cent}`, `find_wallet {returned, where}`,
## `finds_pfand {cent}`; hört auf `weather_changed`, `cheats_collect` und `shop_menu {shop, kind, add}`.

const B := preload("res://scripts/finds/finds_balance.gd")
const M := preload("res://scripts/finds/finds_models.gd")
const SECTION := "finds"

var game: Node
var ground: FindsGround
var plan: FindsPlan
var chunks: FindsChunks
var bodies: FindsBodies
var pickups: FindsPickups
var audio: FindsAudio
var ready_to_run := false

# Spielstand
var pfand: Array = []                    # Cent je Flasche oder Dose in der Tüte
var stubs := 0
var lighter := false
var wallet := 0                          # Cent in der gefundenen Geldbörse (0 = keine)
var found_cent := 0
var found_count := 0

var _task := -1
var _hint: Label
var _hint_text := ""
var _t := 0.0


func setup(g: Node) -> void:
	game = g
	if not M.load_all() or game.world == null:
		push_warning("Kleinleben: Modelle oder Welt fehlen, das System ruht.")
		return
	audio = FindsAudio.new()
	add_child(audio)
	ground = FindsGround.new()
	ground.collect(game.world)
	plan = FindsPlan.new()
	chunks = FindsChunks.new()
	chunks.name = "Kleinleben"
	add_child(chunks)
	bodies = FindsBodies.new()
	bodies.name = "Bewegliches"
	add_child(bodies)
	bodies.setup(game, chunks, ground, audio)
	pickups = FindsPickups.new()
	pickups.name = "Funde"
	add_child(pickups)
	pickups.setup(chunks)
	pickups.picked.connect(_on_picked)
	_make_hint()
	_dress_shopfront()
	M.set_wetness(0.0)
	var world_seed := GameState.world_seed
	_task = WorkerThreadPool.add_task(func() -> void:
		ground.build()
		plan.setup(ground, world_seed), true, "Kleinleben Boden")
	GameState.register_section(SECTION, _save, _load, _reset)
	Events.on("weather_changed", _on_weather)
	Events.on("cheats_collect", _on_cheats)
	Events.on("shop_menu", _on_shop_menu)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	Events.off("weather_changed", _on_weather)
	Events.off("cheats_collect", _on_cheats)
	Events.off("shop_menu", _on_shop_menu)


## Die Säcke der Ladenfronten (Bestand, aus Quadern) bekommen dieselben Modelle wie der übrige Müll. Ort, Kollision und Physik bleiben.
func _dress_shopfront() -> void:
	var front: Node = game.world.get_node_or_null("Ladenfronten")
	var first := front.get_node_or_null("trashbags") as MultiMeshInstance3D if front != null else null
	if first == null or first.multimesh == null:
		return
	var old := first.multimesh.mesh
	var fresh := M.merged("shop_sacks", [["sack_black0", Vector3(-0.27, 0, 0.0), 0.4, 0.74], ["sack_yellow0", Vector3(0.04, 0, 0.05), 1.9, 0.7], ["sack_black1", Vector3(0.31, 0, -0.03), 3.3, 0.68]])
	for n in front.get_children():
		var mmi := n as MultiMeshInstance3D
		if mmi != null and mmi.multimesh != null and mmi.multimesh.mesh == old:
			mmi.multimesh.mesh = fresh


## Wartet auf die Bodenkunde (Prüfungen).
func finish_setup() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		chunks.set_day(GameState.day, GameState.weekday)
		chunks.plan = plan
		ready_to_run = true


func _process(delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		finish_setup()
	if not ready_to_run or not game.game_ready:
		return
	if GameState.day != chunks.day:
		new_day()
	var cam := get_viewport().get_camera_3d()
	var at: Vector3 = cam.global_position if cam != null else game.player_pos()
	chunks.update(at)
	_t -= delta
	if _t <= 0.0:
		_t = 0.2
		if at.length() < B.MAP_LIMIT:
			pickups.refresh(at)
	_walk_over()
	_update_hint()


## Neuer Tag: neue Funde, neuer Müll (nahe Zellen erst, wenn der Spieler weg ist, damit nichts vor seinen Augen wechselt).
func new_day() -> void:
	pickups.taken.clear()
	pickups.clear()
	chunks.set_day(GameState.day, GameState.weekday)


# ---------------------------------------------------------------------------------------------------- Aufheben

func on_foot() -> bool:
	return game.player_mode() == "" and game.player.active and not GameState.down and not game.busy_scene


func _walk_over() -> void:
	if pickups.shown.is_empty() or not on_foot():
		return
	for e in pickups.underfoot(game.player.global_position):
		pickups.pick(e[0])


## Was E gerade täte: [""], ["pick", id, Text], ["pfand", Text], ["wallet", Text], ["wallet_shop", Text].
func offer() -> Array:
	if not ready_to_run or not on_foot() or game.menus.is_open() or game.player.focus_target != null or not game.player.can_act():
		return [""]
	var act: Node = game.systems.get("actions")
	if act != null and String(act.get("last_hint")) != "":
		return [""]                       # Aktionen (Ausrauben, Wurfding) gehen vor
	var e := pickups.looked_at(game.player.camera)
	if not e.is_empty():
		return ["pick", e[0], "E  %s aufheben" % name_of(e[1])]
	if wallet > 0 and near_officer():
		return ["wallet", "E  Geldbörse abgeben"]
	if near_kiosk():
		if not pfand.is_empty():
			return ["pfand", "E  Pfand abgeben (%s)" % euro(pfand_cent())]
		if wallet > 0:
			return ["wallet_shop", "E  Geldbörse am Büdchen abgeben"]
	return [""]


func _unhandled_input(event: InputEvent) -> void:
	if game == null or not event.is_action_pressed("interact"):
		return
	var o := offer()
	match String(o[0]):
		"pick": pickups.pick(o[1])
		"pfand": return_pfand()
		"wallet": return_wallet("police")
		"wallet_shop": return_wallet("shop")
		_: return
	get_viewport().set_input_as_handled()


func _on_picked(f: Dictionary) -> void:
	var cent := int(f["cent"])
	found_count += 1
	var pos: Vector3 = f["pos"]
	match String(f["kind"]):
		"coin", "note":
			_earn(cent)
			audio.play_at("coin" if f["kind"] == "coin" else "note", pos, -2.0)
			game.hud.toast("+%s gefunden" % euro(cent), "gain")
		"pfand":
			audio.play_at("glass" if String(f["model"]).begins_with("bottle") else "can", pos, -10.0)
			if pfand.size() >= B.PFAND_MAX:
				game.hud.toast("Die Tüte ist voll. Gib das Pfand am Büdchen ab.", "warn")
			else:
				pfand.append(cent)
				game.hud.toast("Pfand: %d Stück (%s)" % [pfand.size(), euro(pfand_cent())], "info")
		"stub":
			audio.play_at("note", pos, -6.0)
			stubs += 1
			_roll()
		"lighter":
			audio.play_at("note", pos, -6.0)
			lighter = true
			game.hud.toast("Feuerzeug gefunden. Aus zwei Stummeln wird jetzt ein Joint.", "info")
			_roll()
		"wallet":
			audio.play_at("bag", pos, -4.0)
			_open_wallet(cent)
	Events.send("find_picked", {"kind": f["kind"], "cent": cent})


func _earn(cent: int) -> void:
	found_cent += cent
	GameState.clean += cent / 100.0
	GameState.changed.emit()


## Genug Stummel ergeben einen Joint.
func _roll() -> void:
	var need := B.STUBS_WITH_LIGHTER if lighter else B.STUBS_PER_JOINT
	if stubs >= need:
		stubs -= need
		GameState.joints += 1
		GameState.changed.emit()
		game.hud.toast("Aus den Stummeln einen Joint gedreht (+1)", "gain")
	elif stubs > 0:
		game.hud.toast("Stummel eingesteckt (%d von %d für einen Joint)" % [stubs, need], "info")


func _open_wallet(cent: int) -> void:
	wallet = cent
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	var t := Glass.label("Geldbörse gefunden", 26)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	var l := Glass.label("%s, eine Monatskarte und ein Foto mit Hund. Wer sie abgibt, bekommt Finderlohn: am Büdchen, an einer Ladenkasse oder bei der Streife." % euro(cent), 15, Glass.DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 380.0
	box.add_child(l)
	box.add_child(game.menus.button("Geld behalten (%s)" % euro(cent), func() -> void:
		keep_wallet()
		game.menus.close(), 17))
	box.add_child(game.menus.button("Einstecken und abgeben", func() -> void: game.menus.close(), 17))
	if not game.menus.open_custom("find_wallet", box, 430.0):
		game.hud.toast("Geldbörse eingesteckt. Gib sie am Büdchen oder bei der Streife ab.", "info")


func keep_wallet() -> void:
	if wallet <= 0:
		return
	var cent := wallet
	wallet = 0
	_earn(cent)
	game.hud.toast("%s eingesteckt. Hoffentlich hat das niemand gesehen." % euro(cent), "gain")
	GameState.add_attention(B.WALLET_KEEP_ATTENTION)
	audio.play_at("note", game.player_pos(), -2.0)
	Events.send("find_wallet", {"returned": false, "where": ""})


## Abgeben: Finderlohn (fest aus dem Betrag), und die Streife schaut etwas freundlicher.
func return_wallet(where: String) -> void:
	if wallet <= 0:
		return
	var share := clampf(inverse_lerp(B.WALLET_CASH[0], B.WALLET_CASH[1], wallet), 0.0, 1.0)
	var reward := int(lerpf(B.WALLET_REWARD[0], B.WALLET_REWARD[1], share) / 50.0) * 50
	wallet = 0
	_earn(reward)
	GameState.set_attention(maxf(0.0, GameState.attention - (B.WALLET_RETURN_ATTENTION if where == "police" else B.WALLET_SHOP_ATTENTION)))
	game.hud.toast(("Danke, sagt der Beamte. Finderlohn %s." if where == "police" else "Die gehört einer Stammkundin! Finderlohn %s.") % euro(reward), "gain")
	audio.play_at("coin", game.player_pos(), 0.0)
	Events.send("find_wallet", {"returned": true, "where": where})


func pfand_cent() -> int:
	var sum := 0
	for c in pfand:
		sum += int(c)
	return sum


func return_pfand() -> int:
	var sum := pfand_cent()
	if sum <= 0:
		return 0
	var n := pfand.size()
	pfand.clear()
	_earn(sum)
	audio.play_at("coin", game.player_pos(), 0.0)
	game.hud.toast("%d Stück Pfand abgegeben: +%s" % [n, euro(sum)], "gain")
	Events.send("finds_pfand", {"cent": sum})
	return sum


func near_kiosk() -> bool:
	return game.kiosk != null and PhysProps._flat_d2(game.player.global_position, game.kiosk.global_position) < 4.2 * 4.2


func near_officer() -> bool:
	if GameState.attention >= 60.0:
		return false                      # wer gesucht wird, spricht keine Streife an
	for o in get_tree().get_nodes_in_group("officers"):
		var n := o as Node3D
		if n != null and n.visible and PhysProps._flat_d2(game.player.global_position, n.global_position) < B.DESK_RANGE * B.DESK_RANGE:
			return true
	return false


## Kaufmenü eines Ladens (Ereignis `shop_menu` aus `shop_system.open_buy`): Pfand und Fundsachen gehen auch an der Kasse.
func _on_shop_menu(d: Dictionary) -> void:
	var add: Callable = d["add"]
	if not pfand.is_empty() and String(d.get("kind", "")) in ["kiosk", "supermarkt", "getraenke"]:
		add.call("Pfand abgeben (%s)" % euro(pfand_cent()), func() -> void: return_pfand())
	if wallet > 0:
		add.call("Gefundene Geldbörse abgeben", func() -> void: return_wallet("shop"))


static func name_of(f: Dictionary) -> String:
	match String(f["kind"]):
		"coin": return "Münze"
		"note": return "%d-Euro-Schein" % floori(int(f["cent"]) / 100.0)
		"pfand": return "Pfandflasche" if String(f["model"]).begins_with("bottle") else "Pfanddose"
		"stub": return "Joint-Stummel"
		"lighter": return "Feuerzeug"
		"wallet": return "Geldbörse"
	return "Fundstück"


static func euro(cent: int) -> String:
	if cent < 100:
		return "%d Cent" % cent
	if cent % 100 == 0:
		return "%d €" % floori(cent / 100.0)
	return "%d,%02d €" % [floori(cent / 100.0), cent % 100]


# ---------------------------------------------------------------------------------------------------- Anzeige

func _make_hint() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 13
	add_child(layer)
	_hint = Glass.label("", 16)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.offset_top += 46.0                 # dieselbe Zeile wie der Hinweis der Aktionen (nie beide zugleich)
	_hint.offset_bottom += 46.0
	layer.add_child(_hint)


func _update_hint() -> void:
	var o := offer()
	var text: String = "" if o[0] == "" else o[o.size() - 1]
	if text != _hint_text:
		_hint_text = text
		_hint.text = text


# ---------------------------------------------------------------------------------------------------- Ereignisse, Spielstand

func _on_weather(d: Dictionary) -> void:
	bodies.wind = float(d.get("wind", bodies.wind))
	bodies.wet = maxf(float(d.get("wet", 0.0)), float(d.get("rain", 0.0)))
	M.set_wetness(clampf(float(d.get("wet", 0.0)), 0.0, 1.0))


func _put_here(kind: String, model: String, cent: int, text: String) -> String:
	var p: Vector3 = game.player.global_position - game.player.global_transform.basis.z * 1.3
	var y: float = ground.height(p.x, p.z) if ready_to_run else -99.0
	if y < -1.0:
		return "Hier ist kein Boden"
	pickups.add_extra(kind, model, cent, Vector3(p.x, y + 0.004, p.z))
	return text


func _on_cheats(d: Dictionary) -> void:
	for e in [["Münze vor dir", "coin", "coin_eur", 200, "Eine Münze liegt vor dir"], ["Schein vor dir", "note", "note20", 2000, "Ein Schein liegt vor dir"],
			["Pfandflasche vor dir", "pfand", "bottle_pet", 25, "Eine Pfandflasche liegt vor dir"], ["Geldbörse vor dir", "wallet", "wallet", 4200, "Eine Geldbörse liegt vor dir"]]:
		d["add"].call("Fundsachen", e[0], _put_here.bind(e[1], e[2], e[3], e[4]))
	d["add"].call("Fundsachen", "Feuerzeug und Stummel", func() -> String:
		lighter = true
		stubs += B.STUBS_WITH_LIGHTER
		_roll()
		return "Feuerzeug eingesteckt, Joint gedreht", true)
	d["add"].call("Fundsachen", "10 Pfandflaschen", func() -> String:
		for i in 10:
			if pfand.size() < B.PFAND_MAX:
				pfand.append(25)
		return "Pfand in der Tüte: %s" % euro(pfand_cent()), true)
	d["add"].call("Fundsachen", "Müllabfuhr: Säcke an die Straße", func() -> String:
		show_collection_day()
		return "Hier ist jetzt Abfuhrtag")


## Zum Ansehen: Die Gegend zeigt sich wie an ihrem Abfuhrtag (bis zum nächsten Tag).
func show_collection_day() -> void:
	if not ready_to_run:
		return
	var due := plan.collection_day(game.player_pos())
	bodies.reset()
	chunks.set_day(GameState.day, due)
	chunks.rebuild()


func _save() -> Dictionary:
	var ids: Array = pickups.taken.keys().filter(func(k: String) -> bool: return not k.begins_with("x"))
	return {"day": GameState.day, "taken": ids, "pfand": pfand.duplicate(), "stubs": stubs, "lighter": lighter, "wallet": wallet, "cent": found_cent, "count": found_count, "ridden": chunks.ridden.keys()}


func _load(d: Dictionary) -> void:
	pickups.taken.clear()
	pickups.clear()
	bodies.reset()
	chunks.moved.clear()
	chunks.rebuild()
	if d.has("day") and d.get("taken") is Array:
		for k in d["taken"]:
			pickups.taken[String(k)] = true
	chunks.set_day(int(d.get("day", GameState.day)), GameState.weekday)       # weicht der Tag ab, räumt `_process` auf
	chunks.ridden.clear()
	for k in (d["ridden"] if d.get("ridden") is Array else []):
		chunks.ridden[String(k)] = true
		chunks.moved[String(k)] = null                                      # geklaut: Der Platz bleibt heute leer
	pfand = []
	for c in (d["pfand"] if d.get("pfand") is Array else []):
		if pfand.size() < B.PFAND_MAX:
			pfand.append(clampi(int(c), 0, 100))
	stubs = maxi(0, int(d.get("stubs", 0)))
	lighter = bool(d.get("lighter", false))
	wallet = clampi(int(d.get("wallet", 0)), 0, B.WALLET_CASH[1])
	found_cent = int(d.get("cent", 0))
	found_count = int(d.get("count", 0))


func _reset() -> void:
	_load({})
