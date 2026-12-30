extends RefCounted
## Measured component furniture: chamfered joinery, seams and cylindrical fixtures.
## Physical parts share the same transforms/dimensions as visible parts, not one tall proxy box.
const Art=preload("res://scripts/world/villa_basement_dressing.gd")
static var cache: Dictionary={}
static func _face(st: SurfaceTool, points: Array, normal: Vector3) -> void:
    for i in range(1,points.size()-1):
        var a: Vector3=points[0]
        var b: Vector3=points[i]
        var c: Vector3=points[i+1]
        if (b-a).cross(c-a).dot(normal)>0:
            var swap:=b
            b=c
            c=swap
        for p in [a,b,c]:
            st.set_normal(normal)
            st.set_uv(Vector2(p.x+p.z,p.y))
            st.add_vertex(p)
static func bevel(size: Vector3, amount: float=.008) -> ArrayMesh:
    var indexed := OS.get_environment("CQB_VILLA_INDEXED_DETAILS")!="0"
    var key:=("indexed:" if indexed else "")+str(size)+str(amount)
    if cache.has(key):return cache[key]
    var h:=size*.5
    var b: float=minf(amount,minf(h.x,minf(h.y,h.z))*.4)
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for axis in 3:
        var a: int=(axis+1)%3
        var c: int=(axis+2)%3
        for sign in [-1.0,1.0]:
            var points: Array=[]
            for pair in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
                var p:=Vector3.ZERO
                p[axis]=h[axis]*sign
                p[a]=(h[a]-b)*pair.x
                p[c]=(h[c]-b)*pair.y
                points.append(p)
            var normal:=Vector3.ZERO
            normal[axis]=sign
            _face(st,points,normal)
    for axis in 3:
        var a: int=(axis+1)%3
        var c: int=(axis+2)%3
        for sa in [-1.0,1.0]:
            for sc in [-1.0,1.0]:
                var points: Array=[]
                for end in [-1.0,1.0]:
                    for side in [0,1]:
                        var p:=Vector3.ZERO
                        p[axis]=(h[axis]-b)*end
                        p[a]=(h[a]-(0 if side==0 else b))*sa
                        p[c]=(h[c]-(b if side==0 else 0))*sc
                        points.append(p)
                var normal:=Vector3.ZERO
                normal[a]=sa
                normal[c]=sc
                _face(st,[points[0],points[1],points[3],points[2]],normal.normalized())
    for x in [-1.0,1.0]:
        for y in [-1.0,1.0]:
            for z in [-1.0,1.0]:
                var signs:=Vector3(x,y,z)
                var points: Array=[]
                for axis in 3:
                    var p: Vector3=(h-Vector3.ONE*b)*signs
                    p[axis]=h[axis]*signs[axis]
                    points.append(p)
                _face(st,points,signs.normalized())
    # Index only identical full vertex records; hard edge normals and UVs remain distinct.
    if indexed: st.index()
    var mesh:=st.commit()
    cache[key]=mesh
    return mesh
static func soft_box(size: Vector3, radius: float=.06) -> ArrayMesh:
    # Rounded-box surface for pillows/mattresses only. Same exterior AABB and solids.
    # Six 8x8 patches:768 triangles, smooth analytic normals, no displaced corners.
    var key: String="soft:"+str(size)+":"+str(radius)
    if cache.has(key):return cache[key]
    var half:=size*.5
    var r: float=minf(radius,minf(half.x,minf(half.y,half.z))*.85)
    var core:=half-Vector3.ONE*r
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for axis in 3:
        var a: int=(axis+1)%3
        var b: int=(axis+2)%3
        for sign in [-1.0,1.0]:
            for u in 8:
                for v in 8:
                    var points: Array=[]
                    var normals: Array=[]
                    var uvs: Array=[]
                    for cell in [Vector2(u,v),Vector2(u+1,v),Vector2(u+1,v+1),Vector2(u,v+1)]:
                        var outer:=Vector3.ZERO
                        outer[axis]=half[axis]*sign
                        # Concentrate samples on the fillet, not the broad flat face.
                        var ca: Array=[-half[a],-core[a]-r*.75,-core[a]-r*.35,-core[a],0.0,core[a],core[a]+r*.35,core[a]+r*.75,half[a]]
                        var cb: Array=[-half[b],-core[b]-r*.75,-core[b]-r*.35,-core[b],0.0,core[b],core[b]+r*.35,core[b]+r*.75,half[b]]
                        outer[a]=ca[int(cell.x)]
                        outer[b]=cb[int(cell.y)]
                        var center:=outer.clamp(-core,core)
                        var normal: Vector3=(outer-center).normalized()
                        points.append(center+normal*r)
                        normals.append(normal)
                        uvs.append(Vector2(cell.x/8.0,cell.y/8.0))
                    for tri in [[0,1,2],[0,2,3]]:
                        var ids: Array=tri.duplicate()
                        if (points[ids[1]]-points[ids[0]]).cross(points[ids[2]]-points[ids[0]]).dot(normals[ids[0]])>0:
                            ids.reverse()
                        for id in ids:
                            st.set_normal(normals[id])
                            st.set_uv(uvs[id])
                            st.add_vertex(points[id])
    st.index()
    var mesh:=st.commit()
    cache[key]=mesh
    return mesh
static func quilt_height(x: float,z: float) -> float:
    # Centimetre-scale compression folds; never displace outside the original cover box.
    return -.010*pow(sin(x*11.0+.35*sin(z*4.0)),2)*pow(sin(z*7.0),2)
static func quilt(size: Vector3) -> ArrayMesh:
    var key: String="quilt:"+str(size)
    if cache.has(key):return cache[key]
    var half:=size*.5
    var radius: float=minf(.012,half.y*.8)
    var core:=half-Vector3.ONE*radius
    var counts: Array=[32,2,24]
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for axis in 3:
        var a: int=(axis+1)%3
        var b: int=(axis+2)%3
        for sign in [-1.0,1.0]:
            for u in counts[a]:
                for v in counts[b]:
                    var points: Array=[]
                    for cell in [Vector2(u,v),Vector2(u+1,v),Vector2(u+1,v+1),Vector2(u,v+1)]:
                        var outer:=Vector3.ZERO
                        outer[axis]=half[axis]*sign
                        outer[a]=lerpf(-half[a],half[a],cell.x/counts[a])
                        outer[b]=lerpf(-half[b],half[b],cell.y/counts[b])
                        var center:=outer.clamp(-core,core)
                        var normal: Vector3=(outer-center).normalized()
                        var point: Vector3=center+normal*radius
                        point.y+=quilt_height(point.x,point.z)*maxf(normal.y,0.0)
                        points.append(point)
                    var normal:=Vector3.ZERO
                    normal[axis]=sign
                    for tri in [[0,1,2],[0,2,3]]:
                        var ids: Array=tri.duplicate()
                        if (points[ids[1]]-points[ids[0]]).cross(points[ids[2]]-points[ids[0]]).dot(normal)>0:ids.reverse()
                        for id in ids:
                            var point: Vector3=points[id]
                            st.set_uv(Vector2(point.x,point.z))
                            st.add_vertex(point)
    st.generate_normals()
    st.index()
    var mesh:=st.commit()
    cache[key]=mesh
    return mesh
static func stitch(parent: Node3D,id: String,size: Vector3,along_x: bool,fixed: float,mat: Material) -> void:
    # Narrow seam ribbons follow the same production quilt surface, not hovering boxes.
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var length: float=(size.x if along_x else size.z)-.10
    for i in 64:
        var points: Array=[]
        for uv in [Vector2(i,-1),Vector2(i+1,-1),Vector2(i+1,1),Vector2(i,1)]:
            var moving: float=lerpf(-length*.5,length*.5,uv.x/64.0)
            var x: float=moving if along_x else fixed+uv.y*.0015
            var z: float=fixed+uv.y*.0015 if along_x else moving
            points.append(Vector3(x,.60+size.y*.5+quilt_height(x,z)+.0008,z+.25))
        _face(st,points,Vector3.UP)
    var node:=MeshInstance3D.new()
    node.name=id
    if OS.get_environment("CQB_VILLA_INDEXED_DETAILS")!="0": st.index()
    node.mesh=st.commit()
    node.material_override=mat
    parent.add_child(node)
static func part(visual: Node3D, body: StaticBody3D,id: String,at: Vector3,size: Vector3,material: Material,solid: bool=true) -> MeshInstance3D:
    var mesh:=MeshInstance3D.new()
    mesh.name=id+"_%03d" % visual.get_child_count()
    mesh.position=at
    mesh.mesh=quilt(size) if id=="Cover" else (soft_box(size) if id in ["Pillow","Mattress","Cistern"] else bevel(size,.035 if id in ["Seat","Arm"] else .008))
    mesh.material_override=material
    visual.add_child(mesh)
    mesh.set_meta("part_size",size)
    if solid:
        var shape:=CollisionShape3D.new()
        var box:=BoxShape3D.new()
        box.size=size
        shape.shape=box
        shape.position=at
        shape.name=String(mesh.name)+"_Shape"
        body.add_child(shape)
    return mesh
static func round_part(p: Node3D,body: StaticBody3D,id: String,at: Vector3,radius: float,height: float,material: Material) -> MeshInstance3D:
    var m:=Art.cyl(p,id+"_%03d" % p.get_child_count(),at,radius,height,material)
    m.mesh.radial_segments=32
    var shape:=CollisionShape3D.new()
    var cylinder:=CylinderShape3D.new()
    cylinder.radius=radius
    cylinder.height=height
    shape.shape=cylinder
    shape.position=at
    shape.name=String(m.name)+"_Shape"
    body.add_child(shape)
    return m
static func build(parent: Node3D,nav: Node3D,row: Dictionary,m: Dictionary) -> Node3D:
    var p:=Node3D.new()
    p.name=row.id
    p.position=Vector3(row.position[0],row.position[1],row.position[2])
    p.rotation.y=deg_to_rad(row.yaw)
    parent.add_child(p)
    var body:=StaticBody3D.new()
    body.name=row.id+"_Collision"
    body.position=p.position
    body.rotation=p.rotation
    body.collision_layer=1
    body.collision_mask=0
    body.set_meta("source_id",row.id)
    body.set_meta("surf","wood" if row.kind not in ["tub","toilet","vanity"] else "concrete")
    if row.kind not in ["tub","toilet","vanity"]:body.set_meta("pen_mat","wood")
    nav.add_child(body)
    var w: float=row.size[0]
    var h: float=row.size[1]
    var d: float=row.size[2]
    var kind: String=row.kind
    if kind=="bed":
        for x in [-w*.5+.10,w*.5-.10]:
            for z in [-d*.5+.15,d*.5-.15]:part(p,body,"Foot",Vector3(x,.12,z),Vector3(.10,.24,.10),m.wood)
        part(p,body,"Frame",Vector3(0,.27,0),Vector3(w,.18,d),m.wood)
        part(p,body,"Mattress",Vector3(0,.47,.02),Vector3(w-.08,.24,d-.12),m.get("linen",m.white))
        part(p,body,"Cover",Vector3(0,.60,.25),Vector3(w-.07,.035,d-.65),m.fabric)
        part(p,body,"Headboard",Vector3(0,h*.5,-d*.5+.045),Vector3(w,h,.09),m.wood)
        for x in [-w*.24,w*.24]:
            part(p,body,"Pillow",Vector3(x,.65,-d*.5+.38),Vector3(w*.40,.13,.40),m.get("linen",m.paper))
        for x in [-w*.5+.12,w*.5-.12]:stitch(p,"CoverStitchSide_"+str(x),Vector3(w-.07,.035,d-.65),false,x,m.get("thread",m.white))
    elif kind=="wardrobe":
        for x in [-w*.5+.025,w*.5-.025]:part(p,body,"Side",Vector3(x,h*.5,0),Vector3(.05,h,d),m.wood)
        for y in [.045,h-.025]:part(p,body,"Shelf",Vector3(0,y,0),Vector3(w,.05,d),m.wood)
        part(p,body,"Back",Vector3(0,h*.5,-d*.5+.02),Vector3(w,h,.04),m.wood)
        for x in [-w*.25,w*.25]:
            part(p,body,"DoorPanel",Vector3(x,h*.5,d*.5-.027),Vector3(w*.5-.012,h-.10,.048),m.edge)
            part(p,body,"Handle",Vector3(signf(x)*.09,h*.48,d*.5-.002),Vector3(.02,.22,.004),m.steel)
    elif kind in ["night","dresser","media"]:
        var cabinet_h: float=.64 if kind=="media" else h
        part(p,body,"Case",Vector3(0,cabinet_h*.5,-.015),Vector3(w,cabinet_h,d-.03),m.wood)
        for i in 3:
            var y: float=.08+i*(cabinet_h-.16)/3.0
            part(p,body,"Drawer",Vector3(0,y+.07,d*.5-.02),Vector3(w-.06,(cabinet_h-.18)/3.0,.035),m.edge)
            part(p,body,"DrawerPull",Vector3(0,y+.09,d*.5-.001),Vector3(w*.25,.016,.002),m.steel)
        if kind=="media":
            part(p,body,"TVStand",Vector3(0,.72,0),Vector3(.48,.16,.22),m.metal)
            part(p,body,"TVBody",Vector3(0,1.18,0),Vector3(w*.72,.86,.07),m.metal)
            part(p,body,"Screen",Vector3(0,1.18,.038),Vector3(w*.69,.80,.006),m.black)
    elif kind in ["desk","table"]:
        part(p,body,"Top",Vector3(0,h-.035,0),Vector3(w,.07,d),m.edge)
        for x in [-w*.5+.04,w*.5-.04]:
            for z in [-d*.5+.04,d*.5-.04]:part(p,body,"Leg",Vector3(x,(h-.07)*.5,z),Vector3(.06,h-.07,.06),m.wood)
    elif kind=="sofa":
        part(p,body,"Base",Vector3(0,.18,0),Vector3(w,.3,d),m.wood)
        part(p,body,"Back",Vector3(0,.6,-d*.5+.10),Vector3(w,h-.3,.20),m.fabric)
        for x in [-w*.5+.09,w*.5-.09]:part(p,body,"Arm",Vector3(x,.47,0),Vector3(.18,.58,d),m.fabric)
        for x in [-w*.23,w*.23]:part(p,body,"Seat",Vector3(x,.43,.05),Vector3(w*.44,.20,d-.25),m.paper)
    elif kind=="tub":
        for x in [-w*.5+.045,w*.5-.045]:part(p,body,"TubSide",Vector3(x,h*.5,0),Vector3(.09,h,d),m.white)
        for z in [-d*.5+.045,d*.5-.045]:part(p,body,"TubEnd",Vector3(0,h*.5,z),Vector3(w,h,.09),m.white)
        part(p,body,"TubBottom",Vector3(0,.15,0),Vector3(w-.16,.10,d-.16),m.white)
        round_part(p,body,"Drain",Vector3(w*.3,.205,0),.035,.006,m.steel)
        part(p,body,"TapUpright",Vector3(-w*.3,h-.12,-d*.5+.075),Vector3(.035,.22,.035),m.steel)
        part(p,body,"TapSpout",Vector3(-w*.3,h-.03,-d*.5+.13),Vector3(.035,.035,.14),m.steel)
    elif kind=="vanity":
        part(p,body,"Cabinet",Vector3(0,.40,0),Vector3(w,.8,d),m.wood)
        for x in [-w*.25,w*.25]:
            part(p,body,"VanityDoor",Vector3(x,.42,d*.5-.015),Vector3(w*.5-.015,.66,.025),m.edge)
            part(p,body,"VanityPull",Vector3(x,.65,d*.5-.001),Vector3(.14,.018,.002),m.steel)
            part(p,body,"MirrorSupport",Vector3(x,.98,-d*.5+.05),Vector3(.025,.50,.025),m.steel)
        part(p,body,"BasinBase",Vector3(0,.83,0),Vector3(w,.06,d),m.white)
        for x in [-w*.5+.04,w*.5-.04]:part(p,body,"BasinRim",Vector3(x,.89,0),Vector3(.08,.10,d),m.white)
        for z in [-d*.5+.04,d*.5-.04]:part(p,body,"BasinRim",Vector3(0,.89,z),Vector3(w,.10,.08),m.white)
        part(p,body,"Tap",Vector3(0,1.0,-d*.5+.08),Vector3(.035,.18,.035),m.steel)
        part(p,body,"TapSpout",Vector3(0,1.07,-d*.5+.14),Vector3(.035,.035,.14),m.steel)
        part(p,body,"MirrorFrame",Vector3(0,1.6,-d*.5+.025),Vector3(w*.9,.8,.05),m.metal)
        part(p,body,"Mirror",Vector3(0,1.6,-d*.5+.055),Vector3(w*.84,.74,.008),m.mirror)
    elif kind=="toilet":
        round_part(p,body,"Pedestal",Vector3(0,.20,.10),.15,.40,m.white)
        round_part(p,body,"Bowl",Vector3(0,.42,.10),.25,.20,m.white)
        # Taper only the visible ceramic; keep original conservative cylinder collision.
        p.get_children()[-1].mesh.bottom_radius=.15
        round_part(p,body,"SeatInset",Vector3(0,.526,.10),.17,.008,m.black)
        var rim:=MeshInstance3D.new()
        rim.name="CeramicSeatRim"
        var torus:=TorusMesh.new()
        torus.inner_radius=.17
        torus.outer_radius=.25
        torus.rings=48
        torus.ring_segments=12
        rim.mesh=torus
        rim.position=Vector3(0,.526,.10)
        rim.scale.y=.25
        rim.material_override=m.white
        p.add_child(rim)
        part(p,body,"Cistern",Vector3(0,.55,-d*.5+.10),Vector3(w*.82,.56,.20),m.white)
        part(p,body,"FlushButton",Vector3(0,.834,-d*.5+.10),Vector3(.08,.008,.04),m.steel)
    return p
