extends SceneTree
## Authoring only; never sampled or built on the player's render thread.
## Import the project, then run --headless --script res://tools/art/bake_garden_canopy.gd.
## A single existing output-directory argument writes comparison banks elsewhere.
const SOURCE:="res://assets/environment/villa_living/garden_tree.gltf"
const BANK:="res://assets/environment/villa_garden_breeze/"
const SURFACES:={"garden_tree__VL_Leaf":[130,"dark.res"],"garden_tree__VL_LeafLight":[66,"light.res"]}
const MAX_ANGLE:=.128
func _initialize()->void:
    var out:=BANK
    var args:=OS.get_cmdline_user_args()
    if args.size()==1:out=args[0]
    elif not args.is_empty():quit(1);return
    var scene:=(load(SOURCE) as PackedScene).instantiate()
    var success:=true
    for key:String in SURFACES:
        var src:Mesh=scene.get_node(key).mesh
        var value:=_build(src,SURFACES[key][0])
        if value==null:success=false;break
        var target:=out.path_join(SURFACES[key][1])
        var saved:=ResourceSaver.save(value,target,ResourceSaver.FLAG_COMPRESS|ResourceSaver.FLAG_OMIT_EDITOR_PROPERTIES)
        print("GARDEN_BANK ",key," saved=",error_string(saved)," vertices=",src.surface_get_array_len(0))
        if saved!=OK:success=false;break
    scene.free()
    quit(int(not success))

static func _parent(roots:PackedInt32Array,i:int)->int:
    while i!=roots[i]:i=roots[i]
    return i

static func _source_lods(source:Mesh)->Dictionary:
    # Preserve the imported reduced index buffers, not just the highest-detail
    # triangles. The public RenderingServer surface stores compact 16/32-bit indices.
    var surface:=RenderingServer.mesh_get_surface(source.get_rid(),0)
    var count:int=surface.get("vertex_count",0)
    var stride:=2 if count<=65536 else 4
    var lods:={}
    for entry:Dictionary in surface.get("lods",[]):
        var raw:PackedByteArray=entry.get("index_data",PackedByteArray())
        if raw.is_empty() or raw.size()%(3*stride)!=0:return {}
        var ids:=PackedInt32Array();ids.resize(raw.size()/stride)
        for i in ids.size():
            var value:=raw.decode_u16(i*stride) if stride==2 else raw.decode_u32(i*stride)
            if value<0 or value>=count:return {}
            ids[i]=value
        var threshold:float=entry.get("edge_length",0)
        if threshold<=0:return {}
        lods[threshold]=ids
    return lods

static func _build(source:Mesh,expected:int)->ArrayMesh:
    if source.get_surface_count()!=1:return null
    var a:=source.surface_get_arrays(0)
    var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var normals:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
    var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV];var tangent:PackedFloat32Array=a[Mesh.ARRAY_TANGENT]
    var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
    if v.size()!=uv.size() or v.size()!=normals.size() or tangent.size()!=4*v.size() or ix.size()!=expected*28*3:return null
    var roots:=PackedInt32Array();roots.resize(v.size())
    for i in v.size():roots[i]=i
    for i in range(0,ix.size(),3):
        var node:=_parent(roots,ix[i])
        roots[_parent(roots,ix[i+1])]=node;roots[_parent(roots,ix[i+2])]=node
    var groups:={}
    for i in v.size():
        var id:=_parent(roots,i)
        if not groups.has(id):groups[id]=[]
        groups[id].append(i)
    if groups.size()!=expected:return null
    var targets:Array[Array]=[]
    for field in [Vector3.RIGHT,Vector3.LEFT,Vector3.BACK,Vector3.FORWARD]:
        var dst:=v.duplicate();var ns:=normals.duplicate();var ts:=tangent.duplicate()
        for blade:Array in groups.values():
            var anchor:=Vector3.ZERO;var tip:=Vector3.ZERO;var bases:=0;var ends:=0
            for i:int in blade:
                if uv[i].y>.999:anchor+=v[i];bases+=1
                if uv[i].y<.001:tip+=v[i];ends+=1
            if bases==0 or ends==0:return null
            anchor/=float(bases);tip/=float(ends)
            var length_axis:=tip-anchor
            if length_axis.length_squared()<.009:return null
            var gradient:=length_axis/length_axis.length_squared()
            var axle:=length_axis.normalized().cross(field)
            var exposure:=axle.length()
            if exposure<.00001:continue
            axle/=exposure
            var stiffness:=.78+.17*sin(anchor.x*5.7+anchor.y*2.4-anchor.z*4.1)
            var peak:=MAX_ANGLE*exposure*stiffness
            for i:int in blade:
                var s:=clampf(1.0-uv[i].y,0.0,1.0)
                if s<.00001:continue
                var theta:=peak*s*s*(3-2*s)
                var rot:=Basis(axle,theta)
                var radial:=rot*(v[i]-anchor)
                dst[i]=anchor+radial
                # F(p)=a+R(theta(s))*(p-a), s=(p-a)·gradient. Transform
                # the full authored tangent plane, not only the vertex position.
                var rate:=axle.cross(radial)*(peak*6*s*(1-s))
                var jac:=Basis(rot.x+rate*gradient.x,rot.y+rate*gradient.y,rot.z+rate*gradient.z)
                var n:=(jac.inverse().transposed()*normals[i]).normalized()
                var t:=jac*Vector3(tangent[i*4],tangent[i*4+1],tangent[i*4+2])
                t=(t-n*n.dot(t)).normalized()
                ns[i]=n;ts[i*4]=t.x;ts[i*4+1]=t.y;ts[i*4+2]=t.z
        var shape:=[];shape.resize(Mesh.ARRAY_MAX);shape[Mesh.ARRAY_VERTEX]=dst;shape[Mesh.ARRAY_NORMAL]=ns;shape[Mesh.ARRAY_TANGENT]=ts
        targets.append(shape)
    var finished:=ArrayMesh.new();finished.resource_name="VillaOutdoorBladeBreeze"
    finished.blend_shape_mode=Mesh.BLEND_SHAPE_MODE_NORMALIZED
    for name_ in [&"GustEast",&"GustWest",&"GustNorth",&"GustSouth"]:finished.add_blend_shape(name_)
    var lods:=_source_lods(source)
    # Both verified real leaf batches contain one reduced level. On an
    # incompatible import, keep the original rather than discarding its LOD.
    if lods.size()!=1:return null
    finished.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,targets,lods)
    # The runtime binds the live source and its real per-instance override.
    # Do not embed, duplicate or serialize imported materials in the shape bank.
    # Maximum native blade length is .221 m; all four stored basis bounds
    # and all convex combinations fit regardless of current animation clock.
    finished.custom_aabb=source.get_aabb().grow(.032)
    return finished
