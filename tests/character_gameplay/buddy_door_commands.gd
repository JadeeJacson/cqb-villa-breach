extends Node3D
## Fresh authoritative teammate fixture, never revives a dead corpse by flipping flags.
var checks:=0
var failures:=0
var events:Array[Dictionary]=[]
func expect(value:bool,label:String)->void:
    checks+=1
    if not value:failures+=1;push_error(label)
    print("BUDDY_DOOR_CHECK ",label,": ",value)
func make_buddy(at:Vector3)->Buddy:
    var buddy:=Buddy.new();buddy.position=at;add_child(buddy);buddy.set_process(false);buddy.set_physics_process(false);return buddy
func _ready()->void:run.call_deferred()
func run()->void:
    Effects.level_root=self;seed(20261023)
    EventBus.buddy_command_changed.connect(func(actor,id,action,phase,reason):events.append({"actor":actor.get_instance_id(),"id":id,"action":action,"phase":phase,"reason":reason}))
    var floor_body:=StaticBody3D.new();floor_body.collision_layer=1
    var collision:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(40,.2,40)
    collision.shape=box;collision.position.y=-.1;floor_body.add_child(collision);add_child(floor_body)
    var buddy:=make_buddy(Vector3(.45,0,-.9));buddy.flash_count=3;buddy.frag_count=3
    expect(not buddy.is_dead and not buddy.is_downed and buddy.hp>0,"fresh command role is viable")
    for kind:String in ["breach","flash","frag"]:
        var door:=Door.create(self,Vector3.ZERO,.9,0.0);door.set_physics_process(false)
        buddy.position=door.opening_center()+Vector3(0,0,-.9);buddy.position.y=0
        for frame in 4:
            await get_tree().physics_frame
            buddy.velocity=Vector3(0,-.1,0);buddy.move_and_slide()
        if kind=="breach":buddy.command_breach(door)
        elif kind=="flash":buddy.command_crack_flash(door)
        else:buddy.command_frag(door)
        expect(buddy.command_phase=="accepted" and buddy.cmd_door==door,kind+" accepted by live role")
        for frame in 180:
            await get_tree().physics_frame
            if buddy.order==Buddy.Order.FOLLOW:break
            buddy._tick_cmd(1.0/60.0);door._physics_process(1.0/60.0);buddy._update_rig(1.0/60.0)
        expect(buddy.command_phase=="completed" and buddy.order==Buddy.Order.FOLLOW,kind+" completed through real command executor")
        expect(door.is_open if kind=="breach" else door.is_cracked() or door.is_open,kind+" actual door changed")
        if kind=="breach":
            expect(buddy._rig.tactical.mode=="threshold","opening the door starts the threshold motion")
        if kind!="breach":
            var thrown:=0
            for child in get_children():
                if child is Throwable and child.kind==kind:thrown+=1
            expect(thrown==1,kind+" creates exactly one real throwable")
            expect((buddy.flash_count if kind=="flash" else buddy.frag_count)==2,kind+" spends one munition")
        for child in get_children():
            if child is Throwable:child.queue_free()
        door.queue_free();await get_tree().physics_frame;await get_tree().physics_frame
    var downed:=make_buddy(Vector3(6,0,0));downed._go_down()
    var dead:=make_buddy(Vector3(-6,0,0));dead._die()
    var target:=Door.create(self,Vector3(0,0,5),.9,0.0);target.set_physics_process(false)
    for actor in [downed,dead]:
        for action:String in ["command_breach","command_crack_flash","command_frag"]:
            var before:=events.size();actor.call(action,target)
            expect(events.size()==before+1 and events[-1].phase=="rejected" and events[-1].reason==("buddy_dead" if actor==dead else "buddy_downed"),action+" rejects nonviable role explicitly")
    print("BUDDY_DOOR_COMMANDS_DONE checks=%d failures=%d"%[checks,failures]);AudioManager.request_quit(failures)
