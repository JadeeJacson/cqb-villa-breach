extends Node3D
## Real Enemy, native skinned rig, real dropped rifle, real nav and motor.
## Controlled-input inspection, not an autonomous mission or target-hardware test.
var enemy:Enemy
var camera:Camera3D
var stage:Label
var elapsed:=0.0
var surrender_started:=false
var pickup_started:=false
var old_phase:=""
var finished:=false
func text(canvas:CanvasLayer,value:String,pos:Vector2,size:int,color:Color=Color(.90,.93,.96)) -> Label:
    var l:=Label.new();l.text=value;l.position=pos;l.add_theme_font_size_override("font_size",size);l.add_theme_color_override("font_color",color);canvas.add_child(l);return l
func _ready() -> void:
    seed(73);Effects.level_root=self
    var env:=WorldEnvironment.new();var e:=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color(.035,.045,.06)
    e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color(.80,.86,.92);e.ambient_light_energy=.65;env.environment=e;add_child(env)
    var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-42,-140,0);sun.light_energy=1.5;sun.shadow_enabled=true;add_child(sun)
    var fill:=DirectionalLight3D.new();fill.rotation_degrees=Vector3(-25,15,0);fill.light_energy=.85;add_child(fill)
    var floor_body:=StaticBody3D.new();floor_body.collision_layer=1
    var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(30,.2,30);shape.shape=box;shape.position.y=-.1;floor_body.add_child(shape)
    var mesh:=MeshInstance3D.new();var cube:=BoxMesh.new();cube.size=box.size;mesh.mesh=cube;mesh.position.y=-.1;mesh.material_override=Effects.mat(Color(.23,.28,.33));floor_body.add_child(mesh);add_child(floor_body)
    var region:=NavigationRegion3D.new();var navmesh:=NavigationMesh.new()
    navmesh.vertices=PackedVector3Array([Vector3(-10,0,-10),Vector3(-10,0,10),Vector3(10,0,10),Vector3(10,0,-10)])
    navmesh.add_polygon(PackedInt32Array([0,1,2,3]));region.navigation_mesh=navmesh;add_child(region)
    enemy=Enemy.new();enemy.name="PickupSubject";add_child(enemy);enemy.set_physics_process(false);enemy.set_process(false);enemy._post_set=true
    camera=Camera3D.new();camera.fov=46;camera.position=Vector3(5.2,2.65,-5.4);add_child(camera);camera.look_at(Vector3(.9,.8,-.9));camera.make_current()
    var canvas:=CanvasLayer.new();add_child(canvas)
    text(canvas,"PHASE 02 / PHYSICAL WEAPON PICKUP",Vector2(28,20),22)
    stage=text(canvas,"READY",Vector2(28,64),19,Color(.48,.77,1))
    text(canvas,"Real Enemy + discarded rifle + nav motor / controlled inputs, not a mission playthrough",Vector2(28,610),14,Color(.68,.74,.80))
func _physics_process(delta:float) -> void:
    if enemy==null or finished:return
    elapsed+=delta
    if elapsed>18.0:
        print("[PICKUP-SUPPORT] separation=",enemy._rig.pickup.support_separation," prop=",enemy._gun_world.global_transform if is_instance_valid(enemy._gun_world) else Transform3D.IDENTITY)
        print("[PICKUP-PREVIEW] complete state=",enemy.state," reason=",enemy._rig.pickup.reason)
        finished=true;Effects.level_root=null;AudioManager.request_quit(0 if enemy.state==Enemy.State.COMBAT else 1);return
    enemy._update_rig(delta)
    if not surrender_started and elapsed>1.0:
        enemy._surrender();surrender_started=true
    if not pickup_started and elapsed>6.0 and enemy._rig.restraint.phase()=="surrender_hold":
        enemy._rebel()
        if enemy._rig.pickup.active():pickup_started=true
    if enemy._rig.pickup.active():
        enemy._tick_weapon_pickup(delta)
        stage.text="PICKUP / "+enemy._rig.pickup.phase.to_upper()
        if old_phase!=enemy._rig.pickup.phase:
            print("[PICKUP-PREVIEW] time=",elapsed," phase=",enemy._rig.pickup.phase," contact_error=",enemy._rig.pickup.contact_error," root=",enemy.global_position)
            old_phase=enemy._rig.pickup.phase
    elif enemy.state==Enemy.State.COMBAT:
        stage.text="COMPLETE / weapon recovered, stand stable, combat aim"
        enemy._hold(delta)
    elif surrender_started:
        stage.text="SURRENDER / "+enemy._rig.restraint.phase().to_upper()
        if not enemy._rig.pickup.reason.is_empty():stage.text="SAFE ABORT / "+enemy._rig.pickup.reason
    else:enemy._hold(delta)
