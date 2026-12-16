class_name MissionLog
extends RefCounted
## Die Fenster des Gerüsts (Auftrag 54): Missions-Übersicht (Tab), Angebot, Gespräch. Gebaut aus den Bausteinen von `Glass`
## und `Menus`; geöffnet über `game.menus.open_custom`. Reine Darstellung, die Daten kommen aus dem System `sys`.


## Missions-Übersicht: laufende Mission mit allen Schritten, Angebote, Erledigtes, Kontakte mit Beziehung.
static func build_log(sys: Node) -> Control:
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	outer.add_child(Glass.label("Missionen", 26))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(500, minf(sys.get_viewport().get_visible_rect().size.y - 240.0, 480.0))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)

	v.add_child(_heading("Laufende Mission"))
	var cur: Dictionary = sys.active_mission()
	if cur.is_empty():
		v.add_child(Glass.label("Keine. Sprich Leute an, die auf der Karte markiert sind.", 15, Glass.DIM))
	else:
		var def: Dictionary = sys.defs[cur["id"]]
		var t := Glass.label(String(def["title"]), 21, GameBalance.COLORS["mission"])
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(t)
		if String(def.get("giver", "")) != "":
			v.add_child(Glass.label("von %s" % sys.contacts.display_name(String(def["giver"])), 14, Glass.DIM))
		var i := 0
		for step in (def["steps"] as Array):
			var mode := CheckMark.Mode.DONE if i < int(cur["step"]) else (CheckMark.Mode.CURRENT if i == int(cur["step"]) else CheckMark.Mode.TODO)
			var txt: String = sys.runner.step_text(step) if i != int(cur["step"]) else String(cur["text"])
			if i == int(cur["step"]) and String(cur["counter"]) != "":
				txt += "  (%s)" % cur["counter"]
			v.add_child(_step_row(mode, txt))
			i += 1

	v.add_child(_heading("Angebote"))
	var offers: Array = sys.offers()
	if offers.is_empty():
		v.add_child(Glass.label("Zurzeit nichts.", 15, Glass.DIM))
	for d in offers:
		var def: Dictionary = d
		v.add_child(Glass.label(String(def["title"]), 17))
		v.add_child(Glass.label("von %s · %s" % [sys.contacts.display_name(String(def.get("giver", ""))), reward_text(sys, def)], 13, Glass.DIM))

	v.add_child(_heading("Erledigt"))
	var any_done := false
	for id in sys.done:
		if sys.defs.has(id):
			any_done = true
			v.add_child(_step_row(CheckMark.Mode.DONE, "%s  (%d×)" % [sys.defs[id]["title"], int(sys.done[id])]))
	if not any_done:
		v.add_child(Glass.label("Noch keine.", 15, Glass.DIM))

	v.add_child(_heading("Kontakte"))
	for id in sys.contacts.ids():
		v.add_child(_contact_row(sys, String(id)))
	outer.add_child(Glass.label("Tab oder Esc schließt", 13, Glass.DIM))
	return outer


static func _heading(text: String) -> Control:
	var l := Glass.label(text.to_upper(), 12, Glass.ACCENT)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_top", 8)
	m.add_child(l)
	return m


static func _step_row(mode: CheckMark.Mode, text: String) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.add_child(CheckMark.new(mode))
	var l := Glass.label(text, 16, Glass.TEXT if mode != CheckMark.Mode.TODO else Glass.DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	return h


## Eine Zeile je Kontakt: Name, Rolle, Beziehung als Balken von -100 bis 100 mit Wort.
static func _contact_row(sys: Node, id: String) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var name := Glass.label(sys.contacts.display_name(id), 17)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(name)
	var rel: int = sys.contacts.relation(id)
	h.add_child(Glass.label("%s (%+d)" % [sys.contacts.relation_word(rel), rel], 14, Glass.DIM))
	v.add_child(h)
	v.add_child(Glass.label(sys.contacts.role_of(id), 13, Glass.DIM))
	v.add_child(RelationBar.new(rel))
	return v


## Beziehungsbalken: Mitte = 0, rechts grün, links rot.
class RelationBar extends Control:
	var value := 0

	func _init(v: int) -> void:
		value = v
		custom_minimum_size = Vector2(0, 8)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.1))
		var mid := size.x * 0.5
		var w := mid * absf(float(value)) / 100.0
		var col := Glass.MONEY_CLEAN if value >= 0 else Glass.DANGER
		draw_rect(Rect2(Vector2(mid if value >= 0 else mid - w, 0), Vector2(w, size.y)), col)
		draw_rect(Rect2(Vector2(mid - 1, 0), Vector2(2, size.y)), Color(1, 1, 1, 0.5))


## "150 € Schwarzgeld · Kalle +10"
static func reward_text(sys: Node, def: Dictionary) -> String:
	var r: Dictionary = def.get("reward", {})
	var parts: Array = []
	if float(r.get("dirty", 0.0)) > 0.0:
		parts.append("%s Schwarzgeld" % Glass.euro(float(r["dirty"])))
	if float(r.get("clean", 0.0)) > 0.0:
		parts.append("%s sauber" % Glass.euro(float(r["clean"])))
	var rel: Dictionary = r.get("relation", {})
	for id in rel:
		parts.append("%s %+d" % [sys.contacts.display_name(String(id)), int(rel[id])])
	return "Lohn: " + (", ".join(parts) if not parts.is_empty() else "keiner")


## Angebot eines Auftraggebers: wer, worum, Lohn, Annehmen oder Später.
static func build_offer(sys: Node, def: Dictionary) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	var giver := String(def.get("giver", ""))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	var who := Glass.label(sys.contacts.display_name(giver), 15, Glass.DIM)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(who)
	if bool(def.get("demo", false)):
		head.add_child(Glass.label("VORFÜHRUNG", 11, Glass.DIM))
	v.add_child(head)
	var title := Glass.label(String(def["title"]), 27, GameBalance.COLORS["mission"])
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(title)
	var text := Glass.label(String(def.get("offer_text", "")), 17)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(470, 0)
	v.add_child(text)
	v.add_child(Glass.label(reward_text(sys, def), 17, Glass.MONEY_DIRTY))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(sys.game.menus.button("Annehmen", func() -> void:
		sys.game.menus.close()
		sys.start_mission(String(def["id"]))))
	row.add_child(sys.game.menus.button("Später", func() -> void: sys.game.menus.close()))
	v.add_child(row)
	return v


## Gespräch mit einer Figur: ihr Satz, die Beziehung, ein Knopf.
static func build_talk(sys: Node, id: String, line: String) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.add_child(Glass.label(sys.contacts.display_name(id), 26))
	var rel: int = sys.contacts.relation(id)
	v.add_child(Glass.label("%s · %s" % [sys.contacts.role_of(id), sys.contacts.relation_word(rel)], 14, Glass.DIM))
	var text := Glass.label(line, 18)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(400, 0)
	v.add_child(text)
	v.add_child(RelationBar.new(rel))
	v.add_child(sys.game.menus.button("Okay", func() -> void: sys.game.menus.close()))
	return v
