extends SceneTree
## Optional QA launcher: loads the configured production main scene unchanged.
## Wall/CPU/render counters are NOT GPU timestamp measurements or certification.
var csv:FileAccess
var output:=""
var began:int=0
var samples:int=0
var previous_wall_tick:int=0
var seconds:float=300.0
var finished:=false
var ready_to_sample:=false
var manifest:Dictionary={}
func _initialize()->void:
    output=OS.get_environment("CHARACTER_CERT_OUT")
    if output.is_empty() or not output.is_absolute_path():
        push_error("CHARACTER_CERT_OUT must be an absolute directory outside the project");quit(2);return
    var project_dir:=ProjectSettings.globalize_path("res://").simplify_path().trim_suffix("/")
    var resolved:=output.simplify_path().trim_suffix("/")
    if resolved==project_dir or resolved.begins_with(project_dir+"/"):
        push_error("Write QA output outside the project");quit(2);return
    if DirAccess.make_dir_recursive_absolute(output)!=OK:
        push_error("Cannot create output directory");quit(2);return
    var raw:=OS.get_environment("CHARACTER_CERT_SECONDS")
    if not raw.is_empty():
        if not raw.is_valid_float() or float(raw)<1 or float(raw)>3600:
            push_error("CHARACTER_CERT_SECONDS must be 1..3600");quit(2);return
        seconds=float(raw)
    csv=FileAccess.open(output.path_join("frame-counters.csv"),FileAccess.WRITE)
    if csv==null:push_error("Cannot create frame CSV");quit(2);return
    csv.store_line("sample,elapsed_s,wall_interval_ms,engine_delta_ms,engine_process_ms,engine_physics_ms,draw_calls,primitives,objects,nodes,static_memory_bytes,video_memory_bytes")
    var hashes:Dictionary={}
    for path:String in ["res://project.godot","res://scripts/characters/locomotion/gameplay_rig.gd","res://scripts/characters/locomotion/locomotion_study.gd","res://scripts/characters/ragdoll/character_ragdoll.gd","res://scripts/ai/enemy.gd","res://scripts/ai/buddy.gd","res://scripts/ai/hostage.gd"]:
        hashes[path]=FileAccess.get_sha256(path)
    manifest={"status":"recording_not_accepted","engine":Engine.get_version_info().string,"os":OS.get_name(),"processor":OS.get_processor_name(),"video_adapter":RenderingServer.get_video_adapter_name(),"display_backend":DisplayServer.get_name(),"renderer":RenderingServer.get_current_rendering_method(),"configured_main_scene":ProjectSettings.get_setting("application/run/main_scene"),"project_hashes":hashes,"requested_seconds":seconds,"fixed_fps_argument_present":OS.get_cmdline_args().has("--fixed-fps"),"physics_ticks_per_second":Engine.physics_ticks_per_second,"time_scale":Engine.time_scale,"arguments":OS.get_cmdline_args(),"user_arguments":OS.get_cmdline_user_args(),"manual_operator_note":OS.get_environment("CHARACTER_CERT_NOTE"),"scope":"Wall intervals and CPU/engine counters only. No GPU frame-time query. Loading, menus and scene transitions retained; not an FPS pass/fail. Headless/software/fixed-FPS runs cannot certify device performance.","acceptance":"not_assessed","started_unix":Time.get_unix_time_from_system()}
    write_manifest()
    launch.call_deferred()
func launch()->void:
    var scene:String=ProjectSettings.get_setting("application/run/main_scene","")
    var result:=change_scene_to_file(scene)
    if result!=OK:
        manifest["launch_error"]=result;finish("main_scene_load_failed",2);return
    began=Time.get_ticks_usec();previous_wall_tick=began;ready_to_sample=true
    print("CHARACTER_DEVICE_SESSION_STARTED main=",scene," output=",output)
func _process(delta:float)->bool:
    if not ready_to_sample or finished:return false
    var now:=Time.get_ticks_usec()
    var elapsed:=float(now-began)/1000000.0
    var wall_ms:=float(now-previous_wall_tick)/1000.0
    previous_wall_tick=now
    samples+=1
    csv.store_csv_line(PackedStringArray([str(samples),str(elapsed),str(wall_ms),str(delta*1000.0),str(Performance.get_monitor(Performance.TIME_PROCESS)*1000.0),str(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0),str(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),str(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),str(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),str(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),str(Performance.get_monitor(Performance.MEMORY_STATIC)),str(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))]))
    if samples%120==0:csv.flush()
    if elapsed>=seconds:finish("requested_duration",0)
    elif Input.is_physical_key_pressed(KEY_F12):finish("operator_f12",0)
    return false
func write_manifest()->void:
    var file:=FileAccess.open(output.path_join("session.json"),FileAccess.WRITE)
    if file!=null:file.store_string(JSON.stringify(manifest,"  "));file.close()
func finish(reason:String,code:int)->void:
    if finished:return
    finished=true;ready_to_sample=false
    if csv!=null:csv.flush();csv.close();csv=null
    manifest["status"]="recorded_not_accepted";manifest["stop_reason"]=reason;manifest["samples"]=samples
    manifest["elapsed_wall_s"]=float(Time.get_ticks_usec()-began)/1000000.0 if began>0 else 0.0
    write_manifest();print("CHARACTER_DEVICE_SESSION_DONE samples=",samples," reason=",reason," acceptance=not_assessed")
    quit(code)
func _finalize()->void:
    if not finished and not output.is_empty() and not manifest.is_empty():
        finished=true
        if csv!=null:csv.flush();csv.close()
        manifest["status"]="interrupted_not_accepted";manifest["samples"]=samples
        manifest["stop_reason"]="application_exit";write_manifest()
