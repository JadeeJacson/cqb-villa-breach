extends "res://scripts/dev/capture_villa_detail.gd"
## Actual preview input contract. No AI/combat, audible sound or GPU-FPS claim.
var checks := 0
var failures := 0
var emitters: Array[StandardMaterial3D] = []
var snapshots: Dictionary = {}
var preview: Node3D
func _ready() -> void:
    RenderingServer.set_render_loop_enabled(false)
    _verify.call_deferred()
func check(condition: bool, label: String) -> void:
    checks += 1
    if not condition: failures += 1
    print("  OK   " if condition else "[FAIL] ", label)
func _collect(node: Node) -> void:
    if node is MeshInstance3D and node.mesh != null:
        for i in node.mesh.get_surface_count():
            var material := node.get_active_material(i) as StandardMaterial3D
            if material != null and material.emission_enabled and material not in emitters:
                emitters.append(material)
    for child in node.get_children(): _collect(child)
func _key(code: Key) -> void:
    var event := InputEventKey.new()
    event.keycode = code
    event.pressed = true
    Input.parse_input_event(event)
    for frame in 3: await get_tree().process_frame
    event = InputEventKey.new()
    event.keycode = code
    event.pressed = false
    Input.parse_input_event(event)
    await get_tree().process_frame
func _capture(state: String) -> void:
    var output := OS.get_environment("VILLA_PRACTICAL_CAPTURE")
    if output.is_empty(): return
    DirAccess.make_dir_recursive_absolute(output)
    _decode(preview.sample.visual)
    preview.actor.set_physics_process(false)
    # Fixed normal-light inspection viewpoints, same for before/after and all states.
    var camera := Camera3D.new()
    camera.fov = 75
    camera.near = .05
    add_child(camera)
    camera.current = true
    get_window().size = Vector2i(960,540)
    var views := [
        ["upper", Vector3(-5.8,5.02,-6.0), Vector3(-6,6.42,-5.6)],
        ["courtyard", Vector3(-5,1.62,-3.4), Vector3(-5,2.5,-5.87)]
    ]
    for view in views:
        camera.position = view[1]
        camera.look_at(view[2])
        RenderingServer.set_render_loop_enabled(true)
        for frame in 3:
            await get_tree().process_frame
            await RenderingServer.frame_post_draw
        var image := get_viewport().get_texture().get_image()
        check(image.save_png(output+"/"+view[0]+"--"+state+".png") == OK,"saved genuine viewport: "+view[0]+"/"+state)
        RenderingServer.set_render_loop_enabled(false)
    camera.free()
func _state(expected: bool) -> void:
    var lights_ok := true
    var moon_ok := true
    var settings_ok := true
    for light in snapshots:
        var before: Dictionary = snapshots[light]
        if light.get_meta("art_light_group", "") == "practical":
            lights_ok = lights_ok and light.visible == (expected and before.visible)
        else: moon_ok = moon_ok and light.visible == before.visible
        settings_ok = settings_ok and light.light_energy == before.energy and light.shadow_enabled == before.shadow
    check(lights_ok,"all interior/exterior practical light visibility: "+str(expected))
    check(moon_ok,"moon/non-practical visibility unchanged: "+str(expected))
    check(settings_ok,"authored intensity/shadows retained: "+str(expected))
    var materials_ok := true
    for material in emitters: materials_ok = materials_ok and material.emission_enabled == expected
    check(materials_ok,"ALL fixture emissive materials match switch: "+str(expected))
    var env: Dictionary = preview.sample.definition.data.environment
    check(is_equal_approx(preview.sample.environment.ambient_light_energy,env.ambient_energy if expected else env.moon_ambient_energy),"authored ambient mode: "+str(expected))
func _verify() -> void:
    preview = load("res://scenes/dev/villa_exterior_m1.tscn").instantiate()
    add_child(preview)
    var deadline := Time.get_ticks_msec()+30000
    while not preview.ready_for_input and Time.get_ticks_msec()<deadline:
        await get_tree().process_frame
    check(preview.ready_for_input,"actual full-villa preview ready with real Player/nav")
    if not preview.ready_for_input:
        _finish_verify()
        return
    _collect(preview.sample.visual)
    print("[PRACTICAL-EMITTERS] unique_materials=",emitters.size())
    check(emitters.size() > 20,"fixture scan covers imported/B1/west/upper/exterior materials")
    for light in preview.sample.lights + preview.sample.exterior_lights:
        snapshots[light] = {"visible":light.visible,"energy":light.light_energy,"shadow":light.shadow_enabled}
    _state(true)
    await _capture("initial")
    await _key(KEY_F6)
    _state(false)
    await _capture("off")
    # A second scene shares imported PackedScene caches; toggling one cannot contaminate it.
    var other: Dictionary = Builder.create(self)
    check(other.ok,"second villa still builds while first practicals are off")
    if other.ok:
        var first_emitters := emitters
        emitters = []
        _collect(other.visual)
        check(emitters.size() == first_emitters.size(),"second villa emitters stay on (cross-scene isolation)")
        emitters = first_emitters
        other.root.free()
        Effects.level_root = preview.sample.root
    await _key(KEY_F6)
    _state(true)
    await _capture("restored")
    # Repeated cycles expose discovery that incorrectly re-scans only currently lit materials.
    for cycle in 2:
        await _key(KEY_F6)
        _state(false)
        await _key(KEY_F6)
        _state(true)
    await _key(KEY_F7)
    check(preview.low and not preview.sample.environment.ssao_enabled and not preview.sample.environment.glow_enabled,"Low mode still controls post effects")
    var shadows := true
    for light in preview.sample.exterior_lights: shadows = shadows and light.shadow_enabled
    check(shadows,"Low retains exterior occlusion")
    await _key(KEY_F6)
    var all_off := true
    for material in emitters: all_off = all_off and not material.emission_enabled
    check(all_off,"Low mode switch still disables all fixture emissions")
    await _key(KEY_F6)
    await _key(KEY_F7)
    check(not preview.low and preview.sample.environment.ssao_enabled and preview.sample.environment.glow_enabled,"Balanced post effects restored")
    _controller_contract()
    _finish_verify()
func _finish_verify() -> void:
    preview.free()
    Effects.level_root = null
    AudioManager.stop_all()
    await get_tree().process_frame
    await get_tree().process_frame
    print("[VILLA-PRACTICALS] checks=%d failed=%d" % [checks,failures])
    get_tree().quit(1 if failures else 0)

func _controller_contract() -> void:
    var controller_script = load("res://scripts/world/villa_practical_controller.gd")
    var root := Node3D.new()
    add_child(root)
    var visual := Node3D.new()
    root.add_child(visual)
    var group := Node3D.new()
    group.name = "UpperMeasuredFurniture"
    visual.add_child(group)
    var original := StandardMaterial3D.new()
    original.emission_enabled = true
    original.emission_energy_multiplier = .4
    var meshes: Array[MeshInstance3D] = []
    for index in 2:
        var mesh := MeshInstance3D.new()
        mesh.mesh = BoxMesh.new()
        mesh.material_override = original
        group.add_child(mesh)
        meshes.append(mesh)
    var decorative := MeshInstance3D.new()
    decorative.mesh = BoxMesh.new()
    decorative.material_override = original
    visual.add_child(decorative)
    var initially_off := StandardMaterial3D.new()
    initially_off.resource_name = "VL_Practical"
    initially_off.emission_enabled = false
    var off_mesh := MeshInstance3D.new()
    off_mesh.mesh = BoxMesh.new()
    off_mesh.set_surface_override_material(0,initially_off)
    visual.add_child(off_mesh)
    var muted := OmniLight3D.new()
    muted.set_meta("art_light_group","practical")
    muted.visible = false
    root.add_child(muted)
    var moon := OmniLight3D.new()
    moon.set_meta("art_light_group","moon")
    root.add_child(moon)
    var environment := Environment.new()
    var state: RefCounted = controller_script.new({"visual":visual,"lights":[muted,moon],"environment":environment,"definition":{"data":{"environment":{"ambient_energy":.32,"moon_ambient_energy":.08}}}})
    state.set_enabled(false)
    check(not meshes[0].material_override.emission_enabled,"negative fixture: scoped lens turns off")
    check(meshes[0].material_override == meshes[1].material_override,"fixture clones preserve shared-material batching")
    check(original.emission_enabled and decorative.material_override == original,"unrelated emissive and source resource unchanged")
    check(moon.visible,"negative fixture: moon light untouched")
    state.set_enabled(true)
    check(not muted.visible,"initially hidden practical not resurrected")
    check(not off_mesh.get_active_material(0).emission_enabled,"initially disabled imported emitter not resurrected")
    check(meshes[0].material_override.emission_enabled and is_equal_approx(meshes[0].material_override.emission_energy_multiplier, .4),"fixture restores exact authored emission strength")
    root.free()
