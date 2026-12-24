class_name ThrowList
extends RefCounted
## Die vollständige Liste (Auftrag 69, docs/loses.md, „Was man werfen kann“): was man nehmen, tragen, nur schieben oder gar nicht bewegen kann,
## je Ding mit Masse, Klang, Bruch und Wirkung. Neues ist eine Zeile hier. `check_loses -- --nur=liste` wird rot, wenn etwas in der Welt fehlt.

## Kleine Dinge für eine Hand. `view`: "" = altes Bild (`Throwable`), "laden:<Modell>", "fund:<Modell>", "lose:<Modell>" (`LosesModels`).
## `shape`: ["rod", Radius, Höhe] · ["ball", Radius] · ["box", halbe Maße], `sound`: Klang beim Aufschlag, `breaks`: m/s, ab denen es bricht (0 = nie),
## `mess`: Zeile aus `MESS`, `leaves`: was danach liegt, `soft`: tut nicht weh, ärgert aber, `bounce`/`roll`: Sprungkraft und Rollwiderstand,
## `grip`: Griff aus `CarryBalance.GRIPS`, `food`: lockt Tauben.
const ITEMS := {
	"bottle": {"name": "Flasche", "the": "die Flasche", "mass": 0.4, "damage": 1.0, "glass": true, "view": "", "shape": ["rod", 0.034, 0.24], "sound": "glass_tap", "breaks": 4.5, "mess": "scherben", "bounce": 0.25, "roll": 0.1, "grip": "bottle"},
	"stone": {"name": "Stein", "the": "den Stein", "mass": 0.6, "damage": 1.3, "view": "", "shape": ["ball", 0.05], "sound": "stone", "breaks": 0.0, "bounce": 0.25, "roll": 1.5, "grip": "stone"},
	"can": {"name": "Dose", "the": "die Dose", "mass": 0.18, "damage": 0.4, "view": "", "shape": ["rod", 0.033, 0.12], "sound": "can_hit", "breaks": 0.0, "bounce": 0.3, "roll": 0.12, "grip": "can"},
	"brick": {"name": "Ziegel", "the": "den Ziegel", "mass": 1.4, "damage": 1.8, "view": "", "shape": ["box", Vector3(0.105, 0.0325, 0.05)], "sound": "stone", "breaks": 0.0, "bounce": 0.08, "roll": 1.5, "grip": "brick"},
	# --- Getränke
	"beer": {"name": "Volle Dose", "the": "die volle Dose", "mass": 0.36, "damage": 0.8, "view": "laden:dose_b", "shape": ["rod", 0.033, 0.12], "sound": "can_full", "breaks": 8.0, "mess": "bier", "leaves": "can", "bounce": 0.12, "roll": 0.2, "grip": "can"},
	"limo": {"name": "Limoflasche", "the": "die Limoflasche", "mass": 0.55, "damage": 1.1, "glass": true, "view": "laden:flasche_limo_a", "shape": ["rod", 0.031, 0.23], "sound": "glass_tap", "breaks": 4.5, "mess": "limo", "bounce": 0.2, "roll": 0.1, "grip": "bottle"},
	"milk": {"name": "Milch", "the": "die Milch", "mass": 1.03, "damage": 0.7, "view": "laden:tetra_milch", "shape": ["box", Vector3(0.045, 0.105, 0.03)], "sound": "soft", "breaks": 8.0, "mess": "milch", "bounce": 0.05, "roll": 1.5, "grip": "can"},
	"cup": {"name": "Kaffeebecher", "the": "den Kaffeebecher", "mass": 0.25, "damage": 0.15, "soft": true, "view": "fund:cup_stand", "shape": ["rod", 0.038, 0.12], "sound": "plastic", "breaks": 4.0, "mess": "kaffee", "leaves": "cup_empty", "bounce": 0.1, "roll": 0.5, "grip": "can"},
	"cup_empty": {"name": "Leerer Becher", "the": "den Becher", "mass": 0.02, "damage": 0.0, "soft": true, "view": "fund:cup_stand", "shape": ["rod", 0.038, 0.12], "sound": "plastic", "breaks": 0.0, "bounce": 0.2, "roll": 0.9, "grip": "can"},
	# --- Obst, Gemüse, Gebäck
	"egg": {"name": "Ei", "the": "das Ei", "mass": 0.06, "damage": 0.0, "soft": true, "view": "lose:ei", "shape": ["ball", 0.024], "sound": "stone", "breaks": 2.2, "mess": "ei", "bounce": 0.0, "roll": 0.8, "grip": "egg"},
	"tomato": {"name": "Tomate", "the": "die Tomate", "mass": 0.12, "damage": 0.0, "soft": true, "view": "laden:tomate", "shape": ["ball", 0.032], "sound": "soft", "breaks": 5.0, "mess": "tomate", "bounce": 0.12, "roll": 0.5, "grip": "stone"},
	"orange": {"name": "Orange", "the": "die Orange", "mass": 0.2, "damage": 0.35, "view": "laden:orange", "shape": ["ball", 0.037], "sound": "soft", "breaks": 11.0, "mess": "orange", "bounce": 0.32, "roll": 0.22, "grip": "stone"},
	"apple": {"name": "Apfel", "the": "den Apfel", "mass": 0.18, "damage": 0.45, "view": "laden:apfel", "shape": ["ball", 0.035], "sound": "wood", "breaks": 10.0, "mess": "apfel", "bounce": 0.25, "roll": 0.28, "grip": "stone", "food": true},
	"banana": {"name": "Banane", "the": "die Banane", "mass": 0.15, "damage": 0.1, "soft": true, "view": "laden:banane", "shape": ["box", Vector3(0.05, 0.022, 0.08)], "sound": "soft", "breaks": 9.0, "mess": "banane", "bounce": 0.05, "roll": 2.0, "grip": "can"},
	"onion": {"name": "Zwiebel", "the": "die Zwiebel", "mass": 0.12, "damage": 0.4, "view": "laden:zwiebel", "shape": ["ball", 0.034], "sound": "wood", "breaks": 0.0, "bounce": 0.3, "roll": 0.35, "grip": "stone"},
	"bread": {"name": "Brötchen", "the": "das Brötchen", "mass": 0.06, "damage": 0.0, "soft": true, "view": "laden:broetchen_a", "shape": ["ball", 0.036], "sound": "soft", "breaks": 6.0, "mess": "kruemel", "bounce": 0.12, "roll": 0.9, "grip": "stone", "food": true},
	"yogurt": {"name": "Joghurt", "the": "den Joghurt", "mass": 0.17, "damage": 0.1, "soft": true, "view": "laden:joghurt", "shape": ["rod", 0.034, 0.07], "sound": "plastic", "breaks": 5.5, "mess": "milch", "bounce": 0.05, "roll": 0.6, "grip": "can"},
	# --- was sonst herumsteht
	"pot": {"name": "Blumentopf", "the": "den Blumentopf", "mass": 0.9, "damage": 1.6, "view": "laden:topf_3", "shape": ["rod", 0.055, 0.12], "sound": "ceramic", "breaks": 3.5, "mess": "erde", "bounce": 0.05, "roll": 0.5, "grip": "pot"},
	"cup_ceramic": {"name": "Tasse", "the": "die Tasse", "mass": 0.3, "damage": 0.8, "view": "laden:tasse", "shape": ["rod", 0.042, 0.09], "sound": "ceramic", "breaks": 4.0, "mess": "porzellan", "bounce": 0.1, "roll": 0.5, "grip": "can"},
	"pickles": {"name": "Gurkenglas", "the": "das Gurkenglas", "mass": 0.7, "damage": 1.2, "glass": true, "view": "laden:glas_gurken", "shape": ["rod", 0.044, 0.13], "sound": "glass_tap", "breaks": 4.5, "mess": "gurken", "bounce": 0.1, "roll": 0.2, "grip": "pot"},
	"tin": {"name": "Konserve", "the": "die Konserve", "mass": 0.45, "damage": 1.1, "view": "laden:dose_konserve_a", "shape": ["rod", 0.04, 0.11], "sound": "metal", "breaks": 0.0, "bounce": 0.18, "roll": 0.1, "grip": "can"},
	"paint": {"name": "Farbdose", "the": "die Farbdose", "mass": 1.0, "damage": 0.9, "view": "lose:farbdose", "shape": ["rod", 0.05, 0.115], "sound": "metal", "breaks": 5.5, "mess": "farbe", "leaves": "paint_empty", "bounce": 0.08, "roll": 0.3, "grip": "pot"},
	"paint_empty": {"name": "Leere Farbdose", "the": "die leere Farbdose", "mass": 0.2, "damage": 0.5, "view": "lose:farbdose_leer", "shape": ["rod", 0.05, 0.115], "sound": "metal", "breaks": 0.0, "bounce": 0.25, "roll": 0.15, "grip": "pot"},
	"ball": {"name": "Fußball", "the": "den Fußball", "mass": 0.43, "damage": 0.35, "soft": true, "view": "lose:ball", "shape": ["ball", 0.11], "sound": "ball", "breaks": 0.0, "bounce": 0.68, "roll": 0.14, "grip": "ball"},
	"tennis": {"name": "Tennisball", "the": "den Tennisball", "mass": 0.058, "damage": 0.1, "soft": true, "view": "lose:tennisball", "shape": ["ball", 0.033], "sound": "ball", "breaks": 0.0, "bounce": 0.72, "roll": 0.25, "grip": "stone"},
	"paper": {"name": "Papierknäuel", "the": "das Papierknäuel", "mass": 0.03, "damage": 0.0, "soft": true, "view": "fund:news_ball", "shape": ["ball", 0.05], "sound": "paper", "breaks": 0.0, "bounce": 0.12, "roll": 1.6, "grip": "stone"},
	"plane": {"name": "Papierflieger", "the": "den Papierflieger", "mass": 0.02, "damage": 0.0, "soft": true, "view": "lose:flieger", "shape": ["box", Vector3(0.05, 0.02, 0.1)], "sound": "paper", "breaks": 0.0, "bounce": 0.0, "roll": 2.0, "grip": "plane", "glide": true},
	"cash": {"name": "Geldbündel", "the": "das Geldbündel", "mass": 0.09, "damage": 0.0, "soft": true, "view": "lose:geld", "shape": ["box", Vector3(0.066, 0.012, 0.036)], "sound": "paper_big", "breaks": 0.0, "bounce": 0.02, "roll": 2.0, "grip": "brick"},
}

## Was beim Bruch bleibt. `cell`: Felder in kleckse.png, `size` (m), `color`, `core`: Farbe des Kerns, `gloss`, `run`: läuft an Wänden (m),
## `sound` dazu, `bits`: Bröckchen in der Luft [Zahl, Farbe, Größe m], `drops`: Tropfen, `shards`: extra Scherben, `time` s bis zum Verschwinden.
const MESS := {
	"scherben": {"cell": [6], "size": 0.42, "color": Color(0.72, 0.86, 0.8, 0.55), "core": Color(0.95, 1, 0.98), "gloss": 0.95, "run": 0.0, "sound": "", "bits": [16, Color(0.72, 0.86, 0.8), 0.02], "drops": 0, "time": 300.0, "floor": true},
	"bier": {"cell": [4, 5], "size": 0.62, "color": Color(0.66, 0.46, 0.14, 0.42), "core": Color(0.97, 0.94, 0.84), "gloss": 0.9, "run": 0.35, "sound": "fizz", "bits": [0, Color.WHITE, 0.0], "drops": 26, "time": 90.0, "dries": true},
	"limo": {"cell": [4, 5], "size": 0.5, "color": Color(0.85, 0.42, 0.1, 0.42), "core": Color(0.95, 0.75, 0.45), "gloss": 0.9, "run": 0.3, "sound": "fizz", "bits": [14, Color(0.8, 0.9, 0.86), 0.02], "drops": 16, "time": 100.0, "dries": true, "shards": true},
	"milch": {"cell": [0, 1, 2, 3], "size": 0.62, "color": Color(0.93, 0.92, 0.87, 0.95), "core": Color(1, 1, 0.97), "gloss": 0.75, "run": 0.4, "sound": "splat", "bits": [0, Color.WHITE, 0.0], "drops": 20, "time": 160.0, "dries": true},
	"kaffee": {"cell": [0, 1, 2, 3], "size": 0.5, "color": Color(0.2, 0.11, 0.05, 0.72), "core": Color(0.3, 0.17, 0.08), "gloss": 0.85, "run": 0.35, "sound": "splat", "bits": [0, Color.WHITE, 0.0], "drops": 16, "time": 120.0, "dries": true},
	"ei": {"cell": [0, 1, 2, 3], "size": 0.3, "color": Color(0.93, 0.92, 0.82, 0.4), "core": Color(0.98, 0.62, 0.05), "gloss": 0.95, "run": 0.5, "sound": "egg", "bits": [9, Color(0.9, 0.78, 0.64), 0.012], "drops": 5, "time": 420.0},
	"tomate": {"cell": [0, 1, 2, 3], "size": 0.36, "color": Color(0.62, 0.07, 0.03, 0.88), "core": Color(0.85, 0.32, 0.08), "gloss": 0.85, "run": 0.3, "sound": "squash", "bits": [8, Color(0.7, 0.08, 0.04), 0.022], "drops": 9, "time": 300.0},
	"orange": {"cell": [0, 1, 2, 3], "size": 0.34, "color": Color(0.88, 0.45, 0.05, 0.6), "core": Color(0.98, 0.68, 0.2), "gloss": 0.85, "run": 0.25, "sound": "squash", "bits": [8, Color(0.95, 0.5, 0.08), 0.024], "drops": 12, "time": 240.0},
	"apfel": {"cell": [7], "size": 0.4, "color": Color(0.87, 0.83, 0.6, 1.0), "core": Color(0.6, 0.12, 0.08), "gloss": 0.4, "run": 0.0, "sound": "squash", "bits": [12, Color(0.9, 0.86, 0.62), 0.024], "drops": 3, "time": 240.0},
	"banane": {"cell": [0, 1, 2, 3], "size": 0.26, "color": Color(0.87, 0.77, 0.42, 0.95), "core": Color(0.94, 0.88, 0.62), "gloss": 0.5, "run": 0.1, "sound": "squash", "bits": [4, Color(0.9, 0.76, 0.2), 0.03], "drops": 0, "time": 300.0},
	"kruemel": {"cell": [7], "size": 0.38, "color": Color(0.72, 0.5, 0.26, 1.0), "core": Color(0.93, 0.84, 0.64), "gloss": 0.1, "run": 0.0, "sound": "soft", "bits": [10, Color(0.8, 0.6, 0.34), 0.016], "drops": 0, "time": 200.0, "floor": true},
	"erde": {"cell": [7], "size": 0.7, "color": Color(0.12, 0.08, 0.05, 1.0), "core": Color(0.62, 0.3, 0.18), "gloss": 0.1, "run": 0.0, "sound": "ceramic", "bits": [18, Color(0.6, 0.29, 0.17), 0.03], "drops": 0, "time": 400.0, "floor": true},
	"porzellan": {"cell": [6], "size": 0.4, "color": Color(0.92, 0.91, 0.87, 1.0), "core": Color(0.92, 0.91, 0.87), "gloss": 0.7, "run": 0.0, "sound": "ceramic", "bits": [12, Color(0.93, 0.92, 0.88), 0.022], "drops": 0, "time": 300.0, "floor": true},
	"gurken": {"cell": [4, 5], "size": 0.46, "color": Color(0.5, 0.52, 0.24, 0.45), "core": Color(0.35, 0.45, 0.14), "gloss": 0.9, "run": 0.25, "sound": "splat", "bits": [16, Color(0.36, 0.46, 0.15), 0.028], "drops": 10, "time": 240.0, "shards": true},
	"farbe": {"cell": [0, 1, 2, 3], "size": 1.25, "color": Color.WHITE, "core": Color.WHITE, "gloss": 0.8, "run": 0.9, "sound": "splat", "bits": [0, Color.WHITE, 0.0], "drops": 34, "time": 900.0},
}
const PAINTS: Array[Color] = [Color(0.82, 0.1, 0.08), Color(0.05, 0.3, 0.66), Color(0.95, 0.72, 0.06), Color(0.1, 0.45, 0.2), Color(0.93, 0.93, 0.9)]

## Alles andere auf der Straße. `do`: "tragen" (heben, schleppen, werfen) · "treten" (Fuß schießt es weg, E trägt es) · "schieben" (nur Autos und Stöße
## bewegen es) · "brechen" (fest, gibt aber einem Auto nach) · "fest". `sound`: Aufschlag, `spill`: was herausfällt [Ding, Zahl], `papers`: was fliegt.
const WORLD := {
	# Gegenstände der Physik (`PhysProps`)
	"bin240": {"do": "tragen", "sound": "plastic", "note": "schleppen, umstoßen"}, "chair": {"do": "tragen", "sound": "wood"}, "table": {"do": "tragen", "sound": "wood"},
	"veh_bike": {"do": "tragen", "sound": "metal"}, "planter": {"do": "tragen", "sound": "stone", "note": "schleppen"}, "planter2": {"do": "tragen", "sound": "stone", "note": "schleppen"},
	"cone": {"do": "tragen", "sound": "rubber"}, "aframe": {"do": "tragen", "sound": "wood"}, "crate": {"do": "tragen", "sound": "glass_tap", "spill": [["bottle", 3]]},
	"fruitcrate": {"do": "tragen", "sound": "wood", "spill": [["orange", 4], ["apple", 3]]},
	# Kleinleben (`FindsBodies.SPECS`)
	"sack": {"do": "tragen", "sound": "bag", "papers": ["serviette", "folie", "bon", "baecker"], "note": "reißt auf"}, "carton": {"do": "tragen", "sound": "card"}, "light": {"do": "treten", "sound": "card"},
	"container": {"do": "schieben", "sound": "metal"}, "bin": {"do": "tragen", "sound": "plastic"}, "barrier": {"do": "tragen", "sound": "plastic"}, "sofa": {"do": "schieben", "sound": "soft"},
	"mattress": {"do": "tragen", "sound": "soft"}, "shelf": {"do": "tragen", "sound": "wood"}, "cart": {"do": "tragen", "sound": "metal"}, "chairs": {"do": "tragen", "sound": "plastic"},
	"board": {"do": "tragen", "sound": "wood"}, "parasol": {"do": "tragen", "sound": "metal"},
	# fest im Boden, gibt nur einem Fahrzeug nach (`ObstaclesBalance.BREAK`)
	"litter": {"do": "brechen", "sound": "metal", "papers": ["bon", "serviette", "folie"]}, "litter_park": {"do": "brechen", "sound": "metal", "papers": ["bon", "serviette", "folie"]},
	"lantern": {"do": "brechen", "sound": "metal"}, "mailbox": {"do": "brechen", "sound": "metal", "papers": ["brief"]}, "sign_round": {"do": "brechen", "sound": "metal"},
	"sign_square": {"do": "brechen", "sound": "metal"}, "sign_triangle": {"do": "brechen", "sound": "metal"}, "bikestand": {"do": "fest", "sound": "metal"}, "bollard": {"do": "fest", "sound": "metal"},
	"ticket": {"do": "fest", "sound": "metal"}, "hydrant": {"do": "brechen", "sound": "metal"}, "bench": {"do": "fest", "sound": "wood"}, "bench_grid": {"do": "fest", "sound": "metal"}, "bench_grid_red": {"do": "fest", "sound": "metal"},
	"cabinet": {"do": "fest", "sound": "metal"}, "glasscont": {"do": "fest", "sound": "metal"}, "switchbox": {"do": "fest", "sound": "metal"},
	"planterbox": {"do": "fest", "sound": "wood"}, "column": {"do": "fest", "sound": "stone"}, "manhole": {"do": "fest", "sound": "metal"},
	"moped": {"do": "schieben", "sound": "metal"}, "bike": {"do": "schieben", "sound": "metal"}, "escooter": {"do": "schieben", "sound": "metal"},
	# vor den Läden und an den Häusern
	"sign_a": {"do": "fest", "sound": "metal"}, "sign_b": {"do": "fest", "sound": "metal"}, "sign_c": {"do": "fest", "sound": "metal"},
	"crates_fruit": {"do": "schieben", "sound": "wood", "note": "vor dem Laden, in der Nähe Körper"}, "crates_drinks": {"do": "schieben", "sound": "glass_tap", "note": "vor dem Laden, in der Nähe Körper"},
	"newspaper": {"do": "schieben", "sound": "paper_big", "note": "Zeitungsständer"}, "bistro": {"do": "schieben", "sound": "metal", "note": "Tisch und Stühle"},
	"trashbags": {"do": "tragen", "sound": "bag"}, "cartons": {"do": "tragen", "sound": "card"}, "poster_a": {"do": "fest", "sound": "paper_big", "note": "abreißen mit E"},
	"poster_b": {"do": "fest", "sound": "paper_big", "note": "abreißen mit E"}, "poster_c": {"do": "fest", "sound": "paper_big", "note": "abreißen mit E"}, "mat": {"do": "fest", "sound": "soft"},
	"cellar": {"do": "fest", "sound": "metal"}, "bell": {"do": "fest", "sound": "metal"}, "vent": {"do": "fest", "sound": "metal"}, "wallbox": {"do": "fest", "sound": "metal"},
	"number_a": {"do": "fest", "sound": "metal"}, "number_b": {"do": "fest", "sound": "metal"}, "number_c": {"do": "fest", "sound": "metal"},
	"clothes": {"do": "schieben", "sound": "metal"}, "socks": {"do": "schieben", "sound": "metal"}, "papers": {"do": "schieben", "sound": "metal", "papers": ["zeitung"]}, "flowers": {"do": "schieben", "sound": "wood"},
	"bargain": {"do": "schieben", "sound": "wood"}, "stack": {"do": "schieben", "sound": "card"}, "fruit": {"do": "schieben", "sound": "wood", "spill": [["apple", 5]]}, "crates": {"do": "schieben", "sound": "wood", "spill": [["orange", 5]]},
}

## Was vor welchen Läden herumsteht (Teil `lots`): Ladenart → [Ding, Zahl, Wahrscheinlichkeit]
const LOTS := {
	"kiosk": [["beer", 2, 0.9], ["can", 2, 0.8], ["cup", 1, 0.6]], "kneipe": [["bottle", 2, 0.8], ["beer", 1, 0.5]], "bar": [["bottle", 2, 0.7], ["beer", 1, 0.4]], "club": [["bottle", 3, 0.8], ["beer", 2, 0.7]],
	"supermarkt": [["egg", 6, 1.0], ["milk", 1, 0.7], ["tomato", 3, 0.9], ["yogurt", 2, 0.6], ["pickles", 1, 0.6], ["tin", 2, 0.7]], "feinkost": [["tomato", 2, 0.8], ["onion", 2, 0.7], ["pickles", 1, 0.7], ["egg", 3, 0.5]],
	"getraenke": [["limo", 2, 1.0], ["beer", 3, 1.0]], "baeckerei": [["bread", 3, 1.0], ["cup", 1, 0.7]], "cafe": [["cup", 2, 0.7], ["cup_ceramic", 1, 0.5]], "eis": [["cup_empty", 1, 0.6]],
	"blumen": [["pot", 3, 1.0]], "haushalt": [["paint", 2, 1.0], ["pot", 1, 0.5]], "sonderposten": [["paint", 2, 1.0], ["tennis", 2, 0.8], ["ball", 1, 1.0]], "spielwaren": [["ball", 1, 1.0], ["tennis", 2, 0.9]],
	"pizzeria": [["tomato", 2, 0.5], ["onion", 1, 0.5]], "doener": [["onion", 2, 0.7], ["tomato", 2, 0.6]], "imbiss": [["cup_empty", 1, 0.6], ["onion", 1, 0.4]], "restaurant": [["bottle", 1, 0.3], ["limo", 1, 0.2]], "reformhaus": [["apple", 3, 1.0], ["banana", 2, 0.8]],
	"laden": [["cup_empty", 1, 0.3], ["tin", 1, 0.25]], "nudel": [["egg", 3, 0.4]], "waschsalon": [["cup", 1, 0.6]], "fahrrad": [["tennis", 1, 0.8]], "metzger": [["onion", 1, 0.4]],
}


static func has(kind: String) -> bool:
	return ITEMS.has(kind)


static func item(kind: String) -> Dictionary:
	return ITEMS.get(kind, ITEMS["bottle"])


static func name_of(kind: String) -> String:
	return String((ITEMS.get(kind, {}) as Dictionary).get("name", "Ding"))


## Klang eines Gegenstands der Welt (`PropBody.kind`).
static func sound_of(kind: String) -> String:
	if WORLD.has(kind):
		return String(WORLD[kind]["sound"])
	return String(ITEMS[kind]["sound"]) if ITEMS.has(kind) else ""


## Klang des Untergrunds dazu: `surface` aus `ShotSurface.of`, leer = nur das Ding selbst.
static func echo(surface: String) -> String:
	return String({"metal": "metal", "glass": "glass_tap", "wood": "wood"}.get(surface, ""))


## Höhe der Mitte über dem Boden.
static func half_height(kind: String) -> float:
	var s: Array = item(kind)["shape"]
	return (s[1] as Vector3).y if s[0] == "box" else (float(s[2]) * 0.5 if s[0] == "rod" else float(s[1]))


## Formen für den Griff-Rechner (`CarryBalance.raw_shapes`); die vier alten Dinge haben eigene.
static func grip_shapes(kind: String) -> Array:
	if CarryBalance.SHAPES.has(kind):
		return CarryBalance.SHAPES[kind]
	var s: Array = item(kind)["shape"]
	var h := half_height(kind)
	match String(s[0]):
		"box":
			return [["box", Vector3(0, h, 0), s[1]]]
		"rod":
			return [["rod", Vector3.ZERO, Vector3(0, float(s[2]), 0), s[1], s[1]]]
	return [["rod", Vector3(0, h - 0.004, 0), Vector3(0, h + 0.004, 0), s[1], s[1]]]


static func grip(kind: String) -> Dictionary:
	return CarryBalance.GRIPS[kind if CarryBalance.GRIPS.has(kind) else String(item(kind)["grip"])]


static func held(kind: String) -> Dictionary:
	return CarryBalance.HELD[kind if CarryBalance.HELD.has(kind) else String(item(kind)["grip"])]
