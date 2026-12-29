extends SkeletonModifier3D
## A self-contained, voluntary portrait gesture, applied after the native
## body player. No scene queries, target tracking, idle loop or shared resource edits.
const SLEW:=.145
const HOLD:=.40
const RETURN:=.235
const DURATION:=SLEW+HOLD+RETURN
var elapsed:=-1.0
var _side:=1.0
var _next_side:=1.0
var left:=-1
var right:=-1
var head:=-1

func configure(sk:Skeleton3D)->bool:
    left=sk.find_bone("eye.L");right=sk.find_bone("eye.R");head=sk.find_bone("head")
    active=false
    return left>=0 and right>=0 and head>=0

func begin()->bool:
    if elapsed>=0 or left<0 or right<0 or head<0:return false
    _side=_next_side;_next_side=-_side
    elapsed=0.0;active=true
    return true

func cancel()->void:
    elapsed=-1.0;active=false

func _process_modification_with_delta(delta:float)->void:
    if elapsed<0.0:return
    elapsed+=maxf(delta,0.0)
    if elapsed>=DURATION:cancel();return
    var weight:=1.0
    if elapsed<SLEW:weight=smoothstep(0,SLEW,elapsed)
    elif elapsed>SLEW+HOLD:weight=1.0-smoothstep(SLEW+HOLD,DURATION,elapsed)
    var sk:=get_skeleton()
    if sk==null:return
    var head_motion:=sk.get_bone_global_pose(head).basis*sk.get_bone_global_rest(head).basis.inverse()
    var eye_line:=(sk.get_bone_global_rest(left).origin-sk.get_bone_global_rest(right).origin).normalized()
    var up:=(head_motion*Vector3.UP).normalized()
    var horizontal:=(head_motion*eye_line).normalized()
    # The imported left/right local bone axes differ: rotate both around
    # the same head-space axes instead, preserving their individual centres.
    var turn:=Basis(up,deg_to_rad(16.0)*weight*_side)*Basis(horizontal,deg_to_rad(1.25)*weight)
    for i:int in [left,right]:
        var pose:=sk.get_bone_global_pose(i)
        pose.basis=turn*pose.basis
        sk.set_bone_global_pose(i,pose)
