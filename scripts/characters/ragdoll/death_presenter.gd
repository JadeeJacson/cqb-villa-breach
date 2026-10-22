extends Node
## Presentation-only bridge. Caller owns lethality, AI/nav/capsule, scoring and EventBus.
## Capture velocity BEFORE existing Enemy._die() clears it. No production singleton.
signal death_presented(context:Dictionary)
signal death_completed(snapshot:Dictionary)
const Impact=preload('res://scripts/characters/ragdoll/death_impact.gd')
const Weapon=preload('res://scripts/characters/ragdoll/death_weapon.gd')
var rag:Node
var actor:Node3D
var world:Node3D
var budget:RefCounted
var aftermath:Node3D
var pool_owner:='lab'
var pool_callback:=Callable()
var started:=false
var configured:=false
var dropped_weapon:RigidBody3D
var _pool_requested:=false
var _context:Dictionary={}
var weapon_releaser:=Callable()
func bind_weapon_releaser(callback:Callable)->String:
 if started:return 'already_presented'
 if not callback.is_valid():return 'invalid_weapon_callback'
 weapon_releaser=callback;return ''
static func make_context(velocity:Vector3,is_head:bool,part:String,impact:Dictionary,strength:float=0.0)->Dictionary:
 if not velocity.is_finite() or not is_finite(strength) or strength<0:return {}
 var result:={'velocity':velocity,'part':'head' if is_head else part,'impulse':Vector3.ZERO}
 if impact.has('position'):
  if not impact.position is Vector3 or not impact.position.is_finite():return {}
  result['position']=impact.position
 if strength>0:
  var direction=impact.get('direction')
  if not direction is Vector3 or not direction.is_finite() or direction.length_squared()<.000001:return {}
  result.impulse=direction.normalized()*strength
 return result
func set_up(controller:Node,visual:Node3D,world_root:Node3D,budget_value:RefCounted,tail:Node3D,owner_mode:String='lab',external_pool:Callable=Callable())->String:
 if configured:return 'already_configured'
 if not owner_mode in ['lab','external']:return 'invalid_pool_owner'
 if owner_mode=='external' and not external_pool.is_valid():return 'external_pool_callback_missing'
 if not is_instance_valid(controller) or controller.get('state')!='animated':return 'ragdoll_not_ready'
 if not is_instance_valid(visual) or visual.get('skeleton')!=controller.skeleton:return 'visual_rig_mismatch'
 if not is_instance_valid(world_root) or not world_root.is_inside_tree():return 'world_missing'
 if not is_instance_valid(tail) or tail.get('rag')!=controller:return 'aftermath_mismatch'
 if budget_value==null or not budget_value.has_method('admit'):return 'budget_missing'
 rag=controller;actor=visual;world=world_root;budget=budget_value;aftermath=tail;pool_owner=owner_mode;pool_callback=external_pool
 aftermath.local_pool_enabled=pool_owner=='lab'
 rag.frozen.connect(_on_frozen)
 configured=true;return ''
func _part_center(part:String)->Vector3:
 var body:PhysicalBone3D=rag.bodies[part]
 return (rag.skeleton.global_transform*rag.skeleton.get_bone_global_pose(body.get_bone_id())*body.body_offset).origin
func resolve_part(value:String,hit:Vector3)->String:
 if rag.bodies.has(value):return value
 if value=='head':return 'head'
 if value in ['torso','']:return 'chest'
 var choices:Array=[]
 if value=='limb_arm':choices=['upperarm_L','forearm_L','hand_L','upperarm_R','forearm_R','hand_R']
 elif value=='limb_leg':choices=['thigh_L','shin_L','foot_L','thigh_R','shin_R','foot_R']
 else:return ''
 var best:='';var distance:=INF
 for part:String in choices:
  var d:=_part_center(part).distance_squared_to(hit)
  if d<distance:distance=d;best=part
 return best
func present(context:Dictionary)->String:
 if not configured:return 'not_configured'
 if started:return 'already_presented'
 var velocity=context.get('velocity');var impulse=context.get('impulse',Vector3.ZERO)
 if not velocity is Vector3 or not velocity.is_finite() or not impulse is Vector3 or not impulse.is_finite():return 'invalid_motion'
 if not is_instance_valid(actor) or not is_instance_valid(rag) or not is_instance_valid(world):return 'presenter_owner_freed'
 var hit=context.get('position',_part_center('chest'))
 if not hit is Vector3 or not hit.is_finite():return 'invalid_position'
 var part:=resolve_part(String(context.get('part','')),hit)
 if part.is_empty():return 'unknown_part'
 if not context.has('position'):hit=_part_center(part)
 var motion=context.get('bone_motion',{})
 if not motion is Dictionary:return 'invalid_bone_motion'
 var release_seed:Variant=null
 if bool(context.get('variation',true)):
  if context.has('seed'):
   if not context.seed is int:return 'invalid_release_seed'
   release_seed=context.seed
  else:
   # Independent per-death fallback; production callers should supply a recorded event seed.
   var rng:=RandomNumberGenerator.new();rng.randomize();release_seed=rng.randi()
 var effect:Dictionary={}
 if context.has('death_effect'):
  if not context.death_effect is Dictionary:return 'invalid_death_effect'
  var effect_seed=context.get('seed',release_seed if release_seed!=null else 1)
  if not effect_seed is int:return 'invalid_effect_seed'
  effect=Impact.plan(rag,part,impulse,hit,context.death_effect,effect_seed)
  if not effect.get('error','').is_empty():return effect.error
  impulse=effect.impulse;hit=effect.position
  if effect.suppress_release:release_seed=null
 var failure:String=rag.begin_death(velocity,part,impulse,hit,motion,release_seed,effect)
 if not failure.is_empty():return failure
 started=true;_context=context.duplicate(true);_context['resolved_part']=part;_context['release_seed']=release_seed
 if not effect.is_empty():_context['impact_audit']=effect.audit
 budget.admit(rag)
 if weapon_releaser.is_valid():
  var released=weapon_releaser.call(actor,world,velocity,int(context.get('seed',1)))
  if released is RigidBody3D and is_instance_valid(released) and released.is_inside_tree() and world.is_ancestor_of(released):dropped_weapon=released
  elif released!=null:push_warning('Death presenter: custom weapon callback must return world-owned RigidBody3D or null')
 else:
  dropped_weapon=Weapon.release(actor,world,velocity,int(context.get('seed',1)))
  if dropped_weapon==null:push_warning('Death presenter: no detachable visible weapon (unarmed or unsupported asset)')
 if is_instance_valid(dropped_weapon) and context.get('death_effect',{}).get('kind','')=='blast':
  var weapon_effect:=Impact.weapon_blast(world,dropped_weapon.global_position,dropped_weapon.mass,context.death_effect,int(context.get('seed',1)))
  if weapon_effect.get('error','')=='':
   dropped_weapon.apply_central_impulse(weapon_effect.impulse)
   _context['weapon_blast_audit']=weapon_effect
 death_presented.emit(_context.duplicate(true));return '' 
func _on_frozen(reason:String)->void:
 if not started:return
 var origin:=_part_center('pelvis')
 if pool_owner=='external' and not _pool_requested and reason in ['natural','presentation_settled','budget_grounded','timeout_forced']:
  _pool_requested=true
  if pool_callback.is_valid():pool_callback.call(origin)
 death_completed.emit({'version':1,'reason':reason,'origin':origin,'pose':rag.capture_pose(),'aftermath':aftermath.snapshot(),'pool_owner':pool_owner})
