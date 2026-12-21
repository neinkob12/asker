class_name FoundWeapon
extends Node3D
## Eine Nahkampfwaffe, die auf der Straße liegt (Auftrag 56): Latte, Brechstange, Schlagring. E nimmt sie (`ActionThrow.take_found`,
## Ereignis `weapon_found`). Nur ein Bild, kein Körper; Gruppe `found_weapons`.

var weapon := ""
var spot := ""                    # Kennung der Fundstelle (Spielstand: schon mitgenommen)


static func create(id: String, at_spot := "") -> FoundWeapon:
	var f := FoundWeapon.new()
	f.weapon = id
	f.spot = at_spot
	f.name = "Fund_" + id
	f.add_to_group("found_weapons")
	var model := WeaponModels.build(id)
	if model != null:
		model.rotation = Vector3(PI * 0.5, 0, 0) if id != WeaponDefs.KNUCKLES else Vector3(-PI * 0.5, 0, 0)     # flach auf dem Boden
		f.add_child(model)
		for n in model.find_children("*", "GeometryInstance3D", true, false):
			(n as GeometryInstance3D).visibility_range_end = 35.0
	return f
