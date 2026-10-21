extends 'res://scripts/characters/ragdoll/ragdoll_aftermath_lab.gd'
## Real V2 visual driven through a unified gameplay-style death presentation request.
const Presenter=preload('res://scripts/characters/ragdoll/death_presenter.gd')
var presenter:Node
func reset_sample(index:int)->void:
 await super.reset_sample(index)
 presenter=Presenter.new();actor.add_child(presenter)
 var failure:String=presenter.set_up(rag,actor,fixtures,budget,aftermath)
 if not failure.is_empty():push_error('BRIDGE_SETUP '+failure)
func hit()->void:
 if _busy or rag.state!='animated' or not is_instance_valid(presenter):return
 if sample_id>=5 and inherited_motion.is_empty():return
 var row:Dictionary=samples[sample_id]
 var velocity:Vector3=Cases.world_velocity(row) if sample_id>=5 else row.velocity
 var impulse:Vector3=Cases.world_impulse(row) if sample_id>=5 else row.impulse
 var body:PhysicalBone3D=rag.bodies[row.part]
 var hit_position:Vector3=(actor.skeleton.global_transform*actor.skeleton.get_bone_global_pose(body.get_bone_id())*body.body_offset).origin
 var context:Dictionary=Presenter.make_context(velocity,row.part=='head','torso',{'position':hit_position+actor.global_basis*Vector3(.03,.02,0)},0.0)
 context['impulse']=impulse;context['seed']=20261019+sample_id
 if sample_id>=5:context['bone_motion']=inherited_motion
 var failure:String=presenter.present(context)
 if not failure.is_empty():push_error('BRIDGE_HIT '+failure)
 else:print('BRIDGE_HIT case=',row.id,' resolved=',presenter._context.resolved_part,' one_request=',presenter.started)
func _process(dt:float)->void:
 super._process(dt)
 if is_instance_valid(label):label.text=label.text.replace('V2 COMPLETE DEATH','V2 UNIFIED DEATH BRIDGE')
