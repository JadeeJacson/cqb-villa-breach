extends SceneTree
## Skeleton/proxy regression only. Does not certify skinned glove surface clearance.
const V=preload('res://scripts/fps/knife/fps_knife_view.gd')
const IK=preload('res://scripts/characters/ak_integration/ak_contact_ik.gd')
var checks=0
var failed=0
func check(ok:bool,label:String):
 checks+=1
 if not ok:failed+=1;push_error(label)
func _initialize():call_deferred('run')
func run():
 var view=V.new();root.add_child(view)
 check(view.failure.is_empty(),'view loads')
 var names=['finger1-1.R','finger1-2.R','finger1-3.R']
 var reference=[];var max_drift=0.0;var max_wrist=0.0
 for name in names:
  reference.append(view.weapon.global_transform.affine_inverse()*IK.world(view.skeleton,view.skeleton.find_bone(name)))
 var lengths=[reference[0].origin.distance_to(reference[1].origin),reference[1].origin.distance_to(reference[2].origin)]
 var p2=reference[1].origin;var p3=reference[2].origin
 check(p2.y<.022,'proximal knuckle no longer lifted toward guard')
 check(p3.distance_to(Vector3(-.009,.005,.025))<.0001,'opposed pad at authored upper grip target')
 check(p3.z>.023,'distal joint remains outside positive-Z grip face (joint proxy only)')
 var pad_tip=reference[2].origin+reference[2].basis.y*.020
 check(pad_tip.x<p3.x and pad_tip.y<p3.y,'distal pad curls diagonally down/inward, not upward')
 check(pad_tip.z>.020,'20mm distal-axis proxy remains outside grip face')
 var frames=0
 for action in [0,1,2,6,7,8,9]:
  for stage in ([1,2,3] if action==6 else [0]):
   for i in 121:
    view.sync_state(0,{'action':action,'action_p':i/120.0,'combo_stage':stage},0);frames+=1
    var positions=[]
    for j in 3:
     var b=view.skeleton.find_bone(names[j])
     var actual=view.weapon.global_transform.affine_inverse()*IK.world(view.skeleton,b)
     var drift=actual.origin.distance_to(reference[j].origin);max_drift=maxf(max_drift,drift)
     check(drift<.0001,'thumb follows knife without contact drift')
     check(actual.basis.is_equal_approx(reference[j].basis),'thumb orientation stable through action')
     check(view.skeleton.get_bone_pose_position(b).is_equal_approx(view.baseline_positions[b]),'thumb origin unchanged')
     check(view.skeleton.get_bone_pose_scale(b).is_equal_approx(view.baseline_scales[b]),'thumb scale unchanged')
     check(absf(view.skeleton.get_bone_pose_rotation(b).length()-1)<.00001,'normalized joint rotation')
     positions.append(actual.origin)
    for j in 2:check(absf(positions[j].distance_to(positions[j+1])-lengths[j])<.00001,'thumb segment length unchanged')
    for side in ['R','L']:max_wrist=maxf(max_wrist,view.contact_error[side])
 check(view.solver_failures.is_empty(),'no wrist IK failures')
 check(max_wrist<.004,'wrist target <4mm')
 view.cancel_action(false)
 for j in 3:
  var current=view.weapon.to_local(IK.world(view.skeleton,view.skeleton.find_bone(names[j])).origin)
  check(current.distance_to(reference[j].origin)<.0001,'cancel preserves thumb grip')
 print('KNIFE_THUMB_CHECKS=',checks,' FAILED=',failed,' FRAMES=',frames,' MAX_LOCAL_DRIFT_MM=',max_drift*1000,' MAX_WRIST_MM=',max_wrist*1000,' JOINT2=',p2,' JOINT3=',p3)
 view.queue_free();await process_frame;quit(1 if failed else 0)
