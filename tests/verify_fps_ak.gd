extends Node
const View=preload("res://scripts/fps/ak/fps_ak_view.gd")
const IK=preload("res://scripts/characters/ak_integration/ak_contact_ik.gd")
var checks=0
var failures: Array[String]=[]
var max_contact=0.0
var max_drift=0.0
var max_bake=0.0
var max_projection=0.0
func check(value: bool,label: String) -> void:
    checks+=1
    if not value:failures.append(label)
func _ready() -> void:
    call_deferred("run")
func lengths(view) -> Array:
    var data=[]
    for side in ["R","L"]:
        var a=IK.world(view.skeleton,view.skeleton.find_bone("upperarm01."+side)).origin
        var b=IK.world(view.skeleton,view.skeleton.find_bone("lowerarm01."+side)).origin
        var c=IK.world(view.skeleton,view.skeleton.find_bone("wrist."+side)).origin
        data.append(a.distance_to(b));data.append(b.distance_to(c))
    return data
func run() -> void:
    get_tree().root.size=Vector2i(1280,720)
    var view=View.new();view.automatic=false;add_child(view)
    check(view.failure.is_empty(),"load");check(view.animation.has_animation("fps_ads"),"baked clip exists")
    check(absf(view.animation.get_animation("fps_ads").length-.4)<.001,"clip duration .4s")
    var reference=JSON.parse_string(FileAccess.get_file_as_string("res://assets/fps/ak/square_ads/bake-reference.json"))
    # Inspect raw baked keys BEFORE contact correction; cannot use IK to mask bad baking.
    for frame in reference.frames:
        view.animation.seek(frame.time,true);view.skeleton.force_update_all_bone_transforms()
        for n in frame.joints:
            var p=frame.joints[n];var expected=Vector3(p[0],p[1]-View.EYE_HEIGHT,p[2])
            var actual=IK.world(view.skeleton,view.skeleton.find_bone(n)).origin
            var error=actual.distance_to(expected);max_bake=maxf(max_bake,error)
            check(error<.001,"Blender roundtrip joint "+n+" at "+str(frame.time))
    view.sample(0);var base_lengths=lengths(view)
    for i in range(241):
        view.sample(float(i)/240.0)
        for side in ["R","L"]:
            max_contact=maxf(max_contact,view.contact_error[side]);check(view.contact_error[side]<=.002,"contact "+side)
        var current=lengths(view)
        for k in range(4):
            var drift=absf(current[k]-base_lengths[k]);max_drift=maxf(max_drift,drift);check(drift<=.0001,"link length")
        for b in view.skeleton.get_bone_count():
            check(view.skeleton.get_bone_pose_position(b).distance_to(view.baseline_positions[b])<=.0001,"no translation stretching")
            check(view.skeleton.get_bone_pose_scale(b).distance_to(view.baseline_scales[b])<=.0001,"no bone scale stretching")
    check(view.solver_failures.is_empty(),"all IK targets reachable")
    # Rapid reversals consume bounded dt from current phase, not restart/teleport.
    view.sample(.5)
    for i in range(120):
        var before=view.amount;view.wants_ads=i%2==0;view.advance(1.0/60.0)
        check(absf(view.amount-before)<=1.0/60.0/View.ADS_SECONDS+.00001,"bounded reversal phase")
    var before=view.amount;view.advance(-1);check(view.amount==before,"negative delta ignored")
    view.wants_ads=true;view.advance(2);check(view.amount==1,"large delta clamps ADS")
    view.wants_ads=false;view.advance(2);check(view.amount==0,"large delta clamps hip")
    var cam=Camera3D.new();cam.near=.01;add_child(cam);cam.make_current();view.camera=cam;view.sample(1)
    for fov in [60.0,75.0,90.0]:
        cam.fov=fov
        for size in [Vector2i(1280,720),Vector2i(1024,768),Vector2i(1920,1080)]:
            get_tree().root.size=size
            for offset in [Vector3.ZERO,Vector3(.01,0,0),Vector3(-.01,0,0),Vector3(0,.01,0),Vector3(0,-.01,0)]:
                cam.position=offset;view.update_optic();var hit=view.optical_hit(cam.global_position)
                check(hit.visible,"inside eye box")
                var expected=cam.unproject_position(cam.global_position-view.weapon.global_basis.z*30)
                var actual=cam.unproject_position(hit.point)
                var error=expected.distance_to(actual);max_projection=maxf(max_projection,error)
                check(error<=1.0,"collimated axis projection <=1px")
    for offset in [Vector3(.035,0,0),Vector3(-.035,0,0),Vector3(0,.035,0),Vector3(0,-.035,0),Vector3(0,0,-1)]:
        check(not view.optical_hit(offset).visible,"outside aperture/backside")
    cam.position=Vector3.ZERO
    for angle in [-.05,-.02,.02,.05]:
        view.rotation.y=angle;view.sample(1)
        var rotated_hit=view.optical_hit(cam.global_position)
        check(rotated_hit.visible,"rotated optic eye box")
        check(cam.unproject_position(rotated_hit.point).distance_to(cam.unproject_position(cam.global_position-view.weapon.global_basis.z*30))<=1.0,"rotated optical projection")
    view.rotation=Vector3.ZERO
    # Rotated rig, nonidentity world placement: don't assume camera is at world origin.
    view.transform=Transform3D(Basis(Vector3.UP,.3),Vector3(2,3,4));view.sample(1)
    cam.global_transform=view.global_transform
    check(view.optical_hit(cam.global_position).visible,"transformed optic")
    for side in ["R","L"]:check(view.contact_error[side]<.002,"transformed hand contact")
    var report={"checks":checks,"failed":failures.size(),"failures":failures,"solver_failures":view.solver_failures,"max_contact_m":max_contact,"max_link_drift_m":max_drift,"max_bake_roundtrip_m":max_bake,"max_optical_projection_px":max_projection,"scope":"isolated baked pose/contact and CPU optical axis, rendered shader tested separately; not production ammo/ballistics"}
    var path=OS.get_environment("CQB_FPS_REPORT")
    if not path.is_empty():var f=FileAccess.open(path,FileAccess.WRITE);f.store_string(JSON.stringify(report))
    print("FPS_AK_DONE ",JSON.stringify(report))
    get_tree().quit(0 if failures.is_empty() else 1)
