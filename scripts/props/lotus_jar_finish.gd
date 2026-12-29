extends RefCounted
## Botanical detail only. One immutable mesh per shape and one shared atlas
## for every copy of the catalogue jar; no processing or physics nodes.
const MAT := preload("res://assets/environment/courtyard_lotus/lotus.tres")
const G := preload("res://scripts/props/props_geo.gd")
static var _leaf_mesh: ArrayMesh
static var _petal_mesh: ArrayMesh
static var _pod_mesh: ArrayMesh

static func _finish(points: PackedVector3Array, uv: PackedVector2Array, ix: PackedInt32Array) -> ArrayMesh:
    var normals:=PackedVector3Array()
    normals.resize(points.size())
    for i in range(0,ix.size(),3):
        var a:=ix[i];var b:=ix[i+1];var c:=ix[i+2]
        # Godot documents clockwise front faces.
        var n:=(points[c]-points[a]).cross(points[b]-points[a])
        normals[a]+=n;normals[b]+=n;normals[c]+=n
    for i in normals.size():normals[i]=normals[i].normalized()
    var arr: Array=[]
    arr.resize(Mesh.ARRAY_MAX)
    arr[Mesh.ARRAY_VERTEX]=points;arr[Mesh.ARRAY_NORMAL]=normals
    arr[Mesh.ARRAY_TEX_UV]=uv;arr[Mesh.ARRAY_INDEX]=ix
    var mesh:=ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
    return mesh

static func shield_leaf() -> ArrayMesh:
    if _leaf_mesh:return _leaf_mesh
    # Shallowly cupped shield with a central stem attachment, not the basal
    # notch of a water lily. Fold and rim variation are in the silhouette.
    const N:=24
    var v:=PackedVector3Array([Vector3.ZERO])
    var uv:=PackedVector2Array([Vector2(.25,.50)])
    var ix:=PackedInt32Array()
    for ring in [0.48,1.0]:
        for i in N:
            var a:=TAU*i/N
            var r: float=ring*(.992+.035*sin(3*a+.4)+.024*cos(5*a))
            var height: float=.011*ring*ring+.006*ring+.006*ring*ring*sin(5*a+.6)+.002*cos(3*a)*ring
            v.append(Vector3(.116*r*cos(a),height,.104*r*sin(a)))
            uv.append(Vector2(.25+.218*r*cos(a),.50+.427*r*sin(a)))
    for i in N:
        var j:=(i+1)%N
        ix.append_array(PackedInt32Array([0,1+i,1+j,1+i,1+N+i,1+N+j,1+i,1+N+j,1+j]))
    _leaf_mesh=_finish(v,uv,ix)
    return _leaf_mesh

static func petal() -> ArrayMesh:
    if _petal_mesh:return _petal_mesh
    var v:=PackedVector3Array([Vector3.ZERO]);var uv:=PackedVector2Array([Vector2(.750,.035)])
    var ix:=PackedInt32Array()
    for length in [.24,.53,.79]:
        var t: float=length
        var width:=.039*pow(sin(PI*t),.72)
        for u in [-1.0,-.5,0.0,.5,1.0]:
            var x: float=u
            var lift:=.062*sin(t*1.42)+.012*x*x*sin(PI*t)
            v.append(Vector3(x*width+.002*sin(PI*t),lift,.094*t-.007*x*x*sin(PI*t)))
            uv.append(Vector2(.75+.213*x,.035+.640*t))
    v.append(Vector3(0,.071,.099));uv.append(Vector2(.75,.675))
    for k in 4:
        ix.append_array(PackedInt32Array([0,2+k,1+k]))
        for r in 2:
            var a:=1+r*5+k
            ix.append_array(PackedInt32Array([a,a+1,a+6,a,a+6,a+5]))
        ix.append_array(PackedInt32Array([11+k,12+k,16]))
    _petal_mesh=_finish(v,uv,ix)
    return _petal_mesh

static func pod() -> ArrayMesh:
    if _pod_mesh:return _pod_mesh
    const N:=8
    var v:=PackedVector3Array()
    var uv:=PackedVector2Array()
    var ix:=PackedInt32Array()
    # Separate lid/collar normals. The central receptacle is ochre, not emissive.
    for ring in 4:
        for i in N:
            var a:=TAU*i/N;var high:=ring in [1,2];var r:=.023 if high else .010
            v.append(Vector3(r*cos(a),.016 if high else -.046,r*sin(a)))
            uv.append(Vector2(.746+.090*cos(a),.843+.103*sin(a)) if ring==2 else
                Vector2(.931+.021*cos(a),(.778 if high else .950)+.013*sin(a)))
    v.append(Vector3(0,.016,0));uv.append(Vector2(.746,.843))
    v.append(Vector3(0,-.046,0));uv.append(Vector2(.931,.950))
    for i in N:
        var j:=(i+1)%N
        ix.append_array(PackedInt32Array([i,j,N+j,i,N+j,N+i,4*N,2*N+i,2*N+j,4*N+1,3*N+j,3*N+i]))
    _pod_mesh=_finish(v,uv,ix)
    return _pod_mesh

static func dress(root: Node3D, seed: int) -> void:
    var twist:=(float(posmod(seed,97))/96.0-.5)*.36
    for i in 3:
        var a:=TAU*i/3+.6
        var leaf:=G.node(shield_leaf(),MAT,Vector3(cos(a)*.133,.757+i*.004,sin(a)*.133))
        leaf.name="ShieldLeaf"+str(i)
        leaf.rotation.y=a+twist
        leaf.scale=Vector3(1.0-i*.06,1.0,1.0-i*.04)
        root.add_child(leaf)
    var flower:=Node3D.new()
    flower.name="LotusBlossom"
    flower.position=Vector3(-.10,.800,-.09)
    root.add_child(flower)
    for ring in 2:
        for i in 5:
            var a:=TAU*i/5+ring*PI/5+twist*.3
            var p:=G.node(petal(),MAT,Vector3(cos(a)*.004,.005+ring*.009,sin(a)*.004))
            p.name="LotusPetal%d_%d"%[ring,i]
            p.rotation.y=PI/2-a
            if ring:p.scale=Vector3(.84,1.12,.58)
            flower.add_child(p)
    var seed_head:=G.node(pod(),MAT,Vector3(0,.052,0))
    seed_head.name="LotusReceptacle"
    flower.add_child(seed_head)
