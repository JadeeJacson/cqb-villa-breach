extends RefCounted
## Warehouse art adapter. Pinned original asset-library glTF + baked PBR.
## Visuals only: never create physics, change portals, actor positions or cover tags.
const LIB := "res://assets/models/depot_reset/library/"
static var _scenes: Dictionary = {}
static var _bounds: Dictionary = {}
static var _mats: Dictionary = {}
static var _tints: Dictionary = {}
static var _rack_mesh: ArrayMesh

static func mat(key: String) -> StandardMaterial3D:
    if _mats.has(key):
        return _mats[key]
    var m := StandardMaterial3D.new()
    var colors := {"steel":"303a40","zinc":"7c898e","orange":"bd7843","yellow":"c0a34d","rubber":"202425","paper":"d6d1bc","white":"c7d0ca","blue":"3c6170","red":"9a3b2f","green":"346f5e","dark":"1c2a31","wood":"73583e","lens":"ceb96d"}
    m.albedo_color = Color(colors.get(key,"637378"))
    m.roughness = .78
    if key in ["steel","zinc"]:
        m.metallic = .55
        m.roughness = .64
    if key in ["lens"]:
        m.emission_enabled = true
        m.emission = m.albedo_color
        m.emission_energy_multiplier = .8
    _mats[key] = m
    return m

static func box(parent: Node3D, size: Vector3, at: Vector3, key: String) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = size
    mi.mesh = mesh
    mi.material_override = mat(key)
    parent.add_child(mi)
    mi.position = at
    return mi

static func cylinder(parent: Node3D, radius: float, height: float, at: Vector3, key: String, roll: float = 0.0, segments: int = 20) -> void:
    var mi := MeshInstance3D.new()
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius
    mesh.bottom_radius = radius
    mesh.height = height
    mesh.radial_segments = segments
    mi.mesh = mesh
    mi.material_override = mat(key)
    parent.add_child(mi)
    mi.position = at
    mi.rotation.z = roll

static func rod(parent: Node3D, a: Vector3, b: Vector3, radius: float, key: String) -> void:
    var mi := MeshInstance3D.new()
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius
    mesh.bottom_radius = radius
    mesh.height = a.distance_to(b)
    mesh.radial_segments = 8
    mi.mesh = mesh
    mi.material_override = mat(key)
    parent.add_child(mi)
    mi.position = (a+b)*.5
    var direction := (b-a).normalized()
    mi.quaternion = Quaternion(Vector3.UP,direction)

static func model(parent: Node3D, id: String, at: Vector3, size: Vector3 = Vector3.ZERO, yaw: float = 0.0, tint: Color = Color.WHITE) -> Node3D:
    if not _scenes.has(id):
        var path := LIB+id+".gltf"
        var scene = load(path)
        if not scene is PackedScene:
            push_error("DEPOT_ART missing real asset: "+path)
            return null
        _scenes[id] = scene
    var instance: Node3D = _scenes[id].instantiate()
    if id=="pallet_rack_bay_fixed_real":
        for leaf in instance.find_children("*","MeshInstance3D",true,false):
            if _rack_mesh==null:
                _rack_mesh = align_rack_mesh(leaf.mesh)
            leaf.mesh = _rack_mesh
    var holder := Node3D.new()
    holder.name = id
    holder.set_meta("depot_library_asset",id)
    parent.add_child(holder)
    holder.add_child(instance)
    if not _bounds.has(id):
        var bounds := AABB()
        var first := true
        for item in instance.find_children("*","MeshInstance3D",true,false):
            var mi := item as MeshInstance3D
            if mi.mesh == null:
                continue
            var relative := holder.global_transform.affine_inverse()*mi.global_transform
            var b: AABB = relative*mi.get_aabb()
            bounds = b if first else bounds.merge(b)
            first = false
        _bounds[id] = bounds
    var b: AABB = _bounds[id]
    if size != Vector3.ZERO:
        instance.scale = size/b.size
        instance.position = -Vector3(b.get_center().x,b.position.y,b.get_center().z)*instance.scale
    for item in instance.find_children("*","MeshInstance3D",true,false):
        var mi := item as MeshInstance3D
        # Original baked basecolor/normal/ORM retained; only per-lot tint varies.
        # Imported originals are one-surface meshes; guard rather than flatten wrong.
        if mi.mesh == null or mi.mesh.get_surface_count()!=1:
            continue
        var original := mi.get_active_material(0)
        if original == null:
            continue
        var key := str(original.get_instance_id())+":"+tint.to_html()
        if not _tints.has(key):
            var m := original.duplicate() as StandardMaterial3D
            m.albedo_color *= tint
            m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
            _tints[key] = m
        mi.material_override = _tints[key]
    holder.position = at
    holder.rotation.y = yaw
    return holder

static func rack_height(y: float) -> Vector2:
    # Source beam/slat spans measured from pinned glTF accessor positions.
    # Map the three load surfaces to .19 / 1.24 / 2.29m, retaining 3m uprights.
    # The file is unmodified; only a shared runtime ArrayMesh is adapted.
    var source := [0.0,.139,.248,.979,1.088,1.819,1.928,2.0]
    var target := [0.0,.11,.19,1.16,1.24,2.21,2.29,3.0]
    for i in range(source.size()-1):
        if y<=source[i+1]:
            var slope: float = (target[i+1]-target[i])/(source[i+1]-source[i])
            return Vector2(target[i]+(y-source[i])*slope,slope)
    return Vector2(3.0,1.0)

static func align_rack_mesh(source: Mesh) -> ArrayMesh:
    var result := ArrayMesh.new()
    for surface in source.get_surface_count():
        var arrays := source.surface_get_arrays(surface)
        var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
        var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
        var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
        for i in vertices.size():
            var mapped := rack_height(vertices[i].y)
            vertices[i].y = mapped.x
            normals[i] = Vector3(normals[i].x,normals[i].y/mapped.y,normals[i].z).normalized()
            if tangents.size()==vertices.size()*4:
                var t := Vector3(tangents[i*4],tangents[i*4+1]*mapped.y,tangents[i*4+2]).normalized()
                tangents[i*4] = t.x
                tangents[i*4+1] = t.y
                tangents[i*4+2] = t.z
        arrays[Mesh.ARRAY_VERTEX] = vertices
        arrays[Mesh.ARRAY_NORMAL] = normals
        arrays[Mesh.ARRAY_TANGENT] = tangents
        result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
        result.surface_set_material(surface,source.surface_get_material(surface))
    return result

static func refine_prop(node: Node3D, p: Dictionary, recipe: Dictionary) -> void:
    var kind := String(p.kind)
    var replace := kind in ["pallet_rack","loaded_pallet","pallet_boxes","desk","chair_office","monitor","hand_truck"]
    if replace:
        for child in node.get_children():
            if child is MeshInstance3D:
                child.free() # Physics siblings stay byte-for-byte the original recipe.
    var size := Vector3(recipe.size[0],recipe.size[1],recipe.size[2])
    var lot := int(String(p.id).trim_prefix("prop_"))
    if kind=="pallet_rack":
        model(node,"pallet_rack_bay_fixed_real",Vector3.ZERO,size)
        # Every original cardboard blocker is visibly represented, including
        # the upper tier, not merely the co-located loaded-pallet lower mass.
        for part in recipe.parts:
            if part.get("mat","")=="cardboard":
                var dimensions := Vector3(part.box[0],part.box[1],part.box[2])
                var base := Vector3(part.pos[0],part.pos[1],part.pos[2])-Vector3(0,dimensions.y*.5,0)
                model(node,"parcel_small_real",base,dimensions)
        # Real frame's runtime beam heights now match original load surfaces.
        plaque(node,"B / %02d"%(lot/2+1),Vector3(0,2.57,.535),Vector2(.65,.23),0,"blue",24)
    elif kind in ["loaded_pallet","pallet_boxes"]:
        var number := 0
        for part in recipe.parts:
            if not part.has("box"):
                continue
            var sz := Vector3(part.box[0],part.box[1],part.box[2])
            var at := Vector3(part.pos[0],part.pos[1],part.pos[2])-Vector3(0,sz.y*.5,0)
            if part.mat=="wood_light":
                # Preserve actual pallet outline, rather than stretch the whole stack.
                model(node,"warehouse_pallet_real",at,sz)
            elif part.mat=="cardboard":
                var tint: Color = [Color("ddd5c2"),Color("ffffff"),Color("c6bb9f"),Color("e2cba9")][(lot+number)%4]
                model(node,"parcel_small_real",at,sz,0,tint)
                # Flat inventory label: no collision, genuine readable text not AI lettering.
                if number%3==0:
                    plaque(node,"ND %03d / %02d"%[lot,number],at+Vector3(0,sz.y*.5,sz.z*.5+.003),Vector2(sz.x*.49,.10),0,"paper",13)
            number += 1
    elif kind=="desk":
        model(node,"office_task_table_real",Vector3.ZERO,size)
        # Original solid side-panel blockers remain visibly panel-backed.
        box(node,Vector3(.03,.68,.64),Vector3(-.685,.35,0),"wood")
        box(node,Vector3(.03,.68,.64),Vector3(.685,.35,0),"wood")
        box(node,Vector3(1.34,.39,.02),Vector3(0,.50,-.31),"wood")
        model(node,"stock_count_clipboard_real",Vector3(-.35,.752,.08))
    elif kind=="chair_office":
        model(node,"chair_task_olive_real",Vector3.ZERO,size)
    elif kind=="monitor":
        model(node,"flat_panel_monitor_real",Vector3.ZERO,size)
    elif kind=="hand_truck":
        model(node,"warehouse_hand_truck_real",Vector3.ZERO,size)
    elif kind=="forklift":
        # Keep original chassis + exact collider; add missing wheels, hydraulic work
        # and operator equipment only inside the original 1.2 x 2.1 x 2.7 envelope.
        for x in [-.48,.48]:
            for z in [-1.0,.05]:
                cylinder(node,.25,.17,Vector3(x,.25,z),"rubber",PI*.5)
                cylinder(node,.115,.18,Vector3(x,.25,z),"zinc",PI*.5)
        box(node,Vector3(.60,.12,.44),Vector3(0,.93,-.53),"rubber")
        box(node,Vector3(.57,.42,.09),Vector3(0,1.17,-.79),"rubber")
        rod(node,Vector3(.24,.91,-.15),Vector3(.24,1.28,.02),.035,"steel")
        cylinder(node,.16,.035,Vector3(.24,1.28,.02),"rubber")
        for x in [-.21,.21]:
            rod(node,Vector3(x,.25,.37),Vector3(x,1.80,.37),.035,"zinc")
            for y in range(12):
                box(node,Vector3(.045,.035,.055),Vector3(x,.37+y*.105,.40),"steel")
        for x in [-.38,.38]:
            box(node,Vector3(.16,.10,.08),Vector3(x,1.84,.12),"lens")
        plaque(node,"ND / 07",Vector3(0,.60,-1.306),Vector2(.55,.20),PI,"dark",22)
        box(node,Vector3(1.08,.10,.035),Vector3(0,.32,-1.307),"rubber")
        for y in [.77,.81,.85]:
            box(node,Vector3(.64,.012,.018),Vector3(0,y,-1.307),"steel")
        for x in [-.41,.41]:
            box(node,Vector3(.10,.14,.025),Vector3(x,.64,-1.307),"red")
    elif kind=="shipping_container":
        for side in [-1.0,1.0]:
            for i in range(26):
                box(node,Vector3(.028,2.35,.040),Vector3(side*1.267,1.3,-2.8+i*.22),"blue")
        plaque(node,"NORTH / FREIGHT",Vector3(1.285,1.8,.2),Vector2(3.2,.42),PI*.5,"dark",32)
        plaque(node,"ND 204 / 6",Vector3(0,1.75,3.03),Vector2(1.55,.32),0,"paper",30)
    elif kind=="security_bollard":
        var radius := float(recipe.parts[0].cyl[0])
        for y in [.17,.70]:
            cylinder(node,radius+.002,.055,Vector3(0,y,0),"white",0.0,16)
        cylinder(node,radius+.003,.045,Vector3(0,.023,0),"steel",0.0,16)
    elif kind=="column":
        for y in [.12,.36,.60]:
            box(node,Vector3(.505,.10,.505),Vector3(0,y,0),"steel")
    elif kind=="workbench":
        model(node,"carton_open_real",Vector3(-.52,.927,.01),Vector3(.43,.29,.33))
        model(node,"packing_tape_dispenser_gun_real",Vector3(.40,.927,.07),Vector3(.09,.20,.18),.5)
        model(node,"stock_count_clipboard_real",Vector3(.02,.927,-.12))
    elif kind=="filing_cabinet":
        for y in [.21,.54,.87,1.15]:
            box(node,Vector3(.37,.014,.018),Vector3(0,y+.115,.31),"zinc")
            box(node,Vector3(.16,.042,.02),Vector3(0,y,.322),"paper")

static func plaque(parent: Node3D, text: String, at: Vector3, size: Vector2, yaw: float = 0.0, key: String = "dark", font_size: int = 38) -> void:
    var n := Node3D.new()
    parent.add_child(n)
    n.position = at
    n.rotation.y = yaw
    box(n,Vector3(size.x,size.y,.016),Vector3.ZERO,key)
    var label := Label3D.new()
    label.text = text
    label.font_size = font_size
    label.pixel_size = minf(size.x/(maxi(1,text.length())*float(font_size)*.62),size.y/(float(font_size)*1.4))
    label.double_sided = false
    label.outline_size = 0
    label.modulate = Color("252f33") if key=="paper" else Color("e5e1cd")
    label.no_depth_test = false
    n.add_child(label)
    label.position.z = .012
    # Raised corner fixings read at player height, not floating debug text.
    if size.x>.9:
        for x in [-size.x*.46,size.x*.46]:
            cylinder(n,.014,.012,Vector3(x,size.y*.32,.013),"zinc",PI*.5)

static func entry(root: Node3D, p: Dictionary) -> void:
    var yaw := 0.0 if p.axis=="x" else -PI*.5
    var at := Vector3(p.center[0],2.70,p.center[2])+Basis(Vector3.UP,yaw)*Vector3(0,0,.20)
    plaque(root,String(p.id).trim_prefix("entry_").to_upper()+" / 02",at,Vector2(1.7,.34),yaw,"blue",38)

static func dress(root: Node3D, data: Dictionary) -> void:
    var art := Node3D.new()
    art.name = "DepotArtDressing"
    art.set_meta("visual_only",true)
    root.add_child(art)
    # Flush architectural trim follows each wall piece: never bridges an opening.
    for w in data.wall_boxes:
        var s := Vector3(w.size[0],w.size[1],w.size[2])
        var at := Vector3(w.position[0],w.position[1],w.position[2])
        if at.y-s.y*.5>.1:
            continue
        box(art,Vector3(s.x+.012,.095,s.z+.012),Vector3(at.x,.0475,at.z),"steel")
    # Suspended structure and cable containment, kept above 3.2m playable clearance.
    for x in [-16.0,-8.0,0.0,8.0]:
        box(art,Vector3(.16,.20,23.8),Vector3(x,6.35,-2),"steel")
        for z in [-10.0,-4.0,2.0,8.0]:
            rod(art,Vector3(maxf(x-3.9,-17.7),6.30,z),Vector3(x,5.95,z),.035,"zinc")
            rod(art,Vector3(x,5.95,z),Vector3(x+1.8,6.30,z),.035,"zinc")
    for x in [9.1,12.8]:
        box(art,Vector3(.20,.08,23.7),Vector3(x,3.17,-2),"zinc")
        for z in range(-13,10):
            box(art,Vector3(.23,.015,.025),Vector3(x,3.13,z),"steel")
    # Dusk façade: upper blue metal cladding, concrete low wall and three-entry logic.
    box(art,Vector3(35.8,1.80,.026),Vector3(0,5.67,10.18),"blue")
    for x in range(-17,18):
        box(art,Vector3(.026,1.8,.055),Vector3(x,5.67,10.205),"steel")
    plaque(art,"NORTH DEPOT",Vector3(-5.1,5.80,10.25),Vector2(5.0,.70),0,"dark",76)
    plaque(art,"02 / LOGISTICS & STORAGE",Vector3(-5.1,5.22,10.25),Vector2(5.0,.24),0,"dark",29)
    # Dock jamb guards are visual skins of existing façade; no trip geometry.
    for x in [-14.65,-11.35]:
        box(art,Vector3(.16,2.6,.16),Vector3(x,1.3,10.24),"steel")
        for y in range(6):
            box(art,Vector3(.165,.12,.165),Vector3(x,.2+y*.35,10.24),"yellow")
    box(art,Vector3(4.6,.13,1.45),Vector3(-13,3.4,10.75),"steel")
    box(art,Vector3(4.6,.08,.1),Vector3(-13,3.36,11.45),"zinc")
    for x in [-14.3,-11.7]:
        rod(art,Vector3(x,3.35,10.15),Vector3(x,3.35,11.3),.035,"zinc")
    plaque(art,"01 / RECEIVING",Vector3(-13,3.90,10.20),Vector2(3.0,.44),0,"blue",42)
    for row in [["03 / STORAGE",Vector3(-4,4.4,-13.79),0.0],["04 / PICK & PACK",Vector3(-9,2.8,2.86),PI],["05 / RETURNS",Vector3(5,2.8,2.86),PI]]:
        plaque(art,row[0],row[1],Vector2(2.8,.46),row[2],"blue",40)
    # Clear zones: signs/fixtures are flush or overhead, not new floor obstacles.
    for z in range(-12,10,2):
        box(art,Vector3(.045,.004,1),Vector3(11.6,.003,z),"yellow")
    for x in range(-17,10,2):
        box(art,Vector3(1,.004,.055),Vector3(x,.003,11.2),"yellow")
    for x in [-17.4,-9.4,-.8,9.2]:
        box(art,Vector3(.055,.004,5.3),Vector3(x,.003,6.3),"yellow")
    for door in [["01 / OFFICE",-11.0],["02 / RECORDS",-5.0],["03 / BREAK",1.0],["04 / UTILITY",5.5]]:
        plaque(art,door[0],Vector3(12.995,2.55,float(door[1])),Vector2(1.45,.28),-PI*.5,"blue",28)
    for z in [-12.6,-3.2,7.6]:
        # Recessed safety station on the corridor's blank west wall.
        model(art,"fire_extinguisher_real",Vector3(10.26,.72,z),Vector3(.25,.55,.18),PI*.5)
        plaque(art,"FIRE",Vector3(10.245,1.70,z),Vector2(.34,.21),PI*.5,"red",27)
    plaque(art,"EXIT  /  STAFF",Vector3(11.6,2.75,9.9),Vector2(1.45,.28),PI,"green",28)
    plaque(art,"EXIT  /  SERVICE",Vector3(17.75,2.75,7.3),Vector2(1.45,.28),-PI*.5,"green",28)
    # Genuine asset-library bins stay on existing table tops, not the fire aisle.
    model(art,"hinged_lid_tote_closed_real",Vector3(15.75,.927,4.75))
    model(art,"shipping_box_long_real",Vector3(14.93,.927,4.8))
    # Use the library's actual fluorescent assemblies, including tube emission.
    for x in [-13.0,-4.0,5.0]:
        for z in [-10.0,-1.0,7.0]:
            box(art,Vector3(1.60,.08,.42),Vector3(x,5.79,z),"zinc")
            model(art,"fluorescent",Vector3(x,5.78,z-.12))
            model(art,"fluorescent",Vector3(x,5.78,z+.12))
            for offset in [-.60,.60]:
                rod(art,Vector3(x+offset,5.82,z),Vector3(x+offset,6.55,z),.012,"steel")
    for x in [11.6,15.3]:
        for z in [-11.0,-5.0,1.0,7.0]:
            model(art,"fluorescent",Vector3(x,3.13,z),Vector3(1.1,.08,.14),PI*.5)
    for z in [-11.0,1.0,7.0]:
        model(art,"emergency_bulkhead_lamp_real",Vector3(10.25,2.6,z),Vector3(.30,.15,.10),PI*.5)
    root.set_meta("depot_art_revision","library-pbr-01")
