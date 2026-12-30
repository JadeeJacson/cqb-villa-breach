extends SceneTree
func _initialize():call_deferred("run")
func run():
 var actor=load("res://scripts/characters/v2/character_v2.gd").new();root.add_child(actor);await process_frame
 var rig:Skeleton3D=actor.skeleton
 for side in ["pelvis","spine03","spine01"]:
  var foot:=rig.find_bone(side)
  var points:=PackedVector3Array()
  for mesh:MeshInstance3D in actor.meshes:
   if mesh.skin==null:continue
   for surface in mesh.mesh.get_surface_count():
    var a:=mesh.mesh.surface_get_arrays(surface)
    var vertices:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
    var bs:PackedInt32Array=a[Mesh.ARRAY_BONES]
    var ws:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
    var stride:=bs.size()/vertices.size()
    for v in vertices.size():
     var p:=Vector3.ZERO;var foot_weight:=0.0
     for k in stride:
      var weight:=ws[v*stride+k]
      if weight<=0:continue
      var bind:=bs[v*stride+k];var name:=mesh.skin.get_bind_name(bind)
      var bone:=rig.find_bone(name) if not name.is_empty() else mesh.skin.get_bind_bone(bind)
      p+=(rig.get_bone_global_rest(bone)*mesh.skin.get_bind_pose(bind)*vertices[v])*weight
      var ancestor:=bone
      while ancestor>=0 and ancestor!=foot:
       if rig.get_bone_name(ancestor) in ["pelvis","spine03","spine01","neck01","upperarm01.L","upperarm01.R","upperleg01.L","upperleg01.R"]:break
       ancestor=rig.get_bone_parent(ancestor)
      if ancestor==foot:foot_weight+=weight
     if foot_weight>.8:points.append(p)
  var bounds:=AABB(points[0],Vector3.ZERO)
  for p in points:bounds=bounds.expand(p)
  print("TORSO ",side," points=",points.size()," bounds=",bounds," center_offset=",bounds.get_center()-rig.get_bone_global_rest(foot).origin)
 actor.free();quit()
