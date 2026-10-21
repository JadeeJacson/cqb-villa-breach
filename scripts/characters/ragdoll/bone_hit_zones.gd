extends Node3D
## Explicit opt-in living hit Areas, using existing layer 6 (bit 32), not a migration.
## No damage, HP, surrender or AI ownership. Call sync_pose after your final bone writer.
var rag:Node
var zones:Dictionary={}
var active:=false
var layer_bits:=32
func configure(controller:Node,mask_value:int=32)->String:
 if is_instance_valid(rag):return 'already_configured'
 if not is_instance_valid(controller) or controller.get('state')!='animated':return 'rig_not_animated'
 if mask_value<=0:return 'invalid_layer'
 rag=controller;layer_bits=mask_value
 for part:String in rag.bodies:
  var body:PhysicalBone3D=rag.bodies[part]
  var area:=Area3D.new();area.name='Hit_'+part
  area.collision_layer=0;area.collision_mask=0;area.monitoring=false;area.monitorable=false
  area.set_meta('part',legacy_tag(part));area.set_meta('ragdoll_part',part);area.set_meta('hit_zones',self)
  var shape:=CollisionShape3D.new();var source:CollisionShape3D=body.get_child(0)
  shape.shape=source.shape.duplicate();shape.transform=source.transform;area.add_child(shape)
  add_child(area);zones[part]=area
 rag.frozen.connect(func(_reason):set_active(false))
 process_physics_priority=15;sync_pose();return ''
static func legacy_tag(part:String)->String:
 if part=='head':return 'head'
 if part.begins_with('upperarm') or part.begins_with('forearm') or part.begins_with('hand'):return 'limb_arm'
 if part.begins_with('thigh') or part.begins_with('shin') or part.begins_with('foot'):return 'limb_leg'
 return 'torso'
func set_active(value:bool)->bool:
 if not is_instance_valid(rag):return false
 if value and rag.state!='animated':return false
 active=value
 for area:Area3D in zones.values():
  area.collision_layer=layer_bits if active else 0
  area.monitorable=active
 return true
func sync_pose()->void:
 if not is_instance_valid(rag):return
 if rag.state!='animated':
  if active:set_active(false)
  return
 rag.skeleton.force_update_all_bone_transforms()
 for part:String in zones:
  var body:PhysicalBone3D=rag.bodies[part]
  zones[part].global_transform=rag.skeleton.global_transform*rag.skeleton.get_bone_global_pose(body.get_bone_id())*body.body_offset
func _physics_process(_dt:float)->void:sync_pose()
func describe_hit(collider:Object)->Dictionary:
 if not active or not is_instance_valid(rag) or rag.state!='animated':return {}
 for part:String in zones:
  if collider==zones[part]:return {'part':legacy_tag(part),'ragdoll_part':part,'is_head':part=='head','controller':rag}
 return {}
