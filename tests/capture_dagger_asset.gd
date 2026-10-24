extends SceneTree
## Original model review, isolated studio lighting.
func _initialize() -> void:call_deferred("run")
func run() -> void:
    var output=OS.get_environment("CQB_DAGGER_ASSET_IMAGE")
    if output.is_empty() or DisplayServer.get_name()=="headless":quit(1);return
    var world=Node3D.new();root.add_child(world)
    var asset=load("res://assets/fps/knife/dagger.gltf").instantiate();world.add_child(asset)
    var camera=Camera3D.new();camera.position=Vector3(.32,.14,.65);camera.fov=33;world.add_child(camera)
    camera.look_at(Vector3(0,.07,0));camera.current=true
    var env=WorldEnvironment.new();env.environment=Environment.new()
    env.environment.background_mode=Environment.BG_COLOR;env.environment.background_color=Color("252d34")
    env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.environment.ambient_light_color=Color(.75,.80,.9);env.environment.ambient_light_energy=.55;world.add_child(env)
    var sun=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-25,-25,0);sun.light_energy=1.0;world.add_child(sun)
    for p in [Vector3(-.35,.25,.25),Vector3(.3,.15,-.15)]:
        var light=OmniLight3D.new();light.position=p;light.omni_range=2;light.light_energy=.45;world.add_child(light)
    var title=Label.new();title.text="DAGGER / ORIGINAL MODEL";title.position=Vector2(24,24);title.add_theme_font_size_override("font_size",26);root.add_child(title)
    var caption=Label.new();caption.text="696 triangles | 6 materials | self-contained glTF | game prop";caption.position=Vector2(24,root.size.y-40);root.add_child(caption)
    for i in 5:await process_frame;await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_png(output)
    print("DAGGER_ASSET_CAPTURE_DONE");quit()
