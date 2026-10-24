extends RefCounted
## Pure map geometry. Production Door/Player/Enemy are injected by the host.
## No project settings/autoloads/save changes; same data used by preview and QA.
const DATA_PATH := "res://data/levels/depot_reset.json"
const RECIPE_PATH := "res://data/art/depot_reset_recipes.json"
const Definition = preload("res://scripts/world/level_definition.gd")
static var _materials: Dictionary = {}
const SurfaceDetail = preload("res://scripts/world/depot_reset/surface.gdshader")

static func v(a: Array) -> Vector3:
    return Vector3(float(a[0]),float(a[1]),float(a[2]))

static func read_data() -> Dictionary:
    var result := Definition.read(DATA_PATH)
    if not result.ok:
        push_error("DEPOT blueprint invalid: " + str(result.errors))
        return {}
    return result.definition.data

static func material(key: String) -> Material:
    if _materials.has(key):
        return _materials[key]
    var palette := {"wall":Color("b9b9aa"),"concrete":Color("727771"),"asphalt":Color("343b3f"),"wood":Color("785438"),"wood_light":Color("af8b60"),"wood_dark":Color("4b3729"),"metal":Color("8d9699"),"metal_dark":Color("353c43"),"fabric":Color("6c756b"),"fabric_dark":Color("333d43"),"plastic":Color("5d6567"),"glass":Color("576b74"),"paper":Color("ddd5bd"),"ceramic":Color("c6cec7"),"screen":Color("183c48"),"cardboard":Color("a58b65"),"black":Color("20272a"),"white":Color("d3d8d1"),"red":Color("9b3932"),"gold":Color("ba9a51"),"cable_blue":Color("365d72"),"cable_orange":Color("b66031"),"cable_yellow":Color("c3a94a"),"grey_steel":Color("788385"),"light_panel":Color("e0e5d0"),"led":Color("88c6b5")}
    var m := StandardMaterial3D.new()
    m.albedo_color = palette.get(key,Color("a1aaa3"))
    m.roughness = 0.83
    if key in ["metal","metal_dark","grey_steel"]:
        m.metallic = 0.65
        m.roughness = 0.47
    if key in ["light_panel","led","screen"]:
        m.emission_enabled = true
        m.emission = m.albedo_color
        m.emission_energy_multiplier = 1.4
    var kind := -1
    if key=="concrete":
        kind = 0
    elif key=="wall":
        kind = 1
    elif key=="cardboard":
        kind = 2
    elif key in ["metal","metal_dark","grey_steel"]:
        kind = 3
    elif key in ["wood","wood_light","wood_dark"]:
        kind = 4
    if kind>=0:
        var detailed := ShaderMaterial.new()
        detailed.shader = SurfaceDetail
        detailed.set_shader_parameter("tint",m.albedo_color)
        detailed.set_shader_parameter("surface_kind",kind)
        detailed.set_shader_parameter("base_roughness",.78 if key=="metal_dark" else m.roughness)
        detailed.set_shader_parameter("base_metallic",m.metallic)
        _materials[key] = detailed
        return detailed
    _materials[key] = m
    return m

static func shape_box(parent: Node3D, size: Vector3, pos: Vector3, key: String, collide: bool = true, surface: String = "concrete") -> MeshInstance3D:
    var mesh := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = size
    mesh.mesh = bm
    mesh.material_override = material(key)
    parent.add_child(mesh)
    mesh.position = pos
    if collide:
        var body := StaticBody3D.new()
        body.collision_layer = 1
        body.collision_mask = 0
        body.set_meta("material",surface)
        body.set_meta("surface",surface)
        body.set_meta("bullet_material",surface)
        body.set_meta("pen_mat",surface)
        parent.add_child(body)
        body.position = pos
        var cs := CollisionShape3D.new()
        var bs := BoxShape3D.new()
        bs.size = size
        cs.shape = bs
        body.add_child(cs)
    return mesh

static func label(parent: Node3D, text: String, pos: Vector3, yaw: float = 0.0, size: int = 45) -> void:
    var l := Label3D.new()
    l.text = text
    l.double_sided = false
    l.font_size = size
    l.pixel_size = 0.012
    l.modulate = Color("e9e4cd")
    l.outline_size = 5
    l.outline_modulate = Color("162d33")
    parent.add_child(l)
    l.position = pos
    l.rotation.y = yaw

static func build(root: Node3D, door_factory: Callable = Callable()) -> Dictionary:
    var d := read_data()
    if d.is_empty():
        return {}
    root.set_meta("depot_reset_data",d)
    root.set_meta("map_key","depot")
    var nav := NavigationRegion3D.new()
    nav.name = "NavRegion"
    NavigationServer3D.region_set_use_async_iterations(nav.get_rid(),false)
    var nm := NavigationMesh.new()
    nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
    nm.geometry_collision_mask = 1025
    nm.cell_size = 0.125
    nm.cell_height = 0.125
    nm.agent_radius = 0.5
    nm.agent_height = 1.875
    nm.agent_max_climb = 0.25
    nm.agent_max_slope = 45.0
    nm.filter_baking_aabb = AABB(Vector3(-24,-0.4,-20),Vector3(48,2.5,44))
    nav.navigation_mesh = nm
    root.add_child(nav)
    root.set_meta("nav_region",nav)
    NavigationServer3D.map_set_cell_size(root.get_world_3d().navigation_map,0.125)
    NavigationServer3D.map_set_cell_height(root.get_world_3d().navigation_map,0.125)
    # One foundation: no coplanar floor overlap/seams. Walk surface at Y=0.
    shape_box(nav,Vector3(48,.24,44),Vector3(0,-.12,2),"concrete")
    for w in d.wall_boxes:
        shape_box(nav,v(w.size),v(w.position),"wall")
    # Closed outer perimeter; no drop out of the map.
    for p in [[Vector3(48,2.4,.2),Vector3(0,1.2,-20)],[Vector3(48,2.4,.2),Vector3(0,1.2,24)],[Vector3(.2,2.4,44),Vector3(-24,1.2,2)],[Vector3(.2,2.4,44),Vector3(24,1.2,2)]]:
        shape_box(nav,p[0],p[1],"concrete")
    # Roof and beams are outside the navigation source: no roof walk islands.
    var roof := Node3D.new()
    roof.name = "Roof"
    root.add_child(roof)
    shape_box(roof,Vector3(36,.18,24),Vector3(0,6.7,-2),"metal_dark")
    shape_box(roof,Vector3(8,.16,24),Vector3(14,3.33,-2),"wall")
    for z in [-12.0,-6.0,0.0,6.0]:
        shape_box(roof,Vector3(28,.24,.18),Vector3(-4,6.4,z),"metal_dark",false)
    var recipes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RECIPE_PATH)).kinds
    var furniture := Node3D.new()
    furniture.name = "Furniture"
    nav.add_child(furniture)
    for prop in d.props:
        _prop(furniture,prop,recipes[prop.kind])
    # Dedicated evidence stands: evidence height is derived from their actual top.
    for a in d.anchors:
        if String(a.id).begins_with("evidence_"):
            shape_box(furniture,Vector3(.8,.9,.65),(v(a.stand_position)+Vector3(0,.45,0)) if a.has("stand_position") else v(a.position)+Vector3(0,.45,-1.05),"metal_dark",true,"metal")
    var doors := Node3D.new()
    doors.name = "Doors"
    root.add_child(doors)
    for p in d.portals:
        if p.kind == "door":
            if door_factory.is_valid():
                door_factory.call(doors,p)
            else:
                # Explicit preview-only door. Production host must inject its Door.
                var script = load("res://scripts/world/depot_reset/preview_door.gd")
                var door = script.new()
                door.name = p.id
                doors.add_child(door)
                door.setup(p)
        if p.id in ["entry_dock","entry_staff","entry_service"]:
            _entry_mark(root,p)
    # Navigation-only hinge pockets reserve BOTH parked leaf sides. This does not
    # remove collisions, change body size, or declare a blocked route passed.
    # Closed leaves still use host interaction; open leaves must fit this envelope.
    for p in d.portals:
        if p.kind != "door":
            continue
        var body := StaticBody3D.new()
        body.name = "NavDoorPocket_"+p.id
        body.collision_layer = 1024
        body.collision_mask = 0
        nav.add_child(body)
        var cs := CollisionShape3D.new()
        var box := BoxShape3D.new()
        var width := float(p.width)
        var c := v(p.center)
        if p.axis == "x":
            box.size = Vector3(.48,2.25,width*2+.18)
            body.position = c+Vector3(-width*.5-.08,1.125,0)
        else:
            box.size = Vector3(width*2+.18,2.25,.48)
            body.position = c+Vector3(0,1.125,-width*.5-.08)
        cs.shape = box
        body.add_child(cs)
    # Dispatch shutter is a visibly CLOSED loading door, not a hidden opening.
    shape_box(nav,Vector3(3.4,4,.08),Vector3(5.5,2,10.15),"grey_steel")
    for y in range(1,20):
        shape_box(root,Vector3(3.4,.025,.025),Vector3(5.5,y*.2,10.21),"metal_dark",false)
    _dressing(root)
    _lighting(root)
    var cover_holder := Node3D.new()
    cover_holder.name = "CoverPoints"
    root.add_child(cover_holder)
    # Only concrete column backed positions; cardboard is NOT certified cover.
    for pair in [[Vector3(-16,0,-1.25),Vector3(0,0,-1)],[Vector3(-8,0,-1.25),Vector3(0,0,-1)],[Vector3(0,0,-1.25),Vector3(0,0,-1)],[Vector3(8,0,7.25),Vector3(0,0,1)]]:
        var cp := Marker3D.new()
        cover_holder.add_child(cp)
        cp.position = pair[0]
        cp.set_meta("normal",pair[1])
        cp.add_to_group("cover_points")
    root.set_meta("depot_visual_batch",batch_static_visuals(root))
    return d

static func _prop(parent: Node3D, p: Dictionary, recipe: Dictionary) -> void:
    var n := Node3D.new()
    n.name = p.id
    parent.add_child(n)
    n.position = v(p.position)
    n.rotation.y = float(p.yaw)
    n.set_meta("asset_kind",p.kind)
    n.set_meta("asset_source","asset-library recipes; host static geometry")
    for part in recipe.parts:
        var key := String(part.get("mat","metal"))
        var surface := "wood" if key in ["wood","wood_light","wood_dark","cardboard"] else "metal"
        if p.kind in ["column","security_bollard"]:
            surface = "concrete"
        var pos := v(part.pos)
        if part.has("box"):
            var size := v(part.box)
            var collision: bool = size.y > .03 and p.kind != "monitor"
            shape_box(n,size,pos,key,collision,surface)
        elif part.has("cyl"):
            var mi := MeshInstance3D.new()
            var cy := CylinderMesh.new()
            cy.top_radius = float(part.cyl[0])
            cy.bottom_radius = float(part.cyl[0])
            cy.height = float(part.cyl[1])
            cy.radial_segments = 16
            mi.mesh = cy
            mi.material_override = material(key)
            n.add_child(mi)
            mi.position = pos
            var body := StaticBody3D.new()
            body.collision_layer = 1
            body.collision_mask = 0
            body.set_meta("material",surface)
            body.set_meta("pen_mat",surface)
            n.add_child(body)
            body.position = pos
            var cs := CollisionShape3D.new()
            var sh := CylinderShape3D.new()
            sh.radius = cy.top_radius
            sh.height = cy.height
            cs.shape = sh
            body.add_child(cs)
    # Source cupboard doors are fixed shut in this map. No foreign interaction script.
    for door in recipe.get("doors",[]):
        var sz := v(door.size)
        var hp := v(door.hinge)
        var sign_x := 1.0 if hp.x < 0 else -1.0
        shape_box(n,sz,hp+Vector3(sign_x*sz.x*.5,sz.y*.5,0),String(door.mat),true,"metal")

static func _entry_mark(root: Node3D,p: Dictionary) -> void:
    var pos := v(p.center)
    var yaw := 0.0 if p.axis=="x" else -PI*.5
    label(root,String(p.id).trim_prefix("entry_").to_upper(),pos+Vector3(0,2.6,.22),yaw,42)

static func _dressing(root: Node3D) -> void:
    for row in [["01  RECEIVING",Vector3(-13,3.85,9.8),PI],["03  PALLET STORAGE",Vector3(-4,4.4,-13.8),0.0],["04  PICK & PACK",Vector3(-9,2.8,2.85),PI],["05  RETURNS",Vector3(5,2.8,2.85),PI],["06  DISPATCH",Vector3(5.5,4.6,9.8),PI]]:
        label(root,row[0],row[1],row[2],45)
    for z in range(-12,10,2):
        shape_box(root,Vector3(.07,.008,1),Vector3(11.6,.006,z),"cable_yellow",false)
    for x in range(-17,10,2):
        shape_box(root,Vector3(1,.008,.08),Vector3(x,.006,11.2),"cable_yellow",false)
    for i in range(6):
        label(root,"B-%02d"%(i+1),Vector3([-14.2,-11.5,-5.7,-3,2.8,5.5][i],2.9,-10.25),0,24)

static func _lighting(root: Node3D) -> void:
    var world := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color("192c3a")
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color("8b9ea5")
    env.ambient_light_energy = .48
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    world.environment = env
    root.add_child(world)
    var sun := DirectionalLight3D.new()
    sun.light_color = Color("b7c9d3")
    sun.light_energy = .35
    sun.shadow_enabled = true
    root.add_child(sun)
    sun.rotation_degrees = Vector3(-48,-30,0)
    for x in [-13.0,-4.0,5.0]:
        for z in [-10.0,-1.0,7.0]:
            shape_box(root,Vector3(1.5,.08,.35),Vector3(x,5.7,z),"light_panel",false)
            var light := OmniLight3D.new()
            light.position = Vector3(x,5.45,z)
            light.light_color = Color("e3dec1") if z>0 else Color("c6dade")
            light.light_energy = 1.5
            light.omni_range = 10
            # Three omni shadow lights, plus one sun; other points restricted range.
            light.shadow_enabled = x == -4.0
            root.add_child(light)
    for z in [-11.0,-5.0,1.0,7.0]:
        var light := OmniLight3D.new()
        light.position = Vector3(15.3,2.8,z)
        light.light_color = Color("e9d6a4")
        light.light_energy = 1.1
        light.omni_range = 4.5
        root.add_child(light)
        shape_box(root,Vector3(.9,.05,.25),Vector3(15.3,3.1,z),"light_panel",false)
    for z in [-11.0,-5.0,1.0,7.0]:
        shape_box(root,Vector3(.3,.05,1.2),Vector3(11.6,3.1,z),"light_panel",false)
        var corridor_light := OmniLight3D.new()
        corridor_light.position = Vector3(11.6,2.8,z)
        corridor_light.light_energy = .85
        corridor_light.light_color = Color("c7d6d1")
        corridor_light.omni_range = 4.5
        root.add_child(corridor_light)
    for door_sign in [["OFFICE",-11.0],["RECORDS",-5.0],["BREAK",1.0],["UTILITY",5.5]]:
        label(root,door_sign[0],Vector3(13.04,2.65,float(door_sign[1])),-PI*.5,20)
    label(root,"NORTH DEPOT / 02",Vector3(-5,5.2,10.18),0,65)

static func bake(root: Node3D) -> void:
    var nav := root.get_meta("nav_region") as NavigationRegion3D
    nav.bake_navigation_mesh(true)

static func wait_ready(root: Node3D, timeout_seconds: float = 30.0) -> bool:
    var nav := root.get_meta("nav_region") as NavigationRegion3D
    var until := Time.get_ticks_msec()+int(timeout_seconds*1000)
    while Time.get_ticks_msec()<until:
        await root.get_tree().physics_frame
        if not nav.is_baking() and nav.navigation_mesh.get_polygon_count()>0 and NavigationServer3D.region_get_iteration_id(nav.get_rid())>0:
            var p := NavigationServer3D.map_get_closest_point(root.get_world_3d().navigation_map,Vector3(-13,0,21))
            if Vector2(p.x+13,p.z-21).length()<.15 and absf(p.y)<.3:
                root.set_meta("depot_navigation_ready",true)
                return true
    push_error("DEPOT navigation readiness timeout")
    return false

static func audit_structural_cover(root: Node3D) -> Dictionary:
    # Existing Cover.ensure_surveyed accepts measured per-point metadata first.
    # Measure our actual column collider; never forge a FurnitureKit spec/dimension.
    var result := {"points":0,"usable":0}
    var space := root.get_world_3d().direct_space_state
    for cp in root.get_tree().get_nodes_in_group("cover_points"):
        if not root.is_ancestor_of(cp):
            continue
        result.points += 1
        var normal: Vector3 = cp.get_meta("normal")
        var origin: Vector3 = cp.global_position+Vector3(0,1.4,0)
        var query := PhysicsRayQueryParameters3D.create(origin,origin+normal*2.0,1)
        var hit := space.intersect_ray(query)
        var usable := false
        var height := 0.0
        var blocker := 0
        if not hit.is_empty() and hit.collider is StaticBody3D:
            var body := hit.collider as StaticBody3D
            if body.get_parent().get_meta("asset_kind","")=="column":
                for child in body.get_children():
                    if child is CollisionShape3D and child.shape is BoxShape3D:
                        height = child.global_position.y+child.shape.size.y*.5-cp.global_position.y
                        usable = height>=1.47 and body.get_meta("pen_mat","")=="concrete"
                        blocker = body.get_instance_id()
        cp.set_meta("usable",usable)
        cp.set_meta("block_h",height)
        cp.set_meta("blocker",blocker)
        cp.set_meta("block_key","depot_concrete_column" if usable else "")
        cp.set_meta("depot_cover_measurement","physical column ray + collision top; not kit spec")
        if usable:
            result.usable += 1
    return result


static func batch_static_visuals(root: Node3D) -> Dictionary:
    # Chunked material batching: static visuals only, separate colliders unchanged.
    # Doors/characters/Label3D stay independent. 12m chunks preserve local culling.
    var groups: Dictionary = {}
    var originals: Array = []
    var doors := root.get_node("Doors")
    for node in root.find_children("*","MeshInstance3D",true,false):
        var mi := node as MeshInstance3D
        if doors.is_ancestor_of(mi) or mi.mesh==null or mi.material_override==null:
            continue
        var local := root.global_transform.affine_inverse()*mi.global_transform
        var pos := local.origin
        var key := "%d:%d:%d" % [floori(pos.x/12.0),floori(pos.z/12.0),mi.material_override.get_instance_id()]
        if not groups.has(key):
            var tool := SurfaceTool.new()
            tool.begin(Mesh.PRIMITIVE_TRIANGLES)
            groups[key] = {"tool":tool,"material":mi.material_override}
        var tool: SurfaceTool = groups[key].tool
        for surface in mi.mesh.get_surface_count():
            tool.append_from(mi.mesh,surface,local)
        originals.append(mi)
    var holder := Node3D.new()
    holder.name = "StaticVisualBatches"
    root.add_child(holder)
    for key in groups:
        var mi := MeshInstance3D.new()
        mi.mesh = groups[key].tool.commit()
        mi.material_override = groups[key].material
        holder.add_child(mi)
    for mi in originals:
        mi.free()
    return {"before":originals.size(),"after":groups.size(),"chunk_metres":12,"collision_changed":false}
