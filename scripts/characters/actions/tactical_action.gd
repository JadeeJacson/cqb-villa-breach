extends RefCounted
## Deterministic presentation-only tactical action contract.
## Never writes actor/root transforms, navigation, damage, aim ownership or doors.
const Solver=preload("res://scripts/characters/hold/pose_solver.gd")
const NONE:="none"
const THRESHOLD:="threshold"
const YIELD:="yield"
const PRESSURE:="pressure"
const DURATIONS={THRESHOLD:.46,YIELD:.38,PRESSURE:.30}
var mode:=NONE
var clock:=0.0
var side:=0.0
var strength:=0.0
var serial:=0
var weight:=0.0
var chest_pitch:=0.0
var chest_roll:=0.0
var weapon_compress:=0.0
var pelvis_shift:=0.0
func active() -> bool:return mode!=NONE
func begin_threshold(direction:float) -> bool:
    return _begin(THRESHOLD,signf(direction),1.0)
func begin_yield(direction:float,amount:float=1.0) -> bool:
    return _begin(YIELD,signf(direction),clampf(amount,0.0,1.0))
func react_to_pressure(direction:float,amount:float) -> bool:
    # A stronger pressure event may replace a weaker one; door/yield ownership wins.
    if mode in [THRESHOLD,YIELD] or not is_finite(amount) or amount<=0.0:return false
    if mode==PRESSURE and amount<=strength:return false
    return _begin(PRESSURE,signf(direction),clampf(amount,0.0,1.0))
func _begin(next:String,direction:float,amount:float) -> bool:
    if next not in DURATIONS:return false
    mode=next;clock=0.0;side=direction if absf(direction)>.01 else 1.0;strength=amount;serial+=1
    return true
func cancel() -> void:
    mode=NONE;clock=0.0;side=0.0;strength=0.0
    weight=0.0;chest_pitch=0.0;chest_roll=0.0;weapon_compress=0.0;pelvis_shift=0.0
func advance(delta:float,protected:bool=false) -> void:
    if protected:cancel();return
    if not active() or not is_finite(delta) or delta<=0.0:return
    clock+=minf(delta,.1)
    if clock>=float(DURATIONS[mode]):cancel()
    else:_recompute()
func _recompute() -> void:
    var t:=clampf(clock/float(DURATIONS[mode]),0.0,1.0)
    var envelope:=sin(t*PI)
    weight=envelope*strength;chest_pitch=0.0;chest_roll=0.0;weapon_compress=0.0;pelvis_shift=0.0
    if mode==THRESHOLD:
        chest_roll=deg_to_rad(4.0)*side*envelope;weapon_compress=.045*envelope;pelvis_shift=.028*side*envelope
    elif mode==YIELD:
        chest_roll=deg_to_rad(6.0)*side*weight
        chest_pitch=deg_to_rad(3.0)*weight
        weapon_compress=.065*weight
        pelvis_shift=.040*side*weight
    elif mode==PRESSURE:
        # Torso braces first, arms follow. Both settle by the original 300 ms deadline.
        weight=strength*smoothstep(0.0,.20,t)*(1.0-smoothstep(.20,1.0,t))
        chest_roll=deg_to_rad(5.0)*side*weight
        chest_pitch=-deg_to_rad(5.0)*weight
        weapon_compress=.055*strength*smoothstep(.08,.34,t)*(1.0-smoothstep(.34,1.0,t))
func sample() -> Dictionary:
    return {"mode":mode,"weight":weight,"side":side,"chest_pitch":chest_pitch,"chest_roll":chest_roll,"weapon_compress":weapon_compress,"pelvis_shift":pelvis_shift}
func apply_current(sk:Skeleton3D,support:Transform3D) -> void:
    _apply_pose(sk,support,weight,chest_pitch,chest_roll,weapon_compress)
static func apply(sk:Skeleton3D,value:Dictionary,support:Transform3D) -> void:
    _apply_pose(sk,support,float(value.get("weight",0.0)),float(value.get("chest_pitch",0.0)),float(value.get("chest_roll",0.0)),float(value.get("weapon_compress",0.0)))
static func _apply_pose(sk:Skeleton3D,support:Transform3D,pose_weight:float,pitch:float,roll:float,compress:float) -> void:
    if pose_weight<=.00001:return
    var chest:=sk.find_bone("spine02")
    var basis:=sk.get_bone_global_pose(chest).basis
    basis=Basis(Vector3.RIGHT,pitch)*Basis(Vector3.BACK,roll)*basis
    Solver.set_global_basis(sk,chest,basis)
    # Compress the complete shared grip; both arms move together and the motor/root never moves.
    var right:=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
    right.origin+=right.basis.z*compress
    Solver.arm(sk,"R",right,Solver.point(sk,"lowerarm01.R"))
    Solver.arm(sk,"L",right*support,Solver.point(sk,"lowerarm01.L"))
