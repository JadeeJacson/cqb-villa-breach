extends Node
## Check the real Villa imports and production material code, without gameplay.
const Builder := preload("res://scripts/world/villa_living_builder.gd")
const SERIES := ["VL_Paper","VL_BookGreen","VL_BookOchre","VL_BookBlue"]
const BOOKS := {"bookcase":[10,9,7,7],"sideboard":[2,1,1,1],"media_console":[1,1,1,1]}
var checks := 0
var failed := 0

func ck(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("VILLA_BOOK_FAIL ",label)

func _ready() -> void:
    var spec := Builder._json(Builder.SPEC)
    var assets := Builder._resources(spec)
    ck(assets.ok,"production glTF signatures")
    if not assets.ok:
        print(assets)
        finish(); return
    var registry := Builder._materials(assets.scenes,spec.material_bindings)
    ck(registry.ok,"production material registry")
    if not registry.ok:
        print(registry)
        finish(); return
    var mat := registry.shared.get("VL_ClothboundEditions") as StandardMaterial3D
    ck(mat!=null,"shared dedicated atlas binding")
    if mat:
        ck(mat.albedo_texture!=null and mat.albedo_texture.get_size()==Vector2(1024,1024),"book cloth/print atlas")
        ck(mat.roughness_texture!=null and mat.metallic_texture==mat.roughness_texture and
            mat.roughness_texture.get_size()==Vector2(512,512),"single packed surface response map")
        ck(mat.roughness_texture_channel==BaseMaterial3D.TEXTURE_CHANNEL_GREEN and
            mat.metallic_texture_channel==BaseMaterial3D.TEXTURE_CHANNEL_BLUE,"correct independent scalar channels")
        ck(mat.albedo_texture.get_image().has_mipmaps() and mat.roughness_texture.get_image().has_mipmaps(),"both atlases mipmapped")
        ck(not mat.texture_repeat and not mat.normal_enabled and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque clamped bindings")
    var args := OS.get_cmdline_user_args()
    for key: String in BOOKS:
        var item: Node3D = assets.scenes[key].instantiate()
        add_child(item)
        var before := Builder.geometry_statistics(item)
        var counts := {}
        Builder._apply_materials(item,registry.shared,counts)
        ck(before==Builder.geometry_statistics(item),key+": no geometry allocated by material binding")
        ck(before.triangles==assets.entries[key].triangles,key+": production triangle budget")
        ck(int(counts.get("VL_ClothboundEditions",0))==4,key+": four intended surfaces")
        for j in SERIES.size():
            var mi := item.find_child(key+"__"+SERIES[j],true,false) as MeshInstance3D
            ck(mi!=null,key+": authored "+SERIES[j])
            if mi==null:continue
            ck(mat!=null and mi.get_active_material(0)==mat and mi.mesh.surface_get_material(0)!=mat,key+": instance atlas only")
            var arrays := mi.mesh.surface_get_arrays(0)
            var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
            var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
            ck(indices.size()==int(BOOKS[key][j])*188*3,key+": every bound volume present")
            var correct := true
            var chart_faces := [0,0,0,0]
            var origin := Vector2(j%2*512,floori(float(j)/2)*512)
            for p in range(0,indices.size(),3):
                var c := Vector2.ZERO
                for n in 3:c += (uv[indices[p+n]]*1024-origin)/3
                var face := -1
                for k in 4:
                    if c.x >= [12,88,326,408][k]-.8 and c.x <= [72,310,392,478][k]+.8:
                        face=k; break
                if face<0 or c.y<11.2 or c.y>370.8:correct=false
                else:chart_faces[face]+=1
            ck(correct and chart_faces.all(func(n: int)->bool: return n>0),key+": separated spine, board, head/tail, fore-edge charts")
        if args.size()==1:
            var doc := GLTFDocument.new()
            var state := GLTFState.new()
            var err := doc.append_from_scene(item,state)
            if err==OK:err=doc.write_to_filesystem(state,args[0].path_join(key+".glb"))
            ck(err==OK,key+": native review export")
        item.free()
    # Control: paper in the framed relief and the horizontal table books do not
    # use upright-spine charts. They must keep the original materials.
    for key in ["relief_art","coffee_props"]:
        var control: Node3D=assets.scenes[key].instantiate()
        var cc := {}
        Builder._apply_materials(control,registry.shared,cc)
        ck(not cc.has("VL_ClothboundEditions"),key+": unrelated paper and horizontal covers unaffected")
        control.free()
    finish()

func finish() -> void:
    print("[VILLA-BOOKS] checks=%d failed=%d"%[checks,failed])
    get_tree().quit(int(failed>0))
