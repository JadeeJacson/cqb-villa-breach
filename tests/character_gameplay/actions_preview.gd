extends Node3D
const ROWS=[
    ["RELAXED / MUZZLE DOWN",0.0,false,0.0,0],
    ["VISIBLE TARGET LEFT / HEAD + NECK",0.0,false,0.0,-1],
    ["VISIBLE TARGET RIGHT / HEAD + NECK",0.0,false,0.0,1],
    ["RAISE TO AIM / HIGH TARGET",0.0,true,0.0,2],
    ["RUN / TWO-HAND CARRY + ELBOW ABSORPTION",2.55,false,0.0,0],
    ["RUN + AIM / CARRY BLENDS OUT",2.55,true,0.0,0],
    ["CROUCH / RELAXED CARRY",0.0,false,1.0,0],
    ["ACCEPTED SUPPORTED LEAN + AIM",0.0,true,0.0,3]]
var bodies:Array[CharacterBody3D]=[]
var camera:Camera3D
var label:Label
var markers:Array[MeshInstance3D]=[]
var elapsed:=0.0
var previous:=-1
func _ready() -> void:
    seed(20261020);Effects.level_root=self
    var env:=WorldEnvironment.new();var e:=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color(.055,.07,.09);e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color(.68,.77,.88);e.ambient_light_energy=.65;env.environment=e;add_child(env)
    var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-40,-155,0);sun.light_energy=1.6;sun.shadow_enabled=true;add_child(sun)
    var floor_body:=StaticBody3D.new();add_child(floor_body)
    var cs:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(80,.2,80);cs.shape=box;cs.position.y=-.1;floor_body.add_child(cs)
    var fm:=MeshInstance3D.new();var mesh:=BoxMesh.new();mesh.size=box.size;fm.mesh=mesh;fm.position.y=-.1;fm.material_override=Effects.mat(Color(.21,.27,.32));floor_body.add_child(fm)
    bodies=[Enemy.new(),Buddy.new()]
    for i in bodies.size():
        bodies[i].position.x=-1.05 if i==0 else 1.05;add_child(bodies[i]);bodies[i].set_process(false);bodies[i].set_physics_process(false)
        var marker:=MeshInstance3D.new();var sphere:=SphereMesh.new();sphere.radius=.025;sphere.height=.05;marker.mesh=sphere;marker.material_override=Effects.mat(Color(.92,.60,.15));add_child(marker);markers.append(marker)
    camera=Camera3D.new();camera.fov=45;add_child(camera);camera.make_current()
    var canvas:=CanvasLayer.new();add_child(canvas);label=Label.new();label.position=Vector2(22,18);label.add_theme_font_size_override("font_size",19);canvas.add_child(label)
func _physics_process(delta:float) -> void:
    if bodies.is_empty():return
    elapsed+=delta
    var index:=int(elapsed/2.4)
    if index>=ROWS.size():print("[ACTIONS-RECORD] complete states=",ROWS.size());get_tree().quit();return
    var row:Array=ROWS[index]
    if index!=previous:
        for i in bodies.size():bodies[i].position=Vector3(-1.05 if i==0 else 1.05,0,0)
        previous=index
    for i in bodies.size():
        var body:=bodies[i];var rig=body._rig
        body.velocity=Vector3(0,-1,-float(row[1]));body.move_and_slide()
        rig.crouch=row[3];rig.lean=-1.0 if row[4]==3 else 0.0;rig.aim_pitch=-12.0 if row[4]==2 else 0.0
        rig.set_pose_named("aim" if row[2] else "relaxed")
        var target:=body.global_position+Vector3(float(row[4])*.8,1.6,-1.2)
        if row[4]==2:target=body.global_position+Vector3(0,1.95,-1.5)
        markers[i].visible=row[4] in [-1,1,2];markers[i].position=target
        rig.set_gaze_target(target,row[4] in [-1,1,2])
        rig.update(delta,Vector2(body.velocity.x,body.velocity.z).length())
    var center:Vector3=(bodies[0].global_position+bodies[1].global_position)*.5+Vector3(0,.9,0)
    camera.position=center+Vector3(.7,.8,-4.8);camera.look_at(center)
    label.text="M3 / CHARACTER ACTIONS / STAGE A1\n"+str(row[0])+"\nActual Enemy + Buddy / controlled inputs, collision-resolved movement\nOrange marker = supplied visible target; not autonomous perception QA"
