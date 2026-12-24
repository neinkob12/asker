class_name PedBox
extends RefCounted
## Schläge der Leute aus Aufnahmen (Auftrag 67): dieselben Boxer wie bei deinen Fäusten, auf die Figuren übertragen
## (`assets/characters/people/kampf.res`, gebaut von `tools/build_brawl.py`). Ein Clip enthält Ausholen, Treffer und Rückweg;
## der Treffer liegt genau bei `Balance.FIGHT_WINDUP + FIGHT_IMPACT`. Läuft nur, wenn `HandBox.enabled()`. Beschreibung: docs/schlaegerei.md.

const PATH := "res://assets/characters/people/kampf.res"
const STRAIGHT := [&"Jab1", &"Jab2", &"Jab3", &"HookL"]                          # links, leicht
const HARD := [&"Cross1", &"Cross2", &"Cross3", &"HookR1", &"HookR2"]               # rechts, hart
const REACH := 0.82                     # m: so nah steht er im Moment des Treffers (Faust am Gesicht)
const STEP := 1.9                       # m/s: Schritt in den Schlag …
const BACK := 0.9                       # … und wieder heraus

const OUT := 0.3                        # s vor dem Ende übernimmt wieder die Deckung (so lange braucht `ActLayers`, die Arme zu heben)

static var _lib: AnimationLibrary
static var _fist := {}                  # Seite -> {Knochen: Drehung}

var clip := &""                         # laufender Schlag
var left := 0.0                         # s bis zum Ende
var _last := {}                         # je Hand der letzte Schlag: nie zweimal derselbe


static func library() -> AnimationLibrary:
	if _lib == null:
		_lib = load(PATH)
	return _lib


## Vor dem ersten Schlag anmelden: Der Baum der Figur kennt eine neue Bibliothek erst im nächsten Bild, der erste Schlag bliebe sonst unsichtbar.
static func prepare(player: AnimationPlayer) -> void:
	if HandBox.enabled() and player != null and not player.has_animation_library(&"kampf"):
		player.add_animation_library(&"kampf", library())


## Geschlossene Faust: örtliche Drehung der Fingerknochen einer Seite ("L", "R"), aus dem ersten Bild eines Clips
static func fist(side: String) -> Dictionary:
	if _fist.is_empty():
		_fist = {"L": {}, "R": {}}
		var a := library().get_animation(&"Jab1")
		for i in a.get_track_count():
			var bone := String(a.track_get_path(i)).get_slice(":", 1)
			if bone.begins_with("DEF-f_") or bone.begins_with("DEF-thumb"):
				_fist[bone.right(1)][bone] = a.track_get_key_value(i, 0)
	return _fist[side]


## Schlag beginnt (mit dem Ausholen). Falsch: Die neuen Schläge sind aus, dann gilt die alte Animation.
func start(ped: Node, player: AnimationPlayer, hard: bool, rng_key: int) -> bool:
	if not HandBox.enabled() or player == null:
		return false
	prepare(player)
	var all: Array = HARD if hard else STRAIGHT
	var i := absi(hash(rng_key)) % all.size()
	if i == int(_last.get(hard, -1)):
		i = (i + 1) % all.size()
	_last[hard] = i
	clip = StringName("kampf/" + String(all[i]))
	left = float(ped.call("play_action", clip))
	return left > 0.0


func tick(delta: float) -> void:
	left = maxf(left - delta, 0.0)


func active() -> bool:
	return left > OUT


## Unterbrochen (getroffen, aufgegeben, Spieler weg)
func stop(tree: AnimationTree) -> void:
	if left > 0.0 and tree != null:
		tree.set(PedAnim.P_UPPER, AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	left = 0.0
