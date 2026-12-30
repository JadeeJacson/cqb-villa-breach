extends RefCounted
## Sampled posed shirt/glove vertices for lab diagnosis only, NOT exhaustive clearance.
const Equipment=preload('res://scripts/characters/ragdoll/equipment_collision.gd')
const Contacts=preload('res://scripts/characters/ragdoll/death_contacts.gd')
static func collect(actor:Node3D)->Array:
 var by_bone:={}
 for mesh:MeshInstance3D in actor.meshes:
  if not ('Combat_Shirt' in String(mesh.name) or 'Articulated_Gloves' in String(mesh.name)):continue
  for surface in mesh.mesh.get_surface_count():
   var a:=mesh.mesh.surface_get_arrays(surface);var points:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var slots:PackedInt32Array=a[Mesh.ARRAY_BONES];var weights:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS];var n:=slots.size()/points.size()
   for v in points.size():
    var best:=0.0;var dominant:='';var influences:Array=[]
    for k in n:
     var w:=weights[v*n+k]
     if w<=0:continue
     var slot:=slots[v*n+k];var name:=String(mesh.skin.get_bind_name(slot));var b:int=actor.skeleton.find_bone(name)
     if b<0:b=mesh.skin.get_bind_bone(slot)
     influences.append({'bone':b,'bind':mesh.skin.get_bind_pose(slot),'weight':w})
     if w>best:best=w;dominant=String(actor.skeleton.get_bone_name(b))
    if dominant not in ['upperarm01.L','upperarm01.R','lowerarm01.L','lowerarm01.R','wrist.L','wrist.R']:continue
    if not by_bone.has(dominant):by_bone[dominant]=[]
    by_bone[dominant].append({'vertex':points[v],'influences':influences,'bone':dominant})
 var out:Array=[]
 for bone in by_bone:
  var rows:Array=by_bone[bone];var step:=maxi(1,ceili(rows.size()/24.0))
  for i in range(0,rows.size(),step):out.append(rows[i])
 return out
static func bone_world(rag:Node)->Array[Transform3D]:
 var world:Array[Transform3D]=[];var local:Array=rag._resolved_pose()
 for i in local.size():
  var parent:int=rag.skeleton.get_bone_parent(i)
  world.append((rag.skeleton.global_transform if parent<0 else world[parent])*local[i])
 return world
static func posed_point(world:Array[Transform3D],row:Dictionary)->Vector3:
 var point:=Vector3.ZERO
 for influence in row.influences:point+=(world[influence.bone]*influence.bind*row.vertex)*influence.weight
 return point
static func measure(actor:Node3D,rag:Node,rows:Array,fixtures:Node3D)->Dictionary:
 var world:=bone_world(rag)
 var gears:Array=[]
 # Include disabled diagnostic volumes to compare exactly the SAME equipment envelope.
 for c in rag.bodies.chest.get_children():
  if c is CollisionShape3D and String(c.name).begins_with(Equipment.PREFIX):
   var s:CapsuleShape3D=c.shape;var axis:Vector3=c.global_basis.y.normalized()*maxf(0,s.height*.5-s.radius);gears.append([c.global_position-axis,c.global_position+axis,s.radius])
 var in_gear:=0;var in_world:=0;var max_gear:=0.0;var max_world:=0.0;var left:=0;var right:=0;var worst_world_bone:=''
 for row in rows:
  var point:=posed_point(world,row);var gd:=0.0;var wd:=0.0
  for cap in gears:gd=maxf(gd,float(cap[2])-point.distance_to(Geometry3D.get_closest_point_to_segment(point,cap[0],cap[1])))
  for node in fixtures.get_children():
   if not node is StaticBody3D:continue
   var c:CollisionShape3D=node.get_child(0)
   if not c.shape is BoxShape3D:continue
   var local:Vector3=c.global_transform.affine_inverse()*point;var half:Vector3=c.shape.size*.5
   var q:=half-local.abs()
   if q.x>0 and q.y>0 and q.z>0:wd=maxf(wd,minf(q.x,minf(q.y,q.z)))
  if gd>.01:
   in_gear+=1
   if String(row.bone).ends_with('.L'):left+=1
   else:right+=1
  if wd>.01:in_world+=1
  max_gear=maxf(max_gear,gd)
  if wd>max_world:max_world=wd;worst_world_bone=row.bone
 return {'samples':rows.size(),'gear_gt1cm':in_gear,'world_gt1cm':in_world,'gear_depth':max_gear,'world_depth':max_world,'left_gear':left,'right_gear':right,'worst_world_bone':worst_world_bone}
