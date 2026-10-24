extends SceneTree
## Dense presentation-only checks; these do not prove skin-surface clearance.
const View=preload('res://scripts/fps/knife/fps_knife_view.gd')
const IK=preload('res://scripts/characters/ak_integration/ak_contact_ik.gd')
var checks=0
var failed=0
func check(ok:bool,label:String):
 checks+=1
 if not ok:failed+=1;push_error(label)
func _initialize():call_deferred('run')
func run():
 var v=View.new();root.add_child(v)
 check(v.failure.is_empty(),'V4 + dagger import')
 var idle=View.idle_pose()
 check((idle.basis*Vector3.UP).x<-.45,'idle tip points inward/left')
 check((idle.basis*Vector3.BACK).dot(Vector3.BACK)>.90,'outward broad face toward camera')
 var max_error=0.0;var spans=[];var shoulder_max=0.0
 for stage in [1,2,3]:
  var lo=INF;var hi=-INF;var zlo=INF;var zhi=-INF
  var previous=Vector3.ZERO
  for i in 241:
   var p=i/240.0
   var pose=View.attack_pose(stage,p)
   lo=minf(lo,pose.origin.x);hi=maxf(hi,pose.origin.x)
   zlo=minf(zlo,pose.origin.z);zhi=maxf(zhi,pose.origin.z)
   if i>0:check(pose.origin.distance_to(previous)<.025,'continuous hilt trajectory')
   previous=pose.origin
   v.sync_state(0,{'action':6,'action_p':p,'combo_stage':stage},0)
   shoulder_max=maxf(shoulder_max,View.shoulder_offset(stage,p).length())
   for side in ['R','L']:
    max_error=maxf(max_error,float(v.contact_error[side]))
    var elbow=IK.world(v.skeleton,v.skeleton.find_bone('lowerarm01.'+side)).origin
    var wrist=IK.world(v.skeleton,v.skeleton.find_bone('wrist.'+side)).origin
    check(elbow.y<wrist.y,'elbow stays below wrist')
   for b in v.skeleton.get_bone_count():
    check(v.skeleton.get_bone_pose_position(b).is_equal_approx(v.baseline_positions[b]),'bone origin unchanged')
    check(v.skeleton.get_bone_pose_scale(b).is_equal_approx(v.baseline_scales[b]),'bone scale unchanged')
  spans.append({'stage':stage,'lateral_m':hi-lo,'depth_m':zhi-zlo})
  check(View.attack_pose(stage,0).is_equal_approx(Transform3D.IDENTITY),'start at idle')
  check(View.attack_pose(stage,1).is_equal_approx(Transform3D.IDENTITY),'return exactly to idle')
  if stage<3:
   check(hi-lo>.44,'wide slash >44cm hilt span')
   var wind=View.attack_pose(stage,.18).origin.x
   var follow=View.attack_pose(stage,.58).origin.x
   check(follow<wind if stage==1 else follow>wind,'left slash then right slash')
  else:
   check(zhi-zlo>.29,'forward thrust >29cm')
   var hit=View.attack_pose(3,.28/.66)
   check((hit.basis*idle.basis*Vector3.UP).z<-.8,'tip faces forward during stab')
 for action in [0,7,8,9]:
  for i in 61:v.sync_state(0,{'action':action,'action_p':i/60.0,'combo_stage':0},0)
 check(v.solver_failures.is_empty(),'all IK targets reachable: '+str(v.solver_failures))
 check(max_error<.004,'max wrist error <4mm')
 check(shoulder_max<.16,'presentation upper-body lean <16cm; no player movement')
 v.enter(0)
 check(v.arms.position.is_equal_approx(Vector3(0,-1.65,-.01)),'cancel resets shoulder lean')
 print('KNIFE_WIDE_CHECKS=',checks,' FAILED=',failed,' MAX_WRIST_MM=',max_error*1000,' SPANS=',spans,' SHOULDER_LEAN_M=',shoulder_max)
 v.queue_free();await process_frame;quit(1 if failed else 0)
