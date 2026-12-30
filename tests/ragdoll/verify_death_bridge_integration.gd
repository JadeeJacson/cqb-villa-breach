extends SceneTree
const Lab=preload('res://scripts/characters/ragdoll/ragdoll_bridge_lab.gd')
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;print('FAIL ',label)
func _initialize()->void:call_deferred('run')
func run()->void:
 var lab=Lab.new();root.add_child(lab)
 for i in 4:await process_frame
 for index in range(5,12):
  await lab.reset_sample(index)
  var stored:={}
  var frozen_at:=-1
  for frame in 515:
   await physics_frame
   if lab.rag.state=='frozen' and stored.is_empty():stored=lab.rag.capture_pose();frozen_at=frame
  check(lab.rag.state=='frozen','ends frozen '+str(index))
  check(lab.presenter.started,'unified presenter actually used '+str(index))
  var guns:=0
  for child in lab.fixtures.get_children():
   if child.name=='DetachedDeathWeapon':guns+=1
  check(guns==1,'one independent gun '+str(index))
  check(lab.rag.stop_reason in ['natural','presentation_settled','timeout_forced'],'honest stop label '+str(index))
  check(lab.aftermath.pool_created,'grounded pool '+str(index))
  check(not stored.is_empty() and lab.rag.capture_pose()==stored,'no pose pop after freeze '+str(index))
  check(frozen_at>=120,'no immediate collapse freeze '+str(index))
  print('AFTERMATH_CASE ',lab.samples[index].id,' reason=',lab.rag.stop_reason,' t=',lab.rag.elapsed,' pool=',lab.aftermath.pool_created,' center=',lab.aftermath.pool_center,' vertices=',lab.aftermath.pool_vertex_count)
 lab.free();print('DEATH_BRIDGE_INTEGRATION ',checks,' checks / ',failures,' failures');quit(1 if failures else 0)
