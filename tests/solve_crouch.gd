extends SceneTree
## 蹲姿（crouch）的腿部几何求解 + 人体竖向轮廓量尺（一次性工具，结果贴回 humanoid_rig.gd）。
##
## ## 为什么要它，而不是直接写三个角度
## 这套骨架的腿是 髋(0.86) → 大腿 0.38 → 小腿 0.34 → 脚掌 0.11 的**串联方盒**，
## 蹲下 = 髋降 + 大腿前抬 + 膝后折 + 脚掌补偿，四个量互相约束。
## `POSE_KNEEL_LEGS` 那条注释写得明白：闭式初值实测把整条腿扎进地下 9.3cm，
## 最后是靠这个文件同款代价函数搜出来的（胫骨最低 0.015 / 脚掌最低 0.016，全部贴地不插地）。
## 蹲姿是同一个问题的另一组约束（**脚掌留在原地不能滑、膝盖必须前伸、重心在支撑面里**），
## 所以再解一次，而不是拍一组"看着像蹲"的数 —— 拍错了的表现是脚在地板里划、或者人悬在半空。
##
## ## 顺便把竖向轮廓量出来
## 掩体分档（站着挡得住 / 必须蹲）本来就该由**人体的世界 y 剖面**决定，不是我按"人大概 1.8m"拍的。
## 这里直接把头/颈/胸/髋各块盒子的世界上下沿打出来，站着与蹲着各一份：
## `STAND_COVER_H` 那条线落在哪，应由这两列数说了算。
##
## 用法：Godot_console.exe --headless --path . --script res://tests/solve_crouch.gd

const CLEAR := 0.02          ## 贴地留的缝，避免和地板 z-fighting
const HIP_STAND := 0.86      ## SKELETON 里 Hips 的站立高度
const TARGET_HIP := 0.44     ## 想蹲到的髋高（降 0.42m）；折不下来时约束项会自己封顶

var _rig: HumanoidRig


func _initialize() -> void:
	_rig = HumanoidRig.new()
	root.add_child(_rig)
	_rig.build({
		"cloth": _mat(), "skin": _mat(), "vest": _mat(),
		"helmet": _mat(), "boots": _mat(),
	})
	await process_frame

	# 初值：[髋高, 大腿角, 小腿局部角, 脚掌关节 X 角]
	var best := [0.50, 50.0, -95.0, 30.0]
	var cur := _cost(best)
	var step := 8.0
	var step0 := step
	print("=== 坐标下降搜索（起始代价 %.6f）===" % cur)
	while step > 0.05:
		var improved := true
		while improved:
			improved = false
			for i in 4:
				for s in [1.0, -1.0]:
					var cand: Array = best.duplicate()
					cand[i] = float(cand[i]) + step * s
					var c := _cost(cand)
					if c < cur - 1e-6:
						cur = c
						best = cand
						improved = true
		step *= 0.5
	print("  收敛代价 %.6f（起始步长 %.1f°）" % [cur, step0])

	print("\n=== 蹲姿解（贴回 humanoid_rig.gd 的 CROUCH_* 常量）===")
	print("  髋高 %.3f（降 %.3fm）｜大腿 %.1f°｜小腿局部 %.1f°｜脚掌 %.1f°"
		% [best[0], HIP_STAND - float(best[0]), best[1], best[2], best[3]])
	_apply(float(best[0]), float(best[1]), float(best[2]), float(best[3]))
	for side in ["_L", "_R"]:
		var knee: Vector3 = _rig.point_of("Shin" + side)
		var ankle: Vector3 = _rig.point_of("Foot" + side)
		print("  %s 膝 y=%.3f z=%.3f｜踝 y=%.3f z=%.3f｜胫骨最低 %.3f｜脚掌最低 %.3f"
			% [side, knee.y, knee.z, ankle.y, ankle.z,
				_subtree_bottom(_rig.joint("Shin" + side)),
				_subtree_bottom(_rig.joint("Foot" + side))])
	print("  整条腿最低点 %.3f（要 ≥ %.2f，不能插进地板）"
		% [minf(_subtree_bottom(_rig.joint("Shin_L")),
			_subtree_bottom(_rig.joint("Foot_L"))), CLEAR])
	_profile("蹲姿")
	_stand()
	_profile("站姿")
	quit(0)


## 代价：越小越像「双脚踩在原地的深蹲」
func _cost(p: Array) -> float:
	_apply(float(p[0]), float(p[1]), float(p[2]), float(p[3]))
	var shin_bot := _subtree_bottom(_rig.joint("Shin_L"))
	var foot_bot := _subtree_bottom(_rig.joint("Foot_L"))
	var ankle := _rig.point_of("Foot_L")
	var knee := _rig.point_of("Shin_L")
	var hip_y := float(p[0])
	var c := 0.0
	# 脚掌要平贴地面（蹲着的支撑面就是两只脚，不能悬空也不能插地）
	c += pow(foot_bot - CLEAR, 2.0) * 6.0
	# 小腿斜着，只罚插地，不罚悬空
	c += pow(maxf(0.0, CLEAR - shin_bot), 2.0) * 6.0
	# 脚踝离地 0.05~0.14（脚掌盒厚 0.11、踝在盒上方一点）
	c += pow(maxf(0.0, ankle.y - 0.14), 2.0) * 4.0
	c += pow(maxf(0.0, 0.05 - ankle.y), 2.0) * 4.0
	# 脚踝留在髋的正下方一带 → 重心在支撑面里，不会像坐矮凳往前栽
	c += pow(maxf(0.0, ankle.z - 0.06), 2.0) * 3.0
	c += pow(maxf(0.0, -0.28 - ankle.z), 2.0) * 3.0
	# 膝盖必须前伸（这是"蹲"区别于"跪"的判据；Godot 里 -Z 是前，所以膝的 z 是负的）
	c += pow(maxf(0.0, knee.z + 0.45), 2.0) * 3.0
	c += pow(maxf(0.0, -0.12 - knee.z), 2.0) * 3.0
	# 髋要真蹲下去，但也不许低到腿折不下来
	c += pow(maxf(0.0, hip_y - TARGET_HIP), 2.0) * 8.0
	c += pow(maxf(0.0, 0.30 - hip_y), 2.0) * 8.0
	return c


func _apply(hip_y: float, thigh: float, shin: float, foot_x: float) -> void:
	_rig.set_pose({
		"Thigh_L": [thigh, 0.0, -4.0], "Shin_L": [shin, 0.0, 0.0],
		"Thigh_R": [thigh, 0.0, 4.0], "Shin_R": [shin, 0.0, 0.0],
		"Foot_L": [foot_x, 0.0, 0.0], "Foot_R": [foot_x, 0.0, 0.0],
		# 蹲着要前倾配平，头反向抬一点才能继续平视（否则前倾 12° 变成"盯着地面"）
		"Chest": [12.0, 0.0, 0.0], "Head": [-8.0, 0.0, 0.0],
	})
	# 姿势必须先走到位再量，否则量到的是插值中途
	for i in 120:
		_rig.update(1.0 / 60.0, 0.0)
	_rig.joint("Hips").position.y = hip_y


func _stand() -> void:
	_rig.set_pose({})
	for i in 120:
		_rig.update(1.0 / 60.0, 0.0)
	_rig.joint("Hips").position.y = HIP_STAND


## 竖向轮廓：哪一段身体露在给定高度以上，决定掩体分档线该画在哪
func _profile(tag: String) -> void:
	print("\n=== %s 的竖向轮廓（世界 y，脚底＝0）===" % tag)
	print("  眼线（头关节 + EYE_LOCAL_Y）%.3f｜头关节 %.3f"
		% [_rig.point_of("Head").y + HumanoidRig.EYE_LOCAL_Y, _rig.point_of("Head").y])
	for b in ["Head", "Neck", "Chest", "Spine", "Hips", "Thigh_L", "Shin_L", "Foot_L"]:
		var j := _rig.joint(b)
		if j == null:
			continue
		var lo := _subtree_bottom(j)
		var hi := _subtree_top(j)
		print("  %-8s 关节 %.3f｜盒子 %.3f ~ %.3f" % [b, j.global_position.y, lo, hi])
	var exposed := _subtree_top(_rig.joint("Head")) - CLEAR
	print("  头顶 %.3f → 一块 %.2fm 高的挡板的**上半段全是空的**，站着等于没躲" % [exposed, 0.75])


func _subtree_bottom(node: Node3D) -> float:
	var lo := INF
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		if nd is MeshInstance3D and (nd as MeshInstance3D).mesh != null:
			var mi := nd as MeshInstance3D
			var box := mi.get_aabb()
			var xf := mi.global_transform
			for i in 8:
				var corner := Vector3(
					box.position.x if (i & 1) else box.end.x,
					box.position.y if (i & 2) else box.end.y,
					box.position.z if (i & 4) else box.end.z)
				lo = minf(lo, (xf * corner).y)
		for ch in nd.get_children():
			stack.append(ch)
	return lo


func _subtree_top(node: Node3D) -> float:
	var hi := -INF
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		if nd is MeshInstance3D and (nd as MeshInstance3D).mesh != null:
			var mi := nd as MeshInstance3D
			var box := mi.get_aabb()
			var xf := mi.global_transform
			for i in 8:
				var corner := Vector3(
					box.position.x if (i & 1) else box.end.x,
					box.position.y if (i & 2) else box.end.y,
					box.position.z if (i & 4) else box.end.z)
				hi = maxf(hi, (xf * corner).y)
		for ch in nd.get_children():
			stack.append(ch)
	return hi


func _mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.2, 0.2, 0.24)
	return m
