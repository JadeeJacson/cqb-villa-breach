extends SceneTree
## Render-only integration fixture. Real director, V4 meshes and FSM; fake ammo/ballistics.
## CQB_ARMS_SEQUENCE_DIR must point OUTSIDE the repository. Not a gameplay acceptance run.
const Fixtures=preload("res://tests/verify_fps_director.gd")
const Director=preload("res://scripts/fps/fps_director.gd")
func _initialize() -> void:call_deferred("run")
func run() -> void:
    var output=OS.get_environment("CQB_ARMS_SEQUENCE_DIR")
    if output.is_empty() or output.begins_with(ProjectSettings.globalize_path("res://")) or DisplayServer.get_name()=="headless":
        push_error("Set CQB_ARMS_SEQUENCE_DIR outside the project and use a graphical renderer.");quit(1);return
    DirAccess.make_dir_recursive_absolute(output)
    var world=Node3D.new();root.add_child(world)
    var wm=Fixtures.FakeWm.new();world.add_child(wm)
    var player=Fixtures.FakePlayer.new();world.add_child(player)
    var rig=Fixtures.FakeRig.new();world.add_child(rig)
    rig.vm_cam.current=true;rig.vm_cam.near=0.01;rig.vm_cam.cull_mask=1<<9
    var env=WorldEnvironment.new();env.environment=Environment.new()
    env.environment.background_mode=Environment.BG_COLOR;env.environment.background_color=Color(0.18,0.21,0.24)
    env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color=Color(0.8,0.84,0.9);env.environment.ambient_light_energy=0.7;world.add_child(env)
    var light=OmniLight3D.new();light.position=Vector3(0,0.2,0.3);light.omni_range=4
    light.light_energy=1.8;light.layers=1<<9;light.light_cull_mask=1<<9;world.add_child(light)
    var sun=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-35,-30,0)
    sun.light_energy=1.6;sun.layers=1<<9;sun.light_cull_mask=1<<9;world.add_child(sun)
    for kind in ["rifle","pistol"]:
        var w=Fixtures.FakeWeapon.new();w.data.model_kind=kind
        if kind=="pistol":w.data.auto_fire=false;w.data.mag_size=17;w.ammo_in_mag=17;w.mags.assign([17,17,17])
        wm.add_child(w);wm.weapons.append(w)
    var director=Director.new();wm.add_child(director)
    var input={}
    director.input_source=func(a:String)->bool:return bool(input.get(a,false))
    if not director.setup(wm,player,rig):quit(1);return
    wm.director=director;wm.current_index=1;director.on_weapon_changed()
    var title=Label.new();title.position=Vector2(24,20);title.add_theme_font_size_override("font_size",22);root.add_child(title)
    var note=Label.new();note.position=Vector2(24,root.size.y-38)
    note.text="Godot 4.7.2 | real V4 + Director | fake inventory/ballistics | software QA, not target GPU"
    note.add_theme_font_size_override("font_size",14);root.add_child(note)
    # Focused Director/FSM review: pistol ADS/empty/tactical reload, then AK ADS/reload.
    for warmup in 3:await process_frame;await RenderingServer.frame_post_draw
    var exercised=[]
    var capture_failed=false
    var clip=0
    for frame in 900:
        var t=frame/60.0
        if frame==84:input.aim=true
        if frame==180:input.aim=false
        if frame==198:wm.weapons[1].ammo_in_mag=0;director.sm.request(&"reload")
        if frame==360:wm.weapons[1].ammo_in_mag=9;director.sm.request(&"reload")
        if frame==510:director.try_switch(0)
        if frame==564:input.aim=true
        if frame==660:input.aim=false
        if frame==684:wm.weapons[0].ammo_in_mag=9;director.sm.request(&"reload")
        director.tick(1.0/60)
        if frame in [130,240,400,600,715]:
            var snap=director.sm.snapshot()
            var expected=5 if frame==240 else (4 if frame in [400,715] else 0)
            var ok=int(snap.action)==expected and (float(snap.ads)>0.9 if frame in [130,600] else true)
            exercised.append({"frame":frame,"action":snap.action,"ads":snap.ads,"ok":ok})
            if not ok:capture_failed=true
        if frame%4!=0:continue
        var label="PISTOL / DRAW / HIP"
        if t>=1.4:label="PISTOL / ADS / LOWER ELBOW"
        if t>=3.0:label="PISTOL / RETURN TO HIP"
        if t>=3.3:label="PISTOL / EMPTY RELOAD / SLIDE RELEASE"
        if t>=6.0:label="PISTOL / TACTICAL RELOAD"
        if t>=8.5:label="SWITCH TO AK"
        if t>=9.4:label="AK / ADS / LOWER ELBOW"
        if t>=11.0:label="AK / RETURN TO HIP"
        if t>=11.4:label="AK / RELOAD / REDUCED WRIST TURN"
        title.text="ARMS REVISION 3 / "+label
        await process_frame;await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_png(output+"/frame-%04d.png"%clip);clip+=1
    var report=FileAccess.open(output+"/states.json",FileAccess.WRITE)
    report.store_string(JSON.stringify(exercised,"  ")+"\n");report.close()
    print("ARMS_CAPTURE_DONE frames=",clip," state_checks=",exercised," failed=",capture_failed)
    quit(1 if capture_failed else 0)
