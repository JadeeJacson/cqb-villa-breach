extends RefCounted
## Proxy diagnostics / support queries, not skinned-mesh penetration proof.
static func capsule(body:PhysicalBone3D)->Array:
 return shape_capsule(body.get_child(0))
static func shape_capsule(c:CollisionShape3D)->Array:
 if c.disabled or not c.shape is CapsuleShape3D:return []
 var s:CapsuleShape3D=c.shape
 var axis:Vector3=c.global_basis.y.normalized()*maxf(0,s.height*.5-s.radius)
 return [c.global_position-axis,c.global_position+axis,s.radius]
static func overlap(a:PhysicalBone3D,b:PhysicalBone3D)->float:
 var aa:=capsule(a);var bb:=capsule(b)
 if aa.is_empty() or bb.is_empty():return 0.0
 var points:=Geometry3D.get_closest_points_between_segments(aa[0],aa[1],bb[0],bb[1])
 return maxf(0,float(aa[2])+float(bb[2])-points[0].distance_to(points[1]))
static func measure(rag:Node)->Dictionary:
 var result:={'arm':0.0,'leg':0.0,'arm_pair':'','leg_pair':''}
 for arm in ['forearm_L','forearm_R','hand_L','hand_R']:
  for torso in ['pelvis','abdomen','chest']:
   var depth:=overlap(rag.bodies[arm],rag.bodies[torso])
   if depth>result.arm:result.arm=depth;result.arm_pair=arm+'/'+torso
 for left in ['thigh_L','shin_L','foot_L']:
  for right in ['thigh_R','shin_R','foot_R']:
   var depth:=overlap(rag.bodies[left],rag.bodies[right])
   if depth>result.leg:result.leg=depth;result.leg_pair=left+'/'+right
 for leg in ['shin_L','foot_L','shin_R','foot_R']:
  for torso in ['pelvis','abdomen','chest']:
   var depth:=overlap(rag.bodies[leg],rag.bodies[torso])
   if depth>result.leg:result.leg=depth;result.leg_pair=leg+'/'+torso
 return result

static func extent_points(body:PhysicalBone3D)->Array[Vector3]:
 var points:Array[Vector3]=[]
 for c in body.get_children():
  if c is CollisionShape3D and not c.disabled:points.append_array(shape_extent_points(c))
 return points
static func shape_extent_points(c:CollisionShape3D)->Array[Vector3]:
 var points:Array[Vector3]=[]
 if c.shape is CapsuleShape3D:
  var cap:=shape_capsule(c)
  for center:Vector3 in [cap[0],cap[1]]:
   for axis in [Vector3.RIGHT,Vector3.UP,Vector3.BACK]:
    points.append(center+axis*float(cap[2]));points.append(center-axis*float(cap[2]))
 elif c.shape is BoxShape3D:
  var half:Vector3=c.shape.size*.5
  for x in [-1,1]:
   for y in [-1,1]:
    for z in [-1,1]:points.append(c.global_transform*(half*Vector3(x,y,z)))
 return points
static func body_supported(body:PhysicalBone3D)->bool:
 if not is_instance_valid(body) or not body.is_inside_tree():return false
 var points:=extent_points(body)
 if points.is_empty():return false
 var bottom:Vector3=points[0]
 for point in points:
  if point.y<bottom.y:bottom=point
 var query:=PhysicsRayQueryParameters3D.create(bottom+Vector3.UP*.055,bottom-Vector3.UP*.10,1|4)
 return not body.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
static func core_supported(controller:Node)->bool:
 for part in ['pelvis','abdomen','chest']:
  if body_supported(controller.bodies[part]):return true
 return false
static func core_speed(controller:Node)->float:
 var result:=0.0
 for part in ['pelvis','abdomen','chest']:
  result=maxf(result,controller.bodies[part].linear_velocity.length())
 return result
