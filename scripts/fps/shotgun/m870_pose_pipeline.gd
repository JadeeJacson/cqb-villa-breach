extends "res://scripts/fps/core/fps_pose_pipeline.gd"
## Scale M870 action targets BEFORE residual continuity, not the final composed transform.
## Unchanged shared AK pipeline; springs and sprint remain independent layers.
var action_gains:Dictionary={}

func _action_target(action:int,progress:float) -> Dictionary:
    var pose:Dictionary=super._action_target(action,progress)
    var gain:=float(action_gains.get(action,1.0))
    pose["pos"]=(pose["pos"] as Vector3)*gain
    pose["rot"]=(pose["rot"] as Vector3)*gain
    return pose
