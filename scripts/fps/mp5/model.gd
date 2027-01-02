extends RefCounted
## MP5 view mesh. Geometry is authored in mm, transforms are in metres.
const Builder = preload("res://scripts/fps/m4a1/mesh_builder.gd")
const BLACK := Color("101319")
const GRIP := Color("242931")
const POLY := Color("393e46")
const STEEL := Color("424955")
const GREY := Color("535c68")
const RIM := Color("747b83")
const RED := Color("c03933")
const WHITE := Color("c4c6bd")
const SEAT := Vector3(0,-10,-119)
const HANDLE := Vector3(-10,19,-277)
const BOLT := Vector3(15,0,-92)
const ANCHORS := {
    "WPN_Grip_R": Vector3(0,-82,-10), "WPN_Support_L": Vector3(-5,-13,-223),
    "WPN_SightRear": Vector3(0,49,0), "WPN_SightFront": Vector3(0,49,-315),
    "WPN_Muzzle": Vector3(0,0,-372), "WPN_StockContact": Vector3(0,-30,261),
    "WPN_EjectionPort": Vector3(18,0,-93), "WPN_OpticSocket": Vector3(0,30,-85),
    "WPN_Magwell": Vector3(0,-63,-119), "WPN_MagazineSeated": SEAT,
    "WPN_MagazineOut": Vector3(0,-96,-119), "WPN_Magazine": SEAT,
    "WPN_Bolt": BOLT, "WPN_Trigger": Vector3(0,-36,-49),
    "WPN_ChargeHandle": HANDLE, "WPN_MagazineGrip": Vector3(0,-106,-5)
}
var body: Node3D
var magazine: Node3D
var handle: Node3D
var bolt: Node3D
var trigger: Node3D
var top: Node3D
var next: Node3D
var m := Builder.new()

func build(parent: Node3D) -> Node3D:
    body = Node3D.new()
    body.name = "WPN_Body"
    parent.add_child(body)
    for key in ANCHORS:
        var node := Node3D.new()
        node.name = key
        node.position = ANCHORS[key] * .001
        if key == "WPN_MagazineGrip":
            body.get_node("WPN_Magazine").add_child(node)
        else:
            body.add_child(node)
    magazine = body.get_node("WPN_Magazine")
    handle = body.get_node("WPN_ChargeHandle")
    bolt = body.get_node("WPN_Bolt")
    trigger = body.get_node("WPN_Trigger")
    _shell()
    _furniture()
    _sights()
    _moving_parts()
    _mag()
    return body

func _pin(y: float, z: float, width: float, r: float) -> void:
    m.rod(Vector3(-width,y,z),Vector3(width,y,z),r,BLACK)
    for s in [-1,1]:
        var p := Vector3(width*s,y,z)
        m.rod(p,p+Vector3.RIGHT*s*.9,r*.78,GREY)
        m.rod(p+Vector3.RIGHT*s*.9,p+Vector3.RIGHT*s*1.1,r*.44,GRIP,6)

func _shell() -> void:
    # Rounded stamping split at the port. The moving carrier is visible through it.
    for pair in [[-161,-119],[-67,38]]:
        m.rod(Vector3(0,0,pair[0]),Vector3(0,0,pair[1]),18.5,STEEL,40)
    m.box(Vector3(-4,0,-93),Vector3(28,36,54),STEEL,6)
    m.box(Vector3(10,0,-93),Vector3(2,21,52),BLACK)
    for s in [-1,1]:
        m.box(Vector3(12,s*12,-93),Vector3(8,6,54),STEEL,1.6)
        m.box(Vector3(14*s,-11,-63),Vector3(8,11,197),STEEL,2)
        m.box(Vector3(17*s,-10,-57),Vector3(3,5,173),GRIP,1.2)
        m.rod(Vector3(17*s,-6,-145),Vector3(17*s,-6,29),1.25,GREY)
        m.box(Vector3(16*s,8,-36),Vector3(3,4,29),GREY,1.2)
    m.box(Vector3(0,-23,-61),Vector3(34,24,193),STEEL,2.5)
    m.box(Vector3(0,-42,-119),Vector3(33,43,49),STEEL,2.4)
    m.box(Vector3(0,-62,-119),Vector3(36,5,52),GREY,1.2)
    m.box(Vector3(0,-64,-119),Vector3(29,2,44),BLACK)
    for s in [-1,1]:
        m.box(Vector3(s*16.5,-41,-119),Vector3(2,7,43),GREY,1)
        m.box(Vector3(s*17,-54,-119),Vector3(1.6,3,43),GRIP)
    _pin(-36,-91,19,5.5)
    _pin(-23,24,20,5)
    _pin(-18,-149,20,4)
    # Charging tube and recessed guide, separate from the barrel.
    m.rod(Vector3(0,18,-317),Vector3(0,18,-148),10,STEEL,28)
    m.box(Vector3(-9,19,-231),Vector3(3,6,115),BLACK,1.5)
    m.box(Vector3(-8,23,-181),Vector3(4,12,8),BLACK,1.1)
    m.rod(Vector3(0,0,-371),Vector3(0,0,-297),9.4,GREY,32)
    for z in [-370,-365,-350,-332]:
        m.rod(Vector3(0,0,z),Vector3(0,0,z+3),10.4,STEEL,32)
    for i in 3:
        var axis := Vector3.BACK
        m.box(Vector3(0,11,-345).rotated(axis,TAU*i/3),Vector3(9,6,11),STEEL,1,axis*120*i)
    m.rod(Vector3(0,0,-372),Vector3(0,0,-370),6,BLACK,24)
    m.finish(body,"StampedSteel",.57,.41)

func _furniture() -> void:
    # A tapered fore-end with a rolled lip and an uninterrupted thumb rest.
    m.lathe(Vector3(0,-9,0),[Vector3(16,21,-307),Vector3(20,26,-304),
        Vector3(21,28,-294),Vector3(26,31,-197),Vector3(26,32,-159),
        Vector3(23,28,-151)],POLY,36)
    for s in [-1,1]:
        m.rod(Vector3(s*16,-24,-297),Vector3(s*20,-26,-160),2.4,GRIP)
        m.box(Vector3(s*16,7,-228),Vector3(4,6,133),GRIP,1.8,Vector3(0,s*2,0))
    _pin(-6,-293,23,4)
    m.box(Vector3(0,-34,-27),Vector3(37,29,116),GRIP,5)
    m.lathe(Vector3(0,-40,-21),[Vector3(13,20,-5),Vector3(17,24,12),Vector3(16,21,47),
        Vector3(18,23,79),Vector3(19,26,94),Vector3(17,24,98)],POLY,28,Basis(Vector3.RIGHT,deg_to_rad(74)))
    m.sweep([Vector3(0,-40,-82),Vector3(0,-59,-82),Vector3(0,-68,-75),
        Vector3(0,-69,-40),Vector3(0,-66,-25)],[4,4,4,4,4],GRIP)
    m.box(Vector3(0,-57,-89),Vector3(10,27,6),BLACK,1,Vector3(-10,0,0))
    m.box(Vector3(0,-69,-86),Vector3(17,9,6),STEEL,1.5)
    for s in [-1,1]:
        m.rod(Vector3(17*s,-31,-9),Vector3(22*s,-31,-9),8,BLACK,24)
        m.box(Vector3(22*s,-34,2),Vector3(6,8,28),STEEL,2,Vector3(14,0,0))
        m.box(Vector3(25*s,-30,-12),Vector3(1,2,7),WHITE)
        # Selector pictograms sit proud of the moulding.
        for row in 3:
            var ink := WHITE if row == 0 else RED
            for i in [1,1,4][row]:
                var at := Vector3(18.7*s,-24-8*row,-34-3*i)
                m.box(at,Vector3(.55,5,1.6),ink,.18)
                m.box(at+Vector3.UP*3.3,Vector3(.54,1.1,1),ink,.15)
    # Continuous curved comb, spine seam and grooved pad.
    m.lathe(Vector3(0,-9,0),[Vector3(19,26,27),Vector3(21,28,29),
        Vector3(21,28,41),Vector3(20,27,43)],GRIP,36)
    m.box(Vector3(0,-28,43),Vector3(37,28,28),GRIP,6)
    m.lathe(Vector3(0,-10,0),[Vector3(20,27,42),Vector3(22,29,47),
        Vector3(21,26,85),Vector3(19,21,187),Vector3(21,19,241)],POLY,36)
    m.rod(Vector3(0,19,47),Vector3(0,11,188),.64,GREY)
    m.box(Vector3(0,-43,154),Vector3(35,49,197),POLY,8,Vector3(10,0,0))
    m.box(Vector3(0,-40,250),Vector3(45,111,21),BLACK,6)
    for i in 12:
        m.box(Vector3(0,4-8*i,260),Vector3(36,3,2),GRIP,.9)
    m.finish(body,"Polymer",.07,.58)

func _sights() -> void:
    m.box(Vector3(0,18,-85),Vector3(25,10,135),GRIP,2)
    m.box(Vector3(0,24,-85),Vector3(19,5,137),STEEL,1)
    for i in 16:
        m.box(Vector3(0,28,-145+i*8),Vector3(23,4,5),GREY,.8)
    for z in [-135,-34]:
        for s in [-1,1]:
            m.box(Vector3(s*14,14,z),Vector3(8,17,16),STEEL,1.8,Vector3(0,0,s*14))
        _pin(15,z,20,3.6)
    m.box(Vector3(0,20,0),Vector3(36,13,37),GRIP,2)
    m.rod(Vector3(0,25,0),Vector3(0,35,0),15,STEEL,36)
    m.rod(Vector3(0,34,0),Vector3(0,37,0),14,BLACK,36)
    for i in 32:
        var p := Vector3(14.8,27,0).rotated(Vector3.UP,TAU*i/32)
        m.rod(p,p+Vector3.UP*6,.7,GREY,6)
    # U notch and open hood. Nothing lies across the sight ray.
    for s in [-1,1]:
        m.box(Vector3(s*10,41,1),Vector3(5,15,12),STEEL,1.4,Vector3(0,0,-s*8))
        m.box(Vector3(s*10,39,6),Vector3(3,10,3),GREY,1)
    m.rod(Vector3(0,0,-326),Vector3(0,0,-302),16,GRIP,28)
    m.box(Vector3(0,16,-315),Vector3(17,38,18),STEEL,3)
    _pin(12,-315,13,3.4)
    var ring: Array = []
    var radii: Array = []
    for i in 65:
        var angle := TAU*i/64
        ring.append(ANCHORS.WPN_SightFront+Vector3(cos(angle),sin(angle),0)*21)
        radii.append(2.35)
    m.sweep(ring,radii,GRIP,14)
    m.box(Vector3(0,38,-315),Vector3(3.4,22,4),BLACK,.32)
    m.finish(body,"SightAssembly",.46,.42)

func _moving_parts() -> void:
    m.rod(Vector3.ZERO,Vector3(-31,0,0),4,GREY)
    m.box(Vector3(-24,0,-2),Vector3(25,11,17),GRIP,3)
    for i in 6:
        m.box(Vector3(-34+4*i,5,-2),Vector3(2,2,13),GREY,.65)
    m.finish(handle,"Latch",.24,.48)
    m.box(Vector3.ZERO,Vector3(5,17,51),GREY,2)
    m.box(Vector3(3,0,2),Vector3(2,5,35),STEEL)
    m.finish(bolt,"Carrier",.66,.34)
    m.sweep([Vector3.ZERO,Vector3(0,-10,2),Vector3(0,-17,0),Vector3(0,-23,-6)],[4,3,2.8,2],BLACK)
    m.finish(trigger,"Shoe",.24,.52)

func _mag() -> void:
    # Continuous pressed box with a curved centreline and longitudinal ribs.
    var prev: Array = []
    var ribs := [[],[],[],[]]
    var widths: Array = []
    for i in 21:
        var t := float(i)/20
        var bend := maxf(0,t-.27)
        var pos := Vector3(0,-188*t,-57*bend*bend)
        var cross_section: Array = []
        for v in [Vector2(-10,-18),Vector2(10,-18),Vector2(13,-15),Vector2(13,15),
                Vector2(10,18),Vector2(-10,18),Vector2(-13,15),Vector2(-13,-15)]:
            cross_section.append(pos+Vector3(v.x,0,v.y))
        if i>0:
            for j in 8:
                var k := (j+1)%8
                m.panel(prev[j],prev[k],cross_section[k],cross_section[j],STEEL if j%2==0 else GREY)
        prev = cross_section
        for j in 4:
            ribs[j].append(pos+Vector3(13 if j<2 else -13,0,8 if j%2 else -8))
        widths.append(1.3)
    for path in ribs:
        m.sweep(path,widths,GRIP,8)
    m.box(Vector3(0,-188,-30),Vector3(30,8,41),GRIP,2,Vector3(19,0,0))
    m.box(Vector3(0,-5,0),Vector3(23,4,34),BLACK,1)
    for s in [-1,1]:
        m.box(Vector3(11*s,-2,4),Vector3(3,9,26),GREY,.8)
    m.finish(magazine,"CurvedBox",.52,.4)
    for i in 2:
        var p := Vector3(-4+i*8,1-i*5,0)
        m.rod(p+Vector3.BACK*14,p+Vector3.FORWARD*5,4.8,Color("d4ab60"),20)
        m.lathe(p,[Vector3(1,1,-14),Vector3(4,4,-10),Vector3(4.5,4.5,-5)],Color("ad6241"),20)
        var round_mesh := m.finish(magazine,"Round%d"%i,.62,.3)
        if i==0:
            top = round_mesh
        else:
            next = round_mesh

func validate() -> String:
    var file := FileAccess.open("res://assets/models/weapons/mp5/interface.json",FileAccess.READ)
    if file==null:
        return "Missing MP5 interface"
    var spec: Variant = JSON.parse_string(file.get_as_text())
    if not spec is Dictionary or spec.get("interface_version")!="mp5-view-v1" or spec.get("unit")!="metre":
        return "Invalid MP5 interface"
    if body.name!="WPN_Body" or not body.transform.is_equal_approx(Transform3D.IDENTITY):
        return "Invalid MP5 root"
    for key in ANCHORS:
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
