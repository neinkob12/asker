class_name Rooms
extends RefCounted
## Die Innenräume je Art (Auftrag 54, Teil Läden): aus Quadern, Zylindern und Kugeln im Code gebaut, nur solange der Spieler drin ist.
## Jede Art hat eine Datei in kinds/ (Klasse Room<Art>) mit `build(root, title, rng, accent)`, die {"w", "d", "counter" (Kasse),
## "clerk" (Standort des Verkäufers), "clerk_yaw"} zurückgibt, alles lokal zur Raummitte. Der Zufall `rng` ist fest aus der
## Kennung des Ladens: Er wählt Farbwelt und Anordnung, damit zwei Läden einer Art nicht gleich aussehen.
## Neuer Raum: Datei kinds/<name>.gd, in `ROOMS` und in `_build` eintragen und `"interior": "<name>"` an der Art in shop_kinds.json.
## Der Verkäufer steht hinter der Theke (kleineres z) und schaut zur Tür (+Z): clerk_yaw = PI.
## Freihalten (prüft tools/check_shops.gd): der Erscheinungspunkt (0, 0.12, d/2 − 1.4), ein L-Weg von 1,2 m Breite bis vor die
## Theke und die Sichtlinie Auge → Brust des Verkäufers (nichts mit Kollision dazwischen; Überfall).

const ROOMS := ["imbiss", "nudel", "kiosk", "baeckerei", "kneipe", "supermarkt", "waschsalon", "cafe",
		"doener", "apotheke", "friseur", "spaeti", "elektro", "kleidung", "blumen", "buecher", "fahrrad", "optiker", "bank",
		"drogerie", "haushalt", "baeckerei_cafe"]
const WARM := Color(1.0, 0.82, 0.58)
const COOL := Color(0.86, 0.93, 1.0)


static func has_room(interior: String) -> bool:
	return ROOMS.has(interior)


static func build(interior: String, root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	RoomKit.gone = []
	TillSpot.placed = []
	var info := _build(interior, root, title, rng, accent)
	RoomKit.tidy(info)
	info["till"] = TillSpot.find()                # Kasse und Platz fürs Geld (Überfall)
	TillSpot.mirror(info["till"])
	TillSpot.placed = []
	# Füllicht in der Raummitte (Sonne und Mond sind drinnen aus, das Umgebungslicht ist nachts dunkel)
	if not info.is_empty():
		var fill := WARM if interior in ["kneipe", "nudel", "baeckerei", "cafe", "imbiss", "doener", "friseur", "buecher", "blumen", "haushalt", "baeckerei_cafe"] else COOL
		RoomKit.lamp(root, Vector3(0.0, ShopBalance.ROOM_HEIGHT - 0.5, 0.0), fill, 1.0, maxf(float(info["w"]), float(info["d"])) * 1.4)
	return info


static func _build(interior: String, root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	match interior:
		"imbiss":
			return RoomImbiss.build(root, title, rng, accent)
		"nudel":
			return RoomNudel.build(root, title, rng, accent)
		"kiosk":
			return RoomKiosk.build(root, title, rng, accent)
		"baeckerei":
			return RoomBaeckerei.build(root, title, rng, accent)
		"kneipe":
			return RoomKneipe.build(root, title, rng, accent)
		"supermarkt":
			return RoomSupermarkt.build(root, title, rng, accent)
		"waschsalon":
			return RoomWaschsalon.build(root, title, rng, accent)
		"cafe":
			return RoomCafe.build(root, title, rng, accent)
		"doener":
			return RoomDoener.build(root, title, rng, accent)
		"apotheke":
			return RoomApotheke.build(root, title, rng, accent)
		"friseur":
			return RoomFriseur.build(root, title, rng, accent)
		"spaeti":
			return RoomSpaeti.build(root, title, rng, accent)
		"elektro":
			return RoomElektro.build(root, title, rng, accent)
		"kleidung":
			return RoomKleidung.build(root, title, rng, accent)
		"blumen":
			return RoomBlumen.build(root, title, rng, accent)
		"buecher":
			return RoomBuecher.build(root, title, rng, accent)
		"fahrrad":
			return RoomFahrrad.build(root, title, rng, accent)
		"optiker":
			return RoomOptiker.build(root, title, rng, accent)
		"bank":
			return RoomBank.build(root, title, rng, accent)
		"drogerie":
			return RoomDrogerie.build(root, title, rng, accent)
		"haushalt":
			return RoomHaushalt.build(root, title, rng, accent)
		"baeckerei_cafe":
			return RoomBaeckereiCafe.build(root, title, rng, accent)
	return {}
