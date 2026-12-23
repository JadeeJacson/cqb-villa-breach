extends RefCounted
## Presentation only: observe real floor/velocity, never launch or move the motor.
## No pre-launch anticipation: recovery must not delay authoritative movement.
const Solver=preload("res://scripts/characters/hold/pose_solver.gd")
const TAKEOFF_SECONDS:=.10
const LAND_SECONDS:=.22
var phase:="grounded"
var clock:=0.0
var launches:=0
var landings:=0
var _armed:=false
var _was_grounded:=false
var _contact_air_weight:=0.0
var _indices:Array[int]=[]
var _ready:Array[Transform3D]=[]
var _flight:Array[Transform3D]=[]
var _landing:Array[Transform3D]=[]
var _pelvis:=-1
func build(sk:Skeleton3D,ready:Array[Transform3D])->void:
    _indices.clear()
    _ready=ready.duplicate()
    _pelvis=sk.find_bone("pelvis")
    for side:String in ["L","R"]:
        var root:=sk.find_bone("upperleg01."+side)
        for index in sk.get_bone_count():
            var cursor:=index
            while cursor>=0:
                if cursor==root:_indices.append(index);break
                cursor=sk.get_bone_parent(cursor)
    var scratch:=Solver.clone_skeleton(sk)
    _flight=_author(scratch,.0,.16,.06)
    _landing=_author(scratch,-.09,0.0,0.0)
    scratch.free()
func _author(sk:Skeleton3D,pelvis_drop:float,lift:float,stagger:float)->Array[Transform3D]:
    Solver.apply(sk,_ready)
    var feet:Dictionary={}
    for side:String in ["L","R"]:feet[side]=sk.get_bone_global_pose(sk.find_bone("foot."+side))
    var position:=sk.get_bone_pose_position(_pelvis)
    # The pelvis parent is not necessarily world-aligned (imported rig).
    var parent:=sk.get_bone_parent(_pelvis)
    var parent_basis:=sk.get_bone_global_pose(parent).basis if parent>=0 else Basis.IDENTITY
    sk.set_bone_pose_position(_pelvis,position+parent_basis.inverse()*Vector3.UP*pelvis_drop)
    sk.force_update_all_bone_transforms()
    for side:String in ["L","R"]:
        var foot:Transform3D=feet[side]
        foot.origin+=Vector3(0,lift,stagger if side=="L" else -stagger)
        Solver.limb(sk,"upperleg01."+side,"lowerleg01."+side,"foot."+side,foot,Solver.point(sk,"lowerleg01."+side)+Vector3(0,0,.4))
    return Solver.snapshot(sk)
func cancel()->void:
    phase="grounded";clock=0.0;_armed=false;_was_grounded=false;_contact_air_weight=0.0
func active()->bool:return phase!="grounded"
func advance(delta:float,grounded:bool,vertical_speed:float,protected:bool=false)->void:
    if protected:cancel();return
    if not is_finite(delta) or delta<=0.0 or not is_finite(vertical_speed):return
    if grounded:
        if phase in ["takeoff","airborne"]:
            # Keep the visible pose on early contact; a brief step may never reach full tuck.
            _contact_air_weight=smoothstep(0.0,TAKEOFF_SECONDS,clock)
            phase="landing";clock=0.0;landings+=1
        elif phase=="landing":
            clock+=minf(delta,.1)
            if clock>=LAND_SECONDS:phase="grounded";clock=0.0
        _armed=true
    elif _armed:
        if _was_grounded:
            phase="takeoff" if vertical_speed>1.0 else "airborne"
            clock=0.0
            if phase=="takeoff":launches+=1
        else:
            clock+=minf(delta,.1)
            if phase=="takeoff" and clock>=TAKEOFF_SECONDS:phase="airborne"
            elif phase=="landing":phase="airborne";clock=0.0
    _was_grounded=grounded
func apply(sk:Skeleton3D)->void:
    if not active() or _flight.is_empty():return
    # Losing support without an upward launch must ease in just like a powered jump.
    var weight:=smoothstep(0.0,TAKEOFF_SECONDS,clock)
    var target:Array[Transform3D]=_flight
    if phase=="landing":
        # Set feet down promptly, then absorb and release the landing over .22s.
        target=_landing
        weight=1.0-smoothstep(.08,LAND_SECONDS,clock)
    for index in _indices:
        var base:=sk.get_bone_pose(index)
        var local_target:Transform3D=target[index]
        if phase=="landing":
            var contact:=base.interpolate_with(_flight[index],_contact_air_weight)
            local_target=contact.interpolate_with(local_target,smoothstep(0.0,.06,clock))
        sk.set_bone_pose(index,base.interpolate_with(local_target,weight))
    # Translation only: preserve authored upper body orientation and shared grip.
    if phase=="landing":
        var compression:=sin(clampf(clock/LAND_SECONDS,0.0,1.0)*PI)
        sk.set_bone_pose_position(_pelvis,sk.get_bone_pose_position(_pelvis).lerp(_landing[_pelvis].origin,compression))
    sk.force_update_all_bone_transforms()
