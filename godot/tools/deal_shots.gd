extends RefCounted
## Die Motive zu `shot_deal.gd`: Handel-System mit einer Attrappe statt des Spiels.

class FakeHands extends Node:
	func start_phone(_t := 0.0) -> void:
		pass
	func stop_phone() -> void:
		pass


class FakePlayer extends Node3D:
	var hands := FakeHands.new()
	var active := true


class FakeGame extends Node:
	var game_ready := true
	var busy_scene := false
	var systems := {}
	var player := FakePlayer.new()
	var menus: Menus
	var hud: Hud
	var current_vehicle: Variant = null
	func player_mode() -> String:
		return ""


class FakeSystem extends "res://scripts/deal/deal_system.gd":
	func _process(_d: float) -> void:
		pass
	func where() -> Vector3:
		return Vector3(-4, 0, 20)
	func _ground(p: Vector3) -> Vector3:
		return p


var tree: SceneTree
var dir := ""
var only: PackedStringArray


func run(t: SceneTree, folder: String, names: PackedStringArray) -> void:
	tree = t
	dir = folder
	only = names
	Sfx.enabled = false
	GameState.autosave_enabled = false
	GameState.reset()
	GameState.world_seed = 4242
	GameState.hour = 20.4
	GameState.reputation = 38.0
	GameState.sales_count = 24
	GameState.dirty = 1240.0
	GameState.stock = {"Gras": 34, "Hopfengold": 18, "Platanenharz": 12, "Rosenmontag": 6}
	GameState.regulars = {"1": 4, "3": 2, "6": 5, "8": 3, "12": 1, "17": -1}
	var back := TextureRect.new()                       # abendlicher Verlauf als Hintergrund
	var g := GradientTexture2D.new()
	g.gradient = Gradient.new()
	g.gradient.colors = PackedColorArray([Color(0.13, 0.17, 0.3), Color(0.5, 0.36, 0.3), Color(0.14, 0.13, 0.15)])
	g.gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.fill_to = Vector2(0, 1)
	back.texture = g
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	var layer := CanvasLayer.new()
	layer.layer = -1
	layer.add_child(back)
	tree.root.add_child(layer)
	var game := FakeGame.new()
	game.menus = Menus.new()
	tree.root.add_child(game)
	game.add_child(game.menus)
	game.add_child(game.player)
	var sys := FakeSystem.new()
	sys.game = game
	sys.orders.market = sys.market
	sys.market.reset()
	sys.orders.reset()
	sys.jobs.reset()
	for id in Suppliers.DEFS:
		sys.sup_pos[id] = Vector3(float(Suppliers.def(id)["x"]), 0, float(Suppliers.def(id)["z"]))
	for id in Corners.DROPS:
		sys.drop_pos[id] = Vector3(float(Corners.DROPS[id]["x"]), 0, float(Corners.DROPS[id]["z"]))
	for c in Corners.DEFS:
		var meets: Array = Corners.def(c)["meets"]
		for i in meets.size():
			sys.meet_pos["%s:%d" % [c, i]] = Vector3(float(meets[i][1]), 0, float(meets[i][2]))
	game.add_child(sys)
	sys.phone = DealPhone.new()
	sys.phone.sys = sys
	sys.add_child(sys.phone)
	var strip := OrderStrip.new()
	strip.sys = sys
	game.hud = Hud.new()
	game.add_child(game.hud)
	game.hud.slot_feed.add_child(strip)

	Suppliers.state("hein")["trust"] = 3
	Suppliers.state("mirella")["met"] = true
	Suppliers.state("mirella")["trust"] = 2
	Suppliers.state("linden")["hint"] = 1
	sys.market.heat["severin"] = 70.0
	sys.market.start_rumor()
	var a: Dictionary = sys.orders.new_order(1)
	sys.orders.counter(int(a["id"]), roundf(DealOrders.total(a) * 1.2))
	for i in 80:
		sys.orders.tick(0.1)
	var b: Dictionary = sys.orders.new_order(6)
	sys.orders.accept(int(b["id"]))
	for i in 60:
		sys.orders.tick(0.1)
	sys.orders.new_order(8)
	sys.orders.say("n:info", sys.market.rumor_text())
	sys.orders.note_sale(1, 5, "Gras", 58.0)
	sys.orders.note_sale(1, 4, "Hopfengold", 64.0)
	sys.orders.order_goods("hein", {"Gras": 50})
	sys.orders.maybe_hint(6, 1.0)
	sys.jobs.refresh(sys.where(), [{"cid": 13, "sum": 60.0, "status": "job"}])
	sys._marks = {"sup:hein": "Hein", "sup:mirella": "Mirella", "order:%d" % int(b["id"]): "x"}
	strip.refresh()

	# Hein und die anderen Lieferanten
	for id in ["hein", "pfoertner", "bo"]:
		if not want(id):
			continue
		Suppliers.state(id)["met"] = true
		game.menus.open_shop(null, id)
		await frames(3)
		if id == "hein":
			game.menus.shop.set_grams("Gras", 60)
			game.menus.shop.set_grams("Veedelsmische", 20)
		await save(id)
		game.menus.close()
		await frames(8)
	# Verhandlung in vier Stationen
	for v in [["verhandlung", 1], ["verhandlung_gegen", 8], ["verhandlung_sauer", 14], ["zu_wenig_geld", 4], ["uebergabe", 6]]:
		if not want(v[0]):
			continue
		var cid := int(v[1])
		var c := TradeSession.make_customer(cid, 3, 11.0, "Hopfengold" if cid == 8 else "Gras")
		c["twist"] = "short" if v[0] == "zu_wenig_geld" else ""
		var s := TradeSession.new(c, 11.0)
		if v[0] == "uebergabe":
			s.begin_handover({"sort": "Gras", "grams": 7, "price": 12.0, "punctual": true}, false)
		game.menus.open_trade(s, null)
		await frames(3)
		if v[0] == "verhandlung_gegen":
			game.menus.trade.price_slider.value = s.want() * 1.18
			game.menus.trade.offer()
		elif v[0] == "verhandlung_sauer":
			for i in 2:
				game.menus.trade.price_slider.value = s.want() * 1.35
				game.menus.trade.offer()
		elif v[0] == "zu_wenig_geld":
			game.menus.trade.price_slider.value = s.want()
			game.menus.trade.offer()
		await save(String(v[0]))
		game.menus.session = null
		game.menus.close()
		await frames(8)
	if want("meldung"):
		strip.ping("Mehmet", "Hey, hast du 6 g Gras? An der Bottmühle, 21:30. Zahl 70 €.", "c:1")
		await frames(30)
		await save("meldung")
	# Handy
	sys.phone.open("messages")
	await tree.create_timer(0.4).timeout
	for p in [["chats", "messages", ""], ["chat_anfrage", "messages", "c:8"], ["chat_gegenangebot", "messages", "c:8"], ["chat_sorte", "messages", "c:8"],
			["chat_verabredet", "messages", "c:6"], ["leute", "contacts", ""], ["kontakt", "contacts", "1"], ["ware", "suppliers", ""],
			["ware_hein", "suppliers", "hein"], ["jobs", "jobs", ""], ["karte", "map", ""]]:
		if not want(p[0]):
			continue
		sys.phone.show_app(p[1], p[2])
		if p[0] == "chat_gegenangebot":
			sys.phone._set_mode("counter")
		elif p[0] == "chat_sorte":
			sys.phone._set_mode("sort")
		elif p[0] == "ware_hein":
			sys.phone._shop.set_grams("Gras", 50)
		await frames(6)
		await save(String(p[0]))


func want(n: String) -> bool:
	return only.is_empty() or only.has(n)


func frames(n: int) -> void:
	for i in n:
		await tree.process_frame


func save(n: String) -> void:
	await frames(4)
	await RenderingServer.frame_post_draw
	tree.root.get_texture().get_image().save_png(dir.path_join(n + ".png"))
	print("Bild ", n)
