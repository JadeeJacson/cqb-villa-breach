extends SceneTree
const Character=preload('res://scripts/characters/v2/character_v2.gd')
const Rag=preload('res://scripts/characters/ragdoll/character_ragdoll.gd')
const Equipment=preload('res://scripts/characters/ragdoll/equipment_collision.gd')
const Contacts=preload('res://scripts/characters/ragdoll/death_contacts.gd')
const Diagnostics=preload('res://scripts/characters/ragdoll/equipment_arm_diagnostics.gd')
const Lab=preload('res://scripts/characters/ragdoll/death_stair_arm_showcase.gd')
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;print('FAIL ',label)
func _initialize():call_deferred('run')
func run():
 var actor=Character.new();root.add_child(actor);await process_frame;actor.animation_player.pause()
 var rag=Rag.new();actor.add_child(rag);check(rag.configure(actor.skeleton,actor.animation_player)=='','rig config')
 check(rag.bodies.size()==16,'no extra physical bones')
 var mass:=0.0
 for body in rag.bodies.values():mass+=body.mass
 check(is_equal_approx(mass,80),'unchanged total mass')
 var chest:PhysicalBone3D=rag.bodies.chest;var shapes:=Equipment.shapes(chest,true)
 check(shapes.size()==3 and Equipment.shapes(chest).size()==4,'three rounded pouch lobes plus original chest capsule')
 check(is_equal_approx(chest.mass,10),'chest mass unchanged')
 for c in shapes:
  check(c.get_parent()==chest and not c.disabled,'gear attached to same chest rigid body')
  check(c.shape is CapsuleShape3D and is_equal_approx(c.shape.radius,.075) and is_equal_approx(c.shape.height,.34),'bounded smooth profile')
  check(c.global_position.is_finite() and Contacts.shape_extent_points(c).size()==12,'gear finite and in settle sampling')
 check(Contacts.extent_points(chest).size()==48,'compound settle extent includes gear')
 for arm in ['forearm_L','forearm_R','hand_L','hand_R']:
  check(not chest.get_collision_exceptions().has(rag.bodies[arm]),'pouch solver collides with '+arm)
 for arm in ['upperarm_L','upperarm_R']:
  check(chest.get_collision_exceptions().has(rag.bodies[arm]),'adjacent shoulder solver exclusion retained')
 Equipment.set_enabled(chest,false)
 check(Equipment.shapes(chest,true).is_empty() and Contacts.extent_points(chest).size()==12,'rollback removes all three volumes from guard/settle')
 Equipment.set_enabled(chest,true);check(Equipment.shapes(chest,true).size()==3,'rollback reversible before death')
 for part in ['upperarm_L','upperarm_R','forearm_L','forearm_R','hand_L','hand_R']:
  var base:float=0.047 if part.begins_with('upperarm') else .04
  check(is_equal_approx(rag.bodies[part].get_child(0).shape.radius,base+Equipment.sleeve_padding(part)),'sleeve thickness '+part)
 var transforms:Array=[]
 for c in shapes:transforms.append(c.transform)
 check(rag.begin_death(Vector3.ZERO,'chest',Vector3.ZERO,actor.global_position)=='','start actual rig')
 for i in 8:await physics_frame
 var world:=Diagnostics.bone_world(rag)
 for body in rag.bodies.values():check((world[body.get_bone_id()]*body.body_offset).origin.distance_to(body.global_position)<.0001,'diagnostics use actual physics transform '+String(body.name))
 rag.freeze('manual')
 world=Diagnostics.bone_world(rag)
 for i in world.size():
  if i in [rag.bodies.upperarm_L.get_bone_id(),rag.bodies.forearm_R.get_bone_id(),rag.bodies.hand_R.get_bone_id()]:check(world[i].origin.distance_to((actor.skeleton.global_transform*actor.skeleton.get_bone_global_pose(i)).origin)<.0001,'frozen overlay follows resolved skeleton')
 for i in shapes.size():check(shapes[i].transform.is_equal_approx(transforms[i]),'gear local offset follows chest, no independent pose writer')
 actor.free();await process_frame
 var legacy=Character.new();root.add_child(legacy);await process_frame;legacy.animation_player.pause()
 var old=Rag.new();old.equipment_collision_enabled=false;legacy.add_child(old);check(old.configure(legacy.skeleton,legacy.animation_player)=='','legacy config')
 check(Equipment.shapes(old.bodies.chest,true).is_empty(),'preconfigure rollback creates no extra shapes');legacy.free();await process_frame
 var lab=Lab.new();root.add_child(lab)
 for i in 8:await process_frame
 var results:Array=[]
 for value in [2,3]:
  var result:Dictionary=await lab.run_stair(value);results.append(result)
  check(result.ray_hits==1 and result.deaths==1,'full actual ray stair chain '+str(value))
  check(result.state=='frozen' and result.pool,'stair completes with grounded blood '+str(value))
  check(result.sampled_vertices>=100 and result.sampled_frames>15,'posed shirt/glove arm coverage '+str(value))
  check(result.max_gear_depth<.025,'sampled sleeve/pouch depth <2.5cm '+str(value))
  check(result.max_world_depth<.025,'sampled sleeve/stair depth <2.5cm '+str(value))
  for mesh in lab.rows[0].actor.meshes:
   if 'Combat_Shirt' in String(mesh.name) or 'Articulated_Gloves' in String(mesh.name):check(mesh.visible,'arm rendering not disabled '+str(mesh.name))
 print('EQUIPMENT_ARM_METRICS ',JSON.stringify(results));lab.free();await process_frame
 print('EQUIPMENT_ARMS ',checks,' checks / ',failures,' failures');quit(1 if failures else 0)
