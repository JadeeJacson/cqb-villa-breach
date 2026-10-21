extends Resource
## Validated, versioned presentation policy. Does NOT decide damage/lethality.
const Defaults:={
 'gun_scale':2.0,'shin_multiplier':5.0,'head_multiplier':4.0,
 'blast_multiplier':2.0,'blast_radius':6.0,'blast_impulse':260.0,'blast_falloff':1.25,'blast_lift':.4,
 'release_strength':1.4,'direction_strength':2.8,'settle_damping':true,'feedback':true,
 'corpse_limit':12,'lifetime':120.0,'active_target':6,'burst_limit':12}
const Ranges:={
 'gun_scale':[0,4],'shin_multiplier':[0,12],'head_multiplier':[0,12],
 'blast_multiplier':[0,4],'blast_radius':[.1,50],'blast_impulse':[0,800],'blast_falloff':[.1,4],'blast_lift':[0,.8],
 'release_strength':[.5,1.6],'direction_strength':[0,4],
 'corpse_limit':[1,64],'lifetime':[.1,3600],'active_target':[1,24],'burst_limit':[1,32]}
@export var values:Dictionary=Defaults.duplicate(true)
static func validate(settings:Dictionary)->String:
 for key in settings:
  if not Defaults.has(key):return 'unknown_setting_'+str(key)
 var merged:=Defaults.duplicate(true);merged.merge(settings,true)
 for key in merged:
  var v=merged[key]
  if Defaults[key] is bool:
   if not v is bool:return 'invalid_'+key
  else:
   if not (v is float or v is int) or not is_finite(float(v)) or v<Ranges[key][0] or v>Ranges[key][1]:return 'invalid_'+key
   if Defaults[key] is int and float(v)!=floor(float(v)):return 'invalid_integer_'+key
 if merged.burst_limit<merged.active_target:return 'invalid_active_budget'
 return ''
func configure(settings:Dictionary)->String:
 var error:=validate(settings)
 if error!='':return error
 var next:=Defaults.duplicate(true);next.merge(settings,true)
 for key in next:
  if Defaults[key] is int:next[key]=int(next[key])
 values=next;return ''
static func preset(name:String)->Resource:
 var result=load('res://scripts/characters/ragdoll/death_tuning.gd').new()
 if not name in ['previous','current','strong']:return null
 result.configure({'gun_scale':1.0 if name=='previous' else 3.0 if name=='strong' else 2.0,'blast_multiplier':1.0 if name=='previous' else 3.0 if name=='strong' else 2.0})
 return result
func effect(kind:String,origin:Vector3=Vector3.ZERO)->Dictionary:
 var error:=validate(values)
 if error!='':return {'error':error}
 if kind=='gun':return {'kind':'gun','response_scale':values.gun_scale,'shin_multiplier':values.shin_multiplier,'head_multiplier':values.head_multiplier}
 if kind=='blast' and origin.is_finite():return {'kind':'blast','origin':origin,'multiplier':values.blast_multiplier,'radius':values.blast_radius,'max_impulse':values.blast_impulse,'falloff':values.blast_falloff,'lift':values.blast_lift,'occlusion':true}
 return {'error':'invalid_effect_kind_or_origin'}
func apply(rag:Node,tail:Node,registry:Node)->String:
 var error:=validate(values)
 if error!='':return error
 if not is_instance_valid(rag) or rag.state!='animated' or not is_instance_valid(tail) or not is_instance_valid(registry):return 'invalid_policy_target'
 error=registry.configure_policy(values.corpse_limit,values.lifetime,values.active_target,values.burst_limit)
 if error!='':return error
 rag.release_strength=values.release_strength;rag.direction_strength=values.direction_strength;tail.settle_damping_enabled=values.settle_damping
 return ''
func save_json(path:String)->String:
 var error:=validate(values)
 if error!='':return error
 var file:=FileAccess.open(path,FileAccess.WRITE)
 if file==null:return 'file_write_failed'
 file.store_string(JSON.stringify({'version':1,'values':values},'  '));return ''
func load_json(path:String)->String:
 var file:=FileAccess.open(path,FileAccess.READ)
 if file==null:return 'file_read_failed'
 if file.get_length()>65536:return 'file_too_large'
 var parsed=JSON.parse_string(file.get_as_text())
 if not parsed is Dictionary or parsed.get('version')!=1 or not parsed.get('values') is Dictionary:return 'invalid_preset_document'
 for key in parsed:
  if key not in ['version','values']:return 'unknown_document_key'
 return configure(parsed['values'])
