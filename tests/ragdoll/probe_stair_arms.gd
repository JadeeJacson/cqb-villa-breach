extends SceneTree
const Lab=preload('res://scripts/characters/ragdoll/death_stair_arm_showcase.gd')
func _initialize():call_deferred('run')
func run():
 var lab=Lab.new();root.add_child(lab)
 for i in 8:await process_frame
 var results:Array=[]
 for enabled in [false,true]:
  lab.gear_enabled=enabled
  for value in [2,3]:results.append(await lab.run_stair(value))
 print('STAIR_ARM_PROBE ',JSON.stringify(results));lab.free();quit()
