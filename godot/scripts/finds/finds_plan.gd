class_name FindsPlan
extends RefCounted
## Was wo liegt (Auftrag 56, Kleinleben). `cell(zelle, tag, wochentag)` würfelt fest aus Samen, Zelle und Tag eine Liste von Dingen
## und Funden. Dauerhaftes (Graffiti, Aufkleber, Kaugummi, Schmutzstreifen) hängt nur an der Zelle, Müll und Funde am Tag.
## Verteilt wird nach Anlass: Rinne, Hauskante, Tonne, Bank, Haltestelle, Kneipe, Kiosk, Imbiss, Abfuhrtag. Dreck-Nester (weiches
## Rauschen) sorgen dafür, dass es Ecken mit viel und Strecken mit wenig gibt. Rechnet ohne Szenenbaum, darf im Hintergrund laufen.

const B := preload("res://scripts/finds/finds_balance.gd")
const M := preload("res://scripts/finds/finds_models.gd")

const DRINK := ["bar", "kneipe", "club"]
const SNACK := ["imbiss", "doener", "pizzeria", "eis", "nudel"]
const CORNER := ["kiosk", "getraenke", "supermarkt"]
const DOGGY := ["cafe", "laden", "buch", "blumen", "metzger", "baeckerei", "optiker"]
const GUTTER_MIX := [["butts0", 9], ["butts1", 9], ["butts2", 5], ["d_leaves0", 9], ["d_leaves2", 7], ["d_leaves_up", 6], ["napkin_flat", 3], ["receipt", 4],
		["ticket", 3], ["cigpack", 3], ["cup_flat", 3], ["can0_flat", 2], ["can1_flat", 2], ["can3_flat", 2], ["can2_lie", 2], ["flyer0", 2], ["flyer1", 2],
		["foil", 2], ["d_crumbs", 3], ["cup_lie", 2], ["d_caps", 2], ["news_ball", 1], ["bag_white", 1], ["bottle_brown_lie", 1]]
const WALL_MIX := [["butts0", 8], ["butts1", 8], ["butts2", 6], ["napkin", 3], ["flyer0", 3], ["flyer1", 3], ["flyer2", 3], ["receipt", 3], ["news_ball", 2],
		["cup_stand", 3], ["cup_lie", 2], ["can0_lie", 2], ["can3_stand", 1], ["bag_white", 2], ["news_fold", 2], ["d_leaves1", 5], ["d_leaves_up", 4], ["cigpack", 2],
		["d_crumbs", 3], ["bottle_green_stand", 1], ["bag_stripe", 1], ["d_stain0", 3], ["pizza_shut", 1]]
## [Hauptstück, was darum herum liegt]
const NESTS := [
	["pizza_open", ["napkin", "napkin_flat", "d_crumbs", "d_crumbs", "cup_lie", "foil", "receipt", "d_stain0"]],
	["bottle_brown_stand", ["bottle_brown_lie", "d_caps", "d_caps", "butts2", "butts1", "can0_flat", "d_shards", "cigpack", "d_stain1"]],
	["news_open", ["flyer0", "flyer1", "flyer2", "receipt", "news_ball", "ticket", "flyer0", "napkin_flat"]],
	["tray", ["napkin", "foil", "d_crumbs", "cup_stand", "cup_flat", "napkin_flat", "d_stain0", "can3_lie"]],
	["", ["butts0", "butts1", "butts2", "butts2", "d_gum", "d_gum", "cigpack", "cup_flat", "d_stain1"]],
	["can0_lie", ["can1_flat", "can2_lie", "butts1", "bag_white", "d_caps", "receipt", "d_stain1", "butts0"]],
]
const PLAZA_MIX := ["d_gum", "d_gum", "d_gum", "d_stain0", "d_stain1", "butts0", "butts1", "napkin_flat", "receipt", "flyer1", "cup_flat", "d_leaves_up"]
const ODD := ["glove", "umbrella", "mask", "poo", "news_open", "bag_stripe", "glove", "lighter"]

var ground: FindsGround
var seed_base := 0
var anchors := {}                        # Zelle -> Array von [Art, Ort (Vector3), Richtung zur Straße (Vector3)]
var stats := {}
var dirty := {}                         # 12-m-Fach -> Array von Vector2: Stellen, an denen loser Müll glaubwürdig ist


func setup(g: FindsGround, world_seed: int) -> void:
	ground = g
	seed_base = world_seed
	_collect_anchors()


static func mix(a: int, b: int, c: int, d: int) -> int:
	var h := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791) ^ (d * 50331653)
	h = (h ^ (h >> 13)) * 1274126177
	return (h ^ (h >> 16)) & 0x7fffffff


func _rng(c: Vector2i, day: int, salt: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = mix(c.x + 4096, c.y + 4096, day + 11, seed_base + salt)
	return r


func _add_anchor(kind: String, p: Vector3, dir: Vector3) -> void:
	var g := ground.ground(p.x, p.z)
	if float(g[0]) < -1.0:
		return
	p.y = g[0]
	var c := FindsGround.cell_of(p)
	if not anchors.has(c):
		anchors[c] = []
	anchors[c].append([kind, p, dir])
	var shop := kind.trim_prefix("shop:")
	if kind in ["stop", "glasscont"] or shop in DRINK or shop in SNACK or shop in CORNER:
		var k := FindsGround.key(Vector2(p.x, p.z), 12.0)
		if not dirty.has(k):
			dirty[k] = []
		dirty[k].append(Vector2(p.x, p.z))


## Auftrag 65: Wie glaubwürdig ist loser Müll hier? 1 vor Büdchen, Imbiss, Kneipe, Haltestelle und Glascontainer, weiter weg fast nichts.
func dirt(x: float, z: float) -> float:
	var at := Vector2(x, z)
	var k := FindsGround.key(at, 12.0)
	var best := B.DIRT_FAR * B.DIRT_FAR
	for i in range(k.x - 1, k.x + 2):
		for j in range(k.y - 1, k.y + 2):
			for q: Vector2 in dirty.get(Vector2i(i, j), []):
				best = minf(best, q.distance_squared_to(at))
	return lerpf(1.0, B.DIRT_BASE, smoothstep(B.DIRT_NEAR, B.DIRT_FAR, sqrt(best)))


func _collect_anchors() -> void:
	for p in ground.placement.get("props", []):
		var model := String(p["model"])
		if model.begins_with("bench"):
			model = "bench"                    # auch die Parkbänke (Auftrag 67)
		elif model == "litter_park":
			model = "litter"
		if model in ["litter", "bench", "lantern", "cabinet", "glasscont", "bikestand", "bin240", "manhole"]:
			var a := float(p["yaw"]) + PI * 0.5
			_add_anchor(model, Vector3(float(p["x"]), 0, -float(p["y"])), Vector3(sin(a), 0, cos(a)))
	var f := FileAccess.open("res://data/shops.json", FileAccess.READ)
	if f != null:
		var parsed: Variant = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			for s in parsed.get("shops", []):
				if s.has("door") and s.has("facing"):
					var n := Vector3(float(s["facing"][0]), 0, -float(s["facing"][1]))
					var at := Vector3(float(s["door"][0]), 0, -float(s["door"][1]))
					var g := ground.ground(at.x + n.x * 0.5, at.z + n.z * 0.5)
					if float(g[0]) > -1.0:
						_add_anchor("shop:" + String(s["kind"]), at + n * 0.05, n)
	# Haltestellen: Mitte jedes Bahnsteigs in Schritten, dazu die Bushaltestellen aus den Fahrspuren
	for pl in (ground.placement.get("stops", {}) as Dictionary).get("platforms", []):
		var poly := FindsGround._poly(pl)
		var lo := poly[0]
		var hi := poly[0]
		for q in poly:
			lo = lo.min(q)
			hi = hi.max(q)
		var n := 0
		for i in range(0, poly.size(), 5):
			var mid := poly[i]
			var c := (lo + hi) * 0.5
			var q := mid + (c - mid).normalized() * 0.4
			if Geometry2D.is_point_in_polygon(q, poly) and n < 14:
				_add_anchor("stop", Vector3(q.x, 0, q.y), Vector3.ZERO)
				n += 1
	var by_id := {}
	for l in ground.lanes.get("lanes", []):
		by_id[int(l["id"])] = l["pts"]
	for b in ground.lanes.get("buses", []):
		for d in b.get("stops", []):
			_bus_stop(by_id, b.get("lanes", []), float(d))


## Bushaltestelle: Weg entlang der Spuren bis zur Haltelinie, dann rechts auf den Gehweg.
func _bus_stop(by_id: Dictionary, route: Array, dist: float) -> void:
	for id in route:
		var pts: Array = by_id.get(int(id), [])
		for i in range(0, pts.size() - 3, 2):
			var a := Vector2(float(pts[i]), float(pts[i + 1]))
			var b := Vector2(float(pts[i + 2]), float(pts[i + 3]))
			var ln := a.distance_to(b)
			if dist > ln:
				dist -= ln
				continue
			var d := (b - a) / maxf(ln, 0.01)
			var right := Vector2(-d.y, d.x)
			for o in [2.0, 2.6, 3.2, 3.8, 4.4, 5.0, 5.6]:
				var q: Vector2 = a + d * dist + right * o
				if ground.ground(q.x, q.y)[1] in ["sidewalk", "plaza"]:
					q += right * 0.9
					for k in 3:
						_add_anchor("stop", Vector3(q.x - d.x * k * 3.0, 0, q.y - d.y * k * 3.0), Vector3.ZERO)
					return
			return


## Weiches Rauschen 0 … 1 (Dreck-Nester).
func _noise(x: float, z: float, salt: int) -> float:
	var fx := x / B.NOISE
	var fz := z / B.NOISE
	var ix := floori(fx)
	var iz := floori(fz)
	var tx := smoothstep(0.0, 1.0, fx - ix)
	var tz := smoothstep(0.0, 1.0, fz - iz)
	var v := func(a: int, b: int) -> float: return float(mix(a + 900, b + 900, salt, seed_base) & 0xffff) / 65535.0
	return lerpf(lerpf(v.call(ix, iz), v.call(ix + 1, iz), tx), lerpf(v.call(ix, iz + 1), v.call(ix + 1, iz + 1), tx), tz)


static func _pick(r: RandomNumberGenerator, table: Array) -> String:
	var sum := 0.0
	for e in table:
		sum += float(e[1])
	var v := r.randf() * sum
	for e in table:
		v -= float(e[1])
		if v <= 0.0:
			return e[0]
	return table[0][0]


## 0 = kein Abfuhrtag, 1 = Vortag, 2 = Abfuhrtag; der Bezirk hat einen festen Wochentag (Montag bis Freitag).
func collection(p: Vector3, weekday: int) -> int:
	var due := collection_day(p)
	var wd := posmod(weekday, 7)
	return 2 if wd == due else (1 if posmod(wd + 1, 7) == due else 0)


func collection_day(p: Vector3) -> int:
	return mix(floori(p.x / B.PICKUP_ZONE) + 64, floori(p.z / B.PICKUP_ZONE) + 64, 5, seed_base) % 5


# ---------------------------------------------------------------------------------------------------- Setzen

## Arbeitsstand einer Zelle: Listen und was dort schon liegt.
class Sheet:
	var items: Array = []                # [Name, Transform3D, Deckkraft/Ton]
	var loot: Array = []                 # {kind, cent, pos, yaw, model}
	var used := {}                       # wie `FindsGround.taken`


func _free(s: Sheet, x: float, z: float, r: float, big: bool) -> bool:
	if ground.is_taken(x, z, r) or FindsGround._hits(s.used, x, z, r) or ground.closed(x, z):
		return false
	if ground.track_near(x, z, B.TRACK_CLEAR + r):
		return false
	return not ground.door_near(x, z, (B.DOOR_CLEAR_BIG if big else B.DOOR_CLEAR) + r)


## Legt ein Ding auf den Boden, wenn dort Platz ist: Höhe aus dem Boden, nicht im Gleis, nicht vor einer Tür, nicht im Haus,
## nicht auf einer Kante (Große prüfen ihre Ecken). `road` erlaubt die Fahrbahn (nur Rinne und Parkstreifen).
func put(s: Sheet, key: String, x: float, z: float, yaw: float, r := 0.06, road := false, strength := 1.0, scale := 1.0) -> bool:
	if not M.parts.has(key):
		return false
	var layer := M.layer_of(key)
	var big := layer == M.LAYER_BIG
	if layer == M.LAYER_SMALL:
		scale *= B.SMALL_SCALE
	if layer != M.LAYER_DECAL:
		if not _free(s, x, z, r, big):
			return false
	elif ground.track_near(x, z, B.TRACK_CLEAR) or ground.closed(x, z):
		return false
	var g := ground.ground(x, z)
	var kind: String = g[1]
	if float(g[0]) < -1.0 or kind in FindsGround.SPECIAL or kind == "":
		return false
	if not road and kind in ["asphalt", "gutter", "marking", "curb"]:
		return false
	var box: AABB = M.parts[key]["aabb"]
	var bs := Basis(Vector3.UP, yaw)
	# Ecken: überall gleich hoch, sonst schwebt eine Seite oder sie steckt im Bordstein
	var ex := box.size.x * 0.5 * scale * (0.86 if layer == M.LAYER_DECAL else 0.8)
	var ez := box.size.z * 0.5 * scale * (0.86 if layer == M.LAYER_DECAL else 0.8)
	var top := float(g[0])
	ex = maxf(ex, 0.045)
	ez = maxf(ez, 0.045)
	var mid := bs * (Vector3(box.get_center().x, 0, box.get_center().z) * scale)
	for c in [Vector3.ZERO, Vector3(ex, 0, ez), Vector3(-ex, 0, ez), Vector3(ex, 0, -ez), Vector3(-ex, 0, -ez)]:
		var q: Vector3 = bs * c + mid
		var h := ground.ground(x + q.x, z + q.z)
		if absf(float(h[0]) - float(g[0])) > (0.022 if big else 0.012) or String(h[1]) in FindsGround.SPECIAL:
			return false
		top = maxf(top, float(h[0]))
		if big and ground.inside(x + q.x, z + q.z):
			return false
	var lift := 0.004
	if layer == M.LAYER_DECAL:
		lift = 0.008 + 0.0012 * (s.items.size() % 5)
	s.items.append([key, Transform3D(bs.scaled(Vector3.ONE * scale), Vector3(x, top + lift, z)), strength])
	if layer != M.LAYER_DECAL:
		_use(s, x, z, r)
	if big and key != "bikewreck" and key != "umbrella":
		var sc := maxf(box.size.x, box.size.z) * scale
		s.items.append(["d_shadow", Transform3D(bs.scaled(Vector3(box.size.x + 0.22, 1, box.size.z + 0.22) * scale), Vector3(x, top + 0.007, z) + bs * Vector3(box.get_center().x, 0, box.get_center().z) * scale), clampf(sc, 0.5, 0.85)])
	return true


func _use(s: Sheet, x: float, z: float, r: float) -> void:
	var k := FindsGround.key(Vector2(x, z), 2.0)
	if not s.used.has(k):
		s.used[k] = []
	s.used[k].append(Vector3(x, z, r))


## Liegendes Kleinzeug um eine Stelle streuen: nah viel, außen wenig.
func scatter(s: Sheet, r: RandomNumberGenerator, at: Vector3, keys: Array, n: int, near: float, far: float, dir := Vector3.ZERO) -> void:
	for i in n:
		if r.randf() > B.CROWD:
			continue
		var a := r.randf() * TAU
		var d := lerpf(near, far, pow(r.randf(), 1.7))
		var o := Vector3(cos(a), 0, sin(a)) * d
		if dir != Vector3.ZERO and o.dot(dir) < 0.0:
			o -= dir * 2.0 * o.dot(dir)
		put(s, keys[r.randi() % keys.size()], at.x + o.x, at.z + o.z, r.randf() * TAU, 0.05)


# ---------------------------------------------------------------------------------------------------- Zelle

func cell(c: Vector2i, day: int, weekday: int) -> Dictionary:
	var s := Sheet.new()
	_furniture(s, _rng(c, -7, 3), c)
	_permanent(s, c)
	_walls_art(s, c)
	var r := _rng(c, day, 101)
	_parked(s, _rng(c, floori(day / 3.0), 55), c)
	_bins(s, r, c, weekday, day)
	_bulky(s, r, c)
	_around_big(s, r)
	_nests(s, r, c)
	for a in anchors.get(c, []):
		_at_anchor(s, r, a)
	_gutter(s, r, c, day)
	_wall_foot(s, r, c, day)
	_lawn(s, r, c)
	_loot(s, _rng(c, day, 707), c)
	return {"items": s.items, "loot": s.loot}


## Bleibt über die Tage: Schmutzstreifen, Kaugummi, Flecken, Kreide, Gullydeckel-Kleinzeug, Aufkleber, Fahrradleiche.
func _permanent(s: Sheet, c: Vector2i) -> void:
	var r := _rng(c, -7, 1)
	for q in ground.curbs.get(c, []):
		var p: Vector3 = q[0]
		var n: Vector3 = q[1]
		var yaw := atan2(n.x, n.z)
		if r.randf() < 0.16:
			put(s, "d_smear", p.x + n.x * 0.22, p.z + n.z * 0.22, yaw + (PI if r.randf() < 0.5 else 0.0), 0.0, true, r.randf_range(0.35, 0.8))
		if r.randf() < 0.05:
			var d := r.randf_range(0.5, 1.8)
			put(s, ["d_stain0", "d_stain1", "d_gum"][r.randi() % 3], p.x - n.x * d, p.z - n.z * d, r.randf() * TAU, 0.0, false, r.randf_range(0.3, 0.6))
		if r.randf() < 0.012:
			put(s, "d_valve", p.x - n.x * 0.5, p.z - n.z * 0.5, yaw, 0.0, false, 0.95)
	for w in ground.walls.get(c, []):
		if r.randf() < 0.15:
			var p: Vector3 = w[0]
			var n: Vector3 = w[1]
			put(s, "d_wallsmear", p.x + n.x * 0.33, p.z + n.z * 0.33, atan2(n.x, n.z), 0.0, false, r.randf_range(0.35, 0.75))
	for a in anchors.get(c, []):
		var p: Vector3 = a[1]
		var kind: String = a[0]
		if kind == "lantern":
			_stickers(s, r, p)
		elif kind == "cabinet":
			_dress_box(s, r, p, a[2], 0.25)
		elif kind == "litter" and r.randf() < 0.6:          # Veranstaltungszettel am Papierkorb
			var dir: Vector3 = a[2]
			s.items.append(["w_poster%d" % (r.randi() % 8), Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z)).scaled(Vector3.ONE * 0.5), p + dir * 0.238 + Vector3(0, 0.62, 0)), 1.0])
		elif kind in ["stop", "bench", "bikestand"] or kind.begins_with("shop:"):
			var dir: Vector3 = a[2]
			for k in (3 if kind == "stop" else 1):
				if r.randf() < 0.55:
					put(s, "d_gum", p.x + dir.x * 1.0 + r.randf_range(-1.2, 1.2), p.z + dir.z * 1.0 + r.randf_range(-1.2, 1.2), r.randf() * TAU, 0.0, false, r.randf_range(0.5, 0.8))
			if kind == "bikestand" and r.randf() < 0.16:
				put(s, "bikewreck", p.x + dir.x * 0.32, p.z + dir.z * 0.32, atan2(dir.x, dir.z), 0.0)
	if r.randf() < B.CHALK:
		var list: Array = ground.walls.get(c, [])
		for k in 6:
			if list.is_empty():
				break
			var w: Array = list[r.randi() % list.size()]
			var n: Vector3 = w[1]
			var p: Vector3 = w[0] + n * r.randf_range(1.2, 1.7)
			var hop := r.randf() < 0.45
			if put(s, "d_chalk_hop" if hop else ["d_chalk_sun", "d_chalk_cat"][r.randi() % 2], p.x, p.z, atan2(n.x, n.z), 0.0, false, 0.85):
				var side := Vector3(n.z, 0, -n.x)
				if not hop:
					put(s, ["d_chalk_sun", "d_chalk_cat"][r.randi() % 2], p.x + side.x * 1.4, p.z + side.z * 1.4, atan2(n.x, n.z) + 0.3, 0.0, false, 0.8)
				break


## Längliches quer oder längs hinstellen: prüft den ganzen Platz, nicht nur die Mitte. `half` ist die halbe Länge entlang x.
func put_long(s: Sheet, key: String, x: float, z: float, yaw: float, half: float, r: float) -> bool:
	var a := Basis(Vector3.UP, yaw).x
	var n := maxi(1, ceili(half / maxf(r, 0.1)))
	for k in range(-n, n + 1):
		if not _free(s, x + a.x * half * k / n, z + a.z * half * k / n, r, false):
			return false
	if not put(s, key, x, z, yaw, r * 0.5):
		return false
	for k in range(-n, n + 1):
		_use(s, x + a.x * half * k / n, z + a.z * half * k / n, r)
	return true


## Reicht der Gehweg vom Bordstein aus so tief ins Land?
func _deep(p: Vector3, n: Vector3, depth: float) -> bool:
	for d in [depth * 0.5, depth]:
		var g := ground.ground(p.x - n.x * d, p.z - n.z * d)
		if not (g[1] in ["sidewalk", "plaza"]) or ground.inside(p.x - n.x * d, p.z - n.z * d):
			return false
	return true


## Steht das ganze Jahr da (nach Fotos vom Platz): Müllcontainer in Reihe, Schaltkästen, Kreidetafeln, Klappstühle und Schirme vor der Kneipe.
func _furniture(s: Sheet, r: RandomNumberGenerator, c: Vector2i) -> void:
	for a in anchors.get(c, []):
		var kind: String = a[0]
		if not kind.begins_with("shop:"):
			continue
		var shop := kind.substr(5)
		var p: Vector3 = a[1]
		var dir: Vector3 = a[2]
		var side := Vector3(dir.z, 0, -dir.x)
		var yaw := atan2(dir.x, dir.z)
		var hand := 1.0 if r.randf() < 0.5 else -1.0
		if shop in DRINK:
			for o in [1.6, -1.6, 2.2, -2.2, 2.9, -2.9, 3.7, -3.7]:      # die erste freie Stelle an der Wand
				var q: Vector3 = p + side * hand * o + dir * 0.06
				if put_long(s, "chairs_red", q.x + dir.x * 0.001, q.z, yaw, 0.12, 0.24):
					break
			for k in 2:
				var q := p + side * hand * (1.6 + k * 2.6) + dir * 2.1
				put(s, "parasol_shut", q.x, q.z, r.randf() * TAU, 0.3)
		if (shop in DRINK and r.randf() < 0.85) or (shop in ["cafe", "restaurant", "baeckerei", "imbiss"] and r.randf() < 0.4):
			var q := p - side * hand * r.randf_range(1.4, 1.9) + dir * r.randf_range(0.8, 1.3)
			put(s, "chalkboard", q.x, q.z, yaw + r.randf_range(-0.3, 0.3) + (PI * 0.5 if r.randf() < 0.5 else 0.0), 0.32)
	for w in ground.walls.get(c, []):
		if r.randf() < B.SWITCHBOX and ground.wall_free(w[2], float(w[3]) - 0.6, float(w[3]) + 0.6, true):
			var n: Vector3 = w[1]
			var p: Vector3 = w[0] + n * 0.3
			var yaw := atan2(n.x, n.z)
			if put_long(s, "switchbox", p.x, p.z, yaw, 0.5, 0.22):
				_dress_box(s, r, w[0] + n * 0.3, n, 0.168)
	var last := Vector3(1e6, 0, 0)
	for q in ground.curbs.get(c, []):
		var roll := r.randf()
		var p: Vector3 = q[0]
		var n: Vector3 = q[1]
		if q[2] or roll > B.CONTAINERS + B.BARRIERS or p.distance_to(last) < 14.0:
			continue
		var side := Vector3(n.z, 0, -n.x)
		if roll < B.CONTAINERS and _deep(p, n, 2.4):
			var lid: String = ["container_blue", "container_blue", "container_black", "container_green"][r.randi() % 4]
			var cnt := r.randi_range(1, 3)
			var full := r.randi() % (cnt + 1)                 # einer der Reihe quillt über (oder keiner)
			for k in cnt:
				var at := p - n * 0.8 + side * (k * 1.5 - (cnt - 1) * 0.75)
				# Öffnung zum Gehweg, wie sie am Rand stehen
				if put_long(s, (("container_full%d" % (r.randi() % 2)) if k == full else (lid if k < 2 else "container_black")), at.x, at.z, atan2(-n.x, -n.z) + r.randf_range(-0.05, 0.05), 0.35, 0.42):
					last = p
					if r.randf() < 0.35:
						s.items.append(["w_sticker%d" % (r.randi() % 16), Transform3D(Basis(Vector3.UP, atan2(-n.x, -n.z)).scaled(Vector3.ONE * 2.0), at - n * 0.515 + side * 0.42 + Vector3(0, 0.9, 0)), 1.0])
		elif roll >= B.CONTAINERS and _deep(p, n, 1.6):
			for k in r.randi_range(1, 2):
				var at := p - n * 0.45 + side * k * 2.2
				if put_long(s, "barrier", at.x, at.z, atan2(n.x, n.z), 1.0, 0.24):
					last = p


## Aufkleber, Plakat und Kürzel auf einem Schaltkasten.
func _dress_box(s: Sheet, r: RandomNumberGenerator, p: Vector3, n: Vector3, off: float) -> void:
	var side := Vector3(n.z, 0, -n.x)
	var b := Basis(Vector3.UP, atan2(n.x, n.z))
	if r.randf() < 0.55:
		s.items.append(["w_poster%d" % (r.randi() % 8), Transform3D(b * Basis(Vector3.BACK, r.randf_range(-0.06, 0.06)), p + n * (off + 0.006) + side * r.randf_range(-0.14, 0.14) + Vector3(0, 0.62, 0)), 1.0])
	else:
		s.items.append(["w_tag%d" % (4 + r.randi() % 4), Transform3D(b.scaled(Vector3.ONE * 0.68), p + n * (off + 0.006) + Vector3(0, 0.6, 0)), 0.95])
	for k in r.randi_range(2, 7):
		s.items.append(["w_sticker%d" % (r.randi() % 16), Transform3D(b * Basis(Vector3.BACK, r.randf_range(-0.3, 0.3)), p + n * (off + 0.022) + side * r.randf_range(-0.4, 0.4) + Vector3(0, r.randf_range(0.3, 1.12), 0)), 1.0])


## Abgestellt für ein paar Tage: Knäuel von Rädern an Laternen und am Bordstein, Reihen von Leihrädern, Leihroller (mancher liegt), Motorroller.
func _parked(s: Sheet, r: RandomNumberGenerator, c: Vector2i) -> void:
	for a in anchors.get(c, []):
		if a[0] == "lantern" and r.randf() < B.BIKES_LANTERN:
			var p: Vector3 = a[1]
			var best: Array = []
			for q in ground.curbs.get(c, []):
				if (q[0] as Vector3).distance_squared_to(p) < 6.0:
					best = q
					break
			if not best.is_empty():
				_bikes(s, r, best[0], best[1], r.randi_range(2, 5))
	var racks := _rng(c, -11, 5)
	var last := Vector3.INF
	for a in anchors.get(c, []):
		if a[0] == "bikestand" and racks.randf() < B.BIKES_RACK and (a[1] as Vector3).distance_to(last) > B.BIKES_RACK_GAP:       # wie das Wrack am Bügel, nur heil: dicht daneben, längs dazu
			var p: Vector3 = a[1]
			var dir: Vector3 = a[2]
			var x := p.x + dir.x * 0.3
			var z := p.z + dir.z * 0.3
			# ohne `put`: Der Platz am Bügel gilt sonst als belegt (vom Bügel selbst)
			last = p
			s.items.append([_bike_name(racks), Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z) + (PI if racks.randf() < 0.5 else 0.0)), Vector3(x, ground.height(x, z), z)), 1.0])
			_use(s, x, z, 0.5)
	for q in ground.curbs.get(c, []):
		var p: Vector3 = q[0]
		var n: Vector3 = q[1]
		var roll := r.randf()
		if q[2]:
			continue
		if roll < B.BIKES_CURB:
			_bikes(s, r, p, n, r.randi_range(2, 6))
		elif roll < B.BIKES_CURB + B.RENTAL:
			if _deep(p, n, 2.6):
				var side := Vector3(n.z, 0, -n.x)
				var lean := r.randf_range(-0.35, 0.35)
				for k in r.randi_range(3, 7):
					var at := p - n * 1.0 + side * k * 0.62
					put_long(s, "bike_rent", at.x, at.z, atan2(-n.z, n.x) + lean + r.randf_range(-0.05, 0.05), 0.8, 0.26)
		elif roll < B.BIKES_CURB + B.RENTAL + B.SCOOTERS:
			var at := p - n * r.randf_range(0.35, 0.6)
			if r.randf() < 0.33:
				_lying(s, r, at + -n * 0.3)
			else:
				put_long(s, "escooter", at.x, at.z, atan2(-n.z, n.x) + (PI * 0.5 if r.randf() < 0.7 else r.randf_range(-0.5, 0.5)), 0.5, 0.18)
		elif roll < B.BIKES_CURB + B.RENTAL + B.SCOOTERS + B.MOPEDS and _deep(p, n, 1.9):
			var at := p - n * 0.95
			put_long(s, "moped", at.x, at.z, atan2(-n.z, n.x) + r.randf_range(-0.5, 0.5), 0.85, 0.32)
	for w in ground.walls.get(c, []):
		if r.randf() < B.BIKES_WALL and ground.wall_free(w[2], float(w[3]) - 0.9, float(w[3]) + 0.9, true):
			var n: Vector3 = w[1]
			var p: Vector3 = w[0] + n * 0.36
			put_long(s, _bike_name(r), p.x, p.z, atan2(n.x, n.z) + (PI if r.randf() < 0.5 else 0.0), 0.8, 0.26)


static func _bike_name(r: RandomNumberGenerator) -> String:
	return ["bike_black", "bike_black", "bike_blue", "bike_green", "bike_ochre"][r.randi() % 5]


## Dicht an dicht, jedes ein wenig anders gedreht, quer zum Bordstein.
func _bikes(s: Sheet, r: RandomNumberGenerator, p: Vector3, n: Vector3, cnt: int) -> void:
	if not _deep(p, n, 2.5):
		for k in 2:                                    # schmaler Gehweg: längs am Bordstein
			var at := p - n * 0.42 + Vector3(n.z, 0, -n.x) * k * 1.9
			put_long(s, _bike_name(r), at.x, at.z, atan2(n.x, n.z) + r.randf_range(-0.08, 0.08), 0.8, 0.22)
		return
	var side := Vector3(n.z, 0, -n.x)
	var lean := r.randf_range(-0.5, 0.5)
	for k in cnt:
		var at := p - n * r.randf_range(0.95, 1.12) + side * ((k - (cnt - 1) * 0.5) * 0.52 + r.randf_range(-0.05, 0.05))
		put_long(s, _bike_name(r) if r.randf() < 0.86 else "bike_rent", at.x, at.z, atan2(-n.z, n.x) + lean + r.randf_range(-0.14, 0.14) + (PI if r.randf() < 0.3 else 0.0), 0.8, 0.21)


## Umgefallener Leihroller: auf der Seite, Lenker am Boden.
func _lying(s: Sheet, r: RandomNumberGenerator, at: Vector3) -> void:
	if not _free(s, at.x, at.z, 0.45, false):
		return
	var g := ground.ground(at.x, at.z)
	var yaw := r.randf() * TAU
	var b := Basis(Vector3.UP, yaw)
	for q in [Vector3(0.5, 0, 0), Vector3(-0.5, 0, 0), Vector3(0.3, 0, 1.0), Vector3(-0.3, 0, 1.0)]:
		var e: Vector3 = at + b * q
		var h := ground.ground(e.x, e.z)
		if absf(float(h[0]) - float(g[0])) > 0.02 or not (h[1] in ["sidewalk", "plaza"]) or ground.inside(e.x, e.z) or ground.door_near(e.x, e.z, B.DOOR_CLEAR):
			return
	# um die Längsachse gekippt: Trittbrett hochkant, das Lenkerende liegt auf
	s.items.append(["escooter", Transform3D(b * Basis(Vector3.RIGHT, 1.36), Vector3(at.x, float(g[0]) + 0.09, at.z)), 1.0])
	for q in [0.0, 0.45, 0.9]:
		var e := at + b * Vector3(0.2, 0, q)
		_use(s, e.x, e.z, 0.35)


func _stickers(s: Sheet, r: RandomNumberGenerator, p: Vector3) -> void:
	if r.randf() < 0.3:
		return
	for i in r.randi_range(1, 5):
		var a := r.randf() * TAU
		var y := r.randf_range(1.05, 1.36) if r.randf() < 0.6 else r.randf_range(1.45, 1.95)
		var rad := lerpf(0.0765, 0.0905, (y - 1.02) / 0.367) if y < 1.387 else 0.0885
		var n := Vector3(sin(a), 0, cos(a))
		s.items.append(["w_sticker%d" % (r.randi() % 16), Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.BACK, r.randf_range(-0.25, 0.25)), p + n * (rad + 0.004) + Vector3(0, y, 0)), 1.0])


## Graffiti und Plakate auf freien Wandstücken.
func _walls_art(s: Sheet, c: Vector2i) -> void:
	var r := _rng(c, -7, 2)
	var last := {}
	for w in ground.walls.get(c, []):
		var roll := r.randf()
		var id: int = w[2]
		var along: float = w[3]
		var p: Vector3 = w[0]
		var n: Vector3 = w[1]
		if last.has(id) and absf(float(last[id]) - along) < 3.2:
			continue
		var yaw := atan2(n.x, n.z)
		var side := Vector3(n.z, 0, -n.x)
		if roll < B.TAGS:
			var large := r.randf() < 0.3
			var half := 1.0 if large else 0.65
			var key := "w_tag%d" % (r.randi() % 4 if large else 4 + r.randi() % 4)
			if ground.wall_free(id, along - half, along + half):
				s.items.append([key, Transform3D(Basis(Vector3.UP, yaw), p + n * 0.016 + Vector3(0, r.randf_range(1.15, 1.35) if large else r.randf_range(1.1, 1.7), 0)), r.randf_range(0.8, 1.0)])
				last[id] = along
		elif roll < B.TAGS + B.POSTERS:
			var cnt := r.randi_range(1, 4)
			var first := r.randi() % 8
			while cnt > 0 and not ground.wall_free(id, along - 0.34 * cnt, along + 0.34 * cnt):
				cnt -= 1
			for k in cnt:
				var o := (k - (cnt - 1) * 0.5) * 0.64
				s.items.append(["w_poster%d" % (first if cnt > 2 and r.randf() < 0.6 else (first + k) % 8), Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, r.randf_range(-0.03, 0.03)),
						p + n * (0.016 + 0.002 * (k % 2)) + side * o + Vector3(0, 1.45 + r.randf_range(-0.04, 0.04), 0)), 1.0])
			if cnt > 0:
				last[id] = along
				put(s, "flyer%d" % (r.randi() % 3), p.x + n.x * 0.3, p.z + n.z * 0.3, r.randf() * TAU)


## Müllabfuhr (Auftrag 65): Tonnen mit Säcken darin statt Sackhaufen. Am Vorabend und am Tag selbst stehen sie einzeln oder zu zweit am Bordstein,
## sonst nur ein paar am Hauseingang. Welche Tonne dran ist (Restmüll, Gelb, Papier), wechselt mit der Woche.
func _bins(s: Sheet, r: RandomNumberGenerator, c: Vector2i, weekday: int, day: int) -> void:
	var last := Vector3(1e6, 0, 0)
	for q in ground.curbs.get(c, []):
		var roll := r.randf()
		var p: Vector3 = q[0]
		var state := collection(p, weekday)
		if roll > B.BINS_CURB[state] or q[2] or p.distance_to(last) < B.BINS_GAP:
			continue
		var n: Vector3 = q[1]
		if not _deep(p, n, 1.7):
			continue
		var side := Vector3(n.z, 0, -n.x)
		var sort := (floori((day + 70) / 7.0) + collection_day(p)) % 3
		var cnt := r.randi_range(1, 2)
		var end := side * (cnt * 0.36 + 0.12) * (1.0 if r.randf() < 0.5 else -1.0)
		for k in cnt:
			var at := p - n * r.randf_range(0.44, 0.52) + side * (k - (cnt - 1) * 0.5) * 0.72
			var key := ("bin_full%d" if r.randf() < 0.75 else "bin_shut%d") % sort
			if put_long(s, key, at.x, at.z, atan2(-n.x, -n.z) + r.randf_range(-0.14, 0.14), 0.3, 0.3):
				last = p
		if last == p and sort < 2 and r.randf() < B.SACKS_BESIDE:
			var at := p - n * 0.42 + end
			put(s, (["sack_yellow0", "sack_yellow1"] if sort == 1 else ["sack_black0", "sack_black1", "sack_blue"])[r.randi() % (2 if sort == 1 else 3)],
					at.x, at.z, r.randf() * TAU, 0.17, false, 1.0, r.randf_range(0.86, 1.05))
	for w in ground.walls.get(c, []):
		if r.randf() < B.BINS_WALL and ground.wall_free(w[2], float(w[3]) - 0.6, float(w[3]) + 0.6, true):
			var n: Vector3 = w[1]
			var p: Vector3 = w[0] + n * 0.5
			put_long(s, ("bin_full%d" if r.randf() < 0.35 else "bin_shut%d") % (r.randi() % 3), p.x, p.z, atan2(n.x, n.z) + r.randf_range(-0.08, 0.08), 0.3, 0.3)


## Sperrmüll an der Hauswand: Sofa oder Matratze, Stuhl, alter Fernseher, dazu die Kiste „Zu verschenken“.
func _bulky(s: Sheet, r: RandomNumberGenerator, c: Vector2i) -> void:
	var done := 0
	for w in ground.walls.get(c, []):
		var roll := r.randf()
		var p: Vector3 = w[0]
		var n: Vector3 = w[1]
		var side := Vector3(n.z, 0, -n.x)
		var yaw := atan2(n.x, n.z)
		if roll < B.BULKY and done < 1:
			var main_piece: String = ["sofa", "mattress", "shelf", "sofa"][r.randi() % 4]
			var at := p + n * 0.09
			if ground.wall_free(w[2], float(w[3]) - 1.0, float(w[3]) + 1.0, true) and put(s, main_piece, at.x, at.z, yaw, 0.35):
				done += 1
				for d in [0.0, 0.8, -0.8]:
					_use(s, p.x + n.x * 0.45 + side.x * d, p.z + n.z * 0.45 + side.z * d, 0.45)
				var o := 1.45
				for k in r.randi_range(0, 2):
					var piece: String = ["chair_broken", "old_tv", "carton_open", "carton", "sack_blue", "free_box"][r.randi() % 6]
					var q := p + n * 0.42 + side * o * (1.0 if k % 2 == 0 else -1.0)
					put(s, piece, q.x, q.z, yaw + r.randf_range(-0.5, 0.5), 0.3)
					if k % 2 == 1:
						o += 0.75
		elif roll < B.BULKY * 2.2:
			var q := p + n * 0.3
			if put(s, "free_box", q.x, q.z, yaw + r.randf_range(-0.2, 0.2), 0.28) and r.randf() < 0.4:
				put(s, "news_fold", q.x + side.x * 0.5, q.z + side.z * 0.5, yaw + 0.5)
		elif roll < B.BULKY * 3.4:
			var q := p + n * r.randf_range(0.35, 1.2)
			put(s, ODD[r.randi() % ODD.size()], q.x, q.z, r.randf() * TAU)


func _at_anchor(s: Sheet, r: RandomNumberGenerator, a: Array) -> void:
	var kind: String = a[0]
	var p: Vector3 = a[1]
	var dir: Vector3 = a[2]
	var side := Vector3(dir.z, 0, -dir.x)
	match kind:
		"litter":
			# übervoll: Pizzakarton angelehnt daneben, Becher, Tüte, Krümel
			if r.randf() < 0.12:
				var o := side * (0.52 if r.randf() < 0.5 else -0.52)
				put(s, "sack_small", p.x + o.x, p.z + o.z, r.randf() * TAU, 0.16)
			if r.randf() < 0.07:
				var o := side * 0.6 + dir * r.randf_range(-0.2, 0.3)
				put(s, ["pizza_shut", "pizza_open"][r.randi() % 2], p.x + o.x, p.z + o.z, r.randf() * TAU, 0.2)
			scatter(s, r, p, ["cup_stand", "cup_lie", "cup_flat", "napkin", "napkin_flat", "foil", "receipt", "butts1", "butts0", "tray", "d_crumbs", "can1_flat"], r.randi_range(1, 4), 0.42, 1.0)
			if r.randf() < 0.4:
				put(s, "d_stain0", p.x + dir.x * 0.3, p.z + dir.z * 0.3, r.randf() * TAU, 0.0, false, 0.7)
		"bench":
			scatter(s, r, p + dir * 0.45, ["butts0", "butts1", "butts2", "d_caps", "d_crumbs", "napkin"], r.randi_range(1, 4), 0.1, 0.9)
			if r.randf() < 0.2:
				scatter(s, r, p, ["cup_stand", "can0_stand", "bottle_brown_lie", "news_fold", "pizza_shut", "tray", "can3_lie", "bag_white"], r.randi_range(1, 2), 0.7, 1.3)
		"stop":
			scatter(s, r, p, ["butts0", "butts1", "butts2", "ticket", "ticket", "receipt", "cup_flat", "cup_lie", "napkin_flat", "flyer0", "news_fold"], r.randi_range(1, 4), 0.1, 1.5)
		"glasscont":
			scatter(s, r, p, ["bottle_brown_stand", "bottle_green_stand", "bottle_brown_lie", "carton", "sack_small", "d_shards", "d_shards", "d_caps", "crate_empty", "bag_stripe"], r.randi_range(5, 10), 1.0, 1.9)
		"bin240":
			scatter(s, r, p, ["sack_black0", "sack_small", "carton_flat", "napkin", "d_stain1"], r.randi_range(1, 3), 0.65, 1.1)
		"bikestand":
			scatter(s, r, p, ["butts0", "d_leaves_up", "receipt", "flyer1"], 1, 0.3, 1.0)
	if not kind.begins_with("shop:"):
		return
	var shop := kind.substr(5)
	var beside := func(lo: float, hi: float, out: float) -> Vector3:
		return p + side * r.randf_range(lo, hi) * (1.0 if r.randf() < 0.5 else -1.0) + dir * out
	if shop in DRINK:
		# Kölsch am Eingang: Stangen an der Wand, Kranz, Kronkorken, Kippen
		for i in r.randi_range(2, 5):
			var q: Vector3 = beside.call(0.95, 2.6, r.randf_range(0.14, 0.24))
			put(s, ["glass_stand", "glass_stand", "bottle_brown_stand", "glass_lie"][r.randi() % 4], q.x, q.z, r.randf() * TAU, 0.05)
		if r.randf() < 0.4:
			var q: Vector3 = beside.call(1.2, 2.4, 0.32)
			put(s, "kranz", q.x, q.z, r.randf() * TAU, 0.2)
		if r.randf() < 0.35:
			var q: Vector3 = beside.call(1.8, 3.0, 0.28)
			put(s, "crate_empty", q.x, q.z, atan2(dir.x, dir.z) + r.randf_range(-0.2, 0.2), 0.26)
		scatter(s, r, p + dir * 1.0, ["butts0", "butts1", "butts2", "butts2", "d_caps", "d_caps", "d_stain1"], r.randi_range(5, 9), 0.3, 2.4, dir)
		if r.randf() < 0.18:
			scatter(s, r, p + dir * 1.2, ["d_shards"], 1, 0.3, 1.6, dir)
		if r.randf() < 0.22:                                      # Reste vom letzten Zug
			for i in 3:
				put(s, "d_confetti", p.x + dir.x * (0.9 + i * 0.5) + side.x * r.randf_range(-1.2, 1.2), p.z + dir.z * (0.9 + i * 0.5) + side.z * r.randf_range(-1.2, 1.2), r.randf() * TAU, 0.0, false, 0.95)
	elif shop in SNACK:
		scatter(s, r, p + dir * 1.0, ["foil", "tray", "napkin", "napkin_flat", "d_crumbs", "cup_flat", "napkin", "d_stain0"], r.randi_range(3, 7), 0.4, 2.2, dir)
		if shop == "pizzeria" or r.randf() < 0.2:
			var q: Vector3 = beside.call(1.2, 2.2, 0.35)
			put(s, ["pizza_open", "pizza_shut"][r.randi() % 2], q.x, q.z, r.randf() * TAU, 0.2)
	elif shop in CORNER:
		scatter(s, r, p + dir * 0.9, ["receipt", "receipt", "d_caps", "cigpack", "butts1", "foil", "can1_flat", "d_gum"], r.randi_range(3, 7), 0.4, 2.0, dir)
		var q: Vector3 = beside.call(1.3, 2.6, 0.3)
		put(s, "crate_empty" if shop != "supermarkt" else "carton_flat", q.x, q.z, atan2(dir.x, dir.z) + r.randf_range(-0.2, 0.2), 0.26)
		if shop == "supermarkt" or r.randf() < 0.12:
			q = beside.call(2.4, 4.0, r.randf_range(0.6, 1.0))
			put(s, "cart", q.x, q.z, atan2(dir.x, dir.z) + r.randf_range(0.6, 2.4), 0.45)
	elif shop in DOGGY and r.randf() < 0.3:
		var q: Vector3 = beside.call(0.95, 1.4, 0.24)
		put(s, "dogbowl", q.x, q.z, 0.0, 0.14)
	if r.randf() < 0.13:
		var q: Vector3 = beside.call(1.5, 2.8, 0.32)
		put(s, ["carton", "carton_open", "carton_flat"][r.randi() % 3], q.x, q.z, atan2(dir.x, dir.z) + r.randf_range(-0.3, 0.3), 0.3)


## Neben Containern und Säcken fällt immer etwas daneben.
func _around_big(s: Sheet, r: RandomNumberGenerator) -> void:
	for i in s.items.size():
		var key: String = s.items[i][0]
		var p: Vector3 = (s.items[i][1] as Transform3D).origin
		if key.begins_with("container_"):
			if r.randf() < 0.25:
				put(s, ["sack_black0", "sack_blue", "carton", "carton_flat"][r.randi() % 4], p.x + r.randf_range(-1.3, 1.3), p.z + r.randf_range(-1.3, 1.3), r.randf() * TAU, 0.24)
			scatter(s, r, p, ["napkin", "cup_flat", "receipt", "d_stain1", "d_stain0", "can1_flat", "foil", "d_crumbs"], r.randi_range(1, 4), 0.8, 1.5)


## Nester: jemand saß hier, aß hier, feierte hier. Nah an Wand oder Bordstein, dicht in der Mitte, dünn am Rand.
func _nests(s: Sheet, r: RandomNumberGenerator, c: Vector2i) -> void:
	var walls: Array = ground.walls.get(c, [])
	var curbs: Array = ground.curbs.get(c, [])
	for i in roundi((walls.size() + curbs.size()) * B.NESTS + r.randf()):
		var from_wall := r.randf() < 0.6 and not walls.is_empty()
		if not from_wall and curbs.is_empty():
			continue
		var q: Array = walls[r.randi() % walls.size()] if from_wall else curbs[r.randi() % curbs.size()]
		var n: Vector3 = q[1] if from_wall else -(q[1] as Vector3)
		var p: Vector3 = q[0] + n * r.randf_range(0.35, 1.0)
		if r.randf() > dirt(p.x, p.z):
			continue
		var kind: Array = NESTS[r.randi() % NESTS.size()]
		var yaw := r.randf() * TAU
		if kind[0] != "":
			put(s, kind[0], p.x, p.z, yaw, 0.18)
		scatter(s, r, p, kind[1], r.randi_range(4, 9), 0.12, 1.3, n)
	# Breite Plätze ohne Kante: Kaugummi, Flecken, ein Zettel hier und da
	for i in B.PLAZA_BITS:
		var x := (c.x + r.randf()) * B.CELL
		var z := (c.y + r.randf()) * B.CELL
		if _noise(x, z, 77) > 0.38:
			put(s, PLAZA_MIX[r.randi() % PLAZA_MIX.size()], x, z, r.randf() * TAU, 0.05, false, r.randf_range(0.5, 0.9))


## Rinne: Laub unter Bäumen, Kippen, Becher; in Nestern dicht, dazwischen sauber.
func _gutter(s: Sheet, r: RandomNumberGenerator, c: Vector2i, day: int) -> void:
	for q in ground.curbs.get(c, []):
		var p: Vector3 = q[0]
		var n: Vector3 = q[1]
		var v := _noise(p.x, p.z, day % 5 + 20)
		var here := dirt(p.x, p.z)
		var tree := ground.tree_near(p.x, p.z)
		if tree and r.randf() < 0.4:
			var o := r.randf_range(0.18, 0.26)
			put(s, ["d_leaves0", "d_leaves1", "d_leaves2"][r.randi() % 3], p.x + n.x * o, p.z + n.z * o, r.randf() * TAU, 0.0, true, r.randf_range(0.8, 1.0), 0.5)
			if r.randf() < 0.4:
				put(s, "d_leaves_up", p.x - n.x * r.randf_range(0.5, 1.6), p.z - n.z * r.randf_range(0.5, 1.6), r.randf() * TAU, 0.0, false, 0.95)
		for k in 4:
			if r.randf() > B.GUTTER * here * (0.12 + 0.88 * smoothstep(0.34, 0.8, v)) * (1.0 if k == 0 else 0.6):
				continue
			var o := r.randf_range(0.07, 0.36)
			var along := r.randf_range(-0.45, 0.45)
			var key := _pick(r, GUTTER_MIX)
			var x := p.x + n.x * o + n.z * along
			var z := p.z + n.z * o - n.x * along
			put(s, key, x, z, r.randf() * TAU, 0.05, true, 0.95, 0.5 if key.begins_with("d_leaves") else 1.0)
		if r.randf() < 0.16 * here * smoothstep(0.35, 0.8, v):              # was es auf den Gehweg geschafft hat
			var o := r.randf_range(0.3, 1.4)
			put(s, _pick(r, GUTTER_MIX), p.x - n.x * o, p.z - n.z * o, r.randf() * TAU, 0.05, false, 0.9)


## Hauskante: der Wind schiebt Loses an die Wand. In Ecken weniger als sonst: Dort lag es früher als Teppich.
func _wall_foot(s: Sheet, r: RandomNumberGenerator, c: Vector2i, day: int) -> void:
	for w in ground.walls.get(c, []):
		var p: Vector3 = w[0]
		var n: Vector3 = w[1]
		var v := _noise(p.x, p.z, day % 5 + 40)
		var e: Array = ground.edges[w[2]]
		var corner: bool = float(w[3]) < 1.2 or float(w[3]) > float(e[2]) - 1.2
		var dens := B.WALL * (0.08 + 0.92 * smoothstep(0.36, 0.82, v)) * (0.6 if corner else 1.0) * dirt(p.x, p.z)
		for k in 3:
			if r.randf() > dens:
				continue
			var o := 0.12 + 0.35 * pow(r.randf(), 2.0)
			var along := r.randf_range(-0.45, 0.45)
			var key := _pick(r, WALL_MIX)
			if key.begins_with("d_"):
				o += 0.3
			elif key == "pizza_shut" or key.begins_with("bag") or key.begins_with("news"):
				o += 0.16
			put(s, key, p.x + n.x * o + n.z * along, p.z + n.z * o - n.x * along, r.randf() * TAU, 0.06, false, 0.85)


## Parks: Laub, einzelne Flaschen und Becher auf dem Rasen, nahe Bänken mehr (das erledigt `_at_anchor`).
func _lawn(s: Sheet, r: RandomNumberGenerator, c: Vector2i) -> void:
	for i in 60:
		var x := (c.x + r.randf()) * B.CELL
		var z := (c.y + r.randf()) * B.CELL
		var g := ground.ground(x, z)
		if g[1] != "lawn" or absf(x) > ground.bounds or absf(z) > ground.bounds:
			continue
		var roll := r.randf()
		if ground.tree_near(x, z):
			if roll < 0.6:
				put(s, "d_leaves_up", x, z, r.randf() * TAU, 0.0, false, 0.9)
		elif roll < B.LAWN * 2.5 and ground.near_curb(x, z, 3):
			put(s, ["cup_lie", "bottle_brown_lie", "can2_lie", "napkin", "pizza_open", "bag_white", "news_open", "butts1"][r.randi() % 8], x, z, r.randf() * TAU, 0.1)


# ---------------------------------------------------------------------------------------------------- Funde

func _loot(s: Sheet, r: RandomNumberGenerator, c: Vector2i) -> void:
	for q in ground.curbs.get(c, []):
		if r.randf() < B.COIN_CURB:
			var p: Vector3 = q[0]
			var n: Vector3 = q[1]
			var o := r.randf_range(0.12, 0.34) if r.randf() < 0.5 else -r.randf_range(0.3, 1.2)
			_coin(s, r, p.x + n.x * o, p.z + n.z * o)
	for a in anchors.get(c, []):
		var kind: String = a[0]
		var p: Vector3 = a[1]
		var dir: Vector3 = a[2]
		var shop := kind.substr(5) if kind.begins_with("shop:") else ""
		var good := kind in ["stop", "bench"] or shop in DRINK or shop in CORNER or shop in SNACK
		if not good and kind != "litter":
			continue
		var near := func(lo: float, hi: float) -> Vector3:
			var ang := r.randf() * TAU
			var o := Vector3(cos(ang), 0, sin(ang)) * r.randf_range(lo, hi)
			if shop != "" and o.dot(dir) < 0.15:
				o += dir * (0.3 - o.dot(dir))
			return p + o
		if good:
			var weight := 0.55 if kind == "stop" else 1.0
			if r.randf() < B.COIN_ANCHOR * weight:
				var q: Vector3 = near.call(0.4, 1.7)
				_coin(s, r, q.x, q.z)
			if r.randf() < B.NOTE_ANCHOR * weight:
				var q: Vector3 = near.call(0.5, 1.9)
				var pick := _pick_note(r)
				_drop(s, "note", pick[0], pick[1], q.x, q.z, r.randf() * TAU)
			if r.randf() < B.STUB_ANCHOR * weight:
				var q: Vector3 = near.call(0.5, 1.5)
				_drop(s, "stub", "stub", 0, q.x, q.z, r.randf() * TAU)
			if r.randf() < B.LIGHTER_ANCHOR * weight:
				var q: Vector3 = near.call(0.4, 1.4)
				_drop(s, "lighter", "lighter", 0, q.x, q.z, r.randf() * TAU)
			if r.randf() < B.WALLET_ANCHOR * weight:
				var q: Vector3 = near.call(0.4, 1.2)
				_drop(s, "wallet", "wallet", r.randi_range(B.WALLET_CASH[0], B.WALLET_CASH[1]), q.x, q.z, r.randf() * TAU)
		var chance := B.PFAND_BIN if kind == "litter" else (B.PFAND_BENCH if kind == "bench" else (B.PFAND_BAR if shop in DRINK or shop in CORNER else 0.0))
		if r.randf() < chance:
			var keys := B.PFAND_CENT.keys()
			for k in r.randi_range(1, 2):
				var q: Vector3 = near.call(0.42, 0.8) if shop == "" else p + Vector3(dir.z, 0, -dir.x) * r.randf_range(0.95, 2.4) * (1.0 if r.randf() < 0.5 else -1.0) + dir * 0.2
				var key: String = keys[r.randi() % keys.size()]
				_drop(s, "pfand", key, B.PFAND_CENT[key], q.x, q.z, r.randf() * TAU)


func _coin(s: Sheet, r: RandomNumberGenerator, x: float, z: float) -> void:
	var roll := r.randf()
	var key := "coin_ct" if roll < 0.34 else ("coin_gold" if roll < 0.78 else "coin_eur")
	var vals: Array = B.COIN_VALUES[key]
	_drop(s, "coin", key, vals[r.randi() % vals.size()], x, z, r.randf() * TAU)


func _pick_note(r: RandomNumberGenerator) -> Array:
	var v := r.randf()
	for e in B.NOTE_WEIGHTS:
		v -= float(e[2])
		if v <= 0.0:
			return e
	return B.NOTE_WEIGHTS[0]


## Fund ablegen: nur auf festem Boden, nie im Gleis, im Haus oder auf der Fahrbahn (die Rinne zählt nicht als Fahrbahn).
func _drop(s: Sheet, kind: String, model: String, cent: int, x: float, z: float, yaw: float) -> void:
	var g := ground.ground(x, z)
	if float(g[0]) < -1.0 or String(g[1]) in ["asphalt", "marking", "curb", "", "trackbed", "rail", "groove"]:
		return
	if ground.is_taken(x, z, 0.02) or FindsGround._hits(s.used, x, z, 0.04) or ground.closed(x, z) or ground.track_near(x, z, B.TRACK_CLEAR):
		return
	_use(s, x, z, 0.05)
	s.loot.append({"kind": kind, "model": model, "cent": cent, "pos": Vector3(x, float(g[0]) + 0.004, z), "yaw": yaw})
