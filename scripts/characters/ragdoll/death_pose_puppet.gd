extends Node3D
## Visual-only playback. Does not create ragdoll, Area, collision, AI, SoundBus or navigation.
const Rag=preload('res://scripts/characters/ragdoll/character_ragdoll.gd')
const Track=preload('res://scripts/characters/ragdoll/death_pose_track.gd')
var visual:Node3D
var weapon:MeshInstance3D
var pool:MeshInstance3D
func configure(actor:Node3D)->String:
 if is_instance_valid(visual):return 'already_configured'
 if not is_instance_valid(actor) or not actor.get('skeleton') is Skeleton3D:return 'skeleton_missing'
 # Refuse live / physics-bearing actors rather than mutating gameplay ownership.
 if _has_simulation(actor):return 'not_visual_only'
 visual=actor
 if visual.get('animation_player') is AnimationPlayer:
  visual.animation_player.stop(true);visual.animation_player.active=false
 for source in visual.get('weapon_meshes'):source.visible=false
 weapon=MeshInstance3D.new();weapon.name='ReplayWeapon';add_child(weapon)
 pool=MeshInstance3D.new();pool.name='ReplayBlood';pool.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 var mat:=StandardMaterial3D.new();mat.albedo_color=Color(.20,.016,.023,.88);mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;mat.cull_mode=BaseMaterial3D.CULL_DISABLED
 pool.material_override=mat;add_child(pool);weapon.visible=false;pool.visible=false;return ''
func _has_simulation(node:Node)->bool:
 if node is CollisionObject3D or node is PhysicalBoneSimulator3D or node is NavigationAgent3D or node is SkeletonModifier3D:return true
 for child in node.get_children():
  if _has_simulation(child):return true
 return false
func apply(state:Dictionary,offset:Vector3=Vector3.ZERO)->String:
 if not is_instance_valid(visual):return 'not_configured'
 if not offset.is_finite() or not Track.valid_frame(state):return 'invalid_frame'
 var failure:String=Rag.apply_pose(visual.skeleton,state.pose)
 if not failure.is_empty():return failure
 visual.global_transform=state.root;visual.global_position+=offset
 for prefix in ['weapon','pool']:
  var node:MeshInstance3D=weapon if prefix=='weapon' else pool
  node.visible=state.get(prefix+'_visible',false)
  if node.visible:
   node.mesh=state[prefix+'_mesh'];node.global_transform=state[prefix+'_transform'];node.global_position+=offset
 return ''
