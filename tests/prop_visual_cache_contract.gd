extends Node
const Visual := preload("res://addons/asset_library/props/prop_primitive_visual.gd")
const Profile := preload("res://scripts/world/materials/site_scan_profile.gd")
const KINDS := ["box_cardboard","coffee_table","sofa","locker_steel","table_meeting","acoustic_panel_grey","trash_bin","news_desk_curved"]
var checks := 0
var failures := 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("PROP_VISUAL_CACHE_FAIL ",label)

func parts(kind: String) -> Array:
	var out := []
	for part in PropCatalog.spec(kind).get("parts",[]):
		if part.has("box") or part.has("cyl"):
			out.append(part)
	return out

func alive(refs: Array) -> int:
	var count := 0
	for reference: WeakRef in refs:
		if reference.get_ref() != null:
			count += 1
	return count

# Actual production helper, actual selected catalogue primitive records, actual
# N1 scan material palette. All local material and mesh handles leave scope
# when the visit returns; WeakRef records do not retain the tested objects.
func visit(defaults: Dictionary) -> Dictionary:
	var palette := Profile.prop_set(defaults)
	var refs := []
	var mats := []
	for key in Profile.PROP_ROLES:
		if palette[key] != defaults[key]:
			mats.append(weakref(palette[key]))
	for kind in KINDS:
		var input := parts(kind)
		check(not input.is_empty(),"actual source "+kind)
		if input.is_empty():
			continue
		var original := Visual.build(input,defaults,defaults)
		var first := Visual.build(input,palette,defaults)
		var second := Visual.build(input,palette,defaults)
		check(first.mesh==second.mesh,"same live mesh "+kind)
		check(original.mesh!=first.mesh and original.mesh.get_surface_count()==first.mesh.get_surface_count(),"distinct palette, same surfaces "+kind)
		check(original.mesh.get_aabb().is_equal_approx(first.mesh.get_aabb()) and original.mesh.get_faces()==first.mesh.get_faces(),"exact source geometry "+kind)
		for index in first.mesh.get_surface_count():
			check(first.mesh.surface_get_arrays(index)==original.mesh.surface_get_arrays(index),"surface array unchanged "+kind)
			check(first.mesh.surface_get_material(index) in palette.values(),"assigned supplied palette "+kind)
		refs.append(weakref(first.mesh))
		first.free()
		check(refs[-1].get_ref()!=null,"second instance still owns mesh "+kind)
		second.free()
		original.free()
	return {"mesh":refs,"material":mats}

func transient_texture(defaults: Dictionary) -> Dictionary:
	var material := StandardMaterial3D.new()
	var pixels := Image.create(4,4,false,Image.FORMAT_RGBA8)
	pixels.fill(Color(0.3,0.4,0.5))
	var texture := ImageTexture.create_from_image(pixels)
	material.albedo_texture = texture
	var palette := {"plastic":material}
	var instance := Visual.build([{"box":[1,1,1],"pos":[0,.5,0],"mat":"plastic"}],palette,defaults)
	var refs := {"mesh":weakref(instance.mesh),"material":weakref(material),"texture":weakref(texture)}
	instance.free()
	return refs

func bound_test(defaults: Dictionary) -> void:
	var material := StandardMaterial3D.new()
	var palette := {"plastic":material}
	var held := []
	for n in Visual.CAPACITY+12:
		var input := [{"box":[1.0+n*.01,1,1],"pos":[0,.5,0],"mat":"plastic"}]
		var instance := Visual.build(input,palette,defaults)
		held.append(instance)
	check(Visual.counts().live_keys<=Visual.CAPACITY,"bounded weak index with live meshes")
	# A cache clear must not invalidate actual live scene resources.
	Visual.clear()
	for instance: MeshInstance3D in held:
		check(instance.mesh!=null,"live instance survives cache clear")
		instance.free()
	check(Visual.counts().live_keys==0,"explicit clear")

func _ready() -> void:
	var previous := OS.get_environment("CQB_PROP_WEAK_VISUAL_CACHE")
	var defaults := PropMaterials.default()
	Visual.clear()
	var legacy_meshes := []
	var legacy_materials := []
	OS.set_environment("CQB_PROP_WEAK_VISUAL_CACHE","0")
	for i in 6:
		var refs := visit(defaults)
		legacy_meshes.append_array(refs.mesh)
		legacy_materials.append_array(refs.material)
	var retained_meshes := alive(legacy_meshes)
	var retained_materials := alive(legacy_materials)
	check(retained_meshes==KINDS.size()*6,"rollback reproduces strong retention")
	check(retained_materials>0,"rollback retains custom material handles")
	var old_texture := transient_texture(defaults)
	check(old_texture.texture.get_ref()!=null,"rollback retains unique texture")
	Visual.clear()
	check(alive(legacy_meshes)==0 and alive(legacy_materials)==0 and old_texture.texture.get_ref()==null,"old retention is bounded cache ownership, not uncollectable leak")

	OS.set_environment("CQB_PROP_WEAK_VISUAL_CACHE","1")
	var weak_meshes := []
	var weak_materials := []
	for i in 6:
		var refs := visit(defaults)
		weak_meshes.append_array(refs.mesh)
		weak_materials.append_array(refs.material)
		check(Visual.counts().live_meshes==0,"no abandoned custom mesh after visit")
	check(alive(weak_meshes)==0 and alive(weak_materials)==0,"custom meshes and copied palettes released")
	var new_texture := transient_texture(defaults)
	check(new_texture.mesh.get_ref()==null and new_texture.material.get_ref()==null and new_texture.texture.get_ref()==null,"last owner releases unique texture chain")
	# Warm cache remains available for default/shared material handles.
	var unchanged := defaults.duplicate()
	var input := [{"box":[.4,.5,.6],"pos":[0,.25,0],"mat":"plastic"}]
	var first := Visual.build(input,defaults,defaults)
	var warm_ref: WeakRef = weakref(first.mesh)
	first.free()
	check(warm_ref.get_ref()!=null,"default warm cache still retains resource")
	var second := Visual.build(input,unchanged,defaults)
	check(second.mesh==warm_ref.get_ref(),"custom palette with unchanged role shares old warm cache")
	second.free()
	var warm_groups: int = Visual.counts().warm
	check(warm_groups>0 and warm_groups<=Visual.CAPACITY,"bounded default warm cache")
	print("PROP_VISUAL_CACHE_EVIDENCE ",JSON.stringify({"visits":6,"catalogue_kinds":KINDS.size(),"legacy_retained_meshes":retained_meshes,"legacy_retained_materials":retained_materials,"candidate_retained_meshes":alive(weak_meshes),"candidate_retained_materials":alive(weak_materials),"warm_groups":warm_groups}))
	bound_test(defaults)
	if previous.is_empty(): OS.unset_environment("CQB_PROP_WEAK_VISUAL_CACHE")
	else: OS.set_environment("CQB_PROP_WEAK_VISUAL_CACHE",previous)
	print("PROP_VISUAL_CACHE_CONTRACT checks=%d failures=%d" % [checks,failures])
	get_tree().quit(0 if failures==0 else 1)
