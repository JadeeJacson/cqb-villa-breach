extends RefCounted
## AK-specific action reactions. Shared sampler owns the math, this profile owns character.
## Markers remain requests in Timeline/Rules; these curves never dispatch gameplay events.
## Art-directed stronger preview: continuous holding harmonics + action reaction + damped settling.
## Not a claim to reproduce COD code; no frame-random noise or camera/input feedback.
const Motion=preload("res://scripts/fps/motion/fps_action_motion.gd")
const Timeline=preload("res://scripts/fps/ak/fps_reload_timeline.gd")
const PROFILE:=[
    {"at":Timeline.T_REACH,"duration":0.22,"attack":0.28,"rebound":0.28,"move":Vector3(0,-0.0008,0.0012),"turn":Vector3(0.004,0,-0.003)},
    {"at":Timeline.T_CLEAR,"duration":0.24,"attack":0.35,"rebound":0.20,"move":Vector3(0,0.0010,0.0006),"turn":Vector3(-0.003,0,0.002)},
    {"at":Timeline.T_DRAW,"duration":0.22,"attack":0.35,"rebound":0.18,"move":Vector3(-0.0005,0.0006,0),"turn":Vector3(0,0.002,-0.002)},
    {"at":Timeline.T_HOOK,"duration":0.16,"attack":0.25,"rebound":0.25,"move":Vector3(0,0.0007,0.0007),"turn":Vector3(-0.003,0,0.002)},
    {"at":Timeline.T_SEAT,"duration":0.27,"attack":0.22,"rebound":0.32,"move":Vector3(0,0.0015,-0.0018),"turn":Vector3(-0.007,0.002,0.004)}
]
const REACTION_GAIN:=3.0
const RING_PROFILE:=[
    {"at":Timeline.T_REACH,"duration":0.22,"move":Vector3(0,-0.0015,0.0020),"turn":Vector3(0.008,0,-0.004)},
    {"at":Timeline.T_CLEAR,"duration":0.24,"move":Vector3(0,0.0012,0.0015),"turn":Vector3(-0.006,0,0.004)},
    {"at":Timeline.T_HOOK,"duration":0.18,"move":Vector3(0,0.0015,-0.0020),"turn":Vector3(-0.008,0,0.004)},
    {"at":Timeline.T_SEAT,"duration":0.32,"move":Vector3(0,0.0030,-0.0035),"turn":Vector3(-0.012,0.003,0.008)}
]
static func sample(t:float, strength:float=1.0) -> Transform3D:
    var move:=Vector3.ZERO
    var turn:=Vector3.ZERO
    for entry in RING_PROFILE:
        var w:=Motion.damped_wave(t,entry.at,entry.duration)
        move+=(entry.move as Vector3)*w
        turn+=(entry.turn as Vector3)*w
    return Motion.sample(t,PROFILE,REACTION_GAIN*strength)*Transform3D(Basis.from_euler(turn*strength),move*strength)

## Continuous multi-frequency breathing / muscle drift. Absolute seconds, never reload phase.
## ADs attenuates to 12%, reload to 40%; easing keeps both transitions smooth.
static func hold(clock:float, ads:float, reload_time:float, strength:float=1.0) -> Transform3D:
    var envelope:=Motion.progress(clock/0.5)
    var weight:float=envelope*lerpf(1.0,0.12,Motion.progress(ads))*(1.0-0.60*Timeline.present_weight(reload_time))*strength
    var move:=Vector3(sin(clock*0.67+0.8)*0.0018,sin(clock*1.9)*0.0022+sin(clock*4.3)*0.0005,sin(clock*1.33+0.3)*0.0014)
    var turn:=Vector3(sin(clock*1.9+0.2)*0.010+sin(clock*3.1)*0.003,sin(clock*1.3)*0.009,sin(clock+0.7)*0.014)
    return Transform3D(Basis.from_euler(turn*weight),move*weight)
