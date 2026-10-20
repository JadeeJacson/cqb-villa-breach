extends "res://tests/verify.gd"
func _check_flush_density() -> void:
    var p:=_player()
    for n in _group("enemies"):
        var e:=n as Enemy
        if e!=null and not e.is_dead and e.kind!=Enemy.Kind.RUSH:
            print("[DIAG-FLUSH] pos=",e.global_position," player=",p.global_position," dead=",p.is_dead," distance=",e.global_position.distance_to(p.global_position)," windup=",e._flush_windup," state=",e.state)
            break
    super._check_flush_density()
func _tick_arrest() -> void:
    if _cuff_stage==3 and _cuff_frames in [1,60,149]:
        print("[DIAG-ARREST] frame=",_cuff_frames," st=",_dmg_enemy.state," hesitate=",_dmg_enemy._hesitate_t," stun=",_dmg_enemy._stun_timer," process=",_dmg_enemy.is_physics_processing()," can=",_dmg_enemy.can_process()," pm=",_dmg_enemy.process_mode," paused=",get_tree().paused," pickup=",_dmg_enemy._rig.pickup.phase," playerdead=",_player().is_dead)
    super._tick_arrest()
    if _cuff_stage==0 and _cuff_frames>150:
        print("[DIAG] stop at original arrest failure; not a release result")
        get_tree().quit(42)
