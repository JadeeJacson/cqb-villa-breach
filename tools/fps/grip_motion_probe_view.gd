extends "res://scripts/fps/ak/fps_ak_reload_view.gd"
## Offline sampling adapter; holding clock samples must not be mistaken for static ADS tests.
func surface_samples(mode:String) -> Array:
    if mode!="hold_motion":return super.surface_samples(mode)
    var out:=[["rest",0.0]]
    for clock in [0.5,1.0,2.0,3.0,5.0]:out.append(["hold_hip_%.1f"%clock,0.0,clock])
    for clock in [1.0,2.0,3.0]:out.append(["hold_ads_%.1f"%clock,1.0,clock])
    return out
func apply_surface_sample(s:Array) -> void:
    if str(s[0]).begins_with("hold_"):
        reset_demo();motion_clock=float(s[2]);sample(float(s[1]))
    else:super.apply_surface_sample(s)
