extends SceneTree
const Fixtures := preload("res://scripts/world/mall_reset/mall_fixture_lighting.gd")
const Dressing := preload("res://scripts/world/mall_reset/mall_reset_dressing.gd")
const DATA := "res://data/levels/mall_reset/mall_reset."
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("MALL_FIXTURE_FAIL ",label)

func _initialize() -> void:
	call_deferred("run")

func omni_signature(world: Node3D) -> Array:
	var rows := []
	for child in world.get_children():
		if child is OmniLight3D:
			rows.append([child.position,child.omni_range,child.light_energy,child.light_color,child.shadow_enabled])
	return rows

func run() -> void:
	var level: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA+"level.json"))
	var geometry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA+"geometry.json"))
	var legacy := Node3D.new()
	var candidate := Node3D.new()
	root.add_child(legacy)
	root.add_child(candidate)
	var old := Fixtures.install_lights(legacy,level,false)
	var new := Fixtures.install_lights(candidate,level,true)
	check(old.omni == 44 and old.spot == 0,"original 44 shadowless omnis")
	check(new.omni == 41 and new.spot == 7,"three replacements and four local shop accents")
	var old_rows := omni_signature(legacy)
	var expected_rows := old_rows.duplicate()
	# 11 baseline lights per floor, three room-center light slots replaced on 1F.
	for idx in [16,12,11]:
		expected_rows.remove_at(idx)
	check(omni_signature(candidate) == expected_rows,"every unchanged legacy light keeps position/energy/color/range")
	check(legacy.get_child_count() == 44 and candidate.get_child_count() == 48,"bounded actual node count")
	var dressing := Dressing.new()
	dressing.use_realistic_materials = true
	var steel := dressing.material("metal_dark")
	var diffuser := dressing.material("led_warm")
	var installed := Fixtures.install_fittings(candidate,level,geometry,steel,diffuser)
	check(installed.rooms == 7 and installed.housings == 59 and installed.diffusers == 31 and installed.supports == 14 and installed.batches == 2,"seven room fittings, 24 track fittings and 14 ceiling supports in two batches")
	check(candidate.find_children("*","CollisionObject3D",true,false).is_empty(),"no new collision objects")
	check(candidate.find_children("*","CollisionShape3D",true,false).is_empty(),"no new collision shapes")
	var housings := candidate.get_node("MallFixtureHousings1F") as MultiMeshInstance3D
	var diffusers := candidate.get_node("MallFixtureDiffusers1F") as MultiMeshInstance3D
	check(housings.material_override == steel and steel.albedo_texture != null and steel.normal_enabled,"real shared PBR housing")
	check(diffusers.material_override == diffuser and diffuser.emission_enabled,"matching emissive diffusers")
	check(housings.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and diffusers.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"no added fixture shadow passes")
	check(housings.multimesh.instance_count == 59 and diffusers.multimesh.instance_count == 31,"actual batched mesh instances")
	var planned_parts := Fixtures.fitting_parts(level,geometry)
	var rendered_buffer_available := not diffusers.multimesh.buffer.is_empty()
	if not rendered_buffer_available:
		print("MALL_FIXTURE_RENDER_BUFFER unavailable (headless); checking CPU transforms passed to the batch builder")
	if rendered_buffer_available:
		for idx in planned_parts.diffusers.size():
			check(diffusers.multimesh.get_instance_transform(idx).is_equal_approx(planned_parts.diffusers[idx]),"uploaded diffuser transform "+str(idx))
		for idx in planned_parts.housings.size():
			check(housings.multimesh.get_instance_transform(idx).is_equal_approx(planned_parts.housings[idx]),"uploaded housing transform "+str(idx))
	var rooms := Fixtures.layout(level)
	check(rooms.size() == 7,"layout derived from authored 1F rooms")
	for room_id: String in rooms:
		var center: Vector3 = rooms[room_id].center
		var lamp := candidate.get_node_or_null("Fixture_"+room_id.replace(".","_")) as SpotLight3D
		check(lamp != null,"local light for "+room_id)
		if lamp == null: continue
		check(lamp.position.is_equal_approx(center+Vector3.UP*2.95),"lamp anchored to actual room center "+room_id)
		check((-lamp.transform.basis.z).is_equal_approx(Vector3.DOWN),"down-facing "+room_id)
		check(not lamp.shadow_enabled and is_equal_approx(lamp.spot_range,6.2),"bounded shadowless local light "+room_id)
		# Geometric influence limit, not a photometric or renderer measurement.
		check(lamp.position.y-lamp.spot_range > float(level.floors[0].elevation),"local range does not reach B1 floor plane "+room_id)
		var matching_diffuser := false
		for idx in planned_parts.diffusers.size():
			var part: Transform3D = planned_parts.diffusers[idx]
			if part.origin.is_equal_approx(center+Vector3.UP*2.985):
				matching_diffuser = true
		check(matching_diffuser,"lamp is directly beneath the planned diffuser "+room_id)
		var ceiling_above := false
		for slab: Dictionary in geometry.slabs:
			if slab.floor == "2f" and center.x > slab.min[0] and center.x < slab.max[0] and center.z > slab.min[2] and center.z < slab.max[2] and slab.min[1] > center.y+3.12:
				ceiling_above = true
		check(ceiling_above,"fitting below actual upper slab "+room_id)
		for offset in [-.33,.33]:
			var rod_base := center+Vector3(rooms[room_id].length*offset,3.12,0)
			var ceiling := Fixtures._ceiling_height(geometry,rod_base)
			var found_rod := false
			for part: Transform3D in planned_parts.housings:
				if part.basis.get_scale().x < .04 and part.origin.is_equal_approx(rod_base+Vector3.UP*(ceiling-rod_base.y)*.5):
					found_rod = true
					check(is_equal_approx(part.origin.y+part.basis.get_scale().y*.5,ceiling),"rod reaches actual slab "+room_id)
			check(found_rod,"ceiling support exists "+room_id)
	for child in candidate.get_children():
		if child is Light3D:
			check(not child.shadow_enabled,"artificial light remains shadowless")
	var prev := OS.get_environment("CQB_MALL_M1_LIGHTING")
	OS.set_environment("CQB_MALL_M1_LIGHTING","1")
	check(not Fixtures.enabled(),"M1-only fallback switch")
	OS.set_environment("CQB_MALL_M1_LIGHTING","0")
	check(Fixtures.enabled(),"M2 enabled")
	if prev.is_empty(): OS.unset_environment("CQB_MALL_M1_LIGHTING")
	else: OS.set_environment("CQB_MALL_M1_LIGHTING",prev)
	print("MALL_FIXTURE_CONTRACT checks=%d failures=%d original=%s candidate=%s fittings=%s" % [checks,failures,JSON.stringify(old),JSON.stringify(new),JSON.stringify(installed)])
	legacy.free()
	candidate.free()
	quit(0 if failures == 0 else 1)
