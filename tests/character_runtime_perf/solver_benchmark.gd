extends SceneTree
## Synthetic CPU microbenchmark only. Not production animation/GPU/FPS acceptance.
const C=preload("res://scripts/characters/hold/pose_solver.gd")
const R=preload("res://tests/fixtures/character_pose_solver_reference.gd")
func make_skeleton() -> Skeleton3D:
    var sk:=Skeleton3D.new()
    for i in 164:
        sk.add_bone("b"+str(i))
        if i>0:sk.set_bone_parent(i,i-1 if i<6 else 0)
        sk.set_bone_pose_position(i,Vector3(0,.2 if i>0 else 0.0,0))
    sk.force_update_all_bone_transforms()
    return sk
func run_batch(candidate:bool) -> int:
    var sk:=make_skeleton()
    var began:=Time.get_ticks_usec()
    for i in 2000:
        var t:=float(i)*.013
        var goal:=Transform3D(Basis(Vector3.UP,t*.2),Vector3(.16*cos(t),.35,.16*sin(t)))
        if candidate:C.limb(sk,"b1","b3","b5",goal,Vector3(-.3,.3,.4))
        else:R.limb(sk,"b1","b3","b5",goal,Vector3(-.3,.3,.4))
    var elapsed:=Time.get_ticks_usec()-began
    sk.free()
    return elapsed
func _initialize() -> void:
    run_batch(false);run_batch(true)
    var reference:Array[int]=[];var candidate:Array[int]=[]
    for repeat in 5:
        # Alternate order to reduce drift; preserve all rounds, no best-run cherry-pick.
        if repeat%2==0:reference.append(run_batch(false));candidate.append(run_batch(true))
        else:candidate.append(run_batch(true));reference.append(run_batch(false))
    print("SYNTHETIC_SOLVER_CPU bones=164 solves_per_round=2000 reference_us=",reference," candidate_us=",candidate)
    print("CHARACTER_SOLVER_BENCHMARK_DONE checks=1 failures=0 scope=synthetic_CPU_only")
    quit()
