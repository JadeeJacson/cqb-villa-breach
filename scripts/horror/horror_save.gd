class_name HorrorSave
extends RefCounted
## 《零号频道》本模式独立存档（M3）：user://channel_zero_save.json，
## 与主线存档格式完全隔离（主线 GameState/存档一概不碰）。
## 文件结构（版本 1）：
##   {version, ending: ""|"cut"|"carry",
##    progress: null | {chapter, room, pos:[x,y,z], achieved:[...], act4,
##                      ammo, shotgun_ammo, has_pistol, has_shotgun,
##                      difficulty, consumed:[...]}}
## progress 是进行中快照（存档点写入、抓获回滚优先读它）；ending 是通关
## 记录（写 ending 时清空 progress，主菜单角标只读 ending 字段）。
## 「继续」是一次性意图：主菜单按下《零号频道》按钮且存在 progress 时写
## CONTINUE_FLAG 文件，mode 启动时消费它才恢复——直接跑场景/测试实例化
## mode 都不会被旧存档污染。

const SAVE_PATH := "user://channel_zero_save.json"
const CONTINUE_FLAG := "user://channel_zero_continue.flag"
const SAVE_VERSION := 1


static func read_save() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var text := FileAccess.get_file_as_string(SAVE_PATH)
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}


static func _write_save(data: Dictionary) -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data))


## 进行中快照写入：保留既有 ending（通关记录不被新一局的存档点抹掉，
## 直到新结局覆盖它）。
static func store_progress(progress: Dictionary) -> void:
	var data := read_save()
	data["version"] = SAVE_VERSION
	data["ending"] = str(data.get("ending", ""))
	data["progress"] = progress
	_write_save(data)


## 结局落盘：progress 清空（下次进模式是新开局），ending 供主菜单角标读。
static func store_ending(ending: String) -> void:
	var data := read_save()
	data["version"] = SAVE_VERSION
	data["ending"] = ending
	data["progress"] = null
	_write_save(data)


static func progress_of(data: Dictionary) -> Dictionary:
	var p: Variant = data.get("progress", null)
	return p if p is Dictionary else {}


static func ending_of(data: Dictionary) -> String:
	return str(data.get("ending", ""))


## 主菜单侧：存在进行中存档时，按下入口按钮先立「继续」意图再切场景。
static func request_continue() -> void:
	var f := FileAccess.open(CONTINUE_FLAG, FileAccess.WRITE)
	if f != null:
		f.store_string("1")


## mode 侧：消费一次性意图。无意图返回 false（新开局）。
static func consume_continue_request() -> bool:
	if not FileAccess.file_exists(CONTINUE_FLAG):
		return false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CONTINUE_FLAG))
	return true


## 测试/调试：存档与意图一并清掉，回到「从没玩过」。
static func clear_all() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	if FileAccess.file_exists(CONTINUE_FLAG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CONTINUE_FLAG))
