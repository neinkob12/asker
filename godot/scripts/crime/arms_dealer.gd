class_name ArmsDealer
extends Node
## Der Waffenhändler (Auftrag 54): eine erfundene Figur („Zapp“) in einer ruhigen Seitenstraße. E öffnet ein Fenster:
## Pistole und Munition gegen Schwarzgeld. Der Händler ist kein Passant (Gruppe `arms_dealer`, nicht `pedestrians`), steht still,
## nimmt keinen Schaden und rennt nicht weg. Preise stehen in `WeaponDefs` (price, ammo_price, ammo_pack).

var game: Node
var armory: Armory
var ped: Pedestrian
var _msg: Label
var _info: Label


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
	Events.send("marker_add", {"id": "crime:dealer", "node": ped, "label": CrimeBalance.DEALER_NAME, "kind": "info"})


func interact_hint(_player: Node) -> String:
	if game.menus.is_open():
		return ""
	return "E  Mit %s reden" % CrimeBalance.DEALER_NAME


func interact(_player: Node) -> void:
	open_window()


func open_window() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.add_child(Glass.label(CrimeBalance.DEALER_NAME, 28))
	var l := Glass.label("„Nichts Großes, nur das Nötigste. Bar auf die Hand, nur Schwarzgeld.“", 17)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(380, 56)
	v.add_child(l)
	_info = Glass.label("", 15, Glass.DIM)
	v.add_child(_info)
	var pistol := WeaponDefs.get_def(WeaponDefs.PISTOL)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	var b1: Button = game.menus.button("Pistole  %s" % Glass.euro(float(pistol["price"])), func() -> void: buy_weapon(WeaponDefs.PISTOL))
	b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var b2: Button = game.menus.button("%d Schuss  %s" % [int(pistol["ammo_pack"]), Glass.euro(float(pistol["ammo_price"]))], func() -> void: buy_ammo(WeaponDefs.PISTOL))
	b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(b1)
	hb.add_child(b2)
	v.add_child(hb)
	_msg = Glass.label("", 15, Glass.DANGER)
	v.add_child(_msg)
	var leave: Button = game.menus.button("Tschüss", func() -> void: game.menus.close())
	v.add_child(leave)
	_refresh()
	game.menus.open_custom("arms_dealer", v, 430.0, "right")


func _refresh() -> void:
	if _info == null or not is_instance_valid(_info):
		return
	var s := "Schwarz: %s" % Glass.euro(GameState.dirty)
	if armory.has_weapon(WeaponDefs.PISTOL):
		s += "     Pistole: %d + %d" % [armory.mag(), armory.reserve()]
	_info.text = s


func _say(text: String, good: bool) -> void:
	if _msg == null or not is_instance_valid(_msg):
		return
	_msg.add_theme_color_override("font_color", Glass.MONEY_CLEAN if good else Glass.DANGER)
	_msg.text = text


## Kauft eine Waffe samt vollem Magazin. Gibt {ok, reason} zurück.
func buy_weapon(id: String) -> Dictionary:
	var def := WeaponDefs.get_def(id)
	if armory.has_weapon(id):
		_say("Die hast du schon.", false)
		return {"ok": false, "reason": "owned"}
	if not GameState.spend_dirty(float(def["price"])):
		Sfx.play("deny")
		_say("Dafür fehlt dir Schwarzgeld.", false)
		return {"ok": false, "reason": "money"}
	armory.give(id, -1, CrimeBalance.DEALER_STARTER_RESERVE)
	Sfx.play("buy")
	_say("Gekauft. Q zieht sie, R lädt nach.", true)
	_refresh()
	return {"ok": true, "reason": ""}


func buy_ammo(id: String) -> Dictionary:
	var def := WeaponDefs.get_def(id)
	if not armory.has_weapon(id):
		_say("Erst eine Waffe, dann Munition.", false)
		return {"ok": false, "reason": "noweapon"}
	if int((armory.ammo[id] as Dictionary)["reserve"]) >= int(def["reserve_max"]):
		_say("Mehr kannst du nicht tragen.", false)
		return {"ok": false, "reason": "full"}
	if not GameState.spend_dirty(float(def["ammo_price"])):
		Sfx.play("deny")
		_say("Dafür fehlt dir Schwarzgeld.", false)
		return {"ok": false, "reason": "money"}
	armory.add_ammo(id, int(def["ammo_pack"]))
	Sfx.play("buy")
	_say("Gekauft.", true)
	_refresh()
	return {"ok": true, "reason": ""}
