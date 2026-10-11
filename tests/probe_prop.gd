extends Node3D
## 掉在地上的枪：实测碰撞体对不对、会不会穿模、落定后抖不抖。
##
## 为什么要单独量：`drop_prop` 复制一份网格再套一个 RigidBody3D，
## **碰撞盒尺寸是写死的字面量，而网格尺寸是另一处写死的 —— 两者没有任何关联**。
## 改了一边另一边不会跟着动。实测网格包围盒 (0.05, 0.18, 0.55) 最长边在 Z，
## 而碰撞盒 (0.62, 0.12, 0.07) 最长边在 X —— **差了 90°**：
## 枪躺在地上时，支着它的是一根横过来的扁条，枪管有三分之一悬空，枪托插进地板。
##
## 必须用**场景模式**跑（--headless --path . res://tests/probe_prop.tscn）：
## `--script` 模式不实例化 autoload，effects.gd 会因为找不到 AudioManager 编译失败，
## Effects 退化成空壳，报的还是「Nonexistent function」这种看不出根因的错。
##
## 用法：Godot_console.exe --headless --path . res://tests/probe_prop.tscn

const GUN_LEN := 0.55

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


func _run() -> void:
	# Effects.root() 要有东西可挂：场景根就是它
	Effects.level_root = self
	add_to_group("probe_prop")

	# --- 一块地板 ---
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var fcol := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(12, 0.4, 12)
	fcol.shape = fbox
	floor_body.add_child(fcol)
	floor_body.position = Vector3(0, -0.2, 0)      # 地面上表面在 y=0
	add_child(floor_body)
	await get_tree().physics_frame

	# --- 和 enemy.gd 完全一样的枪 ---
	var rig := HumanoidRig.new()
	add_child(rig)
	rig.build({
		"cloth": _mat(), "skin": _mat(), "vest": _mat(),
		"helmet": _mat(), "boots": _mat(),
	})
	var gun := Node3D.new()
	gun.name = "WeaponMount"
	gun.transform = HumanoidRig.weapon_hand_local()
	rig.joint("Hand_R").add_child(gun)
	gun.add_child(_box(Vector3(0.05, 0.08, GUN_LEN), HumanoidRig.WEAPON_BODY_OFFSET))
	gun.add_child(_box(Vector3(0.04, 0.12, 0.05),
		HumanoidRig.WEAPON_BODY_OFFSET + Vector3(0, -0.08, 0.05)))
	await get_tree().physics_frame

	print("=== 掉落前的几何 ===")
	var src_aabb := _local_aabb(gun)
	print("  枪网格包围盒: 尺寸 %s" % str(src_aabb.size.snapped(Vector3(0.001, 0.001, 0.001))))
	print("  最长边在 %s 轴上" % _longest_axis(src_aabb.size))
	var auto_bounds := Effects._mesh_bounds(gun)
	print("  Effects._mesh_bounds 尺寸 %s（drop_prop 就是用它算碰撞盒的）"
		% str(auto_bounds.size.snapped(Vector3(0.001, 0.001, 0.001))))

	var t0 := Time.get_ticks_usec()
	var prop := Effects.drop_prop(gun)
	var cost := float(Time.get_ticks_usec() - t0) / 1000.0
	_check("drop_prop 返回了一个刚体", prop != null)
	if prop == null:
		_finish()
		return
	print("  drop_prop 本身耗时 %.2f ms（复制子树 + 建碰撞 + 入树）" % cost)
	_check("掉一把枪的即时开销不大", cost < 8.0, "%.2f ms" % cost)

	var col := prop.get_child(0) as CollisionShape3D
	var bs := col.shape as BoxShape3D
	print("  碰撞盒尺寸: %s" % str(bs.size.snapped(Vector3(0.001, 0.001, 0.001))))

	# 掉落之后碰撞盒的姿态会被物理改写，所以几何比对必须在**掉落前**做
	var long_axis := _longest_axis(src_aabb.size)
	var col_long := _longest_axis(bs.size)
	_check("碰撞盒的最长轴和网格一致", long_axis == col_long,
		"网格最长边 %.3f 在 %s，碰撞盒最长边 %.3f 在 %s"
		% [src_aabb.size[_axis_index(long_axis)], long_axis,
			bs.size[_axis_index(col_long)], col_long])
	var covers := bs.size.x >= src_aabb.size.x - 0.001 \
		and bs.size.y >= src_aabb.size.y - 0.001 \
		and bs.size.z >= src_aabb.size.z - 0.001
	_check("碰撞盒三轴都包得住网格", covers,
		"碰撞 %s vs 网格 %s"
		% [str(bs.size.snapped(Vector3(0.01, 0.01, 0.01))),
			str(src_aabb.size.snapped(Vector3(0.01, 0.01, 0.01)))])
	_check("掉下来的位置就在原地（不掉、不瞬移）",
		Vector2(prop.global_position.x, prop.global_position.z).length() < 1.2,
		"生成点 %s" % str(prop.global_position.snapped(Vector3(0.01, 0.01, 0.01))))

	# 网格副本是 src.duplicate() 出来的，**自带 src 自己的局部变换**；
	# 而刚体又取了 src 的 global_transform —— 两者相加等于把枪的挂点算了两遍，
	# 枪就悬在自己碰撞体的前面。
	var vis := prop.get_child(1) as Node3D
	var off := vis.global_position.distance_to(prop.global_position)
	print("  网格副本相对刚体原点偏移 %.3f m（挂点重复计算的话≈%.2f）"
		% [off, HumanoidRig.WEAPON_MOUNT.length()])
	_check("网格副本坐在刚体原点上（挂点没被算两遍）", off < 0.02, "偏移 %.3f m" % off)

	print("  continuous_cd = %s（刻意关的，见 effects.gd 的理由）" % prop.continuous_cd)
	_check("不开连续碰撞检测（开着会让静止的枪卡在倾角上抽搐，还拖慢物理步）",
		not prop.continuous_cd, "continuous_cd=%s" % prop.continuous_cd)
	prop.queue_free()
	await get_tree().physics_frame

	print("")
	print("=== 实测自由落体（连丢 8 把，每次 2.5 秒）===")
	# 初始角速度是随机的，单次采样说明不了问题 —— 上一版就是一次「刚好转开了」、
	# 一次「正好卡在斜角上」来回翻车。全部 8 次都得站得住才算修好。
	for n in 8:
		var prop2 := Effects.drop_prop(gun)
		await get_tree().physics_frame
		var vis2 := prop2.get_child(1) as Node3D
		var lowest := INF
		var top := -INF
		for i in 150:
			await get_tree().physics_frame
			if not is_instance_valid(prop2):
				break
			var b := _world_bottom(vis2)
			lowest = minf(lowest, b)
			top = maxf(top, prop2.global_position.y)
		if not is_instance_valid(prop2):
			continue
		var speed := prop2.linear_velocity.length()
		var spin := prop2.angular_velocity.length()
		print("  第 %d 把：最低点 %.3f  落定 y=%.3f  速度 %.4f  角速度 %.4f  sleeping=%s"
			% [n + 1, lowest, prop2.global_position.y, speed, spin, prop2.sleeping])
		# 真正要看的是**枪身网格**离地多高，不是刚体原点高度：
		# 碰撞盒带 2cm 余量、还会被物理摆成任意角度，只看原点会误判。
		# 注意：**不能**拿「全程最低点」当穿模判据 —— 下落的物体每个物理步都会先钻进
		# 地面、再被求解器推出来，量到的是单步位移（~7cm）而不是穿模。
		# 真正要验的是「有没有掉到地板下面去」（地板厚 0.4，穿过去会低于 -0.4）。
		var vis_bottom := _world_bottom(vis2)
		_check("第 %d 把：一路都没穿过地板" % (n + 1), lowest > -0.25,
			"全程最低 %.3f m（地板厚 0.4，穿过去会掉到 -0.4 以下）" % lowest)
		_check("第 %d 把：确实掉下去了" % (n + 1), top - prop2.global_position.y > 0.2,
			"最高 %.3f → 落定 %.3f" % [top, prop2.global_position.y])
		_check("第 %d 把：枪身贴在地面上（既不悬空也不插进地里）" % (n + 1),
			vis_bottom > -0.03 and vis_bottom < 0.06,
			"落定时网格最低点 %.3f m（允许 -0.03 ~ 0.06）" % vis_bottom)
		_check("第 %d 把：2.5 秒内彻底停住，不抖" % (n + 1),
			speed < 0.02 and spin < 0.05,
			"速度 %.4f / 角速度 %.4f" % [speed, spin])
		_check("第 %d 把：引擎让它睡着了（不再每帧参与模拟）" % (n + 1), prop2.sleeping,
			"sleeping=%s" % prop2.sleeping)
		prop2.queue_free()
		await get_tree().physics_frame

	_finish()


func _finish() -> void:
	print("")
	print("=========================================")
	print("PASS %d   FAIL %d" % [_pass, _fail])
	print("=========================================")
	get_tree().quit(0 if _fail == 0 else 1)


## 一组子树网格在世界空间的最低点
func _world_bottom(node: Node3D) -> float:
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


## 一组子节点网格在**当前节点空间**里的合并包围盒
func _local_aabb(node: Node) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		if nd is MeshInstance3D and (nd as MeshInstance3D).mesh != null:
			var mi := nd as MeshInstance3D
			var box := mi.get_aabb()
			var xf := mi.transform
			var mn := Vector3(INF, INF, INF)
			var mx := Vector3(-INF, -INF, -INF)
			for i in 8:
				var corner := Vector3(
					box.position.x if (i & 1) else box.end.x,
					box.position.y if (i & 2) else box.end.y,
					box.position.z if (i & 4) else box.end.z)
				var w := xf * corner
				mn = mn.min(w)
				mx = mx.max(w)
			var a := AABB(mn, mx - mn)
			out = a if first else out.merge(a)
			first = false
		for ch in nd.get_children():
			stack.append(ch)
	return out


## 当前刚体在世界方向 dir 上的半厚度（判断它躺平后中心该有多高）
func _half_extent(body: RigidBody3D, dir: Vector3) -> float:
	var total := 0.0
	for ch in body.get_children():
		if ch is CollisionShape3D:
			var bs := (ch as CollisionShape3D).shape as BoxShape3D
			if bs == null:
				continue
			var bas := _global_basis(ch as CollisionShape3D)
			var half := bs.size * 0.5
			total += absf(dir.dot(bas.x.normalized())) * half.x \
				+ absf(dir.dot(bas.y.normalized())) * half.y \
				+ absf(dir.dot(bas.z.normalized())) * half.z
	return total


func _global_basis(col: CollisionShape3D) -> Basis:
	var basis := Basis.IDENTITY
	var cur: Node3D = col
	while cur != null:
		basis = cur.transform.basis * basis
		cur = cur.get_parent() as Node3D
	return basis.orthonormalized()


func _longest_axis(s: Vector3) -> String:
	if s.x >= s.y and s.x >= s.z:
		return "X"
	if s.y >= s.z:
		return "Y"
	return "Z"


func _axis_index(axis: String) -> int:
	return {"X": 0, "Y": 1, "Z": 2}.get(axis, 0)


func _box(size: Vector3, pos: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.position = pos
	return m


func _mat() -> StandardMaterial3D:
	return StandardMaterial3D.new()