extends Node
## 用真实导演、进度与卡片，不创建电视台关卡。
class GuideMode extends "res://scripts/horror/horror_mode.gd":
	var lookups := 0
	func _guide_key_done(key: String) -> bool:
		lookups += 1
		return super._guide_key_done(key)


var checks := 0
var failed := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("[FAIL] " + label)


func _ready() -> void:
	var mode := GuideMode.new()
	var data := {
		"chapters": [{"id": "prologue", "title": "开场"}, {"id": "ch1", "title": "一"}],
		"events": [{"id": "sign", "trigger": {"kind": "interact", "key": "sheet"}}],
		"objectives": [
			{"chapter": "prologue", "done": ["sign"], "text": "签到"},
			{"chapter": "prologue", "done": ["power"], "text": "开灯"},
			{"chapter": "prologue", "done": ["desk", "alternate"], "text": "检查桌面"},
			{"chapter": "prologue", "done": ["ch:prologue"], "text": "上楼"},
			{"chapter": "ch1", "done": ["ending"], "text": "播出"},
		],
	}
	mode._data = data
	mode._chapter_order.assign(["prologue", "ch1"])
	mode.progression = HorrorProgression.new(data)
	mode.screens = HorrorScreens.new(data)
	mode.director = HorrorDirector.new(data, mode.progression, mode.screens)
	var layer := CanvasLayer.new()
	add_child(layer)
	mode._build_guide_card(layer)
	var card = mode._guide
	check(mode.lookups == 2, "stop after first two pending objectives")
	check(card._main.text == "▶ 签到" and card._next.text == "　开灯", "initial page")
	for i in 120:
		mode._update_guide(1.0 / 60)
	check(mode.lookups == 2 and is_zero_approx(card._flash), "idle frames never rescan")
	mode.interact("sheet")
	check(mode.guide_state().main == "开灯", "query reflects event immediately")
	mode._update_guide()
	check(card._main.text == "▶ 开灯", "event refresh")
	mode.progression.achieve("power")
	mode._update_guide()
	check(card._main.text == "▶ 检查桌面", "progress refresh")
	mode.activate_interactable({"id": "alternate"})
	mode._update_guide()
	check(card._main.text == "▶ 上楼", "alternate completion key")
	mode.current_chapter = "ch1"
	mode._update_guide()
	check(card._main.text == "▶ 播出" and card._next.text == "", "chapter refresh")
	mode._rollback_event_state({"consumed": ["other"]})
	mode._update_guide()
	check(card._main.text == "▶ 检查桌面", "same-size interaction rollback")
	mode.guide_enabled = false
	mode._update_guide()
	check(not mode._guide_box.visible, "hide")
	mode.progression.restore(["other"])
	mode.guide_enabled = true
	mode._update_guide()
	check(card._main.text == "▶ 开灯", "restore while hidden")
	mode.director.restore_fired(["other"])
	mode._update_guide()
	check(card._main.text == "▶ 签到", "same-size event rollback")
	mode.ending = "done"
	mode._update_guide()
	check(not mode._guide_box.visible and mode.guide_state().main == "", "hide at ending")
	mode.free()
	print("[PROGRAM-GUIDE] checks=%d failed=%d" % [checks, failed])
	AudioManager.request_quit(1 if failed else 0)
