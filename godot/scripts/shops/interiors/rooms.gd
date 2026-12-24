class_name Rooms
extends RefCounted
## Die Innenräume je Art (Auftrag 54, nach Grundriss seit Auftrag 67, docs/laeden-innen.md). Jede Art hat eine Datei in kinds/ (Klasse Room<Art>) mit
## `build(root, title, rng, accent)`. Sie beschreibt über `RoomLayout` nur, was der Laden hat; wo es steht, folgt aus dem Grundriss des Hauses.
## Zurück kommt `RoomLayout.finish()`: {"w", "d", "h", "counter" (Kasse), "counter_yaw" (wohin die Theke zeigt), "clerk", "clerk_yaw", "stations", "spots"},
## alles lokal zur Raummitte. Der Zufall ist fest je Laden, die Nummer unter den Läden seiner Art (`RoomLayout.style`) wählt Farben und Aufteilung.
## Neuer Raum: Datei kinds/<name>.gd, Zeile in `ROOMS` und `_maker`, dazu Kleidung (`ClerkLook.ROOMS`), Handgriffe (`ClerkWork.ROOMS`), Größe (`KINDS` in
## tools/build_shop_rooms.py) und `"interior": "<name>"` an der Art in shop_kinds.json.

const ROOMS := [
	"imbiss", "nudel", "kiosk", "baeckerei", "kneipe", "supermarkt", "waschsalon", "cafe", "doener", "apotheke", "friseur", "spaeti",
	"elektro", "kleidung", "blumen", "buecher", "fahrrad", "optiker", "bank", "drogerie", "haushalt", "baeckerei_cafe", "restaurant",
	"bar", "club", "eis", "feinkost", "metzger", "wein", "tee", "shisha", "schmuck", "reisebuero", "kosmetik", "foto", "schuhe", "spielwaren",
	"hoerakustik", "schluesseldienst", "hotel", "kino", "pfandhaus", "post", "laden", "reformhaus", "sonnenstudio"]
const WARM := Color(1.0, 0.82, 0.58)
const COOL := Color(0.86, 0.93, 1.0)
const COSY := ["kneipe", "nudel", "baeckerei", "cafe", "imbiss", "doener", "friseur", "buecher", "blumen", "haushalt", "baeckerei_cafe", "restaurant", "bar", "feinkost", "wein", "tee", "shisha", "schmuck", "hotel", "kino", "kosmetik", "kleidung"]      # warmes Füllicht


static func has_room(interior: String) -> bool:
	return ROOMS.has(interior)


static func build(interior: String, root: Node3D, title: String, rng: RandomNumberGenerator, accent: Color) -> Dictionary:
	TillSpot.placed = []
	if not ROOMS.has(interior):
		return {}
	var maker := _maker(interior)
	if maker == null:
		push_error("Raumart fehlt: " + interior)
		maker = RoomLaden
	var got: Variant = maker.build(root, title, rng, accent)
	if not got is Dictionary or not (got as Dictionary).has("h"):      # der Bau ist abgebrochen: lieber ein einfacher Laden als eine tote Tür
		push_error("Raum nicht fertig: " + interior)
		for c in root.get_children():
			c.free()
		got = RoomLaden.build(root, title, rng, accent)
	var info: Dictionary = got
	info["till"] = TillSpot.find()                # Kasse und Platz fürs Geld (Überfall)
	TillSpot.placed = []
	# Füllicht mitten im Raum (Sonne und Mond sind drinnen aus, das Umgebungslicht ist nachts dunkel)
	var mid: Vector2 = info.get("middle", Vector2.ZERO)
	RoomKit.lamp(root, Vector3(mid.x, float(info["h"]) - 0.5, mid.y), WARM if interior in COSY else COOL, 1.0, maxf(float(info["w"]), float(info["d"])) * 1.4)
	return info


## Die Datei zur Art. Neue Räume auch hier eintragen.
static func _maker(interior: String) -> GDScript:
	match interior:
		"imbiss": return RoomImbiss
		"nudel": return RoomNudel
		"kiosk": return RoomKiosk
		"baeckerei": return RoomBaeckerei
		"kneipe": return RoomKneipe
		"supermarkt": return RoomSupermarkt
		"waschsalon": return RoomWaschsalon
		"cafe": return RoomCafe
		"doener": return RoomDoener
		"apotheke": return RoomApotheke
		"friseur": return RoomFriseur
		"spaeti": return RoomSpaeti
		"elektro": return RoomElektro
		"kleidung": return RoomKleidung
		"blumen": return RoomBlumen
		"buecher": return RoomBuecher
		"fahrrad": return RoomFahrrad
		"optiker": return RoomOptiker
		"bank": return RoomBank
		"drogerie": return RoomDrogerie
		"haushalt": return RoomHaushalt
		"baeckerei_cafe": return RoomBaeckereiCafe
		"restaurant": return RoomRestaurant
		"bar": return RoomBar
		"club": return RoomClub
		"eis": return RoomEis
		"feinkost": return RoomFeinkost
		"metzger": return RoomMetzger
		"wein": return RoomWein
		"tee": return RoomTee
		"shisha": return RoomShisha
		"schmuck": return RoomSchmuck
		"reisebuero": return RoomReisebuero
		"kosmetik": return RoomKosmetik
		"foto": return RoomFoto
		"schuhe": return RoomSchuhe
		"spielwaren": return RoomSpielwaren
		"hoerakustik": return RoomHoerakustik
		"schluesseldienst": return RoomSchluesseldienst
		"hotel": return RoomHotel
		"kino": return RoomKino
		"pfandhaus": return RoomPfandhaus
		"post": return RoomPost
		"laden": return RoomLaden
		"reformhaus": return RoomReformhaus
		"sonnenstudio": return RoomSonnenstudio
	return null
