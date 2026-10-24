extends SceneTree
## Controlled real-view framing and glove closeups, not full gameplay acceptance.
func _initialize():call_deferred("run")
func run():
    root.size=Vector2i(1280,720)
    var output=OS.get_environment("CQB_FPS_FRAMING_DIR").simplify_path()
    var project=ProjectSettings.globalize_path("res://").simplify_path().trim_suffix("/")
    if not output.is_absolute_path() or output==project or output.begins_with(project+"/"):
        push_error("CQB_FPS_FRAMING_DIR must be an absolute directory outside the project");quit(1);return
    DirAccess.make_dir_recursive_absolute(output)
    var cam=Camera3D.new();cam.near=0.005;cam.cull_mask=1<<9;root.add_child(cam);cam.current=true
    var env=WorldEnvironment.new();env.environment=Environment.new();env.environment.background_mode=Environment.BG_COLOR;env.environment.background_color=Color(0.18,0.21,0.24);env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.environment.ambient_light_color=Color(0.8,0.84,0.9);env.environment.ambient_light_energy=0.7;root.add_child(env)
    var sun=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-35,-30,0);sun.layers=1<<9;sun.light_cull_mask=1<<9;sun.light_energy=1.6;root.add_child(sun)
    var fill=OmniLight3D.new();fill.position=Vector3(0,0.2,0.3);fill.omni_range=4;fill.light_energy=1.8;fill.layers=1<<9;fill.light_cull_mask=1<<9;root.add_child(fill)
    var title=Label.new();title.position=Vector2(24,20);title.add_theme_font_size_override("font_size",22);root.add_child(title)
    var note=Label.new();note.position=Vector2(24,680);note.text="Godot 4.7.2 | controlled view-only framing | software render, not full game";root.add_child(note)
    for row in [["pistol","res://scripts/fps/pistol/fps_pistol_view.gd",68],["ak","res://scripts/fps/ak/fps_ak_v4_view.gd",75]]:
        var v=load(row[1]).new();v.camera=cam;v.automatic=false;root.add_child(v);cam.fov=row[2]
        for pose in [["hip",0.0],["ads",1.0]]:
            v.sample(pose[1]);title.text=str(row[0])+" / "+pose[0]
            for warmup in 3:
                await process_frame;await RenderingServer.frame_post_draw
            root.get_texture().get_image().save_png(output+"/"+row[0]+"-"+pose[0]+".png")
            print(row[0]," ",pose[0]," errors=",v.contact_error," failures=",v.solver_failures)
        if row[0]=="pistol":
            v.sample(0);cam.fov=45
            for angle in [["grip-right",Vector3(.32,.06,.22)],["grip-back",Vector3(.12,-.005,.35)],["grip-left",Vector3(-.32,.04,.18)]]:
                cam.position=v.weapon.to_global(angle[1]);cam.look_at(v.weapon.to_global(Vector3(0,-.05,.015)))
                title.text="PISTOL / "+angle[0]
                for warmup in 3:
                    await process_frame;await RenderingServer.frame_post_draw
                root.get_texture().get_image().save_png(output+"/"+angle[0]+".png")
            cam.transform=Transform3D.IDENTITY
        v.queue_free();await process_frame
    quit()
