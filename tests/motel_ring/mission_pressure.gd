extends Node3D
## Actual reinforcement spawn + complete Enemy perception/state/motor/fire.
## One actor per ingress trial, high-health stationary test operator. Not balance QA.
const B=preload("res://scripts/motel_ring/mission_builder.gd")
const Rein=preload("res://scripts/world/reinforcements.gd")
var checks:Array=[]
func check(label:String,ok:bool,details:Variant=null)->void:
    checks.append({"name":label,"ok":ok,"details":details});print("[MOTEL-PRESSURE] ",label,": ",ok," ",details)
func _ready()->void:
    GameState.mission=2;set_meta("motel_operation",2)
    Engine.time_scale=4;Engine.physics_ticks_per_second=240
    var built:Dictionary=await B.initialize(self)
    check("world_ready",built.ok,built)
    if built.ok:
        var player:=Player.new();player.position=B.point(self,B.state(self).spec.hold);add_child(player);player.set_physics_process(false);player.hp=10000.0
        var total_damage:=0.0
        for id in B.state(self).spec.ingress:
            var rein:=Rein.new();add_child(rein);rein.set_process(false)
            var raw:=B.point(self,id)
            player.cam.look_at(player.cam.global_position+(player.position-raw),Vector3.UP)
            rein.setup(self,null,B,[raw],[],12,player.position)
            for i in 4:await get_tree().physics_frame
            var spawned:bool=rein._spawn_one(0)
            check("spawn_"+id,spawned,{"hidden":rein._hidden_from(player.position+Vector3.UP*1.6,raw),"fit":B.reinforcement_fits(self,raw)})
            if spawned:
                var enemy:Enemy=instance_from_id(rein.spawned_ids[-1]);var origin:=enemy.position
                var closest:=INF;var damage_start:=player.hp;var frames:=0
                var travelled:=0.0;var last:=enemy.position
                for i in 3600:
                    await get_tree().physics_frame
                    closest=minf(closest,Vector2(enemy.position.x-player.position.x,enemy.position.z-player.position.z).length())
                    travelled+=enemy.position.distance_to(last);last=enemy.position;frames=i+1
                    if closest<3.8 and player.hp<damage_start:break
                check("furnished_reinforcement_class_"+id,enemy.get_script()==preload("res://scripts/motel_ring/mission_enemy.gd"))
                check("pressure_reaches_and_fires_"+id,closest<3.8 and player.hp<damage_start,{"origin":origin,"end":enemy.position,"closest_m":closest,"travelled_m":travelled,"sim_seconds":frames/60.0,"player_damage":damage_start-player.hp,"nav_giveups":enemy.nav_giveups,"aligned":enemy._rig.weapon_aligned(enemy._tgt_eye()),"quiet":enemy._quiet_in_cover(),"cooldown":enemy._fire_cooldown,"mag":enemy._mag,"muzzle":enemy._muzzle.global_position,"state":enemy.state,"sees":enemy._can_see_node(player),"eye":enemy._eye_pos(),"player":player.position,"hit":str(enemy._ray(enemy._eye_pos(),(player.position+Vector3.UP*1.15-enemy._eye_pos()).normalized(),10,7))})
                total_damage+=damage_start-player.hp
                enemy.queue_free()
            rein.queue_free()
            for i in 4:await get_tree().physics_frame
        check("real_enemy_damage_occurred",total_damage>0,total_damage)
    var failures:=checks.filter(func(x):return not x.ok).size()
    FileAccess.open("user://motel-mission-pressure.json",FileAccess.WRITE).store_string(JSON.stringify({"scope":"actual spawn and full Enemy AI, one actor per ingress trial; stationary high-health operator; not full crowded combat/balance","checks":checks,"failures":failures},"  "))
    print("[MOTEL-PRESSURE-COMPLETE] checks=",checks.size()," failures=",failures)
    AudioManager.stop_all();Effects.level_root=null
    for c in get_children():c.queue_free()
    for i in 4:await get_tree().process_frame
    get_tree().quit(0 if failures==0 else 1)
