extends SceneTree
## Rebuild both banks independently. Ignore UIDs/compression wrapper metadata;
## compare all native geometry bytes, both LOD tables and all eight bases.
const Bake:=preload("res://tools/art/bake_garden_canopy.gd")
const Fx:=preload("res://scripts/world/garden_canopy_breeze.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:failures+=1;print("GARDEN_BANK_FAIL ",label)
func _initialize()->void:
    var scene:=(load(Bake.SOURCE) as PackedScene).instantiate()
    for key:String in Bake.SURFACES:
        var original:ArrayMesh=scene.get_node(key).mesh
        var cooked:=load(Fx.BANKS[key]) as ArrayMesh
        var again:=Bake._build(original,Bake.SURFACES[key][0])
        check(cooked!=null and again!=null,"complete native banks")
        if cooked==null or again==null:continue
        check(again.custom_aabb==cooked.custom_aabb and cooked.get_blend_shape_count()==4 and again.blend_shape_mode==cooked.blend_shape_mode,"same bounds and normalization")
        check(cooked.surface_get_arrays(0)==again.surface_get_arrays(0),"all unpacked neutral vertex arrays equal")
        var rs:=RenderingServer.mesh_get_surface(cooked.get_rid(),0)
        var rs2:=RenderingServer.mesh_get_surface(again.get_rid(),0)
        check(rs.lods==rs2.lods and rs.lods==RenderingServer.mesh_get_surface(original.get_rid(),0).lods,"actual compact LOD index payloads and screen thresholds")
        check(cooked.surface_get_material(0)==null and again.surface_get_material(0)==null,"no duplicate textures/material embedded")
        var shapes:=cooked.surface_get_blend_shape_arrays(0);var remade:=again.surface_get_blend_shape_arrays(0)
        for i in 4:
            check(cooked.get_blend_shape_name(i)==again.get_blend_shape_name(i) and shapes[i]==remade[i],"entire normalized target equals independent rebuild")
    print("[CANOPY-BANKS] checks=%d failed=%d"%[checks,failures])
    scene.free();quit(int(failures>0))
