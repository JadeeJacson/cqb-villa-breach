extends SceneTree
## Real Godot close-up renders of the first-person hands for visual defect review.
## Inspection cameras only; never used by the lab or production. Env: CQB_HAND_DIR, CQB_HAND_TAG,
## optional CQB_HAND_VIEW (view script; default stage-2 fps_ak_view.gd).
var view
var cam: Camera3D
func _initialize() -> void:call_deferred("run")
func run() -> void:
    var dir=OS.get_environment("CQB_HAND_DIR");DirAccess.make_dir_recursive_absolute(dir)
    var tag=OS.get_environment("CQB_HAND_TAG")
    var env=WorldEnvironment.new();var e=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color("81909a");e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color("bccbd2");e.ambient_light_energy=.45;e.tonemap_mode=Environment.TONE_MAPPER_ACES;env.environment=e;root.add_child(env)
    var key=DirectionalLight3D.new();key.rotation_degrees=Vector3(-40,-25,0);key.light_energy=1.0;key.light_cull_mask=0xFFFFF;root.add_child(key)
    var fill=DirectionalLight3D.new();fill.rotation_degrees=Vector3(-10,150,0);fill.light_energy=.45;fill.light_cull_mask=0xFFFFF;root.add_child(fill)
    var eye=Node3D.new();eye.position=Vector3(0,1.62,0);root.add_child(eye)
    var view_path=OS.get_environment("CQB_HAND_VIEW") if not OS.get_environment("CQB_HAND_VIEW").is_empty() else "res://scripts/fps/ak/fps_ak_view.gd"
    view=load(view_path).new();view.automatic=false;eye.add_child(view)
    var vm=Camera3D.new();vm.fov=75;vm.near=.01;eye.add_child(vm);view.camera=vm
    cam=Camera3D.new();cam.fov=38;cam.near=.005;cam.cull_mask=0xFFFFF;root.add_child(cam);cam.make_current()
    var shots=[]
    var extra=OS.get_environment("CQB_HAND_SAMPLER")
    for amount in [0.0,1.0]:
        view.sample(amount)
        for side in ["R","L"]:
            var c: Vector3=view.skeleton.global_transform*view.skeleton.get_bone_global_pose(view.skeleton.find_bone("wrist."+side)).origin
            var hand: Vector3=view.skeleton.global_transform*view.skeleton.get_bone_global_pose(view.skeleton.find_bone("finger3-1."+side)).origin
            var focus=(c+hand)*.5
            var dirs={"top":Vector3(0,1,.25),"out":Vector3(1 if side=="R" else -1,.25,0),"in":Vector3(-1 if side=="R" else 1,.15,-.2),"under":Vector3(0,-1,.3),"front":Vector3(.2,.15,-1)}
            for k in dirs:
                cam.global_position=focus+dirs[k].normalized()*.34
                cam.look_at(focus,Vector3.UP if absf(dirs[k].normalized().y)<.95 else Vector3.FORWARD)
                await process_frame;await RenderingServer.frame_post_draw;await RenderingServer.frame_post_draw
                var name="%s-%s-%s-%s.png"%[tag,"ads" if amount==1.0 else "hip",side,k]
                root.get_texture().get_image().save_png(dir+"/"+name);shots.append(name)
    print("HAND_CLOSEUPS_DONE ",shots.size())
    quit(0)
