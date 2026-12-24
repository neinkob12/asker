class_name Pedestrian
extends CharacterBody3D
## Passant: läuft über die Wegfindung (NavigationAgent3D) auf den Gehwegen, bleibt stehen, wird geschlagen und fällt als Ragdoll.
## Skelett und Animationen: Universal Animation Library (Quaternius), der Körper darüber kommt aus PersonModel. Zustände: WANDER, PAUSE, RAGDOLL, GETUP, KO, FLEE.

signal arrived                      # ORDER-Ziel erreicht
signal provoked(attacker_pos: Vector3)   # geschlagen worden (für Polizisten)
signal retired                      # K.O. und weg (Kunden, Polizisten)
signal shot_taken(from_pos: Vector3)   # von einer Schusswaffe getroffen (Auftrag 54)

enum State { WANDER, PAUSE, RAGDOLL, GETUP, KO, FLEE, STAND, ORDER, FIGHT, STAGGER, SIT, THREAT, DEAD, AIM }

const WALK_SPEED := 1.3
const RAIL_TRIES := 8                   # so viele Plätze sucht, wessen Weg am Gleis endet (`_keep_off_rail`)
const BLOWN_SPEED := 14.0               # darüber ist die Physik außer Kontrolle
const RAGDOLL_MAX_TIME := 3.0           # spätestens dann ist Ruhe (Pose wird festgehalten)
const STAGGER_TIME := 0.22              # so lange taumelt die Figur, bevor sie fällt
const GETUP_BLEND_IN := 0.3
const GETUP_BLEND_OUT := 0.3
const FLEE_SPEED := 4.6
## Ebenen des Wegenetzes (Auftrag 56): Gehwege; Übergänge, Fahrbahn und Gleise. Schlendern sucht nur auf den Gehwegen, wer ein Ziel hat, überall.
const NAV_WALK := 1
const NAV_STREET := 2
const NAV_ALL := 3
const CURB_STEP := 0.22          # höchste Kante (m), die ein Passant selbst hinaufsteigt (Bordstein)
const FLEE_CANDIDATES := 7        # so viele Richtungen probiert ein Fliehender mit `flee_min` für sein Ziel
const FLEE_PROGRESS_MIN := 1.2   # m/s: weniger gilt auf der Flucht als stehen
const GUN_PROP_SCALE := 1.3            # Dienstpistole der Beamten: etwas größer als echt, damit man sie aus der Ferne erkennt
## Tempo, bei dem die Füße in den Animationen am Boden stehen bleiben (gemessen mit tools/check_gait.gd)
const MAX_TURN_RATE := 7.0              # rad/s beim Gehen
## Leistung (20.12.2026): Wer still auf festem Boden steht, rechnet die Kollision nur jeden n-ten Physikschritt (`_slide`).
## `move_and_slide` war der größte Posten im Physikschritt (0,1 bis 0,25 ms je Figur), und die meisten Figuren stehen.
const STILL_SLIDE_EVERY := 8
## Auftrag 56: Wer unbehelligt geht und weiter weg ist als `GLIDE_DIST`, prüft nur jeden `GLIDE_EVERY`-ten Schritt gegen die Welt;
## dazwischen gleitet er mit derselben Geschwindigkeit weiter (höchstens 7 cm, die nächste Prüfung schiebt ihn zurück).
const GLIDE_DIST := 14.0
const GLIDE_EVERY := 3
const FAR_EVERY := 4                     # eingefrorene Figuren (Stufe 2) rechnen jeden so vielten Schritt
## Figuren weiter weg als `UNSEEN_DIST` und mehr als rund 70 Grad neben der Blickrichtung bewegen sich nur alle `UNSEEN_EVERY` Bilder.
const UNSEEN_DIST := 5.0
const UNSEEN_DOT := 0.34
const UNSEEN_EVERY := 6
const STILL_SPEED := 0.03                # m/s: langsamer gilt als still
const LOOK_RANGE := 9.0                 # so nah muss der Spieler sein, damit jemand ihn ansieht
const LOOK_MAX_YAW := deg_to_rad(75.0)
const LOOK_MAX_PITCH := deg_to_rad(28.0)

var state := State.PAUSE
var model: Node3D
var look: Dictionary
var look_pose: LookPose
var _jolt := Vector3.ZERO         # Auftrag 56: Kopf fliegt in Schlagrichtung (hoch, zur Seite, kippen)
var _jolt_t := 9.0
const JOLT_TIME := 0.55
var curious := true                     # schaut den Spieler an, wenn er nah ist
var walk_factor := 1.0                  # persönliches Gehtempo
var idle_var := 0.0                     # Mischung Idle / Idle_Talking
var idle_var_target := 0.0
var idle_var_timer := 3.0
var glance_timer := 2.0
var glance_yaw := 0.0
var glance_pitch := 0.0
var look_w := 0.0
var look_yaw_cur := 0.0
var look_pitch_cur := 0.0
var twist_want := 0.0
var gait_cur := 0.0
var cam_dist := 0.0
var safe_velocity := Vector3.ZERO
var _asked_way := false                  # in diesem Schritt die Ausweichrechnung gefragt (`_avoid`)
var has_safe := false
var anim_acc := 0.0
var lod_tick := 0
var lod_every := 1
var _glide_ticks := 0
var _far_ticks := 0
var _far_acc := 0.0
var _step_dt := 1.0 / 60.0              # Länge des laufenden Schritts (ferne Figuren rechnen seltener)
var lod_timer := 0.0
var _still_ticks := 0
const FALL_LOST := -6.0                 # m/s: so schnell fällt niemand vom Bordstein oder einer Treppe
const FALL_EVERY := 20                  # Schritte: die Suche nach der Straße ist weit draußen teuer
const FALL_DEEP := -1.5                 # m: darunter liegt keine Straße
var _vis_acc := 0.0                      # Zeit seit der letzten Optik-Rechnung (siehe `_physics_process`)
var _vis_yaw := 0.0
var _lag_yaw := 0.0
var _lag_yaw_at := 0.0
var _vis_frame := -1
var _vis_pos := Vector3.ZERO             # dort wurde die Haltung zuletzt gerechnet (siehe `_hold_model`)
var _lag := Vector3.ZERO
var _lag_at := Vector3.ZERO
var skeleton: Skeleton3D
var anim_player: AnimationPlayer
var anim_tree: AnimationTree
var agent: NavigationAgent3D
var ragdoll: PhysicalBoneSimulator3D
var blend: PoseBlend
var pause_time := 1.0
var state_time := 0.0
var wander_time := 0.0
var _walk_heading := NAN                   # Richtung des letzten Spaziergangs (rad in der Bodenebene), siehe `_wander_angle`
var rng := RandomNumberGenerator.new()
var speed_now := 0.0
var _step_last_pos := Vector3.ZERO
var _step_dist := 0.0
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var hips_bone := -1
var ragdoll_rest_time := 0.0
var look_yaw := 0.0
var home_map: RID
var flee_from := Vector3.ZERO
var knocked_out := false
var role := "civil"                 # civil, customer, officer, dealer
var health := Balance.PED_HEALTH
var temper := "flee"                # fight, flee, gawk (fest aus dem Seed)
var fight_windup := -1.0            # >= 0: holt gerade aus (Auftrag 63)
var fight_cross := false            # der nächste Schlag ist der harte
var fight_flinch := -99.0           # wann ihn zuletzt ein Treffer aus dem Ausholen gebracht hat (in `fight_time`)
var fight_struck := -99.0           # Zeit des letzten Schlags (in `fight_time`): so lange schwingt der Arm noch aus
var box := PedBox.new()                # Schläge aus Aufnahmen (Auftrag 67)
var fight_posed := false            # die Fäuste sind oben (Handschicht)
var fight_landed := 0               # Treffer beim Spieler (Prüfung)
var beaten := false                 # hat diesen Kampf verloren: wehrt sich nicht mehr
var stunned := 0                    # Schläge, die er nur fassungslos eingesteckt hat
var brawl_mates: Array = []         # wer mit ihm kämpft (setzt `brawl`), damit sie nicht ineinander stehen
static var _last_blow := -1000      # Physikschritt des letzten Schlags irgendeines Passanten
var act_node: AnimationNodeAnimation
var phone: PhonePose
var phone_prop: BoneAttachment3D
var phone_mode := false             # steht mit Handy in der Hand
var stand_yaw := 0.0
var stand_timer := 0.0
var watch_player := false           # schaut dem Spieler nach
var order_target := Vector3.ZERO
var order_speed := WALK_SPEED
var fight_cd := 0.0
var fight_time := 0.0
var fight_hit_pending := -1.0
var path_timer := 0.0
var player_ref: Node3D
var gawk_left := 0.0
var flee_left := 0.0
## Mindestabstand zu `flee_from`, den ein Fliehender hält (0 = aus): Wer so flieht (aussteigender Fahrer), bleibt nicht nach `FLEE_TIME` stehen (Auftrag 55, carjack2).
var flee_min := 0.0
var _flee_try := {}              # Fluchtziel in Arbeit: offene Richtungen, bestes Ziel bisher
var cross := {}                          # Auftrag 56: unterwegs über einen Übergang (`Crossings.near`, dazu "phase": go, wait, over), sonst leer
var _cross_last := -1
var _road_to := Vector3.INF              # mit Ziel über die Fahrbahn: bis hierher gehört ihm die Strecke
var _road_wait := 0.0
var _road_t := 0.0
var _road_hold := false
var _side_t := 0.0                       # > 0: so lange kommt er nicht voran; < 0: weicht gerade seitlich aus
var _side_a := 0.0
var _prog_pos := Vector3.ZERO
var _prog_t := 0.0
var _prog_stuck := 0.0
var _hops := 0
var _repick_cd := 0.0
var no_avoid_left := 0.0          # solange > 0 ohne Ausweichen gehen (festgefahrene Flucht)
var can_get_up_always := false
var hit_dir := Vector3.BACK
var hit_bone := ""                      # Körperteil des letzten Treffers, bis der Sturz beginnt
var hit_at := Vector3.ZERO
var stagger_vel := Vector3.ZERO
var prev_pose := {}
var prev_dt := 0.016
var pose_keys := {}
var settling := false
var settle_time := 0.0
var getup_face_up := true
# Zeitvertreib im Stehen (siehe idle_acts.gd) und Zusatzhaltungen (act_layers.gd)
var act := ""                           # läuft gerade: "", "nervous", "lean", "smoke", "call", "phone", "look", "idle", "sit"
var act_time := 0.0
var act_t := 0.0
var act_pending := ""                   # beginnt, sobald die Figur am Ziel steht (Wand, Bank)
var main_right := true                  # Haupthand
var walk_call := false                  # gehört zu denen, die beim Gehen telefonieren (fest je Figur)
var layers: ActLayers
var anim_nodes := {}
var cig_prop: BoneAttachment3D
var cig_ember: StandardMaterial3D
var call_prop: BoneAttachment3D
var puff: CPUParticles3D
var smoke_t := 0.0
var smoke_dragging := false
var smoke_hold := 3.0
var lean_wall := {}                     # {point, normal, feet}: Wand, an der die Figur lehnt
var lean_amt := 0.0
var lean_angle := 0.0
var lean_from := Vector3.ZERO
var seat := {}                          # belegter Sitzplatz (Seats)
var sit_stage := 0                      # 0 setzt sich, 1 sitzt, 2 steht auf
var sit_t := 0.0
var sit_from := Vector3.ZERO
var sit_to := Vector3.ZERO
var sit_out := Vector3.ZERO
var sit_talk := 0.0
var sit_talk_target := 0.0
var sit_talk_timer := 4.0
# Schusswaffen, Bedrohung, Tod (Auftrag 54, Teil „Überfälle“; Zahlen in CrimeBalance, Beschreibung in docs/ueberfaelle.md)
var dead := false                       # erschossen: bleibt liegen, bis er nach CrimeBalance.DEAD_LINGER ersetzt wird
var stay_down := false                  # schwer verletzt: fällt und steht nicht wieder auf
var wounded := false                    # angeschossen: flieht humpelnd
var shot_down := false                  # wurde von einer Schusswaffe gefällt (Polizei: löst Verstärkung aus)
var last_zone := ""                     # Zone des letzten Schusstreffers: "head", "torso", "legs"
var threat_mode := "up"                 # "up" Hände hoch, "duck" ducken (solange State.THREAT)
var threat_left := 0.0
var threat_from := Vector3.ZERO
var holdup: HoldupAct = null            # Überfall: führt die Figur, solange sie bedroht ist (Kasse leeren, Geldbörse herausholen)
var aim_target := Vector3.ZERO          # State.AIM: dorthin zielt die Figur (Polizei)
var hands_layer: HandsUp
var motion := PedMotion.new()           # Clips, Takt der Schritte und Flucht (Auftrag 56, Strang figuren)
var steps := PedSteps.new()             # Loslaufen, Anhalten, Drehen aus Aufnahmen (Auftrag 59)
var climber: Object = null              # führt die Figur über ein Hindernis (System `climb`, `ClimbPeople.drive`)
var foot_lock: PedFeet                       # hält die Füße am Boden (nur nah)
var tripped := false                    # gestolpert und gefallen: steht sicher auf und rennt weiter
var figure_life: Node                   # PersonLife (Auftrag 55, Strang figures): Haltung, Augen, Begegnungen
var gait_stride := 1.0                  # Schrittlänge dieser Figur (PersonStyle); kleiner = längere Schritte
var path_points := PackedVector3Array()   # eigener Weg ohne Navigationsnetz (`walk_path`), z. B. auf dem Bahnsteig
var path_i := 0
var gun_prop: BoneAttachment3D
var gun_flash: Node3D
var _flash_left := 0.0
# Stufe nach Abstand (Auftrag 55, Teil B, `ActorLod`): 0 nah voll, 1 mittel (kein Blick, kein Schatten), 2 fern (eingefroren, ohne Ausweichen)
var detail := 0
var _shadow_orig := {}                 # Instanz-ID des Netzes -> ursprüngliche Schattenwahl
var _frozen_anim := false
var _frozen_mode := 1

# --- Wunden und Verletzungen (Auftrag 55, Strang „gore“; alle Zahlen in `GoreBalance`) ---
var wound_parts: Array[String] = []     # Körperteile mit Wunden ("chest", "arm" …); leer = unverletzt
var wound_count := 0
var bleeding := false                   # verliert Gesundheit (`bleed_rate` je Sekunde), bis Hilfe kommt oder die Wunde gerinnt
var bleed_rate := 0.0
var blade_hit := false                  # der nächste Treffer kommt von einer Klinge (setzt, wer sticht): Schnitt statt Loch (Auftrag 66)
var bleeds_on := false                  # offene Stich- oder Schusswunde: blutet sichtbar weiter, bis jemand hilft (`BodyWounds`); wie viel Gesundheit das kostet, regelt weiter `bleeding`
var bleed_clot_left := INF              # so lange noch, dann gerinnt eine leichte Wunde von selbst
var bleed_event_t := 0.0
var limp := 0.0                         # 0 bis 1: Bein getroffen, humpelt (langsamer, schaukelt)
var limp_side := "R"
var limp_phase := 0.0
var limp_now := 0.0                     # gerade sichtbares Schaukeln (weich)
var frozen := false                     # Pose steht fest in den Knochen (`_freeze_pose`), das Skelett ruht
var lay_since := -1.0                   # so lange lag er schon, als er angestoßen wurde (`wake_body`), −1 = lag nicht
var lay_ko := false
var touch_part := ""                   # Körperteil des nächsten Faustschlags (Auftrag 67): Kopf fliegt, Bauch klappt zusammen; leer = wie bisher
var touch_point := Vector3.INF          # Stelle des nächsten Schlags oder Wurfs auf einen Liegenden (`take_hit` kennt nur die Richtung)
var crawling := false                   # liegt (State.KO) und kriecht weg
var crawl_pending := false              # soll nach dem Fallen kriechen
var crawl_t := 0.0
var crawl_left := 0.0
var crawl_dir := Vector3.FORWARD
var crawl_poses: Array = []
var hold_part := ""                     # Hand an der Wunde: "chest", "belly", "arm", "leg" ("" = nein)
var hold_side := "R"
var no_aim_left := 0.0                  # Polizist mit Treffer im Arm: so lange kann er nicht zielen
var cry_cd := 0.0
var last_part := ""


func setup(seed_value: int, _outfit: Dictionary = {}, new_role := "civil") -> void:
	rng.seed = seed_value
	role = new_role
	var roll := rng.randf()
	temper = "fight" if roll < Balance.TEMPER_FIGHT else ("flee" if roll < Balance.TEMPER_FIGHT + Balance.TEMPER_FLEE else "gawk")
	add_to_group("bodies")                    # immer treffbar, egal in welcher Gruppe er sonst noch ist (`BodyHit.BODIES`, Auftrag 67)
	add_to_group("pedestrians")
	collision_layer = 8
	collision_mask = 1
	floor_snap_length = 0.4
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.72
	cs.shape = cap
	cs.position.y = 0.86
	add_child(cs)
	look = PersonLook.roll(seed_value, String(_outfit.get("outfit", role)))     # Auftrag 55: Aussehen darf von der Rolle abweichen (Galerie)
	look = _outfit.get("look", look)            # Auftrag 64: fertiges Aussehen (Mitarbeiter im Laden, `ClerkLook`)
	model = PersonModel.instance(look)
	var s: float = look["scale"]
	model.scale = Vector3(s, s, s)
	walk_factor = rng.randf_range(0.82, 1.08) * (0.85 if look["old"] else 1.0)
	curious = rng.randf() < 0.7 or role != "civil"
	add_child(model)
	skeleton = model.find_child("Skeleton3D", true, false) as Skeleton3D
	anim_player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	hips_bone = skeleton.find_bone("DEF-hips")
	motion.setup(look)
	_build_tree()
	ragdoll = Ragdoll.build(skeleton)
	blend = PoseBlend.new()
	blend.name = "PoseBlend"
	skeleton.add_child(blend)
	phone = PhonePose.new()
	phone.name = "PhonePose"
	skeleton.add_child(phone)
	layers = ActLayers.new()
	layers.name = "ActLayers"
	skeleton.add_child(layers)
	look_pose = LookPose.new()
	look_pose.name = "LookPose"
	skeleton.add_child(look_pose)
	hands_layer = HandsUp.new()
	hands_layer.name = "HandsUp"
	hands_layer.active = false
	skeleton.add_child(hands_layer)
	agent = NavigationAgent3D.new()
	agent.radius = 0.4
	agent.path_desired_distance = 0.5
	agent.target_desired_distance = 0.8
	agent.path_max_distance = 3.0
	agent.avoidance_enabled = true
	agent.radius = 0.38
	agent.neighbor_distance = 5.0
	agent.max_neighbors = 6
	agent.time_horizon_agents = 1.4
	agent.time_horizon_obstacles = 0.8
	agent.avoidance_priority = rng.randf_range(0.2, 1.0)
	agent.max_speed = FLEE_SPEED * 1.5
	agent.velocity_computed.connect(func(v: Vector3) -> void:
		safe_velocity = v
		has_safe = true)
	add_child(agent)
	look_yaw = rng.randf() * TAU
	rotation.y = look_yaw
	pause_time = rng.randf_range(0.1, 3.0)
	# Handy in der rechten Hand (nur sichtbar, wenn die Figur darauf schaut)
	phone_prop = BoneAttachment3D.new()
	phone_prop.bone_name = "DEF-hand.R"
	phone_prop.name = "HandyHand"
	skeleton.add_child(phone_prop)
	phone_prop.add_child(_phone_view())
	phone_prop.visible = false
	add_to_group(ItemLook.GROUP)
	# Animationen zeitversetzt starten; Rechnen von Hand (je nach Abstand seltener, siehe _update_lod)
	anim_tree.set(PedAnim.P_SPEED, 1.0)
	anim_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	anim_tree.advance(0.01)          # der erste Schritt startet nur die Zustandsmaschine; ohne ihn liefen alle im Gleichschritt
	anim_tree.advance(rng.randf() * 2.0)
	idle_var_timer = rng.randf_range(2.0, 7.0)
	glance_timer = rng.randf_range(0.5, 3.0)
	# Eigenschaften der Haltungen, fest aus dem Seed (stehen am Ende, damit sich die älteren Würfe nicht verschieben)
	main_right = rng.randf() < 0.88
	layers.main_right = main_right
	hands_layer.main_right = main_right
	hands_layer.seed_value = int(rng.seed)
	layers.phase = rng.randf() * TAU
	walk_call = role == "civil" and rng.randf() < IdleActs.WALK_CALL_SHARE
	figure_life = PersonLife.attach(self)      # Auftrag 55: nach allem anderen (liest main_right, Ebenen und Aussehen)
	steps.setup(self)
	if steps.on:
		foot_lock = PedFeet.new()                   # Auftrag 59: letzte Schicht, sie setzt die Füße auf das Ergebnis aller anderen
		foot_lock.name = "PedFeet"
		foot_lock.ped = self
		skeleton.add_child(foot_lock)
	# Leistung (20.12.2026): Die seltener gerechneten Animationen (mittlere und ferne Figuren, `_update_lod`) verteilen sich über
	# die Bilder, statt alle im selben Bild zu rechnen (fest aus dem Seed, ohne einen Wurf zu verbrauchen)
	lod_tick = absi(seed_value * 7919) % 8


func _build_tree() -> void:
	anim_tree = PedAnim.build(self, anim_player, anim_nodes, motion.clips)
	motion.bind(anim_nodes)
	act_node = anim_nodes["act"]


## Einmal-Animation über die Gehbewegung legen (Schlag, Treffer, Übergabe). Gibt die Länge zurück.
func play_action(anim: StringName) -> float:
	if anim_tree == null or not anim_tree.active or not anim_player.has_animation(anim):
		return 0.0
	if (anim in PedAnim.UPPER_ANIMS or String(anim).begins_with("kampf/")) and state != State.SIT:
		# Schlag und Übergabe nur mit dem Oberkörper: die Beine laufen oder stehen weiter
		(anim_nodes["upper"] as AnimationNodeAnimation).animation = anim
		anim_tree.set(PedAnim.P_UPPER, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	else:
		act_node.animation = anim
		anim_tree.set(PedAnim.P_ACT, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	return anim_player.get_animation(anim).length


func _set_move_anim(speed: float) -> void:
	# Mischung Stehen -> Gehen -> Joggen -> Rennen und Takt nach dem echten Tempo, damit die Füße nicht rutschen (`PedMotion`)
	gait_cur = motion.drive(anim_tree, gait_cur, speed, state == State.FIGHT or state == State.AIM, get_physics_process_delta_time())
	steps.tick(_step_dt)


## Schrittgeräusch nach zurückgelegter Strecke (Gehen etwa 0,6 m je Schritt, Joggen bis 1,3 m), räumlich und leise.
func _footsteps() -> void:
	var moved := global_position - _step_last_pos
	_step_last_pos = global_position
	moved.y = 0.0
	var on_foot := state != State.RAGDOLL and state != State.KO and state != State.STAGGER and state != State.DEAD
	if not on_foot or moved.length() > 1.0 or speed_now < 0.3:
		return
	_step_dist += moved.length()
	if _step_dist >= lerpf(0.6, 1.3, smoothstep(0.8, 3.5, speed_now)):
		_step_dist = 0.0
		Sfx.npc_step(global_position, speed_now)


## Weich drehen, höchstens `rate` rad/s.
func _turn_to(yaw: float, delta: float, rate := MAX_TURN_RATE) -> void:
	var diff := wrapf(yaw - look_yaw, -PI, PI)
	var step := clampf(diff * clampf(delta * 9.0, 0.0, 1.0), -rate * delta, rate * delta)
	look_yaw += step
	face(look_yaw)


## Das Modell schaut in Weltrichtung `yaw`. Immer hierüber: In einem Ladenraum ist schon der Elternknoten gedreht (Haus schräg zur Karte).
func face(yaw: float) -> void:
	model.rotation.y = yaw - global_rotation.y


func _physics_process(delta: float) -> void:
	# Leistung (Auftrag 56): Wer fern und eingefroren nur geht, steht oder sitzt, rechnet jeden vierten Schritt, mit der seither
	# vergangenen Zeit. Wer handelt, ist nie eingefroren (`ActorLod.is_acting`).
	if detail >= 2 and state in [State.WANDER, State.PAUSE, State.STAND, State.SIT]:
		_far_acc += delta
		_far_ticks += 1
		if _far_ticks < FAR_EVERY:
			return
		_step_dt = _far_acc
		delta = _far_acc
	else:
		_step_dt = delta
	_far_ticks = 0
	_far_acc = 0.0
	state_time += delta
	_asked_way = false
	if detail < 2:
		_footsteps()
	match state if climber == null or not climber.drive(self, delta) else -1:      # -1: klettert gerade (`ClimbPeople`)
		State.PAUSE:
			_do_pause(delta)
		State.WANDER:
			if cross.is_empty():
				_do_move(delta, WALK_SPEED * (1.0 - 0.4 * limp))
			else:
				_do_cross(delta)
		State.FLEE:
			var flee_factor: float = CrimeBalance.WOUNDED_SPEED if wounded else 1.0
			if limp > 0.0:
				flee_factor = minf(flee_factor, GoreBalance.LIMP_SPEED)
			var ev := {}
			flee_factor *= motion.pace * motion.flee_step(speed_now, delta, role == "civil" and detail == 0 and flee_min <= 0.0 and not wounded, ev)
			if ev.has("stumble"):
				play_action(&"gait/Stumble")
			elif ev.has("trip"):
				tripped = true
				start_ragdoll(velocity * 1.05 + Vector3(0, 0.4, 0))
				return
			_do_move(delta, FLEE_SPEED * flee_factor)
		State.STAGGER:
			_do_stagger(delta)
		State.RAGDOLL:
			_do_ragdoll(delta)
		State.GETUP:
			_do_getup(delta)
		State.KO:
			if crawling:
				_do_crawl(delta)
			else:
				_tick_settle(delta)
				# Wer noch blutet, bleibt liegen, bis er verblutet ist oder Hilfe kommt (`treat`)
				if state_time > (6.0 if role != "civil" else 14.0) and not bleeding:
					_fade_and_respawn()
		State.DEAD:
			_tick_settle(delta)
			if state_time > CrimeBalance.DEAD_LINGER:
				_fade_and_respawn()
		State.THREAT:
			_do_threat(delta)
		State.AIM:
			_do_aim(delta)
		State.STAND:
			_do_stand(delta)
		State.ORDER:
			_do_order(delta)
		State.FIGHT:
			_do_fight(delta)
		State.SIT:
			_do_sit(delta)
	if not _asked_way and detail < 2:
		# Wer steht, sitzt oder einem eigenen Weg folgt, meldet den anderen, wie schnell er wirklich ist, und kommt auch rechnerisch nicht
		# schneller vom Fleck. Sonst gibt die Ausweichrechnung zwei Gästen, die eng am Tisch sitzen, eine Fluchtgeschwindigkeit von 7 m/s,
		# und draußen auf dem Gehweg bleiben alle vor einem Phantom stehen (Auftrag 69)
		var real := Vector3(velocity.x, 0.0, velocity.z)
		if not agent.velocity.is_equal_approx(real):
			agent.velocity = real
		var top := maxf(real.length(), 0.01)
		if not is_equal_approx(agent.max_speed, top):
			agent.max_speed = top
	_tick_wounds(delta)   # Wunden (Blut, Verbluten) laufen auch bei weit entfernten Figuren weiter
	# Leistung (20.12.2026): Blick, Gesten, Animation und Mimik sind reine Optik. Holt die Engine in einem Bild mehrere
	# Physikschritte nach (unter 60 FPS), rechnet die Optik nur im ersten davon, mit der seither vergangenen Zeit. Vorher lief
	# sie in jedem Schritt: je langsamer das Bild, desto mehr Schritte, desto langsamer das nächste Bild (Abwärtsspirale).
	_vis_acc += delta
	var pf := Engine.get_process_frames()
	if pf != _vis_frame:
		_vis_frame = pf
		var vd := _vis_acc
		_vis_acc = 0.0
		if foot_lock != null:
			foot_lock.time += vd
			_hold_model(true)
		if detail == 0:
			_update_look(vd)
		if detail < 2:
			_update_layers(vd)
			_update_lod(vd)
			if figure_life != null:
				figure_life.step(vd)
	elif foot_lock != null and on_feet() and cam_dist < FiguresBalance.STEPS_RANGE:
		_hold_model(false)
	_update_gun(delta)
	if phone != null:
		var want := 1.0 if (phone_mode and state == State.STAND) else 0.0
		phone.amount = move_toward(phone.amount, want, delta * 3.0)
		if phone_prop != null:
			phone_prop.visible = phone.amount > 0.2


## Holt die Engine mehrere Physikschritte in einem Bild nach, steht die Haltung schon fest, während der Körper weiterläuft: Die Füße
## würden mitgeschleift. Das Modell bleibt deshalb bis zum nächsten Bild dort, wo seine Haltung gerechnet wurde (höchstens ein paar cm).
func _hold_model(fresh: bool) -> void:
	if _lag != Vector3.ZERO:
		# Sonst hat inzwischen jemand das Modell selbst gesetzt. Die Höhe zählt für sich: Das Hinken stellt sie auf 0, und der Rest
		# des Versatzes blieb dann für immer stehen (auf Treppen und beim Klettern lief das Modell seinem Körper davon).
		if is_equal_approx(model.position.x, _lag_at.x) and is_equal_approx(model.position.z, _lag_at.z):
			model.position.x -= _lag.x
			model.position.z -= _lag.z
		if is_equal_approx(model.position.y, _lag_at.y):
			model.position.y -= _lag.y
		_lag = Vector3.ZERO
	if _lag_yaw != 0.0:
		if is_equal_approx(model.rotation.y, _lag_yaw_at):
			model.rotation.y += _lag_yaw
		_lag_yaw = 0.0
	if fresh:
		_vis_pos = global_position
		_vis_yaw = model.rotation.y
		return
	var ahead := wrapf(model.rotation.y - _vis_yaw, -PI, PI)      # ebenso die Drehung, sonst dreht der stehende Fuß mit (Auftrag 66)
	if ahead != 0.0 and absf(ahead) < 0.5:
		_lag_yaw = ahead
		model.rotation.y -= ahead
		_lag_yaw_at = model.rotation.y
	var back := _vis_pos - global_position
	if back.length_squared() < 0.04:
		_lag = global_basis.inverse() * back
		model.position += _lag
		_lag_at = model.position


## Wunschgeschwindigkeit an die Ausweich-Rechnung geben; zurück kommt die Geschwindigkeit, die niemanden anrempelt.
func _avoid(desired: Vector3) -> Vector3:
	if no_avoid_left > 0.0:
		no_avoid_left -= get_physics_process_delta_time()
		return desired
	if detail >= 2:
		return desired          # ferne Figuren rechnen kein Ausweichen (Auftrag 55, Teil B)
	agent.max_speed = maxf(desired.length() * 1.3, 0.5)
	agent.velocity = desired
	_asked_way = true
	if not has_safe:
		return desired
	return Vector3(safe_velocity.x, 0.0, safe_velocity.z)


## `move_and_slide` mit Sparregel: Steht die Figur still auf festem Boden (kein fahrender Untergrund), reicht jeder
## `STILL_SLIDE_EVERY`-te Schritt; sobald sie sich bewegt oder den Boden verliert, rechnet sie wieder jeden Schritt.
func _slide() -> void:
	if is_on_floor() and absf(velocity.x) < STILL_SPEED and absf(velocity.z) < STILL_SPEED \
			and get_platform_velocity() == Vector3.ZERO and _still_ticks < STILL_SLIDE_EVERY - 1:
		_still_ticks += 1
		return
	_still_ticks = 0
	if state == State.WANDER and cam_dist > GLIDE_DIST and _glide_ticks < GLIDE_EVERY - 1 and is_on_floor() and not is_on_wall() \
			and get_platform_velocity() == Vector3.ZERO:
		_glide_ticks += 1
		global_position += Vector3(velocity.x * _step_dt, 0.0, velocity.z * _step_dt)
		return
	_glide_ticks = 0
	var rest := _step_dt - get_physics_process_delta_time()
	if rest > 0.001:
		global_position += Vector3(velocity.x * rest, 0.0, velocity.z * rest)       # `move_and_slide` geht nur einen Schritt weit
	move_and_slide()


func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
		if velocity.y < FALL_LOST and global_position.y < FALL_DEEP and (Engine.get_physics_frames() + int(get_instance_id() % FALL_EVERY)) % FALL_EVERY == 0:
			_catch_fall()
	else:
		velocity.y = -0.5


## Der Straßenboden ist eine dünne Fläche: Wer zwischen Auto und Boden gerät (ein Sanitäter an der Wagentür), kann darunter gedrückt werden
## und fiele endlos. Zurück auf den nächsten begehbaren Punkt, wenn der in der Nähe liegt (nicht auf Teststrecken ohne Netz).
func _catch_fall() -> void:
	if WorldDepth.is_below(global_position) and global_position.y > WorldDepth.fall_limit(global_position):
		return                                              # in der U-Bahn-Station liegt der Boden tiefer (Auftrag 62)
	if WorldDepth.over_water(global_position):
		return                                              # im Rhein schwimmt er (Auftrag 67, `RiverSwimmer`)
	var up := NavPoints.closest_any(get_world_3d().navigation_map, Vector3(global_position.x, 0.0, global_position.z))
	if Vector2(up.x - global_position.x, up.z - global_position.z).length() < 8.0:
		global_position = up + Vector3(0.0, 0.05, 0.0)
		velocity = Vector3.ZERO


func _do_pause(delta: float) -> void:
	if _go_home(delta):
		return
	steps.halt(5.0, delta)
	_apply_gravity(delta)
	_slide()
	speed_now = _slowing(4.0, delta)
	_set_move_anim(speed_now)
	if motion.spent > 0.0:
		# nach der Flucht: verschnaufen und sich nach der Gefahr umdrehen
		motion.rest_step(delta)
		if motion.spent > 0.3 and speed_now < 0.4 and flee_from != Vector3.ZERO:
			_face(yaw_to(flee_from), delta, 3.0)
	pause_time -= delta
	if pause_time <= 0.0:
		cross = {}
		if _try_civil_act():
			return
		if _begin_cross():
			return
		_pick_target(rng.randf_range(15.0, 45.0))
		_keep_off_rail()
		state = State.WANDER
		state_time = 0.0
		wander_time = 0.0
		_set_walk_call(walk_call and rng.randf() < 0.7)


## Tempo beim Stehenbleiben: mit Aufnahmen das wirkliche, sonst läuft es wie früher aus
func _slowing(rate: float, delta: float) -> float:
	return Vector2(velocity.x, velocity.z).length() if steps.on else move_toward(speed_now, 0.0, rate * delta)


func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Bordsteinhilfe: Wer gehen will, aber an einer niedrigen Kante hängt (Fahrbahn zum Gehweg, bis `CURB_STEP` hoch), steigt hinauf.
## Nur wenn er gegen eine Wand läuft und deutlich langsamer ist als gewollt; sonst kostet es nichts.
func _curb_help(from_pos: Vector3, wanted: Vector3, delta: float) -> void:
	var want := Vector2(wanted.x, wanted.z)
	if want.length() < 0.5 or not is_on_wall():
		return
	var got := Vector2(global_position.x - from_pos.x, global_position.z - from_pos.z).length() / maxf(delta, 0.0001)
	if got > want.length() * 0.5:
		return
	var step_dir := Vector3(want.x, 0.0, want.y).normalized()
	var ahead := step_dir * 0.45
	var up := Vector3.UP * CURB_STEP
	var lifted := global_transform.translated(up)
	if test_move(global_transform, up):
		return                                   # darüber ist Decke
	if test_move(lifted, ahead):
		return                                   # auch angehoben im Weg: eine echte Wand
	global_position += up + step_dir * 0.2
	velocity.y = 0.0


var _wall_t := 0.0                        # so lange drückt er schon gegen etwas (s)
var _wall_press := 0.0
var _wall_side := 1.0                     # auf dieser Seite geht er daran entlang (1 oder -1)
var _wall_left := 0.0                     # noch so lange (s)
var _wall_try := 0
var _wall_n := Vector3.ZERO
var _wall_from := Vector3.ZERO


## Steht etwas im Weg, das das Wegenetz nicht kennt (Bank, Kasten, Aufsteller, eine zu knapp genommene Ecke), geht er daran entlang, statt auf
## der Stelle zu laufen: zuerst zu der Seite, auf der sein Ziel liegt, danach zur anderen. Kostet nur etwas, wenn er wirklich an einer Wand hängt.
func _along_wall(want: Vector3, delta: float) -> Vector3:
	var speed := Vector2(want.x, want.z).length()
	if speed < 0.3:
		return want
	if _wall_t > 0.0 and _flat_dist(global_position, _wall_from) > ActorBalance.WALL_FREE:
		_wall_t = 0.0                                     # er ist wieder unterwegs
		_wall_try = 0
	if is_on_wall():
		var n := get_wall_normal()
		n.y = 0.0
		if n.length() > 0.1:
			_wall_n = n.normalized()
	var along := Vector3(-_wall_n.z, 0.0, _wall_n.x)
	if _wall_left > 0.0:
		_wall_left -= delta
		_wall_t += delta
		return (along * _wall_side + _wall_n * 0.25).normalized() * speed
	if not is_on_wall() or speed_now > speed * 0.4:
		return want
	if _wall_t == 0.0:
		_wall_from = global_position
	_wall_t += delta
	_wall_press += delta
	if _wall_press > ActorBalance.WALL_AFTER:
		_wall_press = 0.0
		_wall_try += 1
		_wall_side = -_wall_side if _wall_try > 1 else (1.0 if along.dot(want) >= 0.0 else -1.0)
		_wall_left = ActorBalance.WALL_ALONG * _wall_try          # zurück an der Stelle vorbei dauert es länger
	return want


## Fortschrittswache der Flucht: Kommt ein Fliehender 0,5 s nicht voran, sucht er ein neues Ziel (ohne Ausweichen); nach 1,5 s macht er einen kurzen
## Satz entlang des Wegs auf einen Punkt des Navigationsnetzes, statt stehen zu bleiben.
func _watch_flee(delta: float) -> void:
	_prog_t += delta
	if _prog_t < 0.5:
		return
	var moved := _flat_dist(global_position, _prog_pos)
	_prog_pos = global_position
	var dt := _prog_t
	_prog_t = 0.0
	if moved < FLEE_PROGRESS_MIN * dt:
		_prog_stuck += dt
	else:
		_prog_stuck = 0.0
		_hops = 0
		return
	if _prog_stuck >= 1.5:
		# Immer noch fest: ein kurzer Satz entlang des Wegs auf einen Punkt des Netzes (kein Verschwinden)
		_prog_stuck = 0.5
		var map := get_world_3d().navigation_map
		var next := agent.get_next_path_position()
		var dir := Vector3(next.x - global_position.x, 0.0, next.z - global_position.z)
		dir = dir.normalized() if dir.length() > 0.1 else Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)).normalized()
		_hops += 1
		if _hops >= 2 and flee_from != Vector3.ZERO:
			dir = Vector3(global_position.x - flee_from.x, 0.0, global_position.z - flee_from.z).normalized()   # weiter fest: vom Auslöser weg statt am Weg entlang
		var hop_to := NavPoints.closest(map, global_position + dir * minf(1.5 * _hops, 6.0))
		# Leeres Netz liefert den Ursprung: nie dorthin springen, nur kurze Sätze erlauben
		if _hops >= 3 and _flat_dist(hop_to, global_position) < 1.0:
			# Der Satz brachte nichts (Kante des Netzes): reihum andere Richtungen probieren, bis ein Punkt wirklich woanders liegt
			for k in 6:
				var a := rng.randf() * TAU
				var alt := NavPoints.closest(map, global_position + Vector3(cos(a), 0.0, sin(a)) * 4.0)
				if _flat_dist(alt, global_position) >= 1.5:
					hop_to = alt
					break
		if is_finite(hop_to.x) and is_finite(hop_to.z) and _flat_dist(hop_to, global_position) < 9.0:
			global_position = hop_to
		velocity = Vector3.ZERO
		_pick_target(flee_min + rng.randf_range(20.0, 40.0))
	elif _prog_stuck >= 0.5 and _prog_stuck - dt < 0.5:
		no_avoid_left = 2.0
		_pick_target(flee_min + rng.randf_range(20.0, 40.0))


## Fluchtziel für Fahrer: mehrere Richtungen um „weg vom Auslöser“ probieren, auf das Netz legen und das Ziel nehmen, dessen Weg
## am geradesten von `flee_from` wegführt (kein Umweg um den Block, keine Sackgasse).
## Je Physikschritt eine Richtung (`_tick_flee_goal`): Alle sieben Wege in einem Bild kosteten 20 bis 28 ms, das war als Ruck zu sehen (Auftrag 67).
## Bis das Ergebnis da ist, läuft er schon geradewegs los.
func _flee_goal(map: RID, dist: float) -> Vector3:
	var away := global_position - flee_from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.1 else Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU)
	var points := PackedVector3Array()
	for i in FLEE_CANDIDATES:
		var ang := (float(i) / float(FLEE_CANDIDATES - 1) - 0.5) * 2.4 + rng.randf_range(-0.15, 0.15)
		points.append(global_position + away.rotated(Vector3.UP, ang) * dist)
	_flee_try = {"points": points, "best": Vector3.ZERO, "score": -INF}
	return NavPoints.closest(map, global_position + away * dist)


static var _flee_step := -1               # Physikschritt der letzten Wegsuche: je Schritt sucht nur ein Fliehender, sonst rennt eine ganze Gruppe zugleich los


func _tick_flee_goal() -> void:
	var now := Engine.get_physics_frames()
	if now == _flee_step:
		return
	_flee_step = now
	var points: PackedVector3Array = _flee_try["points"]
	if not points.is_empty():
		var map := get_world_3d().navigation_map
		var base_gap := _flat_dist(global_position, flee_from)
		var p := NavPoints.closest(map, points[points.size() - 1])
		points.remove_at(points.size() - 1)
		_flee_try["points"] = points
		var path := NavigationServer3D.map_get_path(map, global_position, p, true, NAV_ALL)
		if path.size() < 2:
			return
		p = path[path.size() - 1]          # was wirklich erreichbar ist (liegt das Ziel auf einer abgeschnittenen Insel, endet der Weg davor)
		var length := 0.0
		for k in range(1, path.size()):
			length += _flat_dist(path[k - 1], path[k])
		var gain := _flat_dist(p, flee_from) - base_gap
		var score := gain - 0.6 * maxf(length - gain, 0.0)
		if score > float(_flee_try["score"]):
			_flee_try["score"] = score
			_flee_try["best"] = p
		return
	var best: Vector3 = _flee_try["best"]
	_flee_try = {}
	if best != Vector3.ZERO:
		agent.target_position = best


## Endet der Spaziergang zu nah am Gleis (Ecke einer Insel im Gehwegnetz, dahinter geht es nur über die Straße), streifte ihn dort die
## Bahn: lieber ein Platz in der Nähe mit Abstand zum Gleis. Findet er keinen, bleibt er, wo er ist.
func _keep_off_rail() -> void:
	var guard := Crossings.active
	var map := get_world_3d().navigation_map
	if guard == null or role != "civil" or detail >= 2 or not NavPoints.ready_for(map) or not guard.in_clearance(agent.get_final_position()):
		return
	for k in RAIL_TRIES:
		var p := NavPoints.closest(map, global_position + Vector3(rng.randf_range(2.0, 9.0), 0.0, 0.0).rotated(Vector3.UP, rng.randf() * TAU))
		if guard.in_clearance(p):
			continue
		agent.target_position = p
		if _flat_dist(agent.get_final_position(), p) < 0.6:
			return
	if not guard.in_clearance(global_position):
		agent.target_position = global_position


var _home := Vector3.INF                 # dorthin geht zurück, wer schlendert und auf der Straße steht (INF = alles gut)
var _home_t := 0.0
var _stay_t := 0.0
var _stay_turn := 0.0                    # so weit dreht `_stay_on_walk` gerade ab (rad), NAN = stehen bleiben


## Wer kein Ziel hat, hat auf der Straße nichts verloren: Hat ihn jemand hinuntergedrängt, ist er dorthin geflohen oder ausgewichen, geht
## er auf kürzestem Weg zurück auf den Gehweg, bevor er irgendetwas anderes tut. Ebenso tritt zurück, wer zu nah am Gleis steht, wenn die Bahn kommt.
func _go_home(delta: float) -> bool:
	if role not in ["civil", "customer"] or cross.get("phase", "go") != "go":
		return false
	_home_t -= delta
	if _home_t <= 0.0:
		_home_t = ActorBalance.STAY_EVERY if detail < 2 else ActorBalance.STAY_FAR
		_home = _find_home()
	if _home == Vector3.INF:
		return false
	var way := _home - global_position
	way.y = 0.0
	var v := way.normalized() * ActorBalance.STAY_SPEED * (1.0 - 0.4 * limp)
	_steer(v, 6.0, delta, false)
	_apply_gravity(delta)
	var was := global_position
	_slide()
	_curb_help(was, v, delta)
	speed_now = Vector2(velocity.x, velocity.z).length()
	if speed_now > 0.2 and not steps.on:
		_turn_to(atan2(-velocity.x, -velocity.z) + PI, delta)
	_set_move_anim(speed_now)
	return true


## Ein Schaulustiger oder jemand, der nach dem Ausweichen stehen geblieben ist, steht auf der Fahrbahn. Wen ein anderes System hält, den geht das nichts an.
func _stands_in_road(delta: float) -> bool:
	if role != "civil" or state_time < 2.0 or get_parent().name != &"Passanten" or has_meta("keep_live") or has_meta("crew") or is_in_group("life_people") or is_protected():
		return false
	_home_t -= delta
	if _home_t > 0.0:
		return false
	_home_t = ActorBalance.STAY_FAR
	return NavPoints.ready_for(get_world_3d().navigation_map) and NavPoints.on_road(global_position)


func _find_home() -> Vector3:
	var map := get_world_3d().navigation_map
	if not NavPoints.ready_for(map):
		return Vector3.INF
	var guard := Crossings.active
	var train := guard != null and guard.train_near(global_position)
	if not train and not NavPoints.on_road(global_position):
		return Vector3.INF
	var p := NavPoints.closest(map, global_position)
	if train and guard.in_clearance(p):
		# der nächste Gehwegpunkt liegt selbst am Gleis: der nächste mit Abstand
		var best := INF
		for k in 24:
			var q := NavPoints.closest(map, global_position + Vector3(1.0 + 0.8 * floorf(k / 8.0), 0.0, 0.0).rotated(Vector3.UP, TAU * k / 8.0))
			var d := _flat_dist(q, global_position)
			if d < best and not guard.in_clearance(q):
				best = d
				p = q
		if best == INF:
			return Vector3.INF
	# Dazwischen kann ein Bahnsteig oder eine Mauer liegen: dem Wegenetz folgen, nicht der Luftlinie
	var goal := p
	for q in NavigationServer3D.map_get_path(map, global_position, p, true, NAV_ALL):
		if _flat_dist(q, global_position) > 0.45:
			goal = q
			break
	var way := goal - global_position
	way.y = 0.0
	return goal + way.normalized() * 0.3        # ein Stück über den Rand hinaus


## Ein Schlendernder verlässt den Gehweg nicht, auch wenn ihn die anderen zur Seite drängen: Führte der nächste Schritt auf die Fahrbahn,
## dreht er so weit ab, dass er oben bleibt. Vor dem Gleis wartet er, wenn eine Bahn kommt.
func _stay_on_walk(v: Vector3) -> Vector3:
	if v.length_squared() < 0.01 or role not in ["civil", "customer"]:
		return v
	_stay_t -= _step_dt
	if _stay_t <= 0.0:
		_stay_t = ActorBalance.STAY_EVERY if detail < 2 else ActorBalance.STAY_FAR
		_stay_turn = 0.0
		var dir := v.normalized()
		if Crossings.active != null and Crossings.active.rail_wait(global_position, dir):
			_stay_turn = NAN
		elif NavPoints.on_road(global_position + dir * ActorBalance.STAY_LOOK):
			_stay_turn = NAN
			for a: float in [0.5, -0.5, 1.0, -1.0, 1.5, -1.5]:
				if not NavPoints.on_road(global_position + dir.rotated(Vector3.UP, a) * ActorBalance.STAY_LOOK):
					_stay_turn = a
					break
	if is_nan(_stay_turn):
		return Vector3.ZERO
	return v.rotated(Vector3.UP, _stay_turn) if _stay_turn != 0.0 else v


## Auftrag 56: ab und zu zum nächsten Übergang und hinüber (Anteil `ActorBalance.CROSS_SHARE`).
func _begin_cross() -> bool:
	if role != "civil" or Crossings.active == null or rng.randf() >= ActorBalance.CROSS_SHARE:
		return false
	cross = Crossings.active.near(global_position, _cross_last, rng)
	if cross.is_empty():
		return false
	_cross_last = cross["i"]
	agent.navigation_layers = NAV_WALK
	agent.target_position = cross["from"]
	state = State.WANDER
	state_time = 0.0
	wander_time = 0.0
	return true


## Hält diese Figur gerade eine Strecke über die Straße frei (`Crossings`)?
func holds_road() -> bool:
	return state == State.WANDER and cross.get("phase", "") in ["wait", "over"] or state == State.ORDER and _road_to != Vector3.INF


## Über einen Übergang: hingehen, am Rand stehen und nach beiden Seiten schauen, dann zügig hinüber. Auf den Gleisen bleibt niemand stehen,
## weil `may_go` die Bahn für die ganze Zeit vorausfragt.
func _do_cross(delta: float) -> void:
	var from: Vector3 = cross["from"]
	var to: Vector3 = cross["to"]
	cross["t"] = float(cross["t"]) + delta
	if cross["phase"] != "go" and _flat_dist(global_position, to) > _flat_dist(from, to) + ActorBalance.CROSS_ASTRAY:
		_leave_cross()                               # versetzt oder weggestoßen: Dieser Übergang ist nicht mehr seiner
		return
	match String(cross["phase"]):
		"go":
			_do_move(delta, WALK_SPEED * (1.0 - 0.4 * limp))
			if _flat_dist(global_position, from) < 1.1:
				cross["phase"] = "wait"
				cross["t"] = 0.0
				cross["look"] = rng.randf_range(float(ActorBalance.CROSS_LOOK[0]), float(ActorBalance.CROSS_LOOK[1]))
				state = State.WANDER
				_set_walk_call(false)
				Crossings.active.stats["started"] += 1
			elif state != State.WANDER:
				cross = {}                            # kommt nicht hin: weiter wie sonst
		"wait":
			# Zu nah am Gleis hielte die Bahn für ihn, und er wartet auf die Bahn: zurück an den Rand
			var back := from - global_position
			back.y = 0.0
			if back.length() > 0.25 and Crossings.active.in_clearance(global_position):
				_steer(back.normalized() * 0.9, 5.0, delta, true)
				_apply_gravity(delta)
				_slide()
				speed_now = Vector2(velocity.x, velocity.z).length()
			else:
				steps.halt(6.0, delta, 0.5)
				_apply_gravity(delta)
				_slide()
				speed_now = _slowing(5.0, delta)
			_set_move_anim(speed_now)
			_face(yaw_to(to), delta, 5.0)
			glance_timer = 1.0
			glance_yaw = 1.15 * (1.0 if fmod(float(cross["t"]), 1.4) < 0.7 else -1.0)      # links, rechts, links
			_road_t -= delta
			if float(cross["t"]) > float(cross["look"]) and _road_t <= 0.0:
				_road_t = 0.25
				if Crossings.active.may_go(self, global_position, to, ActorBalance.CROSS_SPEED, int(cross["i"])):
					cross["phase"] = "over"
					cross["t"] = 0.0
					glance_yaw = 0.0
					_prog_stuck = 0.0
				elif float(cross["t"]) > float(cross["look"]) + ActorBalance.CROSS_WISH:
					Crossings.active.wish(self, global_position, to, int(cross["i"]))
			if float(cross["t"]) > ActorBalance.CROSS_GIVE_UP * (ActorBalance.CROSS_RAIL_PATIENCE if cross["rail"] else 1.0):
				Crossings.active.stats["gave_up"] += 1
				_leave_cross()
		"over":
			var way := to - global_position
			way.y = 0.0
			if way.length() < 0.5:
				Crossings.active.stats["done"] += 1
				_leave_cross()
				return
			var v := way.normalized() * maxf(ActorBalance.CROSS_SPEED, float(cross.get("hurry", 0.0))) * (1.0 - 0.4 * limp)
			_steer(v, 6.0, delta, false)
			_apply_gravity(delta)
			var was := global_position
			_slide()
			_curb_help(was, v, delta)
			speed_now = Vector2(velocity.x, velocity.z).length()
			if speed_now > 0.2 and not steps.on:
				_turn_to(atan2(-velocity.x, -velocity.z) + PI, delta)
			_set_move_anim(speed_now)
			_prog_stuck = _prog_stuck + delta if speed_now < 0.4 else 0.0
			if _prog_stuck > 2.0 or float(cross["t"]) > 30.0:
				# etwas steht im Weg: auf dem Wegenetz darum herum auf den nächsten Gehweg
				_leave_cross()
				go_to(NavPoints.closest(get_world_3d().navigation_map, to), ActorBalance.CROSS_SPEED)


func _leave_cross() -> void:
	cross = {}
	state = State.PAUSE
	pause_time = rng.randf_range(0.1, 0.6)
	_walk_heading = atan2(velocity.z, velocity.x) if speed_now > 0.5 else _walk_heading


## Wer mit Ziel unterwegs ist (ORDER), wartet vor dem Gleis, wenn eine Bahn kommt; wer dabei geht und nicht rennt, schaut auch am Bordstein.
func _must_wait(dir: Vector3, delta: float) -> bool:
	var guard := Crossings.active
	if guard == null or dir == Vector3.ZERO:
		return false
	_road_t -= delta
	if _road_t > 0.0:
		return _road_hold
	_road_t = 0.2
	if _road_to != Vector3.INF and (NavPoints.on_walk(global_position) and _flat_dist(global_position, _road_to) < 3.0 or _road_wait > 25.0):
		_road_to = Vector3.INF
	_road_hold = guard.rail_wait(global_position, dir)
	if _road_hold or order_speed > ActorBalance.STROLL_MAX:
		return _road_hold
	if _road_to == Vector3.INF and NavPoints.on_walk(global_position) and not NavPoints.on_walk(global_position + dir * 0.9):
		var far := Vector3.INF
		for k in range(2, 13):
			if NavPoints.on_walk(global_position + dir * float(k) * 1.5):
				far = global_position + dir * float(k) * 1.5
				break
		if far != Vector3.INF and far.distance_to(global_position) > 3.5:
			if guard.may_go(self, global_position, far, order_speed) or _road_wait > 12.0:
				_road_to = far
				_road_wait = 0.0
			else:
				_road_wait += 0.2
				_road_hold = true
				state_time -= 0.2                    # Warten zählt nicht als Gehen (nach 30 s gäbe ORDER sonst auf)
	elif _road_to != Vector3.INF:
		_road_wait += 0.2
	return _road_hold


func _pick_target(dist: float) -> void:
	var map := get_world_3d().navigation_map
	agent.navigation_layers = NAV_ALL if state == State.FLEE else NAV_WALK        # auf der Flucht auch über die Straße (Auftrag 56)
	if state == State.FLEE and flee_min > 0.0 and flee_from != Vector3.ZERO:
		if NavigationServer3D.map_get_iteration_id(map) == 0:
			return                        # noch kein Netz: kein Ziel (sonst läuft die Figur zum Ursprung)
		agent.target_position = _flee_goal(map, dist)
		return
	var angle := rng.randf() * TAU
	if Balance.WANDER_PURPOSE and state != State.FLEE:
		angle = _wander_angle(map, dist)
	var wanted := global_position + Vector3(cos(angle), 0, sin(angle)) * dist
	if state == State.FLEE and flee_from != Vector3.ZERO:
		var away := (global_position - flee_from)
		away.y = 0
		wanted = global_position + away.normalized().rotated(Vector3.UP, rng.randf_range(-0.5, 0.5)) * dist
	var p := NavPoints.closest(map, wanted)
	agent.target_position = p
	if state != State.FLEE:
		_walk_heading = atan2(p.z - global_position.z, p.x - global_position.x)


## Spaziergang mit Richtung (19.12.2026, Rückmeldung „Wege der Personen“): Statt in einer ganz zufälligen Richtung zu gehen (und
## oft an einer Wand oder Kante zu enden, dann kehrt die Figur um), geht ein Passant ungefähr weiter, wohin er schon ging. Von
## `WANDER_CANDIDATES` Richtungen um seine bisherige Richtung wählt er die, bei der das Ziel auf dem Netz am weitesten weg liegt
## (nicht in einer Sackgasse), mit kleinem Abzug fürs Abbiegen; selten dreht er um. Eigener Zufall der Figur.
func _wander_angle(map: RID, dist: float) -> float:
	var base := _walk_heading if not is_nan(_walk_heading) else rng.randf() * TAU
	var best := base
	var best_score := -1.0e9
	for i in Balance.WANDER_CANDIDATES:
		var a := base + rng.randf_range(-1.0, 1.0) * Balance.WANDER_TURN
		if i == Balance.WANDER_CANDIDATES - 1 and rng.randf() < Balance.WANDER_UTURN_CHANCE:
			a = base + PI + rng.randf_range(-0.4, 0.4)
		var w := global_position + Vector3(cos(a), 0, sin(a)) * dist
		var q := NavPoints.closest(map, w)
		var reach := _flat_dist(q, global_position)
		var score := reach - absf(wrapf(a - base, -PI, PI)) * Balance.WANDER_TURN_COST
		if score > best_score:
			best_score = score
			best = a
	return best


func _do_move(delta: float, speed: float) -> void:
	if state == State.WANDER and _go_home(delta):
		return
	wander_time += delta
	_repick_cd -= delta
	if state == State.FLEE:
		flee_left -= delta
		if not _flee_try.is_empty() and flee_min > 0.0:
			_tick_flee_goal()
	if state == State.FLEE and flee_min > 0.0 and (agent.is_navigation_finished() or flee_left <= 0.0) and _flat_dist(global_position, flee_from) < flee_min:
		# Noch zu nah am Auslöser: weiter weglaufen, nie am Bordstein oder nach Ablauf der Zeit stehen bleiben
		flee_left = Balance.FLEE_TIME
		_prog_stuck = 0.0
		if _repick_cd <= 0.0:
			_repick_cd = 0.4        # höchstens alle 0,4 s neu wählen (leeres Netz, Insel: sonst jedes Bild sieben Wegsuchen)
			_pick_target(flee_min + rng.randf_range(20.0, 40.0))
	elif agent.is_navigation_finished() or wander_time > 40.0 or (state == State.FLEE and flee_left <= 0.0):
		pause_time = rng.randf_range(1.5, 6.0) + (2.5 if state == State.FLEE else 0.0)
		flee_min = 0.0
		state = State.PAUSE
		_set_walk_call(false)
		return
	var next := agent.get_next_path_position()
	var to := next - global_position
	to.y = 0
	var dir := to.normalized() if to.length() > 0.05 else Vector3.ZERO
	var sp := speed * (walk_factor if state == State.WANDER else 1.0)
	dir = WalkBlocks.steer(self, dir, next)          # um Tonnen, Räder und Masten herum (Auftrag 63)
	var target_vel := _avoid(dir * sp)
	if state == State.WANDER:
		target_vel = _along_wall(_stay_on_walk(target_vel), delta)
		if _wall_t > ActorBalance.WALL_GIVE_UP:
			_wall_t = 0.0                                 # hier geht es nicht weiter: umdrehen und woanders hin
			if not cross.is_empty():
				Crossings.active.stats["gave_up"] += 1
				cross = {}
			_wall_left = 0.0
			_wall_try = 0
			state = State.PAUSE
			pause_time = rng.randf_range(0.2, 0.8)
			return
	if state == State.FLEE and flee_min > 0.0 and dir != Vector3.ZERO and target_vel.length() < sp * 0.35:
		target_vel = dir * sp        # das Ausweichen bremst einen Flüchtenden nicht auf null (Auftrag 55, carjack2)
	_steer(target_vel, 5.0, delta, state == State.WANDER)
	_apply_gravity(delta)
	var from_pos := global_position
	_slide()
	_curb_help(from_pos, target_vel, delta)
	if state == State.FLEE and flee_min > 0.0:
		_watch_flee(delta)
	var flat := Vector2(velocity.x, velocity.z)
	speed_now = flat.length()
	if flat.length() > 0.2 and not steps.on:
		# Die Modelle schauen nach +Z (glTF), daher wird um 180° gedreht
		_turn_to(atan2(-flat.x, -flat.y) + PI, delta)
	_set_move_anim(speed_now)


## Geschwindigkeit zum Wunsch führen. Mit Aufnahmen (Auftrag 59) samt Loslaufen, Kurve und Blickrichtung; `calm` = niemand hat es eilig,
## dann gibt die Aufnahme das Tempo der ersten Schritte vor.
func _steer(target: Vector3, accel: float, delta: float, calm: bool) -> void:
	if steps.on:
		steps.move(target, accel, delta, calm)
		return
	velocity.x = move_toward(velocity.x, target.x, accel * delta)
	velocity.z = move_toward(velocity.z, target.z, accel * delta)


## Schlag, der immer umwirft (Prüfskripte, harte Treffer).
func hit(direction: Vector3) -> void:
	take_hit(direction, 999.0, global_position - direction)


## Schlag vom Spieler: Schaden, kurzes Zucken, dann je nach Charakter zurückschlagen, fliehen oder gaffen.
## Bei Gesundheit 0 fällt die Figur als Ragdoll, `direction` gibt die Wucht vor.
func take_hit(direction: Vector3, damage: float, attacker_pos: Vector3) -> void:
	if state == State.STAGGER:
		touch_part = ""
		return
	if state in [State.RAGDOLL, State.KO, State.GETUP, State.DEAD]:
		_hit_lying(direction, damage)
		return
	_stop_all()
	var was_fighting := state == State.FIGHT
	if damage < 900.0:
		damage *= fist_share()
	health -= damage
	Sfx.play_at("hit", global_position + Vector3(0, 1.2, 0), -3.0)
	provoked.emit(attacker_pos)
	if GoreBalance.ENABLED and damage > 0.0 and health < Balance.PED_HEALTH * 0.5:
		# Faustschlag, der blutig war: nur ein Hinweis (Blut an den Händen des Spielers), keine Wunde
		Events.send("ped_wounded", {"ped": self, "melee": true, "severity": 0.2, "site": {}, "part": "head", "dir": direction})
	if health <= 0.0:
		touch_part = ""
		_begin_stagger(direction)
		return
	var part := touch_part
	touch_part = ""
	play_action(&"Hit_Head" if part == "head" else &"Hit_Chest")
	_jolt_head(direction)
	if part != "" and part != "head":            # in den Körper: Der Kopf nickt nach vorn, statt zur Seite zu fliegen
		_jolt = Vector3(-0.42, _jolt.y * 0.3, _jolt.z * 0.3)
	flee_from = attacker_pos
	phone_mode = false
	match role:
		"officer", "dealer":
			return
		"customer":
			_begin_flee()
		_:
			if temper == "fight" or was_fighting:
				_hit_in_fight(was_fighting)
			elif temper == "flee" or stunned > 0:
				_begin_flee()
			else:
				stunned += 1                 # steht erst mal da und kann es nicht fassen; beim nächsten Schlag läuft er
				_begin_gawk()


## Tritt, Hieb oder Wurf auf einen Liegenden (Auftrag 65): der Körper gibt nach, es klatscht; daran stirbt niemand.
func _hit_lying(direction: Vector3, damage: float) -> void:
	var at := touch_point
	touch_point = Vector3.INF
	if is_protected() or damage >= 900.0:
		return
	var bone := "DEF-spine.002"
	if at.is_finite():
		var near := BodyHit.nearest(skeleton, look, at, ragdoll if state == State.RAGDOLL else null)
		if not near.is_empty():
			bone = near["bone"]
	else:
		at = _hips_world()
	stir(bone, _lying_push(direction) * clampf(damage * 1.6, 30.0, 60.0), at)
	Sfx.play_at("hit", at, -5.0)


## Richtung eines Stoßes auf einen Liegenden: Von oben federt der Körper vom Boden zurück, statt nur hineingedrückt zu werden.
static func _lying_push(d: Vector3) -> Vector3:
	return Vector3(d.x, maxf(absf(d.y) * 0.6, 0.35), d.z).normalized()


## Wer sich wehrt, steckt einen Schlag weg und macht weiter: Ein Treffer bringt ihn höchstens alle `FIGHT_FLINCH` s aus dem Ausholen
## (sonst käme gegen schnelles Klicken nie einer zum Zug). Unter `FIGHT_GIVE_UP` gibt er auf.
func _hit_in_fight(was_fighting: bool) -> void:
	if beaten or _scared_of_weapon():
		_begin_flee()
		return
	if health < Balance.PED_HEALTH * Balance.FIGHT_GIVE_UP and not _fight_roll("stur", Balance.FIGHT_STUBBORN):
		lose_fight()
		return
	if not was_fighting:
		_begin_fight(Balance.FIGHT_FIRST)
		return
	state = State.FIGHT
	if fight_time - fight_flinch > Balance.FIGHT_FLINCH:
		fight_flinch = fight_time
		fight_windup = -1.0
		fight_hit_pending = -1.0
		box.stop(anim_tree)
		fight_cd = maxf(fight_cd, 0.35)


## So viel eines Faustschlags kommt bei dieser Figur an (auch der Zuschlag aus `ActionMelee` rechnet damit).
func fist_share() -> float:
	return Balance.FIGHTER_TOUGH if role == "civil" and (temper == "fight" or state == State.FIGHT) and not beaten else 1.0


func _begin_fight(first: float) -> void:
	PedBox.prepare(anim_player)
	state = State.FIGHT
	state_time = 0.0
	fight_time = 0.0
	fight_flinch = -99.0
	fight_struck = -99.0
	fight_cd = first
	fight_windup = -1.0
	fight_hit_pending = -1.0


## Verloren: die einen heben die Hände („ist ja gut“) und gehen dann, die anderen laufen gleich.
func lose_fight() -> void:
	beaten = true
	fight_windup = -1.0
	fight_hit_pending = -1.0
	Events.send("fight_lost", {"ped": self, "pos": global_position})
	if _fight_roll("haende", 0.5):
		_stop_all()
		threat_from = flee_from
		threat_mode = "up"
		threat_left = rng.randf_range(2.2, 3.4)
		state = State.THREAT
		state_time = 0.0
	else:
		_begin_flee()


## Fester Wurf dieser Figur (gleicher Seed, gleiche Antwort), ohne die Würfelfolge ihres Alltags zu verschieben.
func _fight_roll(key: String, share: float) -> bool:
	return float(absi(hash("%s:%d" % [key, int(look.get("seed", 1))])) % 1000) < share * 1000.0


## Hat der Spieler etwas gezogen, das ihm Angst macht? Vor einer Schusswaffe laufen fast alle, vor Messer und Schläger etwa jeder Zweite.
func _scared_of_weapon() -> bool:
	var pl := _player()
	if pl == null:
		return false
	if bool(pl.get("weapon_drawn")):
		return not _fight_roll("waffe", Balance.FIGHT_VS_GUN)
	if bool(pl.get("melee_drawn")):
		return not _fight_roll("klinge", Balance.FIGHT_VS_BLADE)
	return false


## Auftrag 56: Der Kopf geht mit dem Schlag (Haken zur Seite, Aufwärtshaken nach oben, Überhand nach unten), `direction` in der Welt.
func _jolt_head(direction: Vector3) -> void:
	if skeleton == null or not direction.is_finite():
		return
	var d := (skeleton.global_basis.orthonormalized().inverse() * direction).limit_length(1.0)
	_jolt = Vector3(clampf(d.y * 1.0 + 0.12, -0.6, 0.75), d.x * 0.95, -d.x * 0.4)
	_jolt_t = 0.0


func _begin_flee(shots := false) -> void:
	motion.begin_flee(shots)
	_stop_all()
	state = State.FLEE
	state_time = 0.0
	wander_time = 0.0
	flee_left = Balance.FLEE_TIME
	if flee_min <= 0.0 and flee_from != Vector3.ZERO:
		# Wer auf der Fahrbahn erschrickt (außerhalb des Gehweg-Netzes), flieht mit Zielwahl und Fortschrittswache bis auf den Gehweg und weiter
		var np := NavPoints.closest(get_world_3d().navigation_map, global_position)
		if _flat_dist(np, global_position) > 0.5:
			flee_min = 30.0
	_pick_target(rng.randf_range(25.0, 45.0))


func _begin_gawk() -> void:
	_clear_act()
	state = State.STAND
	state_time = 0.0
	gawk_left = Balance.GAWK_TIME
	watch_player = true
	phone_mode = false


func _player() -> Node3D:
	if player_ref == null or not is_instance_valid(player_ref):
		player_ref = get_tree().get_first_node_in_group("player") as Node3D
	return player_ref


func _face(yaw: float, delta: float, rate := 8.0) -> void:
	if state in [State.STAND, State.PAUSE, State.WANDER] and steps.face(yaw, delta, speed_now):
		return                                # große Drehungen im Stand mit Schritten (Auftrag 59)
	_turn_to(yaw, delta, rate * 0.8)


## Yaw (Modell zeigt nach +Z) zu einem Weltpunkt hin.
func yaw_to(p: Vector3) -> float:
	var d := p - global_position
	return atan2(-d.x, -d.z) + PI


func can_talk() -> bool:
	return role == "customer" and state == State.STAND and not watch_player


## Gehe zu `p` mit `speed`; beim Ziel kommt `arrived` und die Figur steht.
func go_to(p: Vector3, speed := WALK_SPEED) -> void:
	path_points = PackedVector3Array()
	_clear_act()
	if state == State.AIM or state == State.THREAT:
		state = State.PAUSE
	_leave_seat_now()
	var same := state == State.ORDER and agent.navigation_layers == NAV_ALL and agent.target_position.distance_squared_to(p) < 0.25
	order_target = p
	order_speed = speed
	_road_to = Vector3.INF if state != State.ORDER else _road_to
	# Aufträge kommen oft jede halbe Sekunde neu: Steht das Ziel noch am selben Platz, bleibt der Weg (jede Suche kostet rund 1 ms)
	if not same or agent.is_navigation_finished():
		agent.navigation_layers = NAV_ALL
		agent.target_position = p
	state = State.ORDER
	state_time = 0.0
	wander_time = 0.0


## Auftrag 63, Hupe: einem Wagen bei `from` mit Fahrtrichtung `dir` Platz machen; `half` = so weit neben seiner Mitte ist Platz genug.
## Wer steht oder schlendert, geht zur näheren freien Seite ("aside"), wer schon quert oder ein Ziel hat, geht schneller ("hurry"). "" = nein.
func make_way(from: Vector3, dir: Vector3, half: float, speed: float) -> String:
	if climber != null:
		return ""                           # wer bei der Arbeit geführt wird, lässt sich nicht weghupen (Auftrag 69)
	if state == State.WANDER and cross.get("phase", "") == "over":
		cross["hurry"] = speed
		return "hurry"
	if state == State.ORDER:
		order_speed = maxf(order_speed, speed)
		return "hurry"
	if state not in [State.WANDER, State.PAUSE, State.STAND]:
		return ""
	var side := dir.cross(Vector3.UP).normalized()
	var off := (global_position - from).dot(side)
	var map := get_world_3d().navigation_map
	var space := get_world_3d().direct_space_state
	var best := Vector3.INF
	var best_cost := INF
	for sg: float in [1.0, -1.0]:
		for more: float in [0.85, 1.7, 3.0]:                 # `go_to` hält bis zu 0,8 m vor dem Ziel
			var q := NavPoints.closest_any(map, global_position + side * (sg * (half + more) - off))
			var at := (q - from).dot(side)
			if absf(at) < half:
				continue
			var cost := _flat_dist(q, global_position) + (0.0 if NavPoints.on_walk(q) else 1.5)      # lieber auf den Gehweg
			if not _ray(space, global_position + Vector3(0, 0.6, 0), q + Vector3(0, 0.6, 0)).is_empty():
				cost += 5.0                    # parkendes Auto oder Wand dazwischen
			if cost < best_cost and cost < 11.0:
				best_cost = cost
				best = q
	if best == Vector3.INF:
		return ""
	cross = {}
	_set_walk_call(false)
	go_to(best, speed)
	return "aside"


## Auf einem vorgegebenen Weg gehen (Punkt für Punkt, ohne Navigationsnetz; für Flächen, die nicht im Netz liegen, etwa Bahnsteige).
## Wie `go_to`: am Ende bleibt die Figur stehen und meldet `arrived`; `go_to`, Flucht und Treffer brechen den Weg ab.
func walk_path(points: PackedVector3Array, speed := WALK_SPEED) -> void:
	if points.is_empty():
		return
	_clear_act()
	if state == State.AIM or state == State.THREAT:
		state = State.PAUSE
	_leave_seat_now()
	path_points = points
	path_i = 0
	order_target = points[points.size() - 1]
	order_speed = speed
	state = State.ORDER
	state_time = 0.0
	wander_time = 0.0


## Stehen bleiben und sich beschäftigen: Handy, Umsehen, nervös warten, an der Wand lehnen, rauchen, telefonieren
## (nach Rolle aus `IdleActs`). `with_phone` = aufs Handy schauen.
func stand_still(with_phone := false) -> void:
	_clear_act()
	_leave_seat_now()                  # wer sitzt, stößt an nichts: ohne das sank er später durch den Boden
	if state == State.AIM or state == State.THREAT:
		state = State.PAUSE
	state = State.STAND
	state_time = 0.0
	watch_player = false
	stand_timer = rng.randf_range(2.0, 4.0)
	stand_yaw = look_yaw
	if with_phone:
		begin_act("phone")
	else:
		_next_act(role == "civil")          # Auftrag 56: wer stehen bleiben soll, geht nicht als Erstes zur nächsten Bank


func _do_stand(delta: float) -> void:
	if _stands_in_road(delta):
		_clear_act()
		watch_player = false
		state = State.PAUSE                  # `_go_home` führt ihn von der Fahrbahn
		pause_time = rng.randf_range(0.5, 2.0)
		return
	steps.halt(10.0, delta, 0.7)
	_apply_gravity(delta)
	_slide()
	speed_now = _slowing(6.0, delta)
	_set_move_anim(speed_now)
	var pl := _player()
	if watch_player and pl != null:
		if act != "":
			_clear_act()
		_face(yaw_to(pl.global_position), delta, 6.0)
		if role == "civil" or role == "customer":
			gawk_left -= delta
			if gawk_left <= 0.0:
				watch_player = false
				if role == "civil":
					state = State.PAUSE
					pause_time = rng.randf_range(0.5, 2.0)
		return
	if act_pending != "":
		var pending := act_pending
		act_pending = ""
		# Kam er gar nicht an (Weg versperrt, Zeit um, versetzt), glitte er sonst quer durch die Stadt auf den Platz
		var goal: Vector3 = seat.get("pos", global_position) if pending == "sit" else (lean_wall.get("feet", global_position) if pending == "lean" else global_position)
		if _flat_dist(goal, global_position) > Balance.ACT_REACHED:
			_free_seat()
			pending = "idle"
		if pending == "sit" and not seat.is_empty():
			_begin_sit()
			return
		begin_act(pending)
	elif act == "":
		_next_act()
	act_t += delta
	act_time -= delta
	if act_time <= 0.0:
		if role == "civil":
			_clear_act()
			state = State.PAUSE
			pause_time = rng.randf_range(0.5, 2.5)
			return
		_next_act()
	match act:
		"lean":
			_tick_lean(delta)
		"smoke":
			_tick_smoke(delta)
	if act == "lean" and not lean_wall.is_empty():
		_face(atan2((lean_wall["normal"] as Vector3).x, (lean_wall["normal"] as Vector3).z), delta, 3.0)
	else:
		# gelegentlich dreht sich die Figur neu: zum Spieler, wenn er nah ist, sonst irgendwohin
		stand_timer -= delta
		if stand_timer <= 0.0:
			stand_timer = rng.randf_range(3.0, 6.5)
			if pl != null and global_position.distance_to(pl.global_position) < 14.0 and rng.randf() < 0.45:
				stand_yaw = yaw_to(pl.global_position) + rng.randf_range(-0.25, 0.25)
			elif act in ["look", "idle", "nervous", "phone"]:
				stand_yaw = look_yaw + rng.randf_range(-1.6, 1.6)
		_face(stand_yaw, delta, 2.2)


func _do_order(delta: float) -> void:
	path_timer -= delta
	var own := not path_points.is_empty()
	var next := agent.get_next_path_position()
	var path_done := false
	if own:
		while path_i < path_points.size() and Vector2(global_position.x - path_points[path_i].x, global_position.z - path_points[path_i].z).length() < 0.4:
			path_i += 1
		path_done = path_i >= path_points.size()
		if not path_done:
			next = path_points[path_i]
	var to := next - global_position
	to.y = 0
	var done := path_done or (not own and (agent.is_navigation_finished() or Vector2(global_position.x - order_target.x, global_position.z - order_target.z).length() < 0.8)) or state_time > 30.0
	if done:
		path_points = PackedVector3Array()
	if done:
		state = State.STAND
		stand_timer = rng.randf_range(1.0, 3.0)
		stand_yaw = look_yaw
		arrived.emit()
		return
	var dir := to.normalized() if to.length() > 0.05 else Vector3.ZERO
	dir = WalkBlocks.steer(self, dir, next)
	var pace := order_speed if own else _corner_pace(order_speed)
	var tv := dir * pace if own else _avoid(dir * pace)       # eigener Weg: ohne Ausweichrechnung des Netzes
	if not own and _must_wait(dir, delta):
		tv = Vector3.ZERO                    # am Bordstein oder vor dem Gleis (Auftrag 56)
	elif not own:
		tv = _sidestep(tv, delta)
	_steer(tv, 6.0, delta, order_speed < FiguresBalance.JOG_FROM)
	_apply_gravity(delta)
	var was := global_position
	_slide()
	_curb_help(was, tv, delta)
	var flat := Vector2(velocity.x, velocity.z)
	speed_now = flat.length()
	if flat.length() > 0.2 and not steps.on:
		_turn_to(atan2(-flat.x, -flat.y) + PI, delta)
	_set_move_anim(speed_now)


## Wer rennt, bremst vor einer engen Ecke seines Weges ab, statt darüber hinauszuschießen und zurückzumüssen (dort steht oft ein Automat oder Mast).
func _corner_pace(speed: float) -> float:
	if speed <= ActorBalance.CORNER_PACE:
		return speed
	var path := agent.get_current_navigation_path()
	var i := agent.get_current_navigation_path_index()
	if i + 1 >= path.size():
		return speed
	var leg := path[i + 1] - path[i]
	var to := path[i] - global_position
	leg.y = 0.0
	to.y = 0.0
	if leg.length() < 0.3 or to.length() < 0.05:
		return speed
	var turn := absf(to.signed_angle_to(leg, Vector3.UP)) / PI      # 0 = geradeaus, 1 = zurück
	if turn < 0.2:
		return speed
	var slow := lerpf(speed, ActorBalance.CORNER_PACE, minf(turn * 2.0, 1.0))
	return minf(speed, sqrt(slow * slow + 2.0 * ActorBalance.CORNER_BRAKE * maxf(to.length() - 0.5, 0.0)))


## Kommt jemand mit Ziel nicht vom Fleck (Pfosten, Mülltonne, parkendes Auto genau in der Linie), geht er kurz schräg daran vorbei.
func _sidestep(tv: Vector3, delta: float) -> Vector3:
	if _side_t < 0.0:
		_side_t = minf(_side_t + delta, 0.0)
		return tv.rotated(Vector3.UP, _side_a)
	if steps.kind != "" and steps.kind != "start":
		return tv                                        # dreht sich gerade um oder hält an
	_side_t = _side_t + delta if speed_now < 0.25 * tv.length() else maxf(_side_t - 2.0 * delta, 0.0)
	# Wer festhängt, läuft immer wieder neu los: Das zählt mit, nur mit etwas mehr Geduld für den ersten Schritt
	if _side_t > (0.9 if steps.kind == "start" else 0.5):
		_side_t = -0.6
		_side_a = 1.25 if _side_a <= 0.0 else -1.25      # abwechselnd links und rechts
	return tv


func _do_fight(delta: float) -> void:
	var pl := _player()
	fight_time += delta
	fight_cd -= delta
	if pl == null or fight_time > 22.0 or GameState.down or pl.get("ride") != null:
		_end_fight()
		return
	var was := global_position
	var to := pl.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	if dist > Balance.FIGHT_LEAVE and fight_time > 1.0:
		_end_fight()
		return
	if fight_time > 0.35 and fight_windup < 0.0 and fight_hit_pending < 0.0 and role == "civil" and _scared_of_weapon():
		flee_from = pl.global_position
		_begin_flee(true)
		return
	path_timer -= delta
	var busy := fight_windup >= 0.0 or fight_hit_pending >= 0.0
	var moving := dist > Balance.PED_PUNCH_REACH * 0.8
	if moving:
		if path_timer <= 0.0:
			path_timer = 0.3
			agent.navigation_layers = NAV_ALL
			agent.target_position = pl.global_position
		var next := agent.get_next_path_position()
		var d2 := next - global_position
		d2.y = 0
		# von weitem rennt er, die letzten Meter kommt er mit erhobenen Fäusten näher
		var pace := lerpf(1.9, 3.9, clampf((dist - 2.2) / 2.5, 0.0, 1.0))
		var tv := d2.normalized() * pace if d2.length() > 0.05 else Vector3.ZERO
		tv = _keep_apart(tv)
		velocity.x = move_toward(velocity.x, tv.x, 9.0 * delta)
		velocity.z = move_toward(velocity.z, tv.z, 9.0 * delta)
	else:
		var side := _keep_apart(_punch_step(to, dist))
		velocity.x = move_toward(velocity.x, side.x, 12 * delta)
		velocity.z = move_toward(velocity.z, side.z, 12 * delta)
	_apply_gravity(delta)
	_slide()
	if moving:
		_curb_help(was, velocity if Vector2(velocity.x, velocity.z).length() > 0.6 else to.normalized() * 3.0, delta)
	speed_now = Vector2(velocity.x, velocity.z).length()
	_face(yaw_to(pl.global_position), delta, 10.0)
	_set_move_anim(speed_now)
	box.tick(delta)
	if fight_windup >= 0.0:
		fight_windup -= delta
		if fight_windup < 0.0:
			if not box.active():
				play_action(&"Punch_Cross" if fight_cross else &"Punch_Jab")
			Sfx.play_at("punch", global_position + Vector3(0, 1.3, 0), -6.0)
			fight_hit_pending = Balance.FIGHT_IMPACT
	elif fight_hit_pending >= 0.0:
		fight_hit_pending -= delta
		if fight_hit_pending < 0.0:
			if dist < Balance.PED_PUNCH_REACH + 0.4 and pl.has_method("take_damage"):
				pl.take_damage(Balance.PED_PUNCH_DAMAGE * (Balance.FIGHT_CROSS_MULT if fight_cross else 1.0), global_position)
				fight_landed += 1
			fight_hit_pending = -1.0
			fight_struck = fight_time
	elif not busy and dist < Balance.PED_PUNCH_REACH and fight_cd <= 0.0 and _my_turn():
		fight_cd = Balance.FIGHT_WINDUP + Balance.FIGHT_IMPACT + rng.randf_range(Balance.FIGHT_AGAIN[0], Balance.FIGHT_AGAIN[1])
		fight_cross = rng.randf() < Balance.FIGHT_CROSS
		fight_windup = Balance.FIGHT_WINDUP
		box.start(self, anim_player, fight_cross, int(look.get("seed", 1)) * 131 + int(fight_time * 60.0))


## Schritt in den Schlag hinein und danach wieder heraus (nur mit den Schlägen aus Aufnahmen)
func _punch_step(to: Vector3, dist: float) -> Vector3:
	if not box.active():
		return Vector3.ZERO
	if fight_hit_pending >= 0.0:
		return to.normalized() * PedBox.STEP if dist > PedBox.REACH else Vector3.ZERO
	return -to.normalized() * PedBox.BACK if fight_windup < 0.0 and dist < Balance.PED_PUNCH_REACH * 0.7 else Vector3.ZERO


## Haltung im Kampf: Fäuste oben, beim Ausholen geht eine Faust samt Schulter zurück, beim Schlag gehört der Arm der Animation.
## Der gerade Schlag kommt mit links, der harte mit rechts (so sind `Punch_Jab` und `Punch_Cross` gebaut).
func _fight_pose() -> void:
	fight_posed = true
	PedBox.prepare(anim_player)                     # auch, wenn „Neue Schläge“ erst mitten im Kampf angeht
	var hitter := "main" if fight_cross == main_right else "off"
	var arms := {"main": "box_main", "off": "box_off"} if HandBox.enabled() else {"main": "guard_main", "off": "guard_off"}
	if box.active():
		arms = {"main": "", "off": ""}              # beide Arme und der Rumpf kommen aus der Aufnahme
		layers.want_twist = 0.0
	elif fight_windup >= 0.0:
		arms[hitter] = "windup"
		layers.want_twist = -0.65 if fight_cross else 0.5
	elif fight_hit_pending >= 0.0 or fight_time - fight_struck < 0.22:
		arms[hitter] = ""
		layers.want_twist = 0.25 if fight_cross else -0.2
	layers.set_arm("main", arms["main"])
	layers.set_arm("off", arms["off"])


## Genug: der Kampf ist aus, ohne dass jemand verloren hat (Spieler weg, am Boden oder in der Bahn).
func _end_fight() -> void:
	fight_windup = -1.0
	fight_hit_pending = -1.0
	state = State.PAUSE
	state_time = 0.0
	pause_time = 2.0
	Events.send("fight_over", {"ped": self})


## Mehrere gegen einen schlagen abwechselnd, nie im selben Augenblick.
func _my_turn() -> bool:
	var now := Engine.get_physics_frames()
	if now - _last_blow < int(Balance.FIGHT_TURNS * Engine.physics_ticks_per_second) and now >= _last_blow:
		return false
	_last_blow = now
	return true


## Kämpfer stehen nicht ineinander: wer einem anderen näher als 0,95 m kommt, weicht zur Seite.
func _keep_apart(tv: Vector3) -> Vector3:
	if brawl_mates.is_empty():
		return tv
	for m: Variant in brawl_mates:
		if not is_instance_valid(m) or m == self or not (m as Node3D).is_inside_tree():
			continue
		var away := global_position - (m as Node3D).global_position
		away.y = 0.0
		var d := away.length()
		if d < 0.95:
			tv += (away / d if d > 0.05 else Vector3.RIGHT.rotated(Vector3.UP, look_yaw)) * (0.95 - d) * 3.5
	return tv.limit_length(3.9)


## Blick: der Spieler, wenn er nah ist und vorn; sonst gelegentlich ein Blick umher. Dazu die Idle-Variante.
func _update_look(delta: float) -> void:
	if look_pose == null:
		return
	var active_anim := state not in [State.RAGDOLL, State.GETUP, State.KO, State.STAGGER, State.DEAD]
	var want_w := 0.0
	var want_yaw := 0.0
	var want_pitch := 0.0
	if active_anim:
		var pl := _player()
		var target_known := false
		if pl != null and (curious or watch_player):
			var eye := global_position + Vector3(0, 1.62, 0)
			var pe := pl.global_position + Vector3(0, 1.6, 0)
			var d := pe - eye
			var flat := Vector2(d.x, d.z)
			var dist := flat.length()
			var rng_ok := dist < LOOK_RANGE or (watch_player and dist < 25.0)
			if rng_ok and dist > 0.4:
				# Winkel zur Blickrichtung des Körpers (nach +Z des Modells)
				var to_yaw := atan2(d.x, d.z)    # Modell-Yaw, bei dem die Figur zum Ziel schaut
				var rel := wrapf(to_yaw - look_yaw, -PI, PI)
				if absf(rel) < deg_to_rad(110.0) or watch_player:
					want_yaw = clampf(rel, -LOOK_MAX_YAW, LOOK_MAX_YAW)
					want_pitch = clampf(atan2(d.y, dist), -LOOK_MAX_PITCH, LOOK_MAX_PITCH)
					want_w = 1.0
					target_known = true
		twist_want = 0.0
		if state == State.FLEE:
			# Auf der Flucht schaut man nach vorn und ab und zu über die Schulter (Auftrag 56)
			target_known = true
			want_w = 0.0
			if motion.look_back > 0.0 and flee_from != Vector3.ZERO:
				var side := 1.0 if wrapf(yaw_to(flee_from) - look_yaw, -PI, PI) >= 0.0 else -1.0
				want_yaw = side * FiguresBalance.LOOK_BACK_YAW
				want_pitch = 0.0
				want_w = 1.0
				twist_want = side * FiguresBalance.LOOK_BACK_TWIST
		if not target_known and state in [State.STAND, State.PAUSE, State.WANDER, State.SIT]:
			# ab und zu umsehen
			var gp: Array = IdleActs.glance(act) if state == State.STAND else [1.5, 5.0, 0.9]
			glance_timer -= delta
			if glance_timer <= 0.0:
				glance_timer = rng.randf_range(float(gp[0]), float(gp[1]))
				var width: float = gp[2]
				glance_yaw = rng.randf_range(-width, width) if rng.randf() < 0.7 else 0.0
				glance_pitch = rng.randf_range(-0.15, 0.2)
			want_yaw = glance_yaw if state != State.WANDER or cross.get("phase", "") == "wait" else glance_yaw * 0.3
			want_pitch = glance_pitch
			want_w = 0.85
			# Wer sich umsieht, dreht den Oberkörper ein Stück mit (Teil des Blicks)
			var share: float = float(IdleActs.ACTS[act].get("twist", 0.0)) if (state == State.STAND and IdleActs.ACTS.has(act)) else 0.0
			twist_want = want_yaw * share
			want_yaw -= twist_want
		if phone_mode and state == State.STAND:
			want_w = 0.0
	look_w = move_toward(look_w, want_w, delta * (6.0 if state == State.FLEE else 2.5))
	look_yaw_cur = lerp_angle(look_yaw_cur, want_yaw, clampf(delta * 5.0, 0.0, 1.0))
	look_pitch_cur = lerpf(look_pitch_cur, want_pitch, clampf(delta * 5.0, 0.0, 1.0))
	look_pose.weight = look_w
	look_pose.yaw = look_yaw_cur
	look_pose.pitch = look_pitch_cur
	if _jolt_t < JOLT_TIME:
		_jolt_t += delta
		# schnell herum, langsam zurück
		look_pose.jolt = _jolt * smoothstep(0.0, 0.07, _jolt_t) * (1.0 - smoothstep(0.12, JOLT_TIME, _jolt_t))
	elif look_pose.jolt != Vector3.ZERO:
		look_pose.jolt = Vector3.ZERO
	# Idle-Variante (Gesten) wechselt ab und zu weich
	idle_var_timer -= delta
	if idle_var_timer <= 0.0:
		idle_var_timer = rng.randf_range(4.0, 10.0)
		idle_var_target = 1.0 if rng.randf() < 0.3 else 0.0
	idle_var = move_toward(idle_var, idle_var_target, delta * 0.8)
	anim_tree.set(PedAnim.P_IDLE_VAR, idle_var)
	anim_tree.set(PedAnim.P_SIT_VAR, sit_talk)


## Stufe der Aktualisierung (Auftrag 55, Teil B; gesetzt von `ActorLod`): 0 nah (alles), 1 mittel (kein Blick, kein Schatten),
## 2 fern (Animation und Skelett eingefroren, keine Ausweichrechnung). Ferne Figuren gleiten in ihrer letzten Pose über den Weg.
func set_detail(level: int) -> void:
	level = clampi(level, 0, 2)
	if level == detail:
		return
	var was := detail
	detail = level
	if (was == 0) != (level == 0):
		_set_shadows(level == 0)
	if level >= 1 and look_pose != null:
		look_w = 0.0
		look_pose.weight = 0.0
	if level == 2:
		_freeze_far()
	elif was == 2:
		_thaw_far()


func _set_shadows(on: bool) -> void:
	if model == null or not is_instance_valid(model):
		return
	# Netze, die später dazukommen (Zigarette, Handy, Wunden) oder wegfallen, werden bei jedem Wechsel neu gelesen; gemerkt wird der
	# ursprüngliche Wert (manches wirft von Haus aus keinen Schatten). Freigegebene Netze nie über eine getypte Variable anfassen.
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var id := n.get_instance_id()
		if not _shadow_orig.has(id):
			_shadow_orig[id] = n.get_meta(LeuteModell.OLD)[7] if n.has_meta(LeuteModell.OLD) else (n as MeshInstance3D).cast_shadow
		# Auftrag 68: Die realistischen Leute sagen selbst, welcher Knoten Schatten wirft (`LeuteModell.CAST`)
		(n as MeshInstance3D).cast_shadow = n.get_meta(LeuteModell.CAST, _shadow_orig[id]) if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if n.name == LeuteModell.SHADOW:
			(n as MeshInstance3D).visible = on
	for id in _shadow_orig.keys():
		if not is_instance_id_valid(id):
			_shadow_orig.erase(id)


func _freeze_far() -> void:
	if state in [State.RAGDOLL, State.GETUP, State.KO, State.DEAD, State.STAGGER]:
		detail = 1               # wer fällt oder liegt, wird nicht eingefroren
		return
	_frozen_anim = anim_tree != null and anim_tree.active
	if _frozen_anim:
		anim_tree.active = false
	if skeleton != null:
		_frozen_mode = skeleton.modifier_callback_mode_process
		skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	if agent != null:
		agent.avoidance_enabled = false
	has_safe = false


func _thaw_far() -> void:
	if skeleton != null:
		skeleton.modifier_callback_mode_process = _frozen_mode as Skeleton3D.ModifierCallbackModeProcess
	if _frozen_anim and anim_tree != null and state not in [State.RAGDOLL, State.KO, State.DEAD]:
		anim_tree.active = true
		# Wer sitzt, setzt sich nicht plötzlich aufrecht in die Bank (der Zustand lief eingefroren weiter)
		PedAnim.playback(anim_tree).start(&"Sit" if (state == State.SIT and sit_stage < 2) else &"Stand")
	_frozen_anim = false
	if agent != null:
		agent.avoidance_enabled = true
	has_safe = false


## Ferne Figuren rechnen ihre Animation seltener (Abstand zur Kamera).
func _update_lod(delta: float) -> void:
	if anim_tree == null or not anim_tree.active:
		_skeleton_manual(frozen and (state == State.KO or state == State.DEAD))      # liegt still: kostet nichts
		return
	_skeleton_manual(true)
	lod_timer -= delta
	if lod_timer <= 0.0:
		lod_timer = 0.5
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			var off := global_position - cam.global_position
			var d := off.length()
			cam_dist = d
			lod_every = 1 if d < 20.0 else (2 if d < 38.0 else (4 if d < 65.0 else 8))
			# Auftrag 56: weit außerhalb des Blicks reicht die nächste Stufe; dort wird öfter nachgesehen, falls der Spieler sich umdreht
			if d > UNSEEN_DIST and off.dot(-cam.global_transform.basis.z) < d * UNSEEN_DOT:
				lod_every = maxi(lod_every, UNSEEN_EVERY)
				lod_timer = 0.1
	anim_acc += delta
	lod_tick += 1
	if lod_tick >= lod_every:
		lod_tick = 0
		anim_tree.advance(anim_acc)
		skeleton.advance(anim_acc)
		anim_acc = 0.0


## Leistung (Auftrag 56): Die Aufsätze des Skeletts (Haltung, Blick, Arme …) laufen nur zusammen mit der Animation. Im Takt der Engine
## rechnete jede Figur ihr Skelett zweimal je Bild, ferne trotz seltenerer Animation in jedem Bild. Ohne Animation (Ragdoll, liegend)
## gilt wieder der Takt der Engine.
func _skeleton_manual(on: bool) -> void:
	if skeleton == null:
		return
	var want := Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL if on else Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_IDLE
	if skeleton.modifier_callback_mode_process != want:
		skeleton.modifier_callback_mode_process = want


## Harter Treffer: kurz taumeln (Treffer-Animation, Schritt nach hinten), dann fällt die Figur als Ragdoll
## mit den Geschwindigkeiten aus der Animation weiter.
func _begin_stagger(direction: Vector3) -> void:
	if detail >= 2:
		set_detail(1)
	_stop_all()
	phone_mode = false
	phone.amount = 0.0
	state = State.STAGGER
	state_time = 0.0
	hit_dir = Vector3(direction.x, 0.0, direction.z).normalized()
	if hit_dir.length() < 0.1:
		hit_dir = Vector3.BACK.rotated(Vector3.UP, look_yaw)
	lod_every = 1
	var anim := &"Hit_Head" if rng.randf() < 0.3 else &"Hit_Chest"
	play_action(anim)
	prev_pose = Ragdoll.pose_of(ragdoll, skeleton)
	prev_dt = 0.016
	stagger_vel = hit_dir * 2.4
	# Gesicht zum Schläger drehen lassen wäre falsch: der Körper kippt in Schlagrichtung
	velocity = stagger_vel


func _do_stagger(delta: float) -> void:
	_apply_gravity(delta)
	stagger_vel = stagger_vel.move_toward(Vector3.ZERO, delta * 5.0)
	velocity.x = stagger_vel.x
	velocity.z = stagger_vel.z
	_slide()
	lod_tick = lod_every
	if state_time > STAGGER_TIME:
		start_ragdoll(hit_dir * 1.6 + Vector3(0, 0.3, 0), true)
		return
	prev_pose = Ragdoll.pose_of(ragdoll, skeleton)
	prev_dt = delta


func start_ragdoll(impulse_velocity: Vector3, from_stagger := false) -> void:
	if detail >= 2:
		set_detail(1)           # eine ferne, eingefrorene Figur taut vor dem Sturz auf (Auftrag 55, Teil B)
	_stop_all()
	phone_mode = false
	phone.amount = 0.0
	state = State.RAGDOLL
	state_time = 0.0
	ragdoll_rest_time = 0.0
	collision_layer = 0
	set_physics_process(true)
	var dt := prev_dt if from_stagger else 0.0
	var prev: Dictionary = prev_pose if from_stagger else {}
	var base := Vector3(stagger_vel.x, 0.0, stagger_vel.z) if from_stagger else Vector3.ZERO
	anim_tree.active = false
	_skeleton_manual(false)
	if not from_stagger:
		base = impulse_velocity
	Ragdoll.start(ragdoll, skeleton, prev, dt, base)
	if from_stagger:
		Ragdoll.push(ragdoll, impulse_velocity, 1.0)
		if hit_bone != "":                    # der Treffer zeigt sich dort, wo er saß
			Ragdoll.nudge(ragdoll, skeleton, hit_bone, hit_dir * 9.0, to_global(hit_at))
	hit_bone = ""
	frozen = false
	lay_since = -1.0


func _pb(bone: String) -> PhysicalBone3D:
	return Ragdoll.body(ragdoll, bone)


## Hüfte in Weltkoordinaten; während der Simulation zählt der Physik-Körper.
func _hips_world() -> Vector3:
	if state == State.RAGDOLL:
		return Ragdoll.bone_world(ragdoll, skeleton, "DEF-hips").origin
	return skeleton.global_transform * skeleton.get_bone_global_pose(hips_bone).origin


## Weckt einen Liegenden (K.O., tot) oder Aufstehenden: Aus der gezeichneten Lage wird wieder ein beweglicher Körper, ohne Ruck. Danach
## nimmt er Stöße an (`stir`) und legt sich von selbst wieder hin; wie lange er schon lag, bleibt gemerkt. Gibt false, wenn er nicht liegt.
func wake_body() -> bool:
	if state == State.RAGDOLL:
		return true
	if not (state in [State.KO, State.DEAD, State.GETUP]) or skeleton == null or not is_inside_tree():
		return false
	var pose: Array[Transform3D] = []
	BodyHit.drawn(skeleton, func() -> void:
		for i in skeleton.get_bone_count():
			pose.append(skeleton.get_bone_global_pose(i)))
	if state != State.GETUP:
		lay_since = state_time
		lay_ko = not dead
	settling = false
	crawling = false
	frozen = false
	blend.amount = 0.0
	blend.snapshot.clear()
	blend.seq = []
	blend.seq_time = -1.0
	anim_tree.active = false
	_bake(pose)
	_skeleton_manual(false)
	BodyHit.drawn(skeleton, func() -> void: pass)          # der Simulator übernimmt die Lage der Knochen beim Zeichnen
	state = State.RAGDOLL
	state_time = 0.0
	ragdoll_rest_time = 0.0
	collision_layer = 0
	speed_now = 0.0
	velocity = Vector3.ZERO
	Ragdoll.start(ragdoll, skeleton, {}, 0.0, Vector3.ZERO)
	ragdoll.set_meta(&"mode", "stir")
	return true


## Ein Liegender bekommt etwas ab: Stoß (N·s) am Körperteil `bone` an der Stelle `at`.
func stir(bone: String, impulse: Vector3, at: Vector3) -> void:
	if wake_body():
		Ragdoll.nudge(ragdoll, skeleton, bone, impulse, at)
		state_time = minf(state_time, 0.4)


## Knochen fest in diese Lage setzen (Skelettraum).
func _bake(pose: Array[Transform3D]) -> void:
	for i in pose.size():
		var up := skeleton.get_bone_parent(i)
		var l := pose[i] if up < 0 else pose[up].orthonormalized().affine_inverse() * pose[i]      # ohne die Größe der Figur, sonst schrumpfen kleine Leute beim Hinlegen
		skeleton.set_bone_pose_position(i, l.origin)
		skeleton.set_bone_pose_rotation(i, l.basis.get_rotation_quaternion())


func _do_ragdoll(delta: float) -> void:
	Ragdoll.update(ragdoll, delta)
	var mode := String(ragdoll.get_meta(&"mode", ""))
	var blown_from := BLOWN_SPEED
	var max_time := RAGDOLL_MAX_TIME
	var rest_from := 0.6
	if mode == "flung":
		blown_from = maxf(BLOWN_SPEED, float(ragdoll.get_meta(&"cap", 0.0)) * 1.3)
		max_time = PhysicsBalance.FLUNG_MAX_TIME
	elif mode == "stir":
		rest_from = 0.3
	var blown := Ragdoll.max_speed(ragdoll) > blown_from     # Physik ist ausgerastet: sofort sauber hinlegen
	if state_time > rest_from and Ragdoll.at_rest(ragdoll):
		ragdoll_rest_time += delta
	else:
		ragdoll_rest_time = 0.0
	if blown and not ragdoll.has_meta(&"calmed"):
		# Einmal darf er sich fangen: Tempo raus und weiterfallen, statt ihn aus dem Flug in eine Pose zu ziehen
		ragdoll.set_meta(&"calmed", true)
		Ragdoll.calm_down(ragdoll)
		return
	if not blown and ragdoll_rest_time < 0.25 and state_time < max_time:
		return
	# Jeder bleibt liegen, wie er gefallen ist, auch an die Wand gelehnt oder zusammengesackt. Gelegt wird nur, wer im Boden steckt oder in
	# der Luft hängt.
	var clean := not blown and LyingCheck.can_stay(ragdoll, skeleton)
	ragdoll.remove_meta(&"calmed")
	var lain := lay_since
	lay_since = -1.0
	if crawl_pending and not dead and not blown:
		crawl_pending = false
		_begin_crawl()
		return
	if dead or stay_down or (lain >= 0.0 and lay_ko):
		# Erschossen oder schwer verletzt: bleibt liegen (die Würfel unten werden dafür nicht gebraucht)
		if clean:
			_freeze_pose()
		else:
			_settle_clean()
		state = State.DEAD if dead else State.KO
		state_time = maxf(lain, 0.0)
		knocked_out = true
		return
	# 65 % stehen wieder auf, die anderen bleiben liegen (K.O.); Polizisten stehen immer auf
	if can_get_up_always or tripped or rng.randf() < 0.65:
		_begin_getup()       # blendet aus jeder Lage (auch aus einem Knoten) in die saubere Liegepose und steht auf
	else:
		if clean:
			_freeze_pose()    # Pose halten, Physik aus (kein Zittern mehr)
		else:
			_settle_clean()   # Knoten: weich in eine saubere Liegepose übergehen
		state = State.KO
		state_time = 0.0
		knocked_out = true


## Liegende Pose einfrieren: Körper aus, Knochenposen bleiben.
func _freeze_pose() -> void:
	var world_pose: Array[Transform3D] = []
	for i in skeleton.get_bone_count():
		world_pose.append(Ragdoll.bone_world(ragdoll, skeleton, skeleton.get_bone_name(i)))
	var hips := world_pose[hips_bone].origin
	Ragdoll.stop(ragdoll)
	global_position = Vector3(hips.x, _ground_y(hips), hips.z)       # die Figur gehört dorthin, wo sie liegt (Lache, Helfer, Überrollen)
	var inv := skeleton.global_transform.affine_inverse()
	blend.snapshot.clear()
	for i in world_pose.size():
		blend.snapshot.append(inv * world_pose[i])
	blend.seq = []
	blend.seq_time = -1.0
	blend.amount = 1.0
	settling = false
	_bake(blend.snapshot)          # die Lage steht jetzt in den Knochen selbst: das Skelett rechnet nicht mehr (`_update_lod`)
	frozen = true


func _ensure_keys() -> void:
	if pose_keys.is_empty():
		pose_keys = PoseLib.key_poses(skeleton, anim_player)


## Ausrichtung am Boden: Figur so setzen, dass die gelegte Pose (Hüfte bei x=z=0) unter der liegenden Hüfte liegt,
## Kopfrichtung wie die liegende Figur. Gibt true zurück, wenn die Figur auf dem Rücken liegt.
func _align_to_lying() -> bool:
	var hips := _hips_world()
	var head_w: Vector3 = Ragdoll.bone_world(ragdoll, skeleton, "DEF-head").origin
	var chest := _pb("DEF-spine.002")
	var face_up := true
	if chest:
		var idx := skeleton.find_bone("DEF-spine.002")
		var delta_basis: Basis = Ragdoll.bone_world(ragdoll, skeleton, "DEF-spine.002").basis * skeleton.get_bone_global_rest(idx).basis.inverse()
		face_up = (delta_basis * Vector3.BACK).y >= 0.0   # Vorderseite zeigt nach oben
	# Kopfrichtung waagerecht: Rücken = Kopf nach -Z des Modells, Bauch = Kopf nach +Z
	var dir := head_w - hips
	dir.y = 0.0
	var yaw := look_yaw
	if dir.length() > 0.05:
		dir = dir.normalized()
		var head_model_z := -1.0 if face_up else 1.0
		# Modell-Yaw so, dass Rotation(yaw) * (0,0,head_model_z) == dir
		yaw = atan2(dir.x, dir.z) - (0.0 if head_model_z > 0.0 else PI)
	global_position = Vector3(hips.x, _ground_y(hips), hips.z)
	rotation.y = 0.0
	look_yaw = yaw
	face(yaw)
	return face_up


## Weiches Überblenden von der Ragdoll-Lage in die saubere Pose (gleiche Stelle, gleiche Richtung).
func _settle_clean() -> void:
	_ensure_keys()
	var world_pose: Array[Transform3D] = []
	for i in skeleton.get_bone_count():
		world_pose.append(Ragdoll.bone_world(ragdoll, skeleton, skeleton.get_bone_name(i)))
	var face_up := _align_to_lying()
	Ragdoll.stop(ragdoll)
	var inv := skeleton.global_transform.affine_inverse()
	blend.snapshot.clear()
	for i in world_pose.size():
		blend.snapshot.append(inv * world_pose[i])
	blend.seq = [[0.0, pose_keys["back" if face_up else "belly"]]]
	blend.seq_time = 0.0
	blend.amount = 1.0
	settle_time = 0.0
	settling = true


func _begin_getup() -> void:
	_ensure_keys()
	var world_pose: Array[Transform3D] = []
	for i in skeleton.get_bone_count():
		world_pose.append(Ragdoll.bone_world(ragdoll, skeleton, skeleton.get_bone_name(i)))
	var face_up := _align_to_lying()
	Ragdoll.stop(ragdoll)
	var inv := skeleton.global_transform.affine_inverse()
	blend.snapshot.clear()
	for i in world_pose.size():
		blend.snapshot.append(inv * world_pose[i])
	getup_face_up = face_up
	blend.amount = 1.0
	settling = false
	blend.seq = PoseLib.get_up_sequence(pose_keys, getup_face_up)
	blend.seq_time = 0.0
	collision_layer = 8
	anim_tree.active = true
	PedAnim.playback(anim_tree).start(&"Stand")
	_set_move_anim(0.0)
	state = State.GETUP
	state_time = 0.0
	speed_now = 0.0


func _ground_y(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.5, 0), p + Vector3(0, -3, 0), 1)
	var ground_hit := get_world_3d().direct_space_state.intersect_ray(q)
	return (ground_hit["position"] as Vector3).y if not ground_hit.is_empty() else p.y


func _do_getup(delta: float) -> void:
	_apply_gravity(delta)
	velocity.x = 0
	velocity.z = 0
	_slide()
	var seq_len: float = blend.seq[blend.seq.size() - 1][0]
	# erst weich aus der Ragdoll-Lage in die Abfolge, am Ende weich in die Animation
	blend.seq_time = minf(state_time, seq_len)
	if state_time < GETUP_BLEND_IN:
		blend.amount = 1.0 - PoseLib.smooth01(state_time / GETUP_BLEND_IN)
	elif state_time > seq_len:
		blend.amount = 0.0
	else:
		blend.amount = 0.0
	if state_time >= seq_len + GETUP_BLEND_OUT:
		blend.amount = 0.0
		blend.seq_time = -1.0
		blend.seq = []
		blend.snapshot.clear()
		if tripped:
			# nur gestolpert: weiter rennen
			tripped = false
			_begin_flee()
			return
		# Verärgert weglaufen
		health = Balance.PED_HEALTH * 0.6
		beaten = true                  # wer am Boden lag, fängt nicht noch mal an
		state = State.PAUSE
		pause_time = rng.randf_range(0.5, 1.5)
		if role == "customer" or temper == "flee":
			_begin_flee()
		elif role == "officer":
			stand_still()


func _fade_and_respawn() -> void:
	_clear_wounds()
	dead = false
	stay_down = false
	wounded = false
	shot_down = false
	threat_left = 0.0
	if role != "civil":
		retired.emit()
		queue_free()
		return
	health = Balance.PED_HEALTH
	beaten = false
	stunned = 0
	brawl_mates = []
	# Wer liegen bleibt, ist nach einer Weile weg: an anderer Stelle steht eine neue Person
	Ragdoll.stop(ragdoll)
	blend.snapshot.clear()
	blend.amount = 0.0
	blend.seq_time = -1.0
	blend.seq = []
	var map := get_world_3d().navigation_map
	var p := NavPoints.random_point_near(map, global_position, 60.0, 200.0)       # Auftrag 56: in der Nähe, nicht irgendwo auf der Karte
	global_position = p
	collision_layer = 8
	anim_tree.active = true
	PedAnim.playback(anim_tree).start(&"Stand")
	state = State.PAUSE
	pause_time = 1.0
	knocked_out = false


# --- Zeitvertreib im Stehen, Sitzen, Lehnen, Rauchen, Telefonieren (Daten in idle_acts.gd) ---

func _exit_tree() -> void:
	_free_seat()


## Alles beenden, was die Figur gerade „macht“ (Treffer, Flucht, Ragdoll): Haltung, Bank, Wand, Hand mit Handy.
func _stop_all() -> void:
	_clear_act()
	_set_walk_call(false)
	_leave_seat_now()


## Die Möglichkeiten dieser Figur jetzt: eine passende Wand in der Nähe, eine freie Bank.
func _caps() -> Dictionary:
	var c := {"wall": false, "seat": false}
	if float((IdleActs.ACTS["lean"]["w"] as Dictionary).get(role, 0.0)) > 0.0:
		lean_wall = _find_wall()
		c["wall"] = not lean_wall.is_empty()
	if role == "civil" and not Seats.list.is_empty():
		c["seat"] = not Seats.nearest_free(global_position, Balance.ACT_SIT_RADIUS).is_empty()
	c["coffee"] = String(look.get("carry", "")) == "coffee"     # Auftrag 55: nur wer einen Becher hat
	return c


## Nächsten Zeitvertreib wählen (Kunden, Dealer, Polizisten im Stehen).
## `stay` lässt weg, wofür man erst irgendwohin gehen müsste (Bank, Wand).
func _next_act(stay := false) -> void:
	_start_act(IdleActs.pick(role, rng, {"coffee": String(look.get("carry", "")) == "coffee"} if stay else _caps(), act))


func _start_act(act_name: String) -> void:
	match act_name:
		"lean":
			var feet: Vector3 = lean_wall["feet"]
			var far := Vector2(global_position.x - feet.x, global_position.z - feet.z).length() > 0.5
			if far:
				go_to(feet, WALK_SPEED * 0.85)
				act_pending = "lean"
				return
		"sit":
			var s := Seats.nearest_free(global_position, Balance.ACT_SIT_RADIUS)
			if s.is_empty():
				begin_act("idle")
				return
			s["taken"] = true
			var front: Vector3 = s["front"]
			var stand_at: Vector3 = (s["pos"] as Vector3) + front * Balance.ACT_SEAT_APPROACH
			go_to(stand_at, WALK_SPEED)
			seat = s
			act_pending = "sit"
			return
	begin_act(act_name)


## Ein Passant, dessen Pause endet, tut manchmal etwas, statt weiterzugehen. Gibt true zurück, wenn ja.
func _try_civil_act() -> bool:
	if role != "civil" or state != State.PAUSE or rng.randf() >= Balance.ACT_CIVIL_CHANCE:
		return false
	var act_name := IdleActs.pick(role, rng, _caps(), "")
	if act_name == "idle" or act_name == "look":
		return false
	_start_act(act_name)
	return state != State.PAUSE or act != ""


func begin_act(act_name: String) -> void:
	_clear_act()
	if not IdleActs.ACTS.has(act_name):
		act_name = "idle"
	if state != State.STAND:
		state = State.STAND
		state_time = 0.0
	act = act_name
	act_t = 0.0
	act_time = IdleActs.duration(act_name, rng)
	var spec: Dictionary = IdleActs.ACTS[act_name]
	phone_mode = bool(spec.get("phone_mode", false))
	var arms: Dictionary = spec.get("arms", {})
	if act_name == "lean":
		# Je Figur fest: Arme verschränkt oder eine Hand in der Tasche
		arms = {"main": "cross_main", "off": "cross_off"} if int(layers.phase * 10.0) % 2 == 0 else {"off": "pocket"}
		_begin_lean()
	layers.set_arm("main", String(arms.get("main", "")))
	layers.set_arm("off", String(arms.get("off", "")))
	layers.want_sway = float(spec.get("sway", 0.0))
	layers.want_tap = float(spec.get("tap", 0.0))
	layers.nervous_rate = 1.0 if act_name == "nervous" else 0.0
	var props: Array = spec.get("props", [])
	if "cig" in props:
		_ensure_cig()
		smoke_t = 0.0
		smoke_dragging = false
		smoke_hold = rng.randf_range(Balance.SMOKE_HOLD_MIN, Balance.SMOKE_HOLD_MAX)
	if "phone_call" in props:
		_ensure_call()
		layers.want_head_roll = ActLayers.HEAD_ROLL_MAX * 0.4 * (1.0 if main_right else -1.0)
	glance_timer = minf(glance_timer, 0.4)


## Zeitvertreib beenden: Hände frei, Haltung zurück. Die Wand wird in `_update_layers` weich verlassen.
func _clear_act() -> void:
	act = ""
	act_pending = ""
	phone_mode = false
	smoke_dragging = false
	if layers != null:
		layers.set_arm("main", "")
		layers.set_arm("off", "")
		layers.want_sway = 0.0
		layers.want_tap = 0.0
		layers.want_lean_leg = 0.0
		layers.want_twist = 0.0
		layers.want_head_roll = 0.0
		layers.nervous_rate = 0.0
	twist_want = 0.0
	if state == State.ORDER or state == State.STAND:
		pass


## Beim Gehen telefonieren: Hand am Ohr, der Kopf neigt sich dazu.
func _set_walk_call(on: bool) -> void:
	if layers == null:
		return
	if on:
		_ensure_call()
		layers.set_arm("main", "call")
		layers.want_head_roll = ActLayers.HEAD_ROLL_MAX * 0.4 * (1.0 if main_right else -1.0)
	elif act != "call":
		layers.set_arm("main", "")
		layers.want_head_roll = 0.0


func _update_layers(delta: float) -> void:
	if layers == null:
		return
	var live := state not in [State.RAGDOLL, State.GETUP, State.KO, State.STAGGER, State.DEAD]
	layers.enabled = live and cam_dist < Balance.ANIM_FAR_DISTANCE
	_update_hands_layer(delta, live)
	if not live:
		return
	layers.want_twist = twist_want if state == State.STAND or state == State.FLEE else 0.0
	if state == State.FIGHT:
		_fight_pose()
	elif fight_posed:
		fight_posed = false
		box.stop(anim_tree)
		layers.set_arm("main", "")
		layers.set_arm("off", "")
	layers.step(delta)
	# Anlehnen: weich hinein und wieder heraus
	if act != "lean":
		lean_amt = move_toward(lean_amt, 0.0, delta / Balance.LEAN_TIME)
	model.rotation.x = -lean_angle * PoseLib.smooth01(lean_amt)
	layers.want_lean_leg = 1.0 if (act == "lean" and lean_amt > 0.8) else 0.0
	# Zigarette und Telefon nur in der Hand, solange die Hand oben ist
	var main_w: float = layers.arm_w["main"]
	var pose: String = layers.arm_pose["main"]
	if cig_prop != null:
		cig_prop.visible = pose.begins_with("smoke") and main_w > 0.15
		if cig_ember != null:
			var drag := 1.0 if smoke_dragging else 0.0
			cig_ember.emission_energy_multiplier = lerpf(cig_ember.emission_energy_multiplier, 1.2 + drag * 3.5, clampf(delta * 4.0, 0.0, 1.0))
	if call_prop != null:
		call_prop.visible = pose == "call" and main_w > 0.15


func _begin_lean() -> void:
	if lean_wall.is_empty():
		lean_wall = _find_wall()
	if lean_wall.is_empty():
		return
	lean_from = global_position
	lean_angle = asin(clampf((Balance.LEAN_FEET_GAP - Balance.LEAN_BACK_DEPTH) / (Balance.LEAN_SHOULDER_HEIGHT * model.scale.x), 0.0, 0.3))


func _tick_lean(delta: float) -> void:
	if lean_wall.is_empty():
		return
	lean_amt = move_toward(lean_amt, 1.0, delta / Balance.LEAN_TIME)
	var feet: Vector3 = lean_wall["feet"]
	var k := PoseLib.smooth01(lean_amt)
	global_position = Vector3(lerpf(lean_from.x, feet.x, k), global_position.y, lerpf(lean_from.z, feet.z, k))


func _tick_smoke(delta: float) -> void:
	smoke_t += delta
	if smoke_dragging:
		if smoke_t >= Balance.SMOKE_DRAG_TIME:
			smoke_dragging = false
			smoke_t = 0.0
			smoke_hold = rng.randf_range(Balance.SMOKE_HOLD_MIN, Balance.SMOKE_HOLD_MAX)
			layers.set_arm("main", "smoke_hold")
			_puff()
	elif smoke_t >= smoke_hold:
		smoke_dragging = true
		smoke_t = 0.0
		layers.set_arm("main", "smoke_drag")


## Rauchwölkchen vor dem Gesicht, nur für Figuren in der Nähe der Kamera.
func _puff() -> void:
	if cam_dist > 30.0:
		return
	if puff == null:
		puff = CPUParticles3D.new()
		puff.emitting = false
		puff.one_shot = true
		puff.amount = 7
		puff.lifetime = 1.9
		puff.explosiveness = 0.85
		puff.direction = Vector3(0, 0.6, 1)
		puff.spread = 28.0
		puff.initial_velocity_min = 0.12
		puff.initial_velocity_max = 0.3
		puff.gravity = Vector3(0, 0.05, 0)
		puff.scale_amount_min = 0.6
		puff.scale_amount_max = 1.1
		puff.local_coords = false
		var q := QuadMesh.new()
		q.size = Vector2(0.1, 0.1)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.vertex_color_use_as_albedo = true
		m.albedo_color = Color(0.78, 0.8, 0.84, 0.5)
		var soft := GradientTexture2D.new()
		soft.fill = GradientTexture2D.FILL_RADIAL
		soft.fill_from = Vector2(0.5, 0.5)
		soft.fill_to = Vector2(0.5, 0.0)
		var sg := Gradient.new()
		sg.set_color(0, Color(1, 1, 1, 1))
		sg.set_color(1, Color(1, 1, 1, 0))
		soft.gradient = sg
		m.albedo_texture = soft
		q.material = m
		puff.mesh = q
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 0.55))
		g.set_color(1, Color(1, 1, 1, 0.0))
		puff.color_ramp = g
		puff.position = Vector3(0, 1.58, 0.16)
		model.add_child(puff)
	puff.restart()
	puff.emitting = true


func _ensure_cig() -> void:
	if cig_prop != null:
		return
	cig_prop = BoneAttachment3D.new()
	cig_prop.bone_name = "DEF-hand.R" if main_right else "DEF-hand.L"
	skeleton.add_child(cig_prop)
	var body := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0062
	cm.bottom_radius = 0.0062
	cm.height = 0.11
	cm.radial_segments = 6
	body.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.9, 0.88, 0.82)
	body.material_override = mat
	# Handknochen: Y zu den Fingern, Z zum Daumen, die Handfläche liegt bei −X (rechts) bzw. +X (links)
	var palm_x := -1.0 if main_right else 1.0
	body.position = Vector3(palm_x * 0.032, 0.15, 0.0)
	body.rotation = Vector3(PI * 0.5, 0, 0)
	ItemLook.dress(body, "zigarette")            # Auftrag 58
	cig_prop.add_child(body)
	var tip := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.0075
	sm.height = 0.015
	sm.radial_segments = 6
	sm.rings = 3
	tip.mesh = sm
	cig_ember = StandardMaterial3D.new()
	cig_ember.albedo_color = Color(0.5, 0.12, 0.04)
	cig_ember.emission_enabled = true
	cig_ember.emission = Color(1.0, 0.42, 0.1)
	cig_ember.emission_energy_multiplier = 1.2
	tip.material_override = cig_ember
	tip.position = Vector3(palm_x * 0.032, 0.15, -0.055)
	cig_prop.add_child(tip)
	cig_prop.visible = false


func _ensure_call() -> void:
	if call_prop != null:
		return
	call_prop = BoneAttachment3D.new()
	call_prop.bone_name = "DEF-hand.R" if main_right else "DEF-hand.L"
	skeleton.add_child(call_prop)
	var pm := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.012, 0.13, 0.065)
	pm.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.05, 0.06, 0.08)
	pm.material_override = mat
	pm.position = Vector3((-1.0 if main_right else 1.0) * 0.03, 0.07, 0.0)
	call_prop.add_child(pm)
	if ItemLook.on:                              # Auftrag 58: das einfache Handy, der Schirm zum Ohr
		var side := -1.0 if main_right else 1.0
		pm.mesh = ItemLook.mesh("handy_fern")
		pm.material_override = ItemLook.solid()
		pm.basis = Basis(Vector3(0, 0, -side), Vector3(0, 1, 0), Vector3(side, 0, 0)).scaled(Vector3.ONE * 0.7)
	call_prop.visible = false


# --- Sitzen ---

func _begin_sit() -> void:
	var sc := model.scale.x
	var front: Vector3 = seat["front"]
	var spos: Vector3 = seat["pos"]
	state = State.SIT
	state_time = 0.0
	sit_stage = 0
	sit_t = 0.0
	sit_from = global_position
	sit_out = spos + front * Balance.ACT_SEAT_APPROACH
	sit_out.y = global_position.y
	sit_to = spos + front * Balance.SIT_HIPS_BACK * sc
	sit_to.y = spos.y - (Balance.SIT_HIPS_UP - Balance.SIT_JOINT_ABOVE_SEAT) * sc
	collision_mask = 0
	velocity = Vector3.ZERO
	act = "sit"
	act_time = IdleActs.duration("sit", rng)
	sit_talk = 0.0
	sit_talk_target = 0.0
	sit_talk_timer = rng.randf_range(3.0, 8.0)
	phone_mode = false
	PedAnim.playback(anim_tree).travel(&"Sit")


func _do_sit(delta: float) -> void:
	velocity = Vector3.ZERO
	speed_now = 0.0
	sit_t += delta
	var face: float = seat["face"] if not seat.is_empty() else look_yaw
	match sit_stage:
		0:
			global_position = sit_from.lerp(sit_to, PoseLib.smooth01(sit_t / Balance.ACT_SIT_SLIDE))
			_turn_to(face, delta, 5.0)
			if sit_t >= Balance.ACT_SIT_ENTER_WAIT:
				sit_stage = 1
				sit_t = 0.0
		1:
			global_position = sit_to
			_turn_to(face, delta, 5.0)
			act_time -= delta
			sit_talk_timer -= delta
			if sit_talk_timer <= 0.0:
				sit_talk_timer = rng.randf_range(3.0, 8.0)
				sit_talk_target = 1.0 if (sit_talk_target < 0.5 and rng.randf() < 0.4) else 0.0
			sit_talk = move_toward(sit_talk, sit_talk_target, delta * 0.8)
			if act_time <= 0.0:
				sit_stage = 2
				sit_t = 0.0
				PedAnim.playback(anim_tree).travel(&"Stand")
		2:
			global_position = sit_to.lerp(sit_out, PoseLib.smooth01(sit_t / Balance.ACT_SIT_EXIT_TIME))
			if sit_t >= Balance.ACT_SIT_EXIT_TIME:
				_leave_seat_now()
				state = State.PAUSE
				pause_time = rng.randf_range(0.4, 1.5)
				state_time = 0.0


## Bank sofort verlassen (Treffer, Befehl): Kollision wieder an, Platz frei.
func _leave_seat_now() -> void:
	if state == State.SIT:
		collision_mask = 1
		state = State.PAUSE
		if anim_tree != null and anim_tree.active:
			PedAnim.playback(anim_tree).start(&"Stand")
		sit_talk = 0.0
		act = ""
	_free_seat()


func _free_seat() -> void:
	if not seat.is_empty():
		seat["taken"] = false
		seat = {}


## Wand in der Nähe: eine ebene, durchgehende Fläche (Strahlen auf mehreren Höhen und seitlich treffen dieselbe Ebene).
## Gibt {point, normal, feet} zurück, `feet` = Standort der Füße vor der Wand, oder ein leeres Dictionary.
func _find_wall() -> Dictionary:
	var space := get_world_3d().direct_space_state
	var o := global_position + Vector3(0, 1.2, 0)
	var best := {}
	var best_d := Balance.LEAN_WALL_RANGE
	for i in 8:
		var a := float(i) * PI / 4.0
		var dir := Vector3(sin(a), 0, cos(a))
		var ray_hit := _ray(space, o, o + dir * best_d)
		if ray_hit.is_empty():
			continue
		var n: Vector3 = ray_hit["normal"]
		if absf(n.y) > 0.2 or n.dot(dir) > -0.7:
			continue
		var hp: Vector3 = ray_hit["position"]
		var d := o.distance_to(hp)
		var side := Vector3(-n.z, 0, n.x)
		var ok := true
		for off in [Vector3(0, -0.5, 0), Vector3(0, 0.4, 0), side * 0.4, side * -0.4]:
			var h2 := _ray(space, o + off, o + off - n * (d + 0.5))
			if h2.is_empty() or absf(n.dot((h2["position"] as Vector3) - hp)) > 0.1:
				ok = false
				break
		if not ok:
			continue
		best_d = d
		var feet := hp + n * Balance.LEAN_FEET_GAP
		feet.y = global_position.y
		best = {"point": hp, "normal": n, "feet": feet}
	return best


func _ray(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1))


# --- Schusswaffen, Bedrohung, Tod (Auftrag 54, Teil „Überfälle“) ---
# Alles hier greift nur, wenn jemand schießt oder zielt. Fäuste (`take_hit`) bleiben, wie sie waren.

## Liegende Pose weich in die saubere Lage überblenden (K.O. und Tote).
func _tick_settle(delta: float) -> void:
	if settling:
		settle_time += delta
		blend.amount = 1.0 - PoseLib.smooth01(settle_time / 0.5)
		if settle_time >= 0.5:
			blend.amount = 0.0
			blend.snapshot.clear()
			settling = false
			if not crawling and (state == State.KO or state == State.DEAD):       # liegt: Lage in die Knochen, das Skelett ruht (wie `_freeze_pose`)
				var pose: Array[Transform3D] = []
				BodyHit.drawn(skeleton, func() -> void:
					for i in skeleton.get_bone_count():
						pose.append(skeleton.get_bone_global_pose(i)))
				blend.snapshot = pose
				blend.seq = []
				blend.seq_time = -1.0
				blend.amount = 1.0
				_bake(pose)
				frozen = true


## Trefferzone: "head", "torso" (auch die Arme) oder "legs", aus dem Körperteil, das der Stelle am nächsten ist (Auftrag 65). Ohne Skelett
## wie früher aus der Höhe.
func zone_of(hit_pos: Vector3) -> String:
	var near := part_at(hit_pos)
	if not near.is_empty():
		return near["zone"]
	var s: float = model.scale.y if model != null else 1.0
	var rel := (hit_pos.y - global_position.y) / maxf(s, 0.5)
	if rel >= CrimeBalance.ZONE_HEAD_FROM:
		return "head"
	if rel < CrimeBalance.ZONE_LEGS_BELOW:
		return "legs"
	return "torso"


## Körperteil an einer Stelle: {zone, part, side, bone, lpos, lnormal, dist} (`BodyHit.nearest`), leer ohne Skelett.
func part_at(at: Vector3) -> Dictionary:
	return BodyHit.nearest(skeleton, look, at, ragdoll if state == State.RAGDOLL else null) if skeleton != null else {}


## Figuren, die das Spiel braucht, nehmen keinen Schaden und lassen sich nicht bedrohen: Hein (Gruppe `dealer`), der
## Waffenhändler (`arms_dealer`) und alle in der Gruppe `protected` (Kontakte der Missionen).
## Steht auf eigenen Beinen (nicht am Fallen, Liegen oder Aufstehen)? Nur dann schiebt ein Schlag die Figur (Auftrag 56).
func on_feet() -> bool:
	return not dead and not (state in [State.RAGDOLL, State.GETUP, State.KO, State.STAGGER, State.DEAD, State.SIT])


func is_protected() -> bool:
	return is_in_group("dealer") or is_in_group("arms_dealer") or is_in_group("protected")


## Schuss aus einer Schusswaffe. `damage` ist der Grundschaden der Waffe, die Zone (aus der Trefferhöhe `hit_pos`) gibt den
## Faktor (`zone_mults` der Waffe, sonst `CrimeBalance.ZONE_MULT`). Gibt {zone, damage, killed, ped} zurück.
## Wer genug abbekommt, stirbt (`dead`, bleibt liegen); Beintreffer und schwere Verletzungen werfen um, sonst flieht der
## Getroffene humpelnd (Verkäufer heben die Hände, Polizisten bleiben stehen). Hein und der Waffenhändler nehmen keinen Schaden.
func take_shot(direction: Vector3, damage: float, shooter_pos: Vector3, hit_pos: Vector3, zone_mults := {}) -> Dictionary:
	var site := part_at(hit_pos)               # wo genau? Körperteil, Seite, Stelle auf der Haut
	var zone := String(site.get("zone", "torso"))
	var bone := String(site.get("bone", "DEF-spine.002"))
	var result := {"zone": zone, "damage": 0.0, "killed": false, "ped": self, "part": String(site.get("part", "")), "lying": false}
	var push := _lying_push(direction) * clampf(damage * CrimeBalance.LYING_PUSH, CrimeBalance.LYING_PUSH_MIN, CrimeBalance.LYING_PUSH_MAX)
	if dead or state == State.DEAD:
		# Ein Toter nimmt den Treffer an (Stoß, Wunde, Blut, Ton), stirbt aber kein zweites Mal und meldet nichts
		if is_protected():
			return result
		if state != State.STAGGER:
			stir(bone, push, hit_pos)
		result["lying"] = true
		_register_wound(site, String(result["part"]), String(site.get("side", "")), damage * 0.6, direction, hit_pos, true)
		Sfx.play_at("hit", hit_pos, -5.0)
		return result
	if is_protected():
		return result
	var mult: float = float(zone_mults.get(zone, CrimeBalance.ZONE_MULT[zone]))
	# Nur in den Arm: weniger. Liegt dahinter der Rumpf (Arm hängt vor der Brust), geht der Schuss durch und zählt voll
	var grazed := String(site.get("part", "")) == "arm" and not BodyHit.torso_behind(skeleton, look, hit_pos, direction, ragdoll if state == State.RAGDOLL else null)
	var dealt := damage * mult * (CrimeBalance.ARM_MULT if grazed else 1.0)
	result["damage"] = dealt
	last_zone = zone
	var part := String(site.get("part", ""))
	if part == "":
		part = "head" if zone == "head" else ("leg" if zone == "legs" else "chest")
	var side := String(site.get("side", ""))
	result["part"] = part
	last_part = part
	var had_phone := phone_mode or act == "phone" or act == "call" or (phone_prop != null and phone_prop.visible) or (call_prop != null and call_prop.visible)
	health -= dealt
	Sfx.play_at("hit", global_position + Vector3(0, 1.2, 0), -2.0)
	shot_taken.emit(shooter_pos)
	provoked.emit(shooter_pos)
	phone_mode = false
	var fatal := health <= 0.0
	_register_wound(site, part, side, dealt, direction, hit_pos, fatal)
	hit_bone = bone
	hit_at = to_local(hit_pos)
	if fatal:
		var lay := state in [State.RAGDOLL, State.KO, State.GETUP]
		die(direction)
		if lay:
			stir(bone, push, hit_pos)
		result["killed"] = true
		return result
	flee_from = shooter_pos
	_cry("help")
	var down_now := state in [State.RAGDOLL, State.KO, State.STAGGER, State.GETUP]
	if down_now:
		wounded = true
		result["lying"] = state != State.STAGGER
		if state != State.STAGGER:
			stay_down = true
			stir(bone, push, hit_pos)
		return result
	_stop_all()
	wounded = true
	_react_to_part(part, side, had_phone)
	var max_h: float = Balance.PED_HEALTH
	var collapse := (zone == "legs" and health < max_h * CrimeBalance.LEG_COLLAPSE_HEALTH) or health < max_h * 0.15 \
			or (GoreBalance.ENABLED and ((part == "chest" or part == "belly") and health < max_h * GoreBalance.TORSO_COLLAPSE_HEALTH)) \
			or (GoreBalance.ENABLED and part == "head")
	if collapse:
		stay_down = true
		# Auch wer den Treffer überlebt (Beamte mit Weste), ist von einem Schuss gefällt: die Streife ruft dann Verstärkung
		shot_down = true
		crawl_pending = GoreBalance.ENABLED and part == "leg" and role in GoreBalance.CRAWL_ROLES
		_begin_stagger(direction)
		return result
	if role == "officer" and part == "arm" and GoreBalance.ENABLED:
		no_aim_left = GoreBalance.ARM_NO_AIM_TIME
		if state == State.AIM:
			state = State.PAUSE
			state_time = 0.0
			pause_time = GoreBalance.ARM_NO_AIM_TIME
	play_action(&"Hit_Chest")
	match role:
		"officer":
			pass
		"dealer":
			threaten(shooter_pos)
		_:
			_begin_flee()
	return result


## Stirbt: fällt als Ragdoll und bleibt liegen (`State.DEAD`), nach `CrimeBalance.DEAD_LINGER` ersetzt `_fade_and_respawn` ihn.
func die(direction: Vector3) -> void:
	if dead:
		return
	dead = true
	shot_down = true
	wounded = false
	health = 0.0
	bleeding = false
	crawl_pending = false
	if crawling:
		# Beim Kriechen gestorben: sackt aus der Bewegung zusammen
		wake_body()
		lay_since = -1.0
		return
	match state:
		State.RAGDOLL:
			lay_since = -1.0
		State.STAGGER:
			pass                        # fällt gleich als Ragdoll, `_do_ragdoll` lässt ihn dann liegen
		State.KO:
			state = State.DEAD
			state_time = 0.0
		State.GETUP:
			wake_body()
		_:
			_begin_stagger(direction)


## Bedroht (jemand zielt auf ihn): Hände hoch oder ducken; Verkäufer (Gruppe `clerks`) bleiben so stehen, bis `release_threat`
## kommt. Alle anderen laufen nach ein paar Sekunden weg. Polizisten, Hein und der Waffenhändler lassen sich nicht bedrohen.
func threaten(from_pos: Vector3) -> void:
	if dead or role == "officer" or is_protected():
		return
	if state in [State.RAGDOLL, State.KO, State.STAGGER, State.GETUP, State.DEAD, State.FIGHT]:
		return
	var clerk := is_in_group("clerks")
	threat_from = from_pos
	if state == State.THREAT:
		return
	_stop_all()
	phone_mode = false
	threat_mode = "up" if (clerk or rng.randf() >= CrimeBalance.THREAT_DUCK_SHARE) else "duck"
	threat_left = INF if clerk else rng.randf_range(CrimeBalance.THREAT_TIME_MIN, CrimeBalance.THREAT_TIME_MAX)
	state = State.THREAT
	state_time = 0.0


## Die Bedrohung ist vorbei (Waffe weg): wieder normal weitermachen.
func release_threat() -> void:
	if state != State.THREAT:
		return
	threat_left = 0.0
	if is_in_group("clerks"):
		stand_still(false)
	else:
		state = State.PAUSE
		state_time = 0.0
		pause_time = 1.5


func _do_threat(delta: float) -> void:
	if holdup != null and holdup.on:
		holdup.drive(delta)
		return
	velocity.x = move_toward(velocity.x, 0, 12 * delta)
	velocity.z = move_toward(velocity.z, 0, 12 * delta)
	_apply_gravity(delta)
	_slide()
	speed_now = move_toward(speed_now, 0.0, 6.0 * delta)
	_set_move_anim(speed_now)
	_face(yaw_to(threat_from), delta, 5.0)
	threat_left -= delta
	if threat_left <= 0.0 and not is_in_group("clerks"):
		flee_from = threat_from
		_begin_flee()


## Auf jemanden zugehen (wütend, `fight` = schlagen) oder schimpfend davonlaufen. Der Verkehr ruft das für Fahrer, deren Auto
## geklaut wurde; ein Besitzer, dessen Auto der Spieler genommen hat, auch.
func confront(target_pos: Vector3, fight: bool) -> void:
	if dead or role == "officer" or is_in_group("clerks") or is_protected():
		return
	if state in [State.RAGDOLL, State.KO, State.STAGGER, State.GETUP, State.DEAD]:
		return
	_stop_all()
	phone_mode = false
	flee_from = target_pos
	if fight:
		_begin_fight(Balance.FIGHT_FIRST)
	else:
		_begin_flee()


## Ein Schuss ist gefallen: weglaufen (nur, wer sich frei bewegen kann).
func panic(from_pos: Vector3) -> void:
	if WorldDepth.apart(global_position, from_pos):          # was oben passiert, hört unten in der Station niemand (Auftrag 62)
		return
	if dead or role == "officer" or is_in_group("clerks") or is_protected():
		return
	if state in [State.RAGDOLL, State.KO, State.STAGGER, State.GETUP, State.DEAD, State.FLEE, State.THREAT, State.FIGHT, State.AIM]:
		return
	_stop_all()
	phone_mode = false
	flee_from = from_pos
	_begin_flee(true)


## Polizei: zielt mit gestreckten Armen auf einen Punkt (bleibt stehen, dreht sich dorthin). Aufgehoben durch `go_to`/`stand_still`.
func aim_at(point: Vector3) -> void:
	if dead or state in [State.RAGDOLL, State.KO, State.STAGGER, State.GETUP, State.DEAD]:
		return
	if no_aim_left > 0.0:
		return                           # Treffer im Arm: kann gerade nicht zielen (Auftrag 55)
	aim_target = point
	if state != State.AIM:
		_clear_act()
		_leave_seat_now()
		phone_mode = false
		state = State.AIM
		state_time = 0.0


func is_aiming() -> bool:
	return state == State.AIM and hands_layer != null and hands_layer.weight > 0.6


func _do_aim(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0, 12 * delta)
	velocity.z = move_toward(velocity.z, 0, 12 * delta)
	_apply_gravity(delta)
	_slide()
	speed_now = move_toward(speed_now, 0.0, 6.0 * delta)
	_set_move_anim(speed_now)
	_face(yaw_to(aim_target), delta, 9.0)


func _update_hands_layer(delta: float, live: bool) -> void:
	if hands_layer == null:
		return
	var want := ""
	if live:
		if state == State.THREAT:
			want = threat_mode
		elif state == State.AIM:
			want = "aim"
		elif hold_part != "" and state in [State.FLEE, State.PAUSE, State.WANDER, State.STAND]:
			want = "hold_" + hold_part       # Hand an der Wunde
			hands_layer.hold_side = hold_side
	hands_layer.set_want(want)
	hands_layer.step(delta)
	if holdup != null:
		holdup.step(delta, live)
	hands_layer.active = live and hands_layer.weight > 0.002


static var _shared_gun: ArrayMesh
static var _shared_flash: SphereMesh


## Handy zum Draufschauen: seit Auftrag 58 die einfache Fassung des eigenen Handys, sonst der leuchtende Quader.
static func _phone_view() -> Node3D:
	if ItemLook.on:
		var v := ItemLook.passer_phone()
		v.position = Vector3(0, 0.05, 0.06)
		return v
	var pm := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.07, 0.014, 0.14)
	pm.mesh = bm
	var phm := StandardMaterial3D.new()
	phm.albedo_color = Color(0.05, 0.06, 0.08)
	phm.emission_enabled = true
	phm.emission = Color(0.4, 0.62, 1.0)
	phm.emission_energy_multiplier = 0.9
	pm.material_override = phm
	pm.position = Vector3(0, 0.05, 0.06)
	return pm


## Schalter „Neue Gegenstände“: Handy und Dienstpistole dieser Figur tauschen.
func item_look_changed(rebuild: bool) -> void:
	if not rebuild:
		return
	if phone_prop != null and phone_prop.get_child_count() > 0:
		phone_prop.get_child(0).free()
		phone_prop.add_child(_phone_view())
	if gun_prop != null:
		(gun_prop.get_node("Halter/Waffe") as MeshInstance3D).mesh = _gun_mesh()


## Die Dienstpistole als ein Mesh mit drei Flächen, für alle gemeinsam (Auftrag 56: vorher zehn eigene Netze je Beamtem).
static func _gun_mesh() -> ArrayMesh:
	if ItemLook.on:
		return ItemLook.police_pistol()
	if _shared_gun != null:
		return _shared_gun
	# Rahmen der Handknochens: Lauf nach +Y, oben +Z, Seite X. Schlitten dunkel, Griffstück heller, Mündung als dunkles Ende.
	var slide_mat := StandardMaterial3D.new()
	slide_mat.albedo_color = Color(0.1, 0.105, 0.12)
	slide_mat.metallic = 0.5
	slide_mat.roughness = 0.45
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.3, 0.31, 0.34)
	frame_mat.roughness = 0.6
	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.02, 0.02, 0.025)
	dark_mat.roughness = 0.9
	var parts := [
		[Vector3(0.034, 0.2, 0.038), Vector3(0, 0.1, 0.03), slide_mat],        # Schlitten
		[Vector3(0.028, 0.16, 0.026), Vector3(0, 0.09, 0.0), frame_mat],       # Griffstück unter dem Schlitten
		[Vector3(0.03, 0.044, 0.1), Vector3(0, 0.0, -0.05), frame_mat],        # Griff
		[Vector3(0.034, 0.05, 0.012), Vector3(0, 0.0, -0.105), dark_mat],      # Magazinboden
		[Vector3(0.01, 0.012, 0.045), Vector3(0, 0.095, -0.02), frame_mat],    # Abzugsbügel vorn
		[Vector3(0.01, 0.07, 0.01), Vector3(0, 0.065, -0.036), frame_mat],     # Abzugsbügel unten
		[Vector3(0.008, 0.01, 0.026), Vector3(0, 0.055, -0.012), dark_mat],    # Abzug
		[Vector3(0.012, 0.012, 0.012), Vector3(0, 0.2, 0.026), dark_mat],      # Mündung
		[Vector3(0.008, 0.012, 0.014), Vector3(0, 0.185, 0.054), frame_mat],   # Korn
		[Vector3(0.022, 0.014, 0.01), Vector3(0, 0.0, 0.054), frame_mat],      # Kimme
	]
	var out := ArrayMesh.new()
	for m in [slide_mat, frame_mat, dark_mat]:
		var pos := PackedVector3Array()
		var nrm := PackedVector3Array()
		var idx := PackedInt32Array()
		for part in parts:
			if part[2] != m:
				continue
			var bm := BoxMesh.new()
			bm.size = part[0]
			var a := bm.get_mesh_arrays()
			var base := pos.size()
			for v in (a[Mesh.ARRAY_VERTEX] as PackedVector3Array):
				pos.append(v + (part[1] as Vector3))
			nrm.append_array(a[Mesh.ARRAY_NORMAL])
			for i in (a[Mesh.ARRAY_INDEX] as PackedInt32Array):
				idx.append(i + base)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = pos
		arrays[Mesh.ARRAY_NORMAL] = nrm
		arrays[Mesh.ARRAY_INDEX] = idx
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(out.get_surface_count() - 1, m)
	_shared_gun = out
	return out


## Pistole in der rechten Hand (nur sichtbar beim Zielen) samt Mündungsfeuer. Für Polizisten.
func build_gun() -> void:
	if gun_prop != null or skeleton == null:
		return
	gun_prop = BoneAttachment3D.new()
	gun_prop.name = "Pistole"
	gun_prop.bone_name = "DEF-hand.R"
	skeleton.add_child(gun_prop)
	# Etwas größer als echt (wie die Pistole in der Hand des Spielers): Aus ein paar Metern war sie zwischen den Händen kaum zu sehen.
	var holder := Node3D.new()
	holder.name = "Halter"
	holder.scale = Vector3.ONE * GUN_PROP_SCALE
	gun_prop.add_child(holder)
	var gun := MeshInstance3D.new()
	gun.name = "Waffe"
	gun.mesh = _gun_mesh()
	gun.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(gun)
	gun_flash = Node3D.new()
	gun_flash.position = Vector3(0, 0.22, 0.03)
	var fm := MeshInstance3D.new()
	if _shared_flash == null:
		_shared_flash = SphereMesh.new()
		_shared_flash.radius = 0.05
		_shared_flash.height = 0.1
		_shared_flash.radial_segments = 6
		_shared_flash.rings = 3
		var fmat := StandardMaterial3D.new()
		fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fmat.albedo_color = Color(1.0, 0.85, 0.45)
		_shared_flash.material = fmat
	fm.mesh = _shared_flash
	fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gun_flash.add_child(fm)
	var li := OmniLight3D.new()
	li.light_color = Color(1.0, 0.8, 0.5)
	li.light_energy = 3.0
	li.omni_range = 7.0
	li.shadow_enabled = false
	gun_flash.add_child(li)
	gun_flash.visible = false
	holder.add_child(gun_flash)
	gun_prop.visible = false


## Mündungsfeuer der Pistole für einen Augenblick.
func flash_gun() -> void:
	_flash_left = 0.07
	if gun_flash != null:
		gun_flash.visible = true


func _update_gun(delta: float) -> void:
	if gun_prop == null:
		return
	gun_prop.visible = state == State.AIM and hands_layer != null and hands_layer.weight > 0.35
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0 and gun_flash != null:
			gun_flash.visible = false


# --- Wunden, Verbluten, Humpeln und Kriechen (Auftrag 55, Strang „gore“; docs/blut.md, Zahlen in GoreBalance) ---

## Merkt sich eine Wunde und meldet sie (`ped_wounded`: Gore setzt Maske, Lache und Spur). Wer danach unter
## `BLEED_BELOW` der Gesundheit liegt, blutet (`_start_bleeding`).
func _register_wound(site: Dictionary, part: String, side: String, dealt: float, direction: Vector3, hit_pos: Vector3, fatal: bool) -> void:
	if not GoreBalance.ENABLED:
		return
	wound_count += 1
	if not wound_parts.has(part):
		wound_parts.append(part)
	var sev := clampf(dealt / Balance.PED_HEALTH, 0.0, 1.0)
	Events.send("ped_wounded", {"ped": self, "part": part, "side": side, "site": site, "pos": hit_pos, "dir": direction,
			"severity": sev, "killed": fatal, "blade": blade_hit})
	bleeds_on = true
	blade_hit = false
	if not fatal:
		_start_bleeding()


func _start_bleeding() -> void:
	if not (role in GoreBalance.BLEED_ROLES):
		return
	var max_h: float = Balance.PED_HEALTH
	if health >= max_h * GoreBalance.BLEED_BELOW:
		return
	var was := bleeding
	bleeding = true
	bleed_rate = GoreBalance.BLEED_RATE * (1.0 + GoreBalance.BLEED_RATE_PER_WOUND * float(wound_count - 1))
	# Eine Wunde, die bis zum Gerinnen nicht unter die Schwelle drückt, gerinnt nach `BLEED_CLOT_TIME`; sonst blutet es weiter
	var survives := health - bleed_rate * GoreBalance.BLEED_CLOT_TIME >= max_h * GoreBalance.BLEED_CLOT_ABOVE
	bleed_clot_left = GoreBalance.BLEED_CLOT_TIME if survives else INF
	if not was:
		bleed_event_t = 0.0                # der erste `ped_bleeding` kommt sofort


## Hilfe ist da (Sanitäter, Helfer): die Blutung steht, der Verletzte überlebt (Ereignis `ped_helped`). Die Gesundheit steigt
## auf mindestens die Hälfte. Wer am Boden liegt, bleibt liegen und ist nach der üblichen Zeit weg (neue Person).
func treat() -> void:
	if dead:
		return
	bleeds_on = false
	if bleeding:
		bleeding = false
		Events.send("ped_helped", {"ped": self, "pos": global_position})
	health = maxf(health, Balance.PED_HEALTH * 0.5)
	if crawling:
		crawl_left = 0.0


## Zeit, die ein Blutender noch hat (Sekunden), oder −1 ohne Blutung.
func bleed_time_left() -> float:
	if not bleeding or bleed_rate <= 0.0:
		return -1.0
	return health / bleed_rate


func _tick_wounds(delta: float) -> void:
	if cry_cd > 0.0:
		cry_cd -= delta
	if no_aim_left > 0.0:
		no_aim_left -= delta
	if bleeding and not dead:
		var factor := GoreBalance.BLEED_FLEE_FACTOR if speed_now > 1.0 else 1.0
		health -= bleed_rate * factor * delta
		bleed_clot_left -= delta
		if bleed_clot_left <= 0.0:
			bleeding = false                    # leichte Wunde, von selbst zu
		elif health <= 0.0:
			bleeding = false
			Events.send("ped_bled_out", {"ped": self, "pos": global_position})
			die(Vector3.ZERO)
		else:
			bleed_event_t -= delta
			if bleed_event_t <= 0.0:
				bleed_event_t = GoreBalance.BLEED_EVENT_EVERY
				Events.send("ped_bleeding", {"ped": self, "pos": global_position, "time_left": bleed_time_left(), "rate": bleed_rate})
	# Humpeln: Körper schaukelt zur kranken Seite und sinkt dabei etwas ein
	var live := state in [State.FLEE, State.WANDER, State.PAUSE, State.STAND, State.ORDER]
	var want := limp if (live and speed_now > 0.2) else 0.0
	limp_now = move_toward(limp_now, want, delta * 4.0)
	if limp_now <= 0.001 and want == 0.0 and (absf(model.rotation.z) > 0.0 or model.position.y != 0.0):
		model.rotation.z = 0.0
		model.position.y = 0.0
	elif limp_now > 0.001:
		limp_phase += delta * (1.4 + speed_now * 0.9) * TAU * 0.5
		var s := sin(limp_phase)
		var sgn := 1.0 if limp_side == "L" else -1.0
		model.rotation.z = sgn * limp_now * GoreBalance.LIMP_SWAY * (0.5 + 0.5 * s)
		model.position.y = -limp_now * GoreBalance.LIMP_DIP * (0.5 + 0.5 * s)


## Wie die Figur auf den Treffer reagiert: Hand an die Wunde, Handy fallen lassen (Arm), Humpeln (Bein).
func _react_to_part(part: String, side: String, had_phone: bool) -> void:
	if not GoreBalance.ENABLED:
		return
	match part:
		"arm":
			hold_part = "arm"
			hold_side = side if side != "" else "R"
			if had_phone:
				_drop_phone()
		"chest", "belly":
			hold_part = part
			hold_side = "R" if main_right else "L"
		"leg":
			limp = 1.0
			limp_side = side if side != "" else "R"
			hold_part = "leg"
			hold_side = limp_side
		_:
			pass


## Das Handy fällt aus der Hand (Arm getroffen): ein kleiner Körper, der auf den Boden fällt und nach einer Weile verschwindet.
func _drop_phone() -> void:
	if get_parent() == null or skeleton == null:
		return
	var existing := get_tree().get_nodes_in_group("gore_dropped")
	while existing.size() >= GoreBalance.DROPPED_MAX:
		(existing.pop_front() as Node).queue_free()
	if phone_prop != null:
		phone_prop.visible = false
	var rb := RigidBody3D.new()
	rb.add_to_group("gore_dropped")
	rb.collision_layer = 32
	rb.collision_mask = 1
	rb.mass = 0.2
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.07, 0.014, 0.14)
	cs.shape = shape
	rb.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = shape.size
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.05, 0.06, 0.08)
	mat.emission_enabled = true
	mat.emission = Color(0.4, 0.62, 1.0)
	mat.emission_energy_multiplier = 0.7
	mi.material_override = mat
	if ItemLook.on:                              # Auftrag 58: dasselbe Handy wie in der Hand
		rb.add_child(ItemLook.passer_phone())
		mi.free()
	else:
		rb.add_child(mi)
	get_parent().add_child(rb)
	var hand := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("DEF-hand.R")).origin
	rb.global_position = hand
	rb.linear_velocity = Vector3(rng.randf_range(-0.6, 0.6), 0.8, rng.randf_range(-0.6, 0.6))
	rb.angular_velocity = Vector3(rng.randf_range(-6.0, 6.0), rng.randf_range(-6.0, 6.0), rng.randf_range(-6.0, 6.0))
	var rb_id := rb.get_instance_id()
	get_tree().create_timer(GoreBalance.DROP_PHONE_LIFETIME).timeout.connect(func() -> void:
		var fallen := instance_from_id(rb_id) as Node
		if fallen != null:
			fallen.queue_free())
	Events.send("ped_dropped", {"ped": self, "kind": "phone", "pos": hand})


## Hilferuf (nur ein Ereignis `ped_cry` mit Ort und Art; ein Ton kann daran hängen, siehe docs/blut.md).
func _cry(kind: String) -> void:
	if cry_cd > 0.0 or not GoreBalance.ENABLED:
		return
	cry_cd = GoreBalance.CRY_COOLDOWN
	Events.send("ped_cry", {"ped": self, "pos": global_position, "kind": kind, "range": GoreBalance.CRY_RANGE})


## Nach dem Fallen auf dem Bauch weiterkriechen (Kopf voran, weg vom Schützen): State.KO mit `crawling`.
func _begin_crawl() -> void:
	_ensure_keys()
	var world_pose: Array[Transform3D] = []
	for i in skeleton.get_bone_count():
		world_pose.append(Ragdoll.bone_world(ragdoll, skeleton, skeleton.get_bone_name(i)))
	_align_to_lying()
	var away := global_position - flee_from
	away.y = 0.0
	if away.length() < 0.1:
		away = Vector3.BACK.rotated(Vector3.UP, look_yaw)
	crawl_dir = away.normalized()
	look_yaw = atan2(crawl_dir.x, crawl_dir.z)           # Kopf nach +Z des Modells: die Bauchlage
	face(look_yaw)
	Ragdoll.stop(ragdoll)
	var inv := skeleton.global_transform.affine_inverse()
	blend.snapshot.clear()
	for i in world_pose.size():
		blend.snapshot.append(inv * world_pose[i])
	if crawl_poses.is_empty():
		crawl_poses = CrawlPose.build(skeleton, pose_keys["belly"])
	var stride := GoreBalance.CRAWL_STRIDE
	blend.seq = [[0.0, crawl_poses[0]], [stride * 0.5, crawl_poses[1]], [stride, crawl_poses[0]]]
	blend.seq_time = 0.0
	blend.amount = 1.0
	settle_time = 0.0
	settling = true
	crawling = true
	crawl_t = 0.0
	crawl_left = GoreBalance.CRAWL_TIME
	state = State.KO
	state_time = 0.0
	knocked_out = true
	_cry("help")


func _do_crawl(delta: float) -> void:
	crawl_t += delta
	crawl_left -= delta
	_tick_settle(delta)
	var stride := GoreBalance.CRAWL_STRIDE
	if not settling:
		blend.seq_time = fposmod(crawl_t, stride)
	# Zug und Pause: schneller während der Arm zieht
	var pull := 0.55 + 0.45 * sin(crawl_t / stride * TAU * 2.0)
	var sp := GoreBalance.CRAWL_SPEED * pull * (0.0 if settling else 1.0)
	velocity.x = crawl_dir.x * sp
	velocity.z = crawl_dir.z * sp
	_apply_gravity(delta)
	_slide()
	speed_now = Vector2(velocity.x, velocity.z).length()
	if crawl_left <= 0.0:
		crawling = false
		blend.seq = [[0.0, pose_keys["belly"]]]
		blend.seq_time = 0.0
		state_time = 0.0
		velocity = Vector3.ZERO
		speed_now = 0.0


## Alles Verletzte zurücksetzen (neue Person an anderer Stelle, siehe `_fade_and_respawn`).
func _clear_wounds() -> void:
	var had := wound_count > 0 or bleeding or limp > 0.0 or crawling
	wound_parts.clear()
	wound_count = 0
	blade_hit = false
	bleeds_on = false
	bleeding = false
	bleed_rate = 0.0
	limp = 0.0
	limp_now = 0.0
	crawling = false
	crawl_pending = false
	hold_part = ""
	no_aim_left = 0.0
	if model != null:
		model.rotation.z = 0.0
		model.position.y = 0.0
	if had:
		Events.send("ped_wounds_cleared", {"ped": self})
