extends SceneTree
func _initialize():call_deferred("run")
func run():
    root.size=Vector2i(1280,720)
    var output=OS.get_environment("CQB_ARMS_CAPTURE_DIR")
    if output.is_empty() or output.begins_with(ProjectSettings.globalize_path("res://")) or DisplayServer.get_name()=="headless":
        push_error("Set CQB_ARMS_CAPTURE_DIR outside project; use a graphical renderer.");quit(1);return
    DirAccess.make_dir_recursive_absolute(output)
    var cam=Camera3D.new();cam.near=.005;cam.cull_mask=1<<9;root.add_child(cam);cam.current=true
    var env=WorldEnvironment.new();env.environment=Environment.new();env.environment.background_mode=Environment.BG_COLOR;env.environment.background_color=Color(.18,.21,.24);env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.environment.ambient_light_color=Color(.8,.84,.9);env.environment.ambient_light_energy=.7;root.add_child(env)
    var sun=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-35,-30,0);sun.layers=1<<9;sun.light_cull_mask=1<<9;sun.light_energy=1.6;root.add_child(sun)
    var title=Label.new();title.position=Vector2(24,20);title.add_theme_font_size_override("font_size",22);root.add_child(title)
    for row in [["pistol","res://scripts/fps/pistol/fps_pistol_view.gd"],["ak","res://scripts/fps/ak/fps_ak_v4_view.gd"]]:
        var v=load(row[1]).new();v.camera=cam;v.automatic=false;root.add_child(v);cam.fov=68 if str(row[0]).begins_with("pistol") else 75
        for pose in [["ads",0,0.0,1.0],["mag",5,1.0,0.0],["release",5,1.74,0.0]]:
            if str(row[0]).begins_with("pistol"):v.sync_state(0,{"action":pose[1],"action_t":pose[2],"action_p":pose[2]/2.14,"ads":pose[3]},17)
            elif pose[0]=="ads":v.sample(1.0)
            else:v.reset_demo();v.sample(0);v._drive_to(pose[2])
            title.text=str(row[0])+" / "+pose[0]+" | controlled view-only software QA, not full game"
            for warmup in 3:await process_frame;await RenderingServer.frame_post_draw
            root.get_texture().get_image().save_png(output+"/"+row[0]+"-"+pose[0]+".png")
            var elbow=v.IK.world(v.skeleton,v.skeleton.find_bone("lowerarm01.L")).origin
            print(row[0]," ",pose[0]," elbow=",elbow," contact=",v.contact_error," failures=",v.solver_failures)
        v.queue_free();await process_frame
    quit()
