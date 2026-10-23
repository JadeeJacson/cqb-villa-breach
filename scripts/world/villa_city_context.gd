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
static func error(data: Dictionary) -> String:
    if data.get("version") != 1 or data.get("non_playable") != true: return "invalid_context_version"
    if data.get("axis") != "Y-up,-Z-north" or not data.get("buildings") is Array: return "invalid_context_axes"
    var seen: Dictionary = {}
    for row in data.buildings:
        if not row is Dictionary or seen.has(row.get("id")): return "invalid_context_id"
        if not row.get("ring") is Array or row.ring.size() < 3: return "invalid_context_polygon"
        if not row.get("material") is String or not data.materials.has(row.material): return "missing_context_material"
        if not row.get("bottom") is float and not row.get("bottom") is int: return "invalid_context_height"
        if not row.get("top") is float and not row.get("top") is int: return "invalid_context_height"
        if row.top <= row.bottom: return "invalid_context_height"
        for p in row.ring:
            if not p is Array or p.size() != 2: return "invalid_context_point"
            if not (p[0] is float or p[0] is int) or not (p[1] is float or p[1] is int): return "invalid_context_point"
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
        [Vector3(-2,.525,spec.front_z),Vector3(4.2,1.05,.08)],
        [Vector3(spec.x_min,.525,9.2),Vector3(.08,1.05,2.2)],
        [Vector3(spec.x_max,.525,9.2),Vector3(.08,1.05,2.2)]]
    var metal := _simple(Color("424a4d"))
    for i in rows.size():
        var at: Vector3=rows[i][0]
        var size: Vector3=rows[i][1]
        var body := StaticBody3D.new()
        body.name="FrontageSafetyRail_%d"%i
        body.position=at
        body.collision_layer=1
        body.collision_mask=0
        parent.add_child(body)
        var shape := CollisionShape3D.new()
        var box := BoxShape3D.new()
        box.size=size
        shape.shape=box
        body.add_child(shape)
        # Three rails have matching visible posts and bars; not invisible map walls.
        for y in [-.35,.0,.46]:
            _visual_box(body,"HorizontalRail",Vector3(0,y,0),Vector3(size.x,.045,size.z),metal)
        var span: float=maxf(size.x,size.z)
        for post in range(int(ceil(span/.5))+1):
            var t: float=float(post)/ceil(span/.5)-.5
            var pos:=Vector3(size.x*t,0,0) if size.x>size.z else Vector3(0,0,size.z*t)
            _visual_box(body,"Upright",pos,Vector3(.04,1.05,.04),metal)
    return rows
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
    for row in spec.buildings: _prism(groups[row.material],row.ring,float(row.bottom),float(row.top))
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
    if triangles>int(spec.limits.max_background_triangles) or batches>int(spec.limits.max_background_batches):
        root.free()
        return {"ok":false,"error":"context_budget_exceeded"}
    parent.add_child(root)
    return {"ok":true,"root":root,"triangles":triangles,"batches":batches,"lights":lights,"materials":materials,
        "boundary":boundary,"new_collision":3,"new_navigation":0,"playable_area_delta":0.0,"source_seed":int(spec.seed)}
