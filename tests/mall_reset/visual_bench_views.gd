extends RefCounted
## Camera locations for architectural review only. No player, movement or combat.
const IDS := ["1f.gallery_n","1f.lobby","1f.shop_es"]

static func rooms(level: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var elevation := INF
	for floor: Dictionary in level.get("floors",[]):
		if floor.id == "1f": elevation = float(floor.elevation)
	if not is_finite(elevation): return result
	for id: String in IDS:
		for room: Dictionary in level.get("rooms",[]):
			if room.id != id or room.floor != "1f": continue
			var b: Array = room.bounds
			if b.size() != 4 or b[1] <= b[0] or b[3] <= b[2]: continue
			var center := Vector3((b[0]+b[1])*.5,elevation,(b[2]+b[3])*.5)
			var width: float = b[1]-b[0]
			var depth: float = b[3]-b[2]
			var offset := Vector3(-width*.32,1.65,0)
			var direction := Vector3(width*.23,1.9,0)
			if id == "1f.lobby":
				offset = Vector3(0,1.65,depth*.32)
				direction = Vector3(0,1.9,-depth*.28)
			elif id == "1f.shop_es":
				offset = Vector3(-width*.28,1.65,depth*.20)
				direction = Vector3(width*.25,1.9,-depth*.20)
			result.append({"id":id,"eye":center+offset,"target":center+direction})
			break
	return result
