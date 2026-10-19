extends SceneTree
class FakeController:
 extends Node
 signal frozen(reason:String)
 var state:="animated"
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;print('FAIL ',label)
func _initialize()->void:call_deferred('run')
func run()->void:
 var path:='res://scripts/characters/ragdoll/death_aftermath.gd'
 check(FileAccess.file_exists(path),'aftermath module exists')
 if not FileAccess.file_exists(path):finish();return
 var Af=load(path)
 var probe=Af.new()
 root.add_child(probe)
 check(not probe.observe_quiet([Vector3.ZERO],0.1,0.1,false),'no early freeze')
 for i in 80:probe.observe_quiet([Vector3.ZERO],1.0+i/60.0,1.0/60.0,false)
 check(not probe.ready_to_settle,'no freeze without ground support')
 probe.reset_quiet()
 for i in 80:probe.observe_quiet([Vector3.ZERO],1.6+i/60.0,1.0/60.0,true)
 check(probe.ready_to_settle,'quiet supported pose can presentation-settle')
 probe.reset_quiet()
 for i in 80:probe.observe_quiet([Vector3(float(i)*.04,0,0)],1.6+i/60.0,1.0/60.0,true)
 check(not probe.ready_to_settle,'moving corpse not presentation-settled')
 probe.free()
 var world:=Node3D.new();root.add_child(world)
 var floor_body:=StaticBody3D.new();world.add_child(floor_body)
 var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(6,.2,6);shape.shape=box;floor_body.add_child(shape);floor_body.position.y=-.1
 for i in 3:await physics_frame
 var a=Af.new();world.add_child(a)
 check(a.create_pool(Vector3(0,.25,0)),'ground pool created')
 check(a.pool_vertex_count>12,'pool has surface geometry')
 check(absf(a.pool_center.y-.004)<.01,'pool grounded, not pelvis height')
 check(a.pool_center.distance_to(Vector3(0,.004,0))<.02,'pool follows final pelvis projection')
 check(not a.create_pool(Vector3(2,.25,0)),'one pool per death')
 check(a.snapshot().get('version')==1,'versioned aftermath snapshot')
 check(a.snapshot().get('pool_created',false),'snapshot persists pool state')
 a.set_process(false);a._process(1.0)
 check(a.pool.scale.x>.1 and a.pool.scale.x<1,'pool grows gradually')
 a._process(2.0)
 check(is_equal_approx(a.pool.scale.x,1.0),'pool growth bounded at full size')
 var frozen_vertices:PackedVector3Array=a.pool.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
 for v:Vector3 in frozen_vertices:
  check(absf(v.y)<.01,'all pool vertices lie on sampled plane')
 a.free()
 var miss=Af.new();world.add_child(miss)
 check(not miss.create_pool(Vector3(15,3,15)),'no pool without surface')
 miss.free()
 var stub:=FakeController.new();world.add_child(stub)
 var budget_pool=Af.new();world.add_child(budget_pool);budget_pool.bind(stub)
 stub.frozen.emit('budget_forced')
 check(not budget_pool.pool_created,'budget forced freeze does not fabricate lethal blood')
 budget_pool.free();stub.free()
 # An elevated narrow tread: wedges must not bridge down to the floor.
 var step:=StaticBody3D.new();world.add_child(step);step.position=Vector3(0,.4,0)
 var step_shape:=CollisionShape3D.new();var step_box:=BoxShape3D.new();step_box.size=Vector3(2,.2,.32);step_shape.shape=step_box;step.add_child(step_shape)
 for i in 3:await physics_frame
 var edge=Af.new();world.add_child(edge)
 check(edge.create_pool(Vector3(0,.7,0)),'pool can rest on narrow stair tread')
 var edge_vertices:PackedVector3Array=edge.pool.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
 for v:Vector3 in edge_vertices:check(absf(v.z)<=.161,'pool does not extend over tread edge')
 edge.free();world.free();finish()
func finish()->void:
 print('AFTERMATH ',checks,' checks / ',failures,' failures')
 quit(1 if failures else 0)
