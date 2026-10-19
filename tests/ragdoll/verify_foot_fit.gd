extends Node3D
const Character=preload("res://scripts/characters/v2/character_v2.gd")
const Ragdoll=preload("res://scripts/characters/ragdoll/character_ragdoll.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String):
 checks+=1
 if not ok:failures+=1;print("FAIL ",label)
func _ready():call_deferred("run")
func run():
 var actor=Character.new();add_child(actor);await get_tree().process_frame
 actor.animation_player.active=false;actor.skeleton.reset_bone_poses();actor.skeleton.force_update_all_bone_transforms()
 var rag=Ragdoll.new();actor.add_child(rag);var config:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://docs/qa/character-ragdoll/experiments/foot-box-profile.json"));check(rag.configure(actor.skeleton,actor.animation_player,config)=="","configure experimental box (NOT default)")
 for side in ["L","R"]:
  var rig:Skeleton3D=actor.skeleton
  var foot:=rig.find_bone("foot."+side)
  var points:=PackedVector3Array()
  for mesh:MeshInstance3D in actor.meshes:
   if mesh.skin==null:continue
   for surface in mesh.mesh.get_surface_count():
    var a:=mesh.mesh.surface_get_arrays(surface)
    var vertices:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var bs:PackedInt32Array=a[Mesh.ARRAY_BONES];var ws:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
    var stride:=bs.size()/vertices.size()
    for v in vertices.size():
     var p:=Vector3.ZERO;var foot_weight:=0.0
     for k in stride:
      var weight:=ws[v*stride+k]
      if weight<=0:continue
      var bind:=bs[v*stride+k];var name:=mesh.skin.get_bind_name(bind)
      var bone:=rig.find_bone(name) if not name.is_empty() else mesh.skin.get_bind_bone(bind)
      p+=(rig.global_transform*rig.get_bone_global_rest(bone)*mesh.skin.get_bind_pose(bind)*vertices[v])*weight
      var ancestor:=bone
      while ancestor>=0 and ancestor!=foot:ancestor=rig.get_bone_parent(ancestor)
      if ancestor==foot:foot_weight+=weight
     if foot_weight>.8:points.append(p)
  var reference:=AABB(points[0],Vector3.ZERO)
  for p in points:reference=reference.expand(p)
  var c:CollisionShape3D=rag.bodies["foot_"+side].get_child(0)
  var extent:=Vector3.ZERO
  if c.shape is CapsuleShape3D:
   var cap:CapsuleShape3D=c.shape;var axis:=c.global_basis.y.abs()
   extent=Vector3.ONE*cap.radius+axis*maxf(cap.height*.5-cap.radius,0)
  elif c.shape is BoxShape3D:
   var h:Vector3=c.shape.size*.5
   extent=c.global_basis.x.abs()*h.x+c.global_basis.y.abs()*h.y+c.global_basis.z.abs()*h.z
  var actual:=AABB(c.global_position-extent,extent*2)
  print("FOOT_FIT ",side," vertices=",points.size()," expected=",reference," collider=",actual)
  check(absf(reference.position.y-actual.position.y)<.003,side+" sole within 3mm")
  for axis in 3:check(absf(reference.size[axis]-actual.size[axis])<.003,side+" extent axis "+str(axis))
 actor.free();print("FOOT_FIT_DONE checks=",checks," failures=",failures);get_tree().quit(1 if failures else 0)
