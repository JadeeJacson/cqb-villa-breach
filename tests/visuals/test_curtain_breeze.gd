extends Node3D
## Test actual imported curtains via both production living-wing assembly paths.
const Living := preload("res://scripts/world/villa_living_builder.gd")
const SRC := "res://assets/environment/villa_living/curtain.gltf"
var checks:=0
var failed:=0
func _ready()->void: _run.call_deferred()
func _ok(good:bool,label:String)->void:
    checks+=1
    if not good:
        failed+=1
        print("CURTAIN_FAIL ",label)

func _run()->void:
    var stock := (load(SRC) as PackedScene).instantiate()
    add_child(stock)
    var fixed := stock.get_node("curtain__VL_Curtain") as MeshInstance3D
    var original: Array = fixed.mesh.surface_get_arrays(0)
    var orig_vertices: PackedVector3Array = original[Mesh.ARRAY_VERTEX]
    var backdrop := Node3D.new()
    add_child(backdrop)
    GameState.menu_background_motion=true
    var view := Living.create_backdrop(backdrop)
    _ok(view.get("ok",false),"real menu backdrop built")
    var world := Node3D.new()
    add_child(world)
    var result := Living.create(world)
    _ok(result.get("ok",false),"real living-wing world built")
    var found: Array[MeshInstance3D]=[]
    for host: Node3D in [backdrop,world]:
        var panels := host.find_children("curtain__VL_Curtain","MeshInstance3D",true,false)
        _ok(panels.size()==4,"all four imported panels present")
        for panel in panels: found.append(panel as MeshInstance3D)
    var shared: ArrayMesh
    var max_move:=0.0
    var top_move:=0.0
    var phases: Dictionary={}
    for i in found.size():
        var cloth := found[i]
        var stand := cloth.get_parent()
        var fx := stand.get_node_or_null("CurtainBreeze")
        _ok(fx!=null and cloth.get_blend_shape_count()==2,"production curtain has two breeze shapes")
        if fx==null or cloth.get_blend_shape_count()!=2: continue
        fx.set_process(false)
        if shared == null: shared=cloth.mesh
        _ok(cloth.mesh==shared,"all same imported asset share one generated shape mesh")
        var rail:=stand.get_node("curtain__VL_BlackMetal") as MeshInstance3D
        var loops:=stand.get_node("curtain__VL_Brass") as MeshInstance3D
        var rail_pose:=rail.transform
        var loop_pose:=loops.transform
        var rail_mesh:=rail.mesh
        var loops_mesh:=loops.mesh
        var real_mat:=cloth.get_active_material(0) as StandardMaterial3D
        _ok(real_mat.resource_name=="VL_Curtain" and real_mat.albedo_texture!=null and real_mat.normal_texture!=null,"real bound linen material retained")
        _ok(stand.find_children("*","CollisionObject3D",true,false).is_empty(),"fabric animation introduces no collision object")
        for k in [0,1]:
            cloth.set_blend_shape_value(k,0.0)
        var neutral:=cloth.bake_mesh_from_current_blend_shape_mix()
        _ok(neutral!=null and neutral.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]==orig_vertices,"zero blend is original imported positions")
        var rest_bounds:=fixed.mesh.get_aabb()
        for k in [0,1]:
            cloth.set_blend_shape_value(k,1.0)
            cloth.set_blend_shape_value(1-k,0.0)
            var mixed:=cloth.bake_mesh_from_current_blend_shape_mix()
            _ok(mixed!=null,"engine bakes actual blended mesh")
            if mixed==null:continue
            var a:=mixed.surface_get_arrays(0)
            var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
            var normals:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
            var md:=0.0
            var top:=0.0
            var finite:=true
            for z in p.size():
                var d:=p[z].distance_to(orig_vertices[z])
                md=maxf(md,d)
                if orig_vertices[z].y>rest_bounds.end.y-.005:top=maxf(top,d)
                finite=finite and p[z].is_finite() and normals[z].is_finite() and absf(normals[z].length()-1)<.01
            max_move=maxf(max_move,md)
            top_move=maxf(top_move,top)
            _ok(md>.015 and md<.05 and top<.0001,"cloth hem moves gently; top stays sewn to track")
            _ok(finite and a[Mesh.ARRAY_TEX_UV]==original[Mesh.ARRAY_TEX_UV] and a[Mesh.ARRAY_INDEX]==original[Mesh.ARRAY_INDEX],"corrected shape normals; UV and topology preserved")
        fx._process(1.5)
        var w:=Vector2(cloth.get_blend_shape_value(0),cloth.get_blend_shape_value(1))
        phases[w]=true
        _ok(w.x>=0 and w.y>=0 and w.x+w.y<=1.0001,"one bounded continuous mix per panel")
        fx._process(.37)
        var next:=Vector2(cloth.get_blend_shape_value(0),cloth.get_blend_shape_value(1))
        _ok(w.distance_to(next)>.001,"actual controller advances fabric blend")
        if i==0:
            GameState.menu_background_motion=false
            fx._process(2.0)
            var still:=Vector2(cloth.get_blend_shape_value(0),cloth.get_blend_shape_value(1))
            _ok(still.is_equal_approx(next),"saved still-preview choice freezes even the curtain")
            GameState.menu_background_motion=true
            fx._process(.37)
            _ok(not still.is_equal_approx(Vector2(cloth.get_blend_shape_value(0),cloth.get_blend_shape_value(1))),"preview can resume")
        if i==4:
            GameState.menu_background_motion=false
            fx._process(.37)
            var local:=Vector2(cloth.get_blend_shape_value(0),cloth.get_blend_shape_value(1))
            _ok(not next.is_equal_approx(local),"menu preference does not change ambient animation in actual world")
            GameState.menu_background_motion=true
        _ok(rail.transform==rail_pose and loops.transform==loop_pose and rail.mesh==rail_mesh and loops.mesh==loops_mesh,"rod and rings never deform")
    _ok(phases.size()>1,"curtains have distinct phases instead of identical motion")
    print("[CURTAIN-SAMPLE] panels=%d peak_m=%.6f top_m=%.7f phases=%d" % [found.size(),max_move,top_move,phases.size()])
    print("[CURTAIN-BREEZE] checks=%d failed=%d" % [checks,failed])
    AudioManager.request_quit(mini(failed,1))
