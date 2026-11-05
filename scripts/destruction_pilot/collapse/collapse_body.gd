class_name CollapseBody
extends RigidBody3D

## 涌现倒塌 · 复合体刚体（阶段三 CompositeBody 的后继，本轮新
## 文件，旧类与旧场景保持原样）。一个 CollapseBody 承载一组
## 碎片的视觉网格：level 0 = 连通体分离出的块体、level 1 =
## 冲击裂分出的子块体；level 2 单片碎片由普通 RigidBody3D 承担。
##
## 本类只负责计量「合格冲击」并回调场景：_integrate_forces 里
## 取与地面层静态体（绝对法向速度）或已落地大质量刚体（相对
## 法向速度）的接触点速度峰值，同时报告对方是谁。速度取自
## 双方物理状态（v + ω×r），不是接触冲量；但阶段三/四的教训
## 仍然成立：该读数只作「时刻确认 + 再击触发」的门控，破碎的
## 定档强度一律由 damage_gradient 的运动学预判给出。
## 是否破碎、何时破碎由场景按 failure_rules 决定，本类不判定。

var level := 0
var group_id := ""
var frame_origin_rest := Vector3.ZERO
var frag_ids: Array = []
var scene_ref: Node = null
var spawn_tick := 0
var grace_ticks := 0
var cooldown_until := 0
var landed := false

## 弹出护栏（第十五轮，参数 ejection_guard 段、body_manager 在
## 生成时注入）：大质量夹挤下求解器穿透恢复可在一个物理步内
## 把块体位置修正数米（第十三轮取证：b8 landed_main 单步残差
## 7–12m、斜飞 28m 落到街区外）——那不是速度积分而是位置级
## 弹出。本护栏在 _integrate_forces（步前回调）以本它上一步
## 末状态预测本步原点（prev_origin + prev_vel·step），残差超
## max_residual_m 时把原点钳回预测+上限方向、线速度钳到
## clamp_speed_mps。自由落体与分离继承速度的位移恒与预测一
## 致（残差 ≈ 冲量 Δv·step，量级 <0.4m），不受影响；只截求
## 解器单步位置修正的非物理部分。计数由 body_manager 汇入
## perf_stats（eject_guard_events / eject_guard_max_m）。
var eject_guard_enabled := false
var eject_max_residual_m := 0.8
var eject_clamp_speed_mps := 30.0
var eject_events := 0
var eject_max_m := 0.0
var _g_prev_origin := Vector3.ZERO
var _g_prev_vel := Vector3.ZERO
var _g_init := false

## 管理层直接搬运本体后调用（地面安全网上提等）：以搬运后
## 的当前状态重设预测基准——管理搬运不许被误判为求解器弹
## 出，同时不留盲步（首版作废基准 = 下一步不设防，实测正
## 好放行被夹挤体的单步垂直弹跳 5–7.5m）。搬运发生在步间，
## 此时的 transform/velocity 即下一步预测的正确起点。
func guard_resync() -> void:
	_g_prev_origin = global_transform.origin
	_g_prev_vel = linear_velocity
	_g_init = true

func _eject_guard(state: PhysicsDirectBodyState3D) -> void:
	if not eject_guard_enabled:
		return
	if state.sleeping:
		_g_init = false
		return
	var org := state.transform.origin
	if _g_init:
		var predicted := _g_prev_origin + _g_prev_vel * state.step
		var resid := org - predicted
		var rl := resid.length()
		if rl > eject_max_residual_m:
			var t := state.transform
			t.origin = predicted + resid * (eject_max_residual_m / rl)
			state.transform = t
			org = t.origin
			if state.linear_velocity.length() > eject_clamp_speed_mps:
				state.linear_velocity = state.linear_velocity \
					.normalized() * eject_clamp_speed_mps
			eject_events += 1
			eject_max_m = maxf(eject_max_m, rl)
	_g_prev_origin = org
	_g_prev_vel = state.linear_velocity
	_g_init = true

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	_eject_guard(state)
	if scene_ref == null:
		return
	var tick := Engine.get_physics_frames()
	if tick < spawn_tick + grace_ticks or tick < cooldown_until:
		return
	var n := state.get_contact_count()
	for i in n:
		var obj := state.get_contact_collider_object(i)
		if obj == null:
			continue
		var lp := state.get_contact_local_position(i)
		var wp: Vector3 = state.transform * lp
		var wn: Vector3 = (state.transform.basis \
			* state.get_contact_local_normal(i)).normalized()
		var vp := state.linear_velocity \
			+ state.angular_velocity.cross(wp - state.transform.origin)
		if obj is StaticBody3D:
			if (obj as StaticBody3D).collision_layer & 1 == 0:
				continue
			var spd := absf(vp.dot(wn))
			if spd > 0.0:
				scene_ref.call("_on_body_impact_ex", self, spd, obj, wp)
		elif obj is RigidBody3D:
			var ob := obj as RigidBody3D
			if not bool(ob.get_meta("landed", false)):
				continue
			if ob.mass < mass * 0.8:
				continue
			var ovp := ob.linear_velocity \
				+ ob.angular_velocity.cross(wp - ob.global_position)
			var rspd := absf((vp - ovp).dot(wn))
			if rspd > 0.0:
				scene_ref.call("_on_body_impact_ex", self, rspd, obj, wp)
