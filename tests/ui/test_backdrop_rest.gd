extends Node3D
## Real default menu motion bindings sampled on engine frames, plus an in-world
## curtain control to prove that the UI preference does not freeze room props.
const Preview := preload("res://scripts/ui/menu_cam.gd")
const Breeze := preload("res://scripts/world/curtain_breeze.gd")
const CLOTH := preload("res://assets/environment/villa_living/curtain.gltf")
var checks := 0
var failed := 0

func ck(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
        print("BACKDROP_REST_FAIL ", label)

func _ready() -> void:
    run.call_deferred()

func frames(count: int) -> void:
    for i in count:
        await get_tree().process_frame

func sample(fx: Breeze) -> Vector3:
    # An initially still or distant display uses the stock mesh, which has no
    # blend tracks. Its logical pose is the original (zero displacement).
    if fx.fabric.get_blend_shape_count()==0:
        return Vector3(fx._clock,0.0,0.0)
    return Vector3(fx._clock, fx.fabric.get_blend_shape_value(0), fx.fabric.get_blend_shape_value(1))

func poses(fx: Array) -> Array:
    return fx.map(func(node: Breeze) -> Vector3: return sample(node))

func stopped(controllers: Array) -> bool:
    return controllers.all(func(node: Node) -> bool: return not node.is_processing())

func running(controllers: Array) -> bool:
    return controllers.all(func(node: Node) -> bool: return node.is_processing())

func run() -> void:
    GameState.auto_start = false
    GameState.menu_background_motion = true
    GameState.ui_reduced_motion = true
    var packed := load(String(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene
    var main := packed.instantiate()
    add_child(main)
    await frames(24)
    var camera := main.get("menu_cam") as Preview
    var curtains := main.find_children("CurtainBreeze", "", true, false)
    ck(camera != null and main.get("_menu_only"), "real menu camera loaded")
    ck(curtains.size() == 4, "four real menu cloth controllers")
    if camera == null or curtains.size() != 4:
        done(); return
    var drivers := curtains.duplicate()
    drivers.append(camera)
    print("[BACKDROP-STARTUP] camera=", camera.is_processing(), " cloth=", curtains.map(func(node: Node) -> bool: return node.is_processing()))
    ck(stopped(drivers), "fresh reduced profile parks all five per-frame controllers")
    var first_pose := poses(curtains)
    ck(first_pose.all(func(v: Vector3) -> bool: return v == Vector3.ZERO), "no cloth drift on reduced startup")
    var world: Node3D = CLOTH.instantiate()
    world.name = "OrdinaryRoomCurtain"
    add_child(world)
    Breeze.attach(world, false)
    var room := world.get_node("CurtainBreeze") as Breeze
    var room_pose := sample(room)
    await frames(10)
    ck(poses(curtains) == first_pose, "startup lock persists through engine frames")
    ck(room.is_processing() and sample(room).x > room_pose.x, "regular room never parked by UI setting")
    GameState.ui_reduced_motion = false
    ck(running(drivers), "original animated preference immediately resumes all drivers")
    await frames(14)
    var moving := poses(curtains)
    ck(moving != first_pose, "weights advance after resume")
    var time := camera._t
    var index := camera._index
    GameState.ui_reduced_motion = true
    var held := poses(curtains)
    var cam_pose := camera.cam.transform
    var held_time := camera._t
    ck(stopped(drivers), "live reduced mode parks all five drivers")
    ck(camera._fade.color.a == 0.0, "release fade immediately, not one frame later")
    ck(held == moving, "preserve folds with no reset")
    await frames(18)
    ck(poses(curtains) == held, "no clock or blend writes on four frozen curtains")
    ck(camera.cam.transform == cam_pose and camera._t == held_time and camera._index == index and held_time >= time, "camera holds fixed composition")
    GameState.menu_background_motion = false
    GameState.ui_reduced_motion = false
    ck(stopped(drivers), "restoring standard respects separately selected still backdrop")
    await frames(8)
    ck(poses(curtains) == held, "the still option holds the same cloth phase")
    GameState.menu_background_motion = true
    ck(running(drivers), "restoring animated backdrop reconnects all drivers")
    await frames(12)
    ck(poses(curtains) != held and camera._t != held_time, "camera and cloth continue from held time")
    ck(room.is_processing(), "room remains active through all preference changes")
    done()

func done() -> void:
    print("[BACKDROP-REST] checks=%d failed=%d" % [checks, failed])
    AudioManager.request_quit(int(failed > 0))
