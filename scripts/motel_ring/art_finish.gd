extends RefCounted
## Authored finish pass. Existing geometry/collision/door leaves remain authoritative.
const ShaderFile=preload("res://assets/motel_ring/finish.gdshader")
const ScanShader=preload("res://assets/motel_ring/finish_scan.gdshader")
const SharedSurfaces=preload("res://scripts/world/materials/realistic_surfaces.gd")
const PlanterVisual=preload("res://scripts/motel_ring/planter_visual.gd")
# Preserve the authored palette and tile layout; only these three finish
# roles gain a scan. No extra geometry is generated.
const SCAN_ROLES := {
    0: ["plaster",Vector3(.680,.654,.629),1.0,.55,.30],
    2: ["fabric",Vector3(.465,.476,.485),.24,.60,.35],
    3: ["concrete",Vector3(.312,.306,.241),1.2,.48,.42],
}
static func surface(color:String,kind:int=0,module:float=.6,band:bool=false)->ShaderMaterial:
    var m:=ShaderMaterial.new();m.shader=ShaderFile
    m.set_shader_parameter("base_color",Color(color));m.set_shader_parameter("lower_color",Color("405b55"))
    m.set_shader_parameter("finish_kind",kind);m.set_shader_parameter("module",module);m.set_shader_parameter("wall_band",band)
    if OS.get_environment("CQB_MOTEL_SCAN_FINISH")!="0" and SCAN_ROLES.has(kind):
        var role: Array = SCAN_ROLES[kind]
        var maps: Array = SharedSurfaces.texture_set(role[0])
        var plaster: Array = maps if kind==0 else SharedSurfaces.texture_set("plaster")
        if maps.size()==3 and plaster.size()==3 and not maps.has(null) and not plaster.has(null):
            m.shader=ScanShader
            m.set_shader_parameter("base_color",Color(color));m.set_shader_parameter("lower_color",Color("405b55"))
            m.set_shader_parameter("finish_kind",kind);m.set_shader_parameter("module",module);m.set_shader_parameter("wall_band",band)
            for i in 3:
                var channel: String = ["albedo","normal","orm"][i]
                m.set_shader_parameter("scan_"+channel,maps[i])
                m.set_shader_parameter("plaster_"+channel,plaster[i])
            m.set_shader_parameter("scan_mean",role[1])
            m.set_shader_parameter("scan_metres",role[2])
            m.set_shader_parameter("scan_strength",role[3])
            m.set_shader_parameter("normal_strength",role[4])
    return m
static func box(w:Node3D,id:String,at:Vector3,size:Vector3,material:Material,floor:String)->MeshInstance3D:
    var n:=MeshInstance3D.new();n.name=id;var mesh:=BoxMesh.new();mesh.size=size;n.mesh=mesh;n.position=at;n.material_override=material
    w.add_child(n);w.floor_tags[n]=floor;n.set_meta("motel_finish",true);return n
static func sign_at(w:Node3D,at:Vector3,text:String,floor:String,yaw:float=0.0,width:float=1.25)->void:
    var board:=box(w,"Wayfinding",at,Vector3(width,.25,.018),w.mat("233e3c"),floor);board.rotation.y=yaw
    var label:=Label3D.new();label.text=text;label.font_size=36;label.pixel_size=.0038;label.outline_size=0;label.modulate=Color("eee4ce")
    label.position=at+Vector3(sin(yaw),0,cos(yaw))*.012;label.rotation.y=yaw
    w.add_child(label);w.floor_tags[label]=floor;label.set_meta("motel_sign",true)
static func apply_structure(w:Node3D)->int:
    var room_map:Dictionary={}
    for r in w.level.rooms:room_map[r.id]=r
    var body:Node=w.structure.get_node("Structure")
    var wall_in:=surface("d6ceba",0,.6,true);var wall_out:=surface("c5bfa8",0,.6,true)
    for row in w.geo.walls:
        var n:=body.get_node_or_null(NodePath(String(row.id).replace(".","_"))) as MeshInstance3D
        if n!=null and row.part!="rail":n.material_override=wall_out if row.exterior else wall_in
    var mats:Dictionary={"guest_room":surface("655c50",2),"guest_alcove":surface("655c50",2),"bathroom":surface("c3c5b7",1,.25),"corridor":surface("a6a28f",1,.6),"lobby":surface("afa18a",1,.6),"office":surface("827461",2),"dining":surface("afa18a",1,.6),"service":surface("a4a59c",1,.4),"courtyard":surface("969f91",1,.8),"street":surface("747d78",3,2.0)}
    var exterior:=surface("a3a69a",3,1.2)
    for row in w.geo.slabs:
        if row.get("roof",false):continue
        var n:=body.get_node_or_null(NodePath(String(row.id).replace(".","_"))) as MeshInstance3D
        var purpose:String=room_map.get(row.get("room",""),{}).get("purpose","")
        if n!=null:
            if mats.has(purpose):n.material_override=mats[purpose]
            if row.get("outdoor",false) and purpose=="corridor":n.material_override=exterior
    return mats.size()+2

static func apply_planters(w:Node3D)->int:
    # Prefer catalog-verified rooted plants, with the existing look as fallback.
    var planters:=0
    var trimmed_meshes: Dictionary={} # only this cosmetic build pass owns the cache
    for id in w.props.by_id:
        if not String(id).begins_with("court.planter"):continue
        var n:Node3D=w.props.by_id[id]
        if PlanterVisual.install(n,String(id),trimmed_meshes):
            planters+=1
            continue
        for child in n.get_children():
            if child is MeshInstance3D:
                var source:=child.mesh as ArrayMesh
                if source!=null:
                    var mesh:=source.duplicate() as ArrayMesh
                    for i in mesh.get_surface_count():
                        var old:=mesh.surface_get_material(i) as StandardMaterial3D
                        if old!=null and old.albedo_color.b>old.albedo_color.r and old.albedo_color.r<.3:mesh.surface_set_material(i,w.mat("3b5740"))
                    child.mesh=mesh
        # Foliage fits within the already-authored planter silhouette; cosmetic, not cover.
        for k in 5:
            var leaf:=MeshInstance3D.new();var mesh:=SphereMesh.new();mesh.radius=.22;mesh.height=.42;mesh.radial_segments=10;mesh.rings=5
            leaf.mesh=mesh;leaf.material_override=w.mat("536a45" if k%2==0 else "364d38")
            leaf.position=Vector3(-.55+k*.25,1.64+sin(k*1.7)*.10,sin(k*2.4)*.24);n.add_child(leaf)
        planters+=1
    return planters

static func apply(w:Node3D)->Dictionary:
    var finish_surfaces:=apply_structure(w)
    var planters:=apply_planters(w)
    # Signs sit flush on actual wall faces, never across an opening or a path.
    for fid in ["f1","f2"]:
        var y:=0.0 if fid=="f1" else 3.3
        sign_at(w,Vector3(4.8,y+2.3,7.29),"OFFICE" if fid=="f1" else "208 — 210",fid,0,1.45)
        sign_at(w,Vector3(-10.52,y+2.3,-3.2),"STAIRS ↑" if fid=="f1" else "STAIRS ↓",fid,PI/2,1.25)
        sign_at(w,Vector3(10.52,y+2.3,-8.7),"EXIT / STAIRS",fid,-PI/2,1.55)
        sign_at(w,Vector3(12.1,y+2.25,1.04),"LOUNGE",fid,0,1.25)
        # Exterior downlights. Limit range and shadow count; do not light the entire site from each lamp.
        for side in [-1,1]:
            for x in [-10.0,0.0,10.0]:
                # South ground-floor center lamp intersected the branding board.
                # Move only this cosmetic fixture along the same solid wall.
                var lamp_x:float=3.0 if fid=="f1" and side==1 and x==0.0 else x
                var pos:=Vector3(lamp_x,y+2.5,side*13.14)
                box(w,"Sconce",pos,Vector3(.20,.32,.12),w.mat("334a47"),fid).set_meta("motel_sconce",true)
                var light:=OmniLight3D.new();light.position=pos+Vector3(0,-.12,side*.18);light.omni_range=3.4;light.light_energy=.28;light.light_color=Color("ffd5a0")
                w.add_child(light);w.floor_tags[light]=fid
    sign_at(w,Vector3(-3.0,2.25,13.12),"RECEPTION →","f1",0,1.8)
    sign_at(w,Vector3(8.4,2.25,13.12),"SERVICE","f1",0,1.35)
    # Parking/arrival cues are flat paint only: no new collision or nav geometry.
    var paint:Material=w.mat("d8d0ae")
    for x in [-12.0,-8.5,8.5,12.0]:box(w,"ParkingPaint",Vector3(x,.012,17.4),Vector3(.07,.012,2.0),paint,"f1")
    # Gutters under roof edge, inside the existing solid wall envelope (no new collision).
    for z in [-13.08,13.08]:box(w,"Gutter",Vector3(0,6.36,z),Vector3(32.1,.10,.08),w.mat("364a48"),"f2")
    return {"finish_surfaces":finish_surfaces,"planters_refinished":planters,"wayfinding_signs":get_sign_count(w)}
static func get_sign_count(w:Node)->int:
    var count:=0
    for child in w.get_children():
        if child.has_meta("motel_sign"):count+=1
    return count
