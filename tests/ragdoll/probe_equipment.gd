extends SceneTree
const Character=preload('res://scripts/characters/v2/character_v2.gd')
const Rag=preload('res://scripts/characters/ragdoll/character_ragdoll.gd')
func _initialize():call_deferred('run')
func run():
 var actor=Character.new();root.add_child(actor);await process_frame;actor.animation_player.pause();actor.skeleton.force_update_all_bone_transforms()
 var rag=Rag.new();actor.add_child(rag);rag.configure(actor.skeleton,actor.animation_player)
 for part in ['chest','abdomen','upperarm_L','forearm_L','hand_L']:
  var c=rag.bodies[part].get_child(0);print('BODY ',part,' center=',c.global_position,' basis=',c.global_basis)
 print('CHEST_REST ',actor.skeleton.get_bone_global_rest(actor.skeleton.find_bone('spine01')))
 var bounds:={}
 for mesh in actor.meshes:
  if not 'Equipment' in String(mesh.name):continue
  for s in mesh.mesh.get_surface_count():
   var a=mesh.mesh.surface_get_arrays(s);var vertices=a[Mesh.ARRAY_VERTEX];var bones=a[Mesh.ARRAY_BONES];var weights=a[Mesh.ARRAY_WEIGHTS];var n=weights.size()/vertices.size()
   for v in vertices.size():
    var point:=Vector3.ZERO;var best:=0.0;var name:=''
    for k in n:
     var w:float=weights[v*n+k]
     if w<=0:continue
     var slot:int=bones[v*n+k];var b=actor.skeleton.find_bone(mesh.skin.get_bind_name(slot))
     point+=(actor.skeleton.global_transform*actor.skeleton.get_bone_global_rest(b)*mesh.skin.get_bind_pose(slot)*vertices[v])*w
     if w>best:best=w;name=String(actor.skeleton.get_bone_name(b))
    if not name in ['spine01','spine03']:continue
    var key=String(mesh.name)+'/'+name
    if not bounds.has(key):bounds[key]=AABB(point,Vector3.ZERO)
    bounds[key]=bounds[key].expand(point)
 for key in bounds:print('BOUNDS ',key,' ',bounds[key])
 actor.free();quit()
