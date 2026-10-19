extends Node3D
const B=preload("res://scripts/world/villa_mission_builder.gd")
var checks:=0
var failures:=0
func check(v: bool,label: String) -> void:
    checks+=1
    if not v:failures+=1
    print("[AUTO-OK] " if v else "[AUTO-FAIL] ",label)
func _ready() -> void:_run.call_deferred()
func _run() -> void:
    var built: Dictionary=await B.initialize(self)
    check(built.ok,"formal authored full villa built")
    if not built.ok:AudioManager.request_quit(1);return
    for trial in [["probe.living","m1.lounge"],["b1.a.lounge","probe.living"],["probe.living","b1.a.lounge"]]:
        for kind in ["Buddy","Enemy"]:
            var player:=Player.new();player.position=B.point(self,trial[1]);add_child(player)
            player.set_physics_process(false);player.set_process(false)
            if kind=="Enemy":player.position=Vector3(40,0,40)
            var mover: CharacterBody3D=B.make_buddy() if kind=="Buddy" else preload("res://scripts/ai/villa_mission_enemy.gd").new()
            mover.position=B.point(self,trial[0])+Vector3.UP*.03
            if mover is Enemy:mover.behavior="rush";mover.kind=Enemy.Kind.RUSH
            add_child(mover)
            if mover is Buddy:mover._player=player
            var goal:=B.point(self,trial[1])
            for sync in 3:await get_tree().physics_frame
            if mover is Enemy:mover.alertness=100.0;mover._enter_alert(goal) # one explicit audible-target stimulus, not motor steering
            var frames:=0;var max_step:=0.0;var previous:=mover.global_position
            var reached:=false
            while frames<7200:
                var delta:=mover.global_position-goal
                if Vector2(delta.x,delta.z).length()<(3.5 if mover is Buddy else 1.2) and absf(delta.y)<.25:reached=true;break
                if mover is Enemy and frames%480==0:
                    mover.alertness=100.0;mover._enter_alert(goal) # explicit sustained ALERT intent; not perception certification
                await get_tree().physics_frame
                var step:=mover.global_position-previous
                max_step=maxf(max_step,Vector2(step.x,step.z).length());previous=mover.global_position
                frames+=1
            if not reached:
                for i in mover.get_slide_collision_count():
                    var hit:=mover.get_slide_collision(i)
                    print("[AUTO-BLOCKER] ",hit.get_collider()," at=",hit.get_position())
            print("[AUTO-SAMPLE] ",kind," ",trial," frames=",frames," at=",mover.global_position," max_step=",max_step," reached=",reached)
            check(reached,kind+" autonomous floor transition "+str(trial))
            check(max_step<=.18,kind+" strict non-warp gate")
            mover.free();player.free()
            for sync in 3:await get_tree().physics_frame
    print("[AUTO-DONE] checks=%d failures=%d"%[checks,failures])
    get_meta("villa_mission").root.free()
    for sync in 3:await get_tree().physics_frame
    AudioManager.request_quit(0 if failures==0 else 1)
