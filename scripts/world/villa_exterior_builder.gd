extends RefCounted
## Exterior finish pass on existing supported platforms only. No expanded yard or fake window apertures.
const Upper=preload("res://scripts/world/villa_upper_builder.gd")
const Outdoor=preload("res://scripts/world/villa_outdoor_kit.gd")
const Art=preload("res://scripts/world/villa_basement_dressing.gd")
const D=preload("res://scripts/world/level_definition.gd")
const SPEC="res://data/levels/villa_exterior_furniture_m1.json"
static func read() -> Dictionary:return JSON.parse_string(FileAccess.get_file_as_string(SPEC))
static func error(spec: Dictionary) -> String:
    if spec.get("stage")!="m1_exterior_furniture_1" or spec.get("version")!=1:return "unsupported_exterior_stage"
    for path in spec.get("base_sha256",{}):
        if spec.base_sha256[path]!=FileAccess.get_sha256("res://"+path):return "exterior_dependency_changed"
    var seen: Dictionary={}
    for row in spec.get("props",[]):
        if seen.has(row.get("id")) or not D._vec(row.get("position"),3) or not D._vec(row.get("size"),3):return "invalid_exterior_prop"
        if row.kind not in ["bench","planter","table"]:return "unsupported_exterior_furniture"
        for edge in row.size:
            if edge<=0:return "nonpositive_exterior_furniture"
        seen[row.id]=true
    return "" if seen.size()==10 else "exterior_requires10_props"
static func create(parent: Node3D) -> Dictionary:
    var spec:=read()
    var problem:=error(spec)
    if not problem.is_empty():return {"ok":false,"error":problem}
    var s: Dictionary=Upper.create(parent)
    if not s.ok:return s
    s["garden_fit"]=load("res://scripts/world/villa_garden_fit.gd").apply(s)
    var root:=Node3D.new()
    root.name="ExteriorFinishStage1"
    s.visual.add_child(root)
    var m: Dictionary=s.upper_materials.duplicate()
    m.soil=Art.mat(Color("302c22"))
    m.leaf=Art.mat(Color("385746"))
    m.leaf_light=Art.mat(Color("668060"))
    m.slate=Art.mat(Color("414a50"))
    m.stone=Art.mat(Color("a8a69c"))
    for row in spec.props:Outdoor.build(root,s.nav_region,row,m)
    for row in s.full_spec.geometry:
        var id: String=row.id
        if id.begins_with("Ceiling_upper_") or id.begins_with("Roof_"):
            var at:=D.vec3(row.center)
            at.y+=row.size[1]*.5+.004
            Art.cube(root,"RoofMembrane_"+id,at,Vector3(row.size[0]-.012,.008,row.size[2]-.012),m.slate)
            for i in range(1,int(row.size[0]/1.0)):
                var seam:=at+Vector3(-row.size[0]*.5+i,.006,0)
                Art.cube(root,"RoofSeam",seam,Vector3(.018,.004,row.size[2]-.03),m.metal)
        if id in ["W2_West_0","W2_North_0","W2_South_0","P2_TerraceSouth_0","P2_TerraceWest_0","PX_WestFence_0","PX_WestYardSouth_0"]:
            var at:=D.vec3(row.center)
            at.y+=row.size[1]*.5+.018
            Art.cube(root,"Coping_"+id,at,Vector3(row.size[0]+.035,.036,row.size[2]+.035),m.stone)
        if (id.begins_with("W1_StudyWest_") or id.begins_with("W1_StorageWest_")) and not "Head" in id:
            var at:=D.vec3(row.center)
            at.x=-8.121
            at.y=.15
            Art.cube(root,"WestPlinth_"+id,at,Vector3(.018,.30,row.size[2]-.012),m.stone)
    # Exterior stone stringcourse covers interior skirting that otherwise exposed a timber stripe outside.
    var bands: Array=[
        ["West",Vector3(-8.129,3.475,-2.8),Vector3(.026,.16,15.86),Vector3.LEFT],
        ["North",Vector3(-4.0,3.475,-10.729),Vector3(8.26,.16,.026),Vector3.FORWARD],
        ["South",Vector3(-4.0,3.475,5.129),Vector3(8.26,.16,.026),Vector3.BACK]]
    for band in bands:
        var mesh:=Art.cube(root,"FacadeCourse_"+band[0],band[1],band[2],m.stone)
        mesh.set_meta("wall_normal",band[3])
    # Actual west wall has continuous solid backing at both selected z coordinates.
    for z in [-10.1,-2.4]:
        var p:=Node3D.new()
        p.name="RainPipe_"+str(z).replace(".","_")
        p.position=Vector3(-8.17,0,z)
        root.add_child(p)
        Art.cyl(p,"Pipe",Vector3(0,3.3,0),.045,6.2,m.metal)
        for y in [.6,2.7,3.7,6.0]:
            Art.cube(p,"WallClamp",Vector3(.04,y,0),Vector3(.05,.04,.12),m.steel)
        Art.cube(p,"Outlet",Vector3(-.05,.22,0),Vector3(.13,.07,.09),m.metal)
    # Four explicitly budgeted exterior practicals; retain night environment and every old source.
    var fixtures: Array=[
        ["Courtyard",Vector3(-5.0,2.5,-5.87),0.0],
        ["Front",Vector3(-3.35,2.3,8.13),0.0],
        ["Rear",Vector3(4.8,2.3,-14.13),PI],
        ["Terrace",Vector3(.13,4.05,6.6),PI*.5]]
    var exterior_lights: Array=[]
    for f in fixtures:
        var mount:=Node3D.new()
        mount.name="ExteriorLamp_"+f[0]
        mount.position=f[1]
        mount.rotation.y=f[2]
        root.add_child(mount)
        Art.cube(mount,"Mount",Vector3.ZERO,Vector3(.22,.32,.025),m.metal)
        var glass:=Art.mat(Color("eedab4"))
        glass.emission_enabled=true
        glass.emission=Color("eedab4")
        glass.emission_energy_multiplier=.5
        Art.cube(mount,"Diffuser",Vector3(0,0,.035),Vector3(.16,.23,.04),glass)
        var light:=SpotLight3D.new()
        light.name="ExteriorPractical_"+f[0]
        light.position=mount.position+mount.basis.z*.15
        light.light_color=Color("eedab4")
        light.light_energy=.5 if f[0]=="Terrace" else 2.0
        light.spot_range=5.5
        light.spot_angle=65.0
        light.spot_attenuation=1.0
        light.shadow_enabled=true
        # R1-VIS-001: courtyard-only depth bias, isolated against normal/MSAA/shadow controls.
        # Retain occlusion, normal bias, intensity, geometry and every other light unchanged.
        if f[0]=="Courtyard":light.shadow_bias=.14
        light.set_meta("base_shadow",true)
        light.set_meta("art_light_group","practical")
        s.root.add_child(light)
        light.look_at(light.position+mount.basis.z*.65+Vector3.DOWN)
        exterior_lights.append(light)
    s["exterior_lights"]=exterior_lights
    s["exterior_spec"]=spec
    s["exterior_visual"]=root
    s["exterior_materials"]=m
    s["b1_stair_finish"]=preload("res://scripts/world/villa_stair_finish.gd").apply(s)
    s["platform_finish"]=preload("res://scripts/world/villa_platform_finish.gd").apply(s)
    s["portal_visual_finish"]=preload("res://scripts/world/villa_portal_visual_finish.gd").apply(s)
    s["door_hardware_finish"]=preload("res://scripts/world/villa_door_hardware_finish.gd").apply(s)
    s["luminaire_finish"]=preload("res://scripts/world/villa_luminaire_finish.gd").apply(s)
    s["site_context"]=preload("res://scripts/world/villa_site_context.gd").apply(s)
    if not s.site_context.ok:
        s.root.free()
        return {"ok":false,"error":s.site_context.error}
    s["visual_quality_lease"]=preload("res://scripts/world/villa_visual_quality.gd").apply(s.root)
    return s
static func bake(root: Node3D) -> Dictionary:return await Upper.bake(root)
