class_name BottleView
extends MeshInstance3D
## Bild der Bierflasche (Auftrag 58): nah Glas mit Bier, Etiketten und Kronkorken, ab `ItemLook.NEAR` und auf der Grafikstufe niedrig ein
## einfacher undurchsichtiger Körper (dieser Knoten selbst). Ausgeschaltet zeigt er das alte Netz.

var variant := 0
var _near: Array[MeshInstance3D] = []


static func create(bottle_variant := 0) -> BottleView:
	var v := BottleView.new()
	v.variant = bottle_variant
	v.name = "Bild"
	v.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	v.add_to_group(ItemLook.GROUP)
	v.item_look_changed(true)
	return v


func item_look_changed(_rebuild: bool) -> void:
	var near := ItemLook.on and not ItemLook.simple()
	mesh = ItemLook.mesh("flasche_fern") if ItemLook.on else PhysProps.bottle_mesh(variant)
	material_override = ItemLook.bottle_far(variant) if ItemLook.on else null
	visibility_range_begin = ItemLook.NEAR if near else 0.0
	if near and _near.is_empty():
		for e: Array in [["flasche_papier", ItemLook.solid()], ["flasche_glas", ItemLook.bottle_glass(variant)]]:
			var mi := MeshInstance3D.new()
			mi.name = String(e[0])
			mi.mesh = ItemLook.mesh(e[0])
			mi.material_override = e[1]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = ItemLook.NEAR
			add_child(mi)
			_near.append(mi)
	for mi in _near:
		mi.visible = near
