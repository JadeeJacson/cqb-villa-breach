extends RefCounted
## Bounded visual city backdrop, generated offline by procedural-city.
## Never adds walkable street, navigation, AI, sky, exposure or save-state changes.
const SPEC := "res://data/levels/villa_city_context.json"
const SHADER := preload("res://assets/environment/villa_context/city_surface.gdshader")
const MODELS := {
    "bollard": preload("res://assets/environment/villa_context/floor_safety_bollard_real.gltf"),
    "planter": preload("res://assets/environment/villa_context/rectangular_planter_trough_real.gltf")
}
static func read() -> Dictionary:
    var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(SPEC))
    return value if value is Dictionary else {}
static func _number(value: Variant) -> bool:
    return (value is float or value is int) and is_finite(float(value))
static func _array(value: Variant, length: int) -> bool:
    if not value is Array or value.size()!=length:return false
    for part in value:
        if not _number(part):return false
    return true
static func error(data: Dictionary) -> String:
    if data.get("version") != 1 or data.get("non_playable") != true: return "invalid_context_version"
    if data.get("axis") != "Y-up,-Z-north" or not data.get("buildings") is Array: return "invalid_context_axes"
    for key in ["materials","boundary","limits"]:
        if not data.get(key) is Dictionary:return "missing_context_"+key
    for key in ["roads","sidewalks","lamps","asset_instances"]:
        if not data.get(key) is Array:return "missing_context_"+key
    for key in ["asphalt","sidewalk","grass","curb","marking_white","marking_yellow"]:
        if not data.materials.has(key):return "missing_context_material"
    for key in data.materials:
        var m: Variant=data.materials[key]
        if not m is Dictionary or not m.get("color") is String or not Color.html_is_valid(m.color):return "invalid_context_material"
        if m.has("win"):
            if not m.win is Dictionary or not m.win.get("color") is String or not Color.html_is_valid(m.win.color):return "invalid_context_windows"
            for field in ["floor_h","spacing","ratio"]:
                if not _number(m.win.get(field)) or m.win[field]<=0:return "invalid_context_windows"
    for key in ["roads","sidewalks"]:
        for row in data[key]:
            if not row is Dictionary or not _array(row.get("center"),3) or not _array(row.get("size"),3):return "invalid_context_surface"
            for dimension in row.size:
                if dimension<=0:return "invalid_context_surface"
    if data.lamps.size()!=6:return "invalid_context_lamps"
    for at in data.lamps:
        if not _array(at,3):return "invalid_context_lamps"
    for prop in data.asset_instances:
        if not prop is Dictionary or not MODELS.has(prop.get("kind")) or not _array(prop.get("position"),3):return "invalid_context_asset"
    for key in ["front_z","x_min","x_max","height"]:
        if not _number(data.boundary.get(key)):return "invalid_context_boundary"
    if not is_equal_approx(float(data.boundary.front_z),10.3) or not is_equal_approx(float(data.boundary.x_min),-4.05) or not is_equal_approx(float(data.boundary.x_max),.05) or not is_equal_approx(float(data.boundary.height),2.5):return "unsafe_context_boundary"
    for key in ["max_new_lights","max_background_triangles","max_background_batches"]:
        if not _number(data.limits.get(key)) or data.limits[key]<=0:return "invalid_context_budget"
    if data.limits.max_new_lights>2 or data.limits.max_background_triangles>45000 or data.limits.max_background_batches>50:return "unsafe_context_budget"
    var seen: Dictionary = {}
    for row in data.buildings:
        if not row is Dictionary or not row.get("id") is String or str(row.id).is_empty() or seen.has(row.get("id")): return "invalid_context_id"
        if not row.get("ring") is Array or row.ring.size() < 3: return "invalid_context_polygon"
        if not row.get("material") is String or not data.materials.has(row.material): return "missing_context_material"
        if not _number(row.get("bottom")): return "invalid_context_height"
        if not _number(row.get("top")): return "invalid_context_height"
        if row.top <= row.bottom: return "invalid_context_height"
        for p in row.ring:
            if not p is Array or p.size() != 2: return "invalid_context_point"
            if not _array(p,2): return "invalid_context_point"
        var polygon:=PackedVector2Array()
        for point in row.ring:polygon.append(Vector2(point[0],point[1]))
        if Geometry2D.triangulate_polygon(polygon).size()!=(polygon.size()-2)*3:return "invalid_context_polygon"
        seen[row.id] = true
    return "" if seen.size() >= 20 else "empty_context"
static func _vec(a: Array) -> Vector3: return Vector3(a[0],a[1],a[2])
static func _tri(st: SurfaceTool, a: Vector3,b: Vector3,c: Vector3,n: Vector3,ua: Vector2,ub: Vector2,uc: Vector2) -> void:
    var points: Array = [a,b,c]
    var uvs: Array = [ua,ub,uc]
    if (b-a).cross(c-a).dot(n) > 0:
        points = [a,c,b]
        uvs = [ua,uc,ub]
    for i in 3:
        st.set_normal(n)
        st.set_uv(uvs[i])
        st.add_vertex(points[i])
static func _prism(st: SurfaceTool, ring: Array, bottom: float, top: float) -> void:
    var poly := PackedVector2Array()
    for p in ring: poly.append(Vector2(p[0],p[1]))
    var indices := Geometry2D.triangulate_polygon(poly)
    for i in range(0,indices.size(),3):
        var a: Vector2 = poly[indices[i]]
        var b: Vector2 = poly[indices[i+1]]
        var c: Vector2 = poly[indices[i+2]]
        _tri(st,Vector3(a.x,top,a.y),Vector3(b.x,top,b.y),Vector3(c.x,top,c.y),Vector3.UP,a,b,c)
    var along := 0.0
    var clockwise := Geometry2D.is_polygon_clockwise(poly)
    for i in poly.size():
        var a: Vector2 = poly[i]
        var b: Vector2 = poly[(i+1)%poly.size()]
        var length: float = a.distance_to(b)
        var normal := Vector3(b.y-a.y,0,a.x-b.x).normalized()
        if clockwise: normal = -normal
        var p := Vector3(a.x,bottom,a.y)
        var q := Vector3(b.x,bottom,b.y)
        var r := Vector3(b.x,top,b.y)
        var s := Vector3(a.x,top,a.y)
        _tri(st,p,q,r,normal,Vector2(along,bottom),Vector2(along+length,bottom),Vector2(along+length,top))
        _tri(st,p,r,s,normal,Vector2(along,bottom),Vector2(along+length,top),Vector2(along,top))
        along += length
static func _box(st: SurfaceTool,center: Vector3,size: Vector3) -> void:
    var x: float = size.x*.5
    var z: float = size.z*.5
    _prism(st,[[center.x-x,center.z-z],[center.x+x,center.z-z],[center.x+x,center.z+z],[center.x-x,center.z+z]],center.y-size.y*.5,center.y+size.y*.5)
static func _foundation(row: Dictionary) -> AABB:
    # Only grounded building bases; upper tower segments/rooftop machinery get no pad.
    if not is_zero_approx(float(row.bottom)): return AABB()
    var low:=Vector2(INF,INF)
    var high:=Vector2(-INF,-INF)
    for point in row.ring:
        low=low.min(Vector2(point[0],point[1]))
        high=high.max(Vector2(point[0],point[1]))
    return AABB(Vector3(low.x-1,-7,low.y-1),Vector3(high.x-low.x+2,6.79,high.y-low.y+2))
static func _material(key: String,row: Dictionary) -> ShaderMaterial:
    var m := ShaderMaterial.new()
    m.resource_name = "VillaCity_"+key
    m.shader = SHADER
    m.set_shader_parameter("base_color",Color(row.color))
    m.set_shader_parameter("roughness_value",float(row.get("rough",.9)))
    m.set_shader_parameter("metal_value",float(row.get("metal",0)))
    m.set_shader_parameter("pavement",key in ["asphalt","sidewalk","curb"])
    if row.has("win"):
        m.set_shader_parameter("has_windows",true)
        m.set_shader_parameter("glass_color",Color(row.win.color))
        m.set_shader_parameter("floor_height",float(row.win.floor_h))
        m.set_shader_parameter("window_spacing",float(row.win.spacing))
        m.set_shader_parameter("window_ratio",float(row.win.ratio))
        m.set_shader_parameter("window_start",float(row.win.get("start",4.5 if key.begins_with("bldg_office") or key=="bldg_mall" else .8)))
    return m
static func _simple(color: Color, emission: bool=false) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color=color
    m.roughness=.8
    if emission:
        m.emission_enabled=true
        m.emission=color
        m.emission_energy_multiplier=1.5
    return m
static func _visual_box(parent: Node3D,id: String,at: Vector3,size: Vector3,mat: Material) -> MeshInstance3D:
    var mesh := MeshInstance3D.new()
    mesh.name=id
    mesh.set_meta("city_detail",true)
    var box := BoxMesh.new()
    box.size=size
    mesh.mesh=box
    mesh.position=at
    mesh.material_override=mat
    mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    parent.add_child(mesh)
    return mesh
static func _boundary(parent: Node3D,spec: Dictionary) -> Array:
    var rows: Array = [
        [Vector3(-2,spec.height*.5,spec.front_z),Vector3(4.2,spec.height,.08)],
        [Vector3(spec.x_min,spec.height*.5,9.2),Vector3(.08,spec.height,2.2)],
        [Vector3(spec.x_max,spec.height*.5,9.2),Vector3(.08,spec.height,2.2)]]
    var metal := _simple(Color("424a4d"))
    for i in rows.size():
        var at: Vector3=rows[i][0]
        var size: Vector3=rows[i][1]
        var body := StaticBody3D.new()
        body.name="FrontageSafetyRail_%d"%i
        body.position=at
        body.set_meta("blocks_mantle",true)
        body.collision_layer=1
        body.collision_mask=0
        parent.add_child(body)
        var shape := CollisionShape3D.new()
        var box := BoxShape3D.new()
        box.size=size
        shape.shape=box
        body.add_child(shape)
        # Three rails have matching visible posts and bars; not invisible map walls.
        # 2.5m open metal fence: above jump + mantle reach, with a truthful visible envelope.
        # Bars avoid the 0.98/1.62m eye heights so both stances retain street sightlines.
        for y in [.18,1.12,spec.height-.05]:
            _visual_box(body,"HorizontalRail",Vector3(0,y-spec.height*.5,0),Vector3(size.x,.012,size.z),metal)
        var span: float=maxf(size.x,size.z)
        for post in range(int(ceil(span/1.0))+1):
            var t: float=float(post)/ceil(span/1.0)-.5
            var pos:=Vector3(size.x*t,0,0) if size.x>size.z else Vector3(0,0,size.z*t)
            _visual_box(body,"Upright",pos,Vector3(.014,spec.height,.014),metal)
    return rows
static func _compact_details(root: Node3D) -> void:
    # Batch fixture rails and six lamps by material, retaining physical rail bodies.
    # Imported source assets keep their own meshes and original materials.
    var groups: Dictionary={}
    var remove: Array=[]
    for mesh in root.find_children("*","MeshInstance3D",true,false):
        if not mesh.has_meta("city_detail"): continue
        var material: Material=mesh.material_override
        if not groups.has(material):
            var surface:=SurfaceTool.new()
            surface.begin(Mesh.PRIMITIVE_TRIANGLES)
            groups[material]=surface
        var transform: Transform3D=mesh.transform
        if mesh.get_parent()!=root: transform=mesh.get_parent().transform*transform
        groups[material].append_from(mesh.mesh,0,transform)
        remove.append(mesh)
    for mesh in remove: mesh.free()
    var index:=0
    for material in groups:
        var mesh:=MeshInstance3D.new()
        mesh.name="StreetDetailBatch_%d"%index
        mesh.mesh=groups[material].commit()
        mesh.material_override=material
        mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        root.add_child(mesh)
        index+=1
static func metrics(root: Node3D) -> Dictionary:
    var result: Dictionary={"triangles":0,"batches":0}
    for mesh in root.find_children("*","MeshInstance3D",true,false):
        for surface in mesh.mesh.get_surface_count():
            var arrays: Array=mesh.mesh.surface_get_arrays(surface)
            var indices: Variant=arrays[Mesh.ARRAY_INDEX]
            var count: int=indices.size() if indices!=null and not indices.is_empty() else arrays[Mesh.ARRAY_VERTEX].size()
            result.triangles+=count/3
            result.batches+=1
    return result
static func apply(parent: Node3D) -> Dictionary:
    var spec := read()
    var problem := error(spec)
    if not problem.is_empty(): return {"ok":false,"error":problem}
    var root := Node3D.new()
    root.name="VillaStreetAndSkyline"
    root.set_meta("non_playable_context",true)
    # Build completely before attaching to the world, so failures cannot leave half a city.
    var groups: Dictionary={}
    var materials: Dictionary={}
    for key in spec.materials:
        var st := SurfaceTool.new()
        st.begin(Mesh.PRIMITIVE_TRIANGLES)
        groups[key]=st
        materials[key]=_material(key,spec.materials[key])
    for row in spec.buildings:
        _prism(groups[row.material],row.ring,float(row.bottom),float(row.top))
        var footing:=_foundation(row)
        if footing.has_volume():
            # Local visual-only ground skirts meet the existing valley, including side/rear blocks.
            # Never a slab under the villa/B1; all source building sites are outside the play area.
            _box(groups.grass,footing.get_center(),footing.size)
    for row in spec.roads: _box(groups.asphalt,_vec(row.center),_vec(row.size))
    for row in spec.sidewalks: _box(groups.sidewalk,_vec(row.center),_vec(row.size))
    # Background ground begins beyond the original 10.30m apron, never beneath B1.
    _box(groups.grass,Vector3(0,-.28,81),Vector3(210,.12,141.38))
    for z in [11.97,15.03,22.97,26.03]: _box(groups.curb,Vector3(0,-.02,z),Vector3(210,.12,.10))
    for x in range(-100,101,7): _box(groups.marking_yellow,Vector3(x,-.091,19),Vector3(3,.008,.10))
    for z in [15.35,22.65]: _box(groups.marking_white,Vector3(0,-.089,z),Vector3(210,.008,.10))
    # A side-street crossing, not a tempting route at the player's sealed entry.
    for x in range(34,41): _box(groups.marking_white,Vector3(x,-.085,19),Vector3(.45,.008,5.5))
    var triangles := 0
    var batches := 0
    for key in groups:
        var st: SurfaceTool=groups[key]
        var arrays := st.commit_to_arrays()
        if arrays[Mesh.ARRAY_VERTEX]==null or arrays[Mesh.ARRAY_VERTEX].is_empty(): continue
        triangles += arrays[Mesh.ARRAY_VERTEX].size()/3
        var mesh := ArrayMesh.new()
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
        var part := MeshInstance3D.new()
        part.name="CityBatch_"+key
        part.mesh=mesh
        part.material_override=materials[key]
        part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        root.add_child(part)
        batches+=1
    for row in spec.asset_instances:
        var prop: Node3D=MODELS[row.kind].instantiate()
        prop.name="Reused_"+row.kind
        prop.position=_vec(row.position)
        root.add_child(prop)
        for item in prop.find_children("*","MeshInstance3D",true,false):
            item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            var mesh: Mesh=item.mesh
            for i in mesh.get_surface_count():
                var arr: Array=mesh.surface_get_arrays(i)
                triangles+=(arr[Mesh.ARRAY_INDEX].size() if arr[Mesh.ARRAY_INDEX]!=null and not arr[Mesh.ARRAY_INDEX].is_empty() else arr[Mesh.ARRAY_VERTEX].size())/3
                batches+=1
    var pole := _simple(Color("454f59"))
    var diffuser := _simple(Color("f4dab0"),true)
    var lights: Array=[]
    for i in spec.lamps.size():
        var at: Vector3=_vec(spec.lamps[i])
        _visual_box(root,"StreetPole_%d"%i,at+Vector3(0,3,0),Vector3(.13,6,.13),pole)
        var dz:=1.2 if at.z<19 else -1.2
        _visual_box(root,"StreetArm_%d"%i,at+Vector3(0,5.9,dz*.5),Vector3(.10,.12,absf(dz)+.1),pole)
        _visual_box(root,"StreetDiffuser_%d"%i,at+Vector3(0,5.83,dz),Vector3(.40,.06,.65),diffuser)
        if i in [1,4]:
            var light:=SpotLight3D.new()
            light.name="StreetPractical_%d"%i
            light.position=at+Vector3(0,5.7,dz)
            light.rotation_degrees.x=-90
            light.light_color=Color("f4dab0")
            light.light_energy=2.2
            light.spot_range=8
            light.spot_angle=48
            light.shadow_enabled=false
            light.set_meta("base_shadow",false)
            light.set_meta("art_light_group","practical")
            root.add_child(light)
            lights.append(light)
    var boundary := _boundary(root,spec.boundary)
    _compact_details(root)
    var measured:=metrics(root)
    triangles=measured.triangles
    batches=measured.batches
    if lights.size()>int(spec.limits.max_new_lights) or triangles>int(spec.limits.max_background_triangles) or batches>int(spec.limits.max_background_batches):
        root.free()
        return {"ok":false,"error":"context_budget_exceeded: triangles=%d batches=%d"%[triangles,batches]}
    parent.add_child(root)
    return {"ok":true,"root":root,"triangles":triangles,"batches":batches,"lights":lights,"materials":materials,
        "boundary":boundary,"new_collision":3,"new_navigation":0,"playable_area_delta":0.0,"source_seed":int(spec.seed)}
