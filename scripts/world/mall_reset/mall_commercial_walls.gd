extends RefCounted
## Finish only actual commercial-facing wall surfaces. No new surface meshes,
## colliders, room coordinates or other geometry; ambiguous spans stay plain.
const Surfaces := preload("res://scripts/world/materials/realistic_surfaces.gd")
const VERSION := "mall-commercial-walls-v1"
const PANEL_HEIGHT := 1.08
const MIN_COVERAGE := .80
const BOUNDARY_EPS := .10
const PUBLIC_IDS := ["lobby","south_w","south_e","atrium"]

static func enabled() -> bool:
	return OS.get_environment("CQB_MALL_COMMERCIAL_WALLS") != "0"

static func public_room(room: Dictionary) -> bool:
	if room.get("floor","") not in ["1f","2f","3f"]: return false
	var id: String = String(room.get("id","")).get_slice(".",1)
	return id.begins_with("gallery_") or id.begins_with("shop_") or id in PUBLIC_IDS

static func _coverage(intervals: Array[Vector2]) -> float:
	intervals.sort_custom(func(a: Vector2,b: Vector2): return a.x < b.x)
	var total := 0.0
	var end := -INF
	for interval in intervals:
		total += maxf(0.0,interval.y-maxf(interval.x,end))
		end = maxf(end,interval.y)
	return total

static func face_mask(wall: Dictionary, rooms: Array, base_y: float) -> int:
	if wall.get("part","") == "rail" or wall.get("floor","") not in ["1f","2f","3f"]: return 0
	var lo: Array = wall.min
	var hi: Array = wall.max
	# Lintels above the wall skirt do not need a special material instance.
	if float(lo[1]) >= base_y+PANEL_HEIGHT or float(hi[1]) <= base_y: return 0
	var width := float(hi[0]-lo[0])
	var depth := float(hi[2]-lo[2])
	var thin_x := width < depth
	var axis := 0 if thin_x else 2
	var along := 2 if thin_x else 0
	var span := float(hi[along]-lo[along])
	if minf(width,depth) > .35 or span < .25 or minf(width,depth) <= 0.0: return 0
	var plane := (float(lo[axis])+float(hi[axis]))*.5
	var mask := 0
	for side in [1,-1]:
		var pieces: Array[Vector2] = []
		for room: Dictionary in rooms:
			if room.floor != wall.floor or not public_room(room): continue
			var bounds: Array = room.bounds
			# At a room's minimum boundary its interior lies on the positive
			# side of the source wall. Use exported bounds, never room-name guesses
			# about orientation or the aggregate wall.rooms annotation.
			var face: float = bounds[0 if side==1 else 1] if thin_x else bounds[2 if side==1 else 3]
			if absf(face-plane)>BOUNDARY_EPS: continue
			var along_min: float = bounds[2] if thin_x else bounds[0]
			var along_max: float = bounds[3] if thin_x else bounds[1]
			var a := maxf(along_min,float(lo[along]))
			var b := minf(along_max,float(hi[along]))
			if b > a: pieces.append(Vector2(a,b))
		if _coverage(pieces) >= span*MIN_COVERAGE:
			mask |= (1 if side==1 else 2) if thin_x else (4 if side==1 else 8)
	return mask

static func face_vector(mask: int) -> Vector4:
	return Vector4(float(bool(mask&1)),float(bool(mask&2)),float(bool(mask&4)),float(bool(mask&8)))

static func plan(level: Dictionary, geometry: Dictionary) -> Dictionary:
	var elevations := {}
	for floor: Dictionary in level.get("floors",[]): elevations[floor.id] = float(floor.elevation)
	var rows := {}
	for wall: Dictionary in geometry.get("walls",[]):
		if not elevations.has(wall.floor): continue
		var base_y: float = elevations[wall.floor]
		var mask := face_mask(wall,level.get("rooms",[]),base_y)
		if mask != 0:
			rows[wall.id] = {"floor":wall.floor,"base_y":base_y,"mask":mask}
	return rows

static func install(level: Dictionary, geometry: Dictionary) -> Dictionary:
	var assignments := plan(level,geometry)
	var cache := {}
	var overrides := {}
	var faces := 0
	for id: String in assignments:
		var row: Dictionary = assignments[id]
		var key := String(row.floor)+":"+str(row.mask)
		if not cache.has(key):
			var material := Surfaces.architecture(0)
			material.set_shader_parameter("commercial_wall_faces",face_vector(row.mask))
			material.set_shader_parameter("commercial_wall_base_y",row.base_y)
			cache[key] = material
		overrides[id] = cache[key]
		for bit in [1,2,4,8]:
			if int(row.mask)&bit: faces += 1
	return {"overrides":overrides,"stats":{"profile":VERSION,"walls":overrides.size(),"faces":faces,"materials":cache.size()}}
