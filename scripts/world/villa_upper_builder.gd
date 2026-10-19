extends RefCounted
## Additive measured upper furniture; unchanged baseline shell and imported north bedroom.
const West=preload("res://scripts/world/villa_west_builder.gd")
const Kit=preload("res://scripts/world/villa_furniture_kit.gd")
const Art=preload("res://scripts/world/villa_basement_dressing.gd")
const D=preload("res://scripts/world/level_definition.gd")
const SPEC="res://data/levels/villa_upper_furniture_m1.json"
static func read() -> Dictionary:return JSON.parse_string(FileAccess.get_file_as_string(SPEC))
static func error(s: Dictionary) -> String:
    if s.get("version")!=1 or s.get("stage")!="m1_upper_furniture_1":return "unsupported_upper_spec"
    for path in s.get("base_sha256",{}):
        if s.base_sha256[path]!=FileAccess.get_sha256("res://"+path):return "upper_dependency_changed"
    var seen: Dictionary={}
    for row in s.get("props",[]):
        if seen.has(row.get("id")) or not D._vec(row.get("position"),3) or not D._vec(row.get("size"),3):return "invalid_upper_prop"
        if row.kind not in ["bed","night","wardrobe","desk","tub","vanity","toilet","dresser","sofa","table","media"]:return "unsupported_upper_furniture"
        for edge in row.size:
            if edge<=0:return "nonpositive_upper_furniture"
        seen[row.id]=true
    return "" if seen.size()==20 else "upper_requires20_furniture"
static func create(parent: Node3D) -> Dictionary:
    var spec:=read()
    var problem:=error(spec)
    if not problem.is_empty():return {"ok":false,"error":problem}
    var s: Dictionary=West.create(parent)
    if not s.ok:return s
    var root:=Node3D.new()
    root.name="UpperMeasuredFurniture"
    s.visual.add_child(root)
    var m: Dictionary=s.west_materials.duplicate()
    m.white=Art.mat(Color("d8d8cd"),.23)
    m.steel=Art.mat(Color("9da6a5"))
    m.steel.metallic=.8
    m.steel.roughness=.24
    m.black=Art.mat(Color("141c22"))
    m.mirror=Art.mat(Color("778e96"))
    m.mirror.metallic=.82
    m.mirror.roughness=.18
    m.fabric=_linen(Color("677c80"))
    m.linen=_linen(Color("d8d8cd"))
    m.thread=Art.mat(Color("9aa6a1"),.9)
    for row in spec.props:Kit.build(root,s.nav_region,row,m)
    # Replace finishes only on authored shell, never imported north-bedroom assets.
    for row in s.full_spec.geometry:
        var id: String=row.id
        if not (id.begins_with("W2_") or id.begins_with("Floor_upper_")):continue
        var mesh: MeshInstance3D=s.m1_visual.get_node("m1__"+id)
        # A 3mm visual finish avoids z-fighting with existing 1F wall tops at3.4m.
        # Physical floor remains exactly3.4m; no blueprint or collider changes.
        if id.begins_with("Floor_upper_"):mesh.position.y+=.003
        if id.begins_with("W2_") and id!="W2_UpperNorthEast_0":
            mesh.material_override=m.plaster
            if not "Head" in id:
                var at:=D.vec3(row.center)
                at.y=3.475
                Art.cube(root,"UpperSkirting",at,Vector3(row.size[0]+.006,.15,row.size[2]+.006),m.edge)
        if id in ["Floor_upper_bath","Floor_upper_master_bath"]:
            var tile:=Art.mat(Color("9bada9"))
            mesh.material_override=tile
            _tile(root,row,m.lower)
    var door_ids: Array=[]
    for portal in s.full_spec.portals:
        if portal.kind=="door" and portal.start[1]>3 and portal.id!="m1.gallery_north_bedroom":door_ids.append(portal.id)
    for id in door_ids:
        var door: Door=s.doors[id]
        var frame:=Node3D.new()
        frame.name="UpperFrame_"+String(id).replace(".","_")
        frame.transform=door.transform
        root.add_child(frame)
        for z in [-.127,.127]:
            Art.cube(frame,"Jamb",Vector3(-.055,1.10,z),Vector3(.07,2.2,.035),m.edge)
            Art.cube(frame,"Jamb",Vector3(door._width+.055,1.1,z),Vector3(.07,2.2,.035),m.edge)
            Art.cube(frame,"Lintel",Vector3(door._width*.5,2.24,z),Vector3(door._width+.18,.07,.035),m.edge)
        var portal: Dictionary=s.definition.portals[id]
        var source:=StaticBody3D.new()
        source.name="UpperNavOpenLeaf_"+String(id).replace(".","_")
        source.collision_layer=128
        source.collision_mask=0
        var direction: float=door.push_dir(s.root.to_global(D.vec3(portal.start)))
        var basis:=Basis(Vector3.UP,door.rotation.y+Door.FULL_ANGLE*door._open_sign*direction)
        var actual: CollisionShape3D=door._body.get_child(0)
        source.transform=Transform3D(basis,door.position+basis*actual.position)
        var cs:=CollisionShape3D.new()
        cs.shape=actual.shape.duplicate()
        source.add_child(cs)
        s.nav_region.add_child(source)
    for light in s.lights:
        if not String(light.name).begins_with("M1Fill_upper_"):continue
        light.position.y=6.31
        light.light_color=Color("dce8e6") if "bath" in String(light.name) else Color("efdfc3")
        light.light_energy=1.35
        light.omni_range=5.8
        light.shadow_enabled=true
        light.set_meta("base_shadow",true)
        var at: Vector3=light.position
        at.y=6.46
        Art.cube(root,"UpperCeilingHousing",at,Vector3(.62,.06,.62),m.metal)
        var diffuser:=Art.mat(light.light_color)
        diffuser.emission_enabled=true
        diffuser.emission=light.light_color
        diffuser.emission_energy_multiplier=.4
        Art.cube(root,"UpperCeilingLens",at+Vector3.DOWN*.04,Vector3(.53,.02,.53),diffuser)
    # Surface-mounted detail stays shallow; furniture parts above are the physical obstacles.
    _picture(root,"SecondaryPrint",Vector3(-6.5,5.25,-6.678),0,Vector2(1.2,.65),m)
    _picture(root,"MasterPrint",Vector3(-6.15,5.3,-2.678),0,Vector2(1.5,.7),m)
    _picture(root,"LoungePrint",Vector3(.122,5.15,1.3),PI*.5,Vector2(1.4,.8),m)
    for r in spec.props:
        if r.kind not in ["bed","night","dresser","desk","table"]:continue
        var p: Node3D=root.get_node(r.id)
        if r.kind=="bed":
            var w: float=r.size[0]
            for z in [-.25,.25]:Kit.stitch(p,"QuiltStitch_"+str(z),Vector3(w-.07,.035,float(r.size[2])-.65),true,z,m.thread)
        elif r.kind in ["night","dresser","desk"]:
            var h: float=r.size[1]
            Art.cube(p,"Book",Vector3(0,h+.025,0),Vector3(r.size[0]*.45,.05,r.size[2]*.65),m.fabric)
            Art.cube(p,"Pages",Vector3(0,h+.025,.005),Vector3(r.size[0]*.43,.036,r.size[2]*.64),m.paper)
    _towel(root,"PublicTowel",Vector3(-2.322,4.80,-10.05),-PI*.5,m)
    _towel(root,"MasterTowel",Vector3(-3.878,4.80,4.0),PI*.5,m)
    s["upper_spec"]=spec
    s["upper_visual"]=root
    s["upper_materials"]=m
    s["upper_doors"]=door_ids
    return s
static func _towel(root: Node3D,id: String,at: Vector3,yaw: float,m: Dictionary) -> void:
    var p:=Node3D.new()
    p.name=id
    p.position=at
    p.rotation.y=yaw
    root.add_child(p)
    Art.cube(p,"WallPlate",Vector3.ZERO,Vector3(.56,.06,.018),m.steel)
    Art.cube(p,"Rail",Vector3(0,0,.03),Vector3(.52,.022,.022),m.steel)
    Art.cube(p,"FoldedTowel",Vector3(0,-.18,.034),Vector3(.35,.38,.018),m.fabric)
    for x in [-.14,.14]:Art.cube(p,"TowelHem",Vector3(x,-.18,.045),Vector3(.008,.35,.003),m.paper)
static func _tile(root: Node3D,row: Dictionary,mat: Material) -> void:
    var c:=D.vec3(row.center)
    var size:=D.vec3(row.size)
    for i in int(size.x/.5):
        var x: float=c.x-size.x*.5+.5*(i+1)
        Art.cube(root,"TileGrout",Vector3(x,3.404,c.z),Vector3(.006,.002,size.z-.23),mat)
    for i in int(size.z/.5):
        var z: float=c.z-size.z*.5+.5*(i+1)
        Art.cube(root,"TileGrout",Vector3(c.x,3.404,z),Vector3(size.x-.23,.002,.006),mat)
static func _picture(root: Node3D,id: String,at: Vector3,yaw: float,size: Vector2,m: Dictionary) -> void:
    var p:=Node3D.new()
    p.name=id
    p.position=at
    p.rotation.y=yaw
    root.add_child(p)
    Art.cube(p,"Frame",Vector3.ZERO,Vector3(size.x,size.y,.018),m.edge)
    Art.cube(p,"Mat",Vector3(0,0,.012),Vector3(size.x-.08,size.y-.08,.009),m.paper)
    Art.cube(p,"Horizon",Vector3(0,-size.y*.12,.019),Vector3(size.x-.16,size.y*.25,.004),m.fabric)
    Art.cube(p,"Sky",Vector3(size.x*.16,size.y*.12,.019),Vector3(size.x*.35,size.y*.17,.004),m.lower)
static func bake(root: Node3D) -> Dictionary:return await West.bake(root)

static func _linen(color: Color) -> StandardMaterial3D:
    var material:=Art.mat(color,.88)
    var image:=Image.create(128,128,false,Image.FORMAT_RGB8)
    # Deterministic thread-scale colour variation, no external texture/licence dependency.
    for y in 128:
        for x in 128:
            var warp: float=.985+.015*sin(float(x)*PI*.5)*sin(float(y)*PI*.5)
            var value: float=warp*(.995+.005*sin(float(x+y)*.7))
            image.set_pixel(x,y,Color(value,value,value))
    image.generate_mipmaps()
    material.albedo_texture=ImageTexture.create_from_image(image)
    material.uv1_triplanar=true
    material.uv1_scale=Vector3.ONE*12.0
    return material
