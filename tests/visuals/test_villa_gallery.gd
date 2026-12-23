extends Node3D
## Use the same full Villa visual assembly as the menu, not a synthetic swatch.
const Builder := preload("res://scripts/world/villa_living_builder.gd")
const EDITIONS := {
    "dining.wall_art":"original",
    "entry.wall_art":"Tidal Lines",
    "gallery.wall_art":"Courtyard Fern",
    "upper.wall_art":"After Rain",
    "upper_gallery.wall_art":"Warm Arc",
}
var checks:=0
var failed:=0
func ck(ok: bool,label: String)->void:
    checks+=1
    if not ok:failed+=1;print("VILLA_GALLERY_FAIL ",label)
func _ready()->void:_run.call_deferred()

# Keep only the instance's visible drawing meshes, at their actual prototype
# transforms, with their assigned production materials; do not export other
# rooms, hidden geometry or substitute an illustration in the renderer.
func save_frame(item: Node3D,path: String)->Error:
    var frame:=Node3D.new()
    add_child(frame)
    for child in item.find_children("*","MeshInstance3D",true,false):
        var source:=child as MeshInstance3D
        if not source.is_visible_in_tree(): continue
        var piece:=MeshInstance3D.new()
        piece.name=source.name
        piece.mesh=source.mesh
        frame.add_child(piece)
        piece.transform=item.global_transform.affine_inverse()*source.global_transform
        for s in piece.mesh.get_surface_count():
            piece.set_surface_override_material(s,source.get_active_material(s))
    var doc:=GLTFDocument.new();var state:=GLTFState.new()
    var err:=doc.append_from_scene(frame,state)
    if err==OK:err=doc.write_to_filesystem(state,path)
    frame.free()
    return err

func _run()->void:
    var result:=Builder.create_backdrop(self)
    ck(result.ok,"actual Villa visual assembly")
    if not result.ok:print(result);finish();return
    var root:Node3D=result.root
    var row_by_id:={}
    for row in Builder._json(Builder.SPEC).instances:
        if row.asset=="relief_art":row_by_id[row.id]=row
    ck(row_by_id.size()==5 and EDITIONS.size()==5,"all five original placements declared")
    var originals: Array[Mesh]=[]
    var inks: Array[Material]=[]
    var shared_texture:Texture2D
    var bound:=0
    var baseline_material:Material
    var baseline_frame:Material
    var args:=OS.get_cmdline_user_args()
    for id: String in EDITIONS:
        var item:=root.find_child(id.replace(".","_"),true,false) as Node3D
        ck(item!=null and item.get_meta("asset_id","")=="relief_art",id+" production instance")
        if item==null: continue
        var pos:Array=row_by_id[id].position
        ck(item.position.is_equal_approx(Vector3(pos[0],pos[1],pos[2])) and absf(wrapf(item.rotation.y-deg_to_rad(float(row_by_id[id].yaw_degrees)),-PI,PI))<.0001,id+" original placement")
        var panel:=item.find_child("relief_art__VL_Paper",true,false) as MeshInstance3D
        var frame:=item.find_child("relief_art__VL_Walnut",true,false) as MeshInstance3D
        var mat:=panel.get_active_material(0) as StandardMaterial3D
        if originals.is_empty():
            originals=[panel.mesh,frame.mesh]
            baseline_material=mat
            baseline_frame=frame.get_active_material(0)
        ck(panel.mesh==originals[0] and frame.mesh==originals[1] and frame.get_active_material(0)==baseline_frame,id+" no extra geometry, source wood frame unchanged")
        var visible_meshes:=0;var visible_tris:=0
        for child in item.find_children("*","MeshInstance3D",true,false):
            var mesh:=child as MeshInstance3D
            if mesh.is_visible_in_tree():
                visible_meshes+=1
                visible_tris+=mesh.mesh.surface_get_array_index_len(0)/3
        if id=="dining.wall_art":
            ck(visible_meshes==5 and visible_tris==5492 and mat.albedo_texture==null,"dining room retains complete plaster/brass relief")
        else:
            ck(item.get_meta("gallery_edition","")==EDITIONS[id],id+" room-specific edition")
            ck(mat!=baseline_material and mat.albedo_texture!=null,id+" printed face instead of repeated original")
            ck(visible_meshes==2 and visible_tris==376 and frame.visible and panel.visible,id+" only the original frame and the paper draw")
            if mat!=null and mat.albedo_texture!=null:
                bound+=1
                ck(not inks.has(mat),id+" unique edition material")
                inks.append(mat)
                if shared_texture==null:shared_texture=mat.albedo_texture
                ck(mat.albedo_texture==shared_texture and shared_texture.get_width()==1536 and shared_texture.get_height()==904,id+" single shared atlas")
                ck(shared_texture.get_image().has_mipmaps() and mat.texture_filter==BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC and not mat.texture_repeat and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and mat.roughness>.8 and mat.metallic==0,id+" matte opaque mipmapped paper")
                # The existing plane looks toward -Z; a front viewer's right is
                # local -X. Confirm its four physical corners sample the correct
                # cell in display order, without touching any neighbour cell.
                var arrays:=panel.mesh.surface_get_arrays(0)
                var xyz:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
                var n:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
                var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
                var idx:=["entry.wall_art","gallery.wall_art","upper.wall_art","upper_gallery.wall_art"].find(id)
                var q:=Vector2(idx%2,floori(idx/2.0))*.5
                var ok:=true;var corners:=0
                for v in xyz.size():
                    if n[v].z>-.999 or absf(xyz[v].x)<.8 or absf(xyz[v].y)<.47:continue
                    var st:=uv[v]*Vector2(mat.uv1_scale.x,mat.uv1_scale.y)+Vector2(mat.uv1_offset.x,mat.uv1_offset.y)-q
                    ok=ok and st.x>=0 and st.y>=0 and st.x<=.5 and st.y<=.5
                    ok=ok and ((st.x<.03) if xyz[v].x>0 else (st.x>.47)) and ((st.y<.03) if xyz[v].y>0 else (st.y>.47))
                    corners+=1
                ck(ok and corners==4,id+" oriented front corners match intended atlas quadrant")
        if args.size()==1:
            ck(save_frame(item,args[0].path_join(id.get_slice(".",0)+".glb"))==OK,id+" native visible-material export")
    ck(bound==4,"four distinct printed rooms and one original relief")
    var wood:=root.find_child("bookcase__VL_Paper",true,false) as MeshInstance3D
    ck(wood!=null and wood.get_active_material(0).resource_name=="VL_ClothboundEditions","unrelated book bindings insulated")
    root.free();finish()
func finish()->void:
    print("[VILLA-GALLERY] checks=%d failed=%d"%[checks,failed]);get_tree().quit(int(failed>0))
