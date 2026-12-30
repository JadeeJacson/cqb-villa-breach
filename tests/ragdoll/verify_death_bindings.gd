extends SceneTree
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;print('FAIL ',label)
func _initialize()->void:call_deferred('run')
func run()->void:
 var Character=load('res://scripts/characters/v2/character_v2.gd')
 var Rag=load('res://scripts/characters/ragdoll/character_ragdoll.gd')
 var Presenter=load('res://scripts/characters/ragdoll/death_presenter.gd')
 var Tail=load('res://scripts/characters/ragdoll/death_aftermath.gd')
 var Budget=load('res://scripts/characters/ragdoll/ragdoll_budget.gd')
 var world:=Node3D.new();root.add_child(world)
 var actor=Character.new();world.add_child(actor);await process_frame
 var rag=Rag.new();actor.add_child(rag);check(rag.configure(actor.skeleton,actor.animation_player)=='','real rig setup')
 var tree:=AnimationTree.new();actor.add_child(tree)
 check(rag.bind_animation_tree(tree)=='animation_tree_player_mismatch','foreign/unbound tree rejected')
 tree.anim_player=tree.get_path_to(actor.animation_player)
 var node:=AnimationNodeAnimation.new();node.animation='ready_idle';tree.tree_root=node
 check(rag.bind_animation_tree(tree)=='','explicit animation tree binding')
 tree.active=true
 check(rag.begin_death(Vector3.INF,'chest',Vector3.ZERO,Vector3.ZERO)=='invalid_impact' and tree.active,'bad hit preserves both animation writers')
 var tail=Tail.new();world.add_child(tail);tail.bind(rag)
 var presenter=Presenter.new();actor.add_child(presenter)
 check(presenter.set_up(rag,actor,world,Budget.new(),tail)=='','presenter setup')
 var calls:Array=[]
 check(presenter.bind_weapon_releaser(Callable())=='invalid_weapon_callback','invalid custom weapon rejected')
 check(presenter.bind_weapon_releaser(func(_visual,root_node,velocity,seed):
  calls.append({'velocity':velocity,'seed':seed})
  var body:=RigidBody3D.new();root_node.add_child(body);body.position=Vector3(0,1,0);return body
 )=='','future weapon system owns release implementation')
 check(presenter.present({'velocity':Vector3(1,0,0),'seed':42})=='','death via external rig contract')
 check(not tree.active and not actor.animation_player.active,'both tree and player stop before physics owns bones')
 check(calls.size()==1 and calls[0].velocity==Vector3(1,0,0) and calls[0].seed==42,'custom drop receives motion and seed once')
 check(is_instance_valid(presenter.dropped_weapon),'custom world-owned gun retained')
 check(presenter.present({'velocity':Vector3.ZERO})=='already_presented' and calls.size()==1,'no repeated custom drop')
 check(presenter.bind_weapon_releaser(func():pass)=='already_presented','cannot replace provider after death')
 check(rag.bind_animation_tree(null)=='not_animated','cannot replace animation writer during physics')
 rag.freeze('manual');world.free()
 print('DEATH_BINDINGS ',checks,' checks / ',failures,' failures');quit(1 if failures else 0)
