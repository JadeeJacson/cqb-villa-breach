extends SceneTree
## Headless deadline/scheduling probe, separate from GIF/PNG rendering.
## Wall intervals include engine scheduling/idle; not isolated solver CPU time.
const Lab=preload('res://scripts/characters/ragdoll/death_stress_showcase.gd')
var lab:Node
var collecting:=false
var previous:=0
var intervals:Array=[]
func _initialize():call_deferred('run')
func observe():
 if not collecting or lab.busy:previous=0;return
 var now:=Time.get_ticks_usec()
 if previous>0:intervals.append((now-previous)/1000.0)
 previous=now
func run():
 lab=Lab.new();root.add_child(lab)
 for i in 40:await process_frame
 physics_frame.connect(observe)
 var output:Array=[]
 for page in 3:
  intervals.clear();previous=0;collecting=true
  var result:Dictionary=await lab.run_stress(page)
  collecting=false;intervals.sort()
  var late:=0
  for v in intervals:
   if v>33.334:late+=1
  result['deadline_probe']={'samples':intervals.size(),'wall_cycle_p50_ms':intervals[int(intervals.size()*.5)],'wall_cycle_p95_ms':intervals[int(intervals.size()*.95)],'wall_cycle_max_ms':intervals[-1],'cycles_over_33ms':late,'includes_engine_idle_and_scheduling':true,'no_screenshots':true}
  output.append(result)
 var path:=OS.get_environment('RAGDOLL_BENCHMARK_OUT')
 if path!='':var f:=FileAccess.open(path,FileAccess.WRITE);f.store_string(JSON.stringify(output,'  '))
 print('DEATH_BENCHMARK ',JSON.stringify(output));lab.free();await process_frame;quit()
