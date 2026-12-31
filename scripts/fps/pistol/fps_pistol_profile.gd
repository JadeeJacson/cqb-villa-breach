extends RefCounted
## Seconds; the state machine dispatches every marker, including skipped render frames.
const EYE_RELIEF_M=0.30
const Frame = preload("res://scripts/fps/core/fps_view_frame.gd")
# FOV 68→75（画框契约）后曾按相似变换补偿：整位矢量 ×tan(34°)/tan(37.5°)≈0.879；
# 2026-11-04 前移修订再沿视线轴前移 0.06（z -0.325→-0.265，见 FpsViewFrame）。
const HIP_POSITION=Vector3(0.132,-0.110,-0.265) # Lower-right only; ADS has its own centered pose.
# G17 only. Each contact is dispatched once by the FSM, including skipped frames.
# Controls affect sight/arm motion only. Keep aim rays and camera recoil unchanged.
const G17_HANDLING := Vector3(0.94, 1.32, 40.0)
const G17_HANDLING_SD := Vector3(0.90, 1.12, 39.0)
const G17_AUDIO := {
    "mag_release":["p17_latch", -11.0, 1.0],
    "mag_draw":["p17_glove", -14.0, 1.0],
    "mag_seat":["p17_seat", -9.0, 1.0],
    "slide_release":["p17_return", -9.0, 1.0],
    "remove":["p17_latch", -13.0, 0.95],
    "replace":["p17_seat", -12.0, 0.96],
    "slide_pull":["p17_pull", -12.0, 1.0],
    "return_slide":["p17_return", -12.0, 0.94],
    "touch":["p17_glove", -14.0, 1.05],
    "release_hand":["p17_glove", -17.0, 0.91],
}
static func make() -> Dictionary:
    return {"id":"pistol", "capacity":17, "auto":false, "fire_interval":0.16,
        "ads_time":0.13, "view_fov":Frame.VM_FOV, "eye_relief_m":EYE_RELIEF_M,
        "presentation_poses":{"throw":{"pos":Vector3(0.025,-0.025,0.015),"rot":Vector3(-4,6,5)}},
        "draw":{"dur":0.36}, "holster":{"dur":0.22},
        "melee":{"dur":0.45,"markers":{"hit":0.15}},
        "throw":{"dur":0.85,"markers":{"release":0.30}},
        "interact":{"dur":0.50,"markers":{"use":0.25}}, "inspect":{"dur":2.6},
        "reload_tac":{"dur":1.82,"commit":"mag_seat","markers":{
            "mag_release":0.24,"mag_stow":0.64,"mag_draw":0.80,"mag_seat":1.40}},
        "reload_empty":{"dur":2.14,"commit":"mag_seat","markers":{
            "mag_release":0.24,"mag_stow":0.64,"mag_draw":0.80,"mag_seat":1.40,"slide_release":1.76}}}
