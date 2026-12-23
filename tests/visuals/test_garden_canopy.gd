extends Node3D
## Instantiate the same furnished assembly as the real Villa and menu. All
## measurements below come from its original leaf charts and its native mix.
const Living:=preload("res://scripts/world/villa_living_builder.gd")
const FX:=preload("res://scripts/world/garden_canopy_breeze.gd")
const Writer:=preload("res://tests/visuals/garden_canopy_export.gd")
var checks:=0
var failed:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failed+=1
        print("CANOPY_FAIL ",label)
func _ready()->void:run.call_deferred()
func finish()->void:
    print("[GARDEN-CANOPY] checks=%d failed=%d"%[checks,failed])
    AudioManager.request_quit(int(failed>0))
func weights(f:Node)->Vector4:
    var leaf:MeshInstance3D=f.foliage[0]
    return Vector4(leaf.get_blend_shape_value(0),leaf.get_blend_shape_value(1),leaf.get_blend_shape_value(2),leaf.get_blend_shape_value(3))
func sample(f:Node,t:float)->Vector4:
    f._clock=0
    f._process(t)
    return weights(f)
func at(cam:Camera3D,stand:Node3D,d:float)->void:
    cam.global_position=stand.to_global(Vector3(0,1.8,0))+Vector3(0,0,d)
func run()->void:
    var prev_motion:=GameState.menu_background_motion;var prev_reduced:=GameState.ui_reduced_motion
    GameState.menu_background_motion=false;GameState.ui_reduced_motion=false
    var world:=Node3D.new();add_child(world)
    var result:=Living.create(world);ck(result.get("ok",false),"furnished world built")
    var menu:=Node3D.new();add_child(menu)
    var view:=Living.create_backdrop(menu);ck(view.get("ok",false),"furnished menu built")
    var tree:=world.find_child("garden_tree_a",true,false) as Node3D
    if tree==null:ck(false,"missing real tree");finish();return
    var out:=OS.get_cmdline_user_args()
    if out.size()==1:ck(Writer.save(self,tree,out[0].path_join("rest.glb")),"native untouched rest export")
    var fx:=tree.get_node_or_null("GardenCanopyBreeze")
    if fx==null:ck(false,"existing real tree should respond to breeze");finish();return
    var all_fx:Array[Node]=[];var fixed:Dictionary={}
    for host:Node3D in [world,menu]:
        var list:=host.find_children("GardenCanopyBreeze","Node",true,false)
        ck(list.size()==2,"only two actual outdoor placements")
        for f:Node in list:
            var parent:=f.get_parent()
            ck(parent.get_meta("instance_id") in ["garden.tree_a","garden.tree_b"],"exact placed outdoor tree")
            ck(parent.find_children("*","MeshInstance3D",true,false).size()==5 and f.foliage.size()==2,"five real material batches, only two foliage")
            ck(not f._dynamic,"initial still silhouette is original mesh")
            for part:MeshInstance3D in parent.find_children("*","MeshInstance3D",true,false):
                if not part in f.foliage:fixed[part]=[part.mesh,part.transform,part.get_active_material(0)]
            all_fx.append(f)
    ck(all_fx.size()==4 and fixed.size()==12,"two trees each in world and backdrop, three fixed surfaces each")
    if all_fx.size()!=4:finish();return
    fx._process(.3)
    ck(not fx._dynamic and FX._cache.is_empty(),"no active camera never asks for animated geometry")
    var cam:=Camera3D.new();add_child(cam);cam.current=true
    at(cam,tree,30.0)
    for f in all_fx:f._process(1.0)
    ck(FX._cache.is_empty(),"no bake/geometry allocation for distant or initially still trees")
    var menu_fx:=all_fx[2]
    at(cam,tree,3.0);menu_fx._process(.7)
    ck(not menu_fx._dynamic and not menu_fx.is_processing(),"fresh still menu keeps original shadow/foliage resources up close")
    var started:=Time.get_ticks_usec();fx._process(.001)
    var cold_usec:=Time.get_ticks_usec()-started
    ck(fx._dynamic and FX._cache.size()==2,"nearby real tree opens exactly two reusable cooked resources")
    GameState.menu_background_motion=true
    for f in all_fx:
        f._process(.5)
        ck(f._dynamic and f.is_processing(),"world and active menu run near trees")
        for i in f.foliage.size():
            var leaf:MeshInstance3D=f.foliage[i]
            var original:ArrayMesh=f._original[i]
            ck(leaf.mesh==FX._cache[original] and leaf.get_blend_shape_count()==4,"four bases shared by every occurrence of each original surface")
            var zero:Array=leaf.mesh.surface_get_arrays(0);var orig:Array=original.surface_get_arrays(0)
            ck(leaf.mesh.resource_path==FX.BANKS[String(leaf.name)] and orig[Mesh.ARRAY_VERTEX]==zero[Mesh.ARRAY_VERTEX] and orig[Mesh.ARRAY_TEX_UV]==zero[Mesh.ARRAY_TEX_UV] and orig[Mesh.ARRAY_INDEX]==zero[Mesh.ARRAY_INDEX],"cooked neutral matches real current source without changing order/UV")
            ck(leaf.mesh.surface_get_material(0)==original.surface_get_material(0) and leaf.mesh.custom_aabb.encloses(original.get_aabb()),"source material and enlarged native bounds correctly bound")
            var texture:=leaf.get_active_material(0) as StandardMaterial3D
            ck(texture==f._paints[i] and texture!=null and texture.albedo_texture!=null and texture.normal_texture!=null,"real tinted and normal-mapped material override")
            var base:=RenderingServer.mesh_get_surface(original.get_rid(),0)
            var animated:=RenderingServer.mesh_get_surface(leaf.mesh.get_rid(),0)
            ck(base.lods.size()==1 and base.lods==animated.lods,"same compact LOD index bytes and threshold")
            ck(original.shadow_mesh!=null and (leaf.mesh as ArrayMesh).shadow_mesh==null,"far targets have source shadow mesh, close moving shapes do not cast static silhouette")
    var times:=Vector2.ZERO;var extrema:=Vector2(-1,-1);var good:=true;var continuous:=true
    var previous:=Vector4.ZERO;var phase_different:=false;var start_small:=false
    for step in range(1,361):
        var t:=float(step)/30
        var w:=sample(fx,t)
        if step==1:start_small=w.length()<.003
        good=good and w.is_finite() and w.x>=0 and w.y>=0 and w.z>=0 and w.w>=0 and w.x+w.y+w.z+w.w<=.8801
        continuous=continuous and w.distance_to(previous)<.07;previous=w
        if w.x>extrema.x:extrema.x=w.x;times.x=t
        if w.y>extrema.y:extrema.y=w.y;times.y=t
        if w.distance_to(sample(all_fx[1],t))>.12:phase_different=true
    ck(start_small and continuous,"quiet load-in and smooth sampling through two gusts")
    ck(good and extrema.x>.30 and extrema.y>.30 and phase_different,"bounded nonnegative leading/reverse gusts; distinct placed-tree phases")
    var peak:=0.0;var min_peak:=1.0;var pinned:=0.0;var total_tips:=0
    for j in 2:
        sample(fx,times[j])
        if out.size()==1:ck(Writer.save(self,tree,out[0].path_join("gust-a.glb" if j==0 else "gust-b.glb")),"real native positive/negative gust snapshot")
        for i in fx.foliage.size():
            var leaf:MeshInstance3D=fx.foliage[i]
            var a:Array=fx._original[i].surface_get_arrays(0);var b:=leaf.bake_mesh_from_current_blend_shape_mix().surface_get_arrays(0)
            var roots:=0;var tips:=0;var motion:=0.0;var finite:=true
            for k in a[Mesh.ARRAY_VERTEX].size():
                var p:Vector3=a[Mesh.ARRAY_VERTEX][k];var q:Vector3=b[Mesh.ARRAY_VERTEX][k]
                var d:float=p.distance_to(q)*leaf.scale.x
                if a[Mesh.ARRAY_TEX_UV][k].y>.999:roots+=1;pinned=maxf(pinned,d)
                if a[Mesh.ARRAY_TEX_UV][k].y<.001:tips+=1;motion=maxf(motion,d)
                var n:Vector3=b[Mesh.ARRAY_NORMAL][k]
                finite=finite and q.is_finite() and n.is_finite() and absf(n.length()-1)<.012
            peak=maxf(peak,motion);min_peak=minf(min_peak,motion);total_tips+=tips
            ck(roots==2*int(FX.SURFACES[String(leaf.name)]) and tips==roots and pinned<.000002,"coincident real petiole roots pinned")
            ck(motion>.008 and motion<.04 and finite,"visible but bounded tip deflection and finite normals")
            ck(a[Mesh.ARRAY_TEX_UV]==b[Mesh.ARRAY_TEX_UV] and a[Mesh.ARRAY_INDEX]==b[Mesh.ARRAY_INDEX],"original native UVs and topology")
    var near_w:=sample(fx,times.x)
    at(cam,tree,11.0)
    ck(sample(fx,times.x).distance_to(near_w*.5)<.0001,"smoothstep half fade at eleven metres")
    at(cam,tree,12.999);ck(sample(fx,times.x).length()<.00001,"imperceptible transition before far swap")
    at(cam,tree,13.01);fx._process(.1)
    ck(not fx._dynamic and fx.foliage[0].mesh==fx._original[0] and fx.foliage[1].mesh==fx._original[1],"far/tree returns identical stock shadow/geometry resources")
    at(cam,tree,3.0);ck(sample(fx,times.x).distance_to(near_w)<.00001,"approach reuses cache and original phase")
    for reduced in [false,true]:
        GameState.menu_background_motion=true;GameState.ui_reduced_motion=false
        var before:=sample(menu_fx,2.0);var world_before:=sample(fx,2.0)
        if reduced:GameState.ui_reduced_motion=true
        else:GameState.menu_background_motion=false
        menu_fx._process(.6);fx._process(.6)
        ck(not menu_fx.is_processing() and weights(menu_fx)==before and menu_fx._clock==2.0,"both still preferences freeze pose/clock")
        ck(fx.is_processing() and weights(fx).distance_to(world_before)>.02,"menu preference does not change actual outdoor world")
        GameState.ui_reduced_motion=false;GameState.menu_background_motion=true;menu_fx._process(.6)
        ck(menu_fx.is_processing() and weights(menu_fx).distance_to(before)>.02,"resume from frozen time")
    var unchanged:=true
    for part:MeshInstance3D in fixed:unchanged=unchanged and fixed[part]==[part.mesh,part.transform,part.get_active_material(0)] and part.get_blend_shape_count()==0
    ck(unchanged,"all twelve actual trunks/stems, pots, and soil unchanged")
    print("CANOPY_SAMPLE leaves/tree=196 baked_poses=2 root_drift_m=%.8f peak_tip_m=%.6f min_batch_peak=%.6f times=%s cold_first_near_usec=%d logical_shape_bytes=784000"%[pinned,peak,min_peak,times,cold_usec])
    GameState.ui_reduced_motion=prev_reduced;GameState.menu_background_motion=prev_motion
    world.free();menu.free();finish()
