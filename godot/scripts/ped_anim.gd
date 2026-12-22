class_name PedAnim
extends RefCounted
## Der AnimationTree einer Figur: eine Zustandsmaschine „Haltung“ (Stehen/Gehen/Joggen/Rennen als Mischraum nach Tempo, Hinsetzen,
## Sitzen, Aufstehen) mit weichen Übergängen, darüber die Abspielgeschwindigkeit nach dem echten Tempo und zwei Einmal-Ebenen:
## „Upper“ nur für den Oberkörper (Schlag, Übergabe, während die Beine weiterlaufen) und „Act“ für den ganzen Körper (Treffer).
## Alles kommt aus den Clips der Quaternius-Bibliothek (CC0); gemischt wird hier.

## Überblendzeiten der Zustandsmaschine in Sekunden (check_anim.gd prüft, dass keine fehlt und keine außerhalb 0,15 bis 0,3 liegt)
const XFADE_SIT_ENTER := 0.25
const XFADE_SIT := 0.15
const XFADE_SIT_EXIT := 0.2
const XFADE_STAND := 0.3
const UPPER_ANIMS := [&"Punch_Jab", &"Punch_Cross", &"Interact"]
const UPPER_BONES := ["DEF-spine.001", "DEF-spine.002", "DEF-spine.003", "DEF-neck", "DEF-head"]
const LOOPS := ["Idle", "Idle_Talking", "Walk", "Jog_Fwd", "Sitting_Idle", "Sitting_Talking"]

## Parameterpfade (einmal hier, damit niemand sie rät)
const P_GAIT := "parameters/Posture/Stand/blend_position"
const P_IDLE_VAR := "parameters/Posture/Stand/Idle/IdleVar/blend_amount"
const P_READY := "parameters/Posture/Stand/Idle/Ready/blend_amount"
const P_PANIC := "parameters/Posture/Stand/Run/RunVar/blend_amount"
const P_SIT_VAR := "parameters/Posture/Sit/SitVar/blend_amount"
const P_PLAYBACK := "parameters/Posture/playback"
const P_SPEED := "parameters/Speed/scale"
const P_UPPER := "parameters/Upper/request"
const P_ACT := "parameters/Act/request"
## Übergänge aus Aufnahmen (Auftrag 59, `PedSteps`; nur mit aufgenommenen Bewegungen im Baum)
const P_STEP := "parameters/Step/blend_amount"
const P_STEP_MIX := "parameters/StepMix/blend_amount"
const P_STEP_SEEK := ["parameters/StepSeek0/seek_request", "parameters/StepSeek1/seek_request"]
const P_GAIT_SEEK := "parameters/GaitSeek/seek_request"
const P_WALK_POS := "parameters/Posture/Stand/Walk/current_position"
const P_JOG_POS := "parameters/Posture/Stand/Jog/current_position"
const P_RUN_POS := "parameters/Posture/Stand/Run/current_position"


## Baut den Baum, hängt ihn an `parent` und gibt ihn zurück. In `nodes` kommen "act" und "upper" (AnimationNodeAnimation).
## `clips`: Namen aus der Bibliothek „gait“ für stand, walk, jog, run (siehe `PedMotion`); ohne Angabe die normalen.
static func build(parent: Node, anim_player: AnimationPlayer, nodes: Dictionary, clips := {}) -> AnimationTree:
	if not anim_player.has_animation_library(&"gait"):
		anim_player.add_animation_library(&"gait", PedMotion.LIB)
	var clip := func(k: String, d: String) -> StringName:
		var n := String(clips.get(k, d))
		return StringName(n if "/" in n else "gait/" + n)
	if String(clips.get("walk", "")).begins_with("mocap/") and not anim_player.has_animation_library(&"mocap"):
		anim_player.add_animation_library(&"mocap", MocapStyle.library())
	for a in LOOPS:
		# nur bei Änderung: jedes Setzen wirft den Zwischenspeicher aller Figuren weg (siehe `PersonModel.instance`)
		if anim_player.has_animation(a) and anim_player.get_animation(a).loop_mode != Animation.LOOP_LINEAR:
			anim_player.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	var tree := AnimationTree.new()
	tree.name = "AnimationTree"
	parent.add_child(tree)
	var bt := AnimationNodeBlendTree.new()
	# Stehen: entspannter Stand und Reden gemischt, dazu die Kampfstellung der Bibliothek („Ready“); danach Gehen, Joggen und
	# Rennen im Mischraum (0 = steht, 1 = geht, 2 = joggt, 3 = rennt). Auftrag 56: eigene Clips, alle im selben Takt.
	var idle_tree := AnimationNodeBlendTree.new()
	idle_tree.add_node(&"Idle", _anim(clip.call("stand", "Stand")))
	idle_tree.add_node(&"Talk", _anim(&"gait/Talk"))
	idle_tree.add_node(&"IdleVar", AnimationNodeBlend2.new())
	idle_tree.connect_node(&"IdleVar", 0, &"Idle")
	idle_tree.connect_node(&"IdleVar", 1, &"Talk")
	idle_tree.add_node(&"Guard", _anim(&"Idle"))
	idle_tree.add_node(&"Ready", AnimationNodeBlend2.new())
	idle_tree.connect_node(&"Ready", 0, &"IdleVar")
	idle_tree.connect_node(&"Ready", 1, &"Guard")
	idle_tree.connect_node(&"output", 0, &"Ready")
	var run_tree := AnimationNodeBlendTree.new()
	var panic := _anim(&"gait/Run_Cover")
	nodes["panic"] = panic
	run_tree.add_node(&"Run", _anim(clip.call("run", "Run")))
	run_tree.add_node(&"Panic", panic)
	var run_var := AnimationNodeBlend2.new()
	run_var.sync = true
	run_tree.add_node(&"RunVar", run_var)
	run_tree.connect_node(&"RunVar", 0, &"Run")
	run_tree.connect_node(&"RunVar", 1, &"Panic")
	run_tree.connect_node(&"output", 0, &"RunVar")
	var stand := AnimationNodeBlendSpace1D.new()
	stand.min_space = 0.0
	stand.max_space = 3.0
	stand.sync = true
	stand.add_blend_point(idle_tree, 0.0, -1, &"Idle")
	stand.add_blend_point(_anim(clip.call("walk", "Walk")), 1.0, -1, &"Walk")
	stand.add_blend_point(_anim(clip.call("jog", "Jog")), 2.0, -1, &"Jog")
	stand.add_blend_point(run_tree, 3.0, -1, &"Run")
	# Sitzen: Sitting_Idle und Sitting_Talking
	var sit_tree := AnimationNodeBlendTree.new()
	sit_tree.add_node(&"SitIdle", _anim(&"Sitting_Idle"))
	sit_tree.add_node(&"SitTalk", _anim(&"Sitting_Talking"))
	sit_tree.add_node(&"SitVar", AnimationNodeBlend2.new())
	sit_tree.connect_node(&"SitVar", 0, &"SitIdle")
	sit_tree.connect_node(&"SitVar", 1, &"SitTalk")
	sit_tree.connect_node(&"output", 0, &"SitVar")
	var sm := AnimationNodeStateMachine.new()
	sm.add_node(&"Stand", stand)
	sm.add_node(&"SitEnter", _anim(&"Sitting_Enter"))
	sm.add_node(&"Sit", sit_tree)
	sm.add_node(&"SitExit", _anim(&"Sitting_Exit"))
	sm.add_transition(&"Start", &"Stand", _tr(0.0, AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO))
	sm.add_transition(&"Stand", &"SitEnter", _tr(XFADE_SIT_ENTER, AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED))
	sm.add_transition(&"SitEnter", &"Sit", _tr(XFADE_SIT, AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END, AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO))
	sm.add_transition(&"Sit", &"SitExit", _tr(XFADE_SIT_EXIT, AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED))
	sm.add_transition(&"SitExit", &"Stand", _tr(XFADE_STAND, AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END, AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO))
	bt.add_node(&"Posture", sm)
	bt.add_node(&"Speed", AnimationNodeTimeScale.new())
	var below := &"Speed"
	if anim_player.has_animation_library(&"mocap"):
		# Loslaufen, Anhalten, Drehen: zwei Clips im Wechsel über dem Gehen, die Zeit setzt `PedSteps`
		bt.add_node(&"GaitSeek", AnimationNodeTimeSeek.new())
		bt.connect_node(&"GaitSeek", 0, &"Posture")
		bt.connect_node(&"Speed", 0, &"GaitSeek")
		bt.add_node(&"StepMix", AnimationNodeBlend2.new())
		for i in 2:
			var clip_node := _anim(&"mocap/Start_Walk")
			nodes["step%d" % i] = clip_node
			bt.add_node(StringName("StepAnim%d" % i), clip_node)
			bt.add_node(StringName("StepSeek%d" % i), AnimationNodeTimeSeek.new())
			bt.connect_node(StringName("StepSeek%d" % i), 0, StringName("StepAnim%d" % i))
			bt.connect_node(&"StepMix", i, StringName("StepSeek%d" % i))
		bt.add_node(&"Step", AnimationNodeBlend2.new())
		bt.connect_node(&"Step", 0, &"Speed")
		bt.connect_node(&"Step", 1, &"StepMix")
		below = &"Step"
	else:
		bt.connect_node(&"Speed", 0, &"Posture")
	# Oberkörper allein (Schlag, Übergabe): nur die Knochen der Wirbelsäule aufwärts und die Arme
	var up_anim := _anim(&"Punch_Jab")
	nodes["upper"] = up_anim
	bt.add_node(&"UpperAnim", up_anim)
	var upper := AnimationNodeOneShot.new()
	upper.fadein_time = 0.12
	upper.fadeout_time = 0.25
	upper.filter_enabled = true
	for path in upper_paths(anim_player):
		upper.set_filter_path(path, true)
	bt.add_node(&"Upper", upper)
	bt.connect_node(&"Upper", 0, below)
	bt.connect_node(&"Upper", 1, &"UpperAnim")
	# Ganzer Körper (Treffer)
	var act_anim := _anim(&"Hit_Chest")
	nodes["act"] = act_anim
	bt.add_node(&"ActAnim", act_anim)
	var act := AnimationNodeOneShot.new()
	act.fadein_time = 0.08
	act.fadeout_time = 0.2
	bt.add_node(&"Act", act)
	bt.connect_node(&"Act", 0, &"Upper")
	bt.connect_node(&"Act", 1, &"ActAnim")
	bt.connect_node(&"output", 0, &"Act")
	tree.tree_root = bt
	tree.anim_player = tree.get_path_to(anim_player)
	tree.active = true
	return tree


static func _anim(name: StringName) -> AnimationNodeAnimation:
	var n := AnimationNodeAnimation.new()
	n.animation = name
	return n


static func _tr(xfade: float, mode: AnimationNodeStateMachineTransition.SwitchMode, advance: AnimationNodeStateMachineTransition.AdvanceMode) -> AnimationNodeStateMachineTransition:
	var t := AnimationNodeStateMachineTransition.new()
	t.xfade_time = xfade
	t.switch_mode = mode
	t.advance_mode = advance
	return t


static var _upper_paths: Array[NodePath] = []


## Spurpfade der Knochen, die der Oberkörper-Ebene gehören (aus den Spuren von „Idle“).
static func upper_paths(anim_player: AnimationPlayer) -> Array[NodePath]:
	if not _upper_paths.is_empty():
		return _upper_paths               # alle Figuren haben dasselbe Skelett: einmal rechnen genügt
	var out: Array[NodePath] = []
	var seen := {}
	var idle := anim_player.get_animation("Idle")
	for k in idle.get_track_count():
		var path := idle.track_get_path(k)
		var bone := String(path).get_slice(":", 1)
		if seen.has(path):
			continue
		var upper := bone in UPPER_BONES
		for pre in ["DEF-shoulder.", "DEF-upper_arm.", "DEF-forearm.", "DEF-hand.", "DEF-f_", "DEF-thumb."]:
			if bone.begins_with(pre):
				upper = true
		if upper:
			seen[path] = true
			out.append(path)
	_upper_paths = out
	return out


static func playback(tree: AnimationTree) -> AnimationNodeStateMachinePlayback:
	return tree.get(P_PLAYBACK) as AnimationNodeStateMachinePlayback
