extends RefCounted
## Two existing wall clocks share one original dial and one layered set of hands.
## All measurements are relative to the dial radius. The room mount and outer
## cases belong to each caller. No collider, light, input or wall-clock polling here.
const ClockFx:=preload("res://scripts/props/prop_clock_fx.gd")
const DIAL:=preload("res://assets/environment/archive_clock/dial.png")
static var _paper:StandardMaterial3D
static var _graphite:StandardMaterial3D
static var _oxide:StandardMaterial3D
static var _brass:StandardMaterial3D
static var _disk:ArrayMesh
static var _hand_meshes:Array[ArrayMesh]=[]
static var _cap:CylinderMesh

static func _solid(label:String,color:Color,rough:float,metal:float)->StandardMaterial3D:
    var m:=StandardMaterial3D.new()
    m.resource_name=label;m.albedo_color=color;m.roughness=rough;m.metallic=metal
    return m

static func _materials()->void:
    if _paper!=null:return
    _paper=_solid("ArchiveClockPrintedStock",Color.WHITE,.87,0)
    _paper.albedo_texture=DIAL
    _paper.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
    _paper.texture_repeat=false
    _graphite=_solid("ArchiveClockGraphite",Color("25302e"),.49,.22)
    _oxide=_solid("ArchiveClockOxide",Color("a04c31"),.54,.17)
    _brass=_solid("ArchiveClockBoss",Color("b99a5e"),.39,.66)

static func _round_dial()->ArrayMesh:
    if _disk!=null:return _disk
    var v:=PackedVector3Array([Vector3.ZERO]);var n:=PackedVector3Array([Vector3.BACK])
    var uv:=PackedVector2Array([Vector2(.5,.5)]);var ids:=PackedInt32Array()
    const SEGMENTS:=64
    for i in SEGMENTS:
        var angle:=TAU*i/SEGMENTS
        var dir:=Vector2(sin(angle),cos(angle))
        v.append(Vector3(dir.x,dir.y,0));n.append(Vector3.BACK)
        uv.append(Vector2(.5+.5*dir.x,.5-.5*dir.y))
        ids.append_array([0,i+1,1+(i+1)%SEGMENTS])
    var data:=[];data.resize(Mesh.ARRAY_MAX)
    data[Mesh.ARRAY_VERTEX]=v;data[Mesh.ARRAY_NORMAL]=n;data[Mesh.ARRAY_TEX_UV]=uv;data[Mesh.ARRAY_INDEX]=ids
    _disk=ArrayMesh.new();_disk.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
    _disk.surface_set_material(0,_paper)
    return _disk

static func _tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,normal:Vector3)->void:
    var vertices:=[a,b,c] if (c-a).cross(b-a).dot(normal)>0 else [a,c,b]
    for p:Vector3 in vertices:
        st.set_normal(normal);st.add_vertex(p)

static func _solid_hand(outline:PackedVector2Array,depth:float,material:Material)->ArrayMesh:
    var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);st.set_material(material)
    var indices:=Geometry2D.triangulate_polygon(outline)
    var face:=PackedVector3Array();var back:=PackedVector3Array()
    for v in outline:
        face.append(Vector3(v.x,v.y,depth/2));back.append(Vector3(v.x,v.y,-depth/2))
    for i in range(0,indices.size(),3):
        var a:=indices[i];var b:=indices[i+1];var c:=indices[i+2]
        _tri(st,face[a],face[b],face[c],Vector3.BACK)
        _tri(st,back[a],back[b],back[c],Vector3.FORWARD)
    for i in outline.size():
        var j:=(i+1)%outline.size();var d:=outline[j]-outline[i]
        var normal:=Vector3(d.y,-d.x,0).normalized()
        if Geometry2D.is_polygon_clockwise(outline):normal=-normal
        _tri(st,face[i],face[j],back[i],normal);_tri(st,back[i],face[j],back[j],normal)
    st.index();return st.commit()

static func _pointers()->void:
    if not _hand_meshes.is_empty():return
    # A broad hour spade, a narrow minute lance and a rust-red sweep with
    # a counterpoise. Coplanar hands used to flicker on top of one another.
    _hand_meshes.append(_solid_hand(PackedVector2Array([Vector2(-.028,-.09),Vector2(.028,-.09),Vector2(.028,.15),Vector2(.054,.22),Vector2(0,.56),Vector2(-.054,.22),Vector2(-.028,.15)]),.008,_graphite))
    _hand_meshes.append(_solid_hand(PackedVector2Array([Vector2(-.018,-.105),Vector2(.018,-.105),Vector2(.022,.38),Vector2(0,.785),Vector2(-.022,.38)]),.007,_graphite))
    _hand_meshes.append(_solid_hand(PackedVector2Array([Vector2(-.010,-.25),Vector2(.010,-.25),Vector2(.024,-.19),Vector2(.007,-.12),Vector2(.007,.78),Vector2(0,.87),Vector2(-.007,.78),Vector2(-.007,-.12),Vector2(-.024,-.19)]),.005,_oxide))
    _cap=CylinderMesh.new();_cap.radial_segments=20;_cap.rings=0
    _cap.top_radius=.045;_cap.bottom_radius=.045;_cap.height=.010;_cap.material=_brass

static func build(parent:Node3D,center:Vector3,radius:float,tick_sweep:=.10)->Node3D:
    _materials();_pointers()
    var unit:=Node3D.new();unit.name="ClockMovement";unit.position=center
    # Scale the static geometry, not the time base or the existing wall mount.
    unit.scale=Vector3.ONE*radius;parent.add_child(unit)
    var face:=MeshInstance3D.new();face.name="PrintedDial";face.mesh=_round_dial();unit.add_child(face)
    var hands:=Node3D.new();hands.name="Hands";unit.add_child(hands)
    var pointers:Array[Node3D]=[]
    for i in 3:
        var hand:=MeshInstance3D.new();hand.name=["Hour","Minute","Second"][i]
        hand.mesh=_hand_meshes[i];hand.position.z=[.012,.026,.038][i]
        hands.add_child(hand);pointers.append(hand)
    var pin:=MeshInstance3D.new();pin.name="HandBoss";pin.mesh=_cap
    pin.rotation.x=PI/2;pin.position.z=.053;unit.add_child(pin)
    var fx:=ClockFx.new();fx.name="ClockFx";fx.hour=pointers[0];fx.minute=pointers[1];fx.second=pointers[2]
    # Detached art previews start at the authored dial pose. If the parent is
    # already live, _enter_tree immediately replaces it with the shared time.
    fx.tick_sweep=tick_sweep;fx._apply_time(0);parent.add_child(fx)
    return unit
