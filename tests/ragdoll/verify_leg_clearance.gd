extends SceneTree
const Lab=preload('res://scripts/characters/ragdoll/ragdoll_motion_lab.gd')
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;print('FAIL ',label)
static func pairs()->Array:
 var result:Array=[]
 for left in ['thigh_L','shin_L','foot_L']:
  for right in ['thigh_R','shin_R','foot_R']:result.append([left,right])
 for part in ['shin_L','foot_L','shin_R','foot_R']:
  for torso in ['pelvis','abdomen','chest']:result.append([part,torso])
 for thigh in ['thigh_L','thigh_R']:result.append([thigh,'chest'])
 return result
static func measure(rag:Node)->Dictionary:
 var depth:=0.0;var worst:=''
 for pair in pairs():
  var a:CollisionShape3D=rag.bodies[pair[0]].get_child(0);var b:CollisionShape3D=rag.bodies[pair[1]].get_child(0)
  var sa:CapsuleShape3D=a.shape;var sb:CapsuleShape3D=b.shape
  var aa:Vector3=a.global_basis.y*maxf(0,sa.height*.5-sa.radius);var bb:Vector3=b.global_basis.y*maxf(0,sb.height*.5-sb.radius)
  var p:=Geometry3D.get_closest_points_between_segments(a.global_position-aa,a.global_position+aa,b.global_position-bb,b.global_position+bb)
  var d:=maxf(0,sa.radius+sb.radius-p[0].distance_to(p[1]))
  if d>depth:depth=d;worst=pair[0]+'/'+pair[1]
 return {'depth':depth,'pair':worst}
func _initialize()->void:call_deferred('run')
func run()->void:
 var lab=Lab.new();root.add_child(lab)
 for i in 4:await process_frame
 for index in range(5,12):
  await lab.reset_sample(index)
  var peak:=0.0;var worst:='';var initial:=0.0;var final:={};var furthest:=0.0
  for frame in 285:
   await physics_frame
   var m:=measure(lab.rag)
   if lab.rag.state=='animated':initial=maxf(initial,m.depth)
   else:
    if m.depth>peak:peak=m.depth;worst=m.pair
   for body:PhysicalBone3D in lab.rag.bodies.values():furthest=maxf(furthest,body.global_position.length())
   final=m
  check(initial<.01,'leg start safe '+str(index))
  check(float(final.depth)<.025,'final leg penetration under2.5cm '+str(index))
  check(furthest<12,'no explosive displacement '+str(index))
  print('LEG_CASE ',lab.samples[index].id,' initial=',initial,' peak=',peak,' worst=',worst,' final=',final.depth,' final_pair=',final.pair,' extent=',furthest)
 lab.free();print('LEG_CLEARANCE ',checks,' checks / ',failures,' failures');quit(1 if failures else 0)
