extends RefCounted
## A bounded, visual-only 1F lighting candidate. Legacy light positions/energies
## remain identical outside the three replaced ceiling fixtures.
const PASSAGE_SLOTS := {"1f.gallery_n": 0, "1f.gallery_s": 1, "1f.lobby": 5}
const SHOPS := ["1f.shop_wn", "1f.shop_ws", "1f.shop_en", "1f.shop_es"]
const LEGACY_SPOTS := [[0.0,-7.0],[0.0,7.0],[-9.0,0.0],[9.0,0.0],[0.0,0.0],[0.0,14.0],[-15.0,14.0],[15.0,14.0],[0.0,-14.0]]
const TONES := {"b1":Color("c9dcec"),"1f":Color("ffe4bb"),"2f":Color("e9edf4"),"3f":Color("ffd9a8")}
const ENERGIES := {"b1":.9,"1f":1.1,"2f":1.0,"3f":1.05}
const SPOT_RANGE := 6.2
const SPOT_ANGLE := 72.0
const VERSION := "mall-fixtures-m2"

static func enabled() -> bool:
	return OS.get_environment("CQB_MALL_M1_LIGHTING") != "1"

static func has_fixture(room: Dictionary) -> bool:
	return room.get("floor", "") == "1f" and (PASSAGE_SLOTS.has(room.get("id", "")) or room.get("id", "") in SHOPS)

static func layout(level: Dictionary) -> Dictionary:
	var result := {}
	for floor: Dictionary in level.get("floors", []):
		if floor.id != "1f": continue
		var elevation := float(floor.elevation)
		for room: Dictionary in level.get("rooms", []):
			if not has_fixture(room): continue
			var bounds: Array = room.bounds
			var center := Vector3((bounds[0]+bounds[1])*.5,elevation,(bounds[2]+bounds[3])*.5)
			result[room.id] = {"center":center,"length":minf(3.0,(bounds[1]-bounds[0])*.5)}
	return result

static func _omni(world: Node3D, at: Vector3, color: Color, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.omni_range = reach
	lamp.light_energy = energy
	lamp.light_color = color
	lamp.shadow_enabled = false
	world.add_child(lamp)

static func _spot(world: Node3D, room_id: String, center: Vector3) -> void:
	var lamp := SpotLight3D.new()
	lamp.name = "Fixture_" + room_id.replace(".", "_")
	lamp.position = center + Vector3.UP*2.95
	# Godot's local -Z axis points down after this rotation.
	lamp.rotation_degrees.x = -90.0
	lamp.spot_range = SPOT_RANGE
	lamp.spot_angle = SPOT_ANGLE
	lamp.spot_attenuation = 1.0
	lamp.spot_angle_attenuation = 0.65
	lamp.light_color = Color("ffe8cd") if PASSAGE_SLOTS.has(room_id) else Color("fff1dc")
	lamp.light_energy = 1.45 if PASSAGE_SLOTS.has(room_id) else 0.8
	lamp.shadow_enabled = false
	world.add_child(lamp)

static func install_lights(world: Node3D, level: Dictionary, use_local_fixtures: bool) -> Dictionary:
	var rooms := layout(level) if use_local_fixtures else {}
	var replacement_slots := {}
	for room_id: String in PASSAGE_SLOTS:
		if rooms.has(room_id): replacement_slots[PASSAGE_SLOTS[room_id]] = room_id
	var omni_count := 0
	var spot_count := 0
	for floor: Dictionary in level.floors:
		var y := float(floor.elevation)+2.9
		for index in LEGACY_SPOTS.size():
			if floor.id == "1f" and replacement_slots.has(index):
				var room_id: String = replacement_slots[index]
				_spot(world,room_id,rooms[room_id].center)
				spot_count += 1
			else:
				var position: Array = LEGACY_SPOTS[index]
				_omni(world,Vector3(position[0],y,position[1]),TONES[floor.id],ENERGIES[floor.id],15.0)
				omni_count += 1
		for x in [-25.0,25.0]:
			_omni(world,Vector3(x,y-.2,-9.0),TONES[floor.id],.7,9.0)
			omni_count += 1
		if floor.id == "1f":
			for room_id: String in SHOPS:
				if rooms.has(room_id):
					_spot(world,room_id,rooms[room_id].center)
					spot_count += 1
	return {"omni":omni_count,"spot":spot_count,"profile":VERSION if use_local_fixtures else "legacy"}

static func _part(parts: Array[Transform3D], center: Vector3, size: Vector3) -> void:
	parts.append(Transform3D(Basis.from_scale(size),center))

static func _batch(world: Node3D, name_: String, parts: Array[Transform3D], material: Material) -> void:
	if parts.is_empty(): return
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = mesh
	instances.instance_count = parts.size()
	for index in parts.size():
		instances.set_instance_transform(index,parts[index])
	var batch := MultiMeshInstance3D.new()
	batch.name = name_
	batch.multimesh = instances
	batch.material_override = material
	# Small existing ceiling fittings gain no expensive shadow passes.
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(batch)

static func _ceiling_height(geometry: Dictionary, at: Vector3) -> float:
	var underside := INF
	for slab: Dictionary in geometry.get("slabs", []):
		var lo: Array = slab.min
		var hi: Array = slab.max
		if lo[1] <= at.y or at.x < lo[0] or at.x > hi[0] or at.z < lo[2] or at.z > hi[2]: continue
		underside = minf(underside,float(lo[1]))
	return underside

static func fitting_parts(level: Dictionary, geometry: Dictionary) -> Dictionary:
	var housing_parts: Array[Transform3D] = []
	var diffuser_parts: Array[Transform3D] = []
	var rooms := layout(level)
	var supports := 0
	for room_id: String in rooms:
		var center: Vector3 = rooms[room_id].center
		var length: float = rooms[room_id].length
		# Replacement for the old bare room-center emissive bar; the lamp
		# is aligned below the diffuser. Existing rafts/ribs remain.
		_part(housing_parts,center+Vector3.UP*3.06,Vector3(length,.12,.25))
		_part(diffuser_parts,center+Vector3.UP*2.985,Vector3(length-.14,.03,.18))
		# Thin suspension stems attach fittings to the actual exported ceiling,
		# rather than leaving a detached emissive bar floating below it.
		for offset in [-0.33,0.33]:
			var mount := center+Vector3(length*offset,3.12,0)
			var ceiling := _ceiling_height(geometry,mount)
			var height := ceiling-mount.y
			if not is_finite(height) or height < .08 or height > 1.5: continue
			_part(housing_parts,mount+Vector3.UP*height*.5,Vector3(.035,height,.035))
			_part(housing_parts,Vector3(mount.x,ceiling-.025,mount.z),Vector3(.105,.05,.105))
			supports += 1
		if room_id in SHOPS:
			# The existing two tracks remain; replace the six chunky bare
			# emitters with metal bodies and thin diffusers. These are emissive
			# accents, not six additional dynamic lights per shop.
			for dx in [-2.1,2.1]:
				for dz in [-2.0,0.0,2.0]:
					_part(housing_parts,center+Vector3(dx,2.995,dz),Vector3(.34,.13,.42))
					_part(diffuser_parts,center+Vector3(dx,2.915,dz),Vector3(.27,.03,.34))
	return {"rooms":rooms.size(),"housings":housing_parts,"diffusers":diffuser_parts,"supports":supports}

static func install_fittings(world: Node3D, level: Dictionary, geometry: Dictionary, casing: Material, diffuser: Material) -> Dictionary:
	var parts := fitting_parts(level,geometry)
	_batch(world,"MallFixtureHousings1F",parts.housings,casing)
	_batch(world,"MallFixtureDiffusers1F",parts.diffusers,diffuser)
	return {"rooms":parts.rooms,"housings":parts.housings.size(),"diffusers":parts.diffusers.size(),"supports":parts.supports,"batches":2 if parts.rooms > 0 else 0}
