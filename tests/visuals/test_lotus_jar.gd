extends Node
## Exercise the same Props.make factory used by the art catalogue.
const Props := preload("res://scripts/props/props_lib.gd")
const G := preload("res://scripts/props/props_geo.gd")
var checks:=0
var failed:=0
func ck(ok: bool, text: String) -> void:
    checks+=1
    if not ok:
        failed+=1
        print("LOTUS_FAIL ",text)

func _ready() -> void:
    _run.call_deferred()

func _run() -> void:
    var jar:=Props.make("lotus_jar",{"seed":2941})
    add_child(jar)
    ck(jar.get_meta("prop","")=="lotus_jar","catalogue makes selected authored prop")
    var tri:=G.tri_count(jar)
    print("LOTUS_CATALOGUE_GEOMETRY tris=",tri," mesh_nodes=",jar.find_children("*","MeshInstance3D",true,false).size())
    var args:=OS.get_cmdline_user_args()
    if args.size()==1:
        var doc:=GLTFDocument.new()
        var state:=GLTFState.new()
        var err:=doc.append_from_scene(jar,state)
        if err==OK:err=doc.write_to_filesystem(state,args[0])
        ck(err==OK,"native catalogue export")
    var pads:=jar.find_children("ShieldLeaf*","MeshInstance3D",true,false)
    var petals:=jar.find_children("LotusPetal*","MeshInstance3D",true,false)
    ck(pads.size()==3,"three identifiable shield leaves")
    ck(petals.size()==10,"two whorls of five shaped petals")
    if pads.size()!=3 or petals.size()!=10:finish();return
    var m: StandardMaterial3D=pads[0].get_active_material(0)
    ck(m!=null and m.albedo_texture!=null and m.roughness_texture!=null,"original lotus color and roughness texture")
    ck(m!=null and m.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and m.cull_mode==BaseMaterial3D.CULL_DISABLED,"opaque two-sided shaped foliage")
    ck(m.albedo_texture.get_image().has_mipmaps() and m.roughness_texture.get_image().has_mipmaps(),"mipmapped maps")
    ck(tri<=1000,"within advertised 1,000-triangle catalogue budget")
    var receptacle:=jar.find_child("LotusReceptacle",true,false) as MeshInstance3D
    ck(receptacle!=null and receptacle.get_active_material(0)==m and not m.emission_enabled,"golden non-emissive seed head")
    if receptacle==null:finish();return
    for group in [pads,petals,[receptacle]]:
        var same:=true
        for obj: MeshInstance3D in group:
            same=same and obj.mesh==group[0].mesh and obj.get_active_material(0)==m
        ck(same,"all like pieces share the actual array mesh and atlas")
        var arrays: Array=group[0].mesh.surface_get_arrays(0)
        var pos: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
        var nor: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
        var uv: PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
        var idx: PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
        ck(pos.size()==uv.size() and pos.size()==nor.size() and idx.size()>0,"indexed mesh with full normal/UV coverage")
        var good:=true
        var chart:=true
        var first: bool=group==pads
        for i in range(0,idx.size(),3):
            var a:=idx[i];var b:=idx[i+1];var c:=idx[i+2]
            var normal:=(pos[c]-pos[a]).cross(pos[b]-pos[a])
            if normal.length_squared()<1e-14 or not nor[a].is_finite() or absf(nor[a].length()-1.0)>.003 or normal.dot(nor[a]+nor[b]+nor[c])<=0: good=false
            if absf((uv[b]-uv[a]).cross(uv[c]-uv[a]))<1e-9:good=false
            for j in [a,b,c]:
                if uv[j].x<.006 or uv[j].x>.994 or uv[j].y<.008 or uv[j].y>.992:chart=false
                if first and uv[j].x>=.49:chart=false
                if not first and uv[j].x<=.51:chart=false
        ck(good,"no collapsed faces/UVs, finite normals oriented with clockwise winding")
        ck(chart,"separate padded leaf and petal islands")
    for leaf: MeshInstance3D in pads:
        var arr:=leaf.mesh.surface_get_arrays(0)
        var pos: PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
        var min_y:=INF;var max_y:=-INF;var rmax:=0.0
        for v in pos:
            var p:=jar.to_local(leaf.to_global(v))
            rmax=maxf(rmax,Vector2(p.x,p.z).length())
            min_y=minf(min_y,p.y);max_y=maxf(max_y,p.y)
        ck(min_y>.745 and rmax<.288 and max_y>.77,"leaf lies over water inside vessel mouth")
        ck(max_y-min_y>.008,"leaf is actually cupped, not a printed flat disk")
    var petals_inside:=true
    for petal: MeshInstance3D in petals:
        for local: Vector3 in petal.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
            var q:=jar.to_local(petal.to_global(local))
            if q.y<.831 and Vector2(q.x,q.z).length()>.288:petals_inside=false
    ck(petals_inside,"petals below the rim never pierce the ceramic")
    var support:=receptacle.mesh.get_aabb()
    ck(jar.to_local(receptacle.to_global(support.position)).y<.809 and
        jar.to_local(receptacle.to_global(support.end)).y>.866,"seed head extends continuously from petal attachment to its top")
    var shapes:=jar.find_children("*","CollisionShape3D",true,false)
    ck(shapes.size()==1 and shapes[0].shape is BoxShape3D,"unchanged catalogue collision contract")
    var next:=Props.make("lotus_jar",{"seed":369})
    add_child(next)
    var other:=next.find_child("ShieldLeaf0",true,false) as MeshInstance3D
    ck(other!=null and other.mesh==pads[0].mesh and other.get_active_material(0)==m,"second jar reuses geometry/material")
    next.free()
    finish()

func finish() -> void:
    print("[LOTUS-JAR] checks=%d failed=%d"%[checks,failed])
    get_tree().quit(int(failed>0))
