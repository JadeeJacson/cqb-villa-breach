extends Node3D
## Full reinforcement AI. Exposed-center and sheltered-office-back fixtures.
## A rifleman firing successfully across the lobby must not be forced to melee.
const B=preload("res://scripts/motel_ring/mission_builder.gd")
const Rein=preload("res://scripts/world/reinforcements.gd")
var checks:Array=[]
func check(label:String,ok:bool,details:Variant=null)->void:
    checks.append({"name":label,"ok":ok,"details":details});print("[MOTEL-PRESSURE] ",label,": ",ok," ",details)
func _ready()->void:
    seed(20261023)
    GameState.mission=2;set_meta("motel_operation",2)
    Engine.time_scale=4;Engine.physics_ticks_per_second=240
    var built:Dictionary=await B.initialize(self)
    check("world_ready",built.ok,built)
    if built.ok:
        var total_damage:=0.0
        var center:Vector3=B.point(self,B.state(self).spec.hold)
        var trial:=0
        for fixture in [{"id":"exposed_center","point":center,"near_required":false},{"id":"sheltered_office_back","point":center+Vector3(0,0,2.0),"near_required":true}]:
            check(fixture.id+"_physical_start",B.fit_error(self,B.state(self),fixture.point).is_empty(),fixture.point)
            var player:=Player.new();player.position=fixture.point;add_child(player);player.set_physics_process(false);player.hp=10000.0
            for id in B.state(self).spec.ingress:
                # Fixed sequential seeds are declared before testing, not selected
                # after seeing which seeds pass. Production AI is unmodified.
                var trial_seed:=20261023+trial;trial+=1;seed(trial_seed)
                var label:String=fixture.id+"_"+id
                var rein:=Rein.new();add_child(rein);rein.set_process(false)
                var raw:=B.point(self,id)
                player.cam.look_at(player.cam.global_position+(player.position-raw),Vector3.UP)
                rein.setup(self,null,B,[raw],[],12,player.position)
                for i in 4:await get_tree().physics_frame
                var spawned:bool=rein._spawn_one(0)
                check("spawn_"+label,spawned,{"seed":trial_seed,"hidden":rein._hidden_from(player.position+Vector3.UP*1.6,raw),"fit":B.reinforcement_fits(self,raw)})
                if spawned:
                    var enemy:Enemy=instance_from_id(rein.spawned_ids[-1]);var origin:=enemy.position
                    var closest:=INF;var damage_start:=player.hp;var frames:=0
                    var travelled:=0.0;var last:=enemy.position;var entered_building:=false
                    for i in 3600:
                        await get_tree().physics_frame
                        closest=minf(closest,Vector2(enemy.position.x-player.position.x,enemy.position.z-player.position.z).length())
                        travelled+=enemy.position.distance_to(last);last=enemy.position;frames=i+1
                        entered_building=entered_building or (absf(enemy.position.x)<16.0 and absf(enemy.position.z)<13.0)
                        var advanced:bool=closest<3.8 if fixture.near_required else entered_building and travelled>5.0
                        if advanced and player.hp<damage_start:break
                    check("furnished_reinforcement_class_"+label,enemy.get_script()==preload("res://scripts/motel_ring/mission_enemy.gd"))
                    var advanced:bool=closest<3.8 if fixture.near_required else entered_building and travelled>5.0
                    check("pressure_"+label,advanced and player.hp<damage_start,{"seed":trial_seed,"origin":origin,"end":enemy.position,"entered_building":entered_building,"closest_m":closest,"near_required":fixture.near_required,"near_threshold_m":3.8,"travelled_m":travelled,"sim_seconds":frames/60.0,"player_damage":damage_start-player.hp,"nav_giveups":enemy.nav_giveups,"aligned":enemy._rig.weapon_aligned(enemy._tgt_eye()),"state":enemy.state,"sees":enemy._can_see_node(player)})
                    total_damage+=damage_start-player.hp
                    enemy.queue_free()
                rein.queue_free()
                for i in 4:await get_tree().physics_frame
            player.queue_free()
            for i in 4:await get_tree().physics_frame
        check("real_enemy_damage_occurred",total_damage>0,total_damage)
    var drained:bool=await AudioManager.drain_playbacks(1000)
    check("native_audio_playbacks_retired",drained,{"pending":AudioManager.pending_playback_count()})
    var failures:=checks.filter(func(x):return not x.ok).size()
    FileAccess.open("user://motel-mission-pressure.json",FileAccess.WRITE).store_string(JSON.stringify({"scope":"6 full-AI single-actor trials, exposed center requires entry and live damage; sheltered office retains <3.8m AND live damage; static high-health player, fixed seeds, not crowd balance","checks":checks,"failures":failures},"  "))
    print("[MOTEL-PRESSURE-COMPLETE] checks=",checks.size()," failures=",failures)
    AudioManager.stop_all();Effects.level_root=null
    for c in get_children():c.queue_free()
    for i in 4:await get_tree().process_frame
    get_tree().quit(0 if failures==0 else 1)
