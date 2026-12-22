class_name ArmsDealer
extends Node
## Der Waffenhändler (Auftrag 54, Sortiment in Auftrag 55): eine erfundene Figur („Zapp“) in einer ruhigen Seitenstraße. E öffnet
## ein Fenster mit der Liste aller Waffen und der Munition je Art, bezahlt wird mit Schwarzgeld. Der Händler ist kein Passant
## (Gruppe `arms_dealer`, nicht `pedestrians`), steht still, nimmt keinen Schaden und rennt nicht weg.
## Nicht jeden Tag steht alles im Angebot (`stock_for(day)`, Tageswechsel über `GameState.day`, fester Samen); die Pistole und
## die Munition gibt es immer. Preise stehen in `WeaponDefs` (price) bzw. `WeaponDefs.AMMO_KINDS` (price je Packung).

var game: Node
var armory: Armory
var ped: Pedestrian
var _msg: Label
var _info: Label
var _list: VBoxContainer
var _stock_cache := {}                    # Tag -> Array der Waffen im Angebot


func setup(g: Node, a: Armory, pos: Vector3 = CrimeBalance.DEALER_POS) -> void:
	game = g
	armory = a
	ped = Pedestrian.new()
	ped.name = CrimeBalance.DEALER_NAME
	game.add_child(ped)
	ped.setup(CrimeBalance.DEALER_SEED, {}, "civil")
	ped.remove_from_group("pedestrians")
	ped.add_to_group("arms_dealer")
	var map: RID = game.peds.region.get_world_3d().navigation_map if game.peds != null and game.peds.region != null else RID()
	ped.global_position = NavigationServer3D.map_get_closest_point(map, pos) if map.is_valid() else pos
	ped.stand_still(false)
	ped.set_meta("interactable", self)
	# Auf der Karte zu finden (das Gerüst zeigt den Marker; ohne Gerüst hört niemand zu)
	Events.send("marker_add", {"id": "crime:dealer", "node": ped, "label": CrimeBalance.DEALER_NAME, "kind": "info", "icon": "gun_shop"})      # Auftrag 56: Symbol


func interact_hint(_player: Node) -> String:
	if game.menus.is_open():
		return ""
	return "E  Mit %s reden" % CrimeBalance.DEALER_NAME


func interact(_player: Node) -> void:
	open_window()


# --- Sortiment ---

## Die Waffen, die an diesem Spieltag im Angebot sind (Reihenfolge der Auswahl). Die Pistole ist immer da, von den übrigen
## kommt jede mit `DEALER_STOCK_CHANCE`, mindestens `DEALER_MIN_EXTRA`; der Samen hängt nur vom Tag ab.
func stock_for(day: int) -> Array:
	if _stock_cache.has(day):
		return _stock_cache[day]
	var all := WeaponDefs.for_sale()
	var out: Array = all
	if ArmsBalance.DEALER_ROTATION_ENABLED:
		var rng := RandomNumberGenerator.new()
		rng.seed = ArmsBalance.DEALER_STOCK_SEED + day * 7919
		var extras: Array = []
		for id in all:
			if not (ArmsBalance.DEALER_PISTOL_ALWAYS and id == WeaponDefs.PISTOL):
				extras.append(id)
		var chosen: Array = []
		for id in extras:
			if rng.randf() < ArmsBalance.DEALER_STOCK_CHANCE:
				chosen.append(id)
		var guard := 0
		while chosen.size() < mini(ArmsBalance.DEALER_MIN_EXTRA, extras.size()) and guard < 40:
			guard += 1
			var pick: String = extras[rng.randi() % extras.size()]
			if not chosen.has(pick):
				chosen.append(pick)
		out = []
		for id in all:
			if chosen.has(id) or (ArmsBalance.DEALER_PISTOL_ALWAYS and id == WeaponDefs.PISTOL):
				out.append(id)
	_stock_cache[day] = out
	return out


func in_stock(id: String, day := -1) -> bool:
	return stock_for(GameState.day if day < 0 else day).has(id)


# --- Fenster ---

func open_window() -> void:
	if game.menus.is_open():
		return                                    # ein Fenster ist schon offen (sonst blieben die neuen Knoten ohne Eltern liegen)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.add_child(Glass.label(CrimeBalance.DEALER_NAME, 28))
	var l := Glass.label("„Nichts Großes, nur das Nötigste. Bar auf die Hand, nur Schwarzgeld. Heute habe ich, was da steht.“", 16)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(500, 44)
	v.add_child(l)
	_info = Glass.label("", 15, Glass.DIM)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_info)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 6)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Die Liste scrollt, wenn das Fenster klein ist: Überschrift und „Tschüss“ bleiben im Bild
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var view_h := float(game.get_viewport().get_visible_rect().size.y)
	scroll.custom_minimum_size = Vector2(0, clampf(view_h - ArmsBalance.DEALER_CHROME, 140.0, ArmsBalance.DEALER_LIST_MAX))
	scroll.add_child(_list)
	v.add_child(scroll)
	_msg = Glass.label("", 15, Glass.DANGER)
	v.add_child(_msg)
	var leave: Button = game.menus.button("Tschüss", func() -> void: game.menus.close())
	v.add_child(leave)
	_rebuild()
	game.menus.open_custom("arms_dealer", v, 560.0, "right")


## Baut die Zeilen neu: erst die Waffen (Name, Kurzbeschreibung, Preis oder Hinweis), dann die Munition je Art.
func _rebuild() -> void:
	if _list == null or not is_instance_valid(_list):
		return
	for c in _list.get_children():
		c.queue_free()
	_list.add_child(Glass.label("Waffen", 14, Glass.DIM))
	for id in WeaponDefs.for_sale():
		_list.add_child(_weapon_row(String(id)))
	_list.add_child(Glass.label("Munition", 14, Glass.DIM))
	for kind in WeaponDefs.AMMO_ORDER:
		_list.add_child(_ammo_row(String(kind)))
	_refresh()


func _row(title: String, sub: String, btn_text: String, enabled: bool, cb: Callable) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(Glass.label(title, 17))
	var s := Glass.label(sub, 12, Glass.DIM)
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.custom_minimum_size = Vector2(300, 0)
	left.add_child(s)
	h.add_child(left)
	var b: Button = game.menus.button(btn_text, cb)
	b.custom_minimum_size = Vector2(150, 0)
	b.disabled = not enabled
	h.add_child(b)
	return h


func _weapon_row(id: String) -> Control:
	var def := WeaponDefs.get_def(id)
	var title := String(def["name"])
	var sub := String(def.get("blurb", ""))
	if armory.has_weapon(id):
		return _row(title, "Im Besitz.", "Im Besitz", false, func() -> void: pass)
	if not in_stock(id):
		return _row(title, "Heute nicht im Angebot.", "Ausverkauft", false, func() -> void: pass)
	return _row(title, sub, "Kaufen  %s" % Glass.euro(float(def["price"])), true, func() -> void: buy_weapon(id))


func _ammo_row(kind: String) -> Control:
	var info := WeaponDefs.kind_info(kind)
	var title := "%s  ×%d" % [String(info["name"]), int(info["pack"])]
	var have := armory.reserve_of(kind)
	var sub := "In der Reserve: %d von %d." % [have, int(info["reserve_max"])] if armory.uses_kind(kind) else "Du hast keine Waffe dafür."
	return _row(title, sub, "Kaufen  %s" % Glass.euro(float(info["price"])), armory.uses_kind(kind), func() -> void: buy_ammo(kind))


func _refresh() -> void:
	if _info == null or not is_instance_valid(_info):
		return
	var s := "Schwarz: %s" % Glass.euro(GameState.dirty)
	for kind in WeaponDefs.AMMO_ORDER:
		if armory.uses_kind(String(kind)):
			s += "     %s: %d" % [WeaponDefs.kind_name(String(kind)), armory.reserve_of(String(kind))]
	_info.text = s


func _say(text: String, good: bool) -> void:
	if _msg == null or not is_instance_valid(_msg):
		return
	_msg.add_theme_color_override("font_color", Glass.MONEY_CLEAN if good else Glass.DANGER)
	_msg.text = text


## Kauft eine Waffe samt vollem Magazin. Gibt {ok, reason} zurück (`reason`: owned, stock, money, unknown).
func buy_weapon(id: String) -> Dictionary:
	if not WeaponDefs.allowed(id) or float(WeaponDefs.get_def(id).get("price", 0.0)) <= 0.0:
		return {"ok": false, "reason": "unknown"}
	var def := WeaponDefs.get_def(id)
	if armory.has_weapon(id):
		_say("Die hast du schon.", false)
		return {"ok": false, "reason": "owned"}
	if not in_stock(id):
		_say("Die habe ich heute nicht da.", false)
		return {"ok": false, "reason": "stock"}
	if not GameState.spend_dirty(float(def["price"])):
		Sfx.play("deny")
		_say("Dafür fehlt dir Schwarzgeld.", false)
		return {"ok": false, "reason": "money"}
	armory.give(id, -1, CrimeBalance.DEALER_STARTER_RESERVE)
	Sfx.play("buy")
	_say("Gekauft. Q zieht sie, die Tasten 1 bis 6 wählen." if WeaponDefs.is_ranged(id) else "Gekauft. Q zieht sie, linke Maustaste schlägt zu.", true)
	_rebuild()
	return {"ok": true, "reason": ""}


## Kauft eine Packung Munition. `what` ist eine Waffe (dann ihre Art) oder eine Munitionsart.
func buy_ammo(what: String) -> Dictionary:
	var kind := what if WeaponDefs.AMMO_KINDS.has(what) else WeaponDefs.ammo_kind_of(what)
	if kind == "":
		return {"ok": false, "reason": "unknown"}
	var info := WeaponDefs.kind_info(kind)
	if not armory.uses_kind(kind):
		_say("Erst eine Waffe, dann Munition.", false)
		return {"ok": false, "reason": "noweapon"}
	if armory.reserve_of(kind) >= int(info["reserve_max"]):
		_say("Mehr kannst du nicht tragen.", false)
		return {"ok": false, "reason": "full"}
	if not GameState.spend_dirty(float(info["price"])):
		Sfx.play("deny")
		_say("Dafür fehlt dir Schwarzgeld.", false)
		return {"ok": false, "reason": "money"}
	armory.add_ammo(kind, int(info["pack"]))
	Sfx.play("buy")
	_say("Gekauft.", true)
	_rebuild()
	return {"ok": true, "reason": ""}
