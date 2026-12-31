extends RefCounted
## View-space carbine. Origin under the rear peep, forward along -Z.
const Builder = preload("res://scripts/fps/m4a1/mesh_builder.gd")
const DARK := Color("1d2128")
const BLACK := Color("10131a")
const OXIDE := Color("343942")
const PARK := Color("474e58")
const EDGE := Color("646c75")
const STEEL := Color("92989e")
const BRASS := Color("e7b65c")
const COPPER := Color("ae663e")
const SIGHT := Vector3(0,66,0)
const SEAT := Vector3(0,-9,-110)
const HANDLE := Vector3(0,20,48)
const PORT := Vector3(16,1,-102)
const ANCHORS := {
    "WPN_Grip_R": Vector3(0,-83,-9), "WPN_Support_L": Vector3(0,0,-238),
    "WPN_Magwell": Vector3(0,-59,-110), "WPN_MagazineSeated": SEAT,
    "WPN_MagazineOut": Vector3(0,-103,-110), "WPN_Muzzle": Vector3(0,0,-568),
    "WPN_StockContact": Vector3(0,-23,238), "WPN_SightRear": SIGHT,
    "WPN_SightFront": Vector3(0,66,-418), "WPN_OpticSocket": Vector3(0,29,-48),
    "WPN_EjectionPort": PORT,
}
var mesh := Builder.new()
var body: Node3D
var magazine: Node3D
var bolt: Node3D
var handle: Node3D
var trigger: Node3D
var chamber: Node3D
var top: Node3D
var next: Node3D

static func joint(parent: Node3D, label: String, pos := Vector3.ZERO) -> Node3D:
    var node := Node3D.new()
    parent.add_child(node)
    node.name = label
    node.position = pos * 0.001
    return node

func build(parent: Node3D) -> Node3D:
    body = joint(parent,"WPN_Body")
    for key in ANCHORS:
        joint(body,key,ANCHORS[key])
    _receiver()
    _rail()
    _sights()
    _action()
    _magazine()
    return body

func _receiver() -> void:
    # Hollow on the ejection side, with a sliding carrier and a recessed chamber.
    mesh.box(Vector3(-5,0,-62),Vector3(22,37,188),OXIDE,5)
    mesh.box(Vector3(8,14,-62),Vector3(16,12,187),PARK,2.8)
    mesh.box(Vector3(9,-12,-62),Vector3(14,9,186),OXIDE,1.2)
    for z in [-139, -12]:
        mesh.box(Vector3(9,1,z),Vector3(14,23,40 if z==-139 else 86),OXIDE,2)
    mesh.box(Vector3(5,0,-89),Vector3(3,20,78),BLACK)
    mesh.box(Vector3(0,-25,-57),Vector3(30,24,186),OXIDE,2.2)
    mesh.box(Vector3(0,-42,-110),Vector3(35,42,76),PARK,3)
    mesh.box(Vector3(0,-60,-110),Vector3(38,6,79),OXIDE,1.2)
    mesh.box(Vector3(0,-41,-15),Vector3(30,20,45),OXIDE,3)
    mesh.box(Vector3(0,-47,-56),Vector3(10,4,47),DARK)
    mesh.box(Vector3(0,-11,32),Vector3(35,54,12),OXIDE,5)
    mesh.rod(Vector3(0,0,30),Vector3(0,0,222),15.4,PARK,36)
    for z in [39,45,49,52,55,58,61]:
        mesh.rod(Vector3(0,0,z),Vector3(0,0,z+2),16.4,DARK if z!=45 else STEEL,32)
    mesh.rod(Vector3(0,0,47),Vector3(0,0,50),17.8,OXIDE,32)
    mesh.rod(Vector3(0,0,128),Vector3(0,0,230),21,DARK,32)
    mesh.box(Vector3(0,-31,188),Vector3(34,66,90),DARK,6,Vector3(18,0,0))
    mesh.box(Vector3(0,-33,233),Vector3(38,116,15),BLACK,5)
    # Forward assist, receiver pins, raised markings, catch and folded cover.
    mesh.rod(Vector3(13,0,-30),Vector3(29,-3,27),8,OXIDE)
    mesh.rod(Vector3(28,-3,26),Vector3(31,-3,34),7,DARK)
    mesh.rod(Vector3(31,-3,34),Vector3(31.3,-3,35),5,BLACK)
    mesh.box(Vector3(19,-18,-87),Vector3(3,19,67),EDGE,1)
    mesh.box(Vector3(20.5,-18,-87),Vector3(1.5,15,63),OXIDE)
    mesh.rod(Vector3(19,-9,-125),Vector3(19,-9,-49),2.3,EDGE)
    mesh.box(Vector3(20,1,-47),Vector3(13,24,16),OXIDE,3,Vector3(0,25,0))
    for z in [13,-13,-37,-75,-141]:
        mesh.rod(Vector3(-18,-24,z),Vector3(18,-24,z),3.3 if z==13 or z==-141 else 1.65,EDGE)
    mesh.rod(Vector3(-19,-32,-16),Vector3(18,-32,-16),5.5,STEEL)
    mesh.box(Vector3(-20,-32,-23),Vector3(4,4,19),EDGE,1)
    mesh.box(Vector3(-19,-33,-88),Vector3(4,19,6),EDGE)
    mesh.box(Vector3(-19,-21,-75),Vector3(5,5,24),DARK)
    mesh.box(Vector3(-20,-16,-70),Vector3(5,15,7),EDGE,1)
    for i in 7:
        mesh.box(Vector3(-23,-11-i*1.4,-70),Vector3(1,0.6,6),DARK,0.16)
    for side in [-1,1]:
        for i in 4:
            mesh.box(Vector3(17.58*side,-28-i*2.4,-116),Vector3(0.24,0.64,16-i*2),EDGE,0)
    mesh.finish(body,"ForgedReceiver",0.47,0.39)
    mesh.box(Vector3(0,-90,-10),Vector3(27,95,35),DARK,6,Vector3(-14,0,0))
    for i in 14:
        mesh.box(Vector3(0,-58-i*5,-18+i*1.23),Vector3(27.6,1.8,35.6),OXIDE,0.8,Vector3(-14,0,0))
    mesh.finish(body,"Grip",0.04,0.74)

func _rail() -> void:
    mesh.rod(Vector3(0,0,-524),Vector3(0,0,-148),10,OXIDE)
    mesh.rod(Vector3(0,0,-568),Vector3(0,0,-515),14,DARK,24)
    for i in 6:
        var axis := Basis(Vector3.BACK,i*TAU/6)
        mesh.box(axis*Vector3(0,13.8,-544),Vector3(5,1,29),BLACK,0.4,axis.get_euler()*180/PI)
    mesh.rod(Vector3(0,0,-428),Vector3(0,0,-155),23,OXIDE,12)
    for z in [-423,-407,-168,-157]:
        mesh.rod(Vector3(0,0,z-4),Vector3(0,0,z+4),25,PARK,24)
    for i in 4:
        var theta := i*90.0
        var basis := Basis(Vector3.BACK,deg_to_rad(theta))
        var rot := Vector3(0,0,theta)
        var length := 449 if i==0 else 241
        mesh.box(basis*Vector3(0,22,-409+length*0.5),Vector3(17,7,length),DARK,1,rot)
        for j in (45 if i==0 else 24):
            mesh.box(basis*Vector3(0,26,-405+j*10),Vector3(22,5,6),PARK,1.2,rot)
        for j in 11:
            mesh.box(basis*Vector3(14,17,-391+j*21),Vector3(7,3,15),BLACK,1,rot+Vector3(0,0,-39))
        for z in [-400,-173]:
            mesh.rod(basis*Vector3(0,26,z),basis*Vector3(0,29,z),4,EDGE)
            mesh.box(basis*Vector3(0,29,z),Vector3(1.2,1,6),DARK,0.3,rot)
    mesh.finish(body,"QuadRail",0.54,0.42)

func _sights() -> void:
    for s in [-1,1]:
        mesh.box(Vector3(s*10,33,5),Vector3(4,10,18),DARK,1.0)
        mesh.rod(Vector3(s*10,34,11),Vector3(s*10,34,15),2.5,EDGE)
        mesh.box(Vector3(s*10,34,15),Vector3(3.8,0.6,0.8),BLACK,0.15,Vector3(0,0,39))
    mesh.box(Vector3(0,30,1),Vector3(28,8,33),DARK,1.7)
    mesh.box(Vector3(0,35,1),Vector3(23,12,18),DARK,2.4)
    mesh.rod(Vector3(-14,35,1),Vector3(18,35,1),6.6,OXIDE,24)
    mesh.rod(Vector3(12,35,1),Vector3(19,35,1),9,DARK,32)
    mesh.rod(Vector3(19,35,1),Vector3(19.8,35,1),6.5,OXIDE,24)
    for i in 32:
        var a := TAU*i/32.0
        mesh.rod(Vector3(13,35+9*cos(a),1+9*sin(a)),Vector3(18,35+9*cos(a),1+9*sin(a)),0.44,PARK,6)
    mesh.box(Vector3(0,44,0),Vector3(10,18,9),BLACK,1)
    mesh.rod(Vector3(0,49,0),Vector3(0,59,0),5,DARK)
    for y in [50,55,58]:
        mesh.rod(Vector3(0,y,0),Vector3(0,y+1,0),5.7,OXIDE)
    var aperture := []
    var radii := []
    for i in 57:
        var a := TAU*i/56.0
        aperture.append(SIGHT+Vector3(6.85*cos(a),6.85*sin(a),0))
        radii.append(1.12)
    mesh.sweep(aperture,radii,DARK)
    mesh.box(Vector3(0,36,-418),Vector3(15,28,18),DARK,2.4)
    mesh.box(Vector3(0,48,-418),Vector3(22,9,14),OXIDE,1)
    mesh.rod(Vector3(0,50,-418),Vector3(0,61,-418),2.5,BLACK)
    mesh.rod(Vector3(0,60,-418),Vector3(0,66,-418),1.1,BLACK)
    for s in [-1,1]:
        mesh.sweep([Vector3(6*s,48,-418),Vector3(10*s,58,-418),Vector3(11*s,68,-418),Vector3(15*s,76,-418)],[3,2.3,1.6,1.35],DARK)
    mesh.finish(body,"IronSights",0.36,0.38)

func _action() -> void:
    handle = joint(body,"WPN_ChargeHandle",HANDLE)
    mesh.box(Vector3(0,0,-49),Vector3(13,5,101),PARK,1)
    mesh.box(Vector3(0,0,0),Vector3(50,8,12),DARK,2)
    for s in [-1,1]:
        mesh.box(Vector3(s*25,0,-3),Vector3(15,9,12),DARK,1.6,Vector3(0,18*s,0))
        for j in 5:
            mesh.box(Vector3(s*(20+j*2.6),0,4-j*0.7),Vector3(1.2,8.2,1.8),OXIDE,0.36)
    mesh.rod(Vector3(0,3,0),Vector3(0,5,0),7,OXIDE)
    mesh.finish(handle,"Latch",0.56,0.37)
    bolt = joint(body,"WPN_Bolt",Vector3(11,1,-122))
    mesh.box(Vector3(0,0,36),Vector3(8,16,74),EDGE,2)
    mesh.box(Vector3(4,0,14),Vector3(2,10,18),PARK,0.8)
    mesh.finish(bolt,"Carrier",0.69,0.31)
    trigger = joint(body,"WPN_Trigger",Vector3(0,-36,-46))
    mesh.sweep([Vector3.ZERO,Vector3(0,-7,2),Vector3(0,-13,-3)],[2,2,1.4],DARK)
    mesh.finish(trigger,"Trigger",0.42)
    chamber = _round(body,"Chamber",Vector3(9.8,0,-98))

func _round(parent: Node3D, label: String, p: Vector3) -> Node3D:
    var round_node := joint(parent,label,p)
    mesh.lathe(Vector3.ZERO,[Vector3(3,3,-28),Vector3(3,3,-24),Vector3(4.8,4.8,-20),Vector3(5,5,11),Vector3(4.3,4.3,12),Vector3(5,5,13),Vector3(5,5,14)],BRASS,20)
    mesh.lathe(Vector3.ZERO,[Vector3(0.25,0.25,-40),Vector3(2.1,2.1,-34),Vector3(3,3,-28)],COPPER)
    mesh.rod(Vector3(0,0,14),Vector3(0,0,14.35),2.2,COPPER)
    mesh.finish(round_node,"Cartridge",0.5,0.31)
    return round_node

func _magazine() -> void:
    magazine = joint(body,"WPN_Magazine",SEAT)
    joint(magazine,"WPN_MagazineGrip",Vector3(0,-100,0))
    # Rolled lips, curved stampings and a contrasting follower visible when empty.
    mesh.box(Vector3(0,-48,0),Vector3(21,82,60),PARK,2)
    mesh.box(Vector3(0,-113,-5),Vector3(21,67,60),PARK,2,Vector3(10,0,0))
    mesh.box(Vector3(0,-145,-11),Vector3(24,6,64),DARK,1,Vector3(10,0,0))
    mesh.box(Vector3(0,-8,0),Vector3(17,6,57),BLACK)
    for s in [-1,1]:
        mesh.box(Vector3(10*s,-8,0),Vector3(2.4,17,61),EDGE)
        for z in [-26,-7,11,26]:
            mesh.box(Vector3(s*10.7,-50,z),Vector3(2.6,77,5),EDGE,1.2)
            mesh.box(Vector3(s*10.7,-115,z-5),Vector3(2.6,59,5),EDGE,1.2,Vector3(10,0,0))
        mesh.box(Vector3(11*s,-24,4),Vector3(1,8,12),BLACK)
    mesh.finish(magazine,"Stampings",0.6,0.44)
    top = _round(magazine,"Top",Vector3(-4,0,12))
    next = _round(magazine,"Second",Vector3(4,-4,12))

## Validate the assembled rest pose before the first animation sample. The
## public anchors are kept in metres even though the geometry authoring uses mm.
func validate() -> String:
    var file := FileAccess.open("res://assets/models/weapons/m4a1/interface.json",FileAccess.READ)
    if file==null:
        return "Missing M4A1 interface"
    var spec: Variant = JSON.parse_string(file.get_as_text())
    if not spec is Dictionary or spec.get("interface_version")!="m4a1-view-v1" or spec.get("unit")!="metre":
        return "Invalid M4A1 interface"
    if body.name!="WPN_Body" or not body.transform.is_equal_approx(Transform3D.IDENTITY):
        return "Invalid M4A1 root"
    var required := ANCHORS.keys() + ["WPN_Magazine","WPN_MagazineGrip","WPN_ChargeHandle","WPN_Bolt","WPN_Trigger"]
    for key in required:
        var row: Dictionary = spec.get("anchors",{}).get(key,{})
        var node := body.find_child(key,true,false) as Node3D
        if node==null or row.get("parent","")!=String(node.get_parent().name):
            return "Invalid parent for "+key
        var p: Array = row.get("position",[])
        var q: Array = row.get("rotation_quaternion_xyzw",[])
        if p.size()!=3 or q.size()!=4:
            return "Invalid rest transform for "+key
        var rest := Transform3D(Basis(Quaternion(q[0],q[1],q[2],q[3])),Vector3(p[0],p[1],p[2]))
        if not node.transform.is_equal_approx(rest):
            return "Rest pose mismatch for "+key
    return ""
