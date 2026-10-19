extends Node
const Adapter=preload("res://scripts/characters/ak_integration/ak_character_adapter.gd")
const Asset=preload("res://scripts/weapons/labs/realistic_weapon_asset.gd")
const IK=preload("res://scripts/characters/ak_integration/ak_contact_ik.gd")
var checks:=0
var failed:=0
var max_contact:=0.0
var max_length:=0.0
var max_hand_step:=0.0
var expected_events:=["grasp_old","release_latch","old_clear","stow_old","grasp_new","hook_front","lock_magazine","finished"]

func check(label:String,good:bool)->void:
    checks+=1
    if not good:
        failed+=1
        print("AK_INTEGRATION_FAIL ",label)

func spawn()->Node3D:
    var rig=Adapter.new()
    rig.automatic=false
    add_child(rig)
    check("input loaded without fallback",rig.failure.is_empty())
    return rig

func lengths(rig:Node3D)->Array[float]:
    var result:Array[float]=[]
    for side in ["R","L"]:
        var s:Skeleton3D=rig.actor.skeleton
        var a:Vector3=IK.world(s,s.find_bone("upperarm01."+side)).origin
        var b:Vector3=IK.world(s,s.find_bone("lowerarm01."+side)).origin
        var c:Vector3=IK.world(s,s.find_bone("wrist."+side)).origin
        result.append(a.distance_to(b));result.append(b.distance_to(c))
    return result

func observe(rig:Node3D,reference:Array[float])->void:
    max_contact=maxf(max_contact,maxf(rig.right_error,rig.left_error))
    check("right continuous contact",rig.contact_world("R").distance_to(Asset.find_named(rig.body,"WPN_Grip_R").global_position)<=0.002)
    check("left solved contact",rig.left_error<=0.002)
    if rig.mode=="ready":
        check("left actual support node",rig.contact_world("L").distance_to(Asset.find_named(rig.body,"WPN_Support_L").global_position)<=0.002)
    for node in [rig.initial_magazine,rig.spare_magazine]:
        if node.get_parent()==rig.left_socket:
            check("actual carried magazine grip",rig.contact_world("L").distance_to(Asset.find_named(node,"WPN_MagazineGrip").global_position)<=0.002)
    var now:=lengths(rig)
    for i in now.size():
        max_length=maxf(max_length,absf(now[i]-reference[i]))
        check("rotation-only link length %d"%i,absf(now[i]-reference[i])<=0.0001)
    check("inventory conserved",rig.inventory_total()==47)
    check("solver target reachable",rig.solver_failures.is_empty())

func _ready()->void:
    var rig:=spawn()
    if not rig.failure.is_empty():finish();return
    var reference:=lengths(rig)
    var original_rest:Array[Transform3D]=[]
    for i in 164:original_rest.append(rig.actor.skeleton.get_bone_rest(i))
    check("exact AK namespace",rig.contract["interface_version"]=="realism-ak-v1")
    var original_contact:Vector3=rig.contact_world("L")
    for i in 61:
        rig.set_aim(true)
        rig.advance_action(1.0/60.0)
        observe(rig,reference)
    check("begin accepted",rig.begin_reload())
    check("concurrent begin rejected",not rig.begin_reload())
    check("out of order insertion rejected",not rig._apply_event("lock_magazine"))
    var last:Vector3=rig.contact_world("L")
    for i in int(ceil(5.1/Adapter.PLAYBACK_RATE*60.0)):
        rig.advance_action(1.0/60.0)
        observe(rig,reference)
        var point:Vector3=rig.contact_world("L")
        max_hand_step=maxf(max_hand_step,point.distance_to(last));last=point
        if rig.action_time<4.15:check("no early inventory exchange",rig.loaded_rounds==17 and rig.spare_rounds==30)
        if rig.action_time>0.71 and rig.action_time<2.09:check("old mag hand owner",rig.initial_magazine.get_parent()==rig.left_socket)
        if rig.action_time>2.56 and rig.action_time<4.14:check("new mag hand owner",rig.spare_magazine.get_parent()==rig.left_socket)
    rig.advance_action(0.01)
    check("hand path max step <=35mm at60Hz",max_hand_step<=0.035)
    check("all ordered boundaries",rig.events==expected_events)
    check("exact inventory after lock",rig.loaded_rounds==30 and rig.spare_rounds==0 and rig.stowed_rounds==17)
    check("old retained not destroyed",is_instance_valid(rig.initial_magazine) and rig.initial_magazine.get_parent()==rig.pouch_old)
    check("new under weapon",rig.magazine.get_parent()==rig.body.get_parent())
    check("actual installed transform",rig.magazine.transform.is_equal_approx(rig.old_seated))
    check("duplicate lock rejected",not rig._apply_event("lock_magazine"))
    check("no second phantom spare",not rig.begin_reload())
    for i in 40:rig.sample_pose()
    check("sampling cannot duplicate ammo",rig.inventory_total()==47 and rig.loaded_rounds==30)
    for row in rig.reparent_errors:
        check("ownership position continuity",row["position_m"]<=0.0001)
        check("ownership angle continuity",row["angle_rad"]<=deg_to_rad(0.1))
    for i in 164:
        check("rest invariant %d"%i,rig.actor.skeleton.get_bone_rest(i).is_equal_approx(original_rest[i]))
        check("no pose translation rewrite %d"%i,rig.actor.skeleton.get_bone_pose_position(i).is_equal_approx(rig.base_positions[i]))
    check("missing interface rejected",Asset.instantiate_checked("ak","res://absent/")["root"]==null)
    var grip:=Asset.find_named(rig.body,"WPN_Grip_R")
    var old:=grip.position
    grip.position.x+=0.01
    # Validator expects initial independent sibling state. Use fresh geometry for negatives.
    var fresh:Dictionary=Asset.instantiate_checked("ak")
    check("fresh asset valid",fresh["failures"].is_empty())
    var badgrip:=Asset.find_named(fresh["root"],"WPN_Grip_R")
    badgrip.position.x+=0.01
    check("moved grip rejected",not Asset.validate(fresh["root"],fresh["contract"]).is_empty())
    badgrip.position.x-=0.01
    var parent:=badgrip.get_parent()
    parent.remove_child(badgrip)
    check("missing grip rejected",not Asset.validate(fresh["root"],fresh["contract"]).is_empty())
    badgrip.owner=null
    parent.add_child(badgrip)
    fresh["root"].free()
    grip.position=old
    var s:Skeleton3D=rig.actor.skeleton
    var before:Transform3D=IK.world(s,s.find_bone("wrist.R"))
    var no:Dictionary=IK.solve(s,"R",Transform3D(Basis.IDENTITY,Vector3(1000,1000,1000)),Vector3.RIGHT)
    check("unreachable target refused",not no["ok"])
    check("rejection leaves arm unchanged",IK.world(s,s.find_bone("wrist.R")).is_equal_approx(before))
    rig.queue_free()
    await get_tree().process_frame
    # One huge delta crosses every boundary; must be the same transaction.
    var coarse:=spawn()
    coarse.begin_reload();coarse.advance_action(10.0)
    check("coarse dt no missing boundaries",coarse.events==expected_events)
    check("coarse dt one conserved transaction",coarse.loaded_rounds==30 and coarse.stowed_rounds==17 and coarse.inventory_total()==47)
    coarse.queue_free();await get_tree().process_frame
    var cancel:=spawn()
    cancel.begin_reload();cancel.advance_action(0.60)
    check("pre-detach cancel accepted",cancel.cancel_reload())
    check("recovery blocks new action",not cancel.begin_reload())
    for i in 22:cancel.advance_action(1.0/60.0)
    check("cancel inventory unchanged",cancel.loaded_rounds==17 and cancel.spare_rounds==30 and cancel.stowed_rounds==0)
    check("cancel owner remains weapon",cancel.magazine.get_parent()==cancel.body.get_parent())
    check("return finished",cancel.mode=="ready")
    check("restart after recovery",cancel.begin_reload())
    cancel.advance_action(1.0)
    check("post-detach cancel explicitly refused",not cancel.cancel_reload())
    cancel.advance_action(5.0)
    check("restart has one valid transaction",cancel.events==expected_events and cancel.inventory_total()==47)
    cancel.queue_free();await get_tree().process_frame
    var transform:=spawn()
    transform.position=Vector3(3,0.4,-2)
    transform.rotation.y=0.65
    transform.set_aim(true)
    for i in 61:transform.advance_action(1.0/60.0)
    observe(transform,reference)
    check("world space moved/rotated grip",transform.right_error<=0.002 and transform.left_error<=0.002)
    transform.queue_free();await get_tree().process_frame
    finish()

func finish()->void:
    var report:={"checks":checks,"failed":failed,"maximum_contact_error_m":max_contact,"maximum_link_length_drift_m":max_length,"maximum_left_hand_step_at60Hz_m":max_hand_step,"scope":"isolated procedural contact and tactical magazine transaction; not full surface contact/ADS/production","expected_events":expected_events}
    var path:=OS.get_environment("CQB_AK_REPORT")
    if not path.is_empty():FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
    print("AK_CHARACTER_DONE ",JSON.stringify(report))
    get_tree().quit(0 if failed==0 else 1)
