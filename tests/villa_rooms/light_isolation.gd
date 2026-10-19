extends Node3D
## DIAGNOSTIC ONLY. Receivers never enter preview/runtime assets.
const Room = preload("res://scripts/world/villa_rooms/batch1_builder.gd")
var room: Node3D
var camera: Camera3D
var receiver: MeshInstance3D
var output := "user://bedroom-isolation"
var reports: Array = []
var bad := 0
func _ready() -> void:
    if DisplayServer.get_name() == "headless":
        get_tree().quit(2)
        return
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--output="):output=arg.trim_prefix("--output=")
    DirAccess.make_dir_recursive_absolute(output)
    room=Room.new()
    add_child(room)
    while not room.ready_for_actors:await get_tree().physics_frame
    room.environment.ambient_light_energy=0.0
    room.environment.background_color=Color.BLACK
    room.environment.glow_enabled=false
    room.environment.ssao_enabled=false
    room.door.restore_to(Vector3(4.6,3.4,-5),0.0,1.0)
    # Shell-policy isolation only: remove fixture self-occlusion, not walls.
    # Complete lamp/furniture appearance is checked separately in native room shots.
    for module in room.models.get_children():
        module.visible = module.name == "bedroom_shell"
    camera=Camera3D.new()
    camera.near=0.02
    camera.fov=58
    add_child(camera)
    camera.make_current()
    receiver=MeshInstance3D.new()
    receiver.name="DIAGNOSTIC_RECEIVER_NOT_RELEASE"
    var quad:=QuadMesh.new()
    quad.size=Vector2(.32,.32)
    receiver.mesh=quad
    var material:=StandardMaterial3D.new()
    material.albedo_color=Color(0.8,0.8,0.8)
    material.roughness=1.0
    receiver.material_override=material
    receiver.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(receiver)
    var cases: Array = [
        {"index":0,"wall":"RoomEast","receiver":Vector3(6.4,5.85,-7.45),"eye":Vector3(6.16,5.85,-7.45),"rot":-PI/2.0},
        {"index":1,"wall":"RoomWest","receiver":Vector3(-0.5,4.42,-9.8),"eye":Vector3(-0.17,4.42,-9.8),"rot":PI/2.0},
        {"index":2,"wall":"RoomNorthB","receiver":Vector3(4.4,4.42,-11.0),"eye":Vector3(4.4,4.42,-10.78),"rot":0.0}]
    for row in cases:
        var lamp: OmniLight3D=room.lights[row.index]
        receiver.position=row.receiver
        receiver.rotation.y=float(row.rot)
        camera.position=row.eye
        camera.look_at(receiver.position)
        var wall: MeshInstance3D=room.shell_meshes[row.wall]
        for l in room.lights:l.visible=false
        var off:=await capture(String(lamp.name)+"_off")
        lamp.visible=true
        var intact:=await capture(String(lamp.name)+"_intact_balanced")
        room.set_quality("Low")
        room.environment.ssao_enabled=false
        room.environment.glow_enabled=false
        var low:=await capture(String(lamp.name)+"_intact_low")
        wall.visible=false
        var removed:=await capture(String(lamp.name)+"_wall_removed")
        wall.visible=true
        room.set_quality("Balanced")
        room.environment.ssao_enabled=false
        room.environment.glow_enabled=false
        var positive:=removed-off
        var leakage:=maxf(intact-off,0.0)
        var ratio:=leakage/maxf(positive,0.000001)
        var ok:=positive>0.02 and ratio<0.08 and absf(low-intact)<0.01
        if not ok:bad+=1
        var report: Dictionary={"lamp":String(lamp.name),"wall":row.wall,"light_off_luma":off,"intact_balanced_luma":intact,"intact_low_luma":low,"wall_removed_luma":removed,"positive_control_delta":positive,"leak_fraction":ratio,"ok":ok,"diagnostic_receiver":str(receiver.position)}
        reports.append(report)
        print("LIGHT_ISOLATION ",JSON.stringify(report))
    FileAccess.open(output.path_join("results.json"),FileAccess.WRITE).store_string(JSON.stringify({"scope":"Diagnostic receivers outside real imported walls; camera on illuminated receiver side. All non-shell model modules hidden to isolate architectural shadows; not a fixture self-occlusion test. Only named wall hidden for positive counterexample.","failures":bad,"results":reports},"  "))
    get_tree().quit(0 if bad==0 else 1)
func capture(label: String) -> float:
    for i in 4:await get_tree().process_frame
    await RenderingServer.frame_post_draw
    var image:=get_viewport().get_texture().get_image()
    var rc:=image.save_png(output.path_join(label+".png"))
    assert(rc==OK)
    var sum:=0.0
    var n:=0
    var center:=image.get_size()/2
    for y in range(center.y-24,center.y+24):
        for x in range(center.x-24,center.x+24):
            var c:=image.get_pixel(x,y)
            sum+=c.r*0.2126+c.g*0.7152+c.b*0.0722
            n+=1
    return sum/float(n)
