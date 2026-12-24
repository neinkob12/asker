class_name ClerkLook
extends RefCounted
## Aussehen der Mitarbeiter in den Läden (Auftrag 64, docs/laeden-mitarbeiter.md): Kleidung je Raum als Daten, die Person selbst (Alter,
## Geschlecht, Körperbau, Gesicht, Haare) fest aus der Kennung des Ladens gewürfelt. Rein: keine Autoloads, läuft in jedem Prüfskript.
## Den Körper würfelt `PersonLook.roll` mit einem eigenen Seed, alles Weitere ein eigener Generator; die Würfe der Passanten bleiben gleich.
## Die Teile (Kittel, Schürzen, Polo, Kochjacke …) stammen aus tools/people_work.py.

const WHITE := Color(0.86, 0.86, 0.83)
const CREAM := Color(0.84, 0.80, 0.70)
const BLACK := Color(0.075, 0.075, 0.085)
const DENIM := Color(0.17, 0.22, 0.32)
const LEATHER := Color(0.30, 0.18, 0.10)
const NONE := Color(0, 0, 0, 0)

## Gebrauchsspuren insgesamt: Die Leute arbeiten in den Sachen, die Sachen sind aber gewaschen (Rückmeldung des Spielers: maßvoll).
const WEAR := 0.4

## Kleidung je Raum. Listen sind Auswahl (je Laden ein Wurf), `~accent` steht für die Farbe des Ladenschilds.
##  sets   Oberteil und Ebene: [Oberteil, Farbe, Kragen, Ebene, Farbe, Besatz]
##  hats   Kopfbedeckungen ("" = keine), hat_c Farben
##  extras Beiwerk mit Wahrscheinlichkeit: {Name: Anteil}
##  stain  Flecken (Farbe, Alpha = Stärke), dust Wischer und Staub
const ROOMS := {
	"baeckerei": {"sets": [["rolled", WHITE, WHITE, "bib", Color(0.33, 0.20, 0.13), Color(0.24, 0.14, 0.09)], ["polo", CREAM, Color(0.42, 0.25, 0.15), "half", Color(0.36, 0.22, 0.14), Color(0.28, 0.17, 0.11)],
			["rolled", CREAM, CREAM, "bib", Color(0.80, 0.76, 0.66), Color(0.42, 0.25, 0.15)]],
			"hats": ["chefcap", "", "bandana", ""], "hat_c": [Color(0.33, 0.20, 0.13), WHITE], "extras": {"towel": 0.4}, "stain": Color(0.45, 0.30, 0.16, 0.25), "dust": Color(0.93, 0.90, 0.84, 0.75)},
	"baeckerei_cafe": {"sets": [["rolled", Color(0.16, 0.17, 0.19), Color(0.16, 0.17, 0.19), "bib", Color(0.42, 0.29, 0.18), LEATHER], ["polo", BLACK, BLACK, "bib", Color(0.55, 0.43, 0.29), Color(0.20, 0.14, 0.10)]],
			"hats": ["", "", "chefcap"], "hat_c": [BLACK], "extras": {"towel": 0.6}, "stain": Color(0.20, 0.11, 0.06, 0.35), "dust": Color(0.93, 0.90, 0.84, 0.45)},
	"cafe": {"sets": [["rolled", Color(0.70, 0.76, 0.82), Color(0.70, 0.76, 0.82), "bib", Color(0.12, 0.13, 0.14), LEATHER], ["tee", WHITE, WHITE, "bib", Color(0.24, 0.30, 0.27), LEATHER], ["rolled", WHITE, WHITE, "bib", Color(0.46, 0.33, 0.22), BLACK]],
			"hats": ["", "", "", "beanie"], "hat_c": [Color(0.35, 0.20, 0.16), BLACK], "extras": {"towel": 0.6}, "ink": 0.5, "stain": Color(0.17, 0.09, 0.05, 0.40), "dust": NONE},
	"blumen": {"sets": [["rolled", Color(0.72, 0.66, 0.56), Color(0.72, 0.66, 0.56), "bib", Color(0.17, 0.27, 0.18), LEATHER], ["sweater", Color(0.80, 0.77, 0.70), Color(0.80, 0.77, 0.70), "bib", Color(0.28, 0.36, 0.25), Color(0.20, 0.25, 0.18)]],
			"hats": ["", "", "bandana"], "hat_c": [Color(0.55, 0.24, 0.24), Color(0.25, 0.36, 0.28)], "extras": {}, "stain": Color(0.12, 0.17, 0.05, 0.40), "dust": Color(0.24, 0.17, 0.11, 0.45)},
	"buecher": {"sets": [["shirt", Color(0.62, 0.68, 0.74), Color(0.62, 0.68, 0.74), "bib", Color(0.26, 0.15, 0.17), LEATHER], ["sweater", Color(0.55, 0.42, 0.24), Color(0.50, 0.38, 0.22), "bib", Color(0.16, 0.20, 0.27), LEATHER]],
			"hats": [""], "extras": {}, "glasses": 0.7, "stain": Color(0.10, 0.10, 0.16, 0.10), "dust": Color(0.70, 0.66, 0.58, 0.25)},
	"friseur": {"sets": [["tee", BLACK, BLACK, "bib", Color(0.10, 0.10, 0.115), LEATHER], ["rolled", Color(0.13, 0.13, 0.15), Color(0.13, 0.13, 0.15), "bib", Color(0.20, 0.19, 0.21), LEATHER], ["tee", Color(0.62, 0.60, 0.57), Color(0.62, 0.60, 0.57), "bib", BLACK, LEATHER]],
			"hats": [""], "extras": {"holster": 1.0}, "ink": 0.7, "stain": Color(0.25, 0.17, 0.12, 0.10), "dust": Color(0.42, 0.33, 0.26, 0.30), "hairy": true},
	"apotheke": {"sets": [["shirt", Color(0.66, 0.75, 0.82), Color(0.66, 0.75, 0.82), "kittel", WHITE, WHITE], ["rolled", WHITE, WHITE, "kittel", WHITE, WHITE], ["tee", Color(0.24, 0.42, 0.40), Color(0.24, 0.42, 0.40), "kittel", WHITE, WHITE]],
			"hats": [""], "extras": {}, "glasses": 0.5, "stripe": Color(0.62, 0.10, 0.12), "stain": Color(0.55, 0.52, 0.45, 0.10), "dust": NONE, "tidy": true},
	"optiker": {"sets": [["shirt", Color(0.74, 0.79, 0.84), Color(0.74, 0.79, 0.84), "kittel", WHITE, WHITE], ["shirt", Color(0.20, 0.23, 0.30), Color(0.20, 0.23, 0.30), "kittel", WHITE, WHITE]],
			"hats": [""], "extras": {"tie": 0.35}, "glasses": 1.0, "stripe": Color(0.12, 0.28, 0.42), "stain": NONE, "dust": NONE, "tidy": true},
	"elektro": {"sets": [["polo", "~accent", BLACK, "", NONE, NONE], ["polo", BLACK, "~accent", "", NONE, NONE]], "hats": [""], "extras": {}, "stain": NONE, "dust": Color(0.60, 0.58, 0.55, 0.20)},
	"drogerie": {"sets": [["polo", "~accent", WHITE, "", NONE, NONE], ["polo", WHITE, "~accent", "half", "~accent", "~accent"]], "hats": [""], "extras": {}, "stain": NONE, "dust": NONE, "tidy": true},
	"supermarkt": {"sets": [["polo", "~accent", BLACK, "", NONE, NONE], ["polo", "~accent", WHITE, "half", BLACK, BLACK]], "hats": ["", "", "cap"], "hat_c": ["~accent"], "extras": {}, "stain": Color(0.10, 0.10, 0.10, 0.18), "dust": Color(0.60, 0.56, 0.50, 0.30)},
	"haushalt": {"sets": [["polo", "~accent", CREAM, "half", Color(0.24, 0.25, 0.27), LEATHER], ["polo", Color(0.25, 0.33, 0.36), CREAM, "", NONE, NONE]], "hats": [""], "extras": {"tape": 1.0}, "stain": NONE, "dust": Color(0.66, 0.62, 0.55, 0.35)},
	"doener": {"sets": [["chef", BLACK, Color(0.45, 0.09, 0.08), "half", Color(0.34, 0.08, 0.08), BLACK], ["chef", WHITE, BLACK, "half", BLACK, BLACK], ["tee", BLACK, BLACK, "bib", Color(0.40, 0.09, 0.09), BLACK]],
			"hats": ["chefcap", "bandana", "chefcap"], "hat_c": [BLACK, Color(0.45, 0.09, 0.08)], "extras": {"towel": 0.75}, "stain": Color(0.34, 0.12, 0.04, 0.75), "dust": Color(0.80, 0.74, 0.62, 0.35)},
	"imbiss": {"sets": [["chef", WHITE, WHITE, "half", WHITE, WHITE], ["tee", WHITE, WHITE, "bib", WHITE, WHITE], ["chef", WHITE, Color(0.16, 0.24, 0.40), "half", Color(0.16, 0.24, 0.40), Color(0.16, 0.24, 0.40)]],
			"hats": ["toque", "chefcap", "bandana"], "hat_c": [WHITE, WHITE, Color(0.16, 0.24, 0.40)], "extras": {"towel": 0.7}, "stain": Color(0.45, 0.16, 0.04, 0.75), "dust": Color(0.72, 0.62, 0.42, 0.45)},
	"nudel": {"sets": [["chef", BLACK, BLACK, "half", Color(0.12, 0.13, 0.15), Color(0.50, 0.10, 0.10)], ["chef", Color(0.20, 0.24, 0.32), BLACK, "half", BLACK, BLACK]],
			"hats": ["bandana", "chefcap", "bandana"], "hat_c": [Color(0.60, 0.12, 0.11), WHITE, BLACK], "extras": {"towel": 0.8}, "ink": 0.4, "stain": Color(0.24, 0.12, 0.05, 0.60), "dust": Color(0.90, 0.87, 0.80, 0.50)},
	"fahrrad": {"sets": [["tee", Color(0.32, 0.34, 0.36), Color(0.32, 0.34, 0.36), "work", Color(0.13, 0.15, 0.17), LEATHER], ["rolled", Color(0.22, 0.29, 0.40), Color(0.22, 0.29, 0.40), "work", Color(0.35, 0.25, 0.16), BLACK], ["rolled", Color(0.40, 0.22, 0.16), Color(0.36, 0.20, 0.14), "work", Color(0.16, 0.18, 0.17), LEATHER]],
			"hats": ["", "beanie", "cap"], "hat_c": [BLACK, Color(0.45, 0.22, 0.12), Color(0.22, 0.27, 0.30)], "extras": {}, "ink": 0.6, "stain": Color(0.025, 0.023, 0.02, 0.85), "dust": Color(0.05, 0.048, 0.045, 0.65)},
	"bank": {"sets": [["shirt", WHITE, WHITE, "blazer", Color(0.10, 0.13, 0.20), Color(0.09, 0.115, 0.18)], ["shirt", Color(0.70, 0.77, 0.84), Color(0.70, 0.77, 0.84), "blazer", Color(0.17, 0.18, 0.20), Color(0.15, 0.16, 0.18)], ["shirt", WHITE, WHITE, "", NONE, NONE]],
			"hats": [""], "extras": {"tie": 0.9}, "smart": true, "stain": NONE, "dust": NONE, "tidy": true},
	"kiosk": {"sets": [["hoodie", Color(0.30, 0.33, 0.30), Color(0.26, 0.29, 0.26), "", NONE, NONE], ["rolled", Color(0.46, 0.20, 0.17), Color(0.46, 0.20, 0.17), "", NONE, NONE], ["sweater", Color(0.50, 0.41, 0.28), Color(0.45, 0.37, 0.25), "", NONE, NONE], ["tee", Color(0.20, 0.24, 0.31), Color(0.20, 0.24, 0.31), "half", BLACK, BLACK]],
			"hats": ["", "cap", "", "beanie"], "hat_c": [BLACK, Color(0.24, 0.30, 0.40)], "extras": {}, "ink": 0.3, "stain": Color(0.20, 0.12, 0.06, 0.25), "dust": Color(0.55, 0.52, 0.48, 0.25)},
	"spaeti": {"sets": [["hoodie", BLACK, BLACK, "", NONE, NONE], ["bomber", Color(0.20, 0.24, 0.19), BLACK, "", NONE, NONE], ["tee", Color(0.60, 0.58, 0.54), Color(0.60, 0.58, 0.54), "", NONE, NONE], ["tee", Color(0.16, 0.19, 0.26), WHITE, "", NONE, NONE]],
			"hats": ["cap", "", "beanie", ""], "hat_c": [BLACK, Color(0.38, 0.14, 0.14)], "extras": {}, "ink": 0.6, "stain": Color(0.12, 0.09, 0.06, 0.20), "dust": Color(0.55, 0.52, 0.48, 0.20)},
	"kneipe": {"sets": [["rolled", Color(0.80, 0.78, 0.72), Color(0.80, 0.78, 0.72), "half", BLACK, LEATHER], ["rolled", Color(0.36, 0.13, 0.12), Color(0.36, 0.13, 0.12), "half", LEATHER, BLACK], ["tee", BLACK, BLACK, "half", Color(0.20, 0.14, 0.10), BLACK]],
			"hats": ["", "", "flatcap"], "hat_c": [Color(0.24, 0.22, 0.20)], "extras": {"towel": 1.0}, "ink": 0.6, "stain": Color(0.30, 0.19, 0.07, 0.45), "dust": NONE},
	"kleidung": {"sets": [["sweater", BLACK, BLACK, "blazer", Color(0.56, 0.47, 0.36), Color(0.52, 0.43, 0.33)], ["tee", WHITE, WHITE, "blazer", Color(0.24, 0.26, 0.30), Color(0.22, 0.24, 0.28)], ["rolled", Color(0.58, 0.62, 0.55), Color(0.58, 0.62, 0.55), "", NONE, NONE], ["sweater", Color(0.46, 0.20, 0.19), Color(0.42, 0.18, 0.17), "", NONE, NONE]],
			"hats": [""], "extras": {"tape": 0.8}, "smart": true, "glasses": 0.3, "stain": NONE, "dust": NONE, "tidy": true},
	"waschsalon": {"sets": [["polo", Color(0.24, 0.42, 0.55), WHITE, "", NONE, NONE], ["tee", Color(0.62, 0.70, 0.74), Color(0.62, 0.70, 0.74), "bib", Color(0.20, 0.32, 0.44), WHITE]],
			"hats": ["", "", "bandana"], "hat_c": [Color(0.24, 0.42, 0.55)], "extras": {"towel": 0.8}, "stain": NONE, "dust": Color(0.90, 0.92, 0.94, 0.25)},
}

## Arten, die sich kleiden wie eine andere.
const SAME := {"restaurant": "cafe", "bar": "kneipe", "club": "kneipe", "eis": "baeckerei", "feinkost": "baeckerei", "metzger": "imbiss", "wein": "cafe", "tee": "cafe", "shisha": "spaeti", "schmuck": "bank", "reisebuero": "optiker", "kosmetik": "apotheke", "foto": "elektro", "schuhe": "kleidung", "spielwaren": "haushalt", "hoerakustik": "optiker", "schluesseldienst": "fahrrad", "hotel": "bank", "kino": "elektro", "pfandhaus": "buecher", "post": "drogerie", "laden": "haushalt", "reformhaus": "drogerie", "sonnenstudio": "waschsalon"}

const NAMES_M := ["Jupp", "Emre", "Matteo", "Henning", "Karim", "Lutz", "Piotr", "Tarek", "Niklas", "Volker", "Danilo", "Samuel", "Ruben", "Cem", "Holger", "Minh"]
const NAMES_F := ["Marlene", "Aylin", "Giulia", "Svenja", "Leyla", "Uschi", "Kasia", "Nour", "Hanna", "Renate", "Milena", "Ada", "Ronja", "Selin", "Birgit", "Linh"]
const BIG_HAIR := ["afro", "curly", "curly_long", "bun", "manbun", "quiff", "wavy", "braids", "pigtails", "undercut", "slick"]


## Für `Pedestrian.setup`: das Aussehen des Mitarbeiters in Raum `interior` des Ladens `shop_id`.
static func outfit(interior: String, shop_id: String, accent := Color(0.62, 0.14, 0.13)) -> Dictionary:
	return {"outfit": "clerk", "look": make(interior, shop_id, accent)}


static func _pick(rng: RandomNumberGenerator, list: Array) -> Variant:
	return list[rng.randi() % list.size()]


static func _color(v: Variant, accent: Color) -> Color:
	return accent if v is String else v as Color


## Schilder leuchten, Stoff nicht: Farbe des Ladens etwas dunkler und matter.
static func cloth_accent(c: Color) -> Color:
	return Color.from_hsv(c.h, minf(c.s, 0.72) * 0.90, clampf(c.v * 0.66, 0.16, 0.58))


static func make(interior: String, shop_id: String, accent := Color(0.62, 0.14, 0.13)) -> Dictionary:
	var spec: Dictionary = ROOMS.get(SAME.get(interior, interior), ROOMS["kiosk"])
	var acc := cloth_accent(accent)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("mitarbeiter|" + shop_id)
	var look := PersonLook.roll(int(rng.randi() & 0x7FFFFFFF), "civil").duplicate(true)
	look["outfit"] = "clerk"
	var female: bool = look["sex"] == "f"
	var cols: Dictionary = look["colors"]
	var clothes: Array = _pick(rng, spec["sets"])
	look["top"] = clothes[0]
	cols["top"] = _color(clothes[1], acc)
	cols["top2"] = _color(clothes[2], acc) if clothes[2] is String else (clothes[2] as Color)
	look["layer"] = clothes[3]
	if clothes[3] != "":
		cols["layer"] = _color(clothes[4], acc)
		cols["layer2"] = _color(clothes[5], acc)
	look["scarf"] = false
	look["bag"] = ""
	look["carry"] = ""
	# Hose und Schuhe: Arbeitskleidung statt Rock und kurzer Hose
	var smart: bool = spec.get("smart", false)
	look["bottom"] = "trousers" if smart else String(_pick(rng, ["jeans", "trousers", "jeans"]))
	look["shoes"] = "dress" if smart else "sneakers"
	var pants: Array = [Color(0.10, 0.11, 0.14), Color(0.16, 0.17, 0.19), Color(0.13, 0.16, 0.23)] if smart or spec.get("tidy", false) \
			else [DENIM, Color(0.10, 0.105, 0.12), Color(0.24, 0.25, 0.27), Color(0.22, 0.28, 0.38)]
	cols["bottom"] = _pick(rng, pants)
	cols["bottom2"] = (cols["bottom"] as Color).lightened(0.10)
	cols["shoes"] = Color(0.09, 0.07, 0.06) if smart else _pick(rng, [Color(0.10, 0.10, 0.11), Color(0.62, 0.61, 0.58), Color(0.30, 0.31, 0.33)])
	# Kopf
	var hat: String = _pick(rng, spec["hats"])
	look["hat"] = hat
	if hat != "":
		cols["hat"] = _color(_pick(rng, spec["hat_c"]), acc)
		cols["hat2"] = (cols["hat"] as Color).darkened(0.12)
		if String(look["hair"]) in BIG_HAIR:
			look["hair"] = "ponytail" if female else "short"
	if rng.randf() < float(spec.get("glasses", 0.0)) and look["glasses"] == "":
		look["glasses"] = _pick(rng, ["round", "square"])
	if String(look["glasses"]) in ["shades", "aviator"]:          # keine Sonnenbrille im Laden
		look["glasses"] = ""
	# Beiwerk
	var extras: Array[String] = []
	for e: String in spec["extras"]:
		if rng.randf() < float(spec["extras"][e]):
			extras.append(e)
	if "tie" in extras and (female or clothes[0] != "shirt"):
		extras.erase("tie")
	if interior == "bank" and String(look["layer"]) == "" and not "tie" in extras:          # ohne Krawatte dann im Blazer
		look["layer"] = "blazer"
		cols["layer"] = _color(spec["sets"][0][4], acc)
		cols["layer2"] = _color(spec["sets"][0][5], acc)
	look["extras"] = extras
	cols["acc2"] = LEATHER
	if "tie" in extras:
		cols["acc"] = _pick(rng, [Color(0.36, 0.08, 0.10), Color(0.12, 0.18, 0.34), Color(0.14, 0.25, 0.20), Color(0.28, 0.28, 0.31)])
	elif "tape" in extras:
		cols["acc"] = Color(0.82, 0.68, 0.16)
	elif "towel" in extras:
		cols["acc"] = _pick(rng, [Color(0.80, 0.79, 0.74), Color(0.55, 0.63, 0.70), Color(0.62, 0.30, 0.27), Color(0.70, 0.70, 0.62)])
	cols["tag"] = Color(0.91, 0.90, 0.87)
	cols["tag2"] = spec.get("stripe", acc)
	look["tag_name"] = String(_pick(rng, NAMES_F if female else NAMES_M))          # steht auf dem Schild, wenn das Kleidungsstück eines hat
	# Spuren der Arbeit
	var worn := rng.randf_range(0.65, 1.0)
	var stain: Color = spec["stain"]
	var dust: Color = spec["dust"]
	stain.a *= worn * WEAR
	dust.a *= worn * WEAR
	var ink := 0.0
	if rng.randf() < float(spec.get("ink", 0.0)) and float(look["wrinkle"]) < 0.6:
		ink = rng.randf_range(0.6, 1.0)
	look["work"] = {"stain_color": stain, "dust_color": dust, "stain_seed": rng.randf() * 9.0, "ink": ink}
	look["grime"] = 0.05 if spec.get("tidy", false) else rng.randf_range(0.10, 0.35)
	return look


# --- Namensschild ---------------------------------------------------------------------------------------------------------------

## Das Teil, an dem das Namensschild sitzt ("" = keines).
static func tag_part(look: Dictionary) -> String:
	if String(look.get("tag_name", "")) == "":
		return ""
	for n: String in PersonLook.part_list(look):
		if n.begins_with("layer_") and PersonModel.tag_of(n) != []:
			return n
	for n: String in PersonLook.part_list(look):
		if n.begins_with("top_") and PersonModel.tag_of(n) != []:
			return n
	return ""


## Schreibt den Vornamen auf das Schild (eine Schrift, nur aus der Nähe zu sehen). Gibt den Knoten zurück oder null.
static func add_name(model: Node3D, look: Dictionary) -> Label3D:
	var part := tag_part(look)
	if part == "":
		return null
	var tag := PersonModel.tag_of(part)
	var sk := model.find_child("Skeleton3D", true, false) as Skeleton3D
	var bone := sk.find_bone("DEF-spine.003")
	var n := Vector3(tag[3], tag[4], tag[5]).normalized()
	var x := Vector3.UP.cross(n).normalized()
	var at := Transform3D(Basis(x, n.cross(x).normalized(), n), Vector3(tag[0], tag[1], tag[2]) + n * 0.0012)
	var holder := BoneAttachment3D.new()
	holder.name = "Namensschild"
	holder.bone_name = "DEF-spine.003"
	sk.add_child(holder)
	var l := Label3D.new()
	l.text = look["tag_name"]
	l.font_size = 48
	l.outline_size = 0
	l.pixel_size = 0.00033 if l.text.length() < 7 else 0.00028
	l.modulate = Color(0.08, 0.09, 0.12)
	l.shaded = true
	l.double_sided = false
	l.visibility_range_end = 4.0
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l.transform = sk.get_bone_global_rest(bone).affine_inverse() * at
	holder.add_child(l)
	holder.set_meta(LeuteModell.COVERED, true)          # Auftrag 68: Die realistischen Leute tragen ihr eigenes Schild
	LeuteModell.cover(model)
	return l
