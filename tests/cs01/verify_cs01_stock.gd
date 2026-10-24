extends SceneTree
## Real CS01 mesh/rig/pose pipeline. Camera/player/ammo are fixtures, not full-level QA.
const Fixture=preload("res://tests/cs01/cs01_fps_fixture.gd")
const A=preload("res://scripts/fps/core/fps_state_machine.gd").Action
var checks:=0
var failures:Array[String]=[]
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:failures.append(label);print("FAIL ",label)
func stock_meshes(view)->Array:
    var out:Array=[]
    for mesh in view.weapon.find_children("*","MeshInstance3D",true,false):
        var n:=String(mesh.name)
        if n.begins_with("FixedSolidStock") or n.begins_with("Stock") or n.begins_with("Buttpad") or n.begins_with("Sling"):
            out.append({"node":mesh,"faces":mesh.mesh.get_faces()})
    return out
func visible_near_cut(meshes:Array,cam:Camera3D)->bool:
    var half_y:=tan(deg_to_rad(cam.fov*0.5))*cam.near
    var half_x:=half_y*1.6 # Delivered/tested 1280x800. Not a widescreen matrix claim.
    for item in meshes:
        var xf:Transform3D=cam.global_transform.affine_inverse()*item.node.global_transform
        var box:AABB=item.node.get_aabb()
        var low:=INF;var high:=-INF
        for k in 8:
            var z:float=(xf*box.get_endpoint(k)).z
            low=minf(low,z);high=maxf(high,z)
        if high < -cam.near or low > -cam.near:continue
        var f:PackedVector3Array=item.faces
        for i in range(0,f.size(),3):
            var tri:=[xf*f[i],xf*f[i+1],xf*f[i+2]]
            for k in 3:
                var x:Vector3=tri[k];var y:Vector3=tri[(k+1)%3]
                if (x.z+cam.near)*(y.z+cam.near)>=0:continue
                var hit:=x.lerp(y,(-cam.near-x.z)/(y.z-x.z))
                if absf(hit.x)<half_x and absf(hit.y)<half_y:return true
    return false
func central_occlusion(meshes:Array,cam:Camera3D)->bool:
    for item in meshes:
        var xf:Transform3D=cam.global_transform.affine_inverse()*item.node.global_transform
        var f:PackedVector3Array=item.faces
        for i in range(0,f.size(),3):
            if Geometry3D.ray_intersects_triangle(Vector3.ZERO,Vector3.FORWARD,xf*f[i],xf*f[i+1],xf*f[i+2])!=null:return true
    return false
func run()->void:
    var helper:=Fixture.new();root.add_child(helper)
    for v4 in [false,true]:
        for iron in [false,true]:
            var r:Dictionary=helper.make(v4,iron);helper.step(r,0.5)
            var cam:Camera3D=r.rig.vm_cam;cam.near=0.01;cam.fov=75
            var meshes:=stock_meshes(r.view)
            check(meshes.size()>=18,"stock + buttpad + pins/sling/treads present")
            var all_visible:=true
            for item in meshes:all_visible=all_visible and item.node.visible
            check(all_visible,"complete stock assembly visible before actions")
            var cases:Array=[{"action":A.NONE,"ads":0.0},{"action":A.NONE,"ads":0.5},{"action":A.NONE,"ads":1.0}]
            for action in [A.RELOAD_TAC,A.RELOAD_EMPTY,A.DRAW,A.HOLSTER,A.INSPECT,A.MELEE,A.THROW,A.INTERACT]:cases.append({"action":action,"ads":0.0})
            cases.append({"action":A.RELOAD_EMPTY,"ads":0.0,"charge_only":true})
            cases.append({"action":A.NONE,"ads":0.0,"sprint_w":1.0})
            for case in cases:
                r.d.pipe.reset(true)
                var cut:=false;var hidden:=false
                for i in 61:
                    var snap:Dictionary=case.duplicate();snap.action_p=i/60.0;snap.action_t=i/30.0
                    r.view.transform=r.d.pipe.step(1.0/30,snap,{"speed":4.0 if snap.get("sprint_w",0)>0 else 0.0})
                    r.view.sync_fps_snapshot(snap,0)
                    cut=cut or visible_near_cut(meshes,cam)
                    for item in meshes:hidden=hidden or not item.node.visible
                check(not cut and not hidden,"visible stock / no in-frame near-plane cut "+str(case))
            r.view.transform=Transform3D.IDENTITY
            r.view.sync_fps_snapshot({"action":A.NONE,"ads":1.0},0)
            check(not central_occlusion(meshes,cam),"stock never blocks ADS centre ray")
            r.view.reset_demo()
            check(r.view.arms.position.is_equal_approx(r.view.arms_rest),"cancel/reset restores shoulder group")
            check(r.view.solver_failures.is_empty(),"all stock action targets reachable")
            helper.dispose(r)
    print("[CS01-STOCK] checks=",checks," failed=",failures.size())
    quit(1 if not failures.is_empty() else 0)
