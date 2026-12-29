extends SceneTree
## Compare the actual two shipped face surfaces with a finite-difference
## reference, then exercise the first use, cache, blink and cancel path.
const Study=preload("res://scripts/characters/v2/portrait_smile_study.gd")
const FACE:="res://assets/characters/v2/parts/00_Skin_HeadNeck.gltf"
var checks:=0
var failed:=0
func ck(ok:bool,s:String)->void:
    checks+=1
    if not ok:failed+=1;print("SMILE_FIELD_FAIL ",s)

# Frozen reference for the shipped expression (not the optimized gradient).
func ref_offset(p:Vector3)->Vector3:
    var x:=absf(p.x)
    if x<=.003 or x>=.076 or p.y<=1.565 or p.y>=1.660 or p.z>=-.090:return Vector3.ZERO
    var f:=1.0-smoothstep(-.140,-.090,p.z)
    var y:=smoothstep(1.565,1.580,p.y)*(1.0-smoothstep(1.648,1.660,p.y))
    var a:=smoothstep(.003,.030,x)*(1.0-smoothstep(.033,.074,x))*exp(-pow((p.y-1.606)/.026,2))*f*y
    var b:=smoothstep(.017,.043,x)*(1.0-smoothstep(.043,.076,x))*exp(-pow((p.y-1.630)/.014,2))*f*y
    return .87*Vector3(signf(p.x)*(.0059*a+.0012*b),.0078*a+.0024*b,.0020*a-.0009*b)

func ref_gradient(p:Vector3)->Basis:
    var d:=.00010
    var u:=(ref_offset(p+Vector3.RIGHT*d)-ref_offset(p-Vector3.RIGHT*d))/(2*d)
    var v:=(ref_offset(p+Vector3.UP*d)-ref_offset(p-Vector3.UP*d))/(2*d)
    var w:=(ref_offset(p+Vector3.BACK*d)-ref_offset(p-Vector3.BACK*d))/(2*d)
    return Basis(Vector3.RIGHT+u,Vector3.UP+v,Vector3.BACK+w)

func write_model(head:MeshInstance3D, dest:String)->bool:
    var container:=Node3D.new()
    var piece:=MeshInstance3D.new()
    root.add_child(container);container.add_child(piece)
    container.name="OriginalPortrait";piece.name="SkinnedHeadInBindSpace"
    piece.mesh=head.mesh
    for i in head.get_surface_override_material_count():piece.set_surface_override_material(i,head.get_surface_override_material(i))
    for i in head.get_blend_shape_count():piece.set_blend_shape_value(i,head.get_blend_shape_value(i))
    var doc:=GLTFDocument.new();var st:=GLTFState.new()
    var result:=doc.append_from_scene(container,st)
    if result==OK:result=doc.write_to_filesystem(st,dest)
    container.free()
    return result==OK

func inspect(mesh:ArrayMesh, src:ArrayMesh, i:int)->void:
    var base:=src.surface_get_arrays(i)
    var target:Array=mesh.surface_get_blend_shape_arrays(i)[1]
    var verts:PackedVector3Array=base[Mesh.ARRAY_VERTEX]
    var normals:PackedVector3Array=base[Mesh.ARRAY_NORMAL]
    var tangents:PackedFloat32Array=base[Mesh.ARRAY_TANGENT]
    var pp:PackedVector3Array=target[Mesh.ARRAY_VERTEX]
    var nn:PackedVector3Array=target[Mesh.ARRAY_NORMAL]
    var tt:PackedFloat32Array=target[Mesh.ARRAY_TANGENT]
    var max_pos:=0.;var max_n:=0.;var max_t:=0.;var moved:=0;var hand:=true
    var ortho:=0.
    for j in verts.size():
        var p:=verts[j];var delta:=ref_offset(p)
        var d:=p if delta.is_zero_approx() else p+delta
        max_pos=maxf(max_pos,d.distance_to(pp[j]))
        var n:=normals[j]
        var t:=Vector3(tangents[4*j],tangents[4*j+1],tangents[4*j+2])
        if not delta.is_zero_approx():
            moved+=1
            var jac:=ref_gradient(p)
            n=(jac.inverse().transposed()*n).normalized()
            t=jac*t;t=(t-n*n.dot(t)).normalized()
        var at:=Vector3(tt[4*j],tt[4*j+1],tt[4*j+2])
        max_n=maxf(max_n,rad_to_deg(n.angle_to(nn[j])))
        max_t=maxf(max_t,rad_to_deg(t.angle_to(at)))
        ortho=maxf(ortho,absf(at.dot(nn[j])))
        hand=hand and tt[4*j+3]==tangents[4*j+3]
    ck(verts.size()==(4067 if i==0 else 536),"actual shipped surface vertex count")
    ck(moved>250,"real affected vertices")
    ck(max_pos<.0000002,"preexisting neutral-to-smile target positions preserved")
    ck(max_n<.04,"compressed normals agree with independent finite differences")
    ck(max_t<.06,"compressed tangents agree with independent finite differences")
    ck(hand and ortho<.004,"unchanged handedness and orthogonal tangent frame")
    var after:=mesh.surface_get_arrays(i)
    for attr in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_INDEX,Mesh.ARRAY_BONES,Mesh.ARRAY_WEIGHTS]:
        ck(base[attr]==after[attr],"base structure unchanged "+str(attr))
    ck(src.surface_get_material(i)==mesh.surface_get_material(i),"same actual materials")
    print("SMILE_FIELD surface=",i," vertices=",verts.size()," affected=",moved," position_error_m=",max_pos," normal_error_deg=",max_n," tangent_error_deg=",max_t)

func _initialize()->void:run.call_deferred()
func run()->void:
    var doc:=GLTFDocument.new();var state:=GLTFState.new()
    ck(FileAccess.get_sha256(FACE)==Study.HEAD_SHA,"checked exact head fingerprint")
    if doc.append_from_file(FACE,state)!=OK:ck(false,"native source load");quit(1);return
    var fig:=doc.generate_scene(state);root.add_child(fig)
    var head:=fig.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
    var src:=head.mesh as ArrayMesh
    var study:=Study.new()
    ck(study.attach(head,Study.HEAD_SHA) and not study.attach(head,"different"),"actual compatible mesh accepted and nonmatching source rejected")
    ck(study.expressive==null and head.mesh==src,"no startup morph allocation")
    var args:=OS.get_cmdline_user_args();var save:=args.size()==1 and args[0]!="--bench"
    if save:ck(write_model(head,args[0].path_join("neutral.glb")),"native neutral source export")
    head.set_blend_shape_value(0,.45)
    study.start()
    ck(study.time==0 and head.mesh!=src and head.mesh.get_blend_shape_count()==2,"first use allocates native smile without mutating source")
    ck(is_equal_approx(head.get_blend_shape_value(0),.45),"blink on entry preserved")
    for i in 2:inspect(study.expressive,src,i)
    study.advance(Study.RISE+.01)
    ck(is_equal_approx(head.get_blend_shape_value(1),1.) and is_equal_approx(head.get_blend_shape_value(0),.45),"native expression and blink independent")
    if save:ck(write_model(head,args[0].path_join("smile.glb")),"native expressive source export")
    var cache:=study.expressive
    study.cancel()
    ck(head.mesh==src and is_equal_approx(head.get_blend_shape_value(0),.45),"cancel restores original mesh and blink")
    study.start()
    ck(head.mesh==cache and study.expressive==cache,"subsequent gesture reuses cached expression")
    study.advance(2.)
    ck(head.mesh==src and study.time<0,"automatic restoration unchanged")
    if args.has("--bench"):
        var samples:Array[int]=[]
        for k in 35:
            study._build()
            if k>=4:samples.append(study.last_build_usec)
        samples.sort();print("SMILE_FIELD_BENCH median_usec=",samples[samples.size()/2]," n=",samples.size())
    fig.free()
    print("[SMILE-FIELD-BUILD] checks=%d failed=%d"%[checks,failed])
    quit(int(failed>0))
