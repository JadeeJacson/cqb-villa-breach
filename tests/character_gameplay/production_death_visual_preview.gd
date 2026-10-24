extends Node3D
## Real production actors/death bridge and contacts, controlled fixture inputs.
## Numeric checks are ownership/finite/lifecycle guards, NOT a visual quality score.
var checks:=0
var failed:=0
var camera:Camera3D
var caption:Label
func check(value:bool,label:String)->void:
    checks+=1
    if not value:failed+=1;print("DEATH_VISUAL_FAIL ",label)
func _ready()->void:
    var environment:=WorldEnvironment.new();var config:=Environment.new()
    config.background_mode=Environment.BG_COLOR;config.background_color=Color("131a23")
    config.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;config.ambient_light_color=Color.WHITE;config.ambient_light_energy=.45
    environment.environment=config;add_child(environment)
    var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-45,-35,0);light.light_energy=.8;light.shadow_enabled=true;add_child(light)
    camera=Camera3D.new();camera.current=true;camera.fov=46;add_child(camera)
    var ui:=CanvasLayer.new();add_child(ui);caption=Label.new();caption.position=Vector2(18,16);caption.add_theme_font_size_override("font_size",17);ui.add_child(caption)
    run.call_deferred()
func block(world:Node3D,at:Vector3,size:Vector3,color:Color)->void:
    var body:=StaticBody3D.new();body.position=at
    var collision:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=size;collision.shape=shape;body.add_child(collision)
    var visual:=MeshInstance3D.new();var mesh:=BoxMesh.new();mesh.size=size;visual.mesh=mesh
    var material:=StandardMaterial3D.new();material.albedo_color=color;material.roughness=.9;visual.material_override=material;body.add_child(visual);world.add_child(body)
func die(body:CharacterBody3D,role:String,kind:String,direction:Vector3,id:int)->void:
    if role=="buddy":body._die();return
    var hit:Vector3=body._rig.point_of("Chest")
    body.take_damage(999,false,hit-direction*2,null,"grenade" if kind=="blast" else "torso",{"position":hit,"direction":direction,"shot_id":2026102400+id})
func dead(body:CharacterBody3D,role:String)->bool:
    if role=="buddy":return body.is_dead
    return body.state==(Enemy.State.DEAD if role=="enemy" else Hostage.State.DEAD)
func run()->void:
    seed(20261024)
    var cases:Array[Dictionary]=[
        {"role":"enemy","pose":"standing","terrain":"floor","kind":"gun","direction":Vector3.BACK},
        {"role":"enemy","pose":"crouched","terrain":"floor","kind":"gun","direction":Vector3.RIGHT},
        {"role":"enemy","pose":"walking","terrain":"floor","kind":"gun","direction":Vector3.FORWARD},
        {"role":"enemy","pose":"kneeling","terrain":"floor","kind":"gun","direction":Vector3.BACK},
        {"role":"enemy","pose":"cuffed","terrain":"floor","kind":"gun","direction":Vector3.LEFT},
        {"role":"enemy","pose":"standing","terrain":"wall","kind":"blast","direction":Vector3.BACK},
        {"role":"enemy","pose":"standing","terrain":"stairs","kind":"gun","direction":Vector3.LEFT},
        {"role":"buddy","pose":"standing","terrain":"floor","kind":"bleedout","direction":Vector3.FORWARD},
        {"role":"buddy","pose":"downed","terrain":"floor","kind":"bleedout","direction":Vector3.FORWARD},
        {"role":"hostage","pose":"bound","terrain":"floor","kind":"gun","direction":Vector3.RIGHT}]
    for index in cases.size():
        var item:Dictionary=cases[index]
        var world:=Node3D.new();add_child(world);Effects.level_root=world
        block(world,Vector3(0,-.1,0),Vector3(24,.2,24),Color("526778"))
        var origin:=Vector3(0,.005,0)
        if item.terrain=="wall":block(world,Vector3(0,1.1,.48),Vector3(3.5,2.2,.2),Color("a1b1c2"))
        if item.terrain=="stairs":
            for step in 3:
                var height:=.18*(step+1);block(world,Vector3(.16+.32*step,height*.5,0),Vector3(.32,height,1.8),Color("a1b1c2"))
            block(world,Vector3(1.6,.27,0),Vector3(1.28,.54,1.8),Color("a1b1c2"));origin=Vector3(1.04,.545,0)
        await get_tree().physics_frame
        var body:CharacterBody3D=Enemy.new() if item.role=="enemy" else (Buddy.new() if item.role=="buddy" else Hostage.new())
        body.position=origin;world.add_child(body);body.set_process(false);body.set_physics_process(false)
        var rig:Node=body._rig
        for warm in 60:rig.update(1.0/60,0)
        if item.pose=="crouched":
            rig.crouch=1.0
            for warm in 60:rig.update(1.0/60,0)
        elif item.pose=="walking":
            body.velocity=Vector3(.7,0,-1.1)
            for warm in 60:rig.update(1.0/60,body.velocity.length())
        elif item.pose in ["kneeling","cuffed"]:
            body._surrender()
            for warm in 240:body._update_rig(1.0/60)
            if item.pose=="cuffed":
                body.arrest()
                for warm in 100:body._update_rig(1.0/60)
        elif item.pose=="downed":
            body._go_down()
            for warm in 60:body._update_rig(1.0/60)
        var expected_weapon:bool=item.role!="hostage" and body._gun.visible
        var center:=origin+Vector3(0,.65,0)
        var title:="R4 / PRODUCTION DEATH / %02d OF %02d"%[index+1,cases.size()]
        camera.position=center+Vector3(4.2,2.2,-4.8);camera.look_at(center,Vector3.UP)
        caption.text=title+"\n"+str(item.role)+" / "+str(item.pose)+" / "+str(item.terrain)+" / "+str(item.kind)+"\nControlled fixture; real actors + physics; Dummy audio is NOT listening acceptance\nBEFORE / original physical envelope and original solver gates"
        for warm in 36:await get_tree().physics_frame
        die(body,item.role,item.kind,item.direction,index)
        var presenter=rig.death_presenter
        check(is_instance_valid(presenter) and presenter.started,title+" production presenter")
        if not is_instance_valid(presenter) or not presenter.started:
            world.free();Effects.level_root=null;continue
        check(dead(body,item.role),title+" authoritative death")
        check(rig.death_handoff.consumed(),title+" handoff consumed once")
        check(is_instance_valid(presenter.dropped_weapon)==expected_weapon,title+" physical weapon ownership")
        var finite:=true
        for frame in 480:
            await get_tree().physics_frame
            rig.update(1.0/60,0)
            for physical:PhysicalBone3D in rig.death_ragdoll.bodies.values():finite=finite and physical.global_transform.is_finite() and physical.linear_velocity.is_finite() and physical.angular_velocity.is_finite()
            # Keep the full actor/terrain visible while showing the reverse angle.
            var reverse:=smoothstep(0,1,clampf((float(frame)-150.0)/90.0,0,1))
            camera.position=center+Vector3(4.2,2.2,lerpf(-4.8,-1.8 if item.terrain=="wall" else 4.8,reverse));camera.look_at(center,Vector3.UP)
            caption.text=title+"\n"+str(item.role)+" / "+str(item.pose)+" / "+str(item.terrain)+" / "+str(item.kind)+"\nControlled fixture; actual production handoff, weapon and contact observer\n"+str(rig.death_ragdoll.state)+" / "+str(rig.death_ragdoll.stop_reason)+" / not a natural-sleep certificate"
        check(finite,title+" all physical states finite")
        check(is_instance_valid(rig.death_audio) and rig.death_audio.events.size()<=12,title+" bounded actual contact events")
        var registry=rig.death_registry;var registered:int=rig.death_registry_id
        die(body,item.role,item.kind,item.direction,index)
        check(registry.entries.size()==1 and rig.death_registry_id==registered,title+" duplicate death rejected")
        print("PRODUCTION_DEATH_VISUAL_CASE ",JSON.stringify({"case":index+1,"role":item.role,"pose":item.pose,"terrain":item.terrain,"kind":item.kind,"state":rig.death_ragdoll.state,"reason":rig.death_ragdoll.stop_reason,"audio_events":rig.death_audio.events.size(),"weapon":is_instance_valid(presenter.dropped_weapon),"finite":finite}))
        registry.clear_all()
        for frame in 3:await get_tree().physics_frame
        check(is_instance_valid(body) and dead(body,item.role) and rig.actor==null,title+" cleanup preserves mission actor")
        world.free();Effects.level_root=null;await get_tree().process_frame
    print("[PRODUCTION-DEATH-VISUAL] cases=10 checks=%d failed=%d"%[checks,failed])
    for child in get_children():
        if child!=camera and not child is CanvasLayer:child.queue_free()
    for frame in 4:
        await get_tree().process_frame
        RenderingServer.force_draw(false)
    AudioManager.request_quit(failed)
