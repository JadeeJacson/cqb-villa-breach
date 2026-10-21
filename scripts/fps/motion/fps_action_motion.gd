extends RefCounted
## Reusable stateless action reaction, sampled by absolute action time (seconds).
## No inventory, input, camera, skeleton, marker dispatch or per-frame accumulator.
## Profile entries: at, duration, attack (0..1), rebound (0..1), move (m), turn (rad).
## `at` is the positive force peak. Both lobes have zero value and slope at their ends.
## Evaluate BEFORE contact IK; never add this transform to hands independently.
## Time-warped smoothstep for authored mechanism strokes, not semantic event timing.
## drive>1: hold/prepare then accelerate; drive<1: move early then settle. C1 for drive>0.5.
static func progress(u:float, drive:float=1.0) -> float:
    var x:=pow(clampf(u,0.0,1.0),clampf(drive,0.55,3.0))
    return x*x*(3.0-2.0*x)

static func pulse(t:float, at:float, duration:float, attack:float, rebound:float) -> float:
    if duration<=0.0:return 0.0
    var a:=clampf(attack,0.05,0.95)
    var u:float=(t-at)/duration+a*0.5
    if u<=0.0 or u>=1.0:return 0.0
    if u<a:return pow(sin(PI*u/a),2.0)
    return -clampf(rebound,0.0,1.0)*pow(sin(PI*(u-a)/(1.0-a)),2.0)

static func sample(t:float, profile:Array, strength:float=1.0) -> Transform3D:
    var move:=Vector3.ZERO
    var turn:=Vector3.ZERO
    for entry in profile:
        var w:=pulse(t,float(entry.at),float(entry.duration),float(entry.attack),float(entry.rebound))
        move+=(entry.move as Vector3)*w
        turn+=(entry.turn as Vector3)*w
    return Transform3D(Basis.from_euler(turn*strength),move*strength)

## Windowed analytic damped oscillation: deterministic and C1 at both ends.
## Smooth attack prevents a velocity jump; finite tail avoids a pop when an action finishes.
static func damped_wave(t:float, at:float, duration:float, cycles:float=2.5, damping:float=5.0) -> float:
    if duration<=0.0:return 0.0
    var u:float=(t-at)/duration
    if u<=0.0 or u>=1.0:return 0.0
    var attack:=1.0-exp(-40.0*u)
    var tail:=1.0-smoothstep(0.65,1.0,u)
    return attack*exp(-maxf(0.0,damping)*u)*sin(TAU*cycles*u)*tail
