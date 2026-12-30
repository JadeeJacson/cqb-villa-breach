extends SceneTree
## 双膝跪姿的腿部几何求解（一次性工具，结果贴回 humanoid_rig.gd 的 POSE_KNEEL）。
##
## ## 为什么要它
## 玩家说现在那个下蹲「既不像蹲下也不像跪下」。根因是几何：髋一降、腿的角度不跟着改，
## 大腿小腿还垂着，人就只是矮了一截。真正的跪地有硬约束，而且**互相冲突**：
##   1. 胫骨盒（0.16×0.34×0.19）要平躺在地上 → 膝盖得离地约 0.095m，不然它会插进地板
##   2. 脚掌盒（0.19×0.11×0.28）要平贴在地上 → 脚踝离地 0.06+0.055 = 0.115m
##   3. 脚踝大致在髋正下方 → 膝盖得在髋前方 0.3m 左右
## 这三条一起解才是跪。闭式初值实测把整条腿扎进地下 9.3cm，所以改成数值搜索。
##
## 代价函数直接量世界坐标（用真实 MeshInstance3D 的包围盒，不靠解析式），
## 这一点很要紧：关节角 → 盒子的世界位置之间隔着 Euler 顺序、盒偏移、
## 以及「小腿转到 -106° 时方盒的厚度方向也跟着转」这些事，手算极易漏。
##
## 用法：Godot_console.exe --headless --path . --script res://tests/solve_kneel.gd

const CLEAR := 0.02        ## 贴地时留的缝，避免和地板 z-fighting
const SHIN_REST := 0.095   ## 胫骨平躺时膝盖离地
const FOOT_REST := 0.115   ## 脚掌平贴时脚踝离地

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
	var best := [0.30, 55.0, -160.0, 60.0]
	var cur := _cost(best)
	var step := 8.0
	print("=== 坐标下降搜索（起始代价 %.6f）===" % cur)
	var step0 := step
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

	var hip_y: float = best[0]
	var thigh: float = best[1]
	var shin: float = best[2]
	var foot_x: float = best[3]
	_apply(hip_y, thigh, shin, foot_x)
	print("\n=== 结果（贴回 humanoid_rig.gd）===")
	print("  POSE_HIPS_Y[\"kneel\"] = %.3f" % hip_y)
	print("  \"Thigh_L\": [%.1f, 0.0, -4.0], \"Shin_L\": [%.1f, 0.0, 0.0], \"Foot_L\": [%.1f, 0.0, 0.0],"
		% [thigh, shin, foot_x])
	print("  \"Thigh_R\": [%.1f, 0.0,  4.0], \"Shin_R\": [%.1f, 0.0, 0.0], \"Foot_R\": [%.1f, 0.0, 0.0],"
		% [thigh, shin, foot_x])
	for side in ["_L", "_R"]:
		print("  %s 膝盖 y=%.3f (z=%.3f)  脚踝 y=%.3f (z=%.3f)  胫骨最低 %.3f  脚掌最低 %.3f"
			% [side, _rig.point_of("Shin" + side).y, _rig.point_of("Shin" + side).z,
				_rig.point_of("Foot" + side).y, _rig.point_of("Foot" + side).z,
				_subtree_bottom(_rig.joint("Shin" + side)),
				_subtree_bottom(_rig.joint("Foot" + side))])
	print("  整条腿最低点 %.3f（要 ≥ %.2f，不能插进地板）"
		% [minf(_subtree_bottom(_rig.joint("Shin_L")),
			_subtree_bottom(_rig.joint("Foot_L"))), CLEAR])
	print("  头高 %.3f" % _rig.point_of("Head").y)
	quit(0)


## 代价：越小越像「双膝跪地」
func _cost(p: Array) -> float:
	_apply(float(p[0]), float(p[1]), float(p[2]), float(p[3]))
	var shin_bot := _subtree_bottom(_rig.joint("Shin_L"))
	var foot_bot := _subtree_bottom(_rig.joint("Foot_L"))
	var ankle := _rig.point_of("Foot_L")
	var knee := _rig.point_of("Shin_L")
	var c := 0.0
	c += pow(shin_bot - CLEAR, 2.0) * 4.0        # 胫骨不能插地也不能悬空
	c += pow(foot_bot - CLEAR, 2.0) * 4.0        # 脚掌同上
	c += pow(ankle.y - FOOT_REST, 2.0) * 1.0
	c += pow(knee.y - SHIN_REST, 2.0) * 1.0
	c += pow(ankle.z, 2.0) * 0.6                   # 脚踝在髋正下方 → 重心不前倾
	c += pow(maxf(0.0, knee.z + 0.16), 2.0) * 2.0    # 膝盖别太贴髋（太贴就成了深蹲）
	c += pow(maxf(0.0, -0.44 - knee.z), 2.0) * 2.0   # 膝盖也别伸得太前（会坐不住）
	return c


func _apply(hip_y: float, thigh: float, shin: float, foot_x: float) -> void:
	_rig.set_pose({
		"Thigh_L": [thigh, 0.0, -4.0], "Shin_L": [shin, 0.0, 0.0],
		"Thigh_R": [thigh, 0.0, 4.0], "Shin_R": [shin, 0.0, 0.0],
		"Foot_L": [foot_x, 0.0, 0.0], "Foot_R": [foot_x, 0.0, 0.0],
		"Chest": [-4.0, 0.0, 0.0], "Head": [-6.0, 0.0, 0.0],
	})
	# 姿势必须先走到位再量，否则量到的是插值中途
	for i in 120:
		_rig.update(1.0 / 60.0, 0.0)
	_rig.joint("Hips").position.y = hip_y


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


func _mat() -> StandardMaterial3D:
	return StandardMaterial3D.new()