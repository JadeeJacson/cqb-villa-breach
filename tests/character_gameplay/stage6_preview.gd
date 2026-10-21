extends Node3D
const OldRig=preload("res://tests/character_gameplay/stage6_rig_baseline.gd")
const NewRig=preload("res://scripts/characters/locomotion/gameplay_rig.gd")
const S=preload("res://scripts/characters/hold/pose_solver.gd")
var actors:Array=[]
var camera:Camera3D
var label:Label
var before_label:Label
var after_label:Label
var elapsed:=0.0
var previous:=-1
func text(canvas:CanvasLayer,value:String,pos:Vector2,size:int,color:Color=Color(.90,.93,.96)) -> Label:
    var l:=Label.new();l.text=value;l.position=pos;l.add_theme_font_size_override("font_size",size);l.add_theme_color_override("font_color",color);canvas.add_child(l);return l
func _ready() -> void:
    Effects.level_root=self
    var env:=WorldEnvironment.new();var e:=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color(.045,.06,.08);e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color(.80,.86,.92);e.ambient_light_energy=.65;env.environment=e;add_child(env)
    var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-40,-140,0);sun.light_energy=1.5;sun.shadow_enabled=true;add_child(sun)
    var fill:=DirectionalLight3D.new();fill.rotation_degrees=Vector3(-20,15,0);fill.light_energy=.85;fill.shadow_enabled=false;add_child(fill)
    var ground:=StaticBody3D.new();add_child(ground)
    var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(40,.2,40);shape.shape=box;shape.position.y=-.1;ground.add_child(shape)
    var floor_mesh:=MeshInstance3D.new();var mesh:=BoxMesh.new();mesh.size=box.size;floor_mesh.mesh=mesh;floor_mesh.position.y=-.1;floor_mesh.material_override=Effects.mat(Color(.21,.25,.29));ground.add_child(floor_mesh)
    for i in 2:
        var body:=CharacterBody3D.new();body.collision_layer=2;body.collision_mask=1;body.position.x=-.85 if i==0 else .85;add_child(body)
        var cs:=CollisionShape3D.new();var capsule:=CapsuleShape3D.new();capsule.height=1.78;capsule.radius=.27;cs.shape=capsule;cs.position.y=.90;body.add_child(cs)
        var r=OldRig.new() if i==0 else NewRig.new();r.name="Stage6Rig";body.add_child(r)
        var material:=Effects.mat(Color(.20,.26,.31))
        r.build({"cloth":material,"skin":material,"vest":material,"helmet":material,"boots":material})
        r.set_pose_named("relaxed")
        # Same untextured enemy wardrobe on both, only motion layers differ.
        actors.append({"body":body,"rig":r,"prop":null})
    camera=Camera3D.new();camera.fov=42;camera.position=Vector3(0,1.4,5.3);add_child(camera);camera.look_at(Vector3(0,.95,0));camera.make_current()
    var left_x:=camera.unproject_position(actors[0].body.global_position).x
    var right_x:=camera.unproject_position(actors[1].body.global_position).x
    assert(left_x<right_x,"BEFORE must actually be screen-left")
    print("[STAGE6-PREVIEW] layout before_x=",left_x," after_x=",right_x)
    var canvas:=CanvasLayer.new();add_child(canvas)
    text(canvas,"CHARACTER MOTION / YOUR LATEST FEEDBACK",Vector2(28,18),22)
    before_label=text(canvas,"BEFORE",Vector2(230,58),19,Color(.70,.74,.79));after_label=text(canvas,"AFTER",Vector2(655,58),19,Color(.48,.77,1))
    label=text(canvas,"",Vector2(28,96),18)
    text(canvas,"Production rig + real physical rifle / controlled inputs / not a full gameplay round",Vector2(28,610),14,Color(.68,.74,.80))
func _physics_process(delta:float) -> void:
    elapsed+=delta
    if elapsed>16.5:
        print("[STAGE6-PREVIEW] complete");Effects.level_root=null;get_tree().quit();return
    var stage:=0 if elapsed<2.5 else (1 if elapsed<6 else (2 if elapsed<8.5 else 3))
    label.text=["01  READY / soft forward waist, rounded back, soft knees","02  AIM / head cants toward the primary gun shoulder","03  AIM PROFILE / relaxed forward posture, not an arch","04  CASUAL RIGHT-FORWARD TOSS > KNEEL > SHIVER"][stage]
    if stage==1:
        camera.position=Vector3(0,1.50,3.75);camera.look_at(Vector3(0,1.0,0))
    elif stage==3:
        camera.position=Vector3(.4,1.42,6.2);camera.look_at(Vector3(.4,.89,0))
    else:
        camera.position=Vector3(0,1.38,5.7);camera.look_at(Vector3(0,.89,0))
    before_label.position.x=camera.unproject_position(actors[0].body.global_position).x-before_label.size.x*.5
    after_label.position.x=camera.unproject_position(actors[1].body.global_position).x-after_label.size.x*.5
    for i in 2:
        var a:Dictionary=actors[i];var r=a.rig;var body:CharacterBody3D=a.body
        if stage!=previous:
            body.rotation.y=PI if stage==1 else -PI/2
            r.turn.reset();r.set_pose_named("aim" if stage in [1,2] else "relaxed")
            if stage==3:
                r.update(delta,0);r.begin_surrender(true)
        body.velocity=Vector3(0,-.1,0);body.move_and_slide()
        r.update(delta,0)
        if stage==3 and r.restraint.release_pending:
            var legacy:=Node3D.new();add_child(legacy);legacy.global_position=r.actor.skeleton.to_global(S.point(r.actor.skeleton,"wrist.R"))
            a.prop=r.drop_visual_weapon(legacy);legacy.queue_free();r.restraint.acknowledge_weapon_release()
            print("[STAGE6-PREVIEW] release side=",i," velocity=",a.prop.linear_velocity," spin=",a.prop.angular_velocity)
    previous=stage
