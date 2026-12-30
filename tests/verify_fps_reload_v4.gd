extends "res://tests/verify_fps_reload.gd"
## 同一套换弹验收，但用游戏实际使用的 V4 手臂视图（fps_ak_v4_view）跑。
## 背景：V4 手臂整体后移 0.22m（ARMS_OFFSET），默认的 V3 视图测不出“手够不到弹匣”的问题。
func _initialize() -> void:
    OS.set_environment("CQB_FPS_RELOAD_VIEW","res://scripts/fps/ak/fps_ak_v4_view.gd")
    super._initialize()
