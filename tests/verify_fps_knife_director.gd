extends SceneTree
## Real director, V4 view and FSM. Fake inventory/backend; physics is tested separately.
const Fixtures=preload("res://tests/verify_fps_director.gd")
const Director=preload("res://scripts/fps/fps_director.gd")
const Data=preload("res://scripts/weapons/weapon_data.gd")
class KnifeWeapon:
    extends Fixtures.FakeWeapon
    var hits=[]
    func commit_knife_hit(stage:int,token:String) -> bool:
        hits.append({"stage":stage,"token":token})
        return true
var checks=0
var failed=0
func check(ok:bool,msg:String) -> void:
    checks+=1
    if not ok:failed+=1;push_error(msg)
func _initialize() -> void:call_deferred("run")
func run() -> void:
    check(Data.SLOT_COUNT==3,"original loadout remains three gun slots")
    var data=Data.make_knife()
    check(data.model_kind=="knife" and data.mag_size==0 and data.reserve==0,"knife data, not a gun")
    var world=Node3D.new();root.add_child(world)
    var wm=Fixtures.FakeWm.new();world.add_child(wm)
    var player=Fixtures.FakePlayer.new();world.add_child(player)
    var rig=Fixtures.FakeRig.new();world.add_child(rig)
    var pistol=Fixtures.FakeWeapon.new();pistol.data.model_kind="pistol"
    wm.add_child(pistol);wm.weapons.append(pistol)
    var knife=KnifeWeapon.new();knife.data.model_kind="knife";knife.ammo_in_mag=0
    wm.add_child(knife);wm.weapons.append(knife)
    var legacy=Fixtures.FakeWeapon.new();legacy.data.model_kind="shotgun"
    wm.add_child(legacy);wm.weapons.append(legacy)
    var d=Director.new();wm.add_child(d)
    var inputs={};var sounds=[]
    d.input_source=func(a:String)->bool:return bool(inputs.get(a,false))
    d.sfx=func(key,db,pitch):sounds.append(key)
    check(d.setup(wm,player,rig),"setup pistol + knife")
    wm.director=d;wm.current_index=1;d.on_weapon_changed()
    check(d.is_managed() and d.has_slot(1),"knife managed")
    check(d.fx==null and d.suppressor==null,"knife has no gun FX")
    check(d.view.weapon.find_child("FpsEjectPortFallback",true,false)==null,"no phantom ejection port")
    for i in 60:d.tick(1.0/60)
    if not InputMap.has_action("inspect_weapon"):InputMap.add_action("inspect_weapon")
    var inspect_event=InputEventAction.new();inspect_event.action="inspect_weapon";inspect_event.pressed=true
    check(d.handle_input(inspect_event),"inspect input consumed")
    check(d.sm.action==9,"inspect action starts from player input")
    inputs.aim=true;d.tick(1.0/60);inputs.aim=false
    check(d.sm.action==9 and d.sm.ads==0,"knife right click does not cancel inspect or zoom")
    check(d.on_melee(),"melee consumes knife input")
    for i in 12:d.tick(1.0/60)
    check(knife.hits.size()==1,"only contact marker deals hit")
    d.on_melee();d.on_melee() # Repeated requests buffer only ONE next stage.
    for i in 30:d.tick(1.0/60)
    d.on_melee()
    for i in 70:d.tick(1.0/60)
    check(knife.hits.size()==3,"exactly three committed contacts")
    check(knife.ammo_in_mag==0 and knife.shots==0,"no ammo or bullet consumption")
    check(not sounds.has("dry_fire"),"no dry fire")
    check(not d.sm.request(&"reload"),"R does not reload a knife")
    d.on_melee();for i in 5:d.tick(1.0/60)
    d.try_switch(0);for i in 60:d.tick(1.0/60)
    check(wm.current_index==0 and knife.hits.size()==3,"switch cancels windup, no ghost hit")
    d.try_switch(1);for i in 60:d.tick(1.0/60)
    d.on_melee();for i in 45:d.tick(1.0/60)
    check(knife.hits.size()==4,"re-entry hit accepted")
    check(knife.hits[3].token!=knife.hits[0].token,"tokens unique across switch re-entry")
    d.on_melee();for i in 5:d.tick(1.0/60)
    d.set_dead(true);for i in 60:d.tick(1.0/60)
    check(knife.hits.size()==4,"death cancels before contact")
    d.set_dead(false);for i in 60:d.tick(1.0/60)
    d.on_melee();for i in 45:d.tick(1.0/60)
    check(knife.hits.size()==5,"revive clears combo")
    d.try_switch(2);for i in 60:d.tick(1.0/60)
    check(not d.is_managed() and wm.current_index==2,"unmanaged gun fallback works")
    d.on_weapon_changed()
    print("KNIFE_DIRECTOR_CHECKS=",checks," FAILED=",failed," HITS=",knife.hits)
    world.queue_free();await process_frame;quit(1 if failed else 0)
