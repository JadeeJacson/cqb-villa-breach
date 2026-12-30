extends Node3D
## Bot 学习 P2 第一件 · BotProfile 参数收口契约（verify_bot_profile）：
## ① baseline_v0 四段齐全；② 基线值与代码现值对照表逐项相等（防漂移钉）；
## ③ 难度→档案映射四格；④ 出生级零漂移：baseline 下敌人 _cfg 的
## burst/burst_cd 与 KIND_CFG 原表逐值相同；⑤ 坏 id 回落 baseline 段。
## 跑法：run_regression --suites bot_profile；完成标记 [BOT-PROFILE]。

const BotProf = preload("res://scripts/ai/bot_profile.gd")

var checks := 0
var failures := 0


func _ok(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
	print("  OK   " if value else "[FAIL] ", label)


func _ready() -> void:
	var t := Timer.new()
	t.wait_time = 280.0
	t.one_shot = true
	t.timeout.connect(func() -> void:
		print("[BOT-PROFILE] checks=%d failed=%d WATCHDOG" % [checks, failures])
		AudioManager.request_quit(1))
	add_child(t)
	t.start()
	_run.call_deferred()


func _run() -> void:
	var saved_id: String = GameState.bot_profile_id
	var saved_diff: int = GameState.difficulty
	var saved_tac: int = GameState.enemy_tactics

	# ---- ① 档案结构 ----
	var prof := BotProf.load_profile("baseline_v0")
	_ok(not prof.is_empty(), "baseline_v0 可加载")
	var classes: Dictionary = prof.get("classes", {})
	for key in ["infantry", "rusher", "marksman", "buddy"]:
		_ok(classes.has(key), "段存在：" + key)

	# ---- ② 基线值 == 代码现值（盘点对照表，改任何一侧都必须红） ----
	var inf: Dictionary = classes.get("infantry", {})
	_ok(is_equal_approx(float(inf.get("vision_cone_cos", -1)), Enemy.SIGHT_FOV_COS), "infantry vision_cone_cos == SIGHT_FOV_COS")
	_ok(is_equal_approx(float(inf.get("vision_range_m", -1)), Enemy.SIGHT_BASE_D), "infantry vision_range_m == SIGHT_BASE_D")
	_ok(is_equal_approx(float(inf.get("peek_time_s", -1)), Enemy.PEEK_OUT), "infantry peek_time_s == PEEK_OUT")
	_ok(is_equal_approx(float(inf.get("grenade_cooldown_s", -1)), Enemy.FLUSH_CD), "infantry grenade_cooldown_s == FLUSH_CD")
	_ok(is_equal_approx(float(inf.get("callout_radius_m", -1)), 20.0), "infantry callout_radius_m == 20.0（_on_alert_share 门）")
	_ok(is_equal_approx(float(inf.get("retreat_hp_frac", -1)), float(Enemy.MORALE["wound_half"])), "infantry retreat_hp_frac == MORALE.wound_half")
	_ok(is_equal_approx(float(inf.get("morale_recover_s", -1)), float(Enemy.MORALE["recover"])), "infantry morale_recover_s == MORALE.recover")
	for kind_key in [["infantry", Enemy.Kind.RIFLE], ["rusher", Enemy.Kind.RUSH], ["marksman", Enemy.Kind.MARKSMAN]]:
		var seg: Dictionary = classes.get(kind_key[0], {})
		var cfg: Dictionary = Enemy.KIND_CFG[kind_key[1]]
		var b: Array = cfg["burst"]
		_ok(is_equal_approx(float(seg.get("burst_len", -1)), float(int(b[0]) + int(b[1])) / 2.0), kind_key[0] + " burst_len == KIND_CFG burst 中枢")
		_ok(is_equal_approx(float(seg.get("burst_gap_ms", -1)), float(cfg["burst_cd"]) * 1000.0), kind_key[0] + " burst_gap_ms == KIND_CFG burst_cd")
	var bud: Dictionary = classes.get("buddy", {})
	_ok(is_equal_approx(float(bud.get("vision_range_m", -1)), Buddy.SIGHT_RANGE), "buddy vision_range_m == Buddy.SIGHT_RANGE")
	_ok(is_equal_approx(float(bud.get("vision_cone_cos", -1)), Buddy.SIGHT_FOV_COS), "buddy vision_cone_cos == Buddy.SIGHT_FOV_COS")
	_ok(is_equal_approx(float(bud.get("burst_gap_ms", -1)), 120.0), "buddy burst_gap_ms == 120（本人字面量 0.12s）")

	# ---- ③ 难度映射五格 ----
	GameState.bot_profile_id = "baseline_v0"
	GameState.difficulty = GameState.DIFF_STANDARD
	_ok(GameState.profile_for_difficulty() == "rookie", "标准 → rookie")
	GameState.difficulty = GameState.DIFF_HARD
	_ok(GameState.profile_for_difficulty() == "veteran", "硬核 → veteran")
	GameState.difficulty = GameState.DIFF_NIGHTMARE
	GameState.enemy_tactics = 1
	_ok(GameState.profile_for_difficulty() == "elite", "噩梦+战术<小队 → elite")
	GameState.enemy_tactics = GameState.TACTICS_SQUAD
	_ok(GameState.profile_for_difficulty() == "ace", "噩梦+小队档 → ace")
	# 进化体验档（2026-11-11 制作人拍板）：DIFF_EVOLVED → evolved_g9i9。
	# 数值行逐字抄标准档（DIFF_PLAN[3] == DIFF_PLAN[0]），差异只在 BotProfile。
	GameState.difficulty = GameState.DIFF_EVOLVED
	_ok(GameState.profile_for_difficulty() == "evolved_g9i9", "进化档 → evolved_g9i9")
	var evo_prof: Dictionary = BotProf.load_profile("evolved_g9i9")
	_ok(not evo_prof.is_empty() and String(evo_prof.get("status", "")) == "experimental"
		and (evo_prof.get("classes", {}) as Dictionary).size() == 4,
		"进化档案可加载、标 experimental、四段齐全")
	_ok(GameState.DIFF_PLAN[3] == GameState.DIFF_PLAN[0], "进化档数值行逐字抄标准行")
	GameState.difficulty = GameState.DIFF_STANDARD

	# ---- ④ 出生级零漂移（baseline 下 _cfg 与原表逐值同） ----
	GameState.difficulty = GameState.DIFF_STANDARD
	for k in [Enemy.Kind.RIFLE, Enemy.Kind.RUSH, Enemy.Kind.MARKSMAN]:
		var e := Enemy.new()
		e.kind = k
		add_child(e)
		var want: Dictionary = Enemy.KIND_CFG[k]
		_ok(e._cfg["burst"] == want["burst"], "kind=%d burst 零漂移 %s" % [k, str(e._cfg["burst"])])
		_ok(is_equal_approx(float(e._cfg["burst_cd"]), float(want["burst_cd"])), "kind=%d burst_cd 零漂移" % k)
		_ok(not e._prof.is_empty(), "kind=%d 档案段已载入" % k)
		e.queue_free()

	# ---- ⑤ 坏 id 回落 ----
	GameState.bot_profile_id = "no_such_profile"
	var seg := BotProf.segment("infantry")
	_ok(is_equal_approx(float(seg.get("vision_range_m", -1)), Enemy.SIGHT_BASE_D), "坏 id 时 segment 回落 baseline")
	GameState.bot_profile_id = "baseline_v0"
	_ok(BotProf.param("infantry", "vision_range_m", -1.0) == Enemy.SIGHT_BASE_D, "param() 读 baseline")

	GameState.bot_profile_id = saved_id
	GameState.difficulty = saved_diff
	GameState.enemy_tactics = saved_tac
	print("[BOT-PROFILE] checks=%d failed=%d" % [checks, failures])
	AudioManager.request_quit(1 if failures > 0 else 0)
