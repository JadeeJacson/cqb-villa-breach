extends Node
## Real multi-slot Director/StateMachine and CS01 view; pistol view and gameplay are fixtures.
## This detects identity/latch/profile leakage; it is NOT full-level or real-pistol visual QA.
const F = preload("res://tests/verify_fps_director.gd")
const D = preload("res://scripts/fps/fps_director.gd")
const V = preload("res://scripts/fps/cs01/fps_cs01_view.gd")
class OtherView:
    extends "res://tests/fps_fake_view.gd"
    func sync_state(_delta:float,snap:Dictionary,_ammo:int)->void:
        amount=float(snap.ads)
    func cancel_action(_committed:bool)->void:
        reset_demo()
    func begin_reload(_empty:bool)->void:pass
var checks:=0
var failures:Array[String]=[]
var wm
var player
var rig
var director
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:failures.append(label);print("FAIL ",label)
func step(seconds:float)->void:
    for i in int(round(seconds*120)):
        director.tick(1.0/120)
        for gun in wm.weapons:gun._fire_cd=maxf(0,gun._fire_cd-1.0/120)
func _ready()->void:
    wm=F.FakeWm.new();player=F.FakePlayer.new();rig=F.FakeRig.new()
    add_child(wm);add_child(player);add_child(rig)
    for cfg in [["cs01","smg"],["p17","pistol"]]:
        var w=F.FakeWeapon.new();w.data.id=cfg[0];w.data.model_kind=cfg[1]
        wm.add_child(w);wm.weapons.append(w)
    director=D.new();wm.add_child(director)
    director.input_source=func(_key:String)->bool:return false
    check(director.setup(wm,player,rig,func():return V.new(),func():return OtherView.new()),"setup both slots")
    director.set_process(false);director.set_gdq(false);wm.director=director;director.on_weapon_changed();step(0.6)
    check(director.has_slot(0) and director.has_slot(1),"CS01 and pistol share one director")
    var cs=director.view
    wm.weapons[0].set_meta("cs01_needs_charge",true)
    check(director._is_cs01() and director.sm.charge_query.is_valid(),"CS01 owns charge query")
    wm._commit_switch(1);step(0.6)
    check(not director._is_cs01() and not director._is_knife(),"active pistol never classified as CS01")
    check(not director.sm.charge_query.is_valid(),"CS01 charge latch cannot leak into pistol")
    check(is_equal_approx(rig.vm_cam.fov,68.0),"pistol FOV retained")
    check(str(director._profile.get("id",""))=="pistol","pistol profile retained")
    check(wm.weapons[0].get_meta("cs01_needs_charge",false),"CS01 latch survives holster")
    wm._commit_switch(0);step(0.7)
    check(director.view==cs and director._is_cs01(),"cached CS01 view restored")
    check(is_equal_approx(rig.vm_cam.fov,75.0),"CS01 FOV restored")
    check(director.sm.charge_query.is_valid() and director.sm.charge_query.call(),"CS01 chamber latch restored")
    check(director._bolt==null,"CS01 owns handle after re-entry")
    check(director.sm.request(&"reload"),"post-switch charge-only accepted")
    step(1.0)
    check(wm.weapons[0].finishes==0,"charge-only does not duplicate magazine commit")
    check(not wm.weapons[0].get_meta("cs01_needs_charge",true),"charge marker clears only CS01 latch")
    wm.free();player.free();rig.free()
    print("[CS01-MULTISLOT] checks=",checks," failed=",failures.size())
    get_tree().quit(0 if failures.is_empty() else 1)
