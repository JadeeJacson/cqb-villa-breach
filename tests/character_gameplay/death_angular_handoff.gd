extends Node3D
## Real Skeleton orientation sampling and actual Enemy -> presenter -> physics.
const Handoff=preload("res://scripts/characters/actions/death_handoff.gd")
var checks:=0
var failures:=0
func expect(value:bool,label:String)->void:
    checks+=1
    if not value:failures+=1;push_error("FAIL "+label)
func _ready()->void:call_deferred("run")
func sample_rotation(first:float,last:float,axis:Vector3,root_basis:Basis,dt:float)->Dictionary:
    var sk:=Skeleton3D.new();add_child(sk);sk.basis=root_basis
    for name:String in Handoff.SEGMENTS:sk.add_bone(name)
    var bone:int=sk.find_bone("spine03")
    sk.set_bone_pose_rotation(bone,Quaternion(axis,first))
    await get_tree().process_frame
    var handoff:=Handoff.new()
    expect(handoff.capture(sk,Vector3.ZERO,dt),"initial orientation capture")
    sk.set_bone_pose_rotation(bone,Quaternion(axis,last));sk.force_update_all_bone_transforms()
    await get_tree().process_frame
    expect(handoff.capture(sk,Vector3.ZERO,dt),"second orientation capture")
    var context:Dictionary=handoff.make_context(Vector3.ZERO,Vector3.UP,Vector3.FORWARD,0,"torso",false,100)
    var result:Dictionary={"context":context,"handoff":handoff}
    sk.queue_free();return result
func run()->void:
    var row:Dictionary=await sample_rotation(0,.02,Vector3.UP,Basis.IDENTITY,.01)
    var spin:Dictionary=row.context.get("bone_angular_motion",{})
    expect(spin.size()==Handoff.SEGMENTS.size(),"angular map covers every captured physics bone")
    expect(spin.get("spine03",Vector3.ZERO).is_equal_approx(Vector3(0,2,0)),"local rotation becomes radians per second")
    expect(spin.get("pelvis",Vector3.ONE).is_zero_approx(),"stationary bone receives zero angular velocity")
    row=await sample_rotation(deg_to_rad(179),deg_to_rad(-179),Vector3.UP,Basis.IDENTITY,.1)
    spin=row.context.get("bone_angular_motion",{})
    expect(spin.get("spine03",Vector3.ZERO).distance_to(Vector3.UP*deg_to_rad(2)/.1)<.0001,"quaternion wrap takes shortest arc, not 358 degree spin")
    row=await sample_rotation(0,.02,Vector3.RIGHT,Basis(Vector3.FORWARD,PI/2),.01)
    spin=row.context.get("bone_angular_motion",{})
    expect(spin.get("spine03",Vector3.ZERO).distance_to(Basis(Vector3.FORWARD,PI/2)*Vector3.RIGHT*2)<.0001,"bone angular velocity is world-space")
    row=await sample_rotation(0,1,Vector3.UP,Basis.IDENTITY,.001)
    spin=row.context.get("bone_angular_motion",{})
    var bounded:Vector3=spin.get("spine03",Vector3.ZERO)
    expect(bounded.length()<=20.0001 and bounded.length()>19.999,"pose discontinuity spin is bounded at 20 radians per second")
    row.handoff.reset()
    expect(not row.handoff.ready,"reset invalidates cached rotation samples")
    # Actual production role, actual skin, real PhysicalBone3D handoff. No injected context.
    var world:=Node3D.new();add_child(world);Effects.level_root=world
    var enemy:=Enemy.new();world.add_child(enemy);enemy.set_process(false);enemy.set_physics_process(false)
    for i in 4:enemy._rig.update(1.0/60.0,0)
    var sk:Skeleton3D=enemy._rig.actor.skeleton
    enemy._rig.death_handoff.reset()
    await get_tree().process_frame
    expect(enemy._rig.death_handoff.capture(sk,Vector3.ZERO,.01),"real Enemy initial turn sample")
    enemy.rotation.y+=.02
    sk.force_update_all_bone_transforms();await get_tree().process_frame
    expect(enemy._rig.death_handoff.capture(sk,Vector3.ZERO,.01),"real Enemy final turn sample")
    enemy._die(false)
    expect(enemy._rig.death_presenter.started,"turning Enemy uses production presenter")
    var physical:Dictionary=enemy._rig.death_presenter._context.bone_motion
    expect(physical.abdomen.angular.distance_to(Vector3.UP*2)<.001,"production adapter preserves sampled abdomen angular velocity")
    expect(enemy._rig.death_ragdoll.bodies.abdomen.angular_velocity.distance_to(Vector3.UP*2)<.001,"actual physical abdomen starts with sampled angular velocity")
    expect(physical.size()==16 and enemy._rig.death_handoff.consumed(),"complete angular handoff is consumed once")
    var fallback:Dictionary=enemy._rig._ragdoll_motion({},Vector3(1,0,0))
    expect(fallback.abdomen.angular.is_zero_approx() and fallback.abdomen.linear==Vector3(1,0,0),"cold or legacy callers keep zero spin and root linear fallback")
    var registry=enemy._rig.death_registry
    registry.clear_all()
    await get_tree().physics_frame;await get_tree().physics_frame
    world.free()
    print("DEATH_ANGULAR_HANDOFF_DONE checks=%d failures=%d"%[checks,failures])
    AudioManager.request_quit(failures)
