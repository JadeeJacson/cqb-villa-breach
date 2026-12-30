extends SceneTree
const Fixture=preload("res://tests/ar/ar_fps_fixture.gd")
const A=preload("res://scripts/fps/core/fps_state_machine.gd").Action
func _initialize()->void:call_deferred("run")
func run()->void:
    var helper:=Fixture.new();root.add_child(helper)
    var r:Dictionary=helper.make()
    var cam:Camera3D=r.rig.vm_cam;cam.near=.01;cam.cull_mask=1<<9;cam.current=true;cam.fov=75
    var env:=WorldEnvironment.new();var e:=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color(.07,.085,.11);e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color(.75,.82,1);e.ambient_light_energy=.7;env.environment=e;root.add_child(env)
    for pos in [Vector3(-.5,.6,.5),Vector3(.5,.3,-.4)]:
        var light:=OmniLight3D.new();light.position=pos;light.light_energy=2.3;light.omni_range=3;light.layers=1<<9;light.light_cull_mask=1<<9;root.add_child(light)
    var args:=OS.get_cmdline_user_args();var output:=args[0] if args.size()>0 else "user://ar-review"
    DirAccess.make_dir_recursive_absolute(output)
    var cases:={"hip":{"action":A.NONE,"ads":0},"ads":{"action":A.NONE,"ads":1},"reach":{"action":A.RELOAD_TAC,"action_p":.10},"mag_out":{"action":A.RELOAD_TAC,"action_p":.25},"draw":{"action":A.RELOAD_TAC,"action_p":.45},"seat":{"action":A.RELOAD_TAC,"action_p":.80},"charge":{"action":A.RELOAD_EMPTY,"action_p":.86},"sprint":{"action":A.NONE,"sprint_w":1.0},"inspect":{"action":A.INSPECT,"action_p":.4}}
    for id in ["sq01_frameless","sq02_thinframe","none"]:
        if not r.view.select_optic(id):quit(1);return
        r.view.camera=cam
        for label in cases:
            var snap:Dictionary=cases[label].duplicate();snap.action_t=.5
            r.d.pipe.reset(true)
            for i in 30:r.view.transform=r.d.pipe.step(1./120,snap,{"speed":4 if label=="sprint" else 0})
            r.view.sync_fps_snapshot(snap,0)
            await process_frame;await process_frame;await RenderingServer.frame_post_draw
            root.get_texture().get_image().save_png(output+"/"+id+"_"+label+".png")
    print("AR_RENDER_DONE IK failures ",r.view.solver_failures)
    var failed:bool=not r.view.solver_failures.is_empty();helper.dispose(r);quit(1 if failed else 0)
