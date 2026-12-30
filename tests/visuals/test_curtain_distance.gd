extends Node3D
const Living:=preload("res://scripts/world/villa_living_builder.gd")
const FX:=preload("res://scripts/world/curtain_breeze.gd")
const SRC:="res://assets/environment/villa_living/curtain.gltf"
var checks:=0
var failed:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:failed+=1;print("CURTAIN_DISTANCE_FAIL ",label)
func _ready()->void:run.call_deferred()
func weight(cloth:MeshInstance3D)->Vector2:
    return Vector2(cloth.get_blend_shape_value(0),cloth.get_blend_shape_value(1)) if cloth.get_blend_shape_count()==2 else Vector2.ZERO
func all_stock(items:Array[Node],stock:Mesh)->bool:
    for fx in items:
        if fx.fabric.mesh!=stock or fx.fabric.get_blend_shape_count()!=0:return false
    return true
func all_moving(items:Array[Node],stock:Mesh)->bool:
    for fx in items:
        if fx.fabric.mesh==stock or fx.fabric.get_blend_shape_count()!=2:return false
    return true
func put(cam:Camera3D,cloth:MeshInstance3D,stock:Mesh,d:float)->void:
    cam.global_position=cloth.to_global(stock.get_aabb().get_center())+Vector3(0,0,d)
func sample(fx:Node,t:float)->Vector2:
    fx._clock=t-.1;fx._process(.1)
    return weight(fx.fabric)
func save(fx:Node,path:String)->Error:
    var actual:MeshInstance3D=fx.fabric
    var mesh:Mesh=actual.bake_mesh_from_current_blend_shape_mix() if actual.get_blend_shape_count()>0 else actual.mesh
    var group:=Node3D.new();group.name="NativeCurtainReview";add_child(group)
    for item:MeshInstance3D in fx.get_parent().find_children("*","MeshInstance3D",true,false):
        var piece:=MeshInstance3D.new();piece.name=item.name;piece.mesh=mesh if item==actual else item.mesh
        group.add_child(piece);piece.transform=fx.get_parent().global_transform.affine_inverse()*item.global_transform
        for i in piece.mesh.get_surface_count():piece.set_surface_override_material(i,item.get_active_material(i))
    var doc:=GLTFDocument.new();var state:=GLTFState.new()
    var err:=doc.append_from_scene(group,state)
    if err==OK:err=doc.write_to_filesystem(state,path)
    group.free()
    return err
func run()->void:
    var previous_motion:=GameState.menu_background_motion
    var previous_reduced:=GameState.ui_reduced_motion
    GameState.ui_reduced_motion=false
    GameState.menu_background_motion=false
    var cam:=Camera3D.new();add_child(cam);cam.position=Vector3(0,15,30);cam.current=true
    var stamp:=(load(SRC) as PackedScene).instantiate()
    var stock:Mesh=stamp.get_node("curtain__VL_Curtain").mesh
    stamp.free()
    var host:=Node3D.new();add_child(host)
    var result:=Living.create_backdrop(host)
    ck(result.ok,"actual furnished backdrop with four native curtains")
    if not result.ok:finish(previous_motion,previous_reduced);return
    var items:=host.find_children("CurtainBreeze","Node",true,false)
    ck(items.size()==4,"all four production curtain controllers")
    ck(all_stock(items,stock),"cold still menu uses original unanimated mesh for all four")
    ck(FX._animated_mesh==null,"cold still menu never builds shape bank")
    ck(items.all(func(c):return not c.is_processing()),"still menu has no per-frame fabric callbacks")
    GameState.menu_background_motion=true
    for fx in items:fx._process(.1)
    ck(all_stock(items,stock),"camera distant from every curtain uses four original resources")
    ck(FX._animated_mesh==null,"distant first update never builds shape bank")
    var main:Node=items[0];var cloth:MeshInstance3D=main.fabric
    var paint:=cloth.get_active_material(0)
    var rod:MeshInstance3D=main.get_parent().get_node("curtain__VL_BlackMetal")
    var rings:MeshInstance3D=main.get_parent().get_node("curtain__VL_Brass")
    var fixed:=[rod.mesh,rings.mesh,rod.transform,rings.transform]
    cam.global_position=Vector3(-5,1.5,0)
    for fx in items:fx._process(.1)
    ck(all_moving(items,stock),"all nearby curtains enable real blended surfaces")
    var bank:=cloth.mesh
    ck(items.all(func(c):return c.fabric.mesh==bank),"all nearby curtains share one cooked mesh")
    ck(cloth.get_active_material(0)==paint,"native linen material preserved")
    var t:=2.0
    put(cam,cloth,stock,3.0)
    var near:=sample(main,t)
    ck(near.length()>.05,"visible native near breeze")
    var args:=OS.get_cmdline_user_args()
    if args.size()==1:ck(save(main,args[0].path_join("near.glb"))==OK,"native close mesh bake export")
    put(cam,cloth,stock,13.0)
    var halfway:=sample(main,t)
    ck(halfway.distance_to(near*.5)<.0001,"middle distance continuously halves existing breeze")
    if args.size()==1:ck(save(main,args[0].path_join("half.glb"))==OK,"native intermediate mesh bake export")
    put(cam,cloth,stock,15.999)
    ck(sample(main,t).length()<.000001,"fade reaches original before the discrete swap")
    put(cam,cloth,stock,16.001)
    ck(sample(main,t)==Vector2.ZERO and cloth.mesh==stock and cloth.get_active_material(0)==paint,"far returns exact original mesh and bound linen")
    if args.size()==1:ck(save(main,args[0].path_join("far.glb"))==OK,"native far original mesh export")
    put(cam,cloth,stock,3.0)
    ck(sample(main,t).distance_to(near)<.0001 and cloth.mesh==bank,"approach retains phase and reuses same single cooked resource")
    GameState.menu_background_motion=false
    var frozen:=weight(cloth);var clock:float=main._clock
    main._process(.8)
    ck(not main.is_processing() and main._clock==clock and cloth.mesh==bank and weight(cloth)==frozen,"still preference freezes current pose rather than resetting it")
    GameState.menu_background_motion=true
    main._process(.8)
    ck(main.is_processing() and weight(cloth).distance_to(frozen)>.01,"resuming continues from same clock")
    ck([rod.mesh,rings.mesh,rod.transform,rings.transform]==fixed,"metal track and rings unchanged")
    cam.global_position=Vector3(0,15,30)
    for fx in items:fx._process(.2)
    ck(all_stock(items,stock),"all four distant curtains restore stock draw meshes")
    var original:=stock as ArrayMesh
    var surface:=RenderingServer.mesh_get_surface(stock.get_rid(),0)
    print("CURTAIN_DISTANCE near_vertices=",stock.surface_get_array_len(0)," source_shadow=",original.shadow_mesh!=null," source_lod_levels=",surface.get("lods",[]).size()," near_mix=",near," half_mix=",halfway)
    ck(original.shadow_mesh!=null,"source has actual optimized shadow resource")
    ck(items.all(func(c):return (c.fabric.mesh as ArrayMesh).shadow_mesh==original.shadow_mesh),"far four keep exact native shadow resource")
    if args.size()==1:
        var f:=FileAccess.open(args[0].path_join("weights.json"),FileAccess.WRITE)
        f.store_string(JSON.stringify({"near":[near.x,near.y],"half":[halfway.x,halfway.y],"far":[weight(cloth).x,weight(cloth).y],"stock":all_stock(items,stock),"vertices":stock.surface_get_array_len(0),"source_shadow":original.shadow_mesh!=null,"source_lods":surface.get("lods",[]).size()},"  "));f.close()
    host.free()
    finish(previous_motion,previous_reduced)
func finish(previous_motion:bool,previous_reduced:bool)->void:
    GameState.ui_reduced_motion=previous_reduced;GameState.menu_background_motion=previous_motion
    print("[CURTAIN-DISTANCE] checks=%d failed=%d"%[checks,failed])
    AudioManager.request_quit(int(failed>0))
