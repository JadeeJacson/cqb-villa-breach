extends SceneTree
const View = preload("res://scripts/fps/smg/fps_smg_view.gd")
const Pipe = preload("res://scripts/fps/core/fps_pose_pipeline.gd")
const A = preload("res://scripts/fps/core/fps_state_machine.gd").Action
var world: Node3D
var cam: Camera3D
var view
func _initialize() -> void: call_deferred("run")
func run() -> void:
    world=Node3D.new(); root.add_child(world)
    cam=Camera3D.new(); cam.fov=75; cam.near=0.01; cam.cull_mask=1<<9;world.add_child(cam)
    var env:=WorldEnvironment.new();var e:=Environment.new()
    e.background_mode=Environment.BG_COLOR;e.background_color=Color(0.08,0.10,0.13)
    e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color(0.75,0.82,1);e.ambient_light_energy=0.7
    env.environment=e;world.add_child(env)
    for cfg in [[Vector3(-3,3,2),1.7],[Vector3(2,1,-3),1.3]]:
        var l:=DirectionalLight3D.new();world.add_child(l);l.position=cfg[0];l.look_at(Vector3.ZERO);l.light_energy=cfg[1];l.light_cull_mask=1<<9;l.layers=1<<9
    for pos in [Vector3(-0.5,0.6,0.5),Vector3(0.5,0.3,-0.4)]:
        var fill:=OmniLight3D.new();fill.position=pos;fill.light_energy=2.5;fill.omni_range=3;fill.layers=1<<9;fill.light_cull_mask=1<<9;world.add_child(fill)
    view=View.new();view.camera=cam;world.add_child(view)
    if view.failure!="": print(view.failure);quit(1);return
    var args=OS.get_cmdline_user_args(); var output:="/data/vk9-fps-renders"
    if args.size()>0:output=args[0]
    DirAccess.make_dir_recursive_absolute(output)
    var frames=[ ["hip",0.0,0,0.0],["ads",1.0,0,0.0],["reach",0.0,A.RELOAD_TAC,0.11],["mag_out",0.0,A.RELOAD_TAC,0.28],["draw",0.0,A.RELOAD_TAC,0.52],["seat",0.0,A.RELOAD_TAC,0.81],["charge",0.0,A.RELOAD_EMPTY,0.875] ]
    for f in frames:
        view.sync_fps_snapshot({"ads":f[1],"action":f[2],"action_p":f[3]},0)
        await process_frame;await process_frame;await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_png(output+"/"+f[0]+".png")
        print(f[0]," errors=",view.contact_error," failures=",view.solver_failures.size())
    print("IK_FAILURES ",view.solver_failures.slice(0,10))
    quit(1 if view.solver_failures.size()>0 else 0)
