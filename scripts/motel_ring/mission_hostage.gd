extends Hostage
## Same civilian rules/skin, plus furnished dynamic-leaf retreat. No teleport.
func _ready()->void:
    super._ready()
    add_to_group("motel_civilians")
func _physics_process(delta:float)->void:
    if has_meta("villa_door_recovery"):
        var traffic:Node=get_meta("villa_door_recovery")
        if is_instance_valid(traffic) and traffic.recover(self,delta):
            if _rig!=null:_rig.update(delta,Vector2(velocity.x,velocity.z).length())
            return
    super._physics_process(delta)
func _move_door_recovery(delta:float)->void:
    if _nav==null:return
    var dir:=_nav.get_next_path_position()-global_position;dir.y=0
    var want:=dir.normalized()*EVAC_SPEED if dir.length()>.04 else Vector3.ZERO
    velocity.x=want.x;velocity.z=want.z;velocity.y-=GRAVITY*delta
    move_and_slide()
