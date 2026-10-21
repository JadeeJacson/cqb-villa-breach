extends Node3D
## Opt-in lab presentation policy. Never reports physical natural sleep.
## No damage/AI/EventBus integration; budget-forced corpses do not get fake blood.
const Contacts=preload('res://scripts/characters/ragdoll/death_contacts.gd')
const QUIET_WINDOW:=0.65
var settle_damping_enabled:=true
const MIN_SETTLE_TIME:=1.6
const MAX_POSE_DRIFT:=0.025
var rag:Node
var ready_to_settle:=false
var quiet_time:=0.0
var _reference:Array[Vector3]=[]
var pool_created:=false
var pool_center:=Vector3.ZERO
var pool_vertex_count:=0
var pool_age:=0.0
var pool:MeshInstance3D
var freeze_reason:=''
# Single blood owner: production can supply an external Effects callback.
var local_pool_enabled:=true
func bind(controller:Node)->void:
 rag=controller
 if rag.get('support_aware_timeout')!=null:rag.support_aware_timeout=true
 rag.frozen.connect(_on_frozen)
 process_physics_priority=20
func reset_quiet()->void:
 quiet_time=0;ready_to_settle=false;_reference.clear()
func observe_quiet(points:Array,elapsed:float,dt:float,supported:bool)->bool:
 if not is_finite(elapsed) or not is_finite(dt) or dt<=0:reset_quiet();return false
 for point in points:
  if not point is Vector3 or not point.is_finite():reset_quiet();return false
 if elapsed<MIN_SETTLE_TIME or not supported or points.is_empty():reset_quiet();return false
 if _reference.size()!=points.size():
  _reference.assign(points);quiet_time=0
 for i in points.size():
  if points[i].distance_to(_reference[i])>MAX_POSE_DRIFT:
   _reference.assign(points);quiet_time=0;ready_to_settle=false;return false
 quiet_time+=dt
 ready_to_settle=quiet_time>=QUIET_WINDOW
 return ready_to_settle
func _physics_process(dt:float)->void:
 if not is_instance_valid(rag) or rag.state!='simulating':return
 var points:Array[Vector3]=[]
 for body:PhysicalBone3D in rag.bodies.values():points.append_array(Contacts.extent_points(body))
 # A finger/foot touching the ground cannot certify a supported torso.
 var supported:bool=Contacts.core_supported(rag)
 var settled:bool=observe_quiet(points,rag.elapsed,dt,supported)
 if settle_damping_enabled:
  var weight:=clampf(quiet_time/QUIET_WINDOW,0,1) if supported and Contacts.core_speed(rag)<.55 else 0.0
  for body:PhysicalBone3D in rag.bodies.values():
   body.linear_damp=lerpf(.35,1.40,weight);body.angular_damp=lerpf(3.0,5.5,weight)
 if settled:rag.freeze('presentation_settled')

func _ray(a:Vector3,b:Vector3)->Dictionary:
 return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1))
func _on_frozen(reason:String)->void:
 freeze_reason=reason
 if not local_pool_enabled or reason not in ['natural','presentation_settled','budget_grounded','timeout_forced']:return
 # Server body transforms are no longer authoritative after stop; use final skeleton pose.
 var body:PhysicalBone3D=rag.bodies['pelvis']
 var anchor:Vector3=(rag.skeleton.global_transform*rag.skeleton.get_bone_global_pose(body.get_bone_id())*body.body_offset).origin
 create_pool(anchor)
 print('AFTERMATH_STOP reason=',reason,' pool=',pool_created,' center=',pool_center)
func create_pool(anchor:Vector3)->bool:
 if pool_created or not anchor.is_finite() or not is_inside_tree():return false
 var hit:=_ray(anchor+Vector3.UP*.08,anchor-Vector3.UP*2.0)
 if hit.is_empty() or hit.normal.dot(Vector3.UP)<.97:return false
 pool_center=hit.position+Vector3.UP*.004
 var vertices:=PackedVector3Array()
 # Radial cells, not long center-to-edge fans: inner support is retained on
 # narrow treads. All corners, midpoints and centroid must share one plane;
 # horizontal edge rays reject thin intervening walls. No pose correction.
 for ring in 6:
  for i in 48:
   var corners:Array[Vector3]=[]
   for pair in [[ring,i],[ring+1,i],[ring+1,i+1],[ring,i+1]]:
    var angle:=TAU*float(pair[1])/48.0
    var radius:=.46*(1.0+.07*sin(angle*5.0)+.04*cos(angle*9.0))*float(pair[0])/6.0
    corners.append(pool_center+Vector3(cos(angle)*radius,0,sin(angle)*radius*.78))
   for indices in [[0,2,1],[0,3,2]]:
    var tri:Array[Vector3]=[corners[indices[0]],corners[indices[1]],corners[indices[2]]]
    var probes:Array[Vector3]=tri.duplicate()
    probes.append((tri[0]+tri[1]+tri[2])/3)
    for j in 3:probes.append((tri[j]+tri[(j+1)%3])*.5)
    var valid:=true
    for point in probes:
     var ground:=_ray(point+Vector3.UP*.03,point-Vector3.UP*.03)
     if ground.is_empty() or absf(ground.position.y-hit.position.y)>.008 or ground.normal.dot(hit.normal)<.98:valid=false;break
    if valid:
     for point in tri:
      if point.distance_to(pool_center)>.0001 and not _ray(pool_center+Vector3.UP*.01,point+Vector3.UP*.01).is_empty():valid=false;break
    if valid:
     for j in 3:
      if tri[j].distance_to(tri[(j+1)%3])>.0001 and not _ray(tri[j]+Vector3.UP*.01,tri[(j+1)%3]+Vector3.UP*.01).is_empty():valid=false;break
    if valid:
     for point in tri:vertices.append(point-pool_center)
 if vertices.is_empty():return false
 var arrays:=[];arrays.resize(Mesh.ARRAY_MAX);arrays[Mesh.ARRAY_VERTEX]=vertices
 var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
 pool=MeshInstance3D.new();pool.name='FinalPositionBloodPool';pool.mesh=mesh
 var mat:=StandardMaterial3D.new();mat.albedo_color=Color(.20,.016,.023,.88);mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;mat.cull_mode=BaseMaterial3D.CULL_DISABLED;mat.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_DISABLED
 pool.material_override=mat;pool.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 add_child(pool);pool.global_position=pool_center;pool.scale=Vector3(.1,1,.1)
 pool_vertex_count=vertices.size();pool_created=true;return true
func _process(dt:float)->void:
 if not pool_created or not is_finite(dt) or dt<=0:return
 pool_age+=dt
 var t:=clampf(pool_age/2.0,0,1);t=t*t*(3.0-2.0*t)
 pool.scale=Vector3(lerpf(.1,1,t),1,lerpf(.1,1,t))
func snapshot()->Dictionary:
 return {'version':1,'pool_created':pool_created,'center':[pool_center.x,pool_center.y,pool_center.z],'age':pool_age,'freeze_reason':freeze_reason}
