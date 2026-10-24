extends Node
const Fixture=preload("res://tests/ar/ar_fps_fixture.gd")
const Asset=preload("res://scripts/weapons/labs/realistic_weapon_asset.gd")
const Director=preload("res://scripts/fps/fps_director.gd")
const F=preload("res://tests/verify_fps_director.gd")
var checks:=0
var failures:Array[String]=[]
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:failures.append(label);print("FAIL ",label)
func _ready()->void:
    var helper:=Fixture.new();add_child(helper)
    for v4 in [false,true]:
        var r:Dictionary=helper.make(v4);helper.step(r,0.5)
        r.view.transform=Transform3D.IDENTITY
        r.view.camera=r.rig.vm_cam
        for id in ["sq01_frameless","sq02_thinframe","none"]:
            check(r.view.select_optic(id),id+" runtime view swap")
            for mesh in r.view.weapon.find_children("*","VisualInstance3D",true,false):
                check(mesh.layers==1<<9,id+" retains view layer "+mesh.name)
            for i in 11:r.view.sync_fps_snapshot({"ads":i/10.0},0)
            var aim:Node3D=r.view.anchor("WPN_SightRear" if id=="none" else "OPTIC_Aperture")
            check(absf(aim.global_position.x)<.0001 and absf(aim.global_position.y)<.0001,id+" calibrated ADS aperture")
            if id!="none":
                check(r.view.optic.optical_hit(r.rig.vm_cam.global_position).visible,id+" actual ray inside optical window")
                var outside:Vector3=r.view.optic.to_global(Vector3(.1,.028,.5))
                check(not r.view.optic.optical_hit(outside).visible,id+" off-axis outside window cannot see dot")
                check(r.view.optic.material!=null,id+" actual lens shader material")
        check(r.view.select_optic("sq01_frameless"),"prepare atomic swap")
        var old:Node3D=r.view.optic
        var socket:Node3D=r.view.anchor("WPN_OpticSocket");socket.name="MissingSocket"
        check(not r.view.select_optic("sq02_thinframe"),"missing socket view swap rejected")
        check(is_instance_valid(old) and r.view.optic==old and r.view.optic_id=="sq01_frameless","failed view swap preserves identity and geometry")
        socket.name="WPN_OpticSocket"
        check(not r.view.select_optic("invalid"),"unknown view selection rejected")
        check(r.view.solver_failures.is_empty(),"both hand rigs reachable across optics and ADS sweep")
        helper.dispose(r)
    # Actual production view dispatch, no injected view factory.
    var wm:=F.FakeWm.new();var player:=F.FakePlayer.new();var rig:=F.FakeRig.new()
    add_child(wm);add_child(player);add_child(rig)
    var w:=F.FakeWeapon.new();w.data.id="ar_longrail";w.data.model_kind="rifle";w.data.reload_time=2.15
    wm.add_child(w);wm.weapons.append(w)
    var d:=Director.new();wm.add_child(d)
    check(d.setup(wm,player,rig),"real dispatch builds AR view without test factory")
    check(d.view.get_script().resource_path=="res://scripts/fps/ar/fps_ar_view.gd","AR id never silently maps to AK geometry")
    wm.free();player.free();rig.free()
    print("[AR-OPTICS] checks=",checks," failed=",failures.size())
    get_tree().quit(0 if failures.is_empty() else 1)
