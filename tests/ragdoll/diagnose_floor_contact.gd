extends Node3D
## Mechanism-only: clones production primary colliders into uncoupled rigid bodies.
## No skeleton, joints, contact guard, forced freeze, or acceptance-gate changes.
const Character=preload("res://scripts/characters/v2/character_v2.gd")
const Ragdoll=preload("res://scripts/characters/ragdoll/character_ragdoll.gd")
const Contacts=preload("res://scripts/characters/ragdoll/death_contacts.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:failures+=1;print("FAIL ",label)
func _ready()->void:call_deferred("run")
func run()->void:
    var floor:=StaticBody3D.new();var fs:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(80,.3,80);fs.shape=box;floor.position.y=-.15;floor.add_child(fs);add_child(floor)
    var actor=Character.new();actor.initial_clip="ready_idle";add_child(actor);await get_tree().process_frame
    var rag=Ragdoll.new();actor.add_child(rag);check(rag.configure(actor.skeleton,actor.animation_player)=="","production collider setup")
    for ccd in [false,true]:
        var samples:Array=[]
        for part in ["thigh_L","forearm_L","foot_L"]:
            for spin in [0.0,6.0]:
                var source:PhysicalBone3D=rag.bodies[part]
                var body:=RigidBody3D.new();body.mass=source.mass;body.linear_damp=source.linear_damp;body.angular_damp=source.angular_damp;body.continuous_cd=ccd;body.collision_layer=2;body.collision_mask=1
                var material:=PhysicsMaterial.new();material.friction=.85;material.bounce=0.0;body.physics_material_override=material
                var shape:=CollisionShape3D.new();shape.shape=source.get_child(0).shape.duplicate();shape.transform=source.get_child(0).transform;body.add_child(shape)
                body.position=Vector3(float(samples.size())*3-9,1.2,0);body.rotation.z=1.1;add_child(body)
                var low:=INF
                for point in Contacts.shape_extent_points(shape):low=minf(low,point.y)
                body.position.y+=.5-low;body.angular_velocity=Vector3(0,0,spin)
                samples.append({"part":part,"spin":spin,"body":body,"shape":shape,"depth":0.0,"depth_frame":-1,"rest_frames":0,"settled_frame":-1,"finite":true,"tail":[]})
        for frame in 250:
            await get_tree().physics_frame
            for sample in samples:
                var body:RigidBody3D=sample.body
                sample.finite=sample.finite and body.global_transform.is_finite() and body.linear_velocity.is_finite() and body.angular_velocity.is_finite()
                var low:=INF
                for point in Contacts.shape_extent_points(sample.shape):low=minf(low,point.y)
                var depth:=maxf(0.0,-low)
                if depth>sample.depth:sample.depth=depth;sample.depth_frame=frame
                if frame>=242:sample.tail.append({"frame":frame,"y":body.position.y,"vy":body.linear_velocity.y,"wz":body.angular_velocity.z,"depth":depth})
                if body.linear_velocity.length()<=.05 and body.angular_velocity.length()<=.1:
                    sample.rest_frames+=1
                    if sample.rest_frames>=30 and sample.settled_frame<0:sample.settled_frame=frame
                else:sample.rest_frames=0
        for sample in samples:
            var body:RigidBody3D=sample.body
            check(sample.finite,"finite "+sample.part)
            print("FLOOR_CONTACT ",JSON.stringify({"ccd":ccd,"part":sample.part,"initial_spin":sample.spin,"max_depth_m":sample.depth,"depth_frame":sample.depth_frame,"settled_frame":sample.settled_frame,"final_linear":body.linear_velocity.length(),"final_angular":body.angular_velocity.length(),"sleeping":body.sleeping,"shape":sample.shape.shape.get_class(),"tail":sample.tail}))
            body.queue_free()
        await get_tree().physics_frame
    actor.queue_free();floor.queue_free();await get_tree().process_frame
    print("[FLOOR-CONTACT-DIAGNOSTIC] checks=%d failed=%d"%[checks,failures]);AudioManager.request_quit(failures)
