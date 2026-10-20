extends Node3D
const F=preload("res://tests/character_gameplay/refinement_fixture.gd")
const S=preload("res://scripts/characters/hold/pose_solver.gd")
const U=preload("res://scripts/characters/locomotion/tactical_upper_body.gd")
const T=preload("res://scripts/characters/actions/turn_in_place.gd")
const R=preload("res://scripts/characters/actions/restraint_timeline.gd")
const P=preload("res://scripts/characters/actions/restraint_pose.gd")
const OldT=preload("res://tests/character_gameplay/refinement_turn_in_place_baseline.gd")
const OldR=preload("res://tests/character_gameplay/refinement_restraint_timeline_baseline.gd")
const OldP=preload("res://tests/character_gameplay/refinement_restraint_pose_baseline.gd")
var actors:Array=[]
var elapsed:=0.0
var phase_label:Label
var contract:Dictionary
var previous_stage:=-1
func mat(color:Color) -> StandardMaterial3D:
    var m:=StandardMaterial3D.new();m.albedo_color=color;m.roughness=.85;return m
func label(text:String,pos:Vector2,size:int,color:Color=Color(.88,.92,.96)) -> Label:
    var l:=Label.new();l.text=text;l.position=pos;l.add_theme_font_size_override("font_size",size);l.add_theme_color_override("font_color",color);$CanvasLayer.add_child(l);return l
func _ready() -> void:
    var env:=WorldEnvironment.new();var e:=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color(.045,.06,.08);e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color(.80,.86,.92);e.ambient_light_energy=.65;env.environment=e;add_child(env)
    var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-40,-140,0);sun.light_energy=1.5;sun.shadow_enabled=true;add_child(sun)
    var floor_body:=StaticBody3D.new();add_child(floor_body)
    var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(40,.2,40);shape.shape=box;shape.position.y=-.1;floor_body.add_child(shape)
    var floor_mesh:=MeshInstance3D.new();var mesh:=BoxMesh.new();mesh.size=box.size;floor_mesh.mesh=mesh;floor_mesh.position.y=-.1;floor_mesh.material_override=mat(Color(.21,.25,.29));floor_body.add_child(floor_mesh)
    contract=F.contract()
    for i in 2:
        var f:=F.make(self);f.body.position.x=.88 if i==0 else -.88
        f["turn"]=OldT.new() if i==0 else T.new();f["timeline"]=OldR.new() if i==0 else R.new();f["pose"]=OldP.new() if i==0 else P.new();f.pose.build(f.sk,f.cache)
        f["entry"]=[];f["entry_feet"]={};f["entry_hands"]={};f["dropped"]=false
        for m:MeshInstance3D in f.meshes:
            for j in m.mesh.get_surface_count():
                var source:=m.get_active_material(j) as StandardMaterial3D
                if source!=null:
                    var material:=source.duplicate() as StandardMaterial3D;material.normal_enabled=false;m.set_surface_override_material(j,material)
        actors.append(f)
    var camera:=Camera3D.new();camera.fov=42;camera.position=Vector3(0,1.35,-4.8);add_child(camera);camera.look_at(Vector3(0,.88,0));camera.make_current()
    var canvas:=CanvasLayer.new();canvas.name="CanvasLayer";add_child(canvas)
    label("CHARACTER MOTION / REFINEMENT",Vector2(28,18),23)
    label("BEFORE",Vector2(230,58),19,Color(.70,.74,.79))
    label("AFTER",Vector2(655,58),19,Color(.48,.77,1))
    phase_label=label("",Vector2(28,96),18)
    label("Native skinned assets + production action layers / controlled inputs / 24 fps",Vector2(28,610),15,Color(.68,.74,.80))
func stand(f:Dictionary,after:bool,delta:float,turning:bool=false,crouched:bool=false) -> void:
    var sk:Skeleton3D=f.sk;S.apply(sk,f.cache.crouch_ready if crouched else f.cache.ready_idle)
    if after and not crouched:U.natural_stand(sk,1)
    var hand:=sk.get_bone_global_pose(sk.find_bone("wrist.R"));hand.origin+=Vector3(0,-.08,-.025)
    S.arm(sk,"R",hand,S.point(sk,"upperarm01.R")+Vector3(-.16,-.40,-.05))
    U.weapon_carry(sk,contract.support,1,0,0,0,contract.butt)
    if turning:f.turn.apply(sk,f.body.global_transform,delta,0,crouched)
    var yaw:float=f.turn.upper_yaw if turning else f.body.rotation.y
    U.orient_head(sk,Basis(Vector3.UP,yaw)*Vector3.FORWARD)
func drop(f:Dictionary,after:bool) -> void:
    var sk:Skeleton3D=f.sk;var prop:=RigidBody3D.new();prop.mass=1.4;prop.collision_mask=1;prop.collision_layer=0;prop.linear_damp=1.2;prop.angular_damp=6
    var material:=PhysicsMaterial.new();material.friction=1;material.bounce=.02;prop.physics_material_override=material
    add_child(prop);prop.global_position=sk.to_global(S.point(sk,"wrist.R"))
    var bounds:=AABB();var first:=true
    for source:MeshInstance3D in f.meshes:
        if not String(source.name).begins_with("TrainingRifle"):continue
        var baked:=F.bake_prop(sk,source,prop.global_transform.affine_inverse()*sk.global_transform)
        var m:=MeshInstance3D.new();m.mesh=baked
        for j in source.mesh.get_surface_count():m.set_surface_override_material(j,source.get_active_material(j))
        prop.add_child(m);source.visible=false
        bounds=baked.get_aabb() if first else bounds.merge(baked.get_aabb());first=false
    var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=bounds.size+Vector3.ONE*.02;shape.shape=box;shape.position=bounds.get_center();prop.add_child(shape)
    if after:P.toss_released_weapon(prop,f.body.global_basis)
    else:prop.linear_velocity=Vector3(.15,.30,.10);prop.angular_velocity=Vector3(.3,.65,-.45)
    f.dropped=true
func _physics_process(delta:float) -> void:
    elapsed+=delta
    if elapsed>17.8:print("[REFINEMENT-PREVIEW] complete");get_tree().quit();return
    var stage:=0
    if elapsed>=2.5 and elapsed<5:stage=1
    elif elapsed>=5 and elapsed<7.5:stage=2
    elif elapsed>=7.5 and elapsed<10:stage=3
    elif elapsed>=10:stage=4
    var names:=["01  NEUTRAL STAND / profile: upright balance, soft knees","02  LEFT TURN / larger planted steps","03  RIGHT TURN / reversal and weight transfer","04  FAST 180 / fewer steps, earlier alignment","05  RIGHT-FORWARD TOSS > KNEEL > SOFT SHIVER"]
    phase_label.text=names[stage]
    for i in 2:
        var f:Dictionary=actors[i];var after:bool=i==1
        if stage==0:
            f.body.rotation.y=PI/2;stand(f,after,delta)
        elif stage<=3:
            if stage==1 and previous_stage==0:f.body.rotation.y=0;stand(f,after,delta,true)
            if stage==1:f.body.rotation.y=deg_to_rad(70)*clampf((elapsed-2.5)/1.6,0,1)
            elif stage==2:f.body.rotation.y=deg_to_rad(70)-deg_to_rad(125)*clampf((elapsed-5)/1.6,0,1)
            elif stage==3:f.body.rotation.y=deg_to_rad(125)
            stand(f,after,delta,true)
        else:
            if previous_stage!=4:
                f.body.rotation.y=0;stand(f,after,delta)
                f.entry=S.snapshot(f.sk)
                for side:String in ["L","R"]:f.entry_feet[side]=f.sk.get_bone_global_pose(f.sk.find_bone("foot."+side));f.entry_hands[side]=f.sk.get_bone_global_pose(f.sk.find_bone("wrist."+side))
                f.timeline.begin_surrender(true)
            f.timeline.advance(delta)
            var sample:Dictionary=f.timeline.sample()
            if f.timeline.clock<=R.RELEASE_TIME:
                f.pose.lower_weapon(f.sk,contract.support,contract.butt,f.entry,sample.lower)
                for side:String in ["L","R"]:f.entry_hands[side]=f.sk.get_bone_global_pose(f.sk.find_bone("wrist."+side))
            else:f.pose.apply(f.sk,sample,f.entry,f.entry_feet,f.entry_hands)
            if f.timeline.release_pending:
                drop(f,after);f.timeline.acknowledge_weapon_release()
    previous_stage=stage
