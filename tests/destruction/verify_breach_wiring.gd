extends Node3D
## 破坏技术接线契约（verify_breach_wiring，2026-11-11）：
## ① 出厂关闭时全部 API 零漂移；② 全仓爆炸发射点静态白名单（防绕过）；
## ③ is_flash 分流记账；④ navmesh 重烘焙请求只发不等；
## ⑤ 破洞登记成 door:null 开口边，听觉层按 OPENING 衰减；
## ⑥ 复位不污染其它套件。
## 跑法：run_regression --suites breach_wiring；完成标记 [BREACH-WIRING]。

const Wiring = preload("res://scripts/destruction/breach_wiring.gd")
const Hears = preload("res://scripts/core/hears.gd")


class BakeProbe extends Node3D:
	var calls := 0

	func bake_navigation_mesh(_on_thread: bool) -> void:
		calls += 1


var checks := 0
var failures := 0


func _ok(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
	print("  OK   " if value else "[FAIL] ", label)


func _ready() -> void:
	var t := Timer.new()
	t.wait_time = 110.0
	t.one_shot = true
	t.timeout.connect(func() -> void:
		print("[BREACH-WIRING] checks=%d failed=%d WATCHDOG" % [checks, failures])
		AudioManager.request_quit(1))
	add_child(t)
	t.start()
	_run.call_deferred()


func _scan(dir_path: String, hits: Dictionary) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	d.list_dir_begin()
	var entry := d.get_next()
	while entry != "":
		if not entry.begins_with("."):
			var full := dir_path.path_join(entry)
			if d.current_is_dir():
				_scan(full, hits)
			elif entry.ends_with(".gd"):
				var text := FileAccess.get_file_as_string(full)
				var n := text.count("EventBus.explosion.emit(")
				if n > 0:
					hits[full] = n
		entry = d.get_next()
	d.list_dir_end()


func _run() -> void:
	var base: Array = [{"a": "r1", "b": "r2", "door": null, "stair": true}]
	var probe := BakeProbe.new()

	# ---- ① 出厂关闭：零漂移 ----
	Wiring.enabled = false
	Wiring.reset()
	_ok(Wiring.enabled == false, "出厂开关 enabled=false")
	Wiring.note_blast(Vector3(1, 2, 3), false)
	_ok(Wiring.blasts.is_empty(), "关闭时 note_blast 不记账")
	_ok(Wiring.register_opening("r1", "r2") == false, "关闭时 register_opening 不登记")
	_ok(Wiring.request_rebake(probe) == false, "关闭时 request_rebake 不烘焙")
	_ok(Wiring.hearing_edges(base) == base, "关闭时 hearing_edges 逐字返回原数组")
	_ok(Wiring.openings.is_empty() and Wiring.rebakes == 0, "关闭时开口与重烘焙计数为 0")

	# ---- ② 爆炸入口静态白名单：全仓不许出现未审计发射点 ----
	var hits: Dictionary = {}
	_scan("res://scripts", hits)
	var total := 0
	for k in hits:
		total += int(hits[k])
	_ok(total == 5, "全仓 EventBus.explosion.emit 共 5 处（实得 %d）" % total)
	_ok(hits.size() == 3, "发射点分布在 3 个脚本（实得 %d）" % hits.size())
	var throwable := "res://scripts/weapons/throwable.gd"
	var door := "res://scripts/world/door.gd"
	var demolition := "res://scripts/tdm/match.gd"
	_ok(int(hits.get(throwable, 0)) == 2, "throwable.gd 手雷/闪光两处")
	_ok(int(hits.get(door, 0)) == 2, "door.gd 门陷阱/破门炸药两处")
	_ok(int(hits.get(demolition, 0)) == 1, "match.gd 爆破引信一处")
	var t_text := FileAccess.get_file_as_string(throwable)
	var d_text := FileAccess.get_file_as_string(door)
	var m_text := FileAccess.get_file_as_string(demolition)
	_ok(t_text.contains("Effects.explosion(") and d_text.contains("Effects.explosion(")
		and m_text.contains("Effects.explosion("), "三个发射点都走 Effects.explosion 演出")
	_ok(t_text.count("EventBus.explosion.emit(pos, true)") == 1
		and t_text.count("EventBus.explosion.emit(pos, false)") == 1
		and d_text.count("EventBus.explosion.emit(pos, true)") == 1
		and d_text.count("EventBus.explosion.emit(pos, false)") == 1
		and m_text.count("EventBus.explosion.emit(pos, false)") == 1,
		"五个发射点各有 is_flash true/false 分流")

	# ---- ③ 开启后爆炸分流记账 ----
	Wiring.enabled = true
	Wiring.reset()
	_ok(Wiring.blasts.is_empty() and Wiring.openings.is_empty() and Wiring.rebakes == 0,
		"reset 清空全部接线账")
	Wiring.note_blast(Vector3(1, 2, 3), true)
	Wiring.note_blast(Vector3(4, 5, 6), false)
	_ok(Wiring.blasts.size() == 2, "两次爆炸各记一条")
	_ok(bool(Wiring.blasts[0].get("is_flash", false)) == true, "闪光档 is_flash=true")
	_ok(bool(Wiring.blasts[1].get("is_flash", true)) == false, "破片档 is_flash=false")
	_ok(Wiring.blasts[1].get("pos") == Vector3(4, 5, 6), "爆心坐标逐字保留")

	# ---- ④ navmesh：只发请求，不等结果 ----
	_ok(Wiring.request_rebake(null) == false, "空区域不烘焙")
	_ok(Wiring.request_rebake(probe) == true and probe.calls == 1,
		"开启时向 NavigationRegion 发出一次异步烘焙请求")
	_ok(Wiring.rebakes == 1, "重烘焙计数为 1")

	# ---- ⑤ 声音：破洞 = door:null 开口边 ----
	_ok(Wiring.register_opening("", "r2") == false, "房间归不出时不登记")
	_ok(Wiring.register_opening("r1", "r1") == false, "两侧同一房间时不登记")
	_ok(Wiring.register_opening("r3", "r4") == true, "合法破洞登记成功")
	var merged := Wiring.hearing_edges(base)
	_ok(merged.size() == base.size() + 1, "hearing_edges 追加一条开口边")
	var added: Dictionary = merged[merged.size() - 1]
	_ok(added.get("door") == null and added.get("a") == "r3" and added.get("b") == "r4",
		"追加边为 door:null 的开口边")
	_ok(is_equal_approx(Wiring.opening_atten(added), Hears.OPENING),
		"开口边按 Hears.OPENING 衰减（不另造系数）")
	Wiring.enabled = false
	_ok(Wiring.hearing_edges(base).size() == base.size(), "再次关闭即不再追加开口")

	# ---- ⑥ 实例作用域 ----
	var first := Node3D.new()
	var second := Node3D.new()
	Wiring.enabled = false
	Wiring.owner = null
	Wiring.reset()
	_ok(Wiring.claim(first), "first map can claim breach wiring")
	_ok(not Wiring.claim(second), "second map cannot steal an active owner")
	Wiring.release(second)
	_ok(Wiring.enabled and Wiring.owner == first, "non-owner release leaves the active map untouched")
	Wiring.release(first)
	_ok(not Wiring.enabled and Wiring.owner == null, "owner release restores factory scope")
	first.free()
	second.free()

	# ---- ⑦ 复位 ----
	Wiring.reset()
	_ok(Wiring.blasts.is_empty() and Wiring.openings.is_empty() and Wiring.rebakes == 0,
		"收尾复位，不污染后续套件")
	_ok(Wiring.enabled == false, "收尾恢复出厂关闭")

	print("[BREACH-WIRING] checks=%d failed=%d" % [checks, failures])
	AudioManager.request_quit(0 if failures == 0 else 1)
