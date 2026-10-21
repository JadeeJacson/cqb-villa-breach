extends RefCounted
## One-shot bridge from the final production animation pose to an external death presenter.
## It owns no HP, weapon, corpse, physics, scoring or lifecycle resources.
const SEGMENTS=["pelvis","spine01","spine02","head","upperarm01.L","lowerarm01.L","upperarm01.R","lowerarm01.R","upperleg01.L","lowerleg01.L","foot.L","upperleg01.R","lowerleg01.R","foot.R","wrist.L","wrist.R"]
var previous:Dictionary={}
var current:Dictionary={}
var velocities:Dictionary={}
var ready:=false
var serial:=0
var presented_serial:=-1
func reset() -> void:
    previous.clear();current.clear();velocities.clear();ready=false;presented_serial=-1
func capture(sk:Skeleton3D,root_velocity:Vector3,delta:float) -> bool:
    if sk==null or not root_velocity.is_finite() or not is_finite(delta) or delta<=0.0:return false
    var next:Dictionary={}
    var root:Transform3D=sk.global_transform if sk.is_inside_tree() else sk.transform
    for name:String in SEGMENTS:
        var bone:=sk.find_bone(name)
        if bone<0:return false
        var frame:=root*sk.get_bone_global_pose(bone)
        if not frame.is_finite():return false
        next[name]=frame
    previous=current
    current=next
    velocities.clear()
    if not previous.is_empty():
        for name:String in SEGMENTS:
            var a:Transform3D=previous[name];var b:Transform3D=current[name]
            var linear:Vector3=(b.origin-a.origin)/delta
            # Root velocity is the fallback for a numerically quiet/identical sample.
            if linear.length_squared()<.000001:linear=root_velocity
            velocities[name]=linear
        ready=true
    return true
func make_context(root_velocity:Vector3,hit_position:Vector3,hit_direction:Vector3,impulse_ns:float,part:String,head:bool,seed:int) -> Dictionary:
    if not ready or not root_velocity.is_finite() or not hit_position.is_finite() or not hit_direction.is_finite():return {}
    if not is_finite(impulse_ns) or impulse_ns<0.0 or hit_direction.length_squared()<.000001:return {}
    if presented_serial==serial:return {}
    var motion:Dictionary={}
    for name:String in SEGMENTS:
        var value:Vector3=velocities.get(name,root_velocity)
        if not value.is_finite():return {}
        motion[name]=value
    serial+=1
    return {"handoff_serial":serial,"root_velocity":root_velocity,"bone_motion":motion,"impact":{"position":hit_position,"direction":hit_direction.normalized()},"impulse_ns":impulse_ns,"part":part,"is_head":head,"seed":seed}
func mark_presented(value:int) -> bool:
    if value!=serial or value<=0 or presented_serial==value:return false
    presented_serial=value
    return true
func consumed() -> bool:return presented_serial==serial and serial>0
