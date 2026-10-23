extends SceneTree
## Software render fixture, not a full-game/target-GPU performance run.
const Fixtures=preload("res://tests/verify_fps_director.gd")
const Director=preload("res://scripts/fps/fps_director.gd")
class KnifeWeapon:
    extends Fixtures.FakeWeapon
    var contacts=[]
    func commit_knife_hit(stage:int,token:String) -> bool:
        contacts.append({"stage":stage,"token":token})
        return true
func _initialize() -> void:call_deferred("run")
func run() -> void:
    var output=OS.get_environment("CQB_KNIFE_CAPTURE_DIR")
    if output.is_empty() or DisplayServer.get_name()=="headless":quit(1);return
    DirAccess.make_dir_recursive_absolute(output)
    var world=Node3D.new();root.add_child(world)
    var wm=Fixtures.FakeWm.new();world.add_child(wm)
    var player=Fixtures.FakePlayer.new();world.add_child(player)
    var rig=Fixtures.FakeRig.new();world.add_child(rig)
    rig.vm_cam.current=true;rig.vm_cam.near=.01;rig.vm_cam.cull_mask=1<<9
    var env=WorldEnvironment.new();env.environment=Environment.new()
    env.environment.background_mode=Environment.BG_COLOR;env.environment.background_color=Color("2b343b")
    env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color=Color(.8,.84,.9);env.environment.ambient_light_energy=.7;world.add_child(env)
    var light=OmniLight3D.new();light.position=Vector3(0,.2,.3);light.omni_range=4;light.light_energy=1.8;light.light_cull_mask=1<<9;world.add_child(light)
    var sun=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-35,-30,0);sun.light_energy=1.6;sun.light_cull_mask=1<<9;world.add_child(sun)
    var gun=Fixtures.FakeWeapon.new();gun.data.model_kind="pistol";wm.add_child(gun);wm.weapons.append(gun)
    var knife=KnifeWeapon.new();knife.data.model_kind="knife";knife.ammo_in_mag=0;wm.add_child(knife);wm.weapons.append(knife)
    var d=Director.new();wm.add_child(d);var inputs={}
    d.input_source=func(a:String)->bool:return bool(inputs.get(a,false))
    if not d.setup(wm,player,rig):quit(1);return
    wm.director=d;wm.current_index=1;d.on_weapon_changed()
    var title=Label.new();title.position=Vector2(24,20);title.add_theme_font_size_override("font_size",24);root.add_child(title)
    var note=Label.new();note.position=Vector2(24,root.size.y-35);note.text="Godot 4.7.2 | V4 + Director/FSM | fake inventory/contact backend | software QA";root.add_child(note)
    var stages=[];var contacts=[]
    d.sm.event_emitted.connect(func(n,data):
        if n==&"marker" and data.marker==&"knife_hit":contacts.append(data.stage))
    var short=OS.get_environment("CQB_KNIFE_STILL")=="1"
    var stride=2 if OS.get_environment("CQB_KNIFE_SLOW")=="1" else 4
    var count=0
    for frame in (90 if short else 660):
        if frame==90:inputs.fire=true
        if frame==93:inputs.fire=false
        if frame==108:inputs.fire=true
        if frame==111:inputs.fire=false
        if frame==138:inputs.fire=true
        if frame==141:inputs.fire=false
        if frame==228:d.sm.request(&"inspect")
        if frame==345:player.velocity=Vector3(0,0,-3)
        if frame==387:player._sprinting=true
        if frame==429:player._sprinting=false;player.velocity=Vector3.ZERO
        if frame==450:d.try_switch(0)
        if frame==513:d.try_switch(1)
        if frame==576:d.sm.request(&"interact")
        if frame==624:d.set_dead(true)
        d.tick(1.0/60)
        var snap=d.sm.snapshot()
        if int(snap.action)==6 and not stages.has(int(snap.combo_stage)):stages.append(int(snap.combo_stage))
        if short and frame!=80:continue
        if not short and frame%stride!=0:continue
        title.text="DAGGER / "+({1:"WIDE LEFT SLASH",2:"WIDE RIGHT SLASH",3:"FORWARD THRUST"}.get(int(snap.combo_stage),"COMBO") if int(snap.action)==6 else {0:"READY",1:"DRAW",2:"HOLSTER",8:"INTERACT",9:"INSPECT"}.get(int(snap.action),"MOVEMENT"))
        if player._sprinting:title.text="DAGGER / SPRINT"
        if bool(snap.get("dead",false)):title.text="DAGGER / DEATH / CANCEL"
        for warmup in 3:await process_frame;await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_png(output+"/frame-%04d.png"%count);count+=1
    print("KNIFE_CAPTURE frames=",count," STAGES=",stages," MARKERS=",contacts," BACKEND=",knife.contacts)
    var ok=short or (stages==[1,2,3] and contacts==[1,2,3] and knife.contacts.size()==3 and wm.swaps==[0,1])
    world.queue_free();await process_frame;quit(0 if ok else 1)
