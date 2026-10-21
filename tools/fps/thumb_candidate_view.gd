extends "res://scripts/fps/ak/fps_ak_reload_view.gd"
## Offline QA adapter only. Never referenced by a gameplay/lab scene.
## Explicit external candidate path prevents silently treating a baseline as a solved pose.
func _ready() -> void:
    super._ready()
    if not failure.is_empty():return
    var path:=OS.get_environment("CQB_THUMB_SHAPES")
    if path.is_empty() or not FileAccess.file_exists(path):
        failure="CQB_THUMB_SHAPES must name an existing candidate JSON";return
    var candidate:=HandPose.load_shapes(path)
    if candidate.get("format","")!="cqb-fps-hand-shapes-v1" or not candidate.has("shapes"):
        failure="Invalid thumb candidate JSON";return
    shapes=candidate
    sample(amount)
