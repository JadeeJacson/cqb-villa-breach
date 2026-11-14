class_name HorrorSettings
extends RefCounted
## 《零号频道》本模式独立设置（M4）：user://channel_zero_settings.json，
## 与进度存档（HorrorSave）分开——设置是玩家偏好、跨局存续，不进主线
## 设置体系（GraphicsSettings），主线一行不碰。
## 字段（版本 1）：
##   difficulty       "story"|"normal"|"hard"——只映射主播冷却三档
##                    （meta.stalker_cooldown_sec），纪律：不碰伤害/弹药/遭遇数。
##   subtitles        bool，字幕开关（默认开）。
##   guide            bool，节目单引导卡开关（默认开，M5 收口）。
##   volume_cap_db    float，突发音量上限：sound 事件播放音量的天花板（dB）。
##   static_strength  "standard"|"low"，静电覆盖强度档（英雄屏卡/消散/
##                    抓获/镜面的静电强度统一读它，见 HorrorMode.static_fx_scale）。
##   photo_ack        bool，光敏警告已确认（确认后不再弹警告卡）。
##   no_herald        bool，无预告模式（通关解锁，UI 层把关，逻辑层只认字段）。

const SETTINGS_PATH := "user://channel_zero_settings.json"
const SETTINGS_VERSION := 1


static func defaults() -> Dictionary:
	return {
		"version": SETTINGS_VERSION,
		"difficulty": "normal",
		"subtitles": true,
		"guide": true,
		"volume_cap_db": -6.0,
		"static_strength": "standard",
		"photo_ack": false,
		"no_herald": false,
	}


## 读设置：文件缺失/损坏一律回默认；已有字段逐个覆盖默认值（向前兼容）。
static func load_settings() -> Dictionary:
	var out := defaults()
	if not FileAccess.file_exists(SETTINGS_PATH):
		return out
	var text := FileAccess.get_file_as_string(SETTINGS_PATH)
	if text.is_empty():
		return out
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return out
	for key in out.keys():
		if parsed.has(key):
			out[key] = parsed[key]
	out["version"] = SETTINGS_VERSION
	return out


static func save_settings(settings: Dictionary) -> void:
	var merged := defaults()
	for key in merged.keys():
		if settings.has(key):
			merged[key] = settings[key]
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(merged))


## 测试用：删设置文件，回到「从没设置过」。
static func clear_all() -> void:
	if FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))
