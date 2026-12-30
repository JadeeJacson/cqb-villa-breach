extends RefCounted
## Outdoor timber/metal bench and modular planted vessel; leaves are soft visual foliage, NOT cover.
const Kit=preload("res://scripts/world/villa_furniture_kit.gd")
const Rosette=preload("res://scripts/world/materials/rooted_rosette.gd")
static func build(parent: Node3D,nav: Node3D,row: Dictionary,m: Dictionary) -> Node3D:
    if row.kind=="table":return Kit.build(parent,nav,row,m)
    var p:=Node3D.new()
    p.name=row.id
    p.position=Vector3(row.position[0],row.position[1],row.position[2])
    p.rotation.y=deg_to_rad(row.yaw)
    parent.add_child(p)
    var body:=StaticBody3D.new()
    body.name=row.id+"_Collision"
    body.transform=p.transform
    body.collision_layer=1
    body.collision_mask=0
    body.set_meta("source_id",row.id)
    body.set_meta("surf","wood")
    body.set_meta("pen_mat","wood")
    nav.add_child(body)
    var w: float=row.size[0]
    var h: float=row.size[1]
    var d: float=row.size[2]
    if row.kind=="bench":
        for x in [-w*.5+.12,w*.5-.12]:
            for z in [-d*.5+.07,d*.5-.07]:Kit.part(p,body,"Foot",Vector3(x,.22,z),Vector3(.05,.44,.05),m.metal)
            Kit.part(p,body,"BackPost",Vector3(x,h*.5,-d*.5+.04),Vector3(.04,h,.04),m.metal)
        for i in 4:Kit.part(p,body,"SeatSlat",Vector3(0,.44,-d*.5+.075+i*(d-.15)/3),Vector3(w,.045,.10),m.wood)
        for i in 3:Kit.part(p,body,"BackSlat",Vector3(0,.57+i*.095,-d*.5+.035),Vector3(w,.07,.035),m.wood)
    else:
        var box_h: float=h*.60
        for x in [-w*.5+.025,w*.5-.025]:Kit.part(p,body,"VesselSide",Vector3(x,box_h*.5,0),Vector3(.05,box_h,d),m.wood)
        for z in [-d*.5+.025,d*.5-.025]:Kit.part(p,body,"VesselEnd",Vector3(0,box_h*.5,z),Vector3(w,box_h,.05),m.wood)
        Kit.part(p,body,"VesselBottom",Vector3(0,.035,0),Vector3(w,.07,d),m.wood)
        Kit.part(p,body,"Soil",Vector3(0,box_h-.055,0),Vector3(w-.07,.06,d-.07),m.soil)
        for y in [box_h*.25,box_h*.75]:
            Kit.part(p,body,"MetalBand",Vector3(0,y,d*.5-.008),Vector3(w-.04,.025,.016),m.metal)
            Kit.part(p,body,"MetalBand",Vector3(0,y,-d*.5+.008),Vector3(w-.04,.025,.016),m.metal)
        if OS.get_environment("CQB_VILLA_ROOTED_ROSETTES")!="0":
            # The existing Soil visible box has its top at box_h-.025.
            var plant:=Rosette.create(Vector3(w,h,d),box_h-.025,m.leaf.albedo_color,m.leaf_light.albedo_color,String(row.id).hash())
            p.add_child(plant)
        else:
            for i in 12:
                var angle: float=i*TAU/12.0
                var leaf:=MeshInstance3D.new()
                leaf.name="SoftLeaf_%02d" % i
                var mesh:=SphereMesh.new()
                mesh.radius=1.0
                mesh.height=2.0
                mesh.radial_segments=8
                mesh.rings=4
                leaf.mesh=mesh
                leaf.scale=Vector3(w*.065,(h-box_h)*.49,d*.11)
                leaf.position=Vector3(cos(angle)*w*.19,box_h+(h-box_h)*.40,sin(angle)*d*.17)
                leaf.rotation=Vector3(sin(angle)*.6,angle,cos(angle)*.6)
                leaf.material_override=m.leaf if i%3 else m.leaf_light
                leaf.set_meta("soft_foliage_no_cover",true)
                p.add_child(leaf)
    return p
