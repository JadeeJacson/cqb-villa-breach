extends Node3D
## Live standard-health Player/V4 weapon versus full Enemy AI at three map locations.
## Scripted aim and controlled starts, not human balance/full mission certification.
const B=preload("res://scripts/motel_ring/mission_builder.gd")
var checks:Array=[]
func check(label:String,ok:bool,detail:Variant=null)->void:
    checks.append({"name":label,"ok":ok,"details":detail});print("[MOTEL-COMBAT] ",label,": ",ok," ",detail)
func _ready()->void:
    seed(20261023);GameState.difficulty=1;GameState.level_variant=1
    Engine.time_scale=2;Engine.physics_ticks_per_second=120
    var built:Dictionary=await B.initialize(self);check("world_ready",built.ok,built)
    if built.ok:
        var locations:Array=[{"id":"office","p":Vector3(4.8,0,10.2),"e":Vector3(6.5,0,11.4)},{"id":"courtyard","p":Vector3(-2,0,0),"e":Vector3(4.5,0,-.6)},{"id":"upper_north_corridor","p":Vector3(0,3.3,-6.8),"e":Vector3(2.3,3.3,-6.8)}]
        for row in locations:
            var fit:bool=B.fit_error(self,B.state(self),row.p).is_empty() and B.fit_error(self,B.state(self),row.e).is_empty()
            check(row.id+"_physical_starts",fit)
            if not fit:continue
            var player:=Player.new();player.position=row.p+Vector3.UP*.03;add_child(player)
            var enemy:=B.make_enemy();enemy.position=row.e+Vector3.UP*.03;enemy.kind=Enemy.Kind.RIFLE;enemy.behavior="hold";enemy.patrol_points=[enemy.position];enemy.rotation.y=atan2(-(player.position-enemy.position).x,-(player.position-enemy.position).z);add_child(enemy)
            for i in 8:await get_tree().physics_frame
            var weapon:Weapon=player.weapon_mgr.weapons[0];var ammo:=weapon.ammo_in_mag;var start_hp:=player.hp
            Input.action_press("aim");Input.action_press("fire")
            for frame in 600:
                await get_tree().physics_frame
                if enemy.is_dead or player.is_dead:break
                var direction:Vector3=enemy.global_position+Vector3.UP*1.3-player.cam.global_position
                player._yaw=atan2(-direction.x,-direction.z);player._pitch=atan2(direction.y,Vector2(direction.x,direction.z).length())
            Input.action_release("fire");Input.action_release("aim")
            check(row.id+"_real_rounds_fired",weapon.ammo_in_mag<ammo,{"before":ammo,"after":weapon.ammo_in_mag})
            check(row.id+"_enemy_defeated_by_gun",enemy.is_dead,{"enemy_hp":enemy.hp,"player_hp":player.hp})
            check(row.id+"_standard_health_survived",not player.is_dead and start_hp==100.0,{"start_hp":start_hp,"end_hp":player.hp})
            player.queue_free();enemy.queue_free()
            for i in 8:await get_tree().physics_frame
    # Explicitly wait for audio-thread retirement, not an arbitrary frame count.
    var drained:bool=await AudioManager.drain_playbacks(1000)
    check("native_audio_playbacks_retired",drained,{"pending":AudioManager.pending_playback_count()})
    var failures:=checks.filter(func(x):return not x.ok).size()
    FileAccess.open("user://motel-mission-combat.json",FileAccess.WRITE).store_string(JSON.stringify({"scope":"three live combat samples, actual fire input/V4/ballistics/AI, standard 100 HP; scripted aim/starts, not full mission/human balance","checks":checks,"failures":failures},"  "))
    print("[MOTEL-COMBAT-COMPLETE] checks=",checks.size()," failures=",failures)
    AudioManager.stop_all();Effects.level_root=null
    for c in get_children():c.queue_free()
    for i in 4:await get_tree().process_frame
    get_tree().quit(0 if failures==0 else 1)
