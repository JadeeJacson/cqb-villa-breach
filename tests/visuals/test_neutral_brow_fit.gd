extends SceneTree
## Neutral head and face module only. Matches production rebinding, checks actual
## imported surfaces and evaluated bones without running interactive gameplay.
const BASE:="res://assets/characters/v2/parts/"
var checks:=0
var failed:=0
func _initialize()->void:_run.call_deferred()
func _ok(v:bool,label:String)->void:
    checks+=1
    if not v:
        failed+=1
        print("BROW_FAIL ",label)

func _surface(mi:MeshInstance3D,name:String)->int:
    for i in mi.mesh.get_surface_count():
        var m:=mi.get_active_material(i)
        if m!=null and m.resource_name==name:return i
    return -1

func _fit(face:PackedVector3Array,index:PackedInt32Array,brows:PackedVector3Array)->Dictionary:
    var measured:=0
    var front:=0
    var max_depth:=0.0
    var max_gap:=0.0
    var halves:=[0,0]
    for p in brows:
        var nearest:=INF
        var origin:=Vector3(p.x,p.y,-4)
        for i in range(0,index.size(),3):
            var a:=face[index[i]]
            var b:=face[index[i+1]]
            var c:=face[index[i+2]]
            if p.x<minf(a.x,minf(b.x,c.x)) or p.x>maxf(a.x,maxf(b.x,c.x)) or p.y<minf(a.y,minf(b.y,c.y)) or p.y>maxf(a.y,maxf(b.y,c.y)):
                continue
            var hit:Variant=Geometry3D.ray_intersects_triangle(origin,Vector3.BACK,a,b,c)
            if hit!=null:nearest=minf(nearest,(hit as Vector3).z)
        if not is_finite(nearest):continue
        measured+=1
        var depth:=p.z-nearest
        max_depth=maxf(max_depth,depth)
        max_gap=maxf(max_gap,absf(depth))
        if depth<=.00025:
            front+=1
            halves[0 if p.x<0 else 1]+=1
    return {"count":measured,"front":front,"gap":max_gap,"behind":max_depth,"halves":halves}

# CPU skin probe from the real imported skin bindings and evaluated Skeleton3D.
# The dummy renderer cannot bake a GPU-registered skin; no bone or mesh is changed.
func _posed(mi:MeshInstance3D,sk:Skeleton3D,surface:int,align:Transform3D)->PackedVector3Array:
    var a:=mi.mesh.surface_get_arrays(surface)
    var src:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
    var bones:PackedInt32Array=a[Mesh.ARRAY_BONES]
    var weight:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
    var transforms:Array[Transform3D]=[]
    for i in mi.skin.get_bind_count():
        var bone:=mi.skin.get_bind_bone(i)
        if bone<0:bone=sk.find_bone(mi.skin.get_bind_name(i))
        transforms.append(sk.get_bone_global_pose(bone)*mi.skin.get_bind_pose(i))
    var out:=PackedVector3Array()
    out.resize(src.size())
    var influences:=bones.size()/src.size()
    for i in src.size():
        var pos:=Vector3.ZERO
        for j in influences:
            var k:=i*influences+j
            if weight[k] > 0.0:pos+=(transforms[bones[k]]*src[i])*weight[k]
        out[i]=align*pos
    return out

func _run()->void:
    var primary:Node3D=(load(BASE+"00_Skin_HeadNeck.gltf") as PackedScene).instantiate()
    var details:Node3D=(load(BASE+"08_Equipment_BoneBound.gltf") as PackedScene).instantiate()
    root.add_child(primary);root.add_child(details)
    var sk:=primary.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D
    var other:=details.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D
    var head:=primary.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
    var equipment:=details.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
    _ok(sk.get_bone_count()==164 and other.get_bone_count()==164,"original skeleton contract")
    var same:=head.skin.get_bind_count()==equipment.skin.get_bind_count()
    for i in head.skin.get_bind_count():
        same=same and head.skin.get_bind_name(i)==equipment.skin.get_bind_name(i) and head.skin.get_bind_bone(i)==equipment.skin.get_bind_bone(i) and head.skin.get_bind_pose(i).is_equal_approx(equipment.skin.get_bind_pose(i))
    _ok(same,"unchanged compatible skin bindings")
    var hs:=_surface(head,"Skin_PBR")
    var bs:=_surface(equipment,"Eyebrow")
    _ok(hs>=0 and bs>=0 and _surface(equipment,"Eye_Sclera")>=0 and _surface(equipment,"Eye_Iris")>=0 and _surface(equipment,"Eye_Pupil")>=0,"original head and eye materials retained")
    if hs<0 or bs<0:
        quit(1);return
    var ha:=head.mesh.surface_get_arrays(hs)
    var ba:=equipment.mesh.surface_get_arrays(bs)
    var face:PackedVector3Array=ha[Mesh.ARRAY_VERTEX]
    var brows:PackedVector3Array=ba[Mesh.ARRAY_VERTEX]
    var ids:PackedInt32Array=ha[Mesh.ARRAY_INDEX]
    _ok(brows.size()==60 and (ba[Mesh.ARRAY_INDEX] as PackedInt32Array).size()==336,"original brow topology and count")
    var good:=true
    var weights:PackedFloat32Array=ba[Mesh.ARRAY_WEIGHTS]
    var influences:=weights.size()/brows.size()
    for i in brows.size():
        var norm:Vector3=ba[Mesh.ARRAY_NORMAL][i]
        var total:=0.0
        for j in influences:total+=weights[i*influences+j]
        good=good and norm.is_finite() and absf(norm.length()-1.0)<.015 and absf(total-1.0)<.001
    _ok(good,"valid normalized skin and normal data")
    var raw:=_fit(face,ids,brows)
    _ok(raw.count==60 and raw.front>=58 and raw.gap<.002,"all authored brow geometry conforms to bare skin in bind pose")
    _ok(raw.halves[0]>=29 and raw.halves[1]>=29,"both brows are above skin rather than buried")
    print("[BROW-RAW] ",JSON.stringify(raw))

    equipment.reparent(sk,true)
    equipment.skeleton=equipment.get_path_to(sk)
    details.free()
    var ap:=primary.find_children("*","AnimationPlayer",true,false)[0] as AnimationPlayer
    _ok(ap.has_animation("ready_idle"),"authored neutral standing animation retained")
    var head_bone:=sk.find_bone("head")
    var head_bind:=Transform3D.IDENTITY
    for i in head.skin.get_bind_count():
        if head.skin.get_bind_bone(i)==head_bone or head.skin.get_bind_name(i)=="head":
            head_bind=head.skin.get_bind_pose(i)
            break
    for t in [0.0,ap.get_animation("ready_idle").length*.5]:
        ap.play("ready_idle",0.0)
        ap.seek(t,true)
        ap.pause()
        sk.force_update_all_bone_transforms()
        var align:Transform3D=(sk.get_bone_global_pose(head_bone)*head_bind).affine_inverse()
        var result:=_fit(_posed(head,sk,hs,align),ids,_posed(equipment,sk,bs,align))
        _ok(result.count==60 and result.front>=52 and result.gap<.004,"brows move with donor face in authored neutral pose %.3f"%t)
        _ok(result.halves[0]>=25 and result.halves[1]>=25,"both brows remain visible in that pose")
        print("[BROW-POSE] t=",t," ",JSON.stringify(result))
    print("[NEUTRAL-BROW] checks=%d failed=%d"%[checks,failed])
    quit(mini(failed,1))
