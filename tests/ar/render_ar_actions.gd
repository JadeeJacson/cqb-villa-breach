extends SceneTree
const Fixture=preload("res://tests/ar/ar_fps_fixture.gd")
const A=preload("res://scripts/fps/core/fps_state_machine.gd").Action
func _initialize()->void:call_deferred("run")
func run()->void:
    var helper:=Fixture.new();root.add_child(helper)
    var r:Dictionary=helper.make()
    var cam:Camera3D=r.rig.vm_cam;cam.near=0.01;cam.cull_mask=1<<9;cam.current=true
    var env:=WorldEnvironment.new();var e:=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color(0.13,0.16,0.20);e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color(0.75,0.82,1);e.ambient_light_energy=0.7;env.environment=e;root.add_child(env)
    for cfg in [[Vector3(-0.5,0.6,0.5),2.5],[Vector3(0.5,0.3,-0.4),2.0]]:
        var light:=OmniLight3D.new();light.position=cfg[0];light.light_energy=cfg[1];light.omni_range=3;light.layers=1<<9;light.light_cull_mask=1<<9;root.add_child(light)
    var canvas:=CanvasLayer.new();root.add_child(canvas)
    var title:=Label.new();title.position=Vector2(32,24);title.add_theme_font_size_override("font_size",24);title.text="AR LONG-RAIL  /  FPS ACTION PASS";canvas.add_child(title)
    var label:=Label.new();label.position=Vector2(32,65);label.add_theme_font_size_override("font_size",17);canvas.add_child(label)
    var foot:=Label.new();foot.position=Vector2(32,764);foot.add_theme_font_size_override("font_size",13);foot.text="GODOT 4.7.2  /  REAL DIRECTOR + V4 HANDS  /  AMMO FIXTURE — NOT FULL-LEVEL ACCEPTANCE";canvas.add_child(foot)
    var args:=OS.get_cmdline_user_args();var output:=args[0] if args.size()>0 else "/data/ar-action-frames"
    DirAccess.make_dir_recursive_absolute(output)
    for frame in 330:
        match frame:
            30:r.input.aim=true
            60:r.input.fire=true
            72:r.input.fire=false
            78:r.input.aim=false
            90:r.weapon.ammo_in_mag=7;r.d.sm.request(&"reload")
            156:r.weapon.ammo_in_mag=0;r.d.sm.request(&"reload")
            225:r.player._sprinting=true;r.player.velocity=Vector3(0,0,-4)
            255:r.player._sprinting=false;r.player.velocity=Vector3.ZERO
            282:r.d.try_switch(1)
            297:r.wm._commit_switch(0)
        helper.step(r,1.0/30,1.0/120)
        var snap:Dictionary=r.d.sm.snapshot()
        label.text="%s  /  %02d rounds (fixture)"%[A.keys()[int(snap.action)].replace("_"," "),r.weapon.ammo_in_mag]
        if r.player._sprinting:label.text="SPRINT / LOW READY"
        await process_frame;await process_frame;await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_png(output+"/%04d.png"%frame)
    print("MOVIE IK FAILURES ",r.view.solver_failures.slice(0,5))
    var failed:bool=not r.view.solver_failures.is_empty()
    helper.dispose(r);quit(1 if failed else 0)
