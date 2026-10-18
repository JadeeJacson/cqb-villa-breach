extends "res://scripts/dev/capture_villa_detail.gd"
## DIAGNOSTIC ONLY. Actual intact scene, normal Balanced environment; vary physical source radius; retain opacity/filter and all shadows.
func _ready() -> void:
    RenderingServer.set_render_loop_enabled(false)
    _probe.call_deferred()
func _probe() -> void:
    var sample: Dictionary = Builder.create(self)
    if not sample.ok:
        push_error(str(sample));get_tree().quit(1);return
    _decode(sample.visual)
    var camera := Camera3D.new()
    camera.fov = 75
    camera.near = .05
    camera.position = Vector3(-5.8,5.02,-6.0)
    add_child(camera)
    camera.look_at(Vector3(-6,6.42,-5.6))
    camera.current = true
    get_window().size = Vector2i(960,540)
    var output := OS.get_environment("FIXTURE_PROBE_OUTPUT")
    if output.is_empty():output="/data/cqb-round1-complete/captures/shadow-probe"
    DirAccess.make_dir_recursive_absolute(output)
    var sources: Array = []
    for light in sample.lights:
        if String(light.name) == "M1Fill_upper_bedroom_b":sources.append(light)
    if sources.size() != 1:
        push_error("Fixture source missing/ambiguous");get_tree().quit(1);return
    var light: OmniLight3D = sources[0]
    var original := light.light_size
    for blur in [original, .04, .12]:
        light.light_size = blur
        RenderingServer.set_render_loop_enabled(true)
        for frame in 2:
            await get_tree().process_frame
            await RenderingServer.frame_post_draw
        var image := get_viewport().get_texture().get_image()
        var path := output+"/upper-source-radius-"+str(blur)+".png"
        var code := image.save_png(path)
        print("[FIXTURE-PROBE] ",JSON.stringify({"light_size":blur,"shadow_blur":light.shadow_blur,"shadow":light.shadow_enabled,"energy":light.light_energy,"atlas":get_viewport().positional_shadow_atlas_size,"ambient":sample.environment.ambient_light_energy,"ssao":sample.environment.ssao_enabled,"glow":sample.environment.glow_enabled,"save_error":code,"file":path}))
        RenderingServer.set_render_loop_enabled(false)
        if code != OK:get_tree().quit(1);return
    sample.root.free();Effects.level_root=null;AudioManager.stop_all()
    await get_tree().process_frame
    print("[FIXTURE-PROBE-DONE] captured=3")
    get_tree().quit()
