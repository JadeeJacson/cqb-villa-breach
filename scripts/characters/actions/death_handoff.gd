extends RefCounted
## Allocation-bounded one-shot bridge from the final production pose to an external death presenter.
## It owns no HP, weapon, corpse, physics, scoring or lifecycle resources.
const SEGMENTS=["pelvis","spine01","spine02","head","upperarm01.L","lowerarm01.L","upperarm01.R","lowerarm01.R","upperleg01.L","lowerleg01.L","foot.L","upperleg01.R","lowerleg01.R","foot.R","wrist.L","wrist.R"]
var previous:Array[Transform3D]=[]
var current:Array[Transform3D]=[]
var velocities:Array[Vector3]=[]
var _scratch:Array[Transform3D]=[]
var _bone_indices:Array[int]=[]
var _skeleton_id:=0
var _bone_count:=0
var ready:=false
var serial:=0
var presented_serial:=-1
var capture_count:=0
var context_count:=0
func _init()->void:
    previous.resize(SEGMENTS.size());current.resize(SEGMENTS.size());velocities.resize(SEGMENTS.size());_scratch.resize(SEGMENTS.size())
func reset() -> void:
    for i in SEGMENTS.size():previous[i]=Transform3D.IDENTITY;current[i]=Transform3D.IDENTITY;velocities[i]=Vector3.ZERO
    ready=false;presented_serial=-1;capture_count=0;context_count=0
    _bone_indices.clear();_skeleton_id=0;_bone_count=0
func capture(sk:Skeleton3D,root_velocity:Vector3,delta:float) -> bool:
    if sk==null or not root_velocity.is_finite() or not is_finite(delta) or delta<=0.0:return false
    if _skeleton_id!=sk.get_instance_id() or _bone_count!=sk.get_bone_count():
        _bone_indices.clear()
        for name:String in SEGMENTS:
            var index:=sk.find_bone(name)
            if index<0:return false
            _bone_indices.append(index)
        _skeleton_id=sk.get_instance_id();_bone_count=sk.get_bone_count()
        # A replacement skeleton is a new motion stream, not a teleport impulse.
        capture_count=0;ready=false
    var root:Transform3D=sk.global_transform if sk.is_inside_tree() else sk.transform
    for i in SEGMENTS.size():
        var frame:=root*sk.get_bone_global_pose(_bone_indices[i])
        if not frame.is_finite():return false
        _scratch[i]=frame
    if capture_count>0:
        for i in SEGMENTS.size():
            var linear:Vector3=(_scratch[i].origin-current[i].origin)/delta
            if linear.length_squared()<.000001:linear=root_velocity
            velocities[i]=linear
        ready=true
    # Three owned buffers rotate only after ALL samples validated. No per-tick array.
    var recycled:Array[Transform3D]=previous
    previous=current;current=_scratch;_scratch=recycled
    capture_count+=1
    return true
func make_context(root_velocity:Vector3,hit_position:Vector3,hit_direction:Vector3,impulse_ns:float,part:String,head:bool,seed:int) -> Dictionary:
    if not ready or not root_velocity.is_finite() or not hit_position.is_finite() or not hit_direction.is_finite():return {}
    if not is_finite(impulse_ns) or impulse_ns<0.0 or hit_direction.length_squared()<.000001:return {}
    if presented_serial==serial:return {}
    var motion:Dictionary={}
    for i in SEGMENTS.size():
        var value:Vector3=velocities[i]
        if not value.is_finite():return {}
        motion[SEGMENTS[i]]=value
    serial+=1;context_count+=1
    return {"handoff_serial":serial,"root_velocity":root_velocity,"bone_motion":motion,"impact":{"position":hit_position,"direction":hit_direction.normalized()},"impulse_ns":impulse_ns,"part":part,"is_head":head,"seed":seed}
func mark_presented(value:int) -> bool:
    if value!=serial or value<=0 or presented_serial==value:return false
    presented_serial=value
    return true
func consumed() -> bool:return presented_serial==serial and serial>0
func debug_metrics()->Dictionary:return {"captures":capture_count,"contexts":context_count,"ready":ready,"serial":serial,"consumed":consumed()}
