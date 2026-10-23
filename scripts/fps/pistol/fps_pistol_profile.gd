extends RefCounted
## Seconds; the state machine dispatches every marker, including skipped render frames.
const EYE_RELIEF_M=0.30
const HIP_POSITION=Vector3(0.15,-0.125,-0.37) # Lower-right only; ADS has its own centered pose.
static func make() -> Dictionary:
    return {"id":"pistol", "capacity":17, "auto":false, "fire_interval":0.16,
        "ads_time":0.13, "view_fov":68.0, "eye_relief_m":EYE_RELIEF_M,
        "presentation_poses":{"throw":{"pos":Vector3(0.025,-0.025,0.015),"rot":Vector3(-4,6,5)}},
        "draw":{"dur":0.36}, "holster":{"dur":0.22},
        "melee":{"dur":0.45,"markers":{"hit":0.15}},
        "throw":{"dur":0.85,"markers":{"release":0.30}},
        "interact":{"dur":0.50,"markers":{"use":0.25}}, "inspect":{"dur":2.6},
        "reload_tac":{"dur":1.82,"commit":"mag_seat","markers":{
            "mag_release":0.24,"mag_stow":0.64,"mag_draw":0.80,"mag_seat":1.40}},
        "reload_empty":{"dur":2.14,"commit":"mag_seat","markers":{
            "mag_release":0.24,"mag_stow":0.64,"mag_draw":0.80,"mag_seat":1.40,"slide_release":1.76}}}
