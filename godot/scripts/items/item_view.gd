class_name ItemView
extends MeshInstance3D
## Bild eines Gegenstands in der Welt (Auftrag 58): nah das feine Netz, ab `ItemLook.NEAR` und auf der Grafikstufe niedrig das einfache
## (`<name>_fern`, dieser Knoten selbst), ausgeschaltet das alte. Hört auf den Schalter „Neue Gegenstände“.

var key := ""
var old_mesh: Mesh
var old_material: Material


## `name_of` = Netz in gegenstaende.glb, `old` und `old_mat` = das Bild von früher (für den Schalter).
static func create(name_of: String, old: Mesh, old_mat: Material = null, shadow := false) -> ItemView:
	var v := ItemView.new()
	v.key = name_of
	v.old_mesh = old
	v.old_material = old_mat
	v.name = "Bild"
	v.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	v.add_to_group(ItemLook.GROUP)
	v.item_look_changed(true)
	return v


func item_look_changed(_rebuild: bool) -> void:
	var on := ItemLook.on or old_mesh == null             # ohne altes Bild bleibt es beim neuen
	var far := ItemLook.mesh(key + "_fern")
	var fine := on and far != null and not ItemLook.simple()
	mesh = (far if far != null else ItemLook.mesh(key)) if on else old_mesh
	material_override = ItemLook.solid() if on else old_material
	visibility_range_begin = ItemLook.NEAR if fine else 0.0
	var near := get_node_or_null("Nah") as MeshInstance3D
	if near == null and fine:
		near = MeshInstance3D.new()
		near.name = "Nah"
		near.mesh = ItemLook.mesh(key)
		near.material_override = ItemLook.solid()
		near.cast_shadow = cast_shadow
		near.visibility_range_end = ItemLook.NEAR
		add_child(near)
	if near != null:
		near.visible = fine
