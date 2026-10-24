extends Node3D
## Actual production Player input controller / Buddy nav motor on both stairs.
const Builder=preload("res://scripts/motel_ring/mission_builder.gd")
var checks:Array=[]
var player:Player
var buddy:Buddy
func check(label:String,ok:bool,details:Variant=null)->void:
    checks.append({"name":label,"ok":ok,"details":details})
    print("[MOTEL-TRAVERSAL] ",label,": ",ok," ",details)
func _ready()->void:
    var result:Dictionary=await Builder.initialize(self)
    check("world_ready",result.ok,result)
    if result.ok:
        player=Player.new();player.position=Builder.get_player_entry_for(self);add_child(player);player.set_physics_process(false)
        buddy=Builder.make_buddy();buddy.position=Builder.get_buddy_entry_for(self);add_child(buddy);buddy.set_physics_process(false)
        buddy._nav.avoidance_enabled=false
        var state:Dictionary=Builder.state(self)
        for id in ["p.stairs.w","p.stairs.ne"]:
            var portal:Dictionary=state.definition.portals[id]
            var lower:=Builder.D.vec3(portal.start)
            var upper:=Builder.D.vec3(portal.end)
            for reverse in [false,true]:
                var a:=upper if reverse else lower
                var b:=lower if reverse else upper
                var suffix:="_down" if reverse else "_up"
                var walked:Dictionary=await walk_player(a,b)
                check("Player_"+id+suffix,walked.ok,walked)
                player.position=Builder.get_player_entry_for(self);player.velocity=Vector3.ZERO
                var followed:Dictionary=await walk_buddy(a,b)
                check("Buddy_"+id+suffix,followed.ok,followed)
                buddy.position=Builder.get_buddy_entry_for(self);buddy.velocity=Vector3.ZERO
    # Explicitly wait for audio-thread retirement, not an arbitrary frame count.
    var drained:bool=await AudioManager.drain_playbacks(1000)
    check("native_audio_playbacks_retired",drained,{"pending":AudioManager.pending_playback_count()})
    var failures:=checks.filter(func(x):return not x.ok).size()
    FileAccess.open("user://motel-mission-traversal.json",FileAccess.WRITE).store_string(JSON.stringify({"scope":"production Player input + Buddy _move_nav; fixture resets only at route starts, no teleport during traversal","engine":Engine.get_version_info().string,"checks":checks,"failures":failures},"  "))
    print("[MOTEL-TRAVERSAL-COMPLETE] checks=",checks.size()," failures=",failures)
    AudioManager.stop_all();Effects.level_root=null
    for child in get_children():child.queue_free()
    for i in 3:await get_tree().process_frame
    get_tree().quit(0 if failures==0 else 1)
func walk_player(a:Vector3,b:Vector3)->Dictionary:
    player.global_position=a+Vector3.UP*.03;player.velocity=Vector3.ZERO
    for i in 8:
        await get_tree().physics_frame
        player._physics_process(1.0/60)
    var displacement:=b-a;displacement.y=0
    player._yaw=atan2(-displacement.x,-displacement.z);player.rotation.y=player._yaw
    Input.action_press("move_forward")
    var reached:=false
    var frames:=0
    for i in 600:
        await get_tree().physics_frame
        player._physics_process(1.0/60);frames=i+1
        var error:=Vector2(player.position.x-b.x,player.position.z-b.z).length()
        if error<.18 and absf(player.position.y-b.y)<.25:reached=true;break
    Input.action_release("move_forward")
    return {"ok":reached,"frames":frames,"end":player.position,"target":b}
func walk_buddy(a:Vector3,b:Vector3)->Dictionary:
    buddy.global_position=a+Vector3.UP*.03;buddy.velocity=Vector3.ZERO
    buddy._nav.target_desired_distance=.15
    buddy._nav.path_desired_distance=.20
    buddy._nav.target_position=b
    for i in 3:await get_tree().physics_frame
    var reached:=false
    var frames:=0
    for i in 900:
        await get_tree().physics_frame
        buddy._move_nav(2.5,1.0/60);frames=i+1
        if Vector2(buddy.position.x-b.x,buddy.position.z-b.z).length()<.25 and absf(buddy.position.y-b.y)<.25:reached=true;break
    return {"ok":reached,"frames":frames,"end":buddy.position,"target":b}
