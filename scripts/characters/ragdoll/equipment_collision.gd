extends RefCounted
## Rounded front carrier / magazine pouches, attached to the EXISTING chest body.
## Calibrated to V2 equipment rest bounds, no new rigid body / mass / skeleton writer.
const PREFIX:='EquipmentVolume_'
static func attach(body:PhysicalBone3D,frame:Transform3D,rest:Transform3D)->void:
 for i in 3:
  var c:=CollisionShape3D.new();c.name=PREFIX+'front_'+str(i)
  var cap:=CapsuleShape3D.new();cap.radius=.075;cap.height=.34;cap.margin=.005;c.shape=cap
  var offset:=Vector3((i-1)*.085,-.01,-.0864)
  c.transform=frame.affine_inverse()*Transform3D(Basis.IDENTITY,rest.origin+offset)
  body.add_child(c)
static func shapes(body:PhysicalBone3D,equipment_only:bool=false)->Array:
 var out:Array=[]
 for child in body.get_children():
  if child is CollisionShape3D and not child.disabled and child.shape is CapsuleShape3D and (not equipment_only or String(child.name).begins_with(PREFIX)):out.append(child)
 return out
static func set_enabled(body:PhysicalBone3D,enabled:bool)->void:
 for child in body.get_children():
  if child is CollisionShape3D and String(child.name).begins_with(PREFIX):child.disabled=not enabled

static func sleeve_padding(part:String)->float:
 if part.begins_with('upperarm_'):return .020
 if part.begins_with('forearm_'):return .015
 if part.begins_with('hand_'):return .010
 return 0.0
static func set_sleeve_enabled(rag:Node,enabled:bool)->void:
 for entry in rag.profile.segments:
  if sleeve_padding(entry.part)<=0:continue
  var c:CollisionShape3D=rag.bodies[entry.part].get_child(0)
  c.shape.radius=float(entry.radius)+(sleeve_padding(entry.part) if enabled else 0.0)
  if String(entry.part).begins_with('upperarm_'):
   c.shape.height=float(c.get_meta('sleeve_base_height'))+(.04 if enabled else 0.0)
   c.position.y=-.02 if enabled else 0.0
