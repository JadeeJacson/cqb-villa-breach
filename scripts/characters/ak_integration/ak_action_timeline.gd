extends RefCounted
## Frozen first contact/reload slice. Pure motion sampling; no inventory side effects.
const DURATION := 5.1
const EVENTS := [
    [0.55,"grasp_old"], [0.70,"release_latch"], [1.20,"old_clear"],
    [2.10,"stow_old"], [2.55,"grasp_new"], [3.55,"hook_front"],
    [4.15,"lock_magazine"], [5.10,"finished"]]
const FRONT_PIVOT := Vector3(0,0.06,-0.042)
const ROCK_ANGLE := deg_to_rad(24.0)

static func smoother5(value: float) -> float:
    var x := clampf(value,0.0,1.0)
    return x*x*x*(10.0 + x*(-15.0+6.0*x))

static func between(time: float, begin: float, finish: float) -> float:
    return smoother5((time-begin)/(finish-begin))

static func mix(a: Transform3D, b: Transform3D, weight: float) -> Transform3D:
    return Transform3D(a.basis.slerp(b.basis,weight),a.origin.lerp(b.origin,weight))

static func rocked(seated: Transform3D, angle: float, separation: float = 0.0) -> Transform3D:
    var turn := Basis(Vector3.RIGHT,angle)
    return seated * Transform3D(turn,FRONT_PIVOT-turn*FRONT_PIVOT+Vector3(0,-separation,0))

static func old_mag(time: float, seated: Transform3D, pouch: Transform3D) -> Transform3D:
    if time <= 0.70: return seated
    if time <= 1.0: return rocked(seated,ROCK_ANGLE*between(time,0.70,1.0))
    var clear := rocked(seated,ROCK_ANGLE,0.10)
    if time <= 1.20: return rocked(seated,ROCK_ANGLE,0.10*between(time,1.0,1.20))
    # Outward waypoint avoids traversing the torso when stowing the magazine.
    var out := clear
    out.origin.x = -0.30
    if time <= 1.65: return mix(clear,out,between(time,1.20,1.65))
    if time <= 2.10: return mix(out,pouch,between(time,1.65,2.10))
    return pouch

static func new_mag(time: float, seated: Transform3D, pouch: Transform3D) -> Transform3D:
    if time <= 2.55: return pouch
    var approach := rocked(seated,ROCK_ANGLE,0.10)
    var out := approach
    out.origin.x = -0.30
    if time <= 3.00: return mix(pouch,out,between(time,2.55,3.00))
    if time <= 3.40: return mix(out,approach,between(time,3.00,3.40))
    if time <= 3.55: return rocked(seated,ROCK_ANGLE,0.10*(1.0-between(time,3.40,3.55)))
    if time <= 4.15: return rocked(seated,ROCK_ANGLE*(1.0-between(time,3.55,4.15)))
    return seated
