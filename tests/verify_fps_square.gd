extends SceneTree
const View=preload("res://scripts/fps/ak/fps_ak_view.gd")
const IK=preload("res://scripts/characters/ak_integration/ak_contact_ik.gd")
var checks=0
var failures: Array[String]=[]
var max_joint_step=0.0
var closest_optic_depth=INF
var distances=[]
func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:failures.append(label)
func _initialize() -> void:call_deferred("run")
func inspect_depth(node: Node,cam: Camera3D) -> void:
    if node is MeshInstance3D and node.mesh!=null:
        var box: AABB=node.get_aabb()
        for x in [0,1]:
            for y in [0,1]:
                for z in [0,1]:
                    var p=box.position+box.size*Vector3(x,y,z)
                    var depth=-cam.to_local(node.to_global(p)).z
                    closest_optic_depth=minf(closest_optic_depth,depth)
                    check(depth>cam.near+0.001,"optic clear of near plane")
    for child in node.get_children():inspect_depth(child,cam)
func names(node: Node) -> Array[String]:
    var out: Array[String]=[str(node.name)]
    for child in node.get_children():out.append_array(names(child))
    return out
func run() -> void:
    root.size=Vector2i(1280,720)
    var view=View.new();view.automatic=false;root.add_child(view)
    var cam=Camera3D.new();cam.near=.01;cam.fov=75;root.add_child(cam);cam.make_current();view.camera=cam
    check(view.failure.is_empty(),"load")
    for variant in [1,0]:
        view.set_optic_variant(variant);view.sample(1);view.update_optic()
        var distance=float(view.eye_distance());distances.append(distance)
        check(absf(distance-.127)<.000001,"frozen 127mm ADS distance variant "+str(variant))
        check(absf(cam.fov-75)<.000001,"unchanged FOV")
        check(view.optic.position.is_equal_approx(Vector3(0,.1066,-.015)),"direct top-rail offset")
        check(view.rail.position.is_equal_approx(Vector3(0,.0991,-.015)),"cover rail offset")
        for name in names(view.weapon):
            check(not ("SideRail" in name or "SideMount" in name or "Cantilever" in name or "OpenBore" in name),"no old side/riser/tube: "+name)
        inspect_depth(view.optic,cam);inspect_depth(view.rail,cam)
        var lens: Vector3=view.optic.lens_center
        for p in [Vector2.ZERO,Vector2(.014,.012),Vector2(-.014,.012),Vector2(.014,-.012),Vector2(-.014,-.012)]:
            var eye=view.optic.to_global(lens+Vector3(p.x,p.y,.127))
            check(view.optical_hit(eye).visible,"inside square including corners")
        for p in [Vector2(.0155,0),Vector2(-.0155,0),Vector2(0,.0135),Vector2(0,-.0135),Vector2(.0147,.0127),Vector2(-.0147,-.0127)]:
            var eye=view.optic.to_global(lens+Vector3(p.x,p.y,.127))
            check(not view.optical_hit(eye).visible,"outside rounded square")
        check(not view.optical_hit(view.optic.to_global(lens+Vector3(0,0,-.01))).visible,"eye in front of actual plane")
        for fov in [60.0,75.0,90.0]:
            cam.fov=fov
            for size in [Vector2i(1280,720),Vector2i(1024,768),Vector2i(1920,1080)]:
                root.size=size
                for p in [Vector3.ZERO,Vector3(.01,.005,0),Vector3(-.01,-.005,0)]:
                    cam.position=p;view.update_optic();var hit=view.optical_hit(cam.global_position)
                    check(hit.visible,"inside CPU eye box")
                    check(cam.unproject_position(hit.point).distance_to(cam.unproject_position(cam.global_position-view.optic.global_basis.z*30))<=1.0,"CPU projection <=1px")
        cam.transform=Transform3D.IDENTITY;cam.fov=75
        for reverse in [false,true]:
            var previous={}
            for i in range(25):
                view.sample((24.0-float(i))/24.0 if reverse else float(i)/24.0)
                for n in ["upperarm01.R","lowerarm01.R","wrist.R","upperarm01.L","lowerarm01.L","wrist.L"]:
                    var p=IK.world(view.skeleton,view.skeleton.find_bone(n)).origin
                    if previous.has(n):
                        var step=p.distance_to(previous[n]);max_joint_step=maxf(max_joint_step,step)
                        check(step<=.035,"60Hz joint step <=35mm")
                    previous[n]=p
        view.sample(.45)
        var before=view.weapon.transform
        view.set_optic_variant(1-variant)
        check(view.weapon.transform.is_equal_approx(before),"variant switch keeps weapon pose")
    check(view.solver_failures.is_empty(),"solver reachable both variants")
    var report={"checks":checks,"failed":failures.size(),"failures":failures,"ads_eye_distances_m":distances,"max_joint_step_60hz_m":max_joint_step,"closest_optic_near_depth_m":closest_optic_depth,"solver_failures":view.solver_failures,"scope":"isolated two-variant direct mount, actual eye distance, optical CPU and motion/near-plane gates; not full-game or skin-surface collision"}
    var path=OS.get_environment("CQB_FPS_SQUARE_REPORT")
    if not path.is_empty():var f=FileAccess.open(path,FileAccess.WRITE);f.store_string(JSON.stringify(report))
    print("FPS_SQUARE_DONE ",JSON.stringify(report));quit(0 if failures.is_empty() else 1)
