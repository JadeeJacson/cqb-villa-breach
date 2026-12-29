extends SceneTree
var checks := 0
var failures := 0

func check(condition: bool, label: String) -> void:
    checks += 1
    if not condition:
        failures += 1
        printerr("FAIL: " + label)

func _initialize() -> void:
    call_deferred("run")

func find_material(model: Node3D, name: String) -> StandardMaterial3D:
    for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
        for surface in mesh.mesh.get_surface_count():
            var material := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
            if material != null and material.resource_name.contains(name):
                return material
    return null

func triangles(model: Node3D) -> int:
    var total := 0
    for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
        for surface in mesh.mesh.get_surface_count():
            var arrays := mesh.mesh.surface_get_arrays(surface)
            total += arrays[Mesh.ARRAY_INDEX].size()/3
    return total

func run() -> void:
    var body = load("res://scenes/labs/dressed_character.tscn").instantiate()
    root.add_child(body)
    check(body.select_motion("Walk"),"source motion")
    body.player.seek(0.37,true)
    check(body.select_budget("near_art"),"unified near art")
    check(body.active_motion=="Walk" and is_equal_approx(body.player.current_animation_position,0.37),"same ordinary phase")
    check(triangles(body.model)==47214 and body.skeleton.get_bone_count()==53,"source geometry and rig")
    var skin := find_material(body.model,"Human.body")
    var eyes := find_material(body.model,"Human.low-poly")
    check(skin!=null and skin.normal_enabled and skin.normal_texture.get_size()==Vector2(512,512),"selected skin micro normals")
    check(skin!=null and skin.roughness_texture!=null and skin.roughness_texture.get_size()==Vector2(512,512),"selected skin roughness")
    check(eyes!=null and is_equal_approx(eyes.roughness,0.24),"selected eye parameter")
    check(body.find_children("*","Skeleton3D",true,false).size()==1,"one visible rig")
    check(body.select_budget("conservative_far"),"far candidate")
    check(triangles(body.model)==38315 and is_equal_approx(body.player.current_animation_position,0.37),"far phase and budget")
    skin=find_material(body.model,"Human.body")
    eyes=find_material(body.model,"Human.low-poly")
    check(skin!=null and not skin.normal_enabled,"far keeps original skin")
    check(eyes!=null and is_equal_approx(eyes.roughness,0.7),"far keeps original eye")
    check(body.select_budget("original"),"original restored")
    check(triangles(body.model)==47214 and is_equal_approx(body.player.current_animation_position,0.37),"original phase and geometry")
    body.free()
    var arms = load("res://scenes/labs/dressed_arms_visual.tscn").instantiate()
    root.add_child(arms)
    check(arms.select_clip("OpenHandsLift"),"source ordinary hands")
    arms.player.seek(0.62,true)
    check(arms.select_surface(true),"fine surface candidate")
    check(arms.fine_surface and arms.player.current_animation=="OpenHandsLift" and is_equal_approx(arms.player.current_animation_position,0.62),"same ordinary hand phase")
    skin=find_material(arms.model,"Human.body")
    check(skin!=null and skin.normal_enabled and skin.normal_texture.get_size()==Vector2(512,512),"actual fine skin")
    check(triangles(arms.model)==10620 and arms.skeleton.get_bone_count()==53,"geometry and rig unchanged")
    check(arms.find_children("*","Skeleton3D",true,false).size()==1,"one visible arm rig")
    check(arms.select_surface(false),"original hand material restored")
    check(not arms.fine_surface and is_equal_approx(arms.player.current_animation_position,0.62),"source hand phase")
    skin=find_material(arms.model,"Human.body")
    check(skin!=null and not skin.normal_enabled,"source hand material")
    arms.free()
    await process_frame
    print("UNIFIED_ART_PROFILES_CONTRACT ",checks-failures,"/",checks)
    quit(0 if failures==0 else 1)
