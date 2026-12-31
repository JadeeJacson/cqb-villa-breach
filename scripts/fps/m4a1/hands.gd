extends RefCounted
## Hand-local poses share topology. The fingers change their curl as the wrist
## travels from the handguard to the magazine, or from the grip to the latch.
const Builder = preload("res://scripts/fps/m4a1/mesh_builder.gd")
const Gun = preload("res://scripts/fps/m4a1/carbine.gd")
const FABRIC := Color("333a42")
const LEATHER := Color("222932")
const RUBBER := Color("161c22")
const PAD := Color("49515a")
const TEAL := Color("24575b")
const SEAM := Color("687378")
const SKIN := Color("854c38")
const LIME := Color("b1bf45")
var hand: MeshInstance3D
var arm: Node3D
var left: bool
var m := Builder.new()
var wrist_a: Vector3
var wrist_b: Vector3

func build(parent: Node3D, is_left: bool) -> void:
    left = is_left
    var label := "Left" if left else "Right"
    wrist_a = _glove(false)
    var base := m
    m = Builder.new()
    wrist_b = _glove(true)
    var shape := []
    shape.resize(Mesh.ARRAY_MAX)
    shape[Mesh.ARRAY_VERTEX] = m.points
    shape[Mesh.ARRAY_NORMAL] = m.normals
    hand = base.finish(parent,label+"Glove",0.02,0.78)
    var geometry := hand.mesh as ArrayMesh
    var material := geometry.surface_get_material(0)
    var arrays := geometry.surface_get_arrays(0)
    geometry.clear_surfaces()
    geometry.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
    geometry.add_blend_shape("HoldMagazine" if left else "HookLatch")
    geometry.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[shape])
    geometry.surface_set_material(0,material)
    arm = Gun.joint(parent,label+"Arm")
    m = Builder.new()
    _sleeve()

func _glove(alternate: bool) -> Vector3:
    var s := -1.0 if left else 1.0
    var support := left and not alternate
    var pull := not left and alternate
    var x := s * (37.0 if support else (33.0 if pull else (25.0 if left else 22.0)))
    var y := 15.0 if pull else (-8.0 if support else 0.0)
    var wrist := Vector3(x+s*9,y-21,54)
    var palm := Vector3(x,y,0)
    m.lathe(palm,[Vector3(6,21,-26),Vector3(13,35,-15),Vector3(17,40,3),
        Vector3(20,37,24),Vector3(17,31,40),Vector3(9,25,55)],FABRIC,24)
    m.sweep([palm+Vector3(0,-7,15),palm+Vector3(s*5,-12,37),wrist],[24,27,25],LEATHER,20)
    # Dorsal knuckle guard, inner palm, welt and a row of stitches.
    m.lathe(palm+Vector3(s*14,0,0),[Vector3(2,22,-16),Vector3(7,31,-7),Vector3(8,31,9),Vector3(4,24,26)],PAD,20)
    for j in 10:
        m.rod(palm+Vector3(s*19,-22+j*4.8,21),palm+Vector3(s*19,-20+j*4.8,21),0.48,SEAM,6)
    for i in 4:
        var h := 28.0-i*18.0 if left else 29.0-i*19.0
        var length: float = [0.95,1.0,0.94,0.81][i]
        var r := 9.7-i*0.34
        var path: Array
        if support:
            var z := -44.0+i*19
            path = [Vector3(-34,-15,z+16),Vector3(-31,-26,z+7),Vector3(-21,-34,z),
                Vector3(-6,-37,z),Vector3(14,-34,z),Vector3(26,-26,z),Vector3(32,-15,z),Vector3(33,-7,z)]
        elif pull:
            var z := -17.0+i*11
            path = [Vector3(46,4,z+18),Vector3(41,16,z+15),Vector3(30,21,z+13),
                Vector3(22,18,z+9),Vector3(18,11,z+6),Vector3(18,2,z+4),Vector3(19,-3,z+3),Vector3(20,-5,z+2)]
        elif not left and i == 0:
            path = [Vector3(24,19,0),Vector3(24,27,-12),Vector3(21,33,-23),Vector3(15,37,-32),
                Vector3(9,38,-38),Vector3(2,38,-39),Vector3(-4,37,-37),Vector3(-6,36,-33)]
        else:
            var z := (-42.0 if left else -30.0)*length
            path = [Vector3(x,h,0),Vector3(23*s,h,z*0.72),Vector3(s*17,h,z),
                Vector3(s*4,h,z-2),Vector3(-s*9,h,z),Vector3(-s*22,h,z+10),Vector3(-s*22,h,z+36),Vector3(-s*20,h,z+40)]
        m.sweep(path,[r,r*1.02,r*0.98,r*0.94,r*0.93,r*0.9,r*0.8,0.1],FABRIC,14)
        m.rod(path[1],path[2],r*1.035,PAD,14)
        m.rod(path[3],path[3].lerp(path[4],0.11),r*0.96,LEATHER,14)
    var thumb: Array
    if support:
        thumb = [Vector3(-40,0,28),Vector3(-39,13,17),Vector3(-34,26,4),Vector3(-22,33,-8),
            Vector3(-7,37,-18),Vector3(6,37,-22),Vector3(16,34,-26),Vector3(19,31,-27)]
    elif pull:
        thumb = [Vector3(40,7,34),Vector3(32,3,30),Vector3(22,-4,26),Vector3(15,-10,20),
            Vector3(10,-12,13),Vector3(8,-12,5),Vector3(9,-12,-2),Vector3(12,-11,-6)]
    else:
        var z := 40 if left else 31
        thumb = [Vector3(x,0,26),Vector3(x,9,z),Vector3(s*13,19,z+4),Vector3(s*4,26,z+5),
            Vector3(-s*7,32,z+2),Vector3(-s*19,36,z-7),Vector3(-s*22,40,z-18),Vector3(-s*22,41,z-25)]
    m.sweep(thumb,[18,17,16,14,12,11,9,0.1],TEAL,18)
    for j in 4:
        var f := j*0.2
        var u: Vector3 = thumb[2].lerp(thumb[3],f)
        m.rod(u,u.lerp(thumb[3],.09),16.3-2*f,FABRIC,16)
    m.rod(thumb[4],thumb[4].lerp(thumb[5],0.15),12.4,LEATHER)
    m.rod(thumb[6],thumb[6].lerp(thumb[7],0.43),9.4,FABRIC)
    return wrist * 0.001

func _sleeve() -> void:
    m.lathe(Vector3.ZERO,[Vector3(22,24,-20),Vector3(30,30,4),Vector3(25,25,29),
        Vector3(28,28,60),Vector3(37,39,93),Vector3(42,45,155),Vector3(41,42,230),Vector3(38,40,300)],SKIN,36)
    m.finish(arm,"Forearm",0.0,0.56)
    var z := Vector3.BACK
    m.rod(-z*21,z*14,31.4,LEATHER,32)
    for at in [-21,12]:
        m.rod(z*at,z*(at+2),30.3,PAD,32)
    m.box(Vector3(0,30,0),Vector3(32,8,23),TEAL,2)
    m.rod(z*213,z*435,49,FABRIC,32)
    for at in [217,222,242,265]:
        m.rod(z*at,z*(at+7),50.5,LEATHER,28)
    m.finish(arm,"Cuff",0,0.82)
    if left:
        m.rod(z*33,z*57,30,RUBBER,32)
        for at in [34,54]:
            m.rod(z*at,z*(at+1),30.4,PAD,32)
        m.box(Vector3(0,29,45),Vector3(22,5,20),Gun.EDGE,1.8)
        m.box(Vector3(0,32,45),Vector3(15,1.2,15),LEATHER)
        m.box(Vector3(0,33,45),Vector3(6,1,3),LIME)
        m.box(Vector3(29,3,45),Vector3(14,39,36),Gun.EDGE,4)
        m.box(Vector3(35,3,45),Vector3(6,34,33),LIME,2.5)
        m.box(Vector3(38,3,45),Vector3(3,29,28),Gun.BLACK,1.4)
        for i in [-1,1]:
            m.box(Vector3(37.2,3+i*16,45),Vector3(3,4,25),RUBBER,0.6)
            m.box(Vector3(39.7,3,45+i*6),Vector3(0.9,12,1.8),Gun.EDGE)
        m.finish(arm,"Watch",0.38,0.36)

func pose(xf: Transform3D, weight: float) -> void:
    hand.transform = xf
    hand.scale = Vector3.ONE * (1.09 if left else 1.07)
    hand.set_blend_shape_value(0,weight)
    var w := hand.transform * wrist_a.lerp(wrist_b,weight)
    var elbow := Vector3(-0.32 if left else 0.29,-0.34,0.075)
    var z := (elbow-w).normalized()
    var up := Vector3.UP.lerp(xf.basis.y,0.36)
    var x := up.cross(z).normalized()
    if x.length_squared()<0.5:
        x = Vector3.RIGHT
    arm.transform = Transform3D(Basis(x,z.cross(x),z),w)
