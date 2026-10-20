extends Node3D
var bodies:Array[CharacterBody3D]=[]
var camera:Camera3D
var label:Label
var elapsed:=0.0
var previous:=-1
var turning:=false
func _ready() -> void:
    seed(20261020);Effects.level_root=self
    turning="--turn-cues" in OS.get_cmdline_user_args()
    var env:=WorldEnvironment.new();var e:=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color(.055,.07,.09);e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color(.68,.77,.88);e.ambient_light_energy=.65;env.environment=e;add_child(env)
    var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-40,-155,0);sun.light_energy=1.6;sun.shadow_enabled=true;add_child(sun)
    var floor_body:=StaticBody3D.new();add_child(floor_body)
    var cs:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(80,.2,80);cs.shape=box;cs.position.y=-.1;floor_body.add_child(cs)
    var fm:=MeshInstance3D.new();var mesh:=BoxMesh.new();mesh.size=box.size;fm.mesh=mesh;fm.position.y=-.1;fm.material_override=Effects.mat(Color(.21,.27,.32));floor_body.add_child(fm)
    bodies.assign([Buddy.new(),Buddy.new()] if turning else [Enemy.new(),Hostage.new()])
    for i in bodies.size():
        bodies[i].position.x=-1.05 if i==0 else 1.05;add_child(bodies[i]);bodies[i].set_process(false);bodies[i].set_physics_process(false)
        bodies[i].velocity=Vector3(0,-1,0);bodies[i].move_and_slide()
    camera=Camera3D.new();camera.fov=45;add_child(camera);camera.make_current()
    var canvas:=CanvasLayer.new();add_child(canvas);label=Label.new();label.position=Vector2(22,18);label.add_theme_font_size_override("font_size",19);canvas.add_child(label)
func _physics_process(delta:float) -> void:
    elapsed+=delta
    if turning:_turns(delta)
    else:_restraint(delta)
func _restraint(delta:float) -> void:
    if elapsed>14.5:print("[ACTIONS-COMPLETE-RECORD] restraint done");get_tree().quit();return
    var enemy:Enemy=bodies[0];var hostage:Hostage=bodies[1]
    if elapsed>=1.0 and previous<1:enemy._surrender();previous=1
    if elapsed>=8.0 and previous<2:enemy.arrest();hostage.rescue();previous=2
    enemy._update_rig(delta);hostage._rig.update(delta,0);hostage._sync_blindfold()
    var phase:String=enemy._rig.restraint.phase()
    label.text="M3 / SURRENDER > RESTRAINT / HOSTAGE STAYS BOUND\nEnemy: "+phase+" / Hostage: "+hostage._rig.restraint.phase()+"\nActual production actors + real physical weapon drop / controlled inputs\nRule protection is immediate; visible pose completes separately"
    var center:=Vector3(0,.85,0)
    if elapsed<10.5:
        camera.position=center+Vector3(.8,.85,-4.8)
    else:
        camera.position=center+Vector3(2.8,.8,4.4)
    camera.look_at(center)
func _turns(delta:float) -> void:
    if elapsed>17.0:print("[ACTIONS-COMPLETE-RECORD] turn cues done");get_tree().quit();return
    var stage:=0
    if elapsed>=1 and elapsed<4:stage=1
    elif elapsed>=4 and elapsed<7:stage=2
    elif elapsed>=7 and elapsed<11.2:stage=3
    elif elapsed>=11.2 and elapsed<13.2:stage=4
    elif elapsed>=13.2 and elapsed<15.2:stage=5
    elif elapsed>=15.2:stage=6
    var names:=["IDLE / STAND + CROUCH","TURN LEFT / PLANTED SUPPORT + STEP","TURN RIGHT / WEIGHT TRANSFER","FAST180 / MULTIPLE STEPS, NOT FOOT SLIDE","OK + LOOK TOWARD SUPPLIED PLAYER POINT + NOD","SHORT LOOK + NOD ACKNOWLEDGEMENT","INTERRUPT CUE / RETURN TO AIM"]
    for i in bodies.size():
        var body:=bodies[i];var r=body._rig
        r.crouch=1.0 if i==1 else 0.0;r.ack_safe=stage<6 or elapsed<15.8;r.gesture_safe=r.ack_safe
        r.set_pose_named("aim" if stage==6 and elapsed>=15.8 else "relaxed")
        if stage==1:body.rotation.y=deg_to_rad(70)*clampf((elapsed-1)/2,0,1)
        elif stage==2:body.rotation.y=deg_to_rad(70)-deg_to_rad(125)*clampf((elapsed-4)/2,0,1)
        elif stage==3:body.rotation.y=deg_to_rad(125)
        elif stage>=4:
            # Hold facing after the180, then acknowledge a point in that forward
            # hemisphere. No invisible moving player target is fabricated.
            var at:=body.global_position+Basis(Vector3.UP,body.rotation.y)*Vector3(-1,1.6,-2)
            if stage!=previous:
                r.cue.cooldown=0 # preview forces distinct events, not production rate
                r.cue.request(at,stage in [4,6])
        r.update(delta,0)
    previous=stage
    var center:=Vector3(0,.85,0)
    camera.position=center+Vector3(.7,.8,-4.8)
    if stage>=4:camera.position=center+Vector3(-3.6,.75,3.3)
    camera.look_at(center)
    label.text="M3 / PLANTED STEP TURN + TEAMMATE CUES\n"+str(names[stage])+"\nActual Buddy rigs / standing + crouched / controlled rotation inputs\nSupport foot stays planted; pelvis, chest and head follow within limits"
