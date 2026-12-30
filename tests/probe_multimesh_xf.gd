extends SceneTree
## MultiMesh 的三条实测（这台 4.7.2 headless），都是 bounds() 会踩的：
## 1) `set_instance_transform(i, xf)` 写完，`get_instance_transform(i)` **读回来是单位变换**
##    —— 渲染是对的（窗口里实例各就各位），但 CPU 侧读不到，所以量包围盒不能靠它。
##    对策：props_geo.multi() 把传进去的变换同时存进 meta("mm_xforms")，bounds() 用那份。
## 2) `MultiMesh.get_array()` 在 4.7 **不存在**（3.x 的名字），调了是 SCRIPT ERROR 不是返回空。
## 3) 节点**不在树里**时不要调 `MultiMeshInstance3D.get_aabb()`：实测会把探针挂死在那里
##    （整行输出都没有，只能外部超时杀掉）。要量就自己乘实例变换。
##
## 跑法：../engines/godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/probe_multimesh_xf.gd

const G = preload("res://scripts/props/props_geo.gd")


func _initialize() -> void:
	var xs: Array = []
	xs.append(Transform3D(Basis(Vector3(0.2, 0, 0), Vector3(0, 0.3, 0), Vector3(0, 0, 0.4)),
		Vector3(1.5, 0.15, 0.0)))
	xs.append(Transform3D(Basis.IDENTITY, Vector3(-2.25, 0.5, 0.75)))
	var root := Node3D.new()
	var mm: MultiMeshInstance3D = G.multi(G.mesh_box(Vector3(1, 1, 1)), null, xs)
	root.add_child(mm)
	var m: MultiMesh = mm.multimesh
	print("transform_format=", m.transform_format, " TRANSFORM_3D=", MultiMesh.TRANSFORM_3D,
		" count=", m.instance_count)
	var readback_ok := true
	for i in m.instance_count:
		var t := m.get_instance_transform(i)
		var want: Transform3D = xs[i]
		print("   读回[%d] origin=%s | 期望 %s" % [i, t.origin, want.origin])
		if t.origin.distance_to(want.origin) > 0.001:
			readback_ok = false
	print("引擎读回可用 -> ", readback_ok, "（不可用就是这次记的那条坑）")
	var stored: AABB = mm.get_meta("mm_aabb") if mm.has_meta("mm_aabb") else AABB()
	print("multi() 存的 meta(\"mm_aabb\") = ", stored, " -> bounds() 用这份")
	var bb := G.bounds(root)
	print("合并包围盒 ", bb)
	# 两只实例各自算一遍：单位盒 ×diag(0.2,0.3,0.4) 平移到 (1.5,0.15,0)
	#   → min(1.40,0,-0.20) end(1.60,0.30,0.20)；单位盒平移到 (-2.25,0.5,0.75)
	#   → min(-2.75,0,0.25) end(-1.75,1.00,1.25)。并起来就是下面这两个数。
	var want_min := Vector3(-2.75, 0.0, -0.20)
	var want_max := Vector3(1.60, 1.00, 1.25)
	var ok := bb.size.x > 3.0 and (bb.position - want_min).length() < 0.02 \
		and (bb.end - want_max).length() < 0.02
	print("%s 实例各就各位地进了包围盒（宽 %.2f 要 >3.0）" % ["OK  " if ok else "[FAIL]", bb.size.x])
	quit(0 if ok else 1)
