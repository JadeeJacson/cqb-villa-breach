extends SceneTree
var checks := 0
var failures := 0
func check(ok: bool,label: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        printerr("FAIL ",label)
func _initialize() -> void:
    call_deferred("run")
func inspect(model: Node3D,expected_triangles: int,expected_scans: int) -> AABB:
    var meshes := model.find_children("*","MeshInstance3D",true,false)
    check(meshes.size()==5,"five grouped finish meshes")
    check(model.find_children("*","PhysicsBody3D",true,false).is_empty(),"no physics")
    check(model.find_children("*","Light3D",true,false).is_empty(),"no light nodes in asset")
    var total := 0
    var textures := 0
    var bounds := AABB()
    var first := true
    for node: MeshInstance3D in meshes:
        var candidate := node.global_transform * node.get_aabb()
        bounds = candidate if first else bounds.merge(candidate)
        first = false
        for surface in node.mesh.get_surface_count():
            var arrays := node.mesh.surface_get_arrays(surface)
            total += int(arrays[Mesh.ARRAY_INDEX].size()/3.0)
            var material := node.mesh.surface_get_material(surface) as StandardMaterial3D
            check(material!=null,"PBR surface")
            if material!=null:
                check(not material.emission_enabled,"no emissive material")
                if material.albedo_texture!=null:
                    textures += 1
                    check(material.normal_enabled and material.normal_texture!=null,"scan normal map")
                    check(material.roughness_texture!=null and material.roughness_texture_channel==BaseMaterial3D.TEXTURE_CHANNEL_GREEN,"scan ORM G")
    check(total==expected_triangles,"actual loaded geometry")
    check(textures==expected_scans,"scan materials count")
    return bounds
func run() -> void:
    var studio = load("res://scenes/labs/architectural_finishes.tscn").instantiate()
    root.add_child(studio)
    check(studio.art!=null,"column high GLB")
    if studio.art==null:
        quit(1)
        return
    var high := inspect(studio.art,4700,4)
    check(studio.choose_asset("column","low"),"column low GLB")
    var low := inspect(studio.art,1100,4)
    check(high.position.distance_to(low.position)<.001 and high.size.distance_to(low.size)<.001,"column matching bounds")
    studio.choose_view(true)
    check(studio.choose_asset("ceiling","high"),"ceiling high GLB")
    check(not studio.floor.visible and studio.camera.position.y<0 and studio.detail,"fixed underside view")
    high = inspect(studio.art,2820,3)
    check(studio.choose_asset("ceiling","low"),"ceiling low GLB")
    low = inspect(studio.art,660,3)
    check(high.position.distance_to(low.position)<.001 and high.size.distance_to(low.size)<.001,"ceiling matching bounds")
    check(not studio.choose_asset("unknown","high"),"invalid specimen rejected")
    check(studio.choose_asset("column","high") and studio.floor.visible and studio.detail,"original restored")
    studio.free()
    await process_frame
    print("ARCHITECTURAL_FINISHES_CONTRACT ",checks-failures,"/",checks)
    quit(0 if failures==0 else 1)
