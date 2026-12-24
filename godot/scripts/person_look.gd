class_name PersonLook
extends RefCounted
## Aussehen einer Person, fest aus einem Seed gewürfelt (gleicher Seed = gleiche Person).
## `roll(seed, role)` liefert ein Dictionary für PersonModel: Körperbau, Gesicht, Alter, Teile (Frisur, Kopfbedeckung, Bart,
## Brille, Oberteil, Ebene darüber, Hose, Schuhe, Schal, Tasche) und die Farben je Platz.
## Rollen: "civil", "customer", "officer" (Polizei), "dealer" (Hein), dazu "clerk" (Verkäufer mit Schürze), "driver"
## (Bahnfahrer), "worker" (Müllwerker, Warnweste). Teile und Platz-Namen stammen aus tools/build_people.py.
## Auftrag 55 (figures): vier Körperbauten je Geschlecht, drei Gesichter je Geschlecht, drei Altersstufen, mehr Frisuren,
## Bärte, Brillen, Kopfbedeckungen, Jacken, Schals, Taschen und Schuhe. Alles gewürfelt wie bisher mit eigenem Zufallsgenerator.

const SLOTS := ["skin", "hair", "top", "top2", "bottom", "shoes", "sole", "eyewhite", "iris", "lip", "frame", "hat", "hat2",
		"brow", "stubble", "bottom2", "lens", "badge", "layer", "layer2", "acc", "acc2", "metal",
		"tag", "tag2"]          # Auftrag 64: Namensschild und Knöpfe der Mitarbeiter, sein Streifen

const TAG_WHITE := Color(0.90, 0.89, 0.86)
const TAG_STRIPE := Color(0.20, 0.30, 0.45)

const SKINS := [Color(0.95, 0.79, 0.67), Color(0.90, 0.72, 0.58), Color(0.82, 0.62, 0.47), Color(0.68, 0.48, 0.34),
		Color(0.53, 0.37, 0.26), Color(0.40, 0.28, 0.20), Color(0.97, 0.84, 0.74)]
const SKIN_WEIGHTS := [0.22, 0.26, 0.2, 0.12, 0.09, 0.05, 0.06]
const HAIRS := [Color(0.07, 0.06, 0.06), Color(0.20, 0.12, 0.08), Color(0.36, 0.23, 0.13), Color(0.72, 0.58, 0.34),
		Color(0.55, 0.26, 0.13), Color(0.62, 0.62, 0.62), Color(0.86, 0.85, 0.82), Color(0.12, 0.10, 0.12)]
const HAIR_WEIGHTS := [0.26, 0.28, 0.2, 0.1, 0.05, 0.05, 0.02, 0.04]
## Gefärbtes Haar (selten, nur die Jungen)
const HAIR_DYED := [Color(0.18, 0.32, 0.72), Color(0.82, 0.30, 0.52), Color(0.20, 0.55, 0.42), Color(0.78, 0.18, 0.16), Color(0.85, 0.80, 0.55)]
## Kleiderfarben (22.12.2026 gedämpft: Alltag statt Buntstift; Zahl und Reihenfolge gleich, damit jeder Seed dieselbe Person bleibt)
const TOPS := [Color(0.20, 0.21, 0.23), Color(0.14, 0.19, 0.29), Color(0.29, 0.32, 0.23), Color(0.38, 0.17, 0.17),
		Color(0.62, 0.52, 0.32), Color(0.50, 0.51, 0.53), Color(0.84, 0.83, 0.80), Color(0.20, 0.34, 0.38), Color(0.38, 0.29, 0.22),
		Color(0.50, 0.33, 0.24), Color(0.58, 0.67, 0.74), Color(0.09, 0.09, 0.10), Color(0.16, 0.27, 0.22), Color(0.32, 0.23, 0.32),
		Color(0.66, 0.52, 0.51), Color(0.34, 0.39, 0.50), Color(0.64, 0.60, 0.50), Color(0.25, 0.25, 0.31), Color(0.46, 0.50, 0.39),
		Color(0.56, 0.38, 0.34)]
const BOTTOMS := [Color(0.13, 0.17, 0.26), Color(0.24, 0.31, 0.43), Color(0.08, 0.08, 0.09), Color(0.28, 0.28, 0.30),
		Color(0.48, 0.43, 0.34), Color(0.62, 0.57, 0.48), Color(0.24, 0.26, 0.19), Color(0.31, 0.25, 0.21), Color(0.15, 0.16, 0.20),
		Color(0.38, 0.44, 0.52), Color(0.40, 0.36, 0.28)]
const SHOES := [Color(0.80, 0.79, 0.76), Color(0.09, 0.09, 0.10), Color(0.42, 0.42, 0.43), Color(0.32, 0.22, 0.15),
		Color(0.27, 0.17, 0.15), Color(0.18, 0.21, 0.29), Color(0.50, 0.44, 0.34)]
const IRISES := [Color(0.25, 0.16, 0.09), Color(0.10, 0.08, 0.07), Color(0.28, 0.42, 0.58), Color(0.30, 0.44, 0.28), Color(0.45, 0.46, 0.48)]
## Jacken und Schals (Plätze `layer` und `acc`)
const OUTER := [Color(0.16, 0.18, 0.22), Color(0.31, 0.25, 0.18), Color(0.23, 0.29, 0.24), Color(0.33, 0.17, 0.17),
		Color(0.19, 0.24, 0.34), Color(0.47, 0.45, 0.40), Color(0.09, 0.09, 0.10), Color(0.50, 0.39, 0.25), Color(0.62, 0.62, 0.63)]
const SCARVES := [Color(0.44, 0.17, 0.17), Color(0.20, 0.24, 0.38), Color(0.68, 0.62, 0.47), Color(0.15, 0.15, 0.16),
		Color(0.27, 0.38, 0.29), Color(0.56, 0.37, 0.24)]

const BUILDS_M := ["m_slim", "m_norm", "m_heavy", "m_broad"]
const BUILDS_F := ["f_slim", "f_norm", "f_heavy", "f_pear"]
const FACES_M := ["m", "m2", "m3"]
const FACES_F := ["f", "f2", "f3"]
const HAIR_M := ["crop", "short", "quiff", "curly", "medium", "afro", "buzz", "slick", "sidepart", "undercut", "manbun", "wavy", ""]
const HAIR_F := ["medium", "bob", "long", "ponytail", "bun", "short", "afro", "long", "braids", "wavy", "pigtails", "curly_long", "undercut"]
## Frisuren, die unter einer Kopfbedeckung Platz haben (kleinere Aufmaße als der Hut)
const HAIR_UNDER_HAT := ["crop", "short", "medium", "bob", "long", "ponytail", "buzz", "sidepart", ""]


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


## Farbe eines Kleidungsstücks neben einem anderen: Beißen sich zwei kräftige Töne, verliert dieses die Hälfte seiner Sättigung; ist es
## genauso hell und gleich gefärbt, wird es etwas dunkler (sonst verschwimmen Hemd und Hose).
static func _beside(c: Color, other: Color) -> Color:
	var apart := absf(c.h - other.h)
	apart = minf(apart, 1.0 - apart)
	if c.s > 0.25 and other.s > 0.25 and apart > 0.10:
		return Color.from_hsv(c.h, c.s * 0.5, c.v)
	if absf(c.v - other.v) < 0.07 and apart < 0.06:
		return _tone(c, 0.72 if c.v > 0.25 else 1.5)
	return c


static func _pick(rng: RandomNumberGenerator, list: Array):
	return list[rng.randi() % list.size()]


## Würfelt ein Aussehen. `role` bestimmt feste Anteile (Uniform, Hein, Verkäufer, Fahrer, Arbeiter).
static func roll(seed_value: int, role := "civil") -> Dictionary:
	var bare := role == "officer_team"         # Einsatzzug (Auftrag 56): Uniform ohne Mütze, den Helm setzt `team_kit.gd` auf
	var crew := role == "crew_ems" or role == "crew_fire"      # Rettung und Feuerwehr: Kleidung wie die Arbeiter, Warnweste am Körper
	var out_role := "officer" if bare else ("worker" if crew else role)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7919 + 13
	var look := {}
	look["seed"] = seed_value
	look["outfit"] = out_role
	var female := rng.randf() < 0.48
	# Alter: 0 jung, 1 mittel, 2 alt
	var age := _weighted(rng, [0.32, 0.5, 0.18])
	if out_role == "officer" or out_role == "worker":
		age = 1 if age == 2 else age
	if out_role == "dealer":
		female = false
		age = 2
	if out_role == "driver":
		age = 1 if age == 0 else age
	if out_role == "clerk":
		age = 0 if age == 2 else age
	var old := age == 2
	look["sex"] = "f" if female else "m"
	look["old"] = old
	look["age"] = age
	var builds: Array = BUILDS_F if female else BUILDS_M
	var bw: Array = [[0.33, 0.43, 0.09, 0.15], [0.24, 0.45, 0.19, 0.12], [0.17, 0.43, 0.32, 0.08]][age]
	look["build"] = builds[_weighted(rng, bw)]
	if out_role == "dealer":
		look["build"] = "m_heavy"
	look["face"] = _pick(rng, FACES_F if female else FACES_M)
	var sc := rng.randf_range(0.88, 0.99) if female else rng.randf_range(0.94, 1.06)
	if rng.randf() < 0.08:
		sc += 0.04                      # hoch aufgeschossen
	if age == 2:
		sc -= 0.03
	look["scale"] = clampf(sc, 0.86, 1.09)
	# Haut: zwischen zwei Nachbarn gemischt, so gibt es mehr als sieben Töne
	var si := _weighted(rng, SKIN_WEIGHTS)
	var sj := clampi(si + (1 if rng.randf() < 0.5 else -1), 0, SKINS.size() - 1)
	var skin: Color = _tone(SKINS[si].lerp(SKINS[sj], rng.randf() * 0.5), rng.randf_range(0.96, 1.04))
	# Haar: je nach Alter ergraut
	var hair_c: Color = HAIRS[_weighted(rng, HAIR_WEIGHTS)]
	if age == 2:
		hair_c = HAIRS[5] if rng.randf() < 0.7 else HAIRS[6]
	elif age == 1 and rng.randf() < 0.35:
		hair_c = hair_c.lerp(HAIRS[5], rng.randf_range(0.25, 0.6))
	elif age == 0 and rng.randf() < 0.05:
		hair_c = _pick(rng, HAIR_DYED)
	# Frisur
	var hair_list: Array = HAIR_F if female else HAIR_M
	var hair: String = hair_list[rng.randi() % hair_list.size()]
	if age == 2 and not female and rng.randf() < 0.55:
		hair = "balding" if rng.randf() < 0.55 else ""
	# Kopfbedeckung
	var hat := ""
	var hr := rng.randf()
	if hr < 0.15:
		hat = ["cap", "capback", "beanie", "cap", "beanie", "bucket", "bucket"][rng.randi() % 7]
	elif hr < 0.19 and age == 2 and not female:
		hat = "flatcap"
	elif hr < 0.25 and female:
		hat = ["scarf", "beret", "scarf"][rng.randi() % 3]
	elif hr < 0.30 and age == 0:
		hat = "headphones"
	if hat != "" and hat != "headphones" and not (hair in HAIR_UNDER_HAT):
		hair = HAIR_UNDER_HAT[rng.randi() % (HAIR_UNDER_HAT.size() - 1)]
	var beard := ""
	if not female:
		var br := rng.randf()
		beard = "stubble" if br < 0.16 else ("beard" if br < 0.26 else ("mustache" if br < 0.31 else ("goatee" if br < 0.36 else (
				"sideburns" if br < 0.41 else ("vandyke" if br < 0.45 else ("chinstrap" if br < 0.50 else ""))))))
		if age == 2 and rng.randf() < 0.4 and beard == "":
			beard = ["mustache", "long", "beard"][rng.randi() % 3]
		if age == 0 and beard == "long":
			beard = "beard"
	var glasses := ""
	var gr := rng.randf()
	if gr < 0.06:
		glasses = "round"
	elif gr < 0.11:
		glasses = "square"
	elif gr < 0.14:
		glasses = "shades"
	elif gr < 0.17:
		glasses = "aviator"
	elif gr < 0.21:
		glasses = "thick"
	elif gr < 0.24 and female:
		glasses = "cateye"
	if age == 2 and glasses == "" and rng.randf() < 0.22:
		glasses = ["round", "thick"][rng.randi() % 2]
	# Kleidung
	var top := ""
	if female:
		top = ["tee", "hoodie", "sweater", "bomber", "coat", "shirt", "tank"][_weighted(rng, [0.2, 0.18, 0.2, 0.08, 0.1, 0.12, 0.12])]
	else:
		top = ["tee", "hoodie", "bomber", "sweater", "coat", "shirt", "tank"][_weighted(rng, [0.26, 0.26, 0.14, 0.12, 0.08, 0.1, 0.04])]
	var bottom := ""
	if female:
		bottom = ["jeans", "jeans", "joggers", "skirt", "skirt", "leggings", "leggings", "trousers"][rng.randi() % 8]
		if top == "coat":
			bottom = "jeans" if rng.randf() < 0.5 else "skirt"
	else:
		bottom = ["jeans", "jeans", "jeans", "joggers", "trousers", "cargo", "cargo"][rng.randi() % 7]
		if rng.randf() < 0.08 and (top == "tee" or top == "tank"):
			bottom = "shorts"
	var shoes := "boots" if rng.randf() < 0.24 else ("hightop" if (age == 0 and rng.randf() < 0.25) else "sneakers")
	if bottom == "skirt" and rng.randf() < 0.5:
		shoes = "boots"
	if (top == "shirt" or bottom == "trousers") and rng.randf() < 0.45:
		shoes = "dress"
	# Ebene darüber (Jacke, Daunenjacke), Schal, Tasche
	var layer := ""
	var lr := rng.randf()
	if top in ["tee", "sweater", "shirt", "hoodie", "tank"]:
		if lr < 0.17:
			layer = "jacket"
		elif lr < 0.27:
			layer = "puffer"
	if top == "hoodie" and hat == "" and rng.randf() < 0.18:
		hat = "hood_up"
		hair = "short"
	var scarf := false
	if (layer == "puffer" or top == "coat") and rng.randf() < 0.35:
		scarf = true
	elif rng.randf() < 0.04:
		scarf = true
	var bag := ""
	var bgr := rng.randf()
	if bgr < (0.14 if age == 0 else 0.07):
		bag = "backpack"
	elif bgr < (0.22 if age == 0 else 0.15):
		bag = "satchel"
	var carry := ""
	var cr := rng.randf()
	if cr < 0.09:
		carry = "coffee"
	elif cr < 0.19 and bag == "":
		carry = "shopping"
	var top_c: Color = TOPS[rng.randi() % TOPS.size()]
	var top2_c: Color = _tone(top_c, 0.62) if rng.randf() < 0.65 else TOPS[rng.randi() % TOPS.size()]
	var bot_c: Color = BOTTOMS[rng.randi() % BOTTOMS.size()]
	var shoe_c: Color = SHOES[rng.randi() % SHOES.size()]
	var hat_c: Color = TOPS[rng.randi() % TOPS.size()]
	var iris_c: Color = IRISES[rng.randi() % IRISES.size()]
	var frame_c: Color = [Color(0.08, 0.08, 0.09), Color(0.35, 0.22, 0.12), Color(0.62, 0.53, 0.33), Color(0.5, 0.5, 0.55), Color(0.40, 0.16, 0.18)][rng.randi() % 5]
	var layer_c: Color = OUTER[rng.randi() % OUTER.size()]
	var acc_c: Color = SCARVES[rng.randi() % SCARVES.size()] if (scarf or bag == "") else [Color(0.18, 0.2, 0.26), Color(0.30, 0.34, 0.22), Color(0.45, 0.2, 0.15), Color(0.12, 0.12, 0.13)][rng.randi() % 4]
	if bag != "" and not scarf:
		acc_c = [Color(0.18, 0.2, 0.26), Color(0.30, 0.34, 0.22), Color(0.45, 0.2, 0.15), Color(0.12, 0.12, 0.13), Color(0.62, 0.5, 0.3)][rng.randi() % 5]
	var umbrella_c: Color = [Color(0.12, 0.12, 0.14), Color(0.16, 0.22, 0.4), Color(0.5, 0.12, 0.14), Color(0.2, 0.36, 0.26)][rng.randi() % 4]
	# Zusammenspiel: nur ein Teil darf Farbe zeigen, der Rest ordnet sich unter (ohne neue Würfe)
	top2_c = top2_c.lerp(_tone(top_c, 0.66), 0.45)
	layer_c = _beside(layer_c, top_c)
	bot_c = _beside(bot_c, top_c)
	shoe_c = _beside(shoe_c, bot_c)
	hat_c = _beside(hat_c, layer_c if layer != "" else top_c)
	look["phone"] = role == "customer"
	var grime := rng.randf_range(0.0, 0.3)
	# feste Rollen
	var layer2_c := _tone(layer_c, 0.65)
	var acc2_c := _tone(acc_c, 0.7)
	if out_role == "officer":
		female = false
		hat = "" if bare else "police_cap"
		hair = "buzz" if bare else ["crop", "short", "buzz"][rng.randi() % 3]
		beard = ""
		top = "police"
		bottom = "trousers"
		shoes = "boots"
		glasses = ""
		layer = ""
		scarf = false
		bag = ""
		carry = ""
		top_c = Color(0.08, 0.12, 0.27)
		top2_c = Color(0.05, 0.07, 0.17)
		bot_c = Color(0.06, 0.08, 0.18)
		shoe_c = Color(0.04, 0.04, 0.05)
		hat_c = Color(0.07, 0.10, 0.24)
		look["build"] = ["m_norm", "m_heavy", "m_norm", "m_broad"][rng.randi() % 4]
		look["sex"] = "m"
		look["face"] = _pick(rng, FACES_M)
		grime = 0.05
	elif out_role == "dealer":
		hair = "short"
		beard = "mustache"
		hat = ""
		glasses = "round"
		top = "vest"
		bottom = "trousers"
		shoes = "boots"
		layer = ""
		scarf = false
		bag = ""
		carry = ""
		top_c = Color(0.86, 0.46, 0.14)
		top2_c = Color(0.16, 0.17, 0.20)
		bot_c = Color(0.07, 0.07, 0.09)
		shoe_c = Color(0.08, 0.06, 0.05)
		hair_c = Color(0.6, 0.6, 0.6)
		skin = SKINS[2]
		look["scale"] = 0.98
		frame_c = Color(0.3, 0.2, 0.1)
		grime = 0.35
	elif out_role == "clerk":
		hat = ""
		layer = "apron"
		scarf = false
		bag = ""
		carry = ""
		top = ["shirt", "tee", "sweater", "shirt"][rng.randi() % 4]
		bottom = ["jeans", "trousers", "jeans"][rng.randi() % 3] if not female else ["jeans", "trousers", "leggings"][rng.randi() % 3]          # kein Rock: er stieß durch die Schürze
		shoes = ["sneakers", "dress", "sneakers"][rng.randi() % 3]
		var ap: Array = [Color(0.18, 0.34, 0.26), Color(0.52, 0.18, 0.18), Color(0.20, 0.26, 0.42), Color(0.22, 0.20, 0.20), Color(0.62, 0.52, 0.30)]
		layer_c = ap[rng.randi() % ap.size()]
		layer2_c = _tone(layer_c, 1.3)
		if not (hair in HAIR_UNDER_HAT):
			hair = "short" if not female else "ponytail"
		grime = 0.04
	elif out_role == "driver":
		hat = "driver_cap"
		layer = ""
		scarf = false
		bag = ""
		carry = ""
		top = "shirt"
		bottom = "trousers"
		shoes = "dress"
		top_c = [Color(0.86, 0.88, 0.92), Color(0.62, 0.72, 0.84), Color(0.84, 0.84, 0.80)][rng.randi() % 3]
		top2_c = _tone(top_c, 0.7)
		bot_c = [Color(0.10, 0.11, 0.15), Color(0.16, 0.17, 0.2)][rng.randi() % 2]
		shoe_c = Color(0.06, 0.06, 0.07)
		hat_c = Color(0.12, 0.14, 0.20)
		if not (hair in HAIR_UNDER_HAT):
			hair = "short" if not female else "ponytail"
		grime = 0.06
	elif out_role == "worker":
		hat = "hardhat" if rng.randf() < 0.7 else "cap"
		layer = "hivis"
		scarf = false
		bag = ""
		carry = ""
		top = ["tee", "hoodie", "sweater", "tee"][rng.randi() % 4]
		bottom = ["cargo", "trousers", "cargo", "jeans"][rng.randi() % 4]
		shoes = "boots"
		var hv: Array = [Color(0.96, 0.46, 0.06), Color(0.86, 0.90, 0.12), Color(0.96, 0.50, 0.10)]
		layer_c = hv[rng.randi() % hv.size()]
		layer2_c = Color(0.82, 0.83, 0.85)
		hat_c = [Color(0.95, 0.80, 0.10), Color(0.92, 0.92, 0.9), Color(0.96, 0.46, 0.06)][rng.randi() % 3]
		if not (hair in HAIR_UNDER_HAT):
			hair = "short" if not female else "ponytail"
		grime = rng.randf_range(0.55, 0.9)
	if crew:
		look["crew"] = role
		var fire := role == "crew_fire"
		hat = "hardhat" if fire else ""
		hat_c = Color(0.80, 0.82, 0.74)
		layer_c = Color(0.80, 0.12, 0.08) if fire else Color(0.96, 0.42, 0.05)
		top = "sweater"
		top_c = Color(0.10, 0.12, 0.17) if fire else Color(0.88, 0.89, 0.90)
		top2_c = _tone(top_c, 0.8)
		bottom = "cargo"
		bot_c = Color(0.10, 0.12, 0.17) if fire else Color(0.70, 0.14, 0.09)
		shoe_c = Color(0.06, 0.06, 0.07)
		grime = 0.1
	look["hair"] = hair
	look["hat"] = hat
	look["beard"] = beard
	look["glasses"] = glasses
	if bottom == "skirt" and (top == "coat" or layer == "apron"):
		bottom = "leggings"               # Rock und Mantel (oder Schürze) enden gleich hoch: Der eine Saum käme durch den anderen
	look["top"] = top
	look["bottom"] = bottom
	look["shoes"] = shoes
	look["layer"] = layer
	look["scarf"] = scarf
	look["bag"] = bag
	look["carry"] = carry
	look["grime"] = grime
	look["wrinkle"] = [rng.randf_range(0.0, 0.12), rng.randf_range(0.2, 0.5), rng.randf_range(0.65, 1.0)][age]
	look["umbrella"] = rng.randf() < FiguresBalance.UMBRELLA_RAIN_SHARE
	var lip := skin.lerp(Color(0.62, 0.22, 0.24), 0.45 if not female else 0.6) * 0.95
	if female and rng.randf() < 0.3:
		lip = Color(0.62, 0.16, 0.2)
	var cols := {
		"skin": skin, "hair": hair_c, "top": top_c, "top2": top2_c, "bottom": bot_c, "shoes": shoe_c,
		"sole": Color(0.80, 0.79, 0.76) if shoes in ["sneakers", "hightop"] else Color(0.07, 0.07, 0.07),
		"eyewhite": Color(0.78, 0.76, 0.73).lerp(skin, 0.10 + 0.14 * (1.0 - skin.get_luminance())), "iris": iris_c, "lip": lip, "frame": frame_c,
		"hat": hat_c, "hat2": _tone(hat_c, 0.6), "brow": _tone(hair_c, 0.8), "stubble": skin.lerp(hair_c, 0.4),
		"bottom2": _tone(bot_c, 1.35) if bot_c.get_luminance() < 0.3 else _tone(bot_c, 0.7), "lens": Color(0.04, 0.04, 0.06),
		"badge": Color(0.72, 0.72, 0.74),
		"layer": layer_c, "layer2": layer2_c, "acc": acc_c, "acc2": acc2_c, "metal": Color(0.66, 0.67, 0.70),
		"tag": TAG_WHITE, "tag2": TAG_STRIPE,
	}
	if out_role == "officer":
		cols["hat2"] = Color(0.03, 0.04, 0.09)
		cols["top2"] = Color(0.03, 0.04, 0.1)
	if out_role == "driver":
		cols["hat2"] = Color(0.55, 0.10, 0.12)
	if hat == "headphones":
		cols["hat"] = _pick(rng, [Color(0.08, 0.08, 0.09), Color(0.70, 0.70, 0.72), Color(0.6, 0.12, 0.14), Color(0.14, 0.2, 0.4)])
		cols["hat2"] = _tone(cols["hat"], 0.7)
	look["umbrella_color"] = umbrella_c
	look["colors"] = cols
	return look


## Oberteile und Hosen, unter denen Haut zu sehen ist (Auftrag 56): Haut gibt es nur dort, wo kein Stoff liegt.
const SKIN_TOP := {"tee": "short", "tank": "none", "polo": "short", "rolled": "short", "chef": "short"}
## Offene oder geschlossene Jacken: darunter liegt nur ein Einsatz im Ausschnitt statt des ganzen Oberteils
const COVERING := ["jacket", "puffer", "kittel", "blazer"]
const SKIN_LEGS := {"shorts": "short", "skirt": "knee"}


## Namen der Teile (ohne Detailstufe). Die Reihenfolge ist fest, damit der Schlüssel gleich bleibt.
## Unter einer Jacke steckt nur die Vorderseite des Oberteils (`under_…`): Der Rest wäre unsichtbar und könnte durchscheinen.
static func part_list(look: Dictionary) -> Array:
	var b: String = look["build"]
	var layer: String = look["layer"]
	var covered := layer in COVERING
	var skin_top: String = "long" if covered else String(SKIN_TOP.get(look["top"], "long"))
	var names := ["skin_%s_%s_%s" % [skin_top, SKIN_LEGS.get(look["bottom"], "long"), b], "head_" + String(look["face"]),
			"%s_%s_%s" % ["under" if covered else "top", look["top"], b], "bottom_%s_%s" % [look["bottom"], b], "shoes_" + String(look["shoes"])]
	if layer != "":
		names.append("layer_%s_%s" % [layer, b])
	var hat: String = look["hat"]
	if look["hair"] != "" and hat != "scarf":
		# unter Mütze und Hut liegt das Haar an (sonst wächst es durch den Stoff)
		var flat: bool = hat != "" and hat != "headphones" and look["hair"] in HAIR_UNDER_HAT
		names.append("hair_" + String(look["hair"]) + ("_h" if flat else ""))
	if hat != "":
		names.append("hat_" + hat)
	if look["beard"] != "":
		names.append("beard_" + String(look["beard"]))
	if look["glasses"] != "":
		names.append("glasses_" + String(look["glasses"]))
	if look["scarf"]:
		names.append("acc_scarf_" + b)
	if look["bag"] != "":
		names.append("acc_%s_%s" % [look["bag"], b])
	for e: String in look.get("extras", []):      # Auftrag 64: Beiwerk der Mitarbeiter (Krawatte, Maßband, Geschirrtuch, Köcher)
		names.append("extra_%s_%s" % [e, b])
	return names


## Eindeutiger Schlüssel (Teile + Farben): zwei gleiche Aussehen teilen sich das Mesh.
static func key(look: Dictionary) -> String:
	var s := "|".join(PackedStringArray(part_list(look)))
	for k in SLOTS:
		s += "|" + (look["colors"][k] as Color).to_html(false)
	return s


## Kennzahl für Vielfalt: Teile ohne Farben (Körperbau, Gesicht, Frisur, Hut, Bart, Brille, Oberteil, Ebene, Hose, Schuhe, Schal, Tasche).
static func shape_key(look: Dictionary) -> String:
	return "|".join(PackedStringArray(part_list(look)))
