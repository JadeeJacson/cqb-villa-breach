extends Node3D
const Plant:=preload("res://scripts/props/prop_plant.gd")
var checks:=0
var failed:=0
var leaves_total:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:failed+=1;print("PLANT_WIND_DISTANCE_FAIL ",label)
func _ready()->void:run.call_deferred()
func snapshot(fx:Node)->Array[Basis]:
    var result:Array[Basis]=[]
    for p:Node3D in fx.pivots:result.append(p.basis)
    return result
func exact(a:Array[Basis],b:Array[Basis])->bool:
    for i in a.size():
        if not a[i].is_equal_approx(b[i]):return false
    return true
func offsets(fx:Node)->Array[Vector2]:
    var result:Array[Vector2]=[]
    for p:Node3D in fx.pivots:
        result.append(Vector2(wrapf(p.rotation.x-float(p.get_meta("base_x")),-PI,PI),
            wrapf(p.rotation.z-float(p.get_meta("base_z")),-PI,PI)))
    return result
func sample(cam:Camera3D,plant:Node3D,fx:Node,d:float,time:float)->Array[Vector2]:
    cam.global_position=plant.global_position+Vector3(0,0,d)
    fx._ph=time-.1;fx._process(.1)
    return offsets(fx)
func export_plant(plant:Node3D,path:String)->Error:
    var group:=Node3D.new();group.name="ActualAmbientPlant";add_child(group)
    var i:=0
    for source:MeshInstance3D in plant.find_children("*","MeshInstance3D",true,false):
        if not source.is_visible_in_tree() or source.mesh==null:continue
        var mesh:=MeshInstance3D.new();mesh.name="Draw_%03d"%i;i+=1;mesh.mesh=source.mesh
        group.add_child(mesh)
        mesh.transform=plant.global_transform.affine_inverse()*source.global_transform
        for s in mesh.mesh.get_surface_count():mesh.set_surface_override_material(s,source.get_active_material(s))
    var doc:=GLTFDocument.new();var state:=GLTFState.new();var err:=doc.append_from_scene(group,state)
    if err==OK:err=doc.write_to_filesystem(state,path)
    group.free();return err
func run()->void:
    var cam:=Camera3D.new();add_child(cam);cam.current=true
    var factories:=[Plant.plant_monstera,Plant.plant_snake,Plant.plant_broadleaf,Plant.plant_hanging,Plant.plant_dead]
    var args:=OS.get_cmdline_user_args()
    var ledger:Dictionary={}
    for factory:Callable in factories:
        var label:=String(factory.get_method())
        var plant:Node3D=factory.call({"amp":.05});add_child(plant)
        var fx:=Plant.plant_fx(plant);fx.set_process(false);fx._seed=222
        var rest:=snapshot(fx);var plant_pose:=plant.transform
        var anchors:Array[Vector3]=[]
        for p:Node3D in fx.pivots:anchors.append(p.position)
        leaves_total+=fx.pivots.size()
        cam.global_position=plant.global_position+Vector3(0,0,20)
        for step in 10:fx._process(.1)
        ck(exact(rest,snapshot(fx)),label+" distant cold start retains authored leaves")
        ck(fx.sway_energy()==0.0,label+" distant cold start has no decorative movement writes")
        var near:=sample(cam,plant,fx,3.0,1.4)
        var active:=snapshot(fx)
        var peak:=0.0;for q in near:peak=maxf(peak,q.length())
        ck(peak>.007 and peak<.075,label+" real nearby breeze retained")
        if args.size()==1 and label=="plant_broadleaf":ck(export_plant(plant,args[0].path_join("near.glb"))==OK,"actual nearby broadleaf export")
        var middle:=sample(cam,plant,fx,11.0,1.4)
        var half_error:=0.0
        for i in near.size():half_error=maxf(half_error,middle[i].distance_to(near[i]*.5))
        ck(half_error<.00002,label+" measured halfway fade")
        if args.size()==1 and label=="plant_broadleaf":ck(export_plant(plant,args[0].path_join("half.glb"))==OK,"actual middle-distance broadleaf export")
        var almost:=sample(cam,plant,fx,13.999,1.4)
        ck(almost.all(func(x):return x.length()<.000002),label+" fades continuously to zero before far")
        sample(cam,plant,fx,14.001,1.4)
        ck(exact(rest,snapshot(fx)),label+" restored authentic authored leaf bases at far")
        if args.size()==1 and label=="plant_broadleaf":ck(export_plant(plant,args[0].path_join("far.glb"))==OK,"actual far broadleaf export")
        var still:=snapshot(fx);var energy:float=fx.sway_energy()
        var phase:float=fx._ph
        for step in 40:fx._process(.1)
        ck(exact(still,snapshot(fx)) and fx.sway_energy()==energy,label+" all far leaf poses and motion energy stop changing")
        ck(absf(fx._ph-phase-4)<.00001,label+" weather time continues without visible motion")
        sample(cam,plant,fx,3.0,1.4)
        ck(exact(active,snapshot(fx)),label+" approach retains same local gust phase")
        var fixed:=plant.transform==plant_pose
        for i in fx.pivots.size():fixed=fixed and fx.pivots[i].position==anchors[i]
        ck(fixed,label+" pot and original leaf anchors unchanged")
        ledger[label]={"leaves":fx.pivots.size(),"peak_rad":peak,"half_error_rad":half_error,"distant_energy":energy}
        print("PLANT_DISTANCE ",label," leaves=",fx.pivots.size()," peak=",peak," half_error=",half_error)
        plant.free()
    ck(leaves_total>30,"actual source vegetation across all five families")
    if args.size()==1:
        var f:=FileAccess.open(args[0].path_join("plants.json"),FileAccess.WRITE)
        ck(f!=null,"actual five-family measurements exported")
        if f:f.store_string(JSON.stringify(ledger,"  "));f.close()
    print("[PLANT-WIND-DISTANCE] checks=%d failed=%d leaves=%d"%[checks,failed,leaves_total])
    AudioManager.request_quit(int(failed>0))
