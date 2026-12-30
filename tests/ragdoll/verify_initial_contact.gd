extends Node3D
## Regression for collision-filter priming, not whole-body contact acceptance.
const Character=preload("res://scripts/characters/v2/character_v2.gd")
const Ragdoll=preload("res://scripts/characters/ragdoll/character_ragdoll.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String):
    checks+=1
    if not ok:
        failures+=1
        print("FAIL ",label)
func _ready():call_deferred("run")
func run():
    var floor_body:=StaticBody3D.new()
    var collision:=CollisionShape3D.new()
    var shape:=BoxShape3D.new();shape.size=Vector3(40,.3,40)
    collision.shape=shape;floor_body.add_child(collision);floor_body.position.y=-.15;add_child(floor_body)
    for yaw in [0.0,1.1]:
        for delay in [0,6]:
            var tag:="yaw="+str(yaw)+" delay="+str(delay)
            var actor=Character.new();actor.position.y=.015;actor.rotation.y=yaw;add_child(actor)
            await get_tree().process_frame
            actor.animation_player.pause();actor.animation_player.seek(.37,true);actor.skeleton.force_update_all_bone_transforms()
            var rag=Ragdoll.new();actor.add_child(rag)
            check(rag.configure(actor.skeleton,actor.animation_player)=="",tag+" configure")
            check(not rag.simulator.active and not rag.simulator.is_simulating_physics(),tag+" no second animation writer")
            var masks_match:=true
            for bone:PhysicalBone3D in rag.bodies.values():
                masks_match=masks_match and PhysicsServer3D.body_get_collision_mask(bone.get_rid())==bone.collision_mask and PhysicsServer3D.body_get_collision_layer(bone.get_rid())==0
                PhysicsServer3D.body_set_max_contacts_reported(bone.get_rid(),8)
            check(masks_match,tag+" server masks match before activation; ray-invisible layer0")
            for frame in delay:await get_tree().physics_frame
            check(rag.begin_death(Vector3.ZERO,"chest",Vector3.ZERO,rag.bodies.chest.global_position)=="",tag+" begin")
            var deepest:=[0.0,0.0];var first:=[-1,-1]
            for frame in 12:
                await get_tree().physics_frame
                for side in 2:
                    var bone:PhysicalBone3D=rag.bodies["foot_L" if side==0 else "foot_R"]
                    var collider:CollisionShape3D=bone.get_child(0);var cap:CapsuleShape3D=collider.shape
                    var half:=maxf(cap.height*.5-cap.radius,0)
                    var y:=minf((collider.global_position+collider.global_basis.y*half).y,(collider.global_position-collider.global_basis.y*half).y)-cap.radius
                    deepest[side]=maxf(deepest[side],-y)
                    var direct:=PhysicsServer3D.body_get_direct_state(bone.get_rid())
                    if direct.get_contact_count()>0 and first[side]<0:first[side]=frame
            for side in 2:
                print("INITIAL_CONTACT ",tag," side=",side," max_depth=",deepest[side]," first_contact=",first[side])
                check(deepest[side]<=.02,tag+" initial sole penetration <=2cm side"+str(side))
                check(first[side]>=0 and first[side]<=7,tag+" no delayed initial contact side"+str(side))
            actor.free();await get_tree().process_frame
    print("INITIAL_CONTACT_DONE checks=",checks," failures=",failures)
    get_tree().quit(1 if failures else 0)
