extends Node3D
const Exhibit:=preload("res://scenes/labs/neutral_portrait_exhibit.tscn")
const Writer:=preload("res://tests/visuals/neutral_rest_review_export.gd")
const REST:="neutral/rest_breath"
const WAVE:="neutral/hello_once"
var checks:=0
var failed:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:failed+=1;print("NEUTRAL_DIGIT_FAIL ",label)
func _ready()->void:run.call_deferred()
func sample(pl:AnimationPlayer,sk:Skeleton3D,clip:String,time:float)->Array[Transform3D]:
    pl.play(clip,0);pl.seek(time,true);pl.pause();pl.advance(0)
    sk.force_update_all_bone_transforms()
    var pose:Array[Transform3D]=[]
    for i in sk.get_bone_count():pose.append(sk.get_bone_global_pose(i))
    return pose
func point(pose:Array[Transform3D],sk:Skeleton3D,name:String)->Vector3:
    return pose[sk.find_bone(name)].origin
func bend(pose:Array[Transform3D],sk:Skeleton3D,s:String,d:int)->float:
    var p1:=point(pose,sk,"finger%d-1.%s"%[d,s])
    var p2:=point(pose,sk,"finger%d-2.%s"%[d,s])
    var p3:=point(pose,sk,"finger%d-3.%s"%[d,s])
    return rad_to_deg((p2-p1).angle_to(p3-p2))
func equal_pose(a:Array[Transform3D],b:Array[Transform3D])->bool:
    for i in a.size():
        if not a[i].is_equal_approx(b[i]):return false
    return true
func write_poses(path:String,sk:Skeleton3D,poses:Dictionary)->bool:
    var data:Dictionary={}
    for name:String in poses:
        var pose:Array[Transform3D]=poses[name]
        var rows:Dictionary={}
        for i in pose.size():
            var t:=pose[i];var p:=t.origin;var q:=t.basis.get_rotation_quaternion()
            rows[sk.get_bone_name(i)]={"p":[p.x,p.y,p.z],"q":[q.x,q.y,q.z,q.w]}
        data[name]=rows
    var f:=FileAccess.open(path,FileAccess.WRITE)
    if f==null:return false
    f.store_string(JSON.stringify(data,"  "));f.close();return true
func run()->void:
    var old:=GameState.ui_reduced_motion;GameState.ui_reduced_motion=true
    var view:=Exhibit.instantiate();add_child(view)
    for i in 4:await get_tree().process_frame
    var a:Node3D=view.actor;var sk:Skeleton3D=a.skeleton;var pl:AnimationPlayer=a.animation_player
    ck(sk.get_bone_count()==164 and view.paused and a.current_clip==REST,"real default neutral portrait")
    var rest:=sample(pl,sk,REST,0.0)
    var inhale:=sample(pl,sk,REST,2.1)
    var end:=sample(pl,sk,REST,4.2)
    ck(equal_pose(rest,end),"neutral breathing loop still closes exactly")
    var by_side:Dictionary={}
    for side in ["L","R"]:
        var bends:Array[float]=[]
        for digit in range(2,6):
            var angle:=bend(rest,sk,side,digit)
            bends.append(angle)
            ck(angle>18 and angle<38,"moderate relaxed bend in %s digit %d"%[side,digit])
            ck(absf(bend(inhale,sk,side,digit)-angle)<.002,"breathing does not deform finger curl angle")
            for segment in [1,2]:
                var first:=sk.find_bone("finger%d-%d.%s"%[digit,segment,side])
                var second:=sk.find_bone("finger%d-%d.%s"%[digit,segment+1,side])
                ck(absf(rest[first].origin.distance_to(rest[second].origin)-sk.get_bone_global_rest(first).origin.distance_to(sk.get_bone_global_rest(second).origin))<.0001,"original phalanx lengths")
        ck(bends[3]>bends[0]+2,"naturally graded little-to-index curl on "+side)
        by_side[side]=bends
        print("NEUTRAL_DIGIT_BENDS ",side," ",bends)
    for i in 4:
        ck(absf(by_side.L[i]-by_side.R[i])<.02,"mirrored handed curl "+str(i))
    var start:=sample(pl,sk,WAVE,0.0)
    var open:=sample(pl,sk,WAVE,1.3)
    var returned:=sample(pl,sk,WAVE,3.2)
    ck(equal_pose(rest,start) and equal_pose(rest,returned),"greeting begins and ends at exact relaxed neutral")
    for digit in range(2,6):
        ck(bend(open,sk,"R",digit)<6,"greeting maintains original open hand gesture")
        ck(absf(bend(open,sk,"L",digit)-by_side.L[digit-2])<.002,"opposite hand stays relaxed")
    var args:=OS.get_cmdline_user_args()
    if args.size()==1:
        ck(write_poses(args[0].path_join("bones.json"),sk,{"rest":rest,"open":open}),"actual bone samples exported")
        for pair in [["rest",REST,0.0],["open",WAVE,1.3]]:
            sample(pl,sk,pair[1],pair[2])
            var exported:=Writer.save_visible_pose(self,a,args[0].path_join(pair[0]+".glb"))
            ck(exported.ok and exported.count==9,"actual visible character mesh export "+pair[0])
    GameState.ui_reduced_motion=old
    view.free()
    print("[NEUTRAL-DIGITS] checks=%d failed=%d"%[checks,failed])
    AudioManager.request_quit(int(failed>0))
