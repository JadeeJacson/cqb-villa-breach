extends RefCounted
## Allocation-bounded one-shot bridge from the final production pose to an external death presenter.
## It owns no HP, weapon, corpse, physics, scoring or lifecycle resources.
const SEGMENTS=["pelvis","spine01","spine03","head","upperarm01.L","lowerarm01.L","upperarm01.R","lowerarm01.R","upperleg01.L","lowerleg01.L","foot.L","upperleg01.R","lowerleg01.R","foot.R","wrist.L","wrist.R"]
const MAX_ANGULAR_SPEED:=20.0 # rad/s; discontinuous animation poses must not create unbounded spin.
var previous:Array[Transform3D]=[]
var current:Array[Transform3D]=[]
var velocities:Array[Vector3]=[]
var angular_velocities:Array[Vector3]=[]
var ready:=false
var serial:=0
var presented_serial:=-1
var capture_count:=0
var context_count:=0
func _init()->void:
    previous.resize(SEGMENTS.size());current.resize(SEGMENTS.size());velocities.resize(SEGMENTS.size());angular_velocities.resize(SEGMENTS.size())
func reset() -> void:
    for i in SEGMENTS.size():previous[i]=Transform3D.IDENTITY;current[i]=Transform3D.IDENTITY;velocities[i]=Vector3.ZERO;angular_velocities[i]=Vector3.ZERO
    ready=false;presented_serial=-1;capture_count=0;context_count=0
func capture(sk:Skeleton3D,root_velocity:Vector3,delta:float) -> bool:
    if sk==null or not root_velocity.is_finite() or not is_finite(delta) or delta<=0.0:return false
    var root:Transform3D=sk.global_transform if sk.is_inside_tree() else sk.transform
    var next:Array[Transform3D]=[];next.resize(SEGMENTS.size())
    for i in SEGMENTS.size():
        var bone:=sk.find_bone(SEGMENTS[i])
        if bone<0:return false
        var frame:=root*sk.get_bone_global_pose(bone)
        if not frame.is_finite():return false
        next[i]=frame
    if capture_count>0:
        previous=current
        for i in SEGMENTS.size():
            var linear:Vector3=(next[i].origin-previous[i].origin)/delta
            if linear.length_squared()<.000001:linear=root_velocity
            velocities[i]=linear
            # q_next * inverse(q_previous) is a WORLD-space rotation increment.
            var before:=previous[i].basis.orthonormalized().get_rotation_quaternion()
            var after:=next[i].basis.orthonormalized().get_rotation_quaternion()
            var rotation_delta:Quaternion=(after*before.inverse()).normalized()
            if rotation_delta.w<0.0:rotation_delta=-rotation_delta
            var vector:=Vector3(rotation_delta.x,rotation_delta.y,rotation_delta.z)
            var sine:=vector.length()
            angular_velocities[i]=Vector3.ZERO if sine<0.0000001 else vector/sine*minf(2.0*atan2(sine,rotation_delta.w)/delta,MAX_ANGULAR_SPEED)
        ready=true
    current=next;capture_count+=1
    return true
func make_context(root_velocity:Vector3,hit_position:Vector3,hit_direction:Vector3,impulse_ns:float,part:String,head:bool,seed:int) -> Dictionary:
    if not ready or not root_velocity.is_finite() or not hit_position.is_finite() or not hit_direction.is_finite():return {}
    if not is_finite(impulse_ns) or impulse_ns<0.0 or hit_direction.length_squared()<.000001:return {}
    if presented_serial==serial:return {}
    var motion:Dictionary={}
    var angular_motion:Dictionary={}
    for i in SEGMENTS.size():
        var value:Vector3=velocities[i]
        if not value.is_finite():return {}
        if not angular_velocities[i].is_finite():return {}
        motion[SEGMENTS[i]]=value
        angular_motion[SEGMENTS[i]]=angular_velocities[i]
    serial+=1;context_count+=1
    return {"handoff_serial":serial,"root_velocity":root_velocity,"bone_motion":motion,"bone_angular_motion":angular_motion,"impact":{"position":hit_position,"direction":hit_direction.normalized()},"impulse_ns":impulse_ns,"part":part,"is_head":head,"seed":seed}
func mark_presented(value:int) -> bool:
    if value!=serial or value<=0 or presented_serial==value:return false
    presented_serial=value
    return true
func consumed() -> bool:return presented_serial==serial and serial>0
func debug_metrics()->Dictionary:return {"captures":capture_count,"contexts":context_count,"ready":ready,"serial":serial,"consumed":consumed()}
