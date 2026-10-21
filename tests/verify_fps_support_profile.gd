extends SceneTree
const Presentation=preload("res://scripts/fps/ak/fps_ak_presentation.gd")
const Base=preload("res://scripts/fps/ak/fps_ak_view.gd")
var checks:=0
var failures:Array[String]=[]
func check(label:String,ok:bool) -> void:
    checks+=1
    if not ok:failures.append(label)
func _initialize() -> void:call_deferred("run")
func run() -> void:
    var profile:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/fps/ak/hands_v3/support_grip.json"))
    check("explicit support profile",profile.get("format","")=="cqb-support-grip-v1")
    var q:Array=profile.wrist_weapon_quaternion_xyzw
    check("unit wrist quaternion",absf(Quaternion(q[0],q[1],q[2],q[3]).length()-1.0)<0.00001)
    var old:=Base.weapon_pose(1.0);var aim:=Presentation.pose(1.0)
    check("ADS origin unchanged",aim.origin.distance_to(old.origin)<0.000001)
    check("ADS basis unchanged",aim.basis.is_equal_approx(old.basis))
    var cam:=Camera3D.new();cam.position.y=1.62;root.add_child(cam)
    var view=load("res://scripts/fps/ak/fps_ak_reload_view.gd").new();view.automatic=false;cam.add_child(view);view.camera=cam
    var origins=[];var scales=[]
    for i in view.skeleton.get_bone_count():
        origins.append(view.skeleton.get_bone_pose_position(i));scales.append(view.skeleton.get_bone_pose_scale(i))
    view.sample(1.0)
    var closed_grip:Dictionary={}
    for i in view.support_reference_pose:closed_grip[i]=view.skeleton.get_bone_pose_rotation(i)
    for a in [0.0,0.25,0.5,0.75,1.0]:
        view.sample(a)
        for i in closed_grip:
            check("grip independent of ADS clip",(closed_grip[i] as Quaternion).angle_to(view.skeleton.get_bone_pose_rotation(i))<0.001)
        check("left goal tracks "+str(a),view.support_goal_error<0.001)
        check("right grip tracks "+str(a),view.contact_error.R<0.001)
        for i in view.skeleton.get_bone_count():
            check("bone origin fixed",origins[i].distance_to(view.skeleton.get_bone_pose_position(i))<0.000001)
            check("bone scale fixed",scales[i].distance_to(view.skeleton.get_bone_pose_scale(i))<0.000001)
    check("no IK failures",view.solver_failures.is_empty())
    var p:=Presentation.pose(0.0)*Vector3(0,.09,-.4965)
    var y:=.5-p.y/(-p.z)*.5/tan(deg_to_rad(75.0)*.5)
    check("front sight height range",y>.50 and y<.65)
    var rear:=Presentation.pose(0.0)*Vector3(0,.1021,.048)
    var rear_y:=.5-rear.y/(-rear.z)*.5/tan(deg_to_rad(75.0)*.5)
    var rear_x:=.5+rear.x/(-rear.z)*.5/tan(deg_to_rad(75.0)*.5)/(1280.0/720.0)
    var forward:Vector3=-Presentation.pose(0.0).basis.z
    var forward_y:=.5-forward.y/(-forward.z)*.5/tan(deg_to_rad(75.0)*.5)
    check("rear rail inside lower frame",rear_y>.90 and rear_y<.97)
    check("rear rail horizontally visible",rear_x>.5 and rear_x<.9)
    check("barrel direction slightly below centre",forward_y>.505 and forward_y<.54)
    check("front sight just below centre",y>.53 and y<.59)
    var result:={"checks":checks,"failed":failures.size(),"failures":failures,"front_sight_normalized_y":y,"ads_preserved":true,"rear_rail_normalized":[rear_x,rear_y],"barrel_direction_normalized_y":forward_y}
    var path:=OS.get_environment("CQB_SUPPORT_PROFILE_REPORT")
    if not path.is_empty():FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(result,"  "))
    print("SUPPORT_PROFILE_DONE ",JSON.stringify(result));quit(0 if failures.is_empty() else 1)
