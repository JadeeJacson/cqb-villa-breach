extends "res://scripts/fps/core/fps_pose_pipeline.gd"
## Scale M870 action targets BEFORE residual continuity, not the final composed transform.
## Unchanged shared AK pipeline; springs and sprint remain independent layers.
var action_gains:Dictionary={}

func _action_target(action:int,progress:float) -> Dictionary:
    var pose:Dictionary=super._action_target(action,progress)
    if action==6:
        # Long M870: regrip during windup before thrust. Peak coincides with 0.30s hit.
        # Unlike the AK's 83ms strike, this 160ms ramp does not fight cancelled-load recovery.
        var peak:=0.30/0.64
        if progress<0.22:pose=_lerp_pose({"pos":Vector3.ZERO,"rot":Vector3.ZERO},MELEE_WIND,smoothstep(0,0.22,progress))
        elif progress<peak:pose=_lerp_pose(MELEE_WIND,MELEE_STRIKE,smoothstep(0.22,peak,progress))
        else:pose=_lerp_pose(MELEE_STRIKE,{"pos":Vector3.ZERO,"rot":Vector3.ZERO},smoothstep(peak,1,progress))
        pose["env"]=_bell(progress,0.16,0.30)
    var gain:=float(action_gains.get(action,1.0))
    pose["pos"]=(pose["pos"] as Vector3)*gain
    pose["rot"]=(pose["rot"] as Vector3)*gain
    return pose
