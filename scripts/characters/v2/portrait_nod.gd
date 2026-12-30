extends SkeletonModifier3D
## One deliberate gallery gesture, never an autonomous motion or scene lookup.
## Only local rotations on the upper neck and head are changed. The native
## modifier stack restores the underlying animated pose after skinning.
const BONES := [&"neck02", &"neck03", &"head"]
const ANGLES := [3.0, 4.0, 6.0]
const LOWER := 0.28
const HOLD := 0.12
const RISE := 0.40
const DURATION := LOWER + HOLD + RISE
var elapsed := -1.0
var _joints := PackedInt32Array()
var _down_axis := Vector3.ZERO

func configure(sk:Skeleton3D)->bool:
    active=false
    _joints.clear()
    if sk==null:return false
    for name:StringName in BONES:
        var i:=sk.find_bone(name)
        if i<0 or (not _joints.is_empty() and sk.get_bone_parent(i)!=_joints[-1]):
            _joints.clear()
            return false
        _joints.append(i)
    var left:=sk.find_bone("eye.L")
    var right:=sk.find_bone("eye.R")
    if left<0 or right<0:
        _joints.clear()
        return false
    var eyes:=(sk.get_bone_global_rest(left).origin+sk.get_bone_global_rest(right).origin)*0.5
    var forward:=(eyes-sk.get_bone_global_rest(_joints[-1]).origin).slide(Vector3.UP)
    if forward.length_squared()<0.000001:
        _joints.clear()
        return false
    # Imported skeleton space is not the world/viewer space. The line from
    # the skull pivot to the eyes distinguishes nodding from raising the chin.
    _down_axis=forward.normalized().cross(Vector3.DOWN).normalized()
    return true

func begin()->bool:
    if elapsed>=0.0 or _joints.size()!=BONES.size():return false
    elapsed=0.0
    active=true
    return true

func _process_modification_with_delta(delta:float)->void:
    if elapsed<0.0:return
    elapsed+=maxf(delta,0.0)
    if elapsed>=DURATION:
        elapsed=-1.0
        active=false
        return
    var sk:=get_skeleton()
    if sk==null:return
    var weight:=smoothstep(0.0,LOWER,elapsed)
    if elapsed>LOWER+HOLD:weight=1.0-smoothstep(LOWER+HOLD,DURATION,elapsed)
    # Reorient the bind-space anatomical axis with the current base animation.
    var head:=_joints[-1]
    var head_motion:=sk.get_bone_global_pose(head).basis*sk.get_bone_global_rest(head).basis.inverse()
    var lateral:=(head_motion*_down_axis).normalized()
    for j in _joints.size():
        var bone:=_joints[j]
        var parent:=sk.get_bone_parent(bone)
        var parent_frame:=sk.get_bone_global_pose(parent).basis.orthonormalized()
        var local_axis:=(parent_frame.inverse()*lateral).normalized()
        var delta_rotation:=Quaternion(local_axis,deg_to_rad(ANGLES[j])*weight)
        sk.set_bone_pose_rotation(bone,(delta_rotation*sk.get_bone_pose_rotation(bone)).normalized())
