extends SceneTree
## Real views/rig, no game inventory. Numeric framing/rotations, NOT final skin collision acceptance.
const Pistol=preload("res://scripts/fps/pistol/fps_pistol_view.gd")
const Rifle=preload("res://scripts/fps/ak/fps_ak_v4_view.gd")
const OldAK=preload("res://scripts/fps/ak/fps_ak_presentation.gd")
var checks=0
var failed=0
func check(ok:bool,label:String):
    checks+=1
    if not ok:failed+=1;print("[FPS-FRAMING] FAIL ",label)
func _initialize():call_deferred("run")
func run():
    var cam=Camera3D.new();root.add_child(cam);cam.current=true;cam.near=0.01
    var p=Pistol.new();p.camera=cam;p.automatic=false;root.add_child(p)
    var r=Rifle.new();r.camera=cam;r.automatic=false;root.add_child(r)
    check(p.failure.is_empty() and r.failure.is_empty(),"both real views assemble")
    if not p.failure.is_empty() or not r.failure.is_empty():quit(1);return
    var positions={};var scales={}
    for v in [p,r]:
        var pp=[];var ss=[]
        for i in v.skeleton.get_bone_count():pp.append(v.skeleton.get_bone_pose_position(i));ss.append(v.skeleton.get_bone_pose_scale(i))
        positions[v]=pp;scales[v]=ss
    for dims in [Vector2i(1280,720),Vector2i(960,720),Vector2i(1920,1080)]:
        # Projection uses the logical viewport, not OS window pixels. The shipped
        # canvas_items stretch keeps 1280x720 unless changed explicitly here.
        # Test all three actual viewport sizes; do not relax the .1px ADS gate.
        root.content_scale_size=dims;root.size=dims
        await process_frame
        await process_frame
        check(root.get_visible_rect().size.is_equal_approx(Vector2(dims)),"requested logical viewport applied "+str(dims))
        cam.fov=68;p.sample(0)
        var rear=p.Shared.find_named(p.weapon,"WPN_SightRear")
        var old=Transform3D(Basis.from_euler(Vector3(-.07,-.06,0)),Vector3(.10,-.09,-.34))
        var before=cam.unproject_position(old*rear.position);var after=cam.unproject_position(rear.global_position)
        check(after.x>before.x+10,"pistol hip moves right "+str(dims))
        check(after.y>before.y+10,"pistol hip moves down "+str(dims))
        for fov in [55,68,80]:
            cam.fov=fov
            for ads in [0.0,0.25,0.5,0.75,1.0]:
                p.sample(ads)
                var thumb=p.weapon.to_local(p.IK.world(p.skeleton,p.skeleton.find_bone("finger1-3.R")).origin)
                check(thumb.distance_to(Vector3(-.024,-.018,.018))<0.0001,"right thumb wraps left rear, not vertical AK thumb")
                var knuckle=p.weapon.to_local(p.IK.world(p.skeleton,p.skeleton.find_bone("finger1-2.R")).origin)
                check(knuckle.z>.045 and knuckle.y<0,"right thumb around rear strap below slide")
                check(p.contact_error.R<.002 and p.contact_error.L<.002,"pistol reachable ADS interpolation")
                if ads==1:
                    check(cam.unproject_position(rear.global_position).distance_to(Vector2(dims)*.5)<.1,"pistol ADS remains centered")
        cam.fov=75
        for ads in [0.0,0.25,0.5,0.75,1.0]:
            r.sample(ads)
            var old_pose=OldAK.pose(ads);var moved=r._presentation_pose(ads)
            check(is_equal_approx(moved.origin.z,old_pose.origin.z-.06),"AK forward exactly 6cm")
            check(moved.basis.get_rotation_quaternion().is_equal_approx(old_pose.basis.get_rotation_quaternion()),"AK orientation unchanged")
            check(r.contact_error.R<.002 and r.contact_error.L<.002,"AK both hands follow")
            # 2026-10-25 制作人观感裁决：整套视图模型 ×0.90（ViewModelScale 壳），表观距离由壳的 z 前移补回
            check(r.vm_scale_node!=null and r.vm_scale_node.scale.is_equal_approx(Vector3.ONE*.90),"AK viewmodel assembly scaled 0.90 via wrapper")
            check(r.vm_scale_node!=null and r.vm_scale_node.is_ancestor_of(r.weapon) and r.vm_scale_node.is_ancestor_of(r.arms),"scale wrapper owns both gun and arms")
            if ads==1:
                check(cam.unproject_position(r.optic.to_global(r.optic.lens_center)).distance_to(Vector2(dims)*.5)<.1,"AK ADS optical center retained")
                check(absf(r.eye_distance()-.187)<.002,"AK eye distance increases .127 to .187m")
        # Fixed 50mm cross-section in the receiver frame: forward translation must reduce apparent size.
        var old_hip=OldAK.pose(0);var new_hip=r._presentation_pose(0)
        var l=Vector3(-.025,.04,0);var rr=Vector3(.025,.04,0)
        var old_w=cam.unproject_position(old_hip*l).distance_to(cam.unproject_position(old_hip*rr))
        var new_w=cam.unproject_position(new_hip*l).distance_to(cam.unproject_position(new_hip*rr))
        check(new_w<old_w*.85,"AK receiver projected width reduced, not model scale")
        print("[FPS-FRAMING] viewport=",dims," pistol sight delta_px=",after-before," AK receiver width ratio=",new_w/old_w)
    for v in [p,r]:
        for i in v.skeleton.get_bone_count():
            check(v.skeleton.get_bone_pose_position(i).is_equal_approx(positions[v][i]),"bone position preserved")
            check(v.skeleton.get_bone_pose_scale(i).is_equal_approx(scales[v][i]),"bone scale preserved")
        check(v.solver_failures.is_empty(),"no unreachable targets")
    p.queue_free();r.queue_free();await process_frame
    print("[FPS-FRAMING] checks=",checks," failed=",failed)
    quit(0 if failed==0 else 1)
