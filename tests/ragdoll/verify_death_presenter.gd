extends SceneTree
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;print('FAIL ',label)
func _initialize()->void:call_deferred('run')
func run()->void:
 var path:='res://scripts/characters/ragdoll/death_presenter.gd'
 check(FileAccess.file_exists(path),'unified death presenter exists')
 if not FileAccess.file_exists(path):finish();return
 var Presenter=load(path)
 # Invalid input cannot erase pre-death velocity or manufacture an impulse.
 check(Presenter.make_context(Vector3.INF,false,'torso',{},0.0).is_empty(),'reject nonfinite velocity')
 check(Presenter.make_context(Vector3.ZERO,false,'torso',{},-1.0).is_empty(),'reject negative strength')
 var c:Dictionary=Presenter.make_context(Vector3(1,0,0),false,'torso',{},0.0)
 check(c.velocity==Vector3(1,0,0),'retain velocity before gameplay zeroing')
 check(c.impulse==Vector3.ZERO,'no fake impulse for legacy empty context')
 var valid:Dictionary=Presenter.make_context(Vector3.ZERO,true,'torso',{'position':Vector3(0,1,0),'direction':Vector3(0,0,2)},2.4)
 check(valid.part=='head','head flag authoritative')
 check(valid.impulse.is_equal_approx(Vector3(0,0,2.4)),'normalized hit direction and explicit magnitude')
 var Character=load('res://scripts/characters/v2/character_v2.gd')
 var Ragdoll=load('res://scripts/characters/ragdoll/character_ragdoll.gd')
 var Aftermath=load('res://scripts/characters/ragdoll/death_aftermath.gd')
 var Budget=load('res://scripts/characters/ragdoll/ragdoll_budget.gd')
 var world:=Node3D.new();root.add_child(world)
 var actor=Character.new();actor.position.y=2;world.add_child(actor)
 for i in 3:await process_frame
 actor.animation_player.pause();actor.animation_player.seek(.37,true)
 var rag=Ragdoll.new();actor.add_child(rag);check(rag.configure(actor.skeleton,actor.animation_player)=='','configure actual rig')
 var aft=Aftermath.new();world.add_child(aft);aft.bind(rag)
 var bridge=Presenter.new();actor.add_child(bridge)
 var pools:Array=[];var starts:Array=[];var completions:Array=[]
 bridge.death_presented.connect(func(info):starts.append(info))
 bridge.death_completed.connect(func(info):completions.append(info))
 check(bridge.set_up(rag,actor,world,Budget.new(),aft,'external',Callable())=='external_pool_callback_missing','external pool requires callback')
 check(rag.state=='animated' and aft.local_pool_enabled,'invalid setup leaves old path intact')
 check(bridge.set_up(rag,actor,world,Budget.new(),aft,'external',func(origin):pools.append(origin))=='','external pool owner setup')
 check(not aft.local_pool_enabled,'no duplicate lab pool with external Effects owner')
 check(bridge.present({'velocity':Vector3.INF})!='','reject bad death before animation stops')
 check(rag.state=='animated' and actor.weapon_meshes[0].visible,'rejection preserves animation and held gun')
 var near:Vector3=(actor.skeleton.global_transform*actor.skeleton.get_bone_global_pose(rag.bodies['shin_L'].get_bone_id())*rag.bodies['shin_L'].body_offset).origin
 check(bridge.resolve_part('limb_leg',near)=='shin_L','legacy limb side/segment resolved by current world hit')
 check(bridge.resolve_part('torso',Vector3.ZERO)=='chest','legacy torso maps chest')
 var context:Dictionary=Presenter.make_context(Vector3(1,0,0),false,'torso',{},0.0)
 check(bridge.present({'velocity':Vector3.ZERO,'seed':'bad'})=='invalid_release_seed' and rag.state=='animated','bad variation seed preserves animated state')
 check(bridge.present(context)=='','death starts once')
 check(starts[0].release_seed is int,'fallback seed published with event')
 var first_seed:int=starts[0].release_seed
 check(bridge.present(context)=='already_presented','duplicate lethal callback ignored')
 var guns:=0
 for child in world.get_children():
  if child.name=='DetachedDeathWeapon':guns+=1
 check(guns==1 and starts.size()==1,'exactly one gun and one local start signal')
 check(rag.freeze('manual'),'test manual freeze')
 check(pools.is_empty(),'manual diagnostic freeze does not call lethal pool Effects')
 check(completions.size()==1,'one completion signal')
 world.free()
 # A second real death exercises the external blood callback, not the lab pool.
 world=Node3D.new();root.add_child(world);actor=Character.new();actor.position.y=2;world.add_child(actor)
 for i in 3:await process_frame
 actor.animation_player.pause();rag=Ragdoll.new();actor.add_child(rag);check(rag.configure(actor.skeleton,actor.animation_player)=='','second configure')
 aft=Aftermath.new();world.add_child(aft);aft.bind(rag);bridge=Presenter.new();actor.add_child(bridge)
 check(bridge.set_up(rag,actor,world,Budget.new(),aft,'external',func(origin):pools.append(origin))=='','second setup')
 check(bridge.present(context)=='','second death')
 check(bridge._context.release_seed is int and bridge._context.release_seed!=first_seed,'separate deaths do not all use constant fallback seed')
 rag.freeze('presentation_settled');check(pools.size()==1 and not aft.pool_created,'external pool requested exactly once, local pool suppressed')
 check(not rag.freeze('natural') and pools.size()==1,'repeated freeze cannot duplicate pool')
 world.free();finish()
func finish()->void:
 print('DEATH_PRESENTER ',checks,' checks / ',failures,' failures');quit(1 if failures else 0)
