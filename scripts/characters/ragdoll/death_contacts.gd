extends RefCounted
## Proxy diagnostics / support queries, not skinned-mesh penetration proof.
static func capsule(body:PhysicalBone3D)->Array:
 var c:CollisionShape3D=body.get_child(0)
 if not c.shape is CapsuleShape3D:return []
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
