extends RefCounted
## All durations/contact markers share the existing 120 Hz action clock.
const Frame = preload("res://scripts/fps/core/fps_view_frame.gd")
static func make() -> Dictionary:
    return {
        "melee_weapon":true, "ads_disabled":true, "view_fov":Frame.VM_FOV,
        "auto":false, "capacity":0, "ads_time":0.16,
        "draw":{"dur":0.42}, "holster":{"dur":0.28},
        "combo":[
            {"dur":0.48,"queue_open":0.15,"markers":{"knife_hit":0.20}},
            {"dur":0.50,"queue_open":0.16,"markers":{"knife_hit":0.22}},
            {"dur":0.66,"queue_open":0.66,"markers":{"knife_hit":0.28}}
        ],
        "inspect":{"dur":1.75}, "interact":{"dur":0.55},
        "throw":{"dur":0.85,"markers":{"release":0.30}},
        "presentation_poses":{"melee_internal":true,
            "throw":{"pos":Vector3(0,-0.16,0.02),"rot":Vector3(-12,5,-8)}}
    }
