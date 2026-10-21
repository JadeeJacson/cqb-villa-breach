extends Node3D
var actors:Array[CharacterBody3D]=[]
var camera:Camera3D
var label:Label
var elapsed:=0.0
var stage:=-1
var view:="oblique"
func _ready()->void:
    seed(20261021);Effects.level_root=self
    for arg:String in OS.get_cmdline_user_args():
        if arg.begins_with("--view="):view=arg.trim_prefix("--view=")
    var env:=WorldEnvironment.new();var e:=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color(.035,.045,.06);e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color(.68,.75,.84);e.ambient_light_energy=.72;env.environment=e;add_child(env)
    var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-42,-150,0);sun.light_energy=1.7;sun.shadow_enabled=true;add_child(sun)
    var floor:=StaticBody3D.new();add_child(floor);var cs:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(20,.2,20);cs.shape=box;cs.position.y=-.1;floor.add_child(cs)
    var mesh:=MeshInstance3D.new();var bm:=BoxMesh.new();bm.size=box.size;mesh.mesh=bm;mesh.position.y=-.1;mesh.material_override=Effects.mat(Color(.18,.22,.27));floor.add_child(mesh)
    actors.assign([Enemy.new(),Buddy.new(),Hostage.new()])
    for i in actors.size():actors[i].position.x=(i-1)*1.45;add_child(actors[i]);actors[i].set_process(false);actors[i].set_physics_process(false);actors[i].velocity=Vector3(0,-1,0);actors[i].move_and_slide()
    camera=Camera3D.new();camera.fov=42;add_child(camera);camera.make_current()
    var canvas:=CanvasLayer.new();add_child(canvas);label=Label.new();label.position=Vector2(18,16);label.add_theme_font_size_override("font_size",18);canvas.add_child(label)
func _physics_process(delta:float)->void:
    elapsed+=delta
    if elapsed>10.0:print("[TACTICAL-PREVIEW] complete view=",view);get_tree().quit();return
    var next:=int(elapsed/2.5)
    if next!=stage:
        stage=next
        for body in actors:body._rig.cancel_tactical_action()
        if stage==0:
            for body in actors:body._rig.begin_door_transition(-1 if body==actors[0] else 1)
        elif stage==1:
            for body in actors:body._rig.begin_supported_yield(1 if body==actors[1] else -1,.85)
        elif stage==2:
            for body in actors:body._rig.react_to_pressure(-1 if body==actors[2] else 1,.9)
    for body in actors:
        body._rig.set_pose_named("aim")
        body._rig.update(delta,0.0)
    var center:=Vector3(0,.85,0)
    if view=="front":camera.position=center+Vector3(0,.55,-5.8)
    elif view=="profile":camera.position=center+Vector3(5.8,.55,0)
    else:camera.position=center+Vector3(4.5,1.25,-4.5)
    camera.look_at(center)
    var phase:String="RECOVER TO AIM" if stage>=3 else String(["DOOR / THRESHOLD COMPRESSION","SUPPORTED YIELD / RETREAT","CONTACT PRESSURE RESPONSE"][stage])
    label.text="P4–P6 TACTICAL ACTIONS / "+view.to_upper()+"\n"+phase+"\nEnemy • Buddy • Hostage / production rigs / presentation-only root-safe layer"
