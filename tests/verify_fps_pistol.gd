extends SceneTree
## Targeted fixture: real V4 mesh/pistol + real Director/FSM, fake inventory/ballistics.
const View=preload("res://scripts/fps/pistol/fps_pistol_view.gd")
const Profile=preload("res://scripts/fps/pistol/fps_pistol_profile.gd")
const Legacy=preload("res://tests/verify_fps_director.gd")
const Director=preload("res://scripts/fps/fps_director.gd")
const FakeView=preload("res://tests/fps_fake_view.gd")
class ReleaseWm:
    extends Legacy.FakeWm
    var released:Array=[]
    func _release_throw(kind:String) -> bool:
        released.append(kind)
        if kind=="flash":flash_count-=1
        else:frag_count-=1
        return true
var checks=0
var failed=0
func check(ok:bool,label:String) -> void:
    checks+=1
    if not ok:failed+=1;print("[PISTOL] FAIL ",label)
func _initialize() -> void:call_deferred("run")
func run() -> void:
    var world=Node3D.new();root.add_child(world)
    var cam=Camera3D.new();world.add_child(cam)
    var v=View.new();v.camera=cam;world.add_child(v)
    check(v.failure=="","real asset and V4 rig assembly")
    if v.failure!="":quit(1);return
    check(v.set_optic("none"),"no optic")
    check(v.set_optic("sq02_thinframe"),"shared optic identity installation")
    check(v.optic.transform.is_equal_approx(Transform3D.IDENTITY),"optic no hidden offset")
    check(not v.set_optic("unknown"),"invalid attachment rejected")
    check(v.optic_id=="sq02_thinframe" and is_instance_valid(v.optic),"rejected optic preserves current attachment")
    var socket=v.Shared.find_named(v.weapon,"WPN_OpticSocket")
    var socket_parent=socket.get_parent();socket_parent.remove_child(socket)
    check(not v.set_optic("sq02_thinframe"),"missing socket rejected")
    socket_parent.add_child(socket)
    check(v.set_optic("none"),"socket restored/no optic")
    v.enter(1);v.confirmed_shot(0);v.sync_state(0.04,snap(3,0.04,0),0)
    check(v.components.locked and not v.fire_ready(),"last shot locks")
    check(v.slide.position.z>0.03,"slide visible rear travel")
    check(v.Shared.find_named(v.weapon,"WPN_Trigger").rotation.x< -0.05,"trigger and finger react even with feel layer off")
    var held_slide=v.slide.position
    v.sync_state(-1,snap(0,0,0),0)
    check(v.slide.position.is_equal_approx(held_slide),"negative delta rejected")
    v.begin_reload(true);v.marker("slide_release",0)
    check(v.components.locked,"release before commit rejected")
    v.begin_reload(true);v.commit_reload(17);v.cancel_action(true);v.enter(17)
    check(v.components.locked and v.needs_release,"committed interruption survives switch")
    for i in 30:v.sync_state(1.0/60,snap(0,0,0),17)
    check(not v.components.locked and v.fire_ready(),"visible release recovery finishes")
    v.enter(0);v.begin_reload(true);v.commit_reload(17);v.marker("slide_release",17)
    check(not v.components.locked,"committed release accepted")
    v.sync_state(0.2,snap(0,0,0),17)
    check(v.slide.position.is_zero_approx(),"release returns slide to rest")
    v.enter(17);v.begin_reload(false);v.sync_state(0.5,snap(4,0.5,0),17);v.cancel_action(false)
    check(v.magazine.visible and not v.spare.visible,"precommit cancel restores visible magazine ownership")
    v.sync_state(0.2,snap(0,0,0),17)
    check(v.magazine.transform.is_equal_approx(v.seated_transform),"cancel settles magazine at authored seat")
    var max_error=0.0
    v.solver_failures.clear()
    var actions={0:0.5,1:0.36,2:0.22,3:0.16,4:1.82,5:2.14,6:0.45,7:0.85,8:0.5,9:2.6}
    for a in actions:
        if a in [4,5]:v.begin_reload(a==5)
        for i in range(1,31):
            var t=float(actions[a])*i/30.0
            v.sync_state(float(actions[a])/30.0,snap(a,t,0.0,float(actions[a])),17)
            max_error=maxf(max_error,maxf(v.contact_error.R,v.contact_error.L))
            check(v.weapon.transform.is_finite(),"finite weapon action %d frame %d"%[a,i])
        v.cancel_action(false)
    print("[PISTOL] max wrist target error=",max_error," IK failures=",v.solver_failures)
    check(max_error<0.002,"all action wrist targets under 2mm")
    check(v.solver_failures.is_empty(),"all action targets reachable")
    for b in v.skeleton.get_bone_count():
        check(v.skeleton.get_bone_pose_position(b).is_equal_approx(v.baseline_positions[b]),"bone position immutable %d"%b)
        check(v.skeleton.get_bone_pose_scale(b).is_equal_approx(v.baseline_scales[b]),"bone scale immutable %d"%b)
    v.enter(17)
    for fov in [55.0,68.0,80.0]:
        cam.fov=fov
        for ads in [0.0,0.5,1.0]:
            v.sync_state(0.2,snap(0,0,ads),17)
            var muzzle=v.Shared.find_named(v.weapon,"WPN_Muzzle")
            var port=v.Shared.find_named(v.weapon,"WPN_EjectionPort")
            var old=v.global_transform
            var local_m=v.to_local(muzzle.global_position)
            var local_e=v.to_local(port.global_position)
            v.transform=Transform3D(Basis.from_euler(Vector3(0.2,0.3,-0.1)),Vector3(1,2,3))
            check(v.to_local(muzzle.global_position).is_equal_approx(local_m),"muzzle follows body")
            check(v.to_local(port.global_position).is_equal_approx(local_e),"ejection follows body")
            v.global_transform=old
    for hz in [30,60,120,240]:
        var m=v.Motion.new();m.shot(0)
        for frame in hz:m.advance(1.0/hz)
        check(m.locked and m.sample().slide.z>0.03,"last-round lock %dHz"%hz)
        check(not m.release_slide(17,false),"uncommitted release rejected %dHz"%hz)
        m.release_slide(17,true)
        for frame in hz:m.advance(1.0/hz)
        check(not m.locked and m.sample().slide.is_zero_approx(),"release end %dHz"%hz)
    test_director(world)
    test_director(world,true)
    print("[PISTOL] checks=%d failed=%d"%[checks,failed])
    quit(1 if failed else 0)
func snap(a:int,t:float,ads:float,dur:float=2.14) -> Dictionary:
    return {"action":a,"action_t":t,"action_p":clampf(t/dur,0,1),"ads":ads}
func test_director(world:Node,real_rifle:bool=false) -> void:
    var wm=ReleaseWm.new();world.add_child(wm)
    var player=Legacy.FakePlayer.new();world.add_child(player)
    var rig=Legacy.FakeRig.new();world.add_child(rig)
    for kind in ["rifle","pistol","shotgun"]:
        var w=Legacy.FakeWeapon.new();w.data.model_kind=kind
        if kind=="pistol":w.data.auto_fire=false;w.data.mag_size=17;w.ammo_in_mag=17;w.mags.assign([17,17])
        wm.add_child(w);wm.weapons.append(w)
    var director=Director.new();wm.add_child(director)
    var input={}
    director.input_source=func(a:String)->bool:return bool(input.get(a,false))
    var assembled=director.setup(wm,player,rig) if real_rifle else director.setup(wm,player,rig,func():return FakeView.new(),func():return View.new())
    check(assembled,"director assembly caches rifle and pistol real_rifle="+str(real_rifle))
    director.set_gdq(real_rifle);wm.director=director
    wm.current_index=1;director.on_weapon_changed()
    check(director.is_managed() and director.slot==1,"pistol managed slot")
    var baked := real_rifle and OS.get_environment("CQB_PISTOL_V4") != "1"
    check(director.view.get_script().resource_path == (Director.PISTOL_VIEW_PATH if baked else Director.PISTOL_V4_PATH),"production / fallback pistol route")
    check(rig.vm_cam.fov==Profile.Frame.VM_FOV and rig.vm_cam.fov==75.0,"pistol FOV follows the common frame")
    check(director._bolt==null,"no duplicate slide writer")
    check(director.pipe.presentation_poses.has("throw"),"pistol pose override lives in sole pipeline")
    for i in 30:director.tick(1.0/60)
    input.fire=true
    for i in 90:director.tick(1.0/60)
    check(wm.weapons[1].shots==1,"held semi-auto one round")
    input.fire=false;director.tick(0.1)
    wm.weapons[1].ammo_in_mag=0;director.view.enter(0)
    director.sm.request(&"reload")
    for i in 150:director.tick(1.0/60)
    check(wm.weapons[1].finishes==1 and wm.weapons[1].ammo_in_mag==17,"empty reload commits once")
    check(not director.view.components.locked,"empty reload release marker")
    director.set_dead(true)
    check(not director.view.visible and not director.is_managed(),"death hides active pistol")
    director.set_dead(false);director.on_weapon_changed()
    check(director.is_managed(),"revive reenters")
    for i in 30:director.tick(1.0/60)
    director._request_throw("frag")
    for i in 60:director.tick(1.0/60)
    check(wm.released==["frag"] and wm.thrown.is_empty(),"pistol releases once without legacy ThrowView")
    director._request_throw("frag")
    for i in 60:director.tick(1.0/60)
    check(wm.released.size()==1,"no grenade inventory rejects throw")
    # Cancel both before and after inventory commit through the real FSM.
    for cancel_t in [0.4,1.55]:
        var finishes_before=wm.weapons[1].finishes
        wm.weapons[1].ammo_in_mag=0;wm.weapons[1].mags.assign([17,17]);director.view.enter(0)
        for i in 30:director.tick(1.0/60)
        director.sm.request(&"reload")
        for i in int(cancel_t*60):director.tick(1.0/60)
        director.sm.request(&"melee")
        for i in 60:director.tick(1.0/60)
        check(wm.weapons[1].finishes-finishes_before==(1 if cancel_t>1.4 else 0),"cancel inventory commit boundary "+str(cancel_t))
        if baked:
            check(director.view.magazine.visible and director.view.magazine.transform.is_equal_approx(director.view.seated_transform)
                and director.view.find_children("WPN_Magazine", "Node3D", true, false).size()==1, "baked magazine restored at its seat")
        else:
            check(director.view.magazine.visible and not director.view.spare.visible,"cancel magazines restored")
        check(director.view.components.locked==(cancel_t<1.4),"cancel slide semantics "+str(cancel_t))
    wm.current_index=0;director.on_weapon_changed()
    check(director.slot==0 and director.is_managed(),"switch to rifle restores cache")
    check(director.pipe.presentation_poses.is_empty(),"pistol pose override does not leak to rifle")
    wm.current_index=2;director.on_weapon_changed()
    check(not director.is_managed(),"unsupported slot remains legacy")

