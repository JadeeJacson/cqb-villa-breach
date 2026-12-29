extends Node3D
const Builder := preload("res://scripts/world/villa_living_builder.gd")
const ROOMS := ["entry_console","gallery_console","upper_console"]
var checks := 0
var failed := 0
func _ready() -> void:
    run.call_deferred()
func ck(ok:bool, label:String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("TIDE_VESSEL_FAIL ",label)

# Export only the exact active draw meshes and production transforms of the
# three console instances (not alternate geometry made by the reviewer).
func export_console(item:Node3D, path:String) -> Error:
    var stage := Node3D.new()
    add_child(stage)
    for child in item.find_children("*","MeshInstance3D",true,false):
        var src := child as MeshInstance3D
        if not src.is_visible_in_tree(): continue
        var mesh := MeshInstance3D.new()
        mesh.name = src.name
        mesh.mesh = src.mesh
        stage.add_child(mesh)
        mesh.transform = item.global_transform.affine_inverse()*src.global_transform
        for surface in mesh.mesh.get_surface_count():
            mesh.set_surface_override_material(surface,src.get_active_material(surface))
    var doc := GLTFDocument.new()
    var state := GLTFState.new()
    var err := doc.append_from_scene(stage,state)
    if err==OK: err=doc.write_to_filesystem(state,path)
    stage.free()
    return err

func run() -> void:
    var result:=Builder.create_backdrop(self)
    ck(result.ok,"real furnished Villa")
    if not result.ok:
        finish()
        return
    var root:Node3D=result.root
    var args := OS.get_cmdline_user_args()
    var source_mesh:Mesh
    var source_material:Material
    for name:String in ROOMS:
        var item:=root.find_child(name,true,false) as Node3D
        ck(item!=null and item.get_meta("asset_id","")=="sideboard",name+" real sideboard")
        if item==null:continue
        var dish:=item.find_child("sideboard__VL_Ceramic",true,false) as MeshInstance3D
        ck(dish!=null and dish.is_visible_in_tree(),name+" visible ceramic")
        if dish==null:continue
        ck(dish.position.is_equal_approx(Vector3(.04,1.06,0)),name+" original placement retained")
        var mat:=dish.get_active_material(0) as StandardMaterial3D
        var aabb:=dish.mesh.get_aabb()
        if name=="entry_console":
            source_mesh=dish.mesh
            source_material=mat
        if name=="gallery_console":
            ck(dish.mesh!=source_mesh and mat!=source_material,"gallery has unique sculpture only")
            ck(aabb.size.x>.28 and aabb.size.x<=.344 and aabb.size.z>.22 and aabb.size.z<=.344 and aabb.size.y>.060 and aabb.size.y<.098,"credible tabletop envelope")
            ck(aabb.position.y>=-.004 and aabb.position.y<=.002,"no floating foot")
            ck(mat!=null and mat.albedo_texture!=null and mat.roughness_texture!=null,"handmade glaze has both maps")
            if mat and mat.albedo_texture and mat.roughness_texture:
                ck(mat.albedo_texture.get_image().has_mipmaps() and mat.roughness_texture.get_image().has_mipmaps(),"both texture mip chains")
                ck(mat.metallic==0.0 and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and mat.cull_mode==BaseMaterial3D.CULL_BACK,"glazed ceramic not metal or two-sided trick")
                ck(mat.texture_filter==BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC,"oblique view filtered")
            ck(dish.mesh.get_surface_count()==1 and dish.mesh.surface_get_array_index_len(0)/3<=2200,"one surface and small triangle budget")
        elif name=="upper_console":
            ck(dish.mesh==source_mesh and mat==source_material,"other sideboard remains identical and shared")
        if args.size()==1:
            ck(export_console(item,args[0].path_join(name+".glb"))==OK,name+" native export")
    finish()
func finish()->void:
    print("[TIDE-VESSEL] checks=%d failed=%d"%[checks,failed])
    get_tree().quit(int(failed>0))
