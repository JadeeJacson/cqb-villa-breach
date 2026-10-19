extends RefCounted
## Remove whole disconnected legacy decorative garden components that invade supported M1 platforms.
## This is actual runtime fitting, not a photographer-only visibility override; shared asset files stay unchanged.
static func _find(parent: Array[int],id: int) -> int:
    var v:=id
    while parent[v]!=v:v=parent[v]
    return v
static func apply(s: Dictionary) -> Dictionary:
    var garden: Node3D=s.visual.get_node("garden")
    var zones: Array[AABB]=[]
    for room in s.definition.data.rooms:
        if not String(room.id).begins_with("exterior.") or room.floor!="1f":continue
        var b: Array=room.bounds
        zones.append(AABB(Vector3(b[0],-.03,b[2]),Vector3(b[1]-b[0],3.5,b[3]-b[2])))
    var removed:=0
    var kept:=0
    var altered:=0
    for visual in garden.find_children("*","MeshInstance3D",true,false):
        var output:=ArrayMesh.new()
        var changed:=false
        for surface in visual.mesh.get_surface_count():
            var a: Array=visual.mesh.surface_get_arrays(surface)
            var vertices: PackedVector3Array=a[Mesh.ARRAY_VERTEX]
            var indices: PackedInt32Array=a[Mesh.ARRAY_INDEX]
            if indices.is_empty():
                for i in vertices.size():indices.append(i)
            var parent: Array[int]=[]
            var names: Dictionary={}
            var welded: Array[int]=[]
            for vertex in vertices:
                var key:=str(vertex.snapped(Vector3.ONE*.00001))
                if not names.has(key):
                    names[key]=parent.size()
                    parent.append(parent.size())
                welded.append(names[key])
            for i in range(0,indices.size(),3):
                var base:=_find(parent,welded[indices[i]])
                for j in [1,2]:parent[_find(parent,welded[indices[i+j]])]=base
            var boxes: Dictionary={}
            for i in vertices.size():
                var id:=_find(parent,welded[i])
                var p: Vector3=visual.global_transform*vertices[i]
                if not boxes.has(id):boxes[id]=AABB(p,Vector3.ZERO)
                boxes[id]=boxes[id].expand(p)
            var discard: Dictionary={}
            for id in boxes:
                for zone in zones:
                    if zone.intersects(boxes[id]):
                        discard[id]=true
                        break
                if discard.has(id):removed+=1
                else:kept+=1
            var st:=SurfaceTool.new()
            st.begin(Mesh.PRIMITIVE_TRIANGLES)
            var emitted:=0
            for i in range(0,indices.size(),3):
                if discard.has(_find(parent,welded[indices[i]])):
                    changed=true
                    continue
                for j in 3:
                    var v: int=indices[i+j]
                    if a[Mesh.ARRAY_NORMAL]!=null and a[Mesh.ARRAY_NORMAL].size()>v:st.set_normal(a[Mesh.ARRAY_NORMAL][v])
                    if a[Mesh.ARRAY_TEX_UV]!=null and a[Mesh.ARRAY_TEX_UV].size()>v:st.set_uv(a[Mesh.ARRAY_TEX_UV][v])
                    st.add_vertex(vertices[v])
                    emitted+=1
            if emitted>0:
                if a[Mesh.ARRAY_TEX_UV]!=null and not a[Mesh.ARRAY_TEX_UV].is_empty():st.generate_tangents()
                st.commit(output)
                output.surface_set_material(output.get_surface_count()-1,visual.mesh.surface_get_material(surface))
        if changed:
            altered+=1
            if output.get_surface_count()==0:visual.visible=false
            else:visual.mesh=output
    return {"removed_decorative_components":removed,"kept_components":kept,"altered_material_meshes":altered,"platform_zones":zones.size()}
