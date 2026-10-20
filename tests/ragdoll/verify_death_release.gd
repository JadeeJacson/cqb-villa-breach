extends SceneTree
const Release=preload('res://scripts/characters/ragdoll/death_release.gd')
const Character=preload('res://scripts/characters/v2/character_v2.gd')
const Rag=preload('res://scripts/characters/ragdoll/character_ragdoll.gd')
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;print('FAIL ',label)
func _initialize()->void:call_deferred('run')
func run()->void:
 seed(9182);var before:=randf();var after_expected:=randf();seed(9182);check(randf()==before,'global RNG baseline')
 var sample:Dictionary=Release.plan(100,Vector3.ZERO,Vector3(0,0,2.4))
 check(randf()==after_expected,'own RNG does not consume global sequence')
 check(sample==Release.plan(100,Vector3.ZERO,Vector3(0,0,2.4)),'same seed reproduces input parameters')
 check(sample!=Release.plan(101,Vector3.ZERO,Vector3(0,0,2.4)),'different seeds vary input parameters')
 for velocity in [Vector3(.55,0,0),Vector3(-1.8,0,0),Vector3(0,0,1.4),Vector3(0,0,-1),Vector3(0,.5,0)]:
  check(Release.plan(1,velocity,Vector3.ZERO).is_empty(),'moving / falling path unchanged '+str(velocity))
 check(Release.plan(1,Vector3.ZERO,Vector3(0,0,40)).gain<sample.gain,'strong impact dominates release')
 for value in 64:
  var choice:Dictionary=Release.plan(value,Vector3.ZERO,Vector3(0,0,2.4))
  var old:Dictionary=Release.plan(value,Vector3.ZERO,Vector3(0,0,2.4),1.0)
  check(choice.lateral_deg==old.lateral_deg and choice.gain==old.gain,'same hip bounds and motion gate')
  check(choice.lean==old.lean and choice.roll==old.roll and choice.knee==old.knee and choice.waist==old.waist,'same seed draws, stronger application not cherry-picked directions')
  check(choice.strength==1.4 and choice.delay>=old.delay and old.delay<=.12,'bounded wider timing and strength')
  var off:Dictionary=Release.plan(value,Vector3.ZERO,Vector3(0,0,2.4),1.4,false)
  check(off.push_local==Vector3.ZERO,'direction-only rollback')
  check(choice.push_local.y==0 and choice.push_local.length()>=2.7999 and choice.push_local.length()<=5.6001,'horizontal increased request bounded')
  check(off.lean==choice.lean and off.knee==choice.knee and off.delay==choice.delay,'bias draws do not alter joint random sequence')
  check(choice.gain>0 and choice.gain<=1,'gain bounded')
  check(absf(choice.lean)<=1 and absf(choice.roll)<=1,'lean bounded')
  check(choice.knee>=.035 and choice.knee<=.075 and choice.waist>=.055 and choice.waist<=.11,'small impulse parameters')
  check(choice.lateral_deg>=11 and choice.lateral_deg<=18,'hip range bounded')
  check(choice.delay>=.035 and choice.delay<=.1541,'release timing bounded')
 for inertia in [.1,1.0,10.0,100.0]:
  var inv:=Basis.IDENTITY.scaled(Vector3.ONE*inertia)
  for velocity in [Vector3.ZERO,Vector3(3,1,-2),Vector3(-7,4,8)]:
   for request in [Vector3.ZERO,Vector3(.1,.05,-.02),Vector3(20,-10,8)]:
    var impulse:=Release.bounded_impulse(request,velocity,inv)
    var energy:float=velocity.dot(impulse)+.5*impulse.dot(inv*impulse)
    check(impulse.is_finite() and impulse.length()<=request.length()+.00001,'couple never amplifies request')
    check(energy<=.15001,'added energy <= .15 J per couple')
 var quadrants:={}
 for value in 128:
  var direction:Vector3=Release.plan(value,Vector3.ZERO,Vector3.ZERO).push_local
  quadrants[str(signf(direction.x))+','+str(signf(direction.z))]=true
 check(quadrants.size()==4,'direction sampler covers forward/back/left/right quadrants')
 for inverse_mass in [.01,.1,1.0]:
  for velocity in [Vector3.ZERO,Vector3(2,0,-3),Vector3(-2,4,3)]:
   var request:=Vector3(2,0,-1)
   var impulse:=Release.bounded_push(request,velocity,inverse_mass)
   check(velocity.dot(impulse)+.5*inverse_mass*impulse.length_squared()<=.20001,'bias added energy <= .20 J')
   check(impulse.y==0 and impulse.length()<=request.length()+.00001,'bias does not launch upward or amplify request')
 check(Release.bounded_push(Vector3.INF,Vector3.ZERO,.1)==Vector3.ZERO,'nonfinite bias rejected')
 for bad in [NAN,INF,0.0,1.61]:check(Release.plan(100,Vector3.ZERO,Vector3.ZERO,bad).is_empty(),'reject invalid strength')
 var world:=Node3D.new();root.add_child(world)
 var ground:=StaticBody3D.new();var cs:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=Vector3(30,.3,30);cs.shape=shape;ground.add_child(cs);ground.position.y=-.15;world.add_child(ground)
 var finals:=[]
 for value in [-1,100,101,102]:
  var actor=Character.new();world.add_child(actor);actor.position.y=.015;await process_frame
  actor.animation_player.pause();actor.animation_player.seek(.37,true)
  var rag=Rag.new();actor.add_child(rag);check(rag.configure(actor.skeleton,actor.animation_player)=='','configure rig')
  var hit:Vector3=(actor.skeleton.global_transform*actor.skeleton.get_bone_global_pose(rag.bodies.chest.get_bone_id())*rag.bodies.chest.body_offset).origin
  check(rag.begin_death(Vector3.ZERO,'chest',Vector3.BACK*2.4,hit,{},'bad')=='invalid_release_seed' and rag.state=='animated' and actor.animation_player.active,'invalid seed preserves animation')
  rag.release_strength=NAN
  check(rag.begin_death(Vector3.ZERO,'chest',Vector3.BACK*2.4,hit,{},100)=='invalid_release_strength' and rag.state=='animated' and actor.animation_player.active,'invalid strength preserves animation')
  rag.release_strength=1.4
  var expected:Vector3=rag.bodies.pelvis.global_position
  check(rag.begin_death(Vector3.ZERO,'chest',Vector3.BACK*2.4,hit,{},null if value==-1 else value)=='','begin death')
  check(rag.bodies.pelvis.global_position.distance_to(expected)<.001,'release does not teleport root / pose')
  check(rag.release_choice.is_empty()==(value==-1),'legacy opt-out exact path')
  if value!=-1:
   for part in ['thigh_L','thigh_R']:
    var body:PhysicalBone3D=rag.bodies[part]
    var frame:Basis=body.global_basis*Basis.from_euler(body.joint_rotation)
    var index:int=0 if absf(frame.x.dot(actor.skeleton.global_basis.z))>absf(frame.z.dot(actor.skeleton.global_basis.z)) else 2
    var axis:String=['x','y','z'][index]
    var upper:float=body.get('joint_constraints/'+axis+'/angular_limit_upper')
    check(upper>11 and upper<25,'narrowed lateral limit on actual hip frame')
  for frame in 245:
   await physics_frame
   if frame%30==0:
    for body:PhysicalBone3D in rag.bodies.values():
     check(body.global_position.is_finite() and body.linear_velocity.length()<20 and body.angular_velocity.length()<100,'bounded simulation '+str(value))
  check(not rag._release_pending and not rag._secondary_release_pending,'both one-shot releases consumed')
  if value!=-1:
   var applied:Vector3=rag.release_choice.applied_push
   check(applied.y==0 and applied.length()>0 and applied.length()<=5.6001,'actual direction impulse is finite small and horizontal')
  check(rag.state=='frozen','bounded final simulation time')
  var pelvis:Vector3=(actor.skeleton.global_transform*actor.skeleton.get_bone_global_pose(rag.bodies.pelvis.get_bone_id())*rag.bodies.pelvis.body_offset).origin
  var head:Vector3=(actor.skeleton.global_transform*actor.skeleton.get_bone_global_pose(rag.bodies.head.get_bone_id())*rag.bodies.head.body_offset).origin
  check(pelvis.y<.5 and head.y<.5,'body finishes grounded')
  finals.append(pelvis);print('RELEASE_FINAL seed=',value,' pelvis=',pelvis,' head=',head,' reason=',rag.stop_reason)
  actor.free();await process_frame
 var spread:float=finals[1].distance_to(finals[2])
 check(spread>.01,'different seeds alter physical output; visual quality reviewed separately')
 print('RELEASE_SPREAD ',spread)
 world.free();await process_frame
 print('DEATH_RELEASE ',checks,' checks / ',failures,' failures');quit(1 if failures else 0)
