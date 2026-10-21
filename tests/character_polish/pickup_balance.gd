extends "res://tests/character_gameplay/weapon_pickup.gd"
func run() -> void:
    Effects.level_root=self
    var f:=StaticBody3D.new();f.collision_layer=1
    var cs:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(20,.2,20);cs.shape=box;cs.position.y=-.1;f.add_child(cs);add_child(f)
    await get_tree().physics_frame
    var e:=make_enemy();var a=e._rig.pickup;var sk:Skeleton3D=e._rig.actor.skeleton;e._rebel()
    var max_single:=0.0;var max_gaze_step:=0.0;var last_gaze:Vector3=e._rig.gaze_forward();var grasped:=false;var max_bone_scale_error:=0.0
    var reference:Array=e._rig.restraint_pose.poses.one
    var max_support_drift:=0.0;var support_anchor:=Vector3.ZERO;var anchored:=false
    for frame in 1000:
        tick(e,1.0/60)
        if a.phase in ["reach","grasp"]:
            for name:String in ["spine05","spine04","spine03","spine02","spine01"]:
                var i:=sk.find_bone(name)
                max_single=maxf(max_single,reference[i].basis.get_rotation_quaternion().angle_to(sk.get_bone_pose_rotation(i)))
            var foot:=sk.to_global(S.point(sk,"foot.L"))
            if not anchored:support_anchor=foot;anchored=true
            max_support_drift=maxf(max_support_drift,foot.distance_to(support_anchor))
        var gaze:Vector3=e._rig.gaze_forward()
        max_gaze_step=maxf(max_gaze_step,last_gaze.angle_to(gaze));last_gaze=gaze
        for i in sk.get_bone_count():max_bone_scale_error=maxf(max_bone_scale_error,(sk.get_bone_pose_scale(i)-Vector3.ONE).length())
        if a.held:grasped=true
        if not a.active():break
        if frame%30==0:await get_tree().physics_frame
    ok(rad_to_deg(max_single)<46,"pickup back bend distributed; largest single spine joint below 46deg (%.2f)"%rad_to_deg(max_single))
    ok(grasped and e.state==Enemy.State.COMBAT,"distributed posture still reaches original prop and completes: "+a.reason)
    ok(max_support_drift<.006,"planted forward support foot stable during reach/grasp (%.4fm)"%max_support_drift)
    ok(rad_to_deg(max_gaze_step)<5.0,"pickup gaze continuous below 5deg per physics frame (%.3f)"%rad_to_deg(max_gaze_step))
    ok(max_bone_scale_error<.001,"no bone scaling to fake reach")
    print("[PICKUP-BALANCE] checks=%d failed=%d max_spine_deg=%.3f max_gaze_step_deg=%.3f support_drift=%.5f"%[checks,failed,rad_to_deg(max_single),rad_to_deg(max_gaze_step),max_support_drift])
    clear(e);Effects.level_root=null;AudioManager.request_quit(failed)
