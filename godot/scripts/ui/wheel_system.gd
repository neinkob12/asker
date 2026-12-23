extends Node
## Auswahlrad (Auftrag 56, Strang hud, Kurzname `wheel`): Tab halten öffnet es, die Zeit läuft fast nicht mehr, die Maus wählt das Fach,
## das Mausrad blättert, Loslassen nimmt den Eintrag in die Hand. Tab kurz drücken wechselt zur letzten Waffe.
##
## Woher die Einträge kommen: Waffen von selbst aus `WeaponDefs` und dem Besitz (`Armory`), Joints aus dem Spielstand. Alles andere melden
## andere Teile beim Öffnen über das Ereignis `wheel_collect {items: Array, in_car: bool}`; jeder hängt seine Einträge an (Beschreibung und
## Beispiel in godot/docs/hud.md, Abschnitt „Auswahlrad“). Felder eines Eintrags:
##   id, group (Fach aus `WheelBalance.GROUPS`), name, use: Callable; dazu wahlweise count (Text, etwa "12 / 36" oder "×3"), icon (Name aus
##   `HudIcons`) oder weapon (Kennung für die Silhouette) oder shape (`HudIcons.shape_of(modell)`), text (eine Zeile), stats ([[Name, 0..1], …]),
##   active (gerade in der Hand), ok (false = ausgegraut), why (Grund dafür)

const TITLE_FISTS := "Fäuste"

var game: Node
var view: WheelView
var open := false
var groups: Array = []                   # [{id, name, icon, items: []}] in der Reihenfolge des Rads
var picked := 0                          # Fach
var picked_item := {}                    # Fach -> Nummer des Eintrags
var pointer := Vector2.ZERO
var key_time := -1.0                     # Sekunden seit dem Druck auf Tab (Echtzeit), unter 0: nicht gedrückt
var current_id := ""
var previous_id := "fists"
var phone_open := false                 # das Handy (System `deal`) ist auf: Ziffern und Tab gehören ihm
var _slowed := false
var _old_scale := 1.0
var _old_ticks := 60
var _old_mouse := Input.MOUSE_MODE_CAPTURED
var _last_ms := 0


func setup(g: Node) -> void:
	game = g
	name = "System_wheel"
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not WheelBalance.ENABLED:
		return
	var layer := CanvasLayer.new()
	layer.name = "Rad"
	layer.layer = 15
	add_child(layer)
	view = WheelView.new()
	view.sys = self
	layer.add_child(view)
	Controls.add_key("wheel", KEY_TAB, "Tab  halten: Auswahlrad (Maus oder Mausrad wählt, loslassen nimmt) · kurz: letzte Waffe")
	Events.on("wheel_collect", _own_items)
	Events.on("phone_opened", _on_phone.bind(true))
	Events.on("phone_closed", _on_phone.bind(false))
	GameState.died.connect(close.bind(false))


func _exit_tree() -> void:
	Events.off("wheel_collect", _own_items)
	Events.off("phone_opened", _on_phone.bind(true))
	Events.off("phone_closed", _on_phone.bind(false))
	_restore()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and open:
		close(false)


func _on_phone(_d: Dictionary, on: bool) -> void:
	phone_open = on
	if on:
		close(false)


func armory() -> Armory:
	var crime: Variant = game.systems.get("crime")
	return crime.armory if crime != null else null


func in_car() -> bool:
	return String(game.player_mode()) == "car"


## Darf das Rad jetzt aufgehen? Nicht in Fenstern, am Boden, in einer Blende oder auf dem Rad.
func can_open() -> bool:
	return WheelBalance.ENABLED and game.game_ready and not game.menus.is_open() and not game.busy_scene and not GameState.down \
			and String(game.player_mode()) != "bike" and not get_tree().paused and not phone_open


# --- Öffnen und Schließen ---

func open_wheel() -> bool:
	if open or not can_open():
		return false
	collect()
	open = true
	pointer = Vector2.ZERO
	picked = _group_of(current_id)
	for i in groups.size():
		var list: Array = groups[i]["items"]
		var at := 0
		for k in list.size():
			if bool(list[k].get("active", false)):
				at = k
		picked_item[groups[i]["id"]] = at
	_old_scale = Engine.time_scale
	_old_ticks = Engine.physics_ticks_per_second
	_old_mouse = Input.mouse_mode
	_slowed = true
	Engine.time_scale = _old_scale * WheelBalance.TIME_SCALE
	Engine.physics_ticks_per_second = maxi(WheelBalance.SLOW_TICKS, _old_ticks)
	if _old_mouse == Input.MOUSE_MODE_CAPTURED:
		# nicht „captured“: Kamera, Abzug und Fäuste fragen genau das ab und halten so still
		Input.mouse_mode = Input.MOUSE_MODE_CONFINED_HIDDEN
		get_viewport().warp_mouse(get_viewport().get_visible_rect().size * 0.5)
	view.show_wheel(true)
	Sfx.play("cloth", -10.0)
	Events.send("wheel_opened", {})
	return true


## Schließt das Rad; `take` nimmt den gewählten Eintrag.
func close(take := true) -> void:
	key_time = -1.0
	if not open:
		return
	open = false
	_restore()
	view.show_wheel(false)
	var item := selected()
	Events.send("wheel_closed", {})
	if take and not item.is_empty() and can_open():
		use(item)


## Zeit und Maus zurück auf den Stand vor dem Öffnen (auch beim Verlassen des Spiels).
func _restore() -> void:
	if not _slowed:
		return
	_slowed = false
	Engine.time_scale = _old_scale
	Engine.physics_ticks_per_second = _old_ticks
	if Input.mouse_mode == Input.MOUSE_MODE_CONFINED_HIDDEN:          # ein Menü hat sie vielleicht schon freigegeben
		Input.mouse_mode = _old_mouse


## Nimmt einen Eintrag in die Hand bzw. verbraucht ihn. Gibt false zurück, wenn er gerade nicht geht.
func use(item: Dictionary) -> bool:
	if not bool(item.get("ok", true)):
		if String(item.get("why", "")) != "":
			game.hud.toast(String(item["why"]), "warn")
		Sfx.play("deny", -6.0)
		return false
	var cb: Variant = item.get("use")
	if cb is Callable and (cb as Callable).is_valid():
		(cb as Callable).call()
	return true


## Tab kurz: zurück zu dem, was vorher in der Hand war (Waffe und Fäuste zählen beide).
func swap_last() -> bool:
	var a := armory()
	if a == null or not can_open():
		return false
	_track()
	var to := previous_id
	if to == a.current or (to != WeaponDefs.FISTS and not a.has_weapon(to)):
		to = WeaponDefs.FISTS if a.armed() else a.last_used
	if in_car() and to != WeaponDefs.FISTS and not ActionsBalance.DRIVEBY_ALLOWED.has(to):
		return false
	if to == WeaponDefs.FISTS:
		a.holster()
	else:
		a.draw(to)
	_track()
	return true


func _track() -> void:
	var a := armory()
	if a != null and a.current != current_id:
		if current_id != "":
			previous_id = current_id
		current_id = a.current


# --- Einträge ---

func collect() -> void:
	_track()
	var list: Array = []
	Events.send("wheel_collect", {"items": list, "in_car": in_car()})
	groups = []
	for g in WheelBalance.GROUPS:
		var items: Array = []
		for it in list:
			if it is Dictionary and String((it as Dictionary).get("group", "")) == g["id"]:
				items.append(it)
		groups.append({"id": g["id"], "name": g["name"], "icon": g["icon"], "items": items})


## Eigene Einträge: Hände, Waffen, Wurfdinge, Joints.
func _own_items(d: Dictionary) -> void:
	var items: Array = d["items"]
	var car: bool = d.get("in_car", false)
	var a := armory()
	if a != null:
		items.append({"id": "fists", "group": "fists", "name": TITLE_FISTS if not car else "Hände ans Lenkrad", "icon": "fist", "active": not a.armed(),
				"text": "Waffe wegstecken", "use": a.holster})
		for id in a.owned_list():
			items.append(_weapon_item(a, String(id), car))
	var actions: Variant = game.systems.get("actions")
	if actions != null and actions.throwing != null and not car:
		var t: Node = actions.throwing
		var counts := {}
		for k in t.carried:
			counts[k] = int(counts.get(k, 0)) + 1
		for k in counts:
			var kind := String(k)
			items.append({"id": "throw:%s" % kind, "group": "throw", "name": t.kind_name(kind), "icon": String(HudIcons.THROW.get(kind, "box")), "count": "×%d" % int(counts[k]),
					"text": "Linke Maustaste halten, loslassen wirft", "active": a != null and not a.armed() and t.held_kind() == kind, "use": _take_throwable.bind(t, kind)})
	var joints := GameState.joints
	items.append({"id": "joint", "group": "consume", "name": "Joint", "icon": "joint", "count": "×%d" % joints, "ok": joints > 0 and not car,
			"why": "Kein Joint mehr." if joints <= 0 else "Nicht am Steuer.", "text": "Rauchen: +%d Gesundheit" % int(WheelBalance.JOINT_HEAL), "use": smoke})


func _weapon_item(a: Armory, id: String, car: bool) -> Dictionary:
	var def := WeaponDefs.get_def(id)
	var out := {"id": id, "name": String(def.get("name", id)), "weapon": id, "active": a.current == id, "text": String(def.get("blurb", "")), "use": a.draw.bind(id),
			"ok": not car or ActionsBalance.DRIVEBY_ALLOWED.has(id), "why": "Geht nicht aus dem Fenster."}
	if WeaponDefs.is_fist(id):                       # Schlagring: schlägt mit der Faust, zählt als Nahkampf
		out["group"] = "melee"
		out["stats"] = [["Schaden", float(def.get("damage", 0.0)) / WheelBalance.FULL_DAMAGE], ["Tempo", 0.7], ["Reichweite", 1.4 / WheelBalance.FULL_REACH]]
		return out
	if WeaponDefs.is_melee(id):
		var m: Dictionary = def.get("melee", {})
		out["group"] = "melee"
		out["stats"] = [["Schaden", float(def.get("damage", 0.0)) / WheelBalance.FULL_DAMAGE],
				["Tempo", 1.0 / maxf(float(m.get("cooldown", 0.6)), 0.05) / 4.0], ["Reichweite", float(m.get("reach", 1.5)) / WheelBalance.FULL_REACH]]
		return out
	out["group"] = "shotgun" if def.has("pellets") else ("smg" if bool(def.get("auto", false)) else "handgun")
	out["count"] = "%d / %d" % [int((a.ammo.get(id, {}) as Dictionary).get("mag", 0)), a.reserve_of(WeaponDefs.ammo_kind_of(id))]
	out["stats"] = [["Schaden", float(def.get("damage", 0.0)) * float(def.get("pellets", 1)) / WheelBalance.FULL_DAMAGE],
			["Tempo", 1.0 / maxf(float(def.get("fire_interval", 0.5)), 0.05) / WheelBalance.FULL_RATE], ["Reichweite", float(def.get("range", 20.0)) / WheelBalance.FULL_RANGE]]
	return out


## Holt ein getragenes Ding nach vorn und steckt die Waffe weg; geworfen wird wie immer mit der linken Maustaste.
func _take_throwable(t: Node, kind: String) -> void:
	var a := armory()
	if a != null:
		a.holster()
	var at := (t.carried as Array).rfind(kind)
	if at >= 0:
		(t.carried as Array).remove_at(at)
		(t.carried as Array).append(kind)


## Joint im Stehen rauchen: kostet einen, jeder Zug bringt seinen Teil der Gesundheit. Wer abbricht, bekommt nur die Züge, die er getan hat.
func smoke() -> bool:
	if GameState.joints <= 0 or GameState.down or game.player.hands.smoke.active():
		return false
	var a := armory()
	if a != null:
		a.holster()
	GameState.joints -= 1
	var hands: Hands = game.player.hands
	if not hands.smoke.dragged.is_connected(_on_drag):
		hands.smoke.dragged.connect(_on_drag)
		hands.smoke.ended.connect(func(_complete: bool) -> void: _healing = false)
	if hands.start_smoke("stand") > 0.0:
		_healing = true
	else:
		GameState.heal(WheelBalance.JOINT_HEAL)
	Events.send("joint_smoked", {"pos": game.player_pos()})
	return true


var _healing := false                    # Der laufende Joint kam aus dem Rad (Kippe und Joint am Boden heilen hier nicht)


func _on_drag(_number: int, total: int) -> void:
	if _healing and game.player.hands.smoke.haze and not GameState.down:
		GameState.heal(WheelBalance.JOINT_HEAL / total)


# --- Auswahl ---

func _group_of(item_id: String) -> int:
	for i in groups.size():
		for it in groups[i]["items"]:
			if it["id"] == item_id:
				return i
	return 4


func items_of(group: int) -> Array:
	return groups[group]["items"] if group >= 0 and group < groups.size() else []


func index_of(group: int) -> int:
	return clampi(int(picked_item.get(groups[group]["id"], 0)), 0, maxi(items_of(group).size() - 1, 0))


func selected() -> Dictionary:
	var list := items_of(picked)
	return list[index_of(picked)] if not list.is_empty() else {}


func select_group(i: int) -> void:
	i = posmod(i, groups.size())
	if i != picked:
		picked = i
		Sfx.play("click", -16.0)


## Mausrad: der nächste Eintrag im Fach; am Ende des Fachs geht es im nächsten gefüllten Fach weiter.
func scroll(step: int) -> void:
	var list := items_of(picked)
	var at := index_of(picked) + step
	if at >= 0 and at < list.size():
		picked_item[groups[picked]["id"]] = at
		Sfx.play("click", -14.0)
		return
	for k in range(1, groups.size() + 1):
		var g := posmod(picked + step * k, groups.size())
		var n := items_of(g).size()
		if n > 0:
			picked_item[groups[g]["id"]] = 0 if step > 0 else n - 1
			pointer = Vector2.ZERO                   # das Rad führt jetzt, nicht mehr die Lage der Maus
			select_group(g)
			return


func move_pointer(rel: Vector2) -> void:
	pointer = (pointer + rel).limit_length(WheelBalance.REACH)
	if pointer.length() >= WheelBalance.DEAD_ZONE:
		select_group(roundi((pointer.angle() + PI * 0.5) / (TAU / groups.size())))


# --- Takt und Eingabe ---

func _process(_delta: float) -> void:
	if game == null or view == null:
		return
	# in Echtzeit, unabhängig von der Zeitlupe
	var now := Time.get_ticks_msec()
	var real := clampf((now - _last_ms) / 1000.0, 0.0, 0.1)
	_last_ms = now
	if not open:
		_track()
	if key_time >= 0.0:
		key_time += real
		if not open and key_time >= WheelBalance.HOLD_SECONDS:
			if not open_wheel():
				key_time = -1.0
	if open and not can_open():
		close(false)
	view.tick(real)


func _input(event: InputEvent) -> void:
	if game == null or view == null or not game.game_ready:
		return
	if event.is_action("wheel"):
		if event.is_action_pressed("wheel") and can_open():
			key_time = 0.0
			_last_ms = Time.get_ticks_msec()
			get_viewport().set_input_as_handled()
		elif event.is_action_released("wheel") and key_time >= 0.0:
			if open:
				close(true)
			else:
				key_time = -1.0
				swap_last()
			get_viewport().set_input_as_handled()
		return
	if not open:
		return
	if event is InputEventMouseMotion:
		move_pointer((event as InputEventMouseMotion).screen_relative / maxf(game.hud.ui_scale, 0.1))
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var b := event as InputEventMouseButton
		if b.pressed and b.button_index == MOUSE_BUTTON_WHEEL_UP:
			scroll(-1)
		elif b.pressed and b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			scroll(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause"):
		close(false)
		get_viewport().set_input_as_handled()
