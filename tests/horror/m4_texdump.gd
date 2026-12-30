extends SceneTree
## 离线验贴图：把镜面剪影贴图与抓获静电贴图直接存 PNG 审读，
## 隔离「贴图本身对比度」与「场景内自发光洗白」两个变量。

func _initialize() -> void:
	var dir := OS.get_environment("CZ_CAPTURE_DIR")
	HorrorStalker._mirror_texture().get_image().save_png(dir + "/tex_mirror.png")
	HorrorStalker._static_full_texture().get_image().save_png(dir + "/tex_caught.png")
	print("[CZ-TEXDUMP] done")
	quit(0)
