extends RefCounted
## Opt-in PRESENTATION response. Caller still decides damage/lethality.
## Shot direction is muzzle -> target, world space. Impulses are N.s, not forces.
const DEFAULT_RESPONSE_SCALE:=2.0
const SHIN_MULTIPLIER:=5.0
const HEAD_MULTIPLIER:=4.0
const BLAST_RADIUS:=6.0
const BLAST_IMPULSE:=260.0
static func center(rag:Node,part:String)->Vector3:
 var body:PhysicalBone3D=rag.bodies[part]
 return (rag.skeleton.global_transform*rag.skeleton.get_bone_global_pose(body.get_bone_id())*body.body_offset).origin
static func number(options:Dictionary,key:String,fallback:float,low:float,high:float)->bool:
 var v=options.get(key,fallback)
 return (v is float or v is int) and is_finite(float(v)) and float(v)>=low and float(v)<=high
static func plan(rag:Node,part:String,impulse:Vector3,hit:Vector3,options:Dictionary,seed_value:int)->Dictionary:
 if not is_instance_valid(rag) or rag.get('state')!='animated' or not rag.bodies.has(part) or not impulse.is_finite() or not hit.is_finite():return {'error':'invalid_effect_input'}
 var kind=options.get('kind','gun')
 if not kind is String or kind not in ['gun','blast']:return {'error':'invalid_effect_kind'}
 var result:={'error':'','part':part,'impulse':impulse,'position':hit,'additional_impacts':[],'suppress_release':false,'direction_bias':true,'audit':{'kind':kind,'seed':seed_value}}
 if kind=='gun':
  for entry in [['shin_multiplier',SHIN_MULTIPLIER],['head_multiplier',HEAD_MULTIPLIER]]:
   if not number(options,entry[0],entry[1],0,12):return {'error':'invalid_'+str(entry[0])}
  if not number(options,'response_scale',DEFAULT_RESPONSE_SCALE,0,4):return {'error':'invalid_response_scale'}
  var response_scale:=float(options.get('response_scale',DEFAULT_RESPONSE_SCALE))
  var multiplier:=1.0
  if part.begins_with('shin_'):multiplier=float(options.get('shin_multiplier',SHIN_MULTIPLIER))
  elif part=='head':multiplier=float(options.get('head_multiplier',HEAD_MULTIPLIER))
  # Stable torso/thigh and other parts keep the original impulse and hit offset EXACTLY.
  if not part.begins_with('shin_') and part!='head':
   result.audit['multiplier']=1.0;result.audit['style']='normal';return result
  var body:PhysicalBone3D=rag.bodies[part]
  var request:=impulse*multiplier;var style:='back' if part=='head' else 'local_shin'
  if part=='head' and not impulse.is_zero_approx() and multiplier>1.0:
   var rng:=RandomNumberGenerator.new();rng.seed=seed_value
   var side:=rng.randi_range(-1,1)
   var lateral:=impulse.normalized().cross(Vector3.UP).normalized()
   request+=lateral*impulse.length()*(multiplier-1.0)*float(side)*rng.randf_range(.65,1.0)
   style=['side_positive_axis','back','side_negative_axis'][side+1]
  # Safety cap bounds added LOCAL linear velocity, not inherited motion or final pose.
  var cap:float=body.mass*(6.0 if part=='head' else 7.0)
  # Scale the ENTIRE previous capped response, including seeded lateral head bias.
  # Thus scale2 really doubles each vector component, not just the forward term.
  var base_response:=request.limit_length(cap)
  result.impulse=(base_response*response_scale).limit_length(cap*2.0)
  # Head impulses must not use a long skin/camera lever arm; keep real local hit placement.
  var offset:=hit-center(rag,part)
  result.position=center(rag,part)+offset.limit_length(.07 if part=='head' else .22)
  result.direction_bias=false
  result.audit.merge({'multiplier':multiplier,'style':style,'base_response':base_response,'response_scale':response_scale,'effective_multiplier':multiplier*response_scale,'requested_impulse':base_response*response_scale,'applied_impulse':result.impulse,'local_delta_speed':result.impulse.length()/body.mass,'capped':request.length()>cap+.00001 or (base_response*response_scale).length()>cap*2.0+.00001})
  return result
 for entry in [['radius',BLAST_RADIUS,.1,50.0],['max_impulse',BLAST_IMPULSE,0,800.0],['multiplier',DEFAULT_RESPONSE_SCALE,0,4.0],['falloff',1.25,.1,4.0],['lift',.40,0,.8]]:
  if not number(options,entry[0],entry[1],entry[2],entry[3]):return {'error':'invalid_blast_'+str(entry[0])}
 var origin=options.get('origin')
 if not origin is Vector3 or not origin.is_finite():return {'error':'invalid_blast_origin'}
 var radius:=float(options.get('radius',BLAST_RADIUS))
 # Actor-root distance gives a single, auditable range envelope; limbs cannot leak outside range.
 var distance:float=rag.skeleton.global_position.distance_to(origin)
 if distance>=radius:return {'error':'outside_blast_radius'}
 var falloff:=pow(1.0-distance/radius,float(options.get('falloff',1.25)))
 var total:=minf(800.0,float(options.get('max_impulse',BLAST_IMPULSE))*float(options.get('multiplier',DEFAULT_RESPONSE_SCALE))*falloff)
 var mass:=0.0
 for body:PhysicalBone3D in rag.bodies.values():mass+=body.mass
 var occlusion=options.get('occlusion',true)
 if not occlusion is bool:return {'error':'invalid_blast_occlusion'}
 var blocked:=0;var actual:=Vector3.ZERO
 var rng:=RandomNumberGenerator.new();rng.seed=seed_value
 var fallback_angle:=rng.randf_range(0,TAU)
 for key:String in rag.bodies:
  var at:=center(rag,key)
  if occlusion:
   var query:=PhysicsRayQueryParameters3D.create(origin,at,1)
   var wall:Dictionary=rag.skeleton.get_world_3d().direct_space_state.intersect_ray(query)
   if not wall.is_empty():blocked+=1;continue
  var delta:Vector3=at-origin;delta.y=0
  var outward:=delta.normalized() if delta.length_squared()>.000001 else Vector3(cos(fallback_angle),0,sin(fallback_angle))
  var direction:Vector3=(outward+Vector3.UP*float(options.get('lift',.40))).normalized()
  var body:PhysicalBone3D=rag.bodies[key]
  var push:=direction*total*body.mass/mass
  result.additional_impacts.append({'part':key,'impulse':push,'position':at})
  actual+=push
 if result.additional_impacts.is_empty():return {'error':'blast_fully_occluded'}
 result.impulse=Vector3.ZERO;result.suppress_release=true;result.direction_bias=false
 result.audit.merge({'distance':distance,'radius':radius,'falloff':falloff,'requested_total':total,'net_impulse':actual,'blocked_parts':blocked,'affected_parts':result.additional_impacts.size(),'occlusion':occlusion})
 return result

# Detached weapon receives the same bounded radial DELTA VELOCITY envelope,
# sampled at its own release position. World cover is tested independently.
static func weapon_blast(world:Node3D,at:Vector3,mass:float,options:Dictionary,seed_value:int)->Dictionary:
 if not is_instance_valid(world) or not world.is_inside_tree() or not at.is_finite() or not is_finite(mass) or mass<=0:return {'error':'invalid_weapon_input'}
 for entry in [['radius',BLAST_RADIUS,.1,50.0],['max_impulse',BLAST_IMPULSE,0,800.0],['multiplier',DEFAULT_RESPONSE_SCALE,0,4.0],['falloff',1.25,.1,4.0],['lift',.40,0,.8]]:
  if not number(options,entry[0],entry[1],entry[2],entry[3]):return {'error':'invalid_weapon_setting'}
 var origin=options.get('origin')
 if not origin is Vector3 or not origin.is_finite() or not options.get('occlusion',true) is bool:return {'error':'invalid_weapon_origin'}
 var distance:=at.distance_to(origin);var radius:=float(options.get('radius',BLAST_RADIUS))
 if distance>=radius:return {'error':'','impulse':Vector3.ZERO,'blocked':false}
 if options.get('occlusion',true) and not world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(origin,at,1)).is_empty():return {'error':'','impulse':Vector3.ZERO,'blocked':true}
 var delta:Vector3=at-origin;delta.y=0
 if delta.length_squared()<.000001:
  var rng:=RandomNumberGenerator.new();rng.seed=seed_value;var a:=rng.randf_range(0,TAU);delta=Vector3(cos(a),0,sin(a))
 var speed:=minf(10.0,float(options.get('max_impulse',BLAST_IMPULSE))*float(options.get('multiplier',DEFAULT_RESPONSE_SCALE))*pow(1-distance/radius,float(options.get('falloff',1.25)))/80.0)
 return {'error':'','impulse':(delta.normalized()+Vector3.UP*float(options.get('lift',.4))).normalized()*speed*mass,'blocked':false}
