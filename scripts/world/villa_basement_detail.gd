extends RefCounted
## Stage2: world-mounted joinery, modest surface texture and room identity.
const Art=preload("res://scripts/world/villa_basement_dressing.gd")
const G=preload("res://scripts/world/villa_basement_geometry.gd")
static func surface(base: Color, kind: String) -> ImageTexture:
    var image:=Image.create(128,128,false,Image.FORMAT_RGB8)
    var noise:=FastNoiseLite.new()
    noise.seed=160026
    noise.frequency=.13
    for y in 128:
        for x in 128:
            var n:=noise.get_noise_2d(x,y)
            var factor:=1.0+n*.12
            if kind=="wood":factor=1.0+sin(x*.58+n*1.5)*.10+n*.06
            elif kind=="fabric":factor=1.0+(.035 if (x+y)%2==0 else -.035)+n*.05
            elif kind=="tile":factor=1.0+n*.06
            image.set_pixel(x,y,Color(base.r*factor,base.g*factor,base.b*factor))
    image.generate_mipmaps()
    return ImageTexture.create_from_image(image)
static func apply(sample: Dictionary, mats: Dictionary) -> void:
    # Material references are shared by the already-built room/furniture meshes.
    for id in ["plaster","lower","tile","wood","edge","fabric"]:
        var m: StandardMaterial3D=mats[id]
        if m.albedo_texture==null:
            m.albedo_texture=surface(Color.WHITE,"wood" if id in ["wood","edge"] else ("fabric" if id=="fabric" else id))
            m.uv1_scale=Vector3(3,3,1) if id in ["plaster","lower"] else Vector3.ONE
    var root:=Node3D.new()
    root.name="B1VisibleStage2"
    sample.b1_visual.add_child(root)
    for row in sample.b1_spec.doors:
        var frame:=Node3D.new()
        frame.name="Frame_"+String(row.portal).replace(".","_")
        frame.position=G.Definition.vec3(row.hinge)
        frame.rotation.y=deg_to_rad(row.yaw_degrees)
        frame.set_meta("aperture_width",float(row.width))
        root.add_child(frame)
        for z in [-.126,.126]:
            Art.cube(frame,"LeftJamb",Vector3(-.055,1.10,z),Vector3(.07,2.20,.035),mats.wood)
            Art.cube(frame,"RightJamb",Vector3(row.width+.055,1.10,z),Vector3(.07,2.20,.035),mats.wood)
            Art.cube(frame,"HeadTrim",Vector3(row.width*.5,2.225,z),Vector3(row.width+.18,.07,.035),mats.edge)
    # Surface-mounted objects: backs stay within existing solid wall faces.
    panel(root,mats,"LoungeBoard",Vector3(-6.0,-1.57,-2.125),PI,Vector2(1.55,.68),"B1  /  READING ROOM")
    panel(root,mats,"UtilityBoard",Vector3(-5.35,-1.50,-13.875),0,Vector2(.80,.55),"SERVICE  /  04")
    panel(root,mats,"StoreBoard",Vector3(-8.872,-1.52,-10),PI*.5,Vector2(.70,.48),"STORAGE  /  03")
    panel(root,mats,"ArrivalBoard",Vector3(-8.872,-1.55,-8.4),PI*.5,Vector2(.65,.35),"B1  /  WEST")
    panel(root,mats,"HallBoard",Vector3(-.128,-1.6,-10),-PI*.5,Vector2(.70,.35),"RECORDS  >")
    # Wall switch plates at full wall portions, not doorway apertures.
    for at in [Vector3(-3.128,-1.95,-4.65),Vector3(-4.372,-1.95,-11.45),Vector3(-8.872,-1.95,-12.1)]:
        Art.cube(root,"SwitchPlate",at,Vector3(.018,.13,.085),mats.white)
        Art.cube(root,"SwitchRocker",at+Vector3.RIGHT*.011,Vector3(.008,.055,.035),mats.metal)
    sample["b1_detail"]={"stage":2,"frames":8,"world_mounted_panels":5,"new_colliders":0,"new_world_lights":0}
static func panel(root: Node3D,mats: Dictionary,id: String,at: Vector3,yaw: float,size: Vector2,label: String) -> void:
    var node:=Node3D.new()
    node.name=id
    node.position=at
    node.rotation.y=yaw
    root.add_child(node)
    Art.cube(node,"Frame",Vector3.ZERO,Vector3(size.x,size.y,.025),mats.edge)
    Art.cube(node,"Inset",Vector3(0,0,.014),Vector3(size.x-.06,size.y-.06,.009),mats.lower)
    Art.text(node,label,Vector3(0,0,.021),0,.0011)
