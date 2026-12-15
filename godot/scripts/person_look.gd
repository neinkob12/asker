class_name PersonLook
extends RefCounted
## Aussehen einer Person, fest aus einem Seed gewürfelt (gleicher Seed = gleiche Person).
## `roll(seed, role)` liefert ein Dictionary für PersonModel: Körperbau, Teile (Frisur, Hut, Bart, Brille, Oberteil, Hose,
## Schuhe) und die Farben je Platz. Rollen: "civil", "customer", "officer" (Polizei), "dealer" (Hein).
## Teile und Platz-Namen stammen aus tools/build_people.py.

const SLOTS := ["skin", "hair", "top", "top2", "bottom", "shoes", "sole", "eyewhite", "iris", "lip", "frame", "hat", "hat2",
		"brow", "stubble", "bottom2", "lens", "badge"]

const SKINS := [Color(0.95, 0.79, 0.67), Color(0.90, 0.72, 0.58), Color(0.82, 0.62, 0.47), Color(0.68, 0.48, 0.34),
		Color(0.53, 0.37, 0.26), Color(0.40, 0.28, 0.20), Color(0.97, 0.84, 0.74)]
const SKIN_WEIGHTS := [0.22, 0.26, 0.2, 0.12, 0.09, 0.05, 0.06]
const HAIRS := [Color(0.07, 0.06, 0.06), Color(0.20, 0.12, 0.08), Color(0.36, 0.23, 0.13), Color(0.72, 0.58, 0.34),
		Color(0.55, 0.26, 0.13), Color(0.62, 0.62, 0.62), Color(0.86, 0.85, 0.82), Color(0.12, 0.10, 0.12)]
const HAIR_WEIGHTS := [0.26, 0.28, 0.2, 0.1, 0.05, 0.05, 0.02, 0.04]
const TOPS := [Color(0.20, 0.21, 0.23), Color(0.14, 0.20, 0.32), Color(0.30, 0.35, 0.20), Color(0.50, 0.16, 0.16),
		Color(0.78, 0.60, 0.20), Color(0.52, 0.53, 0.55), Color(0.88, 0.87, 0.84), Color(0.16, 0.38, 0.42),
		Color(0.45, 0.30, 0.20), Color(0.68, 0.34, 0.18), Color(0.60, 0.72, 0.80), Color(0.08, 0.08, 0.09),
		Color(0.14, 0.30, 0.22), Color(0.40, 0.22, 0.38), Color(0.82, 0.54, 0.56)]
const BOTTOMS := [Color(0.13, 0.17, 0.28), Color(0.24, 0.32, 0.47), Color(0.07, 0.07, 0.08), Color(0.30, 0.30, 0.32),
		Color(0.55, 0.48, 0.36), Color(0.78, 0.72, 0.60), Color(0.22, 0.26, 0.16), Color(0.36, 0.24, 0.20), Color(0.15, 0.15, 0.2)]
const SHOES := [Color(0.88, 0.88, 0.86), Color(0.08, 0.08, 0.09), Color(0.45, 0.45, 0.47), Color(0.34, 0.22, 0.14),
		Color(0.72, 0.18, 0.16), Color(0.16, 0.22, 0.38)]
const IRISES := [Color(0.25, 0.16, 0.09), Color(0.10, 0.08, 0.07), Color(0.28, 0.42, 0.58), Color(0.30, 0.44, 0.28), Color(0.45, 0.46, 0.48)]

const TOP_KINDS_M := ["tee", "hoodie", "bomber", "sweater", "coat"]
const TOP_WEIGHTS_M := [0.28, 0.30, 0.18, 0.14, 0.10]
const BUILDS_M := ["m_slim", "m_norm", "m_heavy"]
const BUILDS_F := ["f_slim", "f_norm", "f_heavy"]
const HAIR_M := ["crop", "short", "quiff", "curly", "medium", "afro", ""]
const HAIR_F := ["medium", "bob", "long", "ponytail", "bun", "short", "afro", "long"]
## Frisuren, die unter einer Kopfbedeckung Platz haben (kleinere Aufmaße als der Hut)
const HAIR_UNDER_HAT := ["crop", "short", "medium", "bob", "long", "ponytail", ""]


static func _weighted(rng: RandomNumberGenerator, weights: Array) -> int:
	var total := 0.0
	for w in weights:
		total += float(w)
	var r := rng.randf() * total
	for i in weights.size():
		r -= float(weights[i])
		if r <= 0.0:
			return i
	return weights.size() - 1


static func _tone(c: Color, f: float) -> Color:
	return Color(clampf(c.r * f, 0, 1), clampf(c.g * f, 0, 1), clampf(c.b * f, 0, 1))


## Würfelt ein Aussehen. `role` bestimmt feste Anteile (Uniform, Hein).
static func roll(seed_value: int, role := "civil") -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7919 + 13
	var look := {}
	var female := rng.randf() < 0.48
	var old := rng.randf() < 0.14
	if role == "officer":
		old = false
	if role == "dealer":
		female = false
		old = true
	look["sex"] = "f" if female else "m"
	look["old"] = old
	var builds: Array = BUILDS_F if female else BUILDS_M
	var bw := [0.3, 0.45, 0.25] if not old else [0.2, 0.45, 0.35]
	look["build"] = builds[_weighted(rng, bw)]
	if role == "dealer":
		look["build"] = "m_heavy"
	look["scale"] = rng.randf_range(0.89, 0.97) if female else rng.randf_range(0.95, 1.03)
	if old:
		look["scale"] = float(look["scale"]) - 0.03
	var skin: Color = SKINS[_weighted(rng, SKIN_WEIGHTS)]
	var hair_c: Color = HAIRS[_weighted(rng, HAIR_WEIGHTS)]
	if old:
		hair_c = HAIRS[5] if rng.randf() < 0.7 else HAIRS[6]
	# Frisur
	var hair_list: Array = HAIR_F if female else HAIR_M
	var hair: String = hair_list[rng.randi() % hair_list.size()]
	if old and not female and rng.randf() < 0.35:
		hair = ""
	# Kopfbedeckung
	var hat := ""
	var hr := rng.randf()
	if hr < 0.16:
		hat = ["cap", "capback", "beanie", "cap", "beanie"][rng.randi() % 5]
	elif hr < 0.20 and old and not female:
		hat = "flatcap"
	elif hr < 0.25 and female:
		hat = "scarf"
	if hat != "" and not (hair in HAIR_UNDER_HAT):
		hair = HAIR_UNDER_HAT[rng.randi() % (HAIR_UNDER_HAT.size() - 1)]
	var beard := ""
	if not female:
		var br := rng.randf()
		beard = "stubble" if br < 0.18 else ("beard" if br < 0.30 else ("mustache" if br < 0.36 else ("goatee" if br < 0.42 else "")))
		if old and rng.randf() < 0.4 and beard == "":
			beard = "mustache"
	var glasses := ""
	var gr := rng.randf()
	if gr < 0.07:
		glasses = "round"
	elif gr < 0.14:
		glasses = "square"
	elif gr < 0.17:
		glasses = "shades"
	# Kleidung
	var top := ""
	if female:
		top = ["tee", "hoodie", "sweater", "bomber", "coat"][_weighted(rng, [0.26, 0.24, 0.24, 0.12, 0.14])]
	else:
		top = TOP_KINDS_M[_weighted(rng, TOP_WEIGHTS_M)]
	var bottom := ""
	if female:
		bottom = ["jeans", "jeans", "joggers", "skirt", "skirt"][rng.randi() % 5]
		if top == "coat":
			bottom = "jeans" if rng.randf() < 0.5 else "skirt"
	else:
		bottom = ["jeans", "jeans", "jeans", "joggers", "trousers"][rng.randi() % 5]
		if rng.randf() < 0.08 and top == "tee":
			bottom = "shorts"
	var shoes := "boots" if rng.randf() < 0.28 else "sneakers"
	if bottom == "skirt" and rng.randf() < 0.5:
		shoes = "boots"
	var top_c: Color = TOPS[rng.randi() % TOPS.size()]
	var top2_c: Color = _tone(top_c, 0.62) if rng.randf() < 0.65 else TOPS[rng.randi() % TOPS.size()]
	var bot_c: Color = BOTTOMS[rng.randi() % BOTTOMS.size()]
	var shoe_c: Color = SHOES[rng.randi() % SHOES.size()]
	var hat_c: Color = TOPS[rng.randi() % TOPS.size()]
	var iris_c: Color = IRISES[rng.randi() % IRISES.size()]
	var frame_c: Color = [Color(0.08, 0.08, 0.09), Color(0.35, 0.22, 0.12), Color(0.75, 0.62, 0.3), Color(0.5, 0.5, 0.55)][rng.randi() % 4]
	look["phone"] = role == "customer"
	# feste Rollen
	if role == "officer":
		female = false
		hat = "police_cap"
		hair = ["crop", "short"][rng.randi() % 2]
		beard = ""
		top = "police"
		bottom = "trousers"
		shoes = "boots"
		glasses = ""
		top_c = Color(0.08, 0.12, 0.27)
		top2_c = Color(0.05, 0.07, 0.17)
		bot_c = Color(0.06, 0.08, 0.18)
		shoe_c = Color(0.04, 0.04, 0.05)
		hat_c = Color(0.07, 0.10, 0.24)
		look["build"] = ["m_norm", "m_heavy", "m_norm"][rng.randi() % 3]
		look["sex"] = "m"
	elif role == "dealer":
		hair = "short"
		beard = "mustache"
		hat = ""
		glasses = "round"
		top = "vest"
		bottom = "trousers"
		shoes = "boots"
		top_c = Color(0.86, 0.46, 0.14)
		top2_c = Color(0.16, 0.17, 0.20)
		bot_c = Color(0.07, 0.07, 0.09)
		shoe_c = Color(0.08, 0.06, 0.05)
		hair_c = Color(0.6, 0.6, 0.6)
		skin = SKINS[2]
		look["scale"] = 0.98
		frame_c = Color(0.3, 0.2, 0.1)
	look["hair"] = hair
	look["hat"] = hat
	look["beard"] = beard
	look["glasses"] = glasses
	look["top"] = top
	look["bottom"] = bottom
	look["shoes"] = shoes
	var lip := skin.lerp(Color(0.62, 0.22, 0.24), 0.45 if not female else 0.6) * 0.95
	if female and rng.randf() < 0.3:
		lip = Color(0.62, 0.16, 0.2)
	var cols := {
		"skin": skin, "hair": hair_c, "top": top_c, "top2": top2_c, "bottom": bot_c, "shoes": shoe_c,
		"sole": Color(0.80, 0.79, 0.76) if shoes == "sneakers" else Color(0.07, 0.07, 0.07),
		"eyewhite": Color(0.93, 0.92, 0.90), "iris": iris_c, "lip": lip, "frame": frame_c,
		"hat": hat_c, "hat2": _tone(hat_c, 0.6), "brow": _tone(hair_c, 0.8), "stubble": skin.lerp(hair_c, 0.4),
		"bottom2": _tone(bot_c, 1.35) if bot_c.get_luminance() < 0.3 else _tone(bot_c, 0.7), "lens": Color(0.04, 0.04, 0.06),
		"badge": Color(0.72, 0.72, 0.74),
	}
	if role == "officer":
		cols["hat2"] = Color(0.03, 0.04, 0.09)
		cols["top2"] = Color(0.03, 0.04, 0.1)
	look["colors"] = cols
	return look


## Eindeutiger Schlüssel (Teile + Farben): zwei gleiche Aussehen teilen sich das Mesh.
static func key(look: Dictionary) -> String:
	var s := "%s|%s|%s|%s|%s|%s|%s|%s" % [look["build"], look["sex"], look["hair"], look["hat"], look["beard"], look["glasses"], look["top"], look["bottom"]]
	s += "|" + look["shoes"]
	for k in SLOTS:
		s += "|" + (look["colors"][k] as Color).to_html(false)
	return s
