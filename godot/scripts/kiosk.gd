class_name Kiosk
extends Node3D
## Das Büdchen: kleiner Kiosk mit offener Luke, Ware in den Regalen, gestreifter Markise und leuchtender Schrift (Auftrag 59). Hein steht davor.
## Nachts leuchtet es warm (echtes Licht). Kollision nur am Gehäuse, damit man drumherum laufen kann.

var light: OmniLight3D
var sign_mat: StandardMaterial3D
var win_mat: StandardMaterial3D


const WALL := Color(0.16, 0.34, 0.33)
const DARK := Color(0.1, 0.11, 0.12)
const TRIM := Color(0.86, 0.68, 0.26)
const WOOD := Color(0.42, 0.27, 0.15)
const GOODS := [Color(0.75, 0.16, 0.14), Color(0.92, 0.86, 0.72), Color(0.16, 0.36, 0.6), Color(0.2, 0.48, 0.26), Color(0.85, 0.55, 0.12), Color(0.35, 0.2, 0.12)]


## Vorderseite (Tresen) zeigt nach −Z des Knotens; `rotation.y` dreht das ganze Büdchen.
func build() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = Vector3(0, 1.25, 0)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(3.0, 2.5, 2.0)
	cs.shape = bs
	body.add_child(cs)
	add_child(body)
	# Rückwand der Luke: leuchtet warm
	win_mat = StandardMaterial3D.new()
	win_mat.albedo_color = Color(0.5, 0.36, 0.2)        # dunkel: Sonst überstrahlt das eigene Licht davor das Fenster
	win_mat.emission_enabled = true
	win_mat.emission = Color(1.0, 0.78, 0.42)
	win_mat.emission_energy_multiplier = 0.3
	var back := MeshInstance3D.new()
	var back_mesh := BoxMesh.new()
	back_mesh.size = Vector3(2.44, 1.04, 0.04)
	back.mesh = back_mesh
	back.material_override = win_mat
	back.position = Vector3(0, 1.56, -0.5)
	add_child(back)
	var b := RoomBatch.new()
	_shell(b)
	_goods(b)
	_outside(b)
	var mi := b.commit(self)
	mi.layers = 1                          # steht draußen: Sonne und Laternen wie alles andere
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# Schrift
	sign_mat = StandardMaterial3D.new()
	var lbl := Label3D.new()
	lbl.text = "BÜDCHEN"
	lbl.font_size = 96
	lbl.pixel_size = 0.0042
	lbl.modulate = Color(1.0, 0.62, 0.2)
	lbl.outline_modulate = Color(0.2, 0.08, 0.0)
	lbl.outline_size = 12
	lbl.shaded = false
	lbl.double_sided = false
	lbl.position = Vector3(0, 2.83, -1.17)
	lbl.rotation.y = PI
	add_child(lbl)
	light = OmniLight3D.new()
	light.position = Vector3(0, 2.1, -2.2)
	light.omni_range = 9.0
	light.light_color = Color(1.0, 0.72, 0.4)
	light.light_energy = 0.0
	add_child(light)


## Gehäuse: Bretterwände mit Eckpfosten, Luke mit Rahmen, Tresen, Dach mit Attika und Schild.
func _shell(b: RoomBatch) -> void:
	b.box(Vector3(3.06, 0.14, 2.06), Vector3(0, 0.07, 0), DARK, 0.0, false)
	b.box(Vector3(2.9, 2.36, 0.08), Vector3(0, 1.32, 0.94), WALL)
	for s: float in [-1.0, 1.0]:
		b.box(Vector3(0.08, 2.36, 1.9), Vector3(s * 1.44, 1.32, 0), WALL)
		b.box(Vector3(0.2, 2.36, 0.1), Vector3(s * 1.33, 1.32, -0.95), WALL)
		b.box(Vector3(0.05, 1.0, 0.5), Vector3(s * 1.235, 1.56, -0.74), WALL.darkened(0.35))          # Laibung der Luke
		for z: float in [-0.97, 0.97]:
			b.box(Vector3(0.1, 2.4, 0.1), Vector3(s * 1.46, 1.32, z), TRIM.darkened(0.25))
		for k in 9:                       # senkrechte Bretterfugen an den Seiten
			b.box(Vector3(0.008, 2.2, 0.012), Vector3(s * 1.482, 1.3, -0.8 + k * 0.2), WALL.darkened(0.45), 0.0, false)
	for k in 13:
		b.box(Vector3(0.012, 2.2, 0.008), Vector3(-1.2 + k * 0.2, 1.3, 0.982), WALL.darkened(0.45), 0.0, false)
	b.box(Vector3(2.5, 0.5, 0.1), Vector3(0, 2.3, -0.95), WALL)
	b.box(Vector3(2.5, 0.92, 0.1), Vector3(0, 0.6, -0.95), DARK)
	for k in 4:                           # Kassetten unter dem Tresen
		b.box(Vector3(0.52, 0.66, 0.03), Vector3(-0.93 + k * 0.62, 0.6, -1.005), WALL.lightened(0.05))
		b.box(Vector3(0.4, 0.54, 0.02), Vector3(-0.93 + k * 0.62, 0.6, -1.02), WALL.darkened(0.12))
	b.box(Vector3(2.6, 0.05, 0.1), Vector3(0, 2.07, -0.99), TRIM)
	b.box(Vector3(2.6, 0.07, 0.62), Vector3(0, 1.05, -1.2), WOOD.lightened(0.12))
	b.box(Vector3(2.64, 0.035, 0.03), Vector3(0, 1.05, -1.51), TRIM)
	for s: float in [-1.0, 1.0]:          # Konsolen unter dem Tresen
		b.rod(Vector3(s * 1.05, 1.02, -1.42), Vector3(s * 1.05, 0.7, -1.02), 0.018, 0.018, DARK, 8)
		b.box(Vector3(0.05, 1.02, 0.09), Vector3(s * 1.26, 1.56, -0.99), TRIM)
	b.box(Vector3(3.24, 0.1, 2.3), Vector3(0, 2.55, 0.0), DARK)
	b.box(Vector3(3.3, 0.06, 2.36), Vector3(0, 2.62, 0.0), TRIM.darkened(0.15))
	b.box(Vector3(2.5, 0.46, 0.08), Vector3(0, 2.86, -1.12), DARK)          # Schild auf dem Dach
	for y: float in [2.675, 3.1]:
		b.box(Vector3(2.58, 0.04, 0.12), Vector3(0, y, -1.12), TRIM)
	for s: float in [-1.0, 1.0]:
		b.box(Vector3(0.04, 0.5, 0.12), Vector3(s * 1.27, 2.86, -1.12), TRIM)
		b.rod(Vector3(s * 0.9, 2.65, -0.5), Vector3(s * 0.9, 3.02, -1.08), 0.015, 0.015, DARK, 6)
	b.cyl(0.09, 0.09, 0.36, Vector3(0.9, 2.64, 0.5), Color(0.55, 0.57, 0.6), 0.0, 12)          # Lüfter
	b.cyl(0.15, 0.03, 0.08, Vector3(0.9, 3.0, 0.5), Color(0.5, 0.52, 0.55), 0.0, 12)
	# Markise: elf gebogene Streifen mit gezackter Kante
	var w := 3.1 / 11.0
	for k in 11:
		var x := -1.55 + (k + 0.5) * w
		var col := Color(0.78, 0.16, 0.13) if k % 2 == 0 else Color(0.93, 0.9, 0.82)
		var from := Vector3(x, 2.48, -1.02)
		for i in 4:
			var t := (i + 1) / 4.0
			var to := Vector3(x, 2.48 - 0.36 * t * t - 0.06 * t, -1.02 - 0.98 * t)
			var n := Vector3(0, from.z - to.z, to.y - from.y).normalized()
			b._quad(from + Vector3(-w / 2, 0, 0), from + Vector3(w / 2, 0, 0), to + Vector3(w / 2, 0, 0), to + Vector3(-w / 2, 0, 0), n, Color(col, 0.0))
			b._quad(from + Vector3(-w / 2, -0.004, 0), from + Vector3(w / 2, -0.004, 0), to + Vector3(w / 2, -0.004, 0), to + Vector3(-w / 2, -0.004, 0), -n, Color(col.darkened(0.3), 0.0))
			from = to
		for i in 4:                       # Lambrequin: halbrunde Zunge
			var x0 := -w / 2 + w * i / 4.0
			var x1 := x0 + w / 4.0
			var d0 := 0.07 + 0.07 * sin(PI * i / 4.0)
			var d1 := 0.07 + 0.07 * sin(PI * (i + 1) / 4.0)
			for side: float in [-1.0, 1.0]:
				b._quad(from + Vector3(x0, 0, 0), from + Vector3(x1, 0, 0), from + Vector3(x1, -d1, 0), from + Vector3(x0, -d0, 0), Vector3(0, 0, side), Color(col, 0.0))
	b.rod(Vector3(-1.55, 2.06, -2.0), Vector3(1.55, 2.06, -2.0), 0.018, 0.018, Color(0.7, 0.71, 0.73), 8)
	for s: float in [-1.0, 1.0]:
		b.rod(Vector3(s * 1.5, 2.06, -1.98), Vector3(s * 1.46, 1.75, -1.0), 0.012, 0.012, Color(0.7, 0.71, 0.73), 8)


## Ware in der Luke: zwei Bretter mit Flaschen, Dosen, Schachteln und Gläsern, davor Bonbongläser und die Kasse.
func _goods(b: RoomBatch) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	for y: float in [1.26, 1.62]:
		b.box(Vector3(2.42, 0.025, 0.2), Vector3(0, y, -0.62), WOOD)
		var x := -1.16
		while x < 1.1:
			var col: Color = GOODS[rng.randi() % GOODS.size()]
			var at := Vector3(x + 0.05, y + 0.013, -0.62)
			match rng.randi() % 4:
				0:
					for k in 3:
						RoomProps.bottle(b, at + Vector3(k * 0.075, 0, 0), 0.25, [Color(0.3, 0.17, 0.06), Color(0.12, 0.3, 0.14), Color(0.7, 0.8, 0.8)][rng.randi() % 3])
					x += 0.27
				1:
					for k in 3:
						RoomProps.can(b, at + Vector3(k * 0.075, 0, 0), col)
					x += 0.26
				2:
					var h := rng.randf_range(0.14, 0.26)
					RoomProps.pack(b, at + Vector3(0.03, 0, 0), Vector3(0.12, h, 0.08), col)
					x += 0.17
				_:
					RoomProps.jar(b, at + Vector3(0.03, 0, 0), 0.05, 0.16, col)
					x += 0.15
	for k in 5:                           # Bonbongläser auf dem Tresen
		RoomProps.jar(b, Vector3(-1.1 + k * 0.16, 1.085, -1.08), 0.06, 0.19, GOODS[k % GOODS.size()].lightened(0.15))
	b.box(Vector3(0.3, 0.13, 0.26), Vector3(0.85, 1.15, -0.95), Color(0.16, 0.17, 0.19))
	b.box(Vector3(0.24, 0.16, 0.03), Vector3(0.85, 1.29, -0.88), Color(0.1, 0.11, 0.12))
	for k in 6:                           # Zigarettenschachteln und Feuerzeuge
		b.box(Vector3(0.055, 0.09, 0.025), Vector3(-0.2 + k * 0.065, 1.13, -1.1), GOODS[(k * 2) % GOODS.size()])


## Vor dem Büdchen: Getränkekisten, Zeitungsständer mit Titelblättern, Mülleimer.
func _outside(b: RoomBatch) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for k in 3:
		RoomProps.crate(b, Vector3(-1.92, k * 0.29, -0.86), 0.06 * (k - 1), [Color(0.62, 0.14, 0.12), Color(0.16, 0.34, 0.2), Color(0.62, 0.14, 0.12)][k], Vector3(0.42, 0.28, 0.34))
	for q: Vector3 in [Vector3(-0.1, 0.62, -0.06), Vector3(0.08, 0.62, 0.05)]:
		RoomProps.bottle(b, Vector3(-1.92, 0.0, -0.86) + q, 0.26, Color(0.3, 0.17, 0.06))
	b.push(Vector3(1.96, 0, -1.02), PI)
	for s: float in [-1.0, 1.0]:
		b.rod(Vector3(s * 0.28, 0, 0.16), Vector3(s * 0.28, 1.25, -0.06), 0.014, 0.014, DARK, 8)
		b.rod(Vector3(s * 0.28, 0, -0.16), Vector3(s * 0.28, 1.25, -0.06), 0.014, 0.014, DARK, 8)
	for row in 3:
		var y := 0.22 + row * 0.36
		var z := 0.15 - row * 0.06
		b.box(Vector3(0.58, 0.05, 0.08), Vector3(0, y, z), Color(0.6, 0.14, 0.12))
		for k in 2:                       # Zeitungen: Papier, Kopfzeile, Bild und Textspalten als graue Balken
			b.push(Vector3(-0.14 + k * 0.28, y + 0.16, z), 0.0, -0.16)
			b.box(Vector3(0.25, 0.31, 0.012), Vector3.ZERO, Color(0.88, 0.86, 0.8))
			b.box(Vector3(0.21, 0.045, 0.004), Vector3(0, 0.115, 0.008), [Color(0.72, 0.12, 0.1), Color(0.12, 0.22, 0.42), Color(0.12, 0.12, 0.13)][rng.randi() % 3])
			b.box(Vector3(0.12, 0.1, 0.004), Vector3(-0.045, 0.03, 0.008), GOODS[rng.randi() % GOODS.size()].darkened(0.1))
			for i in 7:
				b.box(Vector3(0.07 if i < 4 else 0.2, 0.007, 0.004), Vector3(0.065 if i < 4 else 0.0, 0.07 - i * 0.026, 0.008), Color(0.45, 0.45, 0.45))
			b.pop()
	b.pop()


func set_night(amount: float) -> void:
	if light:
		light.light_energy = amount * 1.5
		win_mat.emission_energy_multiplier = lerpf(0.25, 0.6, amount)
