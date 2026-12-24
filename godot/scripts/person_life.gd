class_name PersonLife
extends Node
## Das Leben in einer Figur (Auftrag 55, Strang figures), Kind eines Pedestrian: persönliche Haltung und Atmung (`PersonPose`),
## Augen, die dem Spieler folgen, und Lidschlag (Instanz-Werte des Shaders), Begegnungen (Gruß, Nicken, Hände heben, erwidern),
## Zusammenzucken bei Schüssen, Gegenstände in der Hand (Einkaufstüte, Kaffeebecher) und der Schirm bei Regen.
## Der Pedestrian ruft nur `PersonLife.attach(self)` einmal und `figure_life.step(delta)` jeden Physikschritt.
## Zufall: nur der eigene Generator aus dem Seed der Figur (`rng`), nie `randf()`, nie der Generator des Pedestrian.

var ped                                  # der Pedestrian (ohne Typ, damit sich die Skripte nicht gegenseitig einschließen)
var S: Dictionary                        # Zustände des Pedestrian (State)
var look: Dictionary
var style: Dictionary
var pose: PersonPose
var skeleton: Skeleton3D
var head_bone := -1
var rng := RandomNumberGenerator.new()
var t := 0.0
var walk_amt := 0.0
var phase := 0.0
var breath_t := 0.0
var startle := 0.0
var nod_t := -1.0
var greet_left := 0.0
var greet_cd := 0.0
var greet_target := Vector3.ZERO
var greet_has_target := false
var blink_timer := 2.0
var blink_t := -1.0
var gaze := Vector2.ZERO
var gaze_goal := Vector2.ZERO
var sacc_timer := 1.0
var enc_timer := 1.0
var bag_prop: BoneAttachment3D
var cup_prop: BoneAttachment3D
var umbrella_prop: BoneAttachment3D
var sip_timer := 6.0
var sipping := false
var eyes_on := false
var greets_total := 0                    # für die Prüfung
var _shielding := false                  # Arme sind gerade vor dem Gesicht
var startles_total := 0
var last_gaze_set := Vector2(9.0, 9.0)
var eye_node: GeometryInstance3D
var mimik: LeuteMimik                    # Miene der realistischen Köpfe (docs/platz/figuren.md), null bei den alten

static var rain_now := false


## Hängt das Leben an einen Pedestrian. Gibt null zurück, wenn der Strang abgeschaltet ist.
static func attach(ped_node: Node) -> Node:
	if not FiguresBalance.ENABLED:
		return null
	var pl := PersonLife.new()
	pl.name = "PersonLife"
	ped_node.add_child(pl)
	pl.setup(ped_node)
	return pl


func setup(ped_node: Node) -> void:
	ped = ped_node
	# Die Zustände stehen im Skript des Pedestrian; ein Unterklasse (andere Stränge) erbt sie, also die Basisskripte ablaufen
	var sc := ped.get_script() as GDScript
	while sc != null and S.is_empty():
		S = sc.get_script_constant_map().get("State", {})
		sc = sc.get_base_script()
	look = ped.look
	style = PersonStyle.of(look)
	if ped.motion.mocap_speed > 0.0:
		style = MocapStyle.soften(style, ped.motion.mocap_speed)
	rng.seed = int(look.get("seed", 1)) * 15485863 + 3
	skeleton = ped.skeleton
	head_bone = skeleton.find_bone("DEF-head")
	eye_node = ped.model.find_child("Body", true, false) as GeometryInstance3D
	pose = PersonPose.new()
	pose.name = "PersonPose"
	pose.style = style
	pose.weight = 0.0
	skeleton.add_child(pose)
	t = rng.randf() * 10.0
	pose.phase = float(style["phase"])
	blink_timer = float(style["blink_first"])
	sacc_timer = rng.randf_range(FiguresBalance.SACCADE_MIN, FiguresBalance.SACCADE_MAX)
	enc_timer = rng.randf_range(0.2, FiguresBalance.ENCOUNTER_CHECK)
	# Persönliches Gehtempo und Schrittlänge (Pedestrian liest `gait_stride`)
	if FiguresBalance.STYLE_ENABLED:
		ped.walk_factor *= float(style["speed"])
		ped.gait_stride = float(style["stride"])
	if FiguresBalance.CARRY_ENABLED:
		_build_carry()


# --- Jeden Physikschritt -------------------------------------------------------------------------------------------------

func step(delta: float) -> void:
	if pose == null or not is_instance_valid(skeleton):
		return
	t += delta
	var st: int = ped.state
	var alive: bool = st != S.RAGDOLL and st != S.GETUP and st != S.KO and st != S.STAGGER and st != S.DEAD
	var near: bool = ped.cam_dist < Balance.ANIM_FAR_DISTANCE
	var want_w := 1.0 if (alive and near and FiguresBalance.STYLE_ENABLED) else 0.0
	# Wer zielt, droht, befiehlt oder kämpft, behält seine Arme: die Schicht wirkt dann nur schwach (sonst wandern Hände und Waffe)
	if st == S.AIM or st == S.THREAT or st == S.ORDER or st == S.FIGHT:
		want_w *= FiguresBalance.POSE_WEIGHT_ARMED
	if not alive:
		pose.weight = 0.0              # Fall, Ragdoll, Tod: die Schicht sofort weg (sonst dreht sie noch Knochen der Ragdoll)
	else:
		pose.weight = move_toward(pose.weight, want_w, delta * 3.0)
	if not alive:
		_face(delta)
	if pose.weight <= 0.001 and want_w == 0.0:
		# Fern, gefallen oder tot: ein offener Gruß darf nicht mit erhobener Hand stehen bleiben, bis die Figur wieder nah ist
		if greet_left > 0.0 or nod_t >= 0.0:
			greet_left = 0.0
			nod_t = -1.0
			_end_greet()
		_carry_visibility(alive)
		return
	walk_amt = clampf(ped.gait_cur, 0.0, 1.0)
	pose.walk_amount = walk_amt
	pose.stand_amount = 0.5 if st == S.SIT else 1.0
	phase = _walk_phase(delta)
	pose.phase = phase
	# Außer Atem nach der Flucht (Auftrag 56): schneller und tiefer atmen, vorgebeugt stehen
	var spent: float = ped.motion.spent
	var rate: float = float(style["breath_rate"]) * lerpf(1.0, FiguresBalance.BREATH_WALK_FACTOR, walk_amt) * (1.0 + 1.4 * spent)
	breath_t += delta * TAU * rate
	pose.breath = sin(breath_t + float(style["phase"])) * (1.0 + 2.0 * spent)
	pose.spent = spent * (1.0 - walk_amt) if st == S.PAUSE else move_toward(pose.spent, 0.0, delta * 2.0)
	pose.weight_shift = float(style["lean_side"]) * sin(t * 0.35 + float(style["phase"])) * (1.0 - walk_amt) if st == S.STAND or st == S.PAUSE else 0.0
	startle = move_toward(startle, 0.0, delta / FiguresBalance.STARTLE_TIME)
	pose.startle = startle
	if ped.foot_lock != null:                      # Auftrag 59: in die Knie, Rücken rund, Arme vor das Gesicht
		ped.foot_lock.flinch = PoseLib.smooth01(minf((1.0 - startle) * 3.5, 1.0)) * PoseLib.smooth01(minf(startle * 1.8, 1.0)) if startle > 0.0 else 0.0
		if _shielding and (startle < 0.3 or st == S.FLEE):
			_shielding = false
			for which in ["main", "off"]:
				if String(ped.layers.arm_want[which]) == "flinch":
					ped.layers.set_arm(which, "")
	if nod_t >= 0.0:
		nod_t += delta
		var k := nod_t / FiguresBalance.NOD_TIME
		pose.nod = sin(k * PI) if k < 1.0 else 0.0
		if k >= 1.0:
			nod_t = -1.0
	else:
		pose.nod = 0.0
	greet_cd = maxf(greet_cd - delta, 0.0)
	if greet_left > 0.0:
		greet_left -= delta
		if greet_left <= 0.0:
			_end_greet()
	if FiguresBalance.EYES_ENABLED:
		_eyes(delta, alive)
	if FiguresBalance.ENCOUNTERS_ENABLED and alive:
		enc_timer -= delta
		if enc_timer <= 0.0:
			enc_timer = FiguresBalance.ENCOUNTER_CHECK * rng.randf_range(0.8, 1.3)
			_encounter()
	_tick_props(delta, alive)


## Takt der Schritte: läuft mit dem Takt der Gangart mit (jeder Clip ist ein Doppelschritt je Sekunde). Die Schultern selbst lesen
## die Fußstellung aus der Pose (`PersonPose`), damit sie nie gegen die Schritte laufen.
func _walk_phase(delta: float) -> float:
	return fposmod(phase + TAU * delta * float(ped.motion.cadence) * walk_amt, TAU)


# --- Augen ---------------------------------------------------------------------------------------------------------------

func _eyes(delta: float, alive: bool) -> void:
	var near: bool = ped.cam_dist < FiguresBalance.EYE_RANGE
	if not alive and mimik != null:
		return
	if not near or not alive:
		if eyes_on:
			eyes_on = false
			PersonModel.set_eyes(eye_node, Vector2.ZERO, 0.0, Vector3.RIGHT, Vector3.UP)
			gaze = Vector2.ZERO
		return
	eyes_on = true
	# Lidschlag
	blink_timer -= delta
	if blink_t < 0.0 and blink_timer <= 0.0:
		blink_t = 0.0
		blink_timer = rng.randf_range(FiguresBalance.BLINK_MIN, FiguresBalance.BLINK_MAX)
	var blink := 0.0
	if blink_t >= 0.0:
		blink_t += delta
		blink = sin(clampf(blink_t / FiguresBalance.BLINK_TIME, 0.0, 1.0) * PI)
		if blink_t >= FiguresBalance.BLINK_TIME:
			blink_t = -1.0
	# Kopfachsen im Skelettraum (relativ zur Ruhelage)
	var hp := skeleton.get_bone_global_pose(head_bone)
	var rest := skeleton.get_bone_global_rest(head_bone)
	var rel := hp.basis.orthonormalized() * rest.basis.orthonormalized().inverse()
	var right := rel * Vector3.RIGHT
	var up := rel * Vector3.UP
	var fwd := rel * Vector3.BACK
	var target := _gaze_world_target()
	if target != Vector3.INF:
		var eye_sk := hp.origin + rel * Vector3(0.0, 0.08, 0.1)
		var d := (skeleton.global_transform.affine_inverse() * target - eye_sk).normalized()
		if d.dot(fwd) > -0.1:
			gaze_goal = Vector2(clampf(d.dot(right) * 2.4, -1.0, 1.0), clampf(d.dot(up) * 2.4, -1.0, 1.0)) * FiguresBalance.EYE_MAX
		else:
			gaze_goal = Vector2.ZERO
	else:
		sacc_timer -= delta
		if sacc_timer <= 0.0:
			sacc_timer = rng.randf_range(FiguresBalance.SACCADE_MIN, FiguresBalance.SACCADE_MAX)
			gaze_goal = Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.5, 0.5)) * FiguresBalance.SACCADE_SIZE if rng.randf() < 0.75 else Vector2.ZERO
	gaze = gaze.lerp(gaze_goal, clampf(delta * FiguresBalance.EYE_SPEED, 0.0, 1.0))
	if startle > 0.5:
		blink = maxf(blink, startle)
	var lids := _face(delta)
	if lids > 0.0:
		blink = lids + (1.0 - lids) * blink
	if gaze.distance_to(last_gaze_set) > 0.01 or blink > 0.0:
		last_gaze_set = gaze
		PersonModel.set_eyes(eye_node, gaze, blink, right, up)


## Miene der realistischen Köpfe; gibt zurück, wie weit die Lider von selbst zu sind. Wer liegt, bekommt sie hier samt Lidern gesetzt.
func _face(delta: float) -> float:
	if not skeleton.has_meta(&"leute") or ped.cam_dist > FiguresBalance.EYE_RANGE:
		if mimik != null:
			mimik.clear(eye_node)
			mimik = null
		return 0.0
	if mimik == null:
		mimik = LeuteMimik.new(int(look.get("seed", 1)))
	var lids := mimik.tick(ped, S, eye_node, delta, startle)
	var st: int = ped.state
	if st == S.RAGDOLL or st == S.GETUP or st == S.KO or st == S.STAGGER or st == S.DEAD:
		var rel := skeleton.get_bone_global_pose(head_bone).basis.orthonormalized() * skeleton.get_bone_global_rest(head_bone).basis.orthonormalized().inverse()
		PersonModel.set_eyes(eye_node, Vector2(0.0, 0.15), lids, rel * Vector3.RIGHT, rel * Vector3.UP)
		eyes_on = true
	return lids


## Wohin schaut die Figur? Ein Gruß geht vor, dann der Spieler (wenn er nah ist und sie neugierig ist), sonst nichts (Vector3.INF).
func _gaze_world_target() -> Vector3:
	if greet_left > 0.0 and greet_has_target:
		return greet_target
	if ped.look_pose != null and ped.look_pose.weight > 0.3:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			return cam.global_position
	return Vector3.INF


# --- Begegnungen ---------------------------------------------------------------------------------------------------------

func _encounter() -> void:
	if greet_cd > 0.0 or greet_left > 0.0:
		return
	var st: int = ped.state
	if st != S.WANDER and st != S.PAUSE and st != S.STAND:
		return
	var me: Vector3 = ped.global_position
	var fwd := Vector3(sin(ped.look_yaw), 0.0, cos(ped.look_yaw))
	var best: Node3D = null
	var best_d := FiguresBalance.ENCOUNTER_RANGE
	for o in ped.get_tree().get_nodes_in_group("pedestrians"):
		if o == ped or not (o is Node3D):
			continue
		var dd: Vector3 = (o as Node3D).global_position - me
		dd.y = 0.0
		var l := dd.length()
		if l < best_d and l > 0.3 and fwd.dot(dd / l) > 0.35:
			best = o as Node3D
			best_d = l
	var pl: Node3D = ped._player()
	if pl != null:
		var dp := pl.global_position - me
		dp.y = 0.0
		var lp := dp.length()
		if lp < best_d and lp > 0.3 and fwd.dot(dp / lp) > 0.35:
			best = pl
			best_d = lp
	if best == null:
		return
	var known := _knows(best)
	var chance := FiguresBalance.GREET_CHANCE * (FiguresBalance.GREET_ROLE_BOOST if known else 1.0)
	if rng.randf() < chance:
		_greet(best, known)
	else:
		greet_cd = 2.0


## Kennt man sich? Kunden, Verkäufer und Hein grüßen den Spieler und einander öfter.
func _knows(other: Node3D) -> bool:
	var r: String = ped.role
	if other.is_in_group("player"):
		return r == "customer" or r == "dealer"
	var orole := String(other.get("role")) if other.get("role") != null else ""
	return (r == "customer" or r == "dealer") and (orole == "customer" or orole == "dealer")


func _greet(other: Node3D, known: bool) -> void:
	greets_total += 1
	greet_cd = 12.0
	greet_left = FiguresBalance.GREET_TIME
	greet_target = other.global_position + Vector3(0, 1.6, 0)
	greet_has_target = true
	nod_t = 0.0
	# Hand heben, nur wenn sie frei ist (nicht beim Telefonieren, Rauchen …)
	if known and ped.layers != null and String(ped.layers.arm_want["main"]) == "" and ped.act == "" and not ped.walk_call:
		ped.layers.set_arm("main", "wave")
	# Der Andere erwidert mit einem Nicken
	var other_life = other.get("figure_life")
	if other_life != null and other_life.has_method("nod_back"):
		other_life.nod_back(ped.global_position + Vector3(0, 1.6, 0))


func _end_greet() -> void:
	greet_has_target = false
	if ped.layers != null and String(ped.layers.arm_want["main"]) == "wave":
		ped.layers.set_arm("main", "")


## Ein Nicken zurück (von einer anderen Figur aufgerufen).
func nod_back(from_pos: Vector3) -> void:
	if nod_t < 0.0 and greet_left <= 0.0:
		nod_t = 0.0
		greet_target = from_pos
		greet_has_target = true
		greet_left = FiguresBalance.NOD_TIME * 1.4


## Schreck: Schultern hoch, Kopf zurück, Lidschlag (laute Geräusche in der Nähe).
func startle_now(from := Vector3.INF) -> void:
	startle = 1.0
	startles_total += 1
	if ped.foot_lock == null or not ped.on_feet() or not (ped.state in [S.WANDER, S.PAUSE, S.STAND]):
		return
	_shielding = true
	for which in ["main", "off"]:
		if String(ped.layers.arm_want[which]) == "":
			ped.layers.set_arm(which, "flinch")
	if from != Vector3.INF:                   # Kopf herum zum Knall
		ped.glance_yaw = clampf(wrapf(ped.yaw_to(from) - ped.look_yaw, -PI, PI), -1.2, 1.2)
		ped.glance_timer = 0.8


# --- Gegenstände ---------------------------------------------------------------------------------------------------------

func _build_carry() -> void:
	var carry: String = String(look.get("carry", ""))
	var main_right: bool = ped.main_right
	if carry == "shopping":
		bag_prop = BoneAttachment3D.new()
		bag_prop.bone_name = "DEF-hand.L" if main_right else "DEF-hand.R"
		skeleton.add_child(bag_prop)
		var col: Color = (look["colors"] as Dictionary)["acc"]
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.05, 0.30, 0.24)
		mi.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = col.lerp(Color(0.85, 0.82, 0.74), 0.35)
		mat.roughness = 0.9
		mi.material_override = mat
		# Handknochen: Y zu den Fingern (nach unten, wenn der Arm hängt): die Tüte hängt darunter
		mi.position = Vector3(0.0, 0.26, 0.0)
		bag_prop.add_child(mi)
		var hm := MeshInstance3D.new()
		var hb := BoxMesh.new()
		hb.size = Vector3(0.012, 0.12, 0.05)
		hm.mesh = hb
		hm.material_override = mat
		hm.position = Vector3(0.0, 0.07, 0.0)
		bag_prop.add_child(hm)
		bag_prop.visible = false
	elif carry == "coffee":
		cup_prop = BoneAttachment3D.new()
		cup_prop.bone_name = "DEF-hand.R" if main_right else "DEF-hand.L"
		skeleton.add_child(cup_prop)
		var palm_x := -1.0 if main_right else 1.0
		var cm := CylinderMesh.new()
		cm.top_radius = 0.038
		cm.bottom_radius = 0.028
		cm.height = 0.11
		cm.radial_segments = 8
		var cmi := MeshInstance3D.new()
		cmi.mesh = cm
		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = Color(0.92, 0.9, 0.84)
		cmat.roughness = 0.7
		cmi.material_override = cmat
		cmi.position = Vector3(palm_x * 0.045, 0.08, 0.0)
		cmi.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		cup_prop.add_child(cmi)
		var lid := MeshInstance3D.new()
		var lm := CylinderMesh.new()
		lm.top_radius = 0.04
		lm.bottom_radius = 0.04
		lm.height = 0.012
		lm.radial_segments = 8
		lid.mesh = lm
		var lmat := StandardMaterial3D.new()
		lmat.albedo_color = Color(0.12, 0.12, 0.13)
		lid.material_override = lmat
		lid.position = Vector3(palm_x * 0.045, 0.08, 0.06)
		lid.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		cup_prop.add_child(lid)
		cup_prop.visible = false
	# Der Schirm wird erst gebaut, wenn es zum ersten Mal regnet (`_tick_props`): vier von fünf Figuren haben einen,
	# und jeder Knoten am Skelett kostet in jedem Bild Arbeit, auch wenn er unsichtbar ist.


func _build_umbrella() -> void:
	umbrella_prop = BoneAttachment3D.new()
	umbrella_prop.bone_name = "DEF-head"
	skeleton.add_child(umbrella_prop)
	var col: Color = look.get("umbrella_color", Color(0.12, 0.12, 0.14))
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.6
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var canopy := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.02
	cone.bottom_radius = 0.50
	cone.height = 0.2
	cone.radial_segments = 10
	canopy.mesh = cone
	canopy.material_override = mat
	# Kopfknochen: Y nach oben; der Schirm sitzt über und neben dem Kopf, der Stock reicht zur Hand
	canopy.position = Vector3(0.2, 0.38, 0.08)
	umbrella_prop.add_child(canopy)
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.008
	pm.bottom_radius = 0.008
	pm.height = 0.62
	pm.radial_segments = 5
	pole.mesh = pm
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.1, 0.1, 0.1)
	pole.material_override = pmat
	pole.position = Vector3(0.2, 0.08, 0.08)
	umbrella_prop.add_child(pole)
	umbrella_prop.visible = false


func _tick_props(delta: float, alive: bool) -> void:
	_carry_visibility(alive)
	# Kaffeebecher: halten und ab und zu trinken
	if ped.act == "coffee":
		sip_timer -= delta
		if sipping and sip_timer <= 0.0:
			sipping = false
			sip_timer = rng.randf_range(6.0, 12.0)
			ped.layers.set_arm("main", "coffee_hold")
		elif not sipping and sip_timer <= 0.0:
			sipping = true
			sip_timer = 1.7
			ped.layers.set_arm("main", "coffee_sip")
	elif sipping:
		sipping = false
	# Schirm: bei Regen aufgespannt, solange man geht und die Hand frei ist. Gibt es das Straßenleben (Gruppe `umbrella_owner`),
	# gehören die Schirme ihm: Dann baut und zeigt diese Figur keinen eigenen (nie zwei Schirme an einer Figur, Auftrag 55, fixes).
	var owned: bool = rain_now and ped.is_inside_tree() and ped.get_tree().get_first_node_in_group("umbrella_owner") != null
	if umbrella_prop == null and rain_now and alive and not owned and bool(look.get("umbrella", false)):
		_build_umbrella()
	if umbrella_prop != null:
		var up: bool = rain_now and alive and not owned and (ped.state == S.WANDER or ped.state == S.PAUSE) and ped.act == ""
		umbrella_prop.visible = up
		if up and String(ped.layers.arm_want["main"]) == "" and not ped.walk_call:
			ped.layers.set_arm("main", "umbrella")
		elif not up and String(ped.layers.arm_want["main"]) == "umbrella":
			ped.layers.set_arm("main", "")


func _carry_visibility(alive: bool) -> void:
	var calm: bool = alive and (ped.state == S.WANDER or ped.state == S.PAUSE or ped.state == S.STAND or ped.state == S.SIT)
	if bag_prop != null:
		# Die Tüte hängt an der freien Hand; wird die für etwas gebraucht, steckt sie weg
		var busy: bool = ped.layers != null and float(ped.layers.arm_w["off"]) > 0.3
		bag_prop.visible = calm and not busy and ped.cam_dist < 60.0
	if cup_prop != null:
		cup_prop.visible = ped.act == "coffee" and ped.layers != null and float(ped.layers.arm_w["main"]) > 0.15


## Regen an oder aus (für alle Figuren; vom System `figures` bei Ereignis oder Testmenü gesetzt).
static func set_rain(on: bool) -> void:
	rain_now = on
