extends Node3D
## Real formal builder + mission-fit/navigation + real Player movement (no substitute rig).
const Mission=preload("res://scripts/world/villa_mission_builder.gd")
var checks:=0
var failures:=0
func check(value: bool,label: String) -> void:
    checks+=1
    if not value:
        failures+=1
        print("[FORMAL FAIL] "+label)
func tick(player: Player, count: int) -> void:
    for i in count:
        player._physics_process(1.0/60.0)
        await get_tree().physics_frame
func _ready() -> void:
    var built: Dictionary=await Mission.initialize(self)
    check(built.ok,"original mission initialization, navigation and every authored spawn fit")
    if not built.ok:
        print("[FORMAL BUILD ERROR] ",built.error)
        get_tree().quit(1)
        return
    var sample: Dictionary=get_meta("villa_mission")
    check(sample.site_context.city.ok,"city on formal mission path")
    check(sample.site_context.city.root.get_parent()==sample.site_context.root,"no sibling city outside scene lifecycle")
    check(not sample.nav_region.is_ancestor_of(sample.site_context.root),"city and fence excluded from navigation bake source")
    var nav:=get_world_3d().navigation_map
    var offstreet:=NavigationServer3D.map_get_closest_point(nav,Vector3(-2,0,19))
    check(offstreet.distance_to(Vector3(-2,0,19))>5,"background road not walkable navigation")
    var player:=Player.new()
    player.position=Mission.get_player_entry_for(self)
    add_child(player)
    player.set_physics_process(false)
    check(is_equal_approx(player.cam.far,90.0),"base Player camera unchanged for other maps")
    var near_before:=player.cam.near
    Mission.configure_player(player)
    check(is_equal_approx(player.cam.far,900.0) and is_equal_approx(player.cam.near,near_before),"villa far clip extended without near/FOV edit")
    check(player.cam.fov==75,"player FOV preserved")
    var actions: Array=["move_back","move_left","move_right"]
    for action in actions:
        for movement in ["walk","sprint","jump","crouch_jump"]:
            for key in ["move_back","move_left","move_right","jump","sprint","crouch"]:Input.action_release(key)
            player.position=Vector3(-2,.03,9.4)
            player.velocity=Vector3.ZERO
            await tick(player,12)
            Input.action_press(action)
            if movement=="sprint":Input.action_press("sprint")
            if movement=="crouch_jump":Input.action_press("crouch")
            var escaped:=false
            for frame in 90:
                if movement in ["jump","crouch_jump"]:
                    if frame%25==0:Input.action_press("jump")
                    if frame%25==20:Input.action_release("jump")
                player._physics_process(1.0/60.0)
                if player.position.z>10.05 or player.position.x< -3.82 or player.position.x> -.18 or player.position.y< -.3:escaped=true
                await get_tree().physics_frame
            check(not escaped,"real Player "+action+" "+movement+" cannot reach street or fall")
            print("[FORMAL MOVE] ",action," ",movement," end=",player.position," escaped=",escaped)
    for key in ["move_back","move_left","move_right","jump","sprint","crouch"]:Input.action_release(key)
    # Positive control: the opt-in fence must not remove mantle on ordinary gameplay props.
    var fixture:=Node3D.new()
    add_child(fixture)
    for row in [[Vector3(300,-.25,0),Vector3(10,.5,10)],[Vector3(300,.55,-.4),Vector3(2,1.1,1.4)]]:
        var support:=StaticBody3D.new()
        support.position=row[0]
        support.collision_layer=1
        fixture.add_child(support)
        var shape:=CollisionShape3D.new()
        var box:=BoxShape3D.new();box.size=row[1];shape.shape=box;support.add_child(shape)
    player.position=Vector3(300,.03,1.6)
    player.velocity=Vector3.ZERO
    await tick(player,15)
    Input.action_press("move_forward")
    var reached:=0.0
    for frame in 120:
        if frame%25==0:Input.action_press("jump")
        if frame%25==20:Input.action_release("jump")
        player._physics_process(1.0/60.0)
        reached=maxf(reached,player.position.y)
        await get_tree().physics_frame
    Input.action_release("move_forward");Input.action_release("jump")
    check(reached>1.1,"ordinary untagged 1.1m prop remains mantleable")
    fixture.free()
    player.free()
    print("[FORMAL COMPLETE] checks=%d failures=%d nav_polygons=%d"%[checks,failures,sample.nav_region.navigation_mesh.get_polygon_count()])
    get_tree().quit(0 if failures==0 else 1)
