extends Node
## Actual lab animation_finished callback, not manual capture switching.
func _ready()->void:
    var lab:Node3D=load("res://scripts/characters/v2/character_v2_stand_crouch_lab.gd").new()
    add_child(lab)
    for i in 8:await get_tree().process_frame
    var actor:Node3D=lab.actor
    if not actor.load_failure.is_empty():get_tree().quit(1);return
    var visited:Array[String]=[]
    var previous:Array[Vector3]=[]
    var max_step:=0.0
    var samples:=0
    var begin:=Time.get_ticks_msec()
    while Time.get_ticks_msec()-begin<8200:
        await get_tree().process_frame
        var current:String=actor.animation_player.current_animation
        if visited.is_empty() or visited[-1]!=current:visited.append(current)
        var points:Array[Vector3]=[]
        for bone in 164:
            var p:Vector3=actor.skeleton.get_bone_global_pose(bone).origin
            points.append(p)
            if not previous.is_empty():max_step=maxf(max_step,p.distance_to(previous[bone]))
        previous.assign(points)
        samples+=1
    var failures:=0
    if visited!=["stand_to_crouch","crouch_to_stand","stand_to_crouch","crouch_to_stand","stand_to_crouch"]:failures+=1
    if samples<400:failures+=1
    if max_step>0.030:failures+=1
    var result:={"checks":3,"failures":failures,"samples":samples,"visited":visited,"max_bonepoint_step_m":max_step,"scope":"actual lab automatic callback two cycles; max-fps60 headless, not human-input or hardware timing acceptance"}
    var file:=FileAccess.open(OS.get_environment("CQB_CROUCH_PLAYBACK_REPORT"),FileAccess.WRITE)
    file.store_string(JSON.stringify(result,"  "))
    print("STAND_CROUCH_AUTOPLAY_DONE ",JSON.stringify(result))
    get_tree().quit(0 if failures==0 else 1)
