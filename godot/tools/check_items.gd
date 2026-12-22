extends SceneTree
## Prüft die neuen Gegenstände (Auftrag 58), ohne die Stadt, wenige Sekunden:
##   godot --headless --path godot --script tools/check_items.gd
## Netze und Felder, Dreiecke, Schalter alt/neu, Grafikstufe niedrig, Ware je Sorte, Griffe bleiben gleich, Daumen an der Flasche.

var bad := 0


func _initialize() -> void:
	_run.call_deferred()


func ok(v: bool, text: String) -> void:
	print("  OK     " if v else "  FEHLER ", text)
	bad += 0 if v else 1


func _tris(n: Node) -> int:
	var c := 0
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).mesh
		for s in (m.get_surface_count() if m != null else 0):
			var ix: Variant = m.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
			c += (ix as PackedInt32Array).size() / 3 if ix != null else (m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return c


func _run() -> void:
	print("Netze")
	var limits := {"pistole_koerper": 1500, "pistole_schlitten": 1500, "pistole_magazin": 300, "pistole_koerper_fern": 400, "pistole_schlitten_fern": 300, "pistole_magazin_fern": 150,
			"messer": 900, "flasche_glas": 800, "flasche_papier": 400, "flasche_fern": 200, "handy": 1200, "handy_fern": 60, "handy_schirm": 30, "tuete_folie": 450,
			"tuete_verschluss": 120, "ware_bluete": 1000, "ware_harz": 300, "ware_krume": 400,
			"revolver_koerper": 2500, "revolver_trommel": 1900, "revolver_hahn": 200, "flinte_koerper": 3000, "flinte_schaft": 1800, "flinte_verschluss": 150, "mp_koerper": 5000,
			"mp_magazin": 500, "mp_verschluss": 200, "schlaeger": 3000, "brechstange": 1400, "latte": 1000, "schlagring": 2800, "scherbe_rand": 120, "scherbe_glas": 1000,
			"scherbe_einfach": 1000, "dose": 700, "stein": 400, "ziegel": 1300, "kasten": 3800, "geldstapel": 400, "boerse": 1400, "tasche": 2700, "huelse": 160, "geldhand": 60,
			"joint": 200, "zigarette": 200, "dose_fern": 100, "stein_fern": 100, "ziegel_fern": 20, "kasten_fern": 150, "boerse_fern": 40, "tasche_fern": 150}
	for k: String in limits:
		var m := ItemLook.mesh(k)
		if m == null:
			ok(false, k + " fehlt")
			continue
		var a := m.surface_get_arrays(0)
		var fine := m.get_surface_count() == 1
		for v in (a[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			fine = fine and v.is_finite()
		for v in (a[Mesh.ARRAY_NORMAL] as PackedVector3Array):
			fine = fine and v.is_finite() and v.length() > 0.9
		for v in (a[Mesh.ARRAY_TEX_UV2] as PackedVector2Array):
			fine = fine and v.x >= 0.0 and v.x <= 23.0 and absf(v.x - roundf(v.x)) < 0.01
		var t := (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		ok(fine and t <= int(limits[k]), "%s: %d Dreiecke, eine Fläche, Werte gültig" % [k, t])

	print("Waffen")
	for id: String in WeaponModels.IDS:
		ItemLook.on = false
		var a := WeaponModels.build(id)
		ItemLook.on = true
		var b := WeaponModels.build(id)
		var same := true
		for n in a.find_children("*", "Node3D", true, false):
			var o := b.get_node_or_null(a.get_path_to(n)) as Node3D
			same = same and o != null and o.transform.is_equal_approx((n as Node3D).transform) and str(o.get_meta("shapes", "")) == str(n.get_meta("shapes", ""))
		# Das neue Netz füllt den alten Umriss: sonst greifen die Finger in die Luft oder die Mündung sitzt daneben
		for n in a.find_children("*", "MeshInstance3D", true, false):
			var p := b.get_node(a.get_path_to(n)) as MeshInstance3D
			var box := p.mesh.get_aabb()
			for c in p.get_children():
				if c is MeshInstance3D:
					box = box.merge((c as MeshInstance3D).mesh.get_aabb())
			var old := (n as MeshInstance3D).mesh.get_aabb()
			var off := maxf(((box.position - old.position).abs()).length(), ((box.end - old.end).abs()).length())
			if off > 0.04:                                                      # das MP-Magazin steckt jetzt tiefer im Gehäuse
				ok(false, "%s/%s: Umriss weicht %.0f mm ab (%s statt %s)" % [id, n.name, off * 1000.0, box, old])
		ok(same, "%s: Teile, Marker und Griffformen unverändert (%d → %d Dreiecke)" % [id, _tris(a), _tris(b)])
		a.free()
		b.free()
	var gun := ItemLook.police_pistol().get_aabb()
	ok(gun.size.y > 0.18 and gun.size.y < 0.24 and gun.size.x < 0.05, "Dienstpistole: Lauf nach oben, %s m" % str(gun.size.snappedf(0.001)))

	print("Flasche")
	var view: MeshInstance3D = load("res://scripts/items/bottle_view.gd").create(1)
	root.add_child(view)
	ok(view.get_child_count() == 2 and (view.get_child(1) as Node3D).visible and is_equal_approx(view.visibility_range_begin, ItemLook.NEAR), "nah Glas und Papier, ab %d m der einfache Körper" % int(ItemLook.NEAR))
	ItemLook.level_changed(0)
	view.item_look_changed(false)
	ok(not (view.get_child(1) as Node3D).visible and view.visibility_range_begin == 0.0, "Stufe niedrig: nichts Durchsichtiges")
	ItemLook.level_changed(2)
	ItemLook.on = false
	view.item_look_changed(true)
	ok(not (view.get_child(1) as Node3D).visible and view.mesh != ItemLook.mesh("flasche_fern"), "Schalter aus: alte Flasche")
	ItemLook.on = true
	view.item_look_changed(true)
	ok((view.get_child(1) as Node3D).visible and view.get_child_count() == 2, "Schalter an: neue Flasche, nichts doppelt")

	print("Dinge in der Welt")
	for e: Array in [["stein", 0.1], ["dose", 0.12], ["ziegel", 0.065], ["kasten", 0.3], ["tasche", 0.36], ["boerse", 0.03]]:
		var old := BoxMesh.new()
		var it := ItemView.create(e[0], old)
		root.add_child(it)
		var near := it.get_node_or_null("Nah") as MeshInstance3D
		var good := near != null and near.visible and it.mesh == ItemLook.mesh(String(e[0]) + "_fern") and is_equal_approx(it.visibility_range_begin, ItemLook.NEAR)
		good = good and near.mesh.get_aabb().size.y <= float(e[1]) + 0.002
		ItemLook.level_changed(0)
		it.item_look_changed(false)
		good = good and not near.visible and it.visibility_range_begin == 0.0
		ItemLook.level_changed(2)
		ItemLook.on = false                  # ohne Baum in `ItemLook` ruft hier niemand die Gruppe
		it.item_look_changed(true)
		good = good and not near.visible and it.mesh == old
		ItemLook.on = true
		it.item_look_changed(true)
		ok(good and near.visible and it.get_child_count() == 1, "%s: nah fein, fern und niedrig einfach, Schalter in beide Richtungen" % e[0])
		it.free()

	print("Hand")
	var h := Hands.new()
	root.add_child(h)
	await process_frame
	ok(h.is_in_group(ItemLook.GROUP), "Hände hören auf den Schalter")
	for e: Array in [["Gras", "ware_bluete"], ["Platanenharz", "ware_harz"], ["Veedelsmische", "ware_krume"], ["Nachtschicht", "ware_bluete"]]:
		h.start_handover(1.0, true, e[0])
		ok(h.prop_goods.get_node_or_null(String(e[1])) != null and h.prop_goods.get_child_count() == 3, "%s: %s" % e)
	h.start_handover(1.0, true, "gibt es nicht")
	ok(h.prop_goods.get_node_or_null("ware_bluete") != null, "unbekannte Sorte: das Übliche")
	ok((h.get_node("Shell0") as MeshInstance3D).mesh == ItemLook.mesh("huelse") and h.prop_cash.get_child_count() == 1, "Hülse und Geldbündel neu")
	h.set_weapon("broken_bottle")
	ok(h.weapon_node.find_child("Glas", true, false) != null, "abgebrochene Flasche mit Glas")
	ItemLook.level_changed(0)
	h.item_look_changed(false)
	var shard := h.weapon_node.find_child("Glas", true, false) as MeshInstance3D
	ok(shard != null and shard.mesh == ItemLook.mesh("scherbe_einfach"), "Stufe niedrig: Scherbe undurchsichtig")
	ItemLook.level_changed(2)
	h.item_look_changed(false)
	h._remove_weapon()
	h.gun_drawn = false
	var shapes := str(h.prop_shapes)
	h.set_weapon("pistol")
	ItemLook.on = false
	h.item_look_changed(true)
	ok(h.weapon_id == "pistol" and h.prop_goods.get_child_count() == 3 and h.prop_goods.get_node_or_null("tuete_folie") == null, "Schalter aus: Pistole bleibt in der Hand, altes Tütchen")
	ok(str(h.prop_shapes) == shapes, "Griffformen von Handy und Tütchen gleich")
	ItemLook.on = true
	h.item_look_changed(true)
	ok(h.prop_goods.get_node_or_null("tuete_folie") != null and h.weapon_id == "pistol", "Schalter an: alles neu")
	h._remove_weapon()
	h.gun_drawn = false
	h.prop_goods.visible = false
	h.handover_left = 0.0
	h.mode = Hands.Mode.REST
	h.start_carry("bottle", Node3D.new(), CarryBalance.raw_shapes(CarryBalance.SHAPES["bottle"]), {"r": CarryBalance.GRIPS["bottle"]}, CarryBalance.HELD["bottle"])
	h.carry_grab = 1.0
	for i in 60:
		h.update_motion(0.016, 0.0, 0.0, false)
	var deep := 99.0
	for r in h.grip_report():
		deep = float(r["depth_mm"])
	ok(deep < 7.0, "Flasche in der Hand: Finger stecken höchstens %.1f mm im Glas (vorher 18)" % deep)
	print("Alles gut" if bad == 0 else "%d Fehler" % bad)
	quit(0 if bad == 0 else 1)
