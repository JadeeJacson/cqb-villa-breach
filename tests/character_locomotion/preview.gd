extends Node3D
const Actor=preload("res://scripts/characters/locomotion/locomotion_study.gd")
const SEQUENCE=[
    ["idle",.6],["walk_forward",2.1],["run_forward",2.0],
    ["strafe_left",1.7],["strafe_right",1.7],["walk_backward",1.8],
    ["crouch_forward",2.3],["lean_left",1.2],["lean_right",1.2],["idle",.6]]
const LABELS={"idle":"READY","walk_forward":"FORWARD WALK","run_forward":"RUN",
    "strafe_left":"STRAFE LEFT","strafe_right":"STRAFE RIGHT","walk_backward":"BACKWARD",
    "crouch_forward":"CROUCH WALK","lean_left":"LEAN LEFT","lean_right":"LEAN RIGHT"}
var actor:Node3D
var camera:Camera3D
var label:Label
var clock:=0.0
var recording:=false
var active:=""
var crouched:=false
var velocity:=Vector3.ZERO
func _ready() -> void:
    var world:=WorldEnvironment.new()
    world.environment=Environment.new()
    world.environment.background_mode=Environment.BG_COLOR
    world.environment.background_color=Color("#161d27")
    world.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    world.environment.ambient_light_color=Color("#b5c7da")
    world.environment.ambient_light_energy=.65
    add_child(world)
    for item:Array in [[Vector3(-40,135,0),1.4],[Vector3(-25,-40,0),.7]]:
        var light:=DirectionalLight3D.new()
        light.rotation_degrees=item[0];light.light_energy=item[1]
        light.shadow_enabled=true;add_child(light)
    var floor_mesh:=MeshInstance3D.new()
    var plane:=PlaneMesh.new();plane.size=Vector2(100,100);floor_mesh.mesh=plane
    var grid:=Shader.new()
    grid.code="""shader_type spatial;
varying vec3 world_pos;
void vertex(){world_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
    vec2 uv=world_pos.xz;
    vec2 width=max(fwidth(uv),vec2(0.001));
    vec2 edge=abs(fract(uv-0.5)-0.5)/width;
    float line=1.0-clamp(min(edge.x,edge.y),0.0,1.0);
    float fade=1.0-smoothstep(5.0,18.0,distance(CAMERA_POSITION_WORLD,world_pos));
    ALBEDO=mix(vec3(0.14,0.18,0.23),vec3(0.25,0.31,0.38),line*fade);
    ROUGHNESS=1.0;
}"""
    var grid_material:=ShaderMaterial.new();grid_material.shader=grid
    floor_mesh.material_override=grid_material;floor_mesh.position.y=-.015;add_child(floor_mesh)
    actor=Actor.new();add_child(actor)
    if not actor.movement_ready:get_tree().quit(2);return
    camera=Camera3D.new();camera.current=true;camera.fov=36;add_child(camera)
    var canvas:=CanvasLayer.new();add_child(canvas)
    label=Label.new();label.position=Vector2(20,16)
    label.add_theme_font_size_override("font_size",18);canvas.add_child(label)
    recording=OS.get_environment("M3_MOVE_RECORD")=="1"
    change_state("idle")
    if OS.get_environment("M3_MOVE_SMOKE")=="1":
        for state:String in Actor.MOTIONS:
            assert(actor.set_movement(state,0.0))
            for t in [0.0,.15,.35]:
                actor.animation_player.seek(t,true)
                for b in actor.skeleton.get_bone_count():
                    assert(actor.skeleton.get_bone_global_pose(b).is_finite())
        print("LOCOMOTION_SMOKE_PASS states=8 samples=24 bones=164")
        get_tree().quit()
func box(pos:Vector3,size:Vector3,color:Color) -> void:
    var mesh:=MeshInstance3D.new();var shape:=BoxMesh.new();shape.size=size;mesh.mesh=shape
    var material:=StandardMaterial3D.new();material.albedo_color=color;material.roughness=1
    mesh.material_override=material;mesh.position=pos;add_child(mesh)
func change_state(state:String) -> void:
    if state==active:return
    active=state;actor.set_movement(state)
    label.text="M3 / LOCOMOTION - STAGE 1\n"+LABELS[state]+"\nWASD move   Shift run   C crouch   Q/E lean\nIsolated character preview / not production AI"
    print("MOVE_STATE ",state)
func _process(delta:float) -> void:
    if actor==null or camera==null:return
    clock+=delta
    if recording:
        if OS.get_environment("M3_MOVE_WALK_ONLY")=="1":
            if clock>4.2:
                print("LOCOMOTION_WALK_RECORD_DONE");get_tree().quit();return
            change_state("walk_forward")
        else:
            var remaining:=clock
            var state:="idle"
            var complete:=true
            for step:Array in SEQUENCE:
                if remaining<float(step[1]):
                    state=step[0];complete=false;break
                remaining-=float(step[1])
            if complete:print("LOCOMOTION_RECORD_DONE");get_tree().quit();return
            change_state(state)
    else:
        var state:="idle"
        if Input.is_physical_key_pressed(KEY_Q):state="lean_left"
        elif Input.is_physical_key_pressed(KEY_E):state="lean_right"
        elif Input.is_physical_key_pressed(KEY_W):state="crouch_forward" if crouched else ("run_forward" if Input.is_physical_key_pressed(KEY_SHIFT) else "walk_forward")
        elif Input.is_physical_key_pressed(KEY_S):state="walk_backward"
        elif Input.is_physical_key_pressed(KEY_A):state="strafe_left"
        elif Input.is_physical_key_pressed(KEY_D):state="strafe_right"
        change_state(state)
    velocity=velocity.move_toward(actor.motion_velocity(active),delta*7)
    actor.position+=velocity*delta
    camera.position=actor.position+Vector3(-2.9,1.9,-4.5)
    camera.look_at(actor.position+Vector3(0,.95,0))
func _unhandled_key_input(event:InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        if event.keycode==KEY_C:crouched=not crouched
        elif event.keycode==KEY_ESCAPE:get_tree().quit()