class_name ExplosionDamage
extends RefCounted
## 唯一爆炸伤害结算（2026-11-03 P4-1 收敛）：Throwable 破片与门陷阱共用此
## 一条路径，不许再有第二套（charge.gd 立的纪律此前被 door 陷阱破例：
## 定额伤害、无衰减、无遮挡采样、且不伤人质/搭档，现已并入本服务）。
##
## 阵营规则（成文）：爆炸不分投掷者阵营——半径内人人吃自己类别的曲线：
##   敌人 / 人质 → 主曲线（dmg_peak → dmg_floor，半径 lethal_radius）
##   玩家 / 搭档 → 玩家曲线（player_peak → player_floor，半径 player_radius）
## 遮挡一律走 EffectCover 三点姿态采样（按各角色实际姿态取脚/腰/头）。
## 敌人另有压制带：lethal_radius 之外、suppress_radius 之内只压制不掉血。
## 返回吃到伤害的敌人数量（成就「一锅端」按 ≥2 计数，口径与原实现一致）。

const EffectCover = preload("res://scripts/tactics/effect_occlusion.gd")


static func apply(from: Node3D, pos: Vector3, spec: Dictionary, instigator: Node3D) -> int:
	var tree := from.get_tree()
	var space := from.get_world_3d().direct_space_state
	var peak := float(spec.get("dmg_peak", 0.0))
	var floor_d := float(spec.get("dmg_floor", 0.0))
	var lethal := float(spec.get("lethal_radius", 0.0))
	var supp_r := float(spec.get("suppress_radius", 0.0))
	var supp_amt := float(spec.get("suppress_amount", 0.0))
	var p_peak := float(spec.get("player_peak", peak))
	var p_floor := float(spec.get("player_floor", floor_d))
	var p_radius := float(spec.get("player_radius", lethal))
	var attacker: Node3D = instigator if instigator != null and is_instance_valid(instigator) else null
	var damaged_enemies := 0
	# 敌人：主曲线 + 压制带
	for e in tree.get_nodes_in_group("enemies"):
		var enemy := e as Enemy
		if enemy == null or enemy.state == enemy.State.DEAD:
			continue
		var d := enemy.global_position.distance_to(pos)
		if d >= supp_r and d >= lethal:
			continue
		var exposure := _exposure(space, pos, enemy)
		if exposure <= 0.0:
			continue
		if d < lethal:
			enemy.take_damage((peak * (1.0 - d / lethal) + floor_d) * exposure,
				false, pos, attacker, "grenade")
			damaged_enemies += 1
		elif supp_amt > 0.0:
			# Solid cover blocks fragments and near-miss suppression, not the sound event.
			enemy.add_suppression(supp_amt * exposure, pos)
	# 人质：主曲线（其 take_damage 自带「仅被绑状态可伤」的门，与子弹口径一致）
	for h in tree.get_nodes_in_group("hostages"):
		var hostage := h as Hostage
		if hostage == null:
			continue
		var d := hostage.global_position.distance_to(pos)
		if d >= lethal:
			continue
		var exposure := _exposure(space, pos, hostage)
		if exposure > 0.0:
			hostage.take_damage((peak * (1.0 - d / lethal) + floor_d) * exposure,
				false, pos, attacker, "grenade")
	# 玩家：玩家曲线
	var p := tree.get_first_node_in_group("player") as Player
	if p != null and not p.is_dead and not p.is_in_group("tdm_combatants"):
		var d := p.global_position.distance_to(pos)
		if d < p_radius:
			var exposure := _exposure(space, pos, p)
			if exposure > 0.0:
				p.take_damage((p_peak * (1.0 - d / p_radius) + p_floor) * exposure, false, pos, attacker, "grenade")
	# 搭档：玩家曲线（其 damage 自带死亡/倒地门）
	for b in tree.get_nodes_in_group("buddies"):
		var buddy := b as Buddy
		if buddy == null or buddy.is_dead:
			continue
		var d := buddy.global_position.distance_to(pos)
		if d < p_radius:
			var exposure := _exposure(space, pos, buddy)
			if exposure > 0.0:
				buddy.take_damage((p_peak * (1.0 - d / p_radius) + p_floor) * exposure, false, pos, attacker, "grenade")
	# TDM 交战者（独立对战）：走**主曲线**（2026-12-08 制作人第 2 条「手榴弹似乎没有伤害」）。
	# 原来这里用玩家曲线（42 峰值 / 4 底 / 5m 半径）：3 米外只掉 20 点血，再叠上呼吸回血
	# 等于没炸。主曲线是 95 峰值 / 12 底 / 6.5m —— 与主线敌人吃的完全是同一条。
	# 结算仍走各自对局的 damage_actor：友军免疫 / 坚韧特长 / 出生保护 / 击杀账全在对局规则里。
	# 爆破用的 spec 两条曲线逐字相同（180/20/8m），所以这一改不动炸弹口径。
	# 主游戏不存在 tdm_combatants 组，此段零漂移。
	for c in tree.get_nodes_in_group("tdm_combatants"):
		var combatant := c as Node3D
		if combatant == null or combatant.is_dead:
			continue
		var d := combatant.global_position.distance_to(pos)
		if d >= lethal:
			continue
		var exposure := _exposure(space, pos, combatant)
		if exposure <= 0.0:
			continue
		combatant.receive_weapon_hit((peak * (1.0 - d / lethal) + floor_d) * exposure,
			false, pos, attacker, "grenade", {"position": pos, "direction": (combatant.global_position - pos).normalized(),
				"bomb_credit": bool(spec.get("bomb_credit", false)),
				"credit_slot": int(spec.get("credit_slot", -1))})
	return damaged_enemies


static func _exposure(space: PhysicsDirectSpaceState3D, source: Vector3, actor: Node3D) -> float:
	# Sample the ACTUAL current pose. A fixed standing-head ray would damage a
	# crouching/low-peeking player or kneeling suspect through cover above their head.
	# Preserve legacy feet-based radius/falloff and attacker attribution.
	var feet := actor.global_position
	var head: Vector3
	if actor is Player:
		head = (actor as Player).eye_position()
	elif actor is Enemy:
		head = (actor as Enemy)._eye_pos()
	elif actor is Hostage:
		head = feet + Vector3(0, 1.05, 0)   # 被绑跪坐，头高约 1.05m
	else:
		head = feet + Vector3(0, 1.62, 0)   # 搭档等站立角色
	var result := EffectCover.sample(space, source,
		PackedVector3Array([feet.lerp(head, 0.15), feet.lerp(head, 0.6), head]))
	if not result.ok:
		push_error("Invalid grenade cover query: %s" % str(result.error))
		return 0.0
	return float(result.exposure)
