extends RefCounted
## Additive west 1F furnished preview, composed with unchanged B1 and full M1.
## All furniture is built with physical solid envelopes BEFORE navigation bake.
const Basement=preload("res://scripts/world/villa_basement_builder.gd")
const Art=preload("res://scripts/world/villa_basement_dressing.gd")
const D=preload("res://scripts/world/level_definition.gd")
const SPEC="res://data/levels/villa_west_furniture_m1.json"
static func read() -> Dictionary:
    return JSON.parse_string(FileAccess.get_file_as_string(SPEC))
static func error(spec: Dictionary) -> String:
    if spec.get("version")!=1 or spec.get("stage")!="m1_west_visible_1":return "unsupported_west_spec"
    for path in ["data/levels/villa_full_m1.json","data/levels/villa_basement_m1.json"]:
        if spec.get("base_sha256",{}).get(path)!=FileAccess.get_sha256("res://"+path):return "west_base_changed_regenerate"
    var seen: Dictionary={}
    for row in spec.get("props",[]):
        if seen.has(row.get("id")) or not D._vec(row.get("center"),3) or not D._vec(row.get("size"),3):return "invalid_west_prop"
        for edge in row.size:
            if edge<=0:return "nonpositive_west_prop"
        if row.get("room") not in spec.scope:return "west_prop_outside_scope"
        seen[row.id]=true
    if seen.size()!=9:return "west_requires_nine_furniture_envelopes"
    return ""
static func create(parent: Node3D) -> Dictionary:
    var spec:=read()
    var problem:=error(spec)
    if not problem.is_empty():return {"ok":false,"error":problem}
    var sample: Dictionary=Basement.create(parent)
    if not sample.ok:return sample
    var root:=Node3D.new()
    root.name="WestFurnishedStage1"
    sample.visual.add_child(root)
    var mats: Dictionary=sample.b1_art_materials.duplicate()
    mats.fabric=Art.mat(Color("4e6469"))
    mats.paper=Art.mat(Color("d8cdb4"))
    var imported: StandardMaterial3D=sample.materials.shared.VL_Walnut.duplicate()
    imported.uv1_triplanar=true
    imported.uv1_world_triplanar=true
    imported.uv1_scale=Vector3.ONE*.8
    imported.albedo_color=Color("b4a08b")
    mats.edge=imported
    mats.wood=imported
    for row in spec.props:
        Basement.Geometry.box(sample.nav_region,root,row,sample.materials.shared)
        var prop:=Art.dress_prop(root,row,mats) if row.kind in ["desk","chair","shelf"] else _prop(root,row,mats)
        prop.set_meta("envelope_size",D.vec3(row.size))
        var coarse: Node3D=root.get_node("b1__"+row.id)
        coarse.visible=false
    # Only authored west shell surfaces; do not recolor existing imported wings.
    for row in sample.full_spec.geometry:
        if String(row.id).begins_with("W1_") and row.center[0]>=-8 and row.center[2]<=-3:
            var mesh: MeshInstance3D=sample.m1_visual.get_node("m1__"+row.id)
            mesh.material_override=mats.plaster
            if not "Head" in String(row.id):
                var at:=D.vec3(row.center)
                var size:=D.vec3(row.size)
                at.y=.085
                Art.cube(root,"WestSkirting",at,Vector3(size.x+.004,.17,size.z+.004),mats.edge)
    # Adapt existing three fill sources, not a new unbudgeted light set.
    for light in sample.lights:
        if String(light.name) not in ["M1Fill_west_hall","M1Fill_west_study","M1Fill_west_storage"]:continue
        light.position.y=3.05
        if String(light.name)=="M1Fill_west_study":light.position.z=-9.8
        light.light_color=Color("efdfc0") if "storage" not in String(light.name) else Color("dce4e4")
        light.light_energy=1.2
        light.omni_range=5.0
        light.shadow_enabled=true
        light.set_meta("base_shadow",true)
        var at: Vector3=light.position
        at.y=3.155
        Art.cube(root,"WestCeilingHousing",at,Vector3(.7,.07,.32),mats.metal)
        var diffuser:=Art.mat(Color("efe5cb"))
        diffuser.emission_enabled=true
        diffuser.emission=light.light_color
        diffuser.emission_energy_multiplier=.45
        Art.cube(root,"WestCeilingLens",at+Vector3.DOWN*.044,Vector3(.61,.018,.24),diffuser)
    # Visual trim outside actual door apertures, source dimensions unchanged.
    for id in spec.door_portals:
        var door: Door=sample.doors[id]
        var frame:=Node3D.new()
        frame.name="Frame_"+String(id).replace(".","_")
        frame.transform=door.transform
        root.add_child(frame)
        for z in [-.127,.127]:
            Art.cube(frame,"Jamb",Vector3(-.055,1.10,z),Vector3(.07,2.2,.035),mats.edge)
            Art.cube(frame,"Jamb",Vector3(door._width+.055,1.1,z),Vector3(.07,2.2,.035),mats.edge)
            Art.cube(frame,"Lintel",Vector3(door._width*.5,2.24,z),Vector3(door._width+.18,.07,.035),mats.edge)
        # Canonical default start-side full-open leaf, not dynamic replanning.
        var portal: Dictionary=sample.definition.portals[id]
        var source:=StaticBody3D.new()
        source.name="WestNavOpenLeaf_"+String(id).replace(".","_")
        source.collision_layer=128
        source.collision_mask=0
        var open_sign: float=door._open_sign
        # Same production swing_open side rule as the actual route setup.
        var direction: float=door.push_dir(sample.root.to_global(D.vec3(portal.start)))
        var basis:=Basis(Vector3.UP,door.rotation.y+Door.FULL_ANGLE*open_sign*direction)
        var actual: CollisionShape3D=door._body.get_child(0)
        source.transform=Transform3D(basis,door.position+basis*actual.position)
        var cs:=CollisionShape3D.new()
        cs.shape=actual.shape.duplicate()
        source.add_child(cs)
        sample.nav_region.add_child(source)
    sample.nav_region.navigation_mesh.geometry_collision_mask|=128
    # Shallow wall-mounted finish only: never a freestanding gameplay obstacle.
    var notice:=Node3D.new()
    notice.name="StudyNotice"
    notice.position=Vector3(-5.0,1.88,-10.872)
    root.add_child(notice)
    Art.cube(notice,"NoticeFrame",Vector3.ZERO,Vector3(1.16,.64,.025),mats.edge)
    Art.cube(notice,"Cork",Vector3(0,0,.015),Vector3(1.10,.58,.008),mats.box)
    for x in [-.32,0,.32]:
        Art.cube(notice,"Paper",Vector3(x,-.015,.022),Vector3(.25,.37,.004),mats.paper)
        for line in 4:Art.cube(notice,"Rule",Vector3(x,-.10+line*.055,.025),Vector3(.17,.007,.002),mats.lower)
    var sign:=Node3D.new()
    sign.name="HallDirection"
    sign.position=Vector3(-2.072,1.7,-6.5)
    sign.rotation.y=PI*.5
    root.add_child(sign)
    Art.cube(sign,"Backing",Vector3.ZERO,Vector3(.65,.26,.018),mats.edge)
    Art.text(sign,"STUDY  /  B1",Vector3(0,0,.013),0,.001)
    var store:=Node3D.new()
    store.name="StorageIdentity"
    store.position=Vector3(-4.0,2.55,-13.872)
    root.add_child(store)
    Art.cube(store,"Backing",Vector3.ZERO,Vector3(.7,.24,.018),mats.metal)
    Art.text(store,"STORAGE / 1F",Vector3(0,0,.013),0,.001)
    sample["west_visual"]=root
    sample["west_spec"]=spec
    sample["west_materials"]=mats
    return sample
static func _prop(root: Node3D,row: Dictionary,mats: Dictionary) -> Node3D:
    var p:=Node3D.new()
    p.name="Art_"+row.id
    p.position=D.vec3(row.center)
    root.add_child(p)
    var s:=D.vec3(row.size)
    var h:=s*.5
    if row.kind=="books":
        for x in [-h.x+.025,h.x-.025]:Art.cube(p,"BookcaseSide",Vector3(x,0,0),Vector3(.05,s.y,s.z),mats.wood)
        Art.cube(p,"Back",Vector3(0,0,-h.z+.02),Vector3(s.x,s.y,.04),mats.wood)
        for level in 5:
            var y: float=-h.y+.025+level*(s.y-.05)/4.0
            Art.cube(p,"Shelf",Vector3(0,y,0),Vector3(s.x,.05,s.z),mats.edge)
            if level==4:continue
            for i in 10:
                var x: float=-h.x+.13+i*.13
                var height: float=.27+(i%3)*.045
                var colors: Array=[mats.lower,mats.fabric,mats.box,mats.paper]
                Art.cube(p,"Book",Vector3(x,y+.025+height*.5,0),Vector3(.075,height,.26),colors[(i+level)%4])
                Art.cube(p,"SpineBand",Vector3(x,y+.1,.132),Vector3(.062,.012,.004),mats.paper)
    elif row.kind=="cabinet":
        Art.cube(p,"Cabinet",Vector3.ZERO,s*.98,mats.wood)
        for z in [-.26,.26]:
            Art.cube(p,"CabinetDoor",Vector3(-h.x+.013,0,z),Vector3(.018,s.y-.1,.48),mats.edge)
            Art.cube(p,"Pull",Vector3(-h.x+.005,.05,z),Vector3(.008,.10,.025),mats.metal)
    else:
        Art.cube(p,"ConsoleTop",Vector3(0,h.y-.025,0),Vector3(s.x,.05,s.z),mats.edge)
        for x in [-h.x+.025,h.x-.025]:
            for z in [-h.z+.025,h.z-.025]:Art.cube(p,"ConsoleLeg",Vector3(x,-.02,z),Vector3(.04,s.y-.04,.04),mats.metal)
    return p
static func bake(root: Node3D) -> Dictionary:return await Basement.bake(root)
