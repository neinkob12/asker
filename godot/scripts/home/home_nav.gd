class_name HomeNav
extends RefCounted
## Navigationsfläche von Hof und Wohnung (Auftrag 56, Strang `wohnung`): ein Netz aus Rechtecken in lokalen Metern, dazu ein Übergang
## durchs Tor auf den Gehweg der Stadt. Das Netz der Stadt bleibt unverändert; NavPoints kennt diese Fläche nicht, Passanten wandern
## also nie hinein. Nur wer dich verfolgt, findet den Weg.

const EDGE := 0.4                # Die Navigationskarte rastert Ecken auf 0,25 m: Kanten kürzer als das (schräg gerechnet) fallen zusammen


## Begehbare Rechtecke [x0, x1, z0, z1]; alle Schnittkanten liegen mindestens `EDGE` auseinander.
static func rects(home: Dictionary) -> Array:
	var gx := float(home["gate_x"])
	return [
		[gx + 0.5, -5.2, 5.9, 7.7],              # Durchfahrt
		[-5.2, 16.0, 2.0, 9.6],                  # Hof (Räder und Tonnen bleiben frei)
		[0.0, 20.4, 5.9, 12.4],                  # hinten bis zur Garage
		[16.0, 19.0, 2.0, 5.9],                  # vor der Haustür
		[17.7, 19.5, 1.0, 2.0],
		[19.0, 19.5, -4.9, 1.0],                 # Haustür und Treppenhaus
		[19.0, 22.6, -1.6, -1.15],               # Wohnungstür
		[22.6, 24.0, -2.4, -0.4],                # Zimmer
		[24.0, 24.9, -1.6, -1.15],
		[24.45, 24.9, -1.6, 5.4],                # Küchentür, Küche zwischen Zeile und Tisch, geradeaus ins Bad
	]


## `map`: Navigationskarte der Stadt (der Torweg beginnt an ihrem nächsten Punkt auf dem Gehweg).
static func build(root: Node3D, home: Dictionary, map: RID) -> NavigationRegion3D:
	var list := rects(home)
	var xs := {}
	var zs := {}
	for r: Array in list:
		xs[snappedf(r[0], 0.001)] = true
		xs[snappedf(r[1], 0.001)] = true
		zs[snappedf(r[2], 0.001)] = true
		zs[snappedf(r[3], 0.001)] = true
	var ax := xs.keys()
	var az := zs.keys()
	ax.sort()
	az.sort()
	var verts := PackedVector3Array()
	var index := {}
	var nm := NavigationMesh.new()
	var polys: Array = []
	for i in ax.size() - 1:
		for k in az.size() - 1:
			var c := Vector2((ax[i] + ax[i + 1]) * 0.5, (az[k] + az[k + 1]) * 0.5)
			var inside := false
			for r: Array in list:
				if c.x > r[0] and c.x < r[1] and c.y > r[2] and c.y < r[3]:
					inside = true
					break
			if not inside:
				continue
			var poly := PackedInt32Array()
			for p: Vector2i in [Vector2i(i, k), Vector2i(i + 1, k), Vector2i(i + 1, k + 1), Vector2i(i, k + 1)]:
				if not index.has(p):
					index[p] = verts.size()
					verts.append(Vector3(ax[p.x], HomeBalance.FLOOR_Y, az[p.y]))
				poly.append(index[p])
			polys.append(poly)
	nm.cell_size = NavigationServer3D.map_get_cell_size(map)            # muss zur Karte passen, sonst nimmt sie das Netz nicht an
	nm.cell_height = NavigationServer3D.map_get_cell_height(map)
	nm.vertices = verts
	for p: PackedInt32Array in polys:
		nm.add_polygon(p)
	var region := NavigationRegion3D.new()
	region.name = "WohnungNetz"
	region.navigation_mesh = nm
	root.add_child(region)
	var link := NavigationLink3D.new()
	link.name = "Torweg"
	var z := float(home["gate"][0]) + 0.09 + HomeBuilder.FOOT_LEAF * 0.5
	var street := NavPoints.closest(map, root.global_transform * Vector3(float(home["gate_x"]) - 1.3, HomeBuilder.GROUND, z))
	link.start_position = root.global_transform.affine_inverse() * street
	link.end_position = Vector3(float(home["gate_x"]) + 0.9, HomeBuilder.GROUND, z)
	link.bidirectional = true
	root.add_child(link)
	return region
