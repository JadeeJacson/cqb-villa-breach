extends RefCounted
## Bounded death-only state samples. In-memory resource references, NOT a game replay file format.
const Rag=preload('res://scripts/characters/ragdoll/character_ragdoll.gd')
var capacity:=360
var frames:Array[Dictionary]=[]
static func capture(controller:Node,visual:Node3D,gun:RigidBody3D,tail:Node3D)->Dictionary:
 if not is_instance_valid(controller) or not is_instance_valid(visual):return {}
 var pose:Dictionary=controller.capture_pose()
 if pose.is_empty():return {}
 var result:={'pose':pose,'root':visual.global_transform,'weapon_visible':false,'pool_visible':false}
 if is_instance_valid(gun):
  result.weapon_visible=true;result['weapon_transform']=gun.global_transform;result['weapon_mesh']=gun.get_child(0).mesh
 if is_instance_valid(tail) and tail.pool_created:
  result.pool_visible=true;result['pool_transform']=tail.pool.global_transform;result['pool_mesh']=tail.pool.mesh
 return result
static func valid_frame(value:Dictionary)->bool:
 if not value.get('root') is Transform3D or not value.root.is_finite():return false
 var pose=value.get('pose',{})
 if not pose is Dictionary or pose.get('version',-1)!=1:return false
 var names=pose.get('names',[]);var rows=pose.get('poses',[])
 if not names is Array or not rows is Array or names.is_empty() or names.size()!=rows.size() or not pose.get('rig_signature') is String:return false
 for name_value in names:
  if not name_value is String or name_value.is_empty():return false
 for row in rows:
  if not row is Array or row.size()!=7:return false
  for n in row:
   if not (n is float or n is int) or not is_finite(float(n)):return false
  if absf(Quaternion(row[3],row[4],row[5],row[6]).length()-1)>.001:return false
 for prefix in ['weapon','pool']:
  if value.get(prefix+'_visible',false):
   if not value.get(prefix+'_transform') is Transform3D or not value[prefix+'_transform'].is_finite() or not value.get(prefix+'_mesh') is Mesh:return false
 return true
func append(time:float,value:Dictionary)->String:
 if not is_finite(time) or time<0 or (not frames.is_empty() and time<=frames[-1].time):return 'invalid_time'
 if capacity<2 or not valid_frame(value):return 'invalid_frame'
 if not frames.is_empty() and (frames[0].state.pose.names!=value.pose.names or frames[0].state.pose.rig_signature!=value.pose.rig_signature):return 'rig_changed'
 frames.append({'time':time,'state':value.duplicate(true)})
 while frames.size()>capacity:frames.pop_front()
 return ''
func sample(time:float)->Dictionary:
 if frames.is_empty() or not is_finite(time):return {}
 if time<=frames[0].time:return frames[0].state.duplicate(true)
 if time>=frames[-1].time:return frames[-1].state.duplicate(true)
 var lo:=0;var hi:=frames.size()-1
 while hi-lo>1:
  var mid:=(lo+hi)/2
  if frames[mid].time<=time:lo=mid
  else:hi=mid
 var a:Dictionary=frames[lo].state;var b:Dictionary=frames[hi].state
 var t:float=(time-frames[lo].time)/(frames[hi].time-frames[lo].time)
 var result:Dictionary=a.duplicate(true);result.root=a.root.interpolate_with(b.root,t)
 for i in a.pose.poses.size():
  var x:Array=a.pose.poses[i];var y:Array=b.pose.poses[i]
  var p:=Vector3(x[0],x[1],x[2]).lerp(Vector3(y[0],y[1],y[2]),t)
  var q:=Quaternion(x[3],x[4],x[5],x[6]).slerp(Quaternion(y[3],y[4],y[5],y[6]),t)
  result.pose.poses[i]=[p.x,p.y,p.z,q.x,q.y,q.z,q.w]
 # Presence/topology is discrete at the next sample; interpolate only common visuals.
 for prefix in ['weapon','pool']:
  if a.get(prefix+'_visible',false) and b.get(prefix+'_visible',false):result[prefix+'_transform']=a[prefix+'_transform'].interpolate_with(b[prefix+'_transform'],t)
 return result
func clear()->void:frames.clear()
