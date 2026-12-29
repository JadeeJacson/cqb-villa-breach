extends Node
## Inspect both real constructors. No synthetic copy for the behavior assertions.
const Props:=preload("res://scripts/props/props_lib.gd")
const G:=preload("res://scripts/props/props_geo.gd")
const B1:=preload("res://scripts/world/villa_basement_builder.gd")
const Dial:=preload("res://scripts/props/archive_clock_finish.gd")
const Fx:=preload("res://scripts/props/prop_clock_fx.gd")
var checks:=0
var failed:=0
var shared_mesh:Mesh
var shared_material:Material
func ck(ok:bool,what:String)->void:
    checks+=1
    if not ok:failed+=1;print("ARCHIVE_CLOCK_FAIL ",what)
func _ready()->void:run.call_deferred()
func finish()->void:print("[ARCHIVE-CLOCK] checks=%d failed=%d"%[checks,failed]);get_tree().quit(int(failed>0))
func store_glb(item:Node3D,file:String)->void:
    var doc:=GLTFDocument.new();var st:=GLTFState.new()
    var err:=doc.append_from_scene(item,st)
    if err==OK:err=doc.write_to_filesystem(st,file)
    ck(err==OK,"native export "+file.get_file())
func physical_front(m:Mesh)->bool:
    var ar:=m.surface_get_arrays(0);var v:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
    var ids:PackedInt32Array=ar[Mesh.ARRAY_INDEX];var ns:PackedVector3Array=ar[Mesh.ARRAY_NORMAL]
    for i in range(0,ids.size(),3):
        var a:=ids[i];var b:=ids[i+1];var c:=ids[i+2]
        var norm:=(v[c]-v[a]).cross(v[b]-v[a])
        if norm.length_squared()<.00000000001 or norm.normalized().dot((ns[a]+ns[b]+ns[c]).normalized())<.99:return false
    return true
func inspect_movement(unit:Node3D,fx:Fx,label:String,radius:float)->void:
    var disk:MeshInstance3D=unit.get_node("PrintedDial")
    var m:=disk.get_active_material(0) as StandardMaterial3D
    var ar:=disk.mesh.surface_get_arrays(0)
    var v:PackedVector3Array=ar[Mesh.ARRAY_VERTEX];var uv:PackedVector2Array=ar[Mesh.ARRAY_TEX_UV]
    var circular:=v.size()==65 and uv.size()==65
    for i in v.size():
        circular=circular and absf(v[i].length()-(0.0 if i==0 else 1.0))<.0001 and absf(v[i].z)<.000001
        circular=circular and uv[i].distance_to(Vector2(.5+.5*v[i].x,.5-.5*v[i].y))<.000001
    ck(circular and physical_front(disk.mesh),label+" is a round opaque single-sided disk, clockwise faces, upright readable UV, no square corners")
    ck(is_equal_approx(unit.scale.x,radius) and is_equal_approx(unit.scale.y,radius),label+" actual dial radius")
    ck(m.resource_name=="ArchiveClockPrintedStock" and m.albedo_texture.resource_path=="res://assets/environment/archive_clock/dial.png" and m.albedo_texture.get_size()==Vector2(512,512),label+" original printed 512-square face")
    ck(m.albedo_texture.get_image().has_mipmaps() and m.texture_filter==BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC and not m.texture_repeat,label+" front stays filtered, matte with clamped mips")
    ck(m.roughness>.8 and m.metallic==0 and m.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and not m.emission_enabled,label+" opaque nonemissive print")
    if shared_mesh==null:shared_mesh=disk.mesh;shared_material=m
    else:ck(shared_mesh==disk.mesh and shared_material==m,"one shared real mesh and imported texture material across different constructions")
    ck(fx.hour.get_parent()==unit.get_node("Hands") and fx.minute.get_parent()==fx.hour.get_parent() and fx.second.get_parent()==fx.hour.get_parent(),label+" existing tick driver bound to all real meshes")
    var prev:=0.0
    var good:=true
    for hand:MeshInstance3D in [fx.hour,fx.minute,fx.second,unit.get_node("HandBoss")]:
        var box: AABB=hand.transform*hand.get_aabb()
        good=good and box.position.z-prev>=.002
        prev=box.end.z
    ck(good,label+" hour, minute, second and solid pin have separated depth planes")
    var pointers:=[fx.hour as MeshInstance3D,fx.minute as MeshInstance3D,fx.second as MeshInstance3D]
    ck(physical_front(pointers[0].mesh) and physical_front(pointers[1].mesh) and physical_front(pointers[2].mesh),label+" extruded hand normals match every rendered face")
    ck(pointers[0].get_aabb().end.y<pointers[1].get_aabb().end.y and pointers[1].get_aabb().end.y<pointers[2].get_aabb().end.y and pointers[0].get_aabb().size.x>pointers[1].get_aabb().size.x,label+" physically different hand silhouettes, not merely painted rectangles")
    ck(pointers[0].get_active_material(0)==pointers[1].get_active_material(0) and pointers[2].get_active_material(0)!=pointers[0].get_active_material(0),label+" graphite hands and separately colored sweep")
    fx.set_process(false);fx._apply_time(60)
    ck(absf(wrapf(rad_to_deg(fx.hour.rotation.z)+305,-180,180))<.002 and absf(wrapf(rad_to_deg(fx.minute.rotation.z)+60,-180,180))<.002,label+" same 10:10 time ratios")
    fx._apply_time(6660.2)
    ck(absf(wrapf(fx.hour.rotation.z,-PI,PI))<.001 and absf(wrapf(fx.minute.rotation.z,-PI,PI))<.001 and absf(wrapf(fx.second.rotation.z,-PI,PI))<.001,label+" controlled noon overlap still uses separate planes")
    fx._apply_time(36.3)
    ck(unit.find_children("*","Light3D",true,false).is_empty() and unit.find_children("*","CollisionObject3D",true,false).is_empty(),label+" decorative only")
func run()->void:
    var cat:=Props.make("clock_wall",{"seed":181});add_child(cat)
    var unit:=cat.get_node_or_null("Visual/ClockMovement") as Node3D
    ck(unit!=null and cat.get_meta("prop")=="clock_wall","real catalogue constructor")
    if unit==null:cat.free();finish();return
    var fx:=cat.get_node("Visual/ClockFx") as Fx
    inspect_movement(unit,fx,"catalog",.1425)
    var bezel:=cat.get_node("Visual/ClockBezel") as MeshInstance3D
    ck(is_equal_approx((bezel.mesh as TorusMesh).outer_radius,.182) and (bezel.mesh as TorusMesh).rings==28 and (bezel.mesh as TorusMesh).ring_segments==8,"retains wood casing envelope but distributes its segments around silhouette")
    # The outer minute track (234/256 of the dial) must clear the apothem
    # of the wooden bezel, not disappear behind it in the actual front view.
    ck(unit.scale.x*234/256.0 < (bezel.mesh as TorusMesh).inner_radius*cos(PI/28)-.002,"minute rail stays visibly inside the real wooden lip")
    ck(G.tri_count(cat)<=970,"catalog remains inside existing 970 triangle budget")
    ck(cat.find_children("*","MeshInstance3D",true,false).size()==7,"seven actual pieces replace 22 old mesh instances")
    print("CLOCK_SOURCE catalog tris=",G.tri_count(cat)," meshes=",cat.find_children("*","MeshInstance3D",true,false).size())
    var holder:=Node3D.new();add_child(holder);var sample:=B1.create(holder)
    ck(sample.get("ok",false),"actual furnished Villa B1 assembly")
    if not sample.get("ok",false):holder.free();cat.free();finish();return
    var art:Node3D=sample.b1_visual.get_node("B1VisibleStage2")
    var mount:=art.get_node_or_null("ArchiveClockMovement")
    ck(mount!=null and not art.has_node("ClockHour") and not art.has_node("ClockMinute"),"actual decorated room no longer contains two frozen hand boxes")
    if mount==null:holder.free();cat.free();finish();return
    var unit2:=mount.get_node("ClockMovement") as Node3D
    var fx2:=mount.get_node("ClockFx") as Fx
    inspect_movement(unit2,fx2,"archive",.1665)
    var rim:MeshInstance3D=art.get_node("ClockRim");var base:MeshInstance3D=art.get_node("ClockFace")
    ck(rim.position.is_equal_approx(Vector3(-3.95,-1.17,-13.865)) and is_equal_approx((rim.mesh as CylinderMesh).top_radius,.19) and is_equal_approx((rim.mesh as CylinderMesh).height,.035),"archive wall mount, outer size and depth unchanged")
    ck(rim.material_override==sample.b1_art_materials.metal and base.material_override==sample.b1_art_materials.paper,"actual archive case retains room materials")
    ck((rim.mesh as CylinderMesh).radial_segments==36 and (base.mesh as CylinderMesh).radial_segments==36 and G.tri_count(rim)+G.tri_count(base)==288,"same 288 casing triangles across a threefold smoother silhouette")
    var skin_z:=base.position.z+(base.mesh as CylinderMesh).height*.5
    ck(unit2.position.z>skin_z+.0005 and unit2.position.z<skin_z+.0025 and unit2.scale.x<.168,"printed circular face fits within original layer, slight real clearance")
    var out:=OS.get_cmdline_user_args()
    if out.size()==1:
        store_glb(cat,out[0].path_join("catalog.glb"))
        # Capture only the real meshes of the existing mount in local space;
        # all behavioral checks above run against the original live room.
        var part:=Node3D.new();part.name="ArchiveClock";add_child(part)
        var meshes:Array=[rim,base];meshes.append_array(unit2.find_children("*","MeshInstance3D",true,false))
        for original:MeshInstance3D in meshes:
            var mi:=MeshInstance3D.new();mi.name=original.name;mi.mesh=original.mesh;mi.material_override=original.material_override
            part.add_child(mi);mi.transform=art.global_transform.affine_inverse()*original.global_transform;mi.position-=rim.position
        print("CLOCK_SOURCE archive tris=",G.tri_count(part)," meshes=",meshes.size());store_glb(part,out[0].path_join("archive.glb"));part.free()
    holder.free();cat.free();finish()
