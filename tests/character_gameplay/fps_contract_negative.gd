extends Node3D
## Real production inventory/views; call the same updated regression helpers.
## Expected injected failures are captured, not omitted or reported as passes.
class Probe:
    extends "res://tests/verify.gd"
    var captured:Array[String]=[]
    func _ok(condition:bool,label:String)->void:
        _checks+=1
        if not condition:
            _errors+=1
            captured.append(label)
var checks:=0
var failed:=0
func check(condition:bool,label:String)->void:
    checks+=1
    if not condition:failed+=1;push_error(label)
func _ready()->void:run.call_deferred()
func run()->void:
    var old_guns:=GameState.loadout_guns.duplicate()
    GameState.loadout_guns=["ar15","m870","p17"]
    var player:=Player.new();add_child(player)
    player.set_process(false);player.set_physics_process(false)
    var wm:WeaponManager=player.weapon_mgr
    wm.set_process(false);wm.director.set_process(false)
    var probe:=Probe.new()
    probe._check_viewmodel(player,wm)
    check(probe.captured.is_empty(),"real inventory/managed/fallback baseline accepted")
    check(probe._firearms(wm).size()==3 and wm.weapons.size()==4,"three guns plus separate knife")
    var fov:=wm.vm.vm_cam.fov
    wm.vm.vm_cam.fov=fov+1.0
    probe.captured.clear();probe._check_viewmodel(player,wm)
    check(probe.captured.size()==1 and probe.captured[0].contains("FOV"),"wrong managed FOV rejected, not arbitrary FOV accepted")
    print("EXPECTED_NEGATIVE wrong_fov=",JSON.stringify(probe.captured));wm.vm.vm_cam.fov=fov
    var gun:Weapon=wm.weapons[1]
    var model:Node3D=gun._model;gun._model=null
    probe.captured.clear();probe._check_viewmodel(player,wm)
    check(probe.captured.size()==1 and probe.captured[0].contains("几何"),"missing firearm geometry rejected without null crash")
    print("EXPECTED_NEGATIVE missing_gun_model=",JSON.stringify(probe.captured));gun._model=model
    var mesh:MeshInstance3D=probe._vm_meshes(wm.director.view)[0]
    var layers:=mesh.layers;mesh.layers=1
    probe.captured.clear();probe._check_viewmodel(player,wm)
    check(probe.captured.size()==1 and probe.captured[0].contains("网格"),"managed mesh leaking into world camera rejected")
    print("EXPECTED_NEGATIVE wrong_mesh_layer=",JSON.stringify(probe.captured));mesh.layers=layers
    probe.captured.clear();probe._check_viewmodel(player,wm)
    check(probe.captured.is_empty(),"restored real inventory accepted after every mutation")
    probe.free();player.queue_free();GameState.loadout_guns=old_guns
    for frame in 3:await get_tree().process_frame
    print("[FPS-CONTRACT-NEGATIVE] checks=%d failed=%d"%[checks,failed]);AudioManager.request_quit(failed)
