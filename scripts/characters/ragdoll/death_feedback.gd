extends Node3D
## Bounded, opt-in presentation feedback; no impulses, damage, camera shake or audio asset ownership.
## Consumers may connect contact_event to their sound/effect mixer. GIFs have no audio.
signal contact_event(event:Dictionary)
const Contacts=preload('res://scripts/characters/ragdoll/death_contacts.gd')
var rag:Node
var weapon:RigidBody3D
var age:=0.0
var events:Array=[]
var cooldown:Dictionary={}
var previous:Dictionary={}
var effects:Array=[]
func observe(part:String,speed:float,at:Vector3)->bool:
 if not is_finite(speed) or speed<.8 or not at.is_finite() or events.size()>=12 or age<float(cooldown.get(part,-1)):return false
 cooldown[part]=age+.35
 var event:={'part':part,'speed':minf(speed,12.0),'position':at,'time':age}
 events.append(event);contact_event.emit(event.duplicate());puff(at,Color(.47,.43,.37,.45),.07,.42,.42);return true
func puff(at:Vector3,color:Color,start:float,finish:float,life:float)->void:
 if effects.size()>=16:return
 var mesh:=MeshInstance3D.new();var shape:=SphereMesh.new();shape.radius=.5;shape.height=1;mesh.mesh=shape
 var mat:=StandardMaterial3D.new();mat.albedo_color=color;mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;mat.no_depth_test=false
 mesh.material_override=mat;mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(mesh);mesh.global_position=at;mesh.scale=Vector3.ONE*start
 effects.append({'mesh':mesh,'color':color,'from':start,'to':finish,'life':life,'age':0.0})
func blast(at:Vector3)->void:
 if not at.is_finite():return
 puff(at,Color(1,.55,.10,.90),.2,1.35,.18)
 puff(at+Vector3.UP*.15,Color(.35,.32,.28,.36),.3,2.0,.95)
func _physics_process(dt:float)->void:
 if not is_finite(dt) or dt<=0:return
 age+=dt
 for i in range(effects.size()-1,-1,-1):
  var e:Dictionary=effects[i];e.age+=dt
  if e.age>=e.life:e.mesh.queue_free();effects.remove_at(i);continue
  var t:float=e.age/e.life;e.mesh.scale=Vector3.ONE*lerpf(e.from,e.to,t);e.mesh.material_override.albedo_color=Color(e.color,e.color.a*(1-t))
 if is_instance_valid(rag) and rag.state=='simulating':
  for part in ['pelvis','chest','head','shin_L','shin_R','forearm_L','forearm_R']:
   var body:PhysicalBone3D=rag.bodies[part];var points:=Contacts.extent_points(body)
   if points.is_empty():continue
   var bottom:Vector3=points[0]
   for point in points:
    if point.y<bottom.y:bottom=point
   detect(part,bottom,body.linear_velocity.length())
 if is_instance_valid(weapon) and not weapon.freeze:detect('weapon',weapon.global_position,weapon.linear_velocity.length())
func detect(part:String,at:Vector3,speed:float)->void:
 var hit:=get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*.055,at-Vector3.UP*.08,1))
 var touching:=not hit.is_empty()
 if touching and not previous.get(part,false):observe(part,speed,hit.position+Vector3.UP*.01)
 previous[part]=touching
