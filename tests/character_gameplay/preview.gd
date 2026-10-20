extends Node3D
const SEQUENCE=[
    ["FORWARD WALK",Vector3(0,0,-1.1),0.0,0.0],
    ["RUN / STOP",Vector3(0,0,-2.55),0.0,0.0],
    ["STRAFE LEFT",Vector3(-.85,0,0),0.0,0.0],
    ["STRAFE RIGHT",Vector3(.85,0,0),0.0,0.0],
    ["BACKWARD",Vector3(0,0,.75),0.0,0.0],
    ["DIAGONAL",Vector3(.78,0,-.78),0.0,0.0],
    ["CROUCH FORWARD",Vector3(0,0,-.55),1.0,0.0],
    ["CROUCH STRAFE",Vector3(-.43,0,0),1.0,0.0],
    ["LEAN LEFT",Vector3.ZERO,0.0,-1.0],
    ["CROUCH LEAN RIGHT",Vector3.ZERO,1.0,1.0]]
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
    var index:=int(tick/1.8)
    if index>=SEQUENCE.size():
        print("[CHARACTER-GAMEPLAY-RECORD] complete states=",SEQUENCE.size());get_tree().quit();return
    var row:Array=SEQUENCE[index]
    if index!=previous:
        for i in actors.size():actors[i].position=Vector3(-1.05 if i==0 else 1.05,0,0)
        previous=index
    for body in actors:
        body.velocity=row[1];body.velocity.y=-1
        # Exercise collision-resolved movement, never animation root translation.
        body.move_and_slide()
        body._rig.crouch=row[2];body._rig.lean=row[3];body._rig.set_pose_named("aim" if index>=8 else "relaxed")
        body._rig.update(delta,Vector2(body.velocity.x,body.velocity.z).length())
    var center:Vector3=(actors[0].position+actors[1].position)*.5+Vector3(0,1,0)
    camera.position=center+Vector3(1.6,1.05,-3.7);camera.look_at(center)
    label.text="M3 / GAMEPLAY CHARACTER INTEGRATION\n"+str(row[0])+"\nBuddy + Enemy / actual bodies, controlled inputs\nAnimation does not drive AI or world velocity"
