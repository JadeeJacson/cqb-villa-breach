extends Node3D
const SEQUENCE=[
    ["STAND LEFT",0.0,-1.0,0], ["STAND RIGHT",0.0,1.0,0],
    ["CROUCH LEFT",1.0,-1.0,0], ["CROUCH RIGHT",1.0,1.0,0],
    ["STAND LEFT",0.0,-1.0,1], ["STAND RIGHT",0.0,1.0,1],
    ["CROUCH LEFT",1.0,-1.0,1], ["CROUCH RIGHT",1.0,1.0,1]]
const STATE_SECONDS:=2.7
var actors:Array[CharacterBody3D]=[]
var camera:Camera3D
var label:Label
var tick:=0.0
var previous:=-1
func _ready() -> void:
    seed(20261020);Effects.level_root=self
    var env:=WorldEnvironment.new();var e:=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color(.055,.07,.09);e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color(.68,.77,.88);e.ambient_light_energy=.65;env.environment=e;add_child(env)
    var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-40,-155,0);sun.light_energy=1.6;sun.shadow_enabled=true;add_child(sun)
    var floor_body:=StaticBody3D.new();add_child(floor_body)
    var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(60,.2,60);shape.shape=box;shape.position.y=-.1;floor_body.add_child(shape)
    var floor_mesh:=MeshInstance3D.new();var floor_box:=BoxMesh.new();floor_box.size=box.size;floor_mesh.mesh=floor_box;floor_mesh.position.y=-.1;floor_mesh.material_override=Effects.mat(Color(.21,.27,.32));floor_body.add_child(floor_mesh)
    var buddy:=Buddy.new();buddy.position.x=-1.05;add_child(buddy);actors.append(buddy)
    var enemy:=Enemy.new();enemy.position.x=1.05;add_child(enemy);actors.append(enemy)
    for body in actors:body.set_process(false);body.set_physics_process(false)
    camera=Camera3D.new();camera.fov=50;camera.position=Vector3(4.5,2.8,-6.5);add_child(camera);camera.look_at(Vector3(0,.95,0));camera.make_current()
    var canvas:=CanvasLayer.new();add_child(canvas);label=Label.new();label.position=Vector2(22,18);label.add_theme_font_size_override("font_size",19);canvas.add_child(label)
func _physics_process(delta:float) -> void:
    if actors.is_empty():return
    tick+=delta
    var index:=int(tick/STATE_SECONDS)
    var local_time:=fmod(tick,STATE_SECONDS)
    if index>=SEQUENCE.size():
        print("[CHARACTER-GAMEPLAY-RECORD] complete states=",SEQUENCE.size());get_tree().quit();return
    var row:Array=SEQUENCE[index]
    if index!=previous:
        for i in actors.size():actors[i].position=Vector3(-1.05 if i==0 else 1.05,0,0)
        previous=index
    for body in actors:
        body.velocity=Vector3.DOWN
        # Exercise collision-resolved movement, never animation root translation.
        body.move_and_slide()
        body._rig.crouch=row[1];body._rig.lean=row[2] if local_time>.30 and local_time<1.65 else 0.0;body._rig.set_pose_named("aim")
        body._rig.update(delta,Vector2(body.velocity.x,body.velocity.z).length())
    var center:Vector3=(actors[0].position+actors[1].position)*.5+Vector3(0,1,0)
    camera.position=center+(Vector3(.4,.65,-4.9) if row[3]==0 else Vector3(3.8,.75,-3.8));camera.look_at(center)
    var stage:="NEUTRAL" if local_time<.30 else ("ENTER / HOLD" if local_time<1.65 else "RETURN")
    label.text="M3 / SUPPORTED FULL-BODY LEAN\n"+str(row[0])+" / "+("FRONT" if row[3]==0 else "OBLIQUE")+" / "+stage+"\nPelvis + five spine joints / 35 deg total / planted feet\nActual Buddy + Enemy, controlled inputs; no AI or world-motion changes"
