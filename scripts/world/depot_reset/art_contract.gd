extends SceneTree
## New art acceptance: exact pre-art collision signature, original asset hashes,
## baked PBR inputs and no foreign behavior scripts. Not human combat acceptance.
const Art = preload("res://scripts/world/depot_reset/art.gd")
const Geometry = preload("res://scripts/world/depot_reset/geometry.gd")
var checks := 0
var failures := 0
func check(ok: bool, message: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        push_error("DEPOT_ART_CONTRACT "+message)
func _initialize() -> void:
    call_deferred("_run")
func _run() -> void:
    var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/art/depot_reset_library.json"))
    check(manifest.assets.size()==15,"15 pinned library originals")
    for asset in manifest.assets:
        check(FileAccess.get_sha256("res://"+asset.file)==asset.sha256,"source hash "+asset.file)
        var gltf: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://"+asset.file))
        for buffer in gltf.buffers:
            check(String(buffer.uri).begins_with("data:"),"no external buffer "+asset.file)
        if not String(asset.file).ends_with("/fluorescent.gltf"):
            check(gltf.materials[0].has("normalTexture") and gltf.materials[0].pbrMetallicRoughness.has("baseColorTexture") and gltf.materials[0].pbrMetallicRoughness.has("metallicRoughnessTexture"),"baked PBR maps "+asset.file)
    for pair in [[.248,.19],[1.088,1.24],[1.928,2.29],[2.0,3.0]]:
        check(absf(Art.rack_height(pair[0]).x-pair[1])<.00001,"rack surface alignment")
    var world := Node3D.new()
    root.add_child(world)
    var data := Geometry.build(world)
    check(not data.is_empty(),"map built")
    check(world.get_meta("depot_art_revision","")=="library-pbr-01","art adapter attached")
    var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/art/depot_reset_collision_baseline.json"))
    var actual := measure(world)
    check(actual==reference.shapes,"pre-art collision shapes/transforms/layers/materials unchanged")
    var used := {}
    for node in world.find_children("*","Node3D",true,false):
        if node.has_meta("depot_library_asset"):
            used[node.get_meta("depot_library_asset")] = true
    check(used.size()==15,"all 15 models actually instantiated")
    var dressing := world.get_node("DepotArtDressing")
    check(dressing.find_children("*","CollisionObject3D",true,false).is_empty(),"dressing creates no collision")
    var scripted := false
    for n in dressing.find_children("*","Node",true,false):
        if n.get_script()!=null:
            scripted = true
    check(not scripted,"no imported behavior scripts")
    var triangles := 0
    for mi in world.get_node("StaticVisualBatches").get_children():
        for surface in mi.mesh.get_surface_count():
            var count: int = mi.mesh.surface_get_array_index_len(surface)
            if count==0:
                count = mi.mesh.surface_get_array_len(surface)
            triangles += count/3
    check(triangles<300000,"static environment under 300k triangles")
    var shadows := 0
    for light in world.find_children("*","Light3D",true,false):
        if light.shadow_enabled:
            shadows += 1
    check(shadows==4,"three warehouse shadow spots plus sun")
    print("DEPOT_ART_BUDGET static_triangles=",triangles," world_shadow_lights=",shadows)
    print("DEPOT_ART_CONTRACT checks=",checks," failures=",failures," collision_shapes=",actual.size()," unique_library_assets=",used.size()," batches=",world.get_meta("depot_visual_batch",{}))
    world.queue_free()
    await process_frame
    quit(0 if failures==0 else 1)

static func measure(world: Node3D) -> Array:
    var result: Array = []
    for item in world.find_children("*","CollisionShape3D",true,false):
        var cs := item as CollisionShape3D
        var body := cs.get_parent() as CollisionObject3D
        if body == null or cs.shape == null:
            continue
        var sh := cs.shape
        var dims := []
        if sh is BoxShape3D:
            dims = [sh.size.x,sh.size.y,sh.size.z]
        elif sh is CylinderShape3D:
            dims = [sh.radius,sh.height]
        else:
            dims = [sh.get_class()]
        var t := cs.global_transform
        var numbers := [t.origin.x,t.origin.y,t.origin.z,t.basis.x.x,t.basis.x.y,t.basis.x.z,t.basis.y.x,t.basis.y.y,t.basis.y.z,t.basis.z.x,t.basis.z.y,t.basis.z.z]
        var rounded := []
        for n in numbers:
            rounded.append(snappedf(n,.00001))
        result.append(JSON.stringify([sh.get_class(),dims,rounded,body.collision_layer,body.collision_mask,body.get_meta("pen_mat",""),cs.disabled]))
    result.sort()
    return result
