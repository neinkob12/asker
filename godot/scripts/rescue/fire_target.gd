extends RefCounted
## Ein Feuer aus Sicht der Feuerwehr: ein Knoten der Gruppe `fires` (`Blaze`, Schnittstelle in `docs/autobrand.md`) oder, wo es den nicht gibt, ein
## brennendes Fahrzeug nach alter Art (`burning`, `_extinguish`). Für das zweite zählt diese Klasse das Löschmittel selbst mit.

const FLAMES := 60.0                       # Löschpunkte bis die Flammen aus sind (Größe 1), wie bei `Blaze`
const OLD_BLAST := 9.0                     # m: Gefahr um ein brennendes Auto ohne `Blaze`
const COLD := 100.0                        # und bis es kalt ist

var node: Node3D                           # `Blaze` oder Fahrzeug
var blaze := false
var got := 0.0


static func of(target: Node3D) -> RefCounted:
	var f := new()
	f.node = target
	f.blaze = target.is_in_group("fires")
	if not f.blaze:
		for n in target.get_tree().get_nodes_in_group("fires"):
			if n.get("owner_node") == target and String(n.get("state")) != "out":
				f.node = n
				f.blaze = true
	return f


func valid() -> bool:
	return is_instance_valid(node) and node.is_inside_tree()


func size() -> float:
	return float(node.get("size")) if blaze and valid() else 1.0


func is_out() -> bool:
	if not valid():
		return true
	return String(node.get("state")) == "out" if blaze else got >= COLD


func flames() -> bool:
	if not valid():
		return false
	return String(node.get("state")) == "burning" if blaze else got < FLAMES


func aim() -> Vector3:
	if blaze and node.has_method("aim_point"):
		return node.call("aim_point")
	return node.global_position + Vector3(0, 0.7, 0)


func radius() -> float:
	var r: Variant = node.get("radius") if blaze else null
	return float(r) if r != null else 1.6


## So weit muss man wegbleiben, solange noch etwas hochgehen kann
func keep_off() -> float:
	if valid() and not blaze and node.get("has_exploded") == false and node.get("burning") == true:
		return OLD_BLAST                          # Auto nach alter Art: Der Knall kommt immer
	if not valid() or not blaze or not node.has_method("explodes_in") or not node.has_method("danger_distance"):
		return 0.0
	return float(node.call("danger_distance")) if is_finite(float(node.call("explodes_in"))) else 0.0


## Trifft der Knall, der noch kommt, jemanden, der bis `reach` um `from` herum arbeitet?
func threatens(from: Vector3, reach: float) -> bool:
	var far := keep_off()
	return far > 0.0 and Vector2(node.global_position.x - from.x, node.global_position.z - from.z).length() < far + reach


func douse(at: Vector3, amount: float, kind: String, by: Node) -> void:
	if not valid():
		return
	if blaze:
		Events.send("fire_douse", {"pos": at, "radius": 1.2, "amount": amount, "kind": kind, "by": by})
		return
	var was := got
	got += amount
	if was < FLAMES and got >= FLAMES and node.has_method("_extinguish"):
		node.call("_extinguish")
	if got >= FLAMES:
		node.set("_fire_t", 1.0e9)            # sonst zündet das Wrack gleich wieder
