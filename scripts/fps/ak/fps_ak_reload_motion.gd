extends RefCounted
## AK-specific action reactions. Shared sampler owns the math, this profile owns character.
## Markers remain requests in Timeline/Rules; these curves never dispatch gameplay events.
## Deliberately subtle: short sharp latch force, slower opposite settling, no random shake.
const Motion=preload("res://scripts/fps/motion/fps_action_motion.gd")
const Timeline=preload("res://scripts/fps/ak/fps_reload_timeline.gd")
const PROFILE:=[
    {"at":Timeline.T_REACH,"duration":0.22,"attack":0.28,"rebound":0.28,"move":Vector3(0,-0.0008,0.0012),"turn":Vector3(0.004,0,-0.003)},
    {"at":Timeline.T_CLEAR,"duration":0.24,"attack":0.35,"rebound":0.20,"move":Vector3(0,0.0010,0.0006),"turn":Vector3(-0.003,0,0.002)},
    {"at":Timeline.T_DRAW,"duration":0.22,"attack":0.35,"rebound":0.18,"move":Vector3(-0.0005,0.0006,0),"turn":Vector3(0,0.002,-0.002)},
    {"at":Timeline.T_HOOK,"duration":0.16,"attack":0.25,"rebound":0.25,"move":Vector3(0,0.0007,0.0007),"turn":Vector3(-0.003,0,0.002)},
    {"at":Timeline.T_SEAT,"duration":0.27,"attack":0.22,"rebound":0.32,"move":Vector3(0,0.0015,-0.0018),"turn":Vector3(-0.007,0.002,0.004)}
]
static func sample(t:float) -> Transform3D:
    return Motion.sample(t,PROFILE)
