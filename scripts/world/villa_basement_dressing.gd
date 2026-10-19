extends RefCounted
## B1 visual stage 1. Existing solid collision envelopes intentionally retained.
## Visible furniture parts and contents NEVER enlarge their authored envelope.
static var cached_bottle: ArrayMesh
const G = preload("res://scripts/world/villa_basement_geometry.gd")
static func mat(color: Color, rough: float=.7, metal: float=0.0) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color=color
    m.roughness=rough
    m.metallic=metal
    return m
static func palette() -> Dictionary:
    return {"plaster":mat(Color("c1bcb0")),"lower":mat(Color("67736b")),"tile":mat(Color("777970")),
        "joint":mat(Color("414841")),"wood":mat(Color("443023")),"edge":mat(Color("75543a")),
        "metal":mat(Color("303b3c"),.46,.55),"steel":mat(Color("8d9995"),.38,.65),
        "paper":mat(Color("d3c4a1")),"box":mat(Color("a38253")),"fabric":mat(Color("6b7b6d")),
        "glass":mat(Color("223b2a"),.2),"black":mat(Color("151f21"),.3),"white":mat(Color("d2d5cb")),
        "amber":mat(Color("bd8343"))}
static func cube(p: Node3D, n: String, at: Vector3, size: Vector3, m: Material) -> MeshInstance3D:
    var mesh := MeshInstance3D.new()
    mesh.name=n
    var shape := BoxMesh.new()
    shape.size=size
    mesh.mesh=shape
    mesh.position=at
    mesh.material_override=m
    p.add_child(mesh)
    return mesh
static func cyl(p: Node3D, n: String, at: Vector3, radius: float, height: float, m: Material) -> MeshInstance3D:
    var mesh := MeshInstance3D.new()
    mesh.name=n
    var shape := CylinderMesh.new()
    shape.top_radius=radius
    shape.bottom_radius=radius
    shape.height=height
    shape.radial_segments=12
    mesh.mesh=shape
    mesh.position=at
    mesh.material_override=m
    p.add_child(mesh)
    return mesh
static func text(p: Node3D, value: String, at: Vector3, yaw: float, scale_px: float=.0018) -> void:
    var label := Label3D.new()
    label.name="Label_"+value.replace(" ","_")
    label.text=value
    label.font_size=48
    label.pixel_size=scale_px
    label.modulate=Color("e4d4b2")
    label.outline_size=0
    label.no_depth_test=false
    label.billboard=BaseMaterial3D.BILLBOARD_DISABLED
    label.position=at
    label.rotation.y=yaw
    p.add_child(label)
static func wine_bottle(parent: Node3D,at: Vector3,material: Material) -> MeshInstance3D:
    if cached_bottle==null:
        # One closed surface: foot, body, shoulder, neck and lip; original bottle envelope.
        var profile: Array=[Vector2(0,.030),Vector2(.045,.030),Vector2(.055,.040),Vector2(.055,.205),Vector2(.052,.225),Vector2(.043,.244),Vector2(.027,.269),Vector2(.024,.281),Vector2(.024,.309),Vector2(.026,.310),Vector2(.026,.315),Vector2(0,.315)]
        var st:=SurfaceTool.new()
        st.begin(Mesh.PRIMITIVE_TRIANGLES)
        for ring in range(profile.size()-1):
            var low: Vector2=profile[ring]
            var high: Vector2=profile[ring+1]
            for segment in 32:
                var points: Array=[]
                var normals: Array=[]
                for ij in [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)]:
                    var angle: float=(segment+ij.x)*TAU/32.0
                    var profile_point: Vector2=low if ij.y==0 else high
                    var normal:=Vector3(cos(angle)*(high.y-low.y),low.x-high.x,sin(angle)*(high.y-low.y)).normalized()
                    points.append(Vector3(cos(angle)*profile_point.x,profile_point.y,sin(angle)*profile_point.x))
                    normals.append(normal)
                for tri in [[0,1,2],[0,2,3]]:
                    var ids: Array=tri.duplicate()
                    var cross: Vector3=(points[ids[1]]-points[ids[0]]).cross(points[ids[2]]-points[ids[0]])
                    if cross.length_squared()<1e-15:continue
                    if cross.dot(normals[ids[0]])>0:ids.reverse()
                    for id in ids:
                        st.set_normal(normals[id])
                        st.set_uv(Vector2(float(segment)/32.0,points[id].y/.315))
                        st.add_vertex(points[id])
        st.index()
        cached_bottle=st.commit()
    var mesh:=MeshInstance3D.new()
    mesh.name="Bottle"
    mesh.mesh=cached_bottle
    mesh.position=at
    mesh.material_override=material
    mesh.set_meta("profiled_wine_bottle",true)
    parent.add_child(mesh)
    return mesh
static func dress_prop(visuals: Node3D, row: Dictionary, mats: Dictionary) -> Node3D:
    var old := visuals.get_node_or_null("b1__"+String(row.id))
    if old!=null: old.visible=false
    var root := Node3D.new()
    root.name="Art_"+String(row.id)
    root.position=G.Definition.vec3(row.center)
    root.set_meta("collision_source",row.id)
    root.set_meta("envelope_size",G.Definition.vec3(row.size))
    visuals.add_child(root)
    var s := G.Definition.vec3(row.size)
    var h := s*.5
    var id := String(row.id)
    if "wine_rack" in id:
        # Freestanding joinery within the original full solid rack collider.
        for x in [-h.x+.025,h.x-.025]:
            for z in [-h.z+.035,h.z-.035]:
                cube(root,"Upright",Vector3(x,0,z),Vector3(.05,s.y,.07),mats.wood)
        for level in 5:
            var y := -h.y+.035+level*(s.y-.07)/4.0
            var shelf:=cube(root,"Shelf",Vector3(0,y,0),Vector3(s.x-.10,.055,s.z),mats.edge)
            shelf.set_meta("wine_shelf",true)
            if level==4: continue
            for index in 7:
                var z := -h.z+.16+index*(s.z-.32)/6.0
                wine_bottle(root,Vector3(0,y,z),mats.glass)
                var label:=cyl(root,"BottleLabel",Vector3(0,y+.14,z),.056,.09,mats.paper)
                label.mesh.radial_segments=32
    elif "cabinet" in id:
        cube(root,"CabinetBody",Vector3(.04,0,0),Vector3(s.x-.08,s.y,s.z),mats.metal)
        # Front faces west toward the room; labels sit within the collider.
        for level in 4:
            for lane in 3:
                var y := -h.y+.22+level*.43
                var z := -h.z+.30+lane*.60
                cube(root,"Drawer",Vector3(-h.x+.045,y,z),Vector3(.018,.39,.55),mats.lower)
                cube(root,"Handle",Vector3(-h.x+.016,y+.08,z),Vector3(.026,.026,.15),mats.steel)
                cube(root,"Index",Vector3(-h.x+.032,y-.06,z),Vector3(.008,.06,.14),mats.paper)
    elif "sofa" in id:
        cube(root,"WoodBase",Vector3(0,-h.y+.13,0),Vector3(s.x-.06,.18,s.z-.08),mats.wood)
        cube(root,"Back",Vector3(h.x-.10,.06,0),Vector3(.20,s.y-.12,s.z-.03),mats.fabric)
        for z in [-h.z+.10,h.z-.10]:
            cube(root,"Arm",Vector3(0,-.04,z),Vector3(s.x,.56,.20),mats.fabric)
        for z in [-.38,.38]:
            cube(root,"SeatCushion",Vector3(-.07,-.12,z),Vector3(s.x-.18,.22,.70),mats.fabric)
            cube(root,"BackCushion",Vector3(.19,.16,z),Vector3(.15,.38,.68),mats.lower)
    elif "chair" in id:
        cube(root,"Seat",Vector3(0,-.04,0),Vector3(s.x,.09,s.z),mats.fabric)
        cube(root,"Back",Vector3(0,.22,h.z-.04),Vector3(s.x,.40,.08),mats.fabric)
        for x in [-h.x+.04,h.x-.04]:
            for z in [-h.z+.04,h.z-.04]:
                cube(root,"ChairLeg",Vector3(x,-.26,z),Vector3(.055,.38,.055),mats.metal)
    elif "desk" in id or "table" in id or "workbench" in id:
        cube(root,"Top",Vector3(0,h.y-.10,0),Vector3(s.x,.09,s.z),mats.edge if "workbench" not in id else mats.steel)
        for x in [-h.x+.06,h.x-.06]:
            for z in [-h.z+.06,h.z-.06]:
                cube(root,"Leg",Vector3(x,-.06,z),Vector3(.065,s.y-.12,.065),mats.metal)
        if "desk" in id:
            cube(root,"DocumentStack",Vector3(-.14,h.y-.038,0),Vector3(.32,.032,.24),mats.paper)
            cube(root,"Folder",Vector3(.24,h.y-.027,.04),Vector3(.22,.018,.29),mats.box)
        elif "table" in id:
            cube(root,"Tray",Vector3(.1,h.y-.03,0),Vector3(.40,.025,.24),mats.black)
            cube(root,"ReadingBook",Vector3(-.32,h.y-.028,.12),Vector3(.25,.024,.30),mats.paper)
        else:
            cube(root,"ToolCase",Vector3(0,h.y-.04,.35),Vector3(.32,.06,.42),mats.black)
    elif "machine" in id:
        cube(root,"Washer",Vector3(0,0,-.03),Vector3(s.x,s.y,s.z-.06),mats.white)
        cube(root,"ControlPanel",Vector3(0,h.y-.12,h.z-.012),Vector3(s.x-.10,.15,.02),mats.steel)
        var drum := cyl(root,"Drum",Vector3(0,-.04,h.z-.016),.29,.025,mats.black)
        drum.rotation.x=PI*.5
        drum.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        var rim := cyl(root,"DrumGlass",Vector3(0,-.04,h.z-.006),.22,.008,mats.steel)
        rim.rotation.x=PI*.5
        rim.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    elif "shelf" in id:
        for x in [-h.x+.025,h.x-.025]:
            for z in [-h.z+.025,h.z-.025]:
                cube(root,"ShelfPost",Vector3(x,0,z),Vector3(.05,s.y,.05),mats.metal)
        for level in 4:
            var y := -h.y+.04+level*(s.y-.38)/3.0
            cube(root,"StorageShelf",Vector3(0,y,0),Vector3(s.x,.04,s.z),mats.steel)
            for x in [-.25,.25]:
                cube(root,"ArchiveBox",Vector3(x,y+.16,0),Vector3(.40,.27,s.z-.04),mats.box)
                cube(root,"BoxLabel",Vector3(x,y+.16,h.z-.012),Vector3(.13,.06,.012),mats.paper)
    else:
        cube(root,"Crate",Vector3.ZERO,s*.98,mats.box)
        for x in [-h.x+.035,h.x-.035]:
            cube(root,"CrateBand",Vector3(x,0,0),Vector3(.045,s.y,s.z),mats.wood)
    return root
static func apply(sample: Dictionary, props: Array=[]) -> void:
    var visuals: Node3D=sample.b1_visual
    var mats := palette()
    sample["b1_art_materials"]=mats
    var root := Node3D.new()
    root.name="B1VisibleStage1"
    visuals.add_child(root)
    var spec: Dictionary=sample.b1_spec
    for row in spec.geometry:
        var id := String(row.id)
        if id.begins_with("B1Blockout_"):
            dress_prop(visuals,row,mats)
        elif id.begins_with("B1Wall"):
            var mesh: MeshInstance3D=visuals.get_node("b1__"+id)
            mesh.material_override=mats.plaster
            if "head" not in id:
                var at := G.Definition.vec3(row.center)
                var s := G.Definition.vec3(row.size)
                at.y=-2.72
                cube(root,"LowerWall",at,Vector3(s.x+.003,.94,s.z+.003),mats.lower)
                at.y=-3.12
                cube(root,"Skirting",at,Vector3(s.x+.008,.13,s.z+.008),mats.metal)
        elif id=="B1Floor":
            visuals.get_node("b1__"+id).material_override=mats.tile
    # Tile joints: 1 mm above the same collision plane, no new collision.
    for x in 16:
        cube(root,"TileJointX",Vector3(-9+x*.6,-3.198,-8),Vector3(.008,.002,12),mats.joint)
    for z in 21:
        cube(root,"TileJointZ",Vector3(-4.5,-3.198,-14+z*.6),Vector3(9,.002,.008),mats.joint)
    for light in sample.lights:
        if not String(light.name).begins_with("B1Light_"): continue
        var cool: bool="utility" in String(light.name) or "store" in String(light.name) or "target" in String(light.name)
        light.light_color=Color("d7e7ed") if cool else Color("ffe0aa")
        light.light_energy=1.25 if cool else 1.05
        light.omni_range=4.0
        light.omni_attenuation=1.2
        # The arrival source was in the stair opening. Mount the actual fixture
        # on adjacent solid B1 ceiling instead; retain source count and shadows.
        if String(light.name)=="B1Light_b1_arrival":light.position.z=-8.4
        var at: Vector3=light.position
        at.y=-.49
        cube(root,"CeilingHousing",at,Vector3(.68,.07,.27),mats.metal)
        var diffuser := mat(Color("e6ddc0"))
        diffuser.emission_enabled=true
        diffuser.emission=light.light_color
        diffuser.emission_energy_multiplier=.65
        cube(root,"CeilingDiffuser",at+Vector3.DOWN*.04,Vector3(.58,.018,.19),diffuser)
    for row in props: dress_prop(visuals,row,mats)
    # Flush wall plaques stay on existing wall faces, not in walking space.
    cube(root,"ArchivePlaque",Vector3(-2.95,-1.66,-13.879),Vector3(1.1,.28,.018),mats.metal)
    text(root,"RECORDS  /  B1",Vector3(-2.95,-1.66,-13.866),0,.0014)
    cube(root,"WinePlaque",Vector3(-1.5,-1.60,-2.122),Vector3(1.05,.25,.018),mats.wood)
    text(root,"PRIVATE CELLAR",Vector3(-1.5,-1.60,-2.135),PI,.0013)
    # Surface-mounted service pipe on north wall, entirely inside existing wall.
    var pipe := cyl(root,"ServicePipe",Vector3(-6.75,-1.07,-13.91),.035,3.9,mats.steel)
    pipe.rotation.z=PI*.5
    load("res://scripts/world/villa_basement_detail.gd").apply(sample,mats)
    sample["b1_dressing"]={"stage":2,"collision_envelopes_unchanged":true,"new_world_lights":0}
