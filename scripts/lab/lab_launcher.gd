extends RefCounted
## Separate processes keep Esc/quit in an experiment from closing the content hub.
## Candidate flags are scoped to spawn and restored, including unset vs empty values.
const ENV_KEYS := ["CQB_AR_FPS", "CQB_CS01_FPS", "CQB_M870_FPS", "CQB_AR_OPTIC", "CQB_CS01_OPTIC"]

static func unavailable_reason(entry: Dictionary) -> String:
    if OS.has_feature("web"):
        return "网页版本不支持独立窗口，请使用桌面工程。"
    if bool(entry.get("pending", false)) or String(entry.get("scene", "")).is_empty():
        return "尚未提供运行场景。"
    if bool(entry.get("source_only", false)) and not OS.has_feature("editor"):
        return "需要源码工程；发行包不包含此测试场。"
    if not ResourceLoader.exists(String(entry["scene"])):
        return "当前安装未包含此场景。"
    if not String(entry.get("bootstrap", "")).is_empty() and not ResourceLoader.exists(String(entry["bootstrap"])):
        return "当前安装缺少安全启动脚本。"
    return ""

static func arguments(entry: Dictionary, source_build: bool, project_path: String) -> PackedStringArray:
    var args := PackedStringArray()
    for value in entry.get("engine_args", []):
        args.append(String(value))
    # Preserve the running renderer, rather than relaunching Compatibility users in Forward+.
    args.append_array(["--rendering-method", RenderingServer.get_current_rendering_method()])
    if source_build:
        args.append_array(["--path", project_path])
    var bootstrap := String(entry.get("bootstrap", ""))
    if bootstrap.is_empty():
        args.append(String(entry["scene"]))
    else:
        args.append_array(["--script", bootstrap])
    var user_args: Array = entry.get("user_args", [])
    if not user_args.is_empty():
        args.append("--")
        for value in user_args:
            args.append(String(value))
    return args

static func spawn(entry: Dictionary, process_factory: Callable = Callable()) -> int:
    var requested: Dictionary = entry.get("environment", {})
    for key in requested:
        if not String(key) in ENV_KEYS:
            return ERR_INVALID_PARAMETER * -1
    var saved := {}
    for key in ENV_KEYS:
        saved[key] = [OS.has_environment(key), OS.get_environment(key)]
        OS.unset_environment(key)
    for key in requested:
        OS.set_environment(String(key), String(requested[key]))
    var args := arguments(entry, OS.has_feature("editor"), ProjectSettings.globalize_path("res://"))
    var pid: int
    if process_factory.is_valid():
        pid = int(process_factory.call(OS.get_executable_path(), args))
    else:
        pid = OS.create_process(OS.get_executable_path(), args)
    for key in ENV_KEYS:
        if bool(saved[key][0]):
            OS.set_environment(key, String(saved[key][1]))
        else:
            OS.unset_environment(key)
    return pid
