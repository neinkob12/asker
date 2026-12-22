class_name UndergroundCover
## Lädt das Spiel ohne das System `underground` (Prüfskripte mit `--systems=…`), klaffen am Platz die Öffnungen der Treppen und des Aufzugs.
## Dann liegen hier Bauplatten darüber, auf denen man geht.

const TOP := 0.145                        # knapp über dem Gehweg (0,14)


static func lay(parent: Node3D) -> void:
	var path := "res://data/underground/suedtor.json"
	if not FileAccess.file_exists(path):
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var body := StaticBody3D.new()
	body.name = "Bauplatten"
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.2, 0.21, 0.22)
	steel.roughness = 0.6
	for ring: Array in (data["zones"]["stairs"] as Array) + [data["zones"]["lift"]]:
		var a := Vector2(ring[0][0], ring[0][1])
		var b := Vector2(ring[1][0], ring[1][1])
		var c := Vector2(ring[2][0], ring[2][1])
		var size := Vector3(b.distance_to(c), 0.3, a.distance_to(b))
		var at := Vector3((a.x + c.x) / 2.0, TOP - 0.15, (a.y + c.y) / 2.0)
		var turn := Basis(Vector3.UP, atan2(b.x - a.x, b.y - a.y))
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		shape.transform = Transform3D(turn, at)
		body.add_child(shape)
		var seen := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = size
		seen.mesh = mesh
		seen.material_override = steel
		seen.transform = shape.transform
		body.add_child(seen)
	parent.add_child(body)
