extends Node
## The actual living wing material registry & authored rug mesh. No renderer
## screenshots or artificial collision fixtures are needed for the UV checks.
const Builder := preload("res://scripts/world/villa_living_builder.gd")
var checks := 0
var failed := 0

func ck(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
        print("RUG_FAIL ", label)

func image(texture: Texture2D) -> Image:
    var im := texture.get_image()
    if im.is_compressed():
        im.decompress()
    return im

func brightness(im: Image, uv: Vector2, radius: int = 7) -> float:
    var center := Vector2i(uv * Vector2(im.get_size()))
    var total := 0.0
    var count := 0
    for y in range(center.y-radius,center.y+radius+1):
        for x in range(center.x-radius,center.x+radius+1):
            total += im.get_pixel(clampi(x,0,im.get_width()-1),clampi(y,0,im.get_height()-1)).get_luminance()
            count += 1
    return total / count

func _ready() -> void:
    var spec := Builder._json(Builder.SPEC)
    var assets := Builder._resources(spec)
    ck(assets.ok, "real asset library")
    if not assets.ok:
        done();return
    var materials := Builder._materials(assets.scenes,spec.material_bindings)
    ck(materials.ok, "real PBR materials")
    if not materials.ok:
        done();return
    var rug := assets.scenes.rug.instantiate() as Node3D
    add_child(rug)
    var counts := {}
    Builder._apply_materials(rug, materials.shared, counts)
    ck(counts.get("VL_Rug",0)==1, "one rug face bound in the actual prop")
    var m: StandardMaterial3D = materials.shared.VL_Rug
    ck(m.albedo_texture != materials.catalogs.linen.albedo_texture, "new full-face art, not plain repeated linen")
    ck(materials.shared.VL_Curtain.albedo_texture == materials.catalogs.linen.albedo_texture, "curtains keep original texture")
    ck(materials.shared.VL_FabricOat.albedo_texture == materials.catalogs.linen.albedo_texture, "upholstery keeps original texture")
    ck(m.albedo_color.is_equal_approx(Color(.67,.67,.57)), "preserved art direction tint")
    ck(m.albedo_texture.get_width()==2048 and m.normal_texture.get_width()==2048 and m.roughness_texture.get_width()==1024, "bounded 2K color/normal and 1K packed surface map")
    ck(m.metallic==0.0 and m.metallic_texture==null, "dielectric fibres")
    ck(m.roughness_texture_channel==BaseMaterial3D.TEXTURE_CHANNEL_GREEN and m.ao_texture_channel==BaseMaterial3D.TEXTURE_CHANNEL_RED, "correct linear roughness and AO channels")
    ck(m.ao_enabled and m.normal_enabled and not m.texture_repeat, "shallow relief, AO and clamp at outside hem")
    var color := image(m.albedo_texture)
    var normal := image(m.normal_texture)
    var orm := image(m.roughness_texture)
    ck(color.has_mipmaps() and normal.has_mipmaps() and orm.has_mipmaps(), "all maps filter at distance")
    var mesh: MeshInstance3D
    for child in rug.get_children():
        if child is MeshInstance3D and child.get_active_material(0)==m:
            mesh=child
            break
    ck(mesh!=null, "source mesh uses actual override")
    var bounds := mesh.get_aabb().size
    ck(absf(bounds.x-3.65)<.002 and absf(bounds.z-3.9)<.002 and absf(bounds.y-.018)<.002, "original rug dimensions")
    var arr:=mesh.mesh.surface_get_arrays(0)
    var norms:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
    var uvs:PackedVector2Array=arr[Mesh.ARRAY_TEX_UV]
    var verts:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
    var scale:=Vector2(m.uv1_scale.x,m.uv1_scale.y)
    var offset:=Vector2(m.uv1_offset.x,m.uv1_offset.y)
    var uv_error:=0.0
    var samples:=0
    for i in norms.size():
        if norms[i].y>0.95:
            samples+=1
            var p:=verts[i]
            var expected:=Vector2(.5+p.x/3.65,.5+p.z/3.9)
            uv_error=maxf(uv_error,(uvs[i]*scale+offset).distance_to(expected))
    ck(samples>20 and uv_error<.0015, "top UV one complete design mapped to physical perimeter")
    for dir in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
        var axis_extent:=3.65 if dir.x!=0 else 3.9
        var center:=Vector2(.5,.5)
        var border:Vector2=center+dir*(.5-.09/axis_extent)
        var inside:Vector2=center+dir*(.5-.31/axis_extent)
        ck(brightness(color,inside)>brightness(color,border)*1.16, "continuous muted border on "+str(dir))
    var lo:=1.0
    var hi:=0.0
    var rough_lo:=1.0
    var rough_hi:=0.0
    var normal_lo:=1.0
    var normal_hi:=0.0
    for y in range(30,orm.get_height(),37):
        for x in range(30,orm.get_width(),37):
            var o:=orm.get_pixel(x,y)
            lo=minf(lo,o.r);hi=maxf(hi,o.r)
            rough_lo=minf(rough_lo,o.g);rough_hi=maxf(rough_hi,o.g)
    for y in range(30,normal.get_height(),47):
        for x in range(30,normal.get_width(),47):
            var n:=normal.get_pixel(x,y)
            normal_lo=minf(normal_lo,n.r);normal_hi=maxf(normal_hi,n.r)
    ck(lo>.7 and hi>lo, "subtle cavity variation")
    ck(rough_lo>.80 and rough_hi<.99 and rough_hi>rough_lo, "matte wool with varying roughness")
    ck(normal_hi-normal_lo>.025 and normal_hi-normal_lo<.4, "non-flat restrained weave")
    rug.free()
    done()

func done() -> void:
    print("[VILLA-RUG-FINISH] checks=%d failed=%d" % [checks,failed])
    get_tree().quit(int(failed>0))
