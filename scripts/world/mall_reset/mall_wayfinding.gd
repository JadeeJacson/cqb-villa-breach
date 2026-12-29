extends RefCounted
## Visual geometry only. Door lintels own the sign location and orientation.
const FLOORS := ["B1","1F","2F","3F"]
const EXIT_RADIUS := 2.2

static func floor_for(y: float) -> int:
    return 0 if y < -1.8 else (1 if y < 2.1 else (2 if y < 6.3 else 3))

static func install(world: Node3D, geometry: Dictionary, dressing, exit: Vector3) -> int:
    var count := 0
    for wall: Dictionary in geometry.walls:
        if wall.part != "lintel": continue
        var key := String(wall.portal)
        var west := key.ends_with(".service_w.core_w")
        var east := key.ends_with(".service_e.core_e")
        var office := key == "3f.p.security.service_nw"
        if not (west or east or office): continue
        var lo := Vector3(wall.min[0],wall.min[1],wall.min[2])
        var hi := Vector3(wall.max[0],wall.max[1],wall.max[2])
        if hi.x-lo.x < 1.12 or hi.y-lo.y < .4: continue
        var at := Vector3((lo.x+hi.x)*.5,lo.y+.23,hi.z)
        var board: MeshInstance3D = dressing.box(world,Vector3(1.1,.34,.036),at+Vector3.BACK*.018,"metal_dark",false)
        board.name = "Directory_" + key.replace(".","_")
        board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        var strip: MeshInstance3D = dressing.box(board,Vector3(.065,.34,.003),Vector3(-.50,0,.0195),"identity_"+wall.floor,false)
        strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        var line := "管理办公室" if office else ("西梯  W" if west else "东梯  E")
        var label: Label3D = dressing.sign_at(board,String(wall.floor).to_upper()+"   "+line,Vector3(.035,0,.022))
        label.font_size = 38
        label.outline_size = 2
        label.pixel_size = .0026
        label.modulate = Color("fcf1cb")
        label.double_sided = false
        label.shaded = false
        count += 1
    # Painted segmented ring on the outdoor slab. No collision, lights or floating text.
    var mesh := ImmediateMesh.new()
    var paint := StandardMaterial3D.new()
    paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    paint.cull_mode = BaseMaterial3D.CULL_DISABLED
    paint.albedo_color = Color("73cbb7")
    mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES,paint)
    for i in 32:
        var a := Vector3.RIGHT.rotated(Vector3.UP,TAU*i/32.0)
        var b := Vector3.RIGHT.rotated(Vector3.UP,TAU*(i+.82)/32.0)
        var inside := EXIT_RADIUS-.11
        for point in [a*inside,a*EXIT_RADIUS,b*EXIT_RADIUS,a*inside,b*EXIT_RADIUS,b*inside]:
            mesh.surface_add_vertex(point)
    mesh.surface_end()
    var ring := MeshInstance3D.new()
    ring.name = "ExtractionPaint"
    ring.mesh = mesh
    ring.position = exit+Vector3.UP*.012
    ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    world.add_child(ring)
    return count

static func instruction(taken: Dictionary, remaining: int, surrendering: int, at: Vector3, exit: Vector3) -> String:
    var office := not taken.has("mall.a.office")
    var book := not taken.has("mall.a.evidence")
    if office and book: return "先取任一证物   /   3F 西北管理室   ·   B1 西侧仓储"
    if office: return "账本已收集   /   前往 3F 西北管理室取记录"
    if book: return "记录已收集   /   前往 B1 西侧仓储取账本"
    if remaining > 0:
        if remaining == surrendering: return "证物齐全   /   还有 %d 人已投降，靠近后上铐" % surrendering
        return "证物齐全   /   控制剩余嫌犯，投降者须上铐"
    if floor_for(at.y)!=1: return "区域已控制   /   经疏散梯返回 1F 南门外"
    return "可撤离   /   南门外东侧绿圈   ·   直线 %d m" % ceili(at.distance_to(exit))
