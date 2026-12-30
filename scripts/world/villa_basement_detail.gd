extends RefCounted
## Stage2: world-mounted joinery, modest surface texture and room identity.
const ClockFinish:=preload("res://scripts/props/archive_clock_finish.gd")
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
            var factor:=1.0+n*.025
            if kind=="wood":factor=1.0+sin(x*.58+n*1.5)*.045+n*.02
            elif kind=="fabric":factor=1.0+(.025 if (x+y)%2==0 else -.025)+n*.02
            elif kind=="tile":factor=1.0+n*.025
            image.set_pixel(x,y,Color(base.r*factor,base.g*factor,base.b*factor))
    image.generate_mipmaps()
    return ImageTexture.create_from_image(image)
static func apply(sample: Dictionary, mats: Dictionary) -> void:
    # Material references are shared by the already-built room/furniture meshes.
    for id in ["plaster","lower","tile","wood","edge","fabric"]:
        var m: StandardMaterial3D=mats[id]
        if m.albedo_texture==null:
            m.albedo_texture=surface(Color.WHITE,"wood" if id in ["wood","edge"] else ("fabric" if id=="fabric" else id))
            if id in ["plaster","lower","tile"]:
                m.uv1_triplanar=true
                m.uv1_world_triplanar=true
                m.uv1_scale=Vector3(2,2,2)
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
    panel(root,mats,"LoungeBoard",Vector3(-6.0,-1.57,-2.125),PI,Vector2(1.55,.68),"")
    panel(root,mats,"UtilityBoard",Vector3(-5.35,-1.50,-13.875),0,Vector2(.80,.55),"SERVICE  /  04")
    panel(root,mats,"StoreBoard",Vector3(-8.872,-1.52,-10),PI*.5,Vector2(.70,.48),"STORAGE  /  03")
    panel(root,mats,"ArrivalBoard",Vector3(-8.872,-1.55,-8.4),PI*.5,Vector2(.65,.35),"B1  /  WEST")
    panel(root,mats,"HallBoard",Vector3(-.128,-1.6,-10),-PI*.5,Vector2(.70,.35),"RECORDS  >")
    # Wall switch plates at full wall portions, not doorway apertures.
    for at in [Vector3(-3.128,-1.95,-4.65),Vector3(-4.372,-1.95,-11.45),Vector3(-8.872,-1.95,-12.1)]:
        Art.cube(root,"SwitchPlate",at,Vector3(.018,.13,.085),mats.white)
        Art.cube(root,"SwitchRocker",at+Vector3.RIGHT*(-.011 if at.x>-3.2 else .011),Vector3(.008,.055,.035),mats.metal)
    # Flush utility pipe brackets and a valve; no freestanding navigation obstacle.
    for x in [-8.35,-7.35,-6.35,-5.35]:
        Art.cube(root,"PipeBracket",Vector3(x,-1.07,-13.89),Vector3(.065,.15,.09),mats.metal)
    var valve:=Art.cyl(root,"ServiceValve",Vector3(-7.45,-1.07,-13.84),.095,.035,mats.amber)
    valve.rotation.x=PI*.5
    Art.cube(root,"ValveSpoke",Vector3(-7.45,-1.07,-13.81),Vector3(.14,.025,.022),mats.metal)
    # Archive wall clock sits on existing north wall, clear of cabinet/door.
    var clock:=Art.cyl(root,"ClockRim",Vector3(-3.95,-1.17,-13.865),.19,.035,mats.metal)
    clock.rotation.x=PI*.5
    (clock.mesh as CylinderMesh).radial_segments=36;(clock.mesh as CylinderMesh).rings=0
    var face:=Art.cyl(root,"ClockFace",Vector3(-3.95,-1.17,-13.842),.168,.01,mats.paper)
    face.rotation.x=PI*.5
    (face.mesh as CylinderMesh).radial_segments=36;(face.mesh as CylinderMesh).rings=0
    # The printed disk stays inside the original face, on its front (+Z).
    # Retain the exact existing case, mount, and room palette beneath it.
    var movement_mount:=Node3D.new()
    movement_mount.name="ArchiveClockMovement";root.add_child(movement_mount)
    ClockFinish.build(movement_mount,Vector3(-3.95,-1.17,-13.8358),.1665)
    # Small notice sheets inset on the framed board, not unexplained giant signage.
    for x in [-.40,.05,.45]:
        var board: Node3D=root.get_node("LoungeBoard")
        Art.cube(board,"NoticeSheet",Vector3(x,-.035,.023),Vector3(.29,.39,.004),mats.paper)
        for line in 4:
            Art.cube(board,"NoticeRule",Vector3(x,-.12+line*.055,.026),Vector3(.20,.008,.002),mats.lower)
    # Flush drain on existing outdoor platform, at the same supported floor plane.
    var grate:=Art.cube(root,"LightwellDrain",Vector3(-9.95,-3.197,-13.63),Vector3(.52,.004,.24),mats.steel)
    grate.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    for slot in 7:
        var slot_mesh:=Art.cube(root,"DrainSlot",Vector3(-10.16+slot*.07,-3.194,-13.63),Vector3(.027,.001,.19),mats.black)
        slot_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    panel(root,mats,"EntryPlate",Vector3(-9.126,-1.50,-12.10),-PI*.5,Vector2(.40,.24),"B1 / SERVICE")
    sample["b1_detail"]={"stage":2,"frames":8,"world_mounted_panels":6,"new_colliders":0,"new_world_lights":0}
static func panel(root: Node3D,mats: Dictionary,id: String,at: Vector3,yaw: float,size: Vector2,label: String) -> void:
    var node:=Node3D.new()
    node.name=id
    node.position=at
    node.rotation.y=yaw
    root.add_child(node)
    Art.cube(node,"Frame",Vector3.ZERO,Vector3(size.x,size.y,.025),mats.edge)
    Art.cube(node,"Inset",Vector3(0,0,.014),Vector3(size.x-.06,size.y-.06,.009),mats.lower)
    if not label.is_empty():Art.text(node,label,Vector3(0,0,.021),0,.0011)
