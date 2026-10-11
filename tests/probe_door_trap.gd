extends Node3D
## 门交互 V5.4 修复 + 门后拌雷特性：实测两件事。
##
## A. 点 F 后走近推门：旧版本点 F 一下松手，_push_door 就被 _release_door 清掉，
##    走近了 _tick_door_push 永远第一行 return。修复后点 F 开一条 28° 缝，
##    松手后走近门（PUSH_REACH 内）身体朝铰链方向挤 → 门继续开到底。
##    复现路径：crack_open → 玩家走近 → push_door_by 把 _a 推过 CRACK_ANGLE。
##
## B. 门后拌雷 arm / trigger / detonate 完整流程。
##    HANDLE_GRENADE：门转过 5° 后 1.5s 引信 → explosion + 90 伤害；
##    TRIPWIRE：玩家进入门后区域 → 1.0s 引信 → explosion；
##    disarm_trap：玩家近距离解雷后 trap_disarmed=true，再 arm 永远 false。
##
## 用法：Godot_console.exe --headless --path . res://tests/probe_door_trap.tscn

var _pass := 0
var _fail := 0


func _ready() -> void:
	_run()


func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
		print("  [ok] %s %s" % [label, detail])
	else:
		_fail += 1
		print("  [FAIL] %s %s" % [label, detail])


## Door.create 内部 add_child 是 deferred：同帧连续 add_child 之后 latch 还没真正进树，
## arm_trap 立刻读 latch.global_position 会触发 `!is_inside_tree()` 警告。真实 builder
## 也是同帧（连续 add_child + 配置），所以统一 await physics_frame 再配置。
func _make_door(pos: Vector3, locked: bool = false) -> Door:
	var d := Door.create(self, pos, 1.05, 0.0, 1.0, locked)
	return d


func _run() -> void:
	Effects.level_root = self
	add_to_group("probe_door_trap")

	# --- 地板（让物理层有地面） ---
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var fcol := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(20, 0.4, 20)
	fcol.shape = fbox
	floor_body.add_child(fcol)
	floor_body.position = Vector3(0, -0.2, 0)
	add_child(floor_body)
	await get_tree().physics_frame

	# ============================================================
	print("=== A. 点 F 后走近推门（bug 修复）===")
	# 拿一扇 dummy 门：hinge 在 (0,0,0)，宽 1.05，朝 +Z 一侧开（open_sign=1）
	var door := _make_door(Vector3(0, 0, 0))
	await get_tree().physics_frame
	# 模拟 _on_interact_pressed：crack_open → _push_door = door
	# 然后 _on_interact_released → _release_door 现在只清 _hold_door
	door.crack_open(Vector3(0, 1, 2.0))      # 来人在 +Z 侧
	# 关键路径：_release_door 不清 _push_door（修了旧 bug）。
	# 这里没有 Player，所以直接验证 Door.crack_open 之后玩家可以接着调 push_door_by。
	await _pump(door, 60)
	_check("点 F 开缝：门到了 CRACK_ANGLE（28°）",
		absf(door._a - Door.CRACK_ANGLE) < 0.01,
		"开度 %.1f°（预期 %.0f°）" % [rad_to_deg(door._a), rad_to_deg(Door.CRACK_ANGLE)])
	# 现在推门：模拟玩家走近（来自 +Z 侧，pos=(0, 1, 0.8)），距离铰链 0.8m < PUSH_REACH=1.9
	# 关键修复：这一推必须把门从 28° 推到更宽。旧版因为 target 被覆盖成 28° 而没效果。
	var before := door._a
	# 给一个 0.5m 的「意图位移」（mov_and_slide 之前的位移，对应 player.gd 的 wanted）
	# 门推到 FULL_ANGLE 大约需要 0.7m，所以 0.5m 应该把门推到 ~80°。
	for n in 30:
		door.push_door_by(deg_to_rad(120.0) * 0.5 / 30.0, Vector3(0, 1, 0.8))
		await get_tree().physics_frame
	var after := door._a
	_check("点 F 后走近推门：门从 28° 推到了 ≥ 50°",
		after >= deg_to_rad(50.0),
		"%.1f° → %.1f°（推进 %.1f°）" % [rad_to_deg(before), rad_to_deg(after), rad_to_deg(after - before)])
	# 推到 FULL_ANGLE 不算 bug —— 这是「点 F 后身体继续推」的完整路径
	for n in 60:
		door.push_door_by(deg_to_rad(120.0) * 0.5 / 60.0, Vector3(0, 1, 0.8))
		await get_tree().physics_frame
	_check("点 F + 身体推到底：门到了 FULL_ANGLE",
		door.is_open,
		"open_frac=%.0f%%" % (door.open_frac * 100.0))
	# 关门动作中身体推：必须被忽略，否则「边关门边按 W」会让门来回抖
	door.close_door()
	await _pump(door, 5)
	var at_close := door._a
	for n in 30:
		var got := door.push_door_by(deg_to_rad(120.0) * 0.5 / 30.0, Vector3(0, 1, 0.8))
		await get_tree().physics_frame
		if got > 0.0:
			break
	_check("关门动作中身体推：被忽略（got=0，门继续在关）",
		door._a < at_close,
		"%.1f° → %.1f°" % [rad_to_deg(at_close), rad_to_deg(door._a)])
	await _pump(door, 60)
	door.queue_free()
	await get_tree().physics_frame

	# ============================================================
	print("")
	print("=== B. 门后拌雷：arm / trigger / detonate ===")
	# B1. HANDLE_GRENADE：门转过 5° 触发 → 1.5s 引信 → explosion
	var t1 := _make_door(Vector3(8, 0, 0))
	await get_tree().physics_frame
	t1.arm_trap(Door.Trap.HANDLE_GRENADE)
	_check("arm_trap 成功", t1.trap_armed and t1.trap_kind == Door.Trap.HANDLE_GRENADE,
		"armed=%s kind=%d" % [t1.trap_armed, t1.trap_kind])
	_check("arm_trap 视觉：门把手下挂了一个 mesh 组", t1._trap_vis != null and t1._trap_vis.get_child_count() > 0,
		"children=%d" % t1._trap_vis.get_child_count() if t1._trap_vis != null else "null")
	# 重复 arm 必须失败
	var ok2 := t1.arm_trap(Door.Trap.HANDLE_GRENADE)
	_check("重复 arm_trap 失败（已经在 armed）", not ok2)
	# 打开门：crack_open 触发
	t1.crack_open(Vector3(8, 1, 2.0))
	# 触发条件是 _a > 5°，crack_open 转 28° 立刻触发 trap_detonate_at
	await _pump(t1, 5)
	_check("门转过 5° 后 HANDLE_GRENADE 进入引信",
		t1.trap_detonate_at > 0.0,
		"detonate_at=%.3f fuse=%.3f" % [t1.trap_detonate_at, t1.trap_fuse])
	# 等引信 1.5s 到期 + 多几帧让 _check_trap_detonate 跑完
	await get_tree().create_timer(1.8).timeout
	await _pump(t1, 5)
	_check("HANDLE_GRENADE 引信到期：armed=false, kind=NONE",
		not t1.trap_armed and t1.trap_kind == Door.Trap.NONE)
	_check("HANDLE_GRENADE 引爆后视觉 mesh 被清掉", t1._trap_vis == null)
	t1.queue_free()
	await get_tree().physics_frame

	# B2. disarm_trap：armed=true 时返回 true，之后再 arm 返回 false
	var t2 := _make_door(Vector3(16, 0, 0))
	await get_tree().physics_frame
	t2.arm_trap(Door.Trap.TRIPWIRE)
	_check("TRIPWIRE arm 成功", t2.trap_armed and t2.trap_kind == Door.Trap.TRIPWIRE)
	var d_ok := t2.disarm_trap()
	_check("disarm_trap 成功", d_ok and not t2.trap_armed and t2.trap_disarmed)
	var re_arm := t2.arm_trap(Door.Trap.TRIPWIRE)
	_check("已被解过的门再 arm 失败", not re_arm)
	t2.queue_free()
	await get_tree().physics_frame

	# B3. arm_trap 拒绝已开过的门
	var t3 := _make_door(Vector3(24, 0, 0))
	await get_tree().physics_frame
	t3.crack_open(Vector3(24, 1, 2.0))
	await _pump(t3, 60)
	var arm_after_open := t3.arm_trap(Door.Trap.HANDLE_GRENADE)
	_check("已开过的门不能再 arm_trap（玩家看到过的门藏不了雷）",
		not arm_after_open)
	t3.queue_free()
	await get_tree().physics_frame

	# B4. 玩家站在门后 → TRIPWIRE 触发
	# 在门后 1.0m × 0.6m 区域放一个玩家 capsule（layer=2）
	var t4 := _make_door(Vector3(-8, 0, 0))
	await get_tree().physics_frame
	t4.arm_trap(Door.Trap.TRIPWIRE)
	# 放一个玩家 capsule：门在 (-8, 0, 0)，TRIPWIRE_BEHIND=1.0，
	# n=(0,0,1)，behind = (-8, 0, -1)（门后那一侧）
	var pbody := StaticBody3D.new()
	pbody.collision_layer = 2 | 8           # 同时被 trap 探到 + 伤害打到
	pbody.collision_mask = 0
	var pcol := CollisionShape3D.new()
	var cbox := CapsuleShape3D.new()
	cbox.radius = 0.3
	cbox.height = 1.6
	pcol.shape = cbox
	pbody.add_child(pcol)
	pbody.position = Vector3(-8, 1.0, -1.0)
	add_child(pbody)
	await get_tree().physics_frame
	await _pump(t4, 5)
	_check("TRIPWIRE 有人踩进门后区域：进入引信",
		t4.trap_detonate_at > 0.0,
		"detonate_at=%.3f" % t4.trap_detonate_at)
	pbody.queue_free()
	await get_tree().physics_frame
	# 等引信到爆
	await get_tree().create_timer(1.3).timeout
	await _pump(t4, 5)
	_check("TRIPWIRE 引信到期：armed=false, kind=NONE",
		not t4.trap_armed and t4.trap_kind == Door.Trap.NONE)
	t4.queue_free()
	await get_tree().physics_frame

	# ============================================================
	print("")
	print("=== C. 随机布置 API：arm_trap_random + random_fill ===")
	# C1. arm_trap_random 在 100 次重复上要让每种 kind 都出现，且 NONE 占比最大。
	# 用概率表固定（不靠 randf 默认）：每种权重 0.1 / 0.1 / 0.1 / 0.1 = 25% 每个 kind。
	# 跑 1000 次：NONE 占比应最大（默认 53% 概率根本不 arm），有 trap 的那些里 GRENADE/FLASH/TRIPWIRE 各占约 1/3。
	for i in 6:
		var d := _make_door(Vector3(40 + i * 2.0, 0, 0))
		await get_tree().physics_frame
		var kinds := {}
		for n in 1000:
			var k := d.arm_trap_random({
				Door.Trap.HANDLE_GRENADE: 0.25,
				Door.Trap.HANDLE_FLASH: 0.25,
				Door.Trap.TRIPWIRE: 0.25,
			})
			kinds[k] = int(kinds.get(k, 0)) + 1
			# clear_trap 而非 disarm_trap：disarm 会设 trap_disarmed=true 传染下次抽签，
			# clear 是程序路径的「重置」，不传染。
			if d.trap_armed:
				d.clear_trap()
		# weights 没传 Trap.NONE，所以抽 1000 次应全部命中三种之一 —— NONE=0 是正确的。
		# 三种 kind 各 ≈ 333（0.25 权重 → 250 期望 + 总和=0.75 归一化 → 333 期望）。
		var none := int(kinds.get(Door.Trap.NONE, 0))
		var grenade := int(kinds.get(Door.Trap.HANDLE_GRENADE, 0))
		var flash := int(kinds.get(Door.Trap.HANDLE_FLASH, 0))
		var trip := int(kinds.get(Door.Trap.TRIPWIRE, 0))
		var ok := none == 0 \
			and grenade > 200 and grenade < 500 \
			and flash > 200 and flash < 500 \
			and trip > 200 and trip < 500
		_check("arm_trap_random 1000 次抽签（weights 不含 NONE）：NONE=0，三种 kind 各 ≈ 333",
			ok, "NONE=%d GRENADE=%d FLASH=%d TRIPWIRE=%d" % [none, grenade, flash, trip])
		d.queue_free()
		await get_tree().physics_frame
	# C2. random_fill 在固定 chance 下做多次跑量验证：期望 trap 数 ≈ doors × chance。
	# 锁门默认被跳过 —— 用一组非锁门做对比。
	var fill_doors: Array = []
	for i in 20:
		var d := _make_door(Vector3(60 + i * 2.0, 0, 0))
		fill_doors.append(d)
	await get_tree().physics_frame
	var fill_total := 0
	var fill_armed := 0
	for trial in 5:
		var n := Door.random_fill(fill_doors, 0.20)
		# 跑完后 clear 所有 armed 的门，让下一次 trial 可以重新随机（disarm 会传染）
		var armed_now := 0
		for dd in fill_doors:
			if (dd as Door).trap_armed:
				(dd as Door).clear_trap()
				armed_now += 1
		fill_total += n
		fill_armed += armed_now
	# 期望：5 次 × 20 扇 × 0.20 = 20 扇 trap，噪声 ±50% 内
	var expected := 5 * 20 * 0.20
	_check("random_fill 5 次 × 20 扇 × 0.20 概率：armed 总数 ≈ 20（±50%）",
		absf(float(fill_armed) - expected) < expected * 0.5,
		"armed=%d 期望 ≈%.1f" % [fill_armed, expected])
	# C3. random_fill 默认跳过锁门 —— 锁门只有 locked_also=true 才参与。
	var locked_door := _make_door(Vector3(120, 0, 0), true)
	var plain_door := _make_door(Vector3(122, 0, 0), false)
	await get_tree().physics_frame
	var arr := [locked_door, plain_door]
	# 跑 50 次，每次都重新 arm：期望锁门从不 armed，普通门按 0.20×50≈10 次 armed
	var armed_locked := 0
	var armed_plain := 0
	for trial in 50:
		Door.random_fill(arr, 0.20)
		if locked_door.trap_armed:
			armed_locked += 1
			locked_door.clear_trap()
		if plain_door.trap_armed:
			armed_plain += 1
			plain_door.clear_trap()
	_check("random_fill 默认跳过锁门", armed_locked == 0,
		"锁门 armed 次数 %d（应为 0）" % armed_locked)
	_check("random_fill 普通门 50×0.20 概率：armed 次数 ≈ 10（±50%）",
		absf(float(armed_plain) - 10.0) < 5.0,
		"普通门 armed %d 次" % armed_plain)
	# C4. random_fill(locked_also=true)：锁门也参与
	for trial in 50:
		Door.random_fill(arr, 0.20, {}, true)
		if locked_door.trap_armed:
			armed_locked += 1
			locked_door.clear_trap()
		if plain_door.trap_armed:
			armed_plain += 1
			plain_door.clear_trap()
	# armed_locked 增量应大于 0（锁门现在参与）
	_check("random_fill(locked_also=true)：锁门也参与随机",
		armed_locked > 0,
		"锁门 armed 总次数 %d" % armed_locked)
	# 清场
	for dd in fill_doors:
		dd.queue_free()
	locked_door.queue_free()
	plain_door.queue_free()
	await get_tree().physics_frame

	_finish()


func _pump(door: Door, frames: int) -> void:
	for n in frames:
		await get_tree().physics_frame


func _finish() -> void:
	print("")
	print("=========================================")
	print("PASS %d   FAIL %d" % [_pass, _fail])
	print("=========================================")
	get_tree().quit(0 if _fail == 0 else 1)
