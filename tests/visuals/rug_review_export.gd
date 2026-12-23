extends Node
const Builder := preload("res://scripts/world/villa_living_builder.gd")
func _ready() -> void:
    var args := OS.get_cmdline_user_args()
    var src := Builder._json(Builder.SPEC)
    var assets := Builder._resources(src)
    if not assets.ok:
        print(assets);get_tree().quit(1);return
    var materials := Builder._materials(assets.scenes,src.material_bindings)
    if not materials.ok:
        print(materials);get_tree().quit(1);return
    var plot:=Node3D.new()
    plot.name="TextileStillLife"
    add_child(plot)
    var counts:={}
    # Assemble existing visual prototypes only, a studio image not a level.
    for key in ["rug","coffee_table","coffee_props","armchair"]:
        var item:=assets.scenes[key].instantiate() as Node3D
        plot.add_child(item)
        Builder._apply_materials(item,materials.shared,counts)
        match key:
            "coffee_table", "coffee_props":
                if key=="coffee_props":item.position.y=.43
            "armchair":
                item.position=Vector3(-1.15,0,.6)
                item.rotation.y=deg_to_rad(35.0)
        if key!="rug":continue
        for child in item.get_children():
            if child is not MeshInstance3D:continue
            for s in child.mesh.get_surface_count():
                var m:=child.get_active_material(s) as StandardMaterial3D
                if m.resource_name!="VL_Rug":continue
                var a:Array=child.mesh.surface_get_arrays(s)
                var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
                var ns:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
                var lo:=Vector2(INF,INF);var hi:=Vector2(-INF,-INF)
                for i in uv.size():
                    if ns[i].y>0.95:
                        lo=lo.min(uv[i]);hi=hi.max(uv[i])
                print("rug uv ",lo," ",hi," overrides ",m.uv1_scale," ",m.uv1_offset," ",m.albedo_color," metal ",m.metallic," rough ",m.roughness," AO ",m.ao_enabled)
                print("texture sizes ",m.albedo_texture.get_size()," ",m.normal_texture.get_size()," ",m.roughness_texture.get_size())
                for entry in [["color",m.albedo_texture],["normal",m.normal_texture],["orm",m.roughness_texture]]:
                    var im:Image = entry[1].get_image()
                    if im.is_compressed():im.decompress()
                    im.save_png(args[0]+"-"+entry[0]+".png")
    var gltf:=GLTFDocument.new()
    var state:=GLTFState.new()
    print("export result ",gltf.append_from_scene(plot,state)," ",gltf.write_to_filesystem(state,args[0]+".glb"))
    plot.free()
    get_tree().quit()
