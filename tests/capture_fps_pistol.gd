extends SceneTree
## Render-only integration fixture. Real director, V4 meshes and FSM; fake ammo/ballistics.
## CQB_PISTOL_CAPTURE_DIR must point OUTSIDE the repository. Not a gameplay acceptance run.
const Fixtures=preload("res://tests/verify_fps_director.gd")
const Director=preload("res://scripts/fps/fps_director.gd")
func _initialize() -> void:call_deferred("run")
func run() -> void:
    var output=OS.get_environment("CQB_PISTOL_CAPTURE_DIR")
    if output.is_empty() or DisplayServer.get_name()=="headless":
        push_error("Set CQB_PISTOL_CAPTURE_DIR outside the project and use a graphical renderer.");quit(1);return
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
    var clip=0
    for frame in 960:
        var t=frame/60.0
        if frame==84:input.aim=true
        if frame==120:input.fire=true
        if frame==126:input.fire=false
        if frame==138:input.aim=false
        if frame==150:wm.weapons[1].ammo_in_mag=1;input.fire=true
        if frame==156:input.fire=false
        if frame==180:director.sm.request(&"reload")
        if frame==336:wm.weapons[1].ammo_in_mag=9;director.sm.request(&"reload")
        if frame==468:director.sm.request(&"inspect")
        if frame==636:director._request_throw("frag")
        if frame==696:director.sm.request(&"interact")
        if frame==744:director.on_melee()
        if frame==792:director.try_switch(0)
        if frame==840:director.try_switch(1)
        if frame==900:director.set_dead(true)
        if frame==924:director.set_dead(false)
        director.tick(1.0/60)
        if frame%4!=0:continue
        var label="DRAW / HIP"
        if t>=1.4:label="ADS / FIRE / LAST ROUND LOCK"
        if t>=3.0:label="EMPTY RELOAD / SLIDE RELEASE"
        if t>=5.6:label="TACTICAL RELOAD"
        if t>=7.8:label="INSPECT"
        if t>=10.6:label="SUPPORT-HAND THROW"
        if t>=11.6:label="INTERACT"
        if t>=12.4:label="MELEE"
        if t>=13.2:label="HOLSTER / SWITCH / DRAW"
        if t>=15.0:label="DEATH / RE-ENTER"
        title.text="PISTOL FPS / "+label
        await process_frame;await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_png(output+"/frame-%04d.png"%clip);clip+=1
    print("PISTOL_CAPTURE_DONE frames=",clip)
    quit(0)
