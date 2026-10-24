extends Node3D
## Sustained actual Enemy locomotion: physical motor,16 directions and real generated clips.
## New R3 gates: <=3cm mid-stance world slip; <=5mm overlap of existing foot proxies.
var checks:=0
var failures:=0
func expect(value:bool,label:String)->void:
    checks+=1
    if not value:failures+=1;push_error(label)
func _ready()->void:run.call_deferred()
func run()->void:
    Effects.level_root=self
    var floor_body:=StaticBody3D.new();floor_body.collision_layer=1
    var collision:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(100,.2,100)
    collision.shape=box;collision.position.y=-.1;floor_body.add_child(collision);add_child(floor_body)
    var actor:=Enemy.new();add_child(actor);actor.set_process(false);actor.set_physics_process(false)
    var sk:Skeleton3D=actor._rig.actor.skeleton
    var rest_feet:Dictionary={}
    for side:String in ["L","R"]:rest_feet[side]=sk.get_bone_global_rest(sk.find_bone("foot."+side))
    for low in [false,true]:
        for direction in 8:
            var velocity:=Vector3(sin(direction*PI/4),0,-cos(direction*PI/4))*(.8 if low else 1.55)
            var max_drift:=0.0;var min_gap:=100.0;var max_grip:=0.0;var finite:=true;var samples:=0
            var anchors:Dictionary={};var periods:Dictionary={};var movement:=""
            for frame in 180:
                await get_tree().physics_frame
                actor.state=Enemy.State.COMBAT;actor._crouch_amt=1.0 if low else 0.0;actor._aim_pitch=0.0;actor._lean_amt=0.0
                actor.velocity=velocity+Vector3(0,-.1,0);actor.move_and_slide();actor._update_rig(1.0/60.0)
                if frame<30:continue # Exclude blend-in, not sustained stance.
                movement=actor._rig.movement
                var spec:Dictionary=actor._rig.actor.MOTIONS[movement]
                var player:AnimationPlayer=actor._rig.actor.animation_player
                var phase:=fposmod(player.current_animation_position/maxf(player.current_animation_length,.001),1.0)
                var proxy:Dictionary={}
                for side:String in ["L","R"]:
                    var bone:=sk.find_bone("foot."+side);var pose:=sk.global_transform*sk.get_bone_global_pose(bone)
                    finite=finite and pose.is_finite()
                    var p:=fposmod(phase+(.5 if side=="R" else 0.0),1.0)
                    if p>.10 and p<float(spec.stance)-.05:
                        if not anchors.has(side):anchors[side]=pose.origin;periods[side]=0
                        var anchor:Vector3=anchors[side];max_drift=maxf(max_drift,Vector2(pose.origin.x-anchor.x,pose.origin.z-anchor.z).length());samples+=1;periods[side]+=1
                    else:anchors.erase(side)
                    # Exactly the existing foot capsule from ragdoll_v2.json:
                    # radius .045, global-rest tip (0,-.015,.15), full height=tip.length.
                    var tip:=Vector3(0,-.015,.15);var rest:Transform3D=rest_feet[side]
                    var body_frame:=pose*rest.affine_inverse()*Transform3D(Basis(Quaternion(Vector3.UP,tip.normalized())),rest.origin+tip*.5)
                    var half_spine:=maxf(0,tip.length()*.5-.045)
                    proxy[side]=[body_frame.origin-body_frame.basis.y*half_spine,body_frame.origin+body_frame.basis.y*half_spine]
                var pair:=Geometry3D.get_closest_points_between_segments(proxy.L[0],proxy.L[1],proxy.R[0],proxy.R[1])
                min_gap=minf(min_gap,pair[0].distance_to(pair[1])-.09)
                var right:=sk.get_bone_global_pose(sk.find_bone("wrist.R"));var left:=sk.get_bone_global_pose(sk.find_bone("wrist.L"))
                max_grip=maxf(max_grip,left.origin.distance_to((right*actor._rig.actor.support_grip).origin))
            expect(samples>30 and max_drift<=.03,movement+" sustained planted-foot slip <=3cm")
            expect(min_gap>=-.005,movement+" existing foot proxies overlap <=5mm")
            expect(finite and max_grip<.006,movement+" finite poses and support grip retained")
            print("DIRECTIONAL_FOOT_CASE ",JSON.stringify({"movement":movement,"frames":180,"samples":samples,"max_stance_drift_m":max_drift,"min_foot_proxy_gap_m":min_gap,"max_support_error_m":max_grip}))
    print("DIRECTIONAL_FOOT_QUALITY_DONE checks=%d failures=%d"%[checks,failures]);AudioManager.request_quit(failures)
