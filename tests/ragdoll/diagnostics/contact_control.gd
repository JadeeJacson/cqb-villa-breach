extends SceneTree
func _initialize():call_deferred("run")
func depth(t:Transform3D,s:Shape3D)->float:
 if s is BoxShape3D:
  var extent:Vector3=(s as BoxShape3D).size*.5
  return absf(t.basis.x.y)*extent.x+absf(t.basis.y.y)*extent.y+absf(t.basis.z.y)*extent.z-t.origin.y
 var half:float=maxf(s.height*.5-s.radius,0)
 return s.radius-minf((t.origin+t.basis.y*half).y,(t.origin-t.basis.y*half).y)
func run():
 var w:=Node3D.new();root.add_child(w)
 var floorbody:=StaticBody3D.new();var fc:=CollisionShape3D.new();var fs:=BoxShape3D.new();fs.size=Vector3(40,.3,40);fc.shape=fs;floorbody.add_child(fc);floorbody.position.y=-.15;w.add_child(floorbody)
 var a=load("res://scripts/characters/v2/character_v2.gd").new();w.add_child(a);await process_frame
 a.animation_player.pause();a.animation_player.seek(.37,true);a.skeleton.force_update_all_bone_transforms()
 var r=load("res://tests/ragdoll/diagnostics/free_bones.gd").new();a.add_child(r);r.configure(a.skeleton,a.animation_player)
 var pairs:=[]
 for b:PhysicalBone3D in r.bodies.values():
  var rb:=RigidBody3D.new();rb.mass=b.mass;rb.linear_damp=b.linear_damp;rb.angular_damp=b.angular_damp;rb.collision_layer=0;rb.collision_mask=5;rb.continuous_cd=true
  var c:=CollisionShape3D.new();c.shape=b.get_child(0).shape;c.transform=b.get_child(0).transform;rb.add_child(c);w.add_child(rb);rb.global_transform=b.global_transform;rb.position.x+=5
  pairs.append([b,rb,0.0,0.0,0.0])
 r.begin_death(Vector3.ZERO,"chest",Vector3.ZERO,Vector3.ZERO)
 for f in 240:
  await physics_frame
  for p in pairs:
   var b:PhysicalBone3D=p[0];var rb:RigidBody3D=p[1]
   p[2]=maxf(p[2],depth(b.get_child(0).global_transform,b.get_child(0).shape));p[3]=maxf(p[3],depth(rb.get_child(0).global_transform,rb.get_child(0).shape))
   var st:Transform3D=PhysicsServer3D.body_get_state(b.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM)
   p[4]=maxf(p[4],st.origin.distance_to(b.global_position))
 for p in pairs:print("CONTROL ",p[0].name," physical=",p[2]," rigid=",p[3]," sync=",p[4])
 w.free();quit()
