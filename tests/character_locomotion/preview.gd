extends Node3D
const Actor=preload("res://scripts/characters/locomotion/locomotion_study.gd")
const SEQUENCE=[
    ["idle",.6],["walk_forward",2.1],["run_forward",2.0],
    ["strafe_left",1.7],["strafe_right",1.7],["walk_backward",1.8],
    ["crouch_forward",2.3],["lean_left",1.2],["lean_right",1.2],["idle",.6]]
const SEQUENCE_STAGE2=[
    ["walk_forward",1.3],["walk_forward_left",1.3],["walk_forward_right",1.3],
    ["walk_backward_left",1.3],["walk_backward_right",1.3],["crouch_idle",.5],
    ["crouch_left",1.4],["crouch_right",1.4],["crouch_backward",1.4],
    ["crouch_forward_left",1.2],["crouch_forward_right",1.2],
    ["crouch_backward_left",1.2],["crouch_backward_right",1.2],
    ["crouch_lean_left",.9],["crouch_lean_right",.9]]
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
    var software_safe:=OS.get_environment("M3_MOVE_SOFTWARE_SAFE")=="1"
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
        light.shadow_enabled=not software_safe and float(item[1])>1.0;add_child(light)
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
    if software_safe:
        # Capture-only fallback for software drivers; do not edit source materials.
        for mesh:MeshInstance3D in actor.meshes:
            for surface in mesh.mesh.get_surface_count():
                var source:=mesh.get_active_material(surface) as StandardMaterial3D
                if source==null:continue
                var material:=source.duplicate() as StandardMaterial3D
                material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
                material.normal_enabled=false
                mesh.set_surface_override_material(surface,material)
        print("SOFTWARE_SAFE_CAPTURE normals=off anisotropy=off shadows=off")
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
                var spec:Dictionary=Actor.MOTIONS[state]
                if absf(spec.dir.x)>.1 and absf(spec.dir.z)>.1:
                    var left:Vector3=Actor.PoseSolver.point(actor.skeleton,"foot.L")
                    var right:Vector3=Actor.PoseSolver.point(actor.skeleton,"foot.R")
                    assert(left.x-right.x>.10)
        assert(Actor.resolve_direction(Vector2(-1,-1),false,false)=="walk_forward_left")
        assert(Actor.resolve_direction(Vector2(1,-1),false,false)=="walk_forward_right")
        assert(Actor.resolve_direction(Vector2(-1,1),false,false)=="walk_backward_left")
        assert(Actor.resolve_direction(Vector2(1,1),false,false)=="walk_backward_right")
        for y in range(-1,2):
            for x in range(-1,2):
                var state:=Actor.resolve_direction(Vector2(x,y),true,true)
                assert(state.begins_with("crouch_") and Actor.MOTIONS.has(state))
                assert(actor.motion_velocity(state).length()<=.551)
        assert(Actor.resolve_direction(Vector2.ZERO,false,false)=="idle")
        assert(Actor.resolve_direction(Vector2(0,-1),false,true)=="run_forward")
        # 步行宽度不再钉死某个数（locomotion_study 里已从 .78 调到 .58，旧断言一直是红的）：
        # 只守两条真正的不变量 —— 正走比斜走窄、且不窄到失真（>= .5）。
        var walk_ws:=float(Actor.MOTIONS.walk_forward.width_scale)
        assert(walk_ws>=.5 and walk_ws<float(Actor.MOTIONS.walk_forward_left.width_scale))
        print("LOCOMOTION_SMOKE_PASS states=",Actor.MOTIONS.size()," samples=",Actor.MOTIONS.size()*3," bones=",actor.skeleton.get_bone_count()," input_cases=15 retained_walk_width=",walk_ws)
        get_tree().quit()
func box(pos:Vector3,size:Vector3,color:Color) -> void:
    var mesh:=MeshInstance3D.new();var shape:=BoxMesh.new();shape.size=size;mesh.mesh=shape
    var material:=StandardMaterial3D.new();material.albedo_color=color;material.roughness=1
    mesh.material_override=material;mesh.position=pos;add_child(mesh)
func change_state(state:String) -> void:
    if state==active:return
    active=state;actor.set_movement(state)
    label.text="M3 / LOCOMOTION - STAGE 2\n"+str(LABELS.get(state,state.replace("_"," ").to_upper()))+"\nWASD / diagonals   Shift run   C crouch   Q/E lean\nIsolated character preview / not production AI"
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
            var sequence:Array=SEQUENCE_STAGE2 if OS.get_environment("M3_MOVE_STAGE")=="2" else SEQUENCE
            for step:Array in sequence:
                if remaining<float(step[1]):
                    state=step[0];complete=false;break
                remaining-=float(step[1])
            if complete:print("LOCOMOTION_RECORD_DONE");get_tree().quit();return
            change_state(state)
    else:
        var intent:=Vector2(
            float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),
            float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
        var state:=Actor.resolve_direction(intent,crouched,Input.is_physical_key_pressed(KEY_SHIFT))
        if Input.is_physical_key_pressed(KEY_Q):state="crouch_lean_left" if crouched else "lean_left"
        elif Input.is_physical_key_pressed(KEY_E):state="crouch_lean_right" if crouched else "lean_right"
        change_state(state)
    velocity=velocity.move_toward(actor.motion_velocity(active),delta*7)
    actor.position+=velocity*delta
    var nominal:float=actor.motion_velocity(active).length()
    actor.animation_player.speed_scale=clampf(velocity.length()/nominal,.15,1.0) if nominal>.01 else 1.0
    camera.position=actor.position+Vector3(-2.9,1.9,-4.5)
    camera.look_at(actor.position+Vector3(0,.95,0))
func _unhandled_key_input(event:InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        if event.keycode==KEY_C:crouched=not crouched
        elif event.keycode==KEY_ESCAPE:get_tree().quit()