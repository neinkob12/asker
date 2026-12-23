extends RefCounted
## Alle Aufgaben von Rettungsdienst und Feuerwehr als Daten (Auftrag 66, Beschreibung `docs/rettung.md`). Eine neue Aufgabe ist ein Eintrag in `PLANS`,
## ein neuer Handgriff ein Eintrag in `PHASES`; `RescueJob` und `RescueActor` führen sie nur aus. `check_rescue` prüft jeden Eintrag auf Tippfehler.
##
## `PLANS`:  Aufgabe -> Phasen der Reihe nach. Eine Phase ist fertig, wenn beide Rollen (`a`, `b`) ihre Schritte erledigt haben.
## Schritt:  {"do": Art, …}. Arten:
##   go    hingehen: `at` Platz (`SPOTS`), `pace` "run" oder "walk", `pass` = nur vorbei, ohne stehen zu bleiben
##   move  ein Ding bewegen, Hände dabei am Ding: `thing`, `to` (0..1), `time`
##   hold  dem Partner helfen, bis das Ding dort ist: `thing`, `to`
##   act   Handgriff: `time`, dazu `clip` (Aufnahme) und `hands`
##   press Druckmassage: `time`
##   take  Gerät nehmen: `prop`, `slot` ("L", "R", "back")        put  Gerät abstellen: `prop`, `at` (Platz aus `PLACES`)
##   call  Ereignis im Einsatz: `what` (siehe `RescueJob._call`)
## Dazu bei jedem Schritt: `stance` "stand" (Standard) oder "kneel", `follow` Platz, mit dem die Figur mitgeht, `hands` {Hand: Griff aus `GRIPS`}, Hand
## "L", "R", "near" (die dem Griff nähere) oder "both" ("_l"/"_r" wird angehängt), `scrub` {Aufnahme: Ding} (Aufnahme folgt dem Ding), `clip`.

## Platz: [Bezug, Ort, Blick in Grad (0 = +Z des Bezugs)]. Bezüge: rear (Heck), side (Geräteraum rechts am Löschfahrzeug), cab, door_l, door_r, pat (Verletzter, Kopf −Z),
## work (wie pat, x zeigt immer weg von der Trage), bed (Trage, Kopfende −Z), bed_m (wie bed, x zeigt weg vom Verletzten), sheet (Kante der Decke), fire.
const SPOTS := {
	"door_l": ["door_l", Vector3(0.5, 0, 0.5), 180.0],
	"door_r": ["door_r", Vector3(-0.5, 0, 0.5), 180.0],
	"tip_l": ["door_l", Vector3(1.35, 0, 0.15), 180.0],
	"tip_r": ["door_r", Vector3(-1.35, 0, 0.15), 180.0],
	"bag_l": ["rear", Vector3(-0.42, 0, 0.5), 180.0],
	"bag_r": ["rear", Vector3(0.42, 0, 0.5), 180.0],
	"cab_l": ["cab", Vector3(-0.55, 0, 0.0), 90.0],
	"cab_r": ["cab", Vector3(0.55, 0, 0.0), -90.0],
	"chest": ["work", Vector3(0.64, 0, -0.28), -90.0],
	"legs": ["work", Vector3(0.62, 0, 0.4), -90.0],
	"head": ["pat", Vector3(0, 0, -1.3), 0.0],
	"feet": ["pat", Vector3(0, 0, 1.25), 180.0],
	"up_l": ["pat", Vector3(0.66, 0, -0.1), -90.0],
	"up_r": ["pat", Vector3(-0.66, 0, -0.1), 90.0],
	"sheet_l": ["sheet", Vector3(0.68, 0, 0.22), 200.0],
	"sheet_r": ["sheet", Vector3(-0.68, 0, 0.22), 160.0],
	"bed_head": ["bed", Vector3(0, 0, -1.52), 0.0],
	"bed_foot": ["bed", Vector3(0, 0, 1.52), 180.0],
	"lead_foot": ["bed_m", Vector3(0.6, 0, 0.72), 0.0],
	"lead_head": ["bed_m", Vector3(0.6, 0, -0.72), 180.0],
	"slide_help": ["bed_m", Vector3(0.62, 0, 0.55), 180.0],
	"strap": ["bed_m", Vector3(0.62, 0, -0.1), -90.0],
}

## Griff: [Bezug oder "bone:<Knochen>" des Verletzten oder "prop:<Gerät>", Ort, Lage der Hand]. Lagen: flat (Hand liegt auf), under (greift darunter),
## handle (Tragegriff von oben), pole (Holm in Laufrichtung), push (Fläche schieben), grip (Türgriff, senkrecht)
const GRIPS := {
	"door_l": ["door_l", "griff", "grip"],
	"door_r": ["door_r", "griff", "grip"],
	"bar_head_l": ["bed", Vector3(0.24, 0, -1.12), "pole"], "bar_head_r": ["bed", Vector3(-0.24, 0, -1.12), "pole"],
	"bar_foot_l": ["bed", Vector3(-0.24, 0, 1.12), "pole"], "bar_foot_r": ["bed", Vector3(0.24, 0, 1.12), "pole"],
	"rail_foot": ["bed_m", Vector3(0.27, 0.0, 0.75), "pole"],
	"rail_head": ["bed_m", Vector3(0.27, 0.0, -0.7), "pole"],
	"rail_help": ["bed_m", Vector3(0.27, 0.0, 0.2), "pole"],
	"shoulder": ["bone:DEF-upper_arm.near", Vector3(0, 0.07, 0), "flat"],
	"hip": ["bone:DEF-thigh.near", Vector3(0, 0.1, 0), "flat"],
	"neck": ["bone:DEF-neck", Vector3(0, 0.07, 0), "flat"],
	"brow": ["bone:DEF-head", Vector3(0, 0.12, -0.06), "flat"],
	"temple_l": ["bone:DEF-head", Vector3(0.09, 0.05, -0.07), "cup"], "temple_r": ["bone:DEF-head", Vector3(-0.09, 0.05, -0.07), "cup"],
	"chest_l": ["bone:DEF-spine.003", Vector3(0, 0.15, 0.02), "flat"], "chest_r": ["bone:DEF-spine.003", Vector3(0, 0.13, 0.02), "flat"],
	"wound_l": ["wound", Vector3(0, 0.09, -0.05), "flat"], "wound_r": ["wound", Vector3(0, 0.09, 0.05), "flat"],
	"wrist": ["bone:DEF-hand.near", Vector3(0, 0.04, 0), "flat"],
	"arm_l": ["bone:DEF-upper_arm.L", Vector3(0, -0.04, 0), "under"], "arm_r": ["bone:DEF-upper_arm.R", Vector3(0, -0.04, 0), "under"],
	"calf_l": ["bone:DEF-shin.R", Vector3(0, -0.03, 0.12), "under"], "calf_r": ["bone:DEF-shin.L", Vector3(0, -0.03, 0.12), "under"],
	"back": ["bone:DEF-spine.002", Vector3.ZERO, "side"],
	"elbow": ["bone:DEF-forearm.near", Vector3.ZERO, "side"],
	"sheet": ["sheet", "near", "handle"],
	"belt_l": ["bed", Vector3(0, 0.36, -0.3), "flat"], "belt_r": ["bed", Vector3(0, 0.36, 0.2), "flat"],
	"nozzle": ["prop:Strahlrohr", "griff", "fist"], "nozzle2": ["prop:Strahlrohr", "zweite_hand", "under"],
	"hose_l": ["hose", Vector3(0, 0, 0.25), "pole"], "hose_r": ["hose", Vector3(0, 0, -0.15), "pole"],
	"shutter": ["shutter", Vector3.ZERO, "under"], "shutter_top": ["shutter", Vector3(0, 0.03, 0.02), "handle"],
	"coil_l": ["coil", Vector3(-0.1, 0, 0), "side"], "coil_r": ["coil", Vector3(0.1, 0, 0), "side"],
	"ext": ["prop:Loescher", "griff", "handle"], "ext_nozzle": ["prop:Loescher_Duese", "griff", "fist"],
}

## Wo Gerät abgestellt wird: [Bezug, Ort, Drehung in Grad]
const PLACES := {
	"by_chest": ["work", Vector3(0.6, 0, -0.95), 200.0],
	"by_head": ["work", Vector3(-0.55, 0, -1.15), 60.0],
	"bay_l": ["rear", Vector3(-0.58, 0.66, -0.35), 0.0],
	"bay_r": ["rear", Vector3(0.6, 0.66, -0.35), 0.0],
	"cone_0": ["zone", Vector3(-1.0, 0, 3.4), 0.0], "cone_1": ["zone", Vector3(0.1, 0, 4.0), 0.0], "cone_2": ["zone", Vector3(1.2, 0, 3.4), 0.0],
}

const PHASES := {
	# ------------------------------------------------------------------------------------------------ Rettungsdienst
	"open": {
		"a": [{"do": "go", "at": "door_l", "pace": "run"}, {"do": "move", "thing": "door_l", "to": 1.0, "time": 1.25, "follow": "door_l", "hands": {"R": "door_l"}}, {"do": "go", "at": "tip_l", "pass": true}],
		"b": [{"do": "go", "at": "door_r", "pace": "run"}, {"do": "move", "thing": "door_r", "to": 1.0, "time": 1.25, "follow": "door_r", "hands": {"L": "door_r"}}, {"do": "go", "at": "tip_r", "pass": true}],
	},
	"bags": {
		"a": [{"do": "go", "at": "bag_l"}, {"do": "take", "prop": "Defi", "slot": "R"}],
		"b": [{"do": "go", "at": "bag_r"}, {"do": "take", "prop": "Rucksack", "slot": "L"}],
	},
	"reach": {
		"a": [{"do": "go", "at": "chest", "pace": "run"}, {"do": "put", "prop": "Defi", "at": "by_chest"}],
		"b": [{"do": "go", "at": "head", "pace": "run"}, {"do": "put", "prop": "Rucksack", "at": "by_head"}, {"do": "call", "what": "open_bag"}],
	},
	"examine": {
		"a": [{"do": "move", "thing": "lay", "to": 1.0, "time": 1.5, "stance": "kneel", "hands": {"L": "shoulder", "R": "hip"}},
			{"do": "act", "time": 2.4, "stance": "kneel", "hands": {"L": "neck", "R": "brow"}}, {"do": "act", "time": 1.8, "stance": "kneel", "hands": {"R": "wrist"}}],
		"b": [{"do": "hold", "thing": "lay", "to": 1.0, "stance": "kneel"}, {"do": "act", "time": 4.0, "stance": "kneel", "hands": {"both": "temple"}}],
	},
	"bandage": {
		"a": [{"do": "act", "time": 5.5, "stance": "kneel", "clip": "Kneel_Work", "hands": {"both": "wound"}}, {"do": "call", "what": "bandaged"}],
		"b": [{"do": "act", "time": 5.0, "stance": "kneel", "hands": {"both": "temple"}}],
	},
	"revive": {
		"a": [{"do": "call", "what": "pads"}, {"do": "press", "time": 6.5, "stance": "kneel", "hands": {"both": "chest"}}, {"do": "act", "time": 1.6, "stance": "kneel"},
			{"do": "press", "time": 5.0, "stance": "kneel", "hands": {"both": "chest"}}, {"do": "act", "time": 1.6, "stance": "kneel", "hands": {"L": "neck"}}, {"do": "call", "what": "pulse"}],
		"b": [{"do": "call", "what": "mask"}, {"do": "act", "time": 6.5, "stance": "kneel", "hands": {"both": "temple"}}, {"do": "act", "time": 1.6, "stance": "kneel"},
			{"do": "call", "what": "mask"}, {"do": "act", "time": 5.6, "stance": "kneel", "hands": {"both": "temple"}}, {"do": "call", "what": "mask_off"}],
	},
	"pack": {
		"a": [{"do": "take", "prop": "Defi", "slot": "R", "stance": "kneel"}],
		"b": [{"do": "call", "what": "close_bag"}, {"do": "take", "prop": "Rucksack", "slot": "L", "stance": "kneel"}],
	},
	"stow": {
		"a": [{"do": "go", "at": "bag_l"}, {"do": "put", "prop": "Defi", "at": "bay_l"}],
		"b": [{"do": "go", "at": "bag_r"}, {"do": "put", "prop": "Rucksack", "at": "bay_r"}],
	},
	"unload": {
		"a": [{"do": "go", "at": "bed_foot"}, {"do": "move", "thing": "slide", "to": 1.0, "time": 3.4, "follow": "bed_foot", "hands": {"both": "bar_foot"}}],
		"b": [{"do": "go", "at": "slide_help"}, {"do": "hold", "thing": "slide", "to": 1.0, "follow": "slide_help", "hands": {"near": "rail_help"}}],
	},
	"push_there": {
		"a": [{"do": "go", "at": "lead_foot"}, {"do": "hold", "thing": "way", "to": 1.0, "follow": "lead_foot", "hands": {"near": "rail_foot"}}],
		"b": [{"do": "go", "at": "bed_head"}, {"do": "move", "thing": "way", "to": 1.0, "follow": "bed_head", "hands": {"both": "bar_head"}}],
	},
	"lower": {
		"a": [{"do": "go", "at": "bed_foot"}, {"do": "move", "thing": "low", "to": 1.0, "time": 1.7, "hands": {"both": "bar_foot"}, "scrub": {"Lift_Down": "low"}}],
		"b": [{"do": "hold", "thing": "low", "to": 1.0, "hands": {"both": "bar_head"}, "scrub": {"Lift_Down": "low"}}],
	},
	"lift": {
		"a": [{"do": "go", "at": "feet"}, {"do": "move", "thing": "lift", "to": 1.0, "time": 3.6, "follow": "feet", "hands": {"both": "calf"}, "scrub": {"Lift_Down": "crouch"}}],
		"b": [{"do": "go", "at": "head"}, {"do": "hold", "thing": "lift", "to": 1.0, "follow": "head", "hands": {"both": "arm"}, "scrub": {"Lift_Down": "crouch"}}],
	},
	"strap": {
		"a": [{"do": "go", "at": "strap"}, {"do": "act", "time": 1.7, "hands": {"both": "belt"}}, {"do": "call", "what": "straps"}],
		"b": [{"do": "go", "at": "bed_head"}],
	},
	"raise": {
		"a": [{"do": "go", "at": "bed_foot"}, {"do": "move", "thing": "low", "to": 0.0, "time": 1.9, "hands": {"both": "bar_foot"}, "scrub": {"Lift_Down": "low"}}],
		"b": [{"do": "hold", "thing": "low", "to": 0.0, "hands": {"both": "bar_head"}, "scrub": {"Lift_Down": "low"}}],
	},
	"push_back": {
		"a": [{"do": "move", "thing": "way", "to": 0.0, "follow": "bed_foot", "hands": {"both": "bar_foot"}}],
		"b": [{"do": "go", "at": "lead_head"}, {"do": "hold", "thing": "way", "to": 0.0, "follow": "lead_head", "hands": {"near": "rail_head"}}],
	},
	"load": {
		"a": [{"do": "move", "thing": "slide", "to": 0.0, "time": 3.6, "follow": "bed_foot", "hands": {"both": "bar_foot"}}],
		"b": [{"do": "go", "at": "slide_help"}, {"do": "hold", "thing": "slide", "to": 0.0, "follow": "slide_help", "hands": {"near": "rail_help"}}],
	},
	"close": {
		"a": [{"do": "go", "at": "tip_l", "pass": true}, {"do": "go", "at": "door_l"}, {"do": "move", "thing": "door_l", "to": 0.0, "time": 1.1, "follow": "door_l", "hands": {"R": "door_l"}}],
		"b": [{"do": "go", "at": "tip_r", "pass": true}, {"do": "go", "at": "door_r"}, {"do": "move", "thing": "door_r", "to": 0.0, "time": 1.1, "follow": "door_r", "hands": {"L": "door_r"}}],
	},
	"help_up": {
		"a": [{"do": "go", "at": "up_l"}, {"do": "call", "what": "wake"}, {"do": "hold", "thing": "awake", "to": 1.0, "hands": {"near": "elbow"}}],
		"b": [{"do": "go", "at": "up_r"}, {"do": "hold", "thing": "awake", "to": 1.0, "hands": {"near": "elbow"}}],
	},
	"cover": {
		"a": [{"do": "call", "what": "sheet"}, {"do": "go", "at": "sheet_l"}, {"do": "move", "thing": "sheet", "to": 1.0, "time": 3.4, "follow": "sheet_l", "hands": {"near": "sheet"}}],
		"b": [{"do": "go", "at": "sheet_r"}, {"do": "hold", "thing": "sheet", "to": 1.0, "follow": "sheet_r", "hands": {"near": "sheet"}}, {"do": "call", "what": "covered"}],
	},
	"board": {"a": [{"do": "go", "at": "cab_l"}], "b": [{"do": "go", "at": "cab_r"}]},
}

const PLANS := {
	"patch": ["open", "bags", "reach", "examine", "bandage", "help_up", "pack", "stow", "close", "board"],
	"transport": ["open", "bags", "reach", "examine", "bandage", "pack", "stow", "unload", "push_there", "lower", "lift", "strap", "raise", "push_back", "load", "close", "board"],
	"revive": ["open", "bags", "reach", "examine", "revive", "pack", "stow", "unload", "push_there", "lower", "lift", "strap", "raise", "push_back", "load", "close", "board"],
	"cover": ["open", "bags", "reach", "examine", "cover", "pack", "stow", "close", "board"],
	"collect": ["open", "unload", "push_there", "lower", "lift", "strap", "raise", "push_back", "load", "close", "board"],
}
## Aufgaben, die eine Trage brauchen (Platz hinter dem Wagen und ein Weg bis zum Verletzten), und was sonst getan wird
const NEEDS_BED := {"transport": "patch", "revive": "patch", "collect": ""}
