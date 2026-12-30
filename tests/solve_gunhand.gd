extends SceneTree
## 枪改挂右手：算出它在 Hand_R 局部空间里的变换（一次性求解工具，结果贴回 humanoid_rig.gd）。
##
## ## 为什么要这个常量
## 原来枪挂在 Chest 上，手是姿势算出来的 —— 两者之间**没有任何约束**，于是「手举起来了
## 枪还扶在胸口」这类矛盾迟早会在别的姿势上再犯。改成挂在 Hand_R 上，枪就永远跟着手走。
##
## 挂点不能随手拍：必须保证**在 relaxed/aim 这两个持枪姿势下枪的世界位置和原来一模一样**，
## 否则瞄准、枪口朝向、已验证过的俯仰补偿全都要重算。做法是利用刚性变换的比例关系：
##
##     gun_local = Hand_R.global⁻¹ · (Chest.global · translate(WEAPON_MOUNT))
##
## 整体根变换（角色的 rotation.y、倒地时根节点转躺）在等式两边同时出现、会自动约掉，
## 所以 gun_local 是关节树的常量，与角色朝向无关。
##
## 用法：Godot_console.exe --headless --path . --script res://tests/solve_gunhand.gd

const MOUNTS := [
    ["现状 0.12/0.12/-0.30", Vector3(0.12, 0.12, -0.30)],
    ["新挂点 0.05/-0.06/-0.28", HumanoidRig.WEAPON_MOUNT],
]


func _initialize() -> void:
	var rig := HumanoidRig.new()
	root.add_child(rig)
	rig.build({
		"cloth": _mat(), "skin": _mat(), "vest": _mat(),
		"helmet": _mat(), "boots": _mat(),
	})
	await process_frame

	for m in MOUNTS:
		var mount: Vector3 = m[1]
		for pose in ["relaxed", "aim"]:
			rig.set_pose_named(pose)
			_settle(rig, 1.0)
			var chest: Node3D = rig.joint("Chest")
			var hand: Node3D = rig.joint("Hand_R")
			var target := chest.global_transform * Transform3D(Basis.IDENTITY, mount)
			# 注意：rig 是 root 的直接子节点且自身无旋转，所以 global 与 local 只差一个常量平移。
			# 仍然用 global 走一遍，确保和实际运行时（挂在角色节点下、带 rotation.y）一致。
			var local := hand.global_transform.affine_inverse() * target
			print("\n===== %s / %s =====" % [String(m[0]), pose])
			print("  手 %s" % str(hand.global_position.snapped(Vector3.ONE * 0.001)))
			print("  枪(旧挂法) %s" % str(target.origin.snapped(Vector3.ONE * 0.001)))
			print("  → WEAPON_HAND_LOCAL.origin = Vector3(%.4f, %.4f, %.4f)"
				% [local.origin.x, local.origin.y, local.origin.z])
			var e := local.basis.get_euler()
			print("  → WEAPON_HAND_LOCAL.basis  = Basis(Vector3(%.4f, %.4f, %.4f), ...)"
				% [e.x, e.y, e.z])
			print("     （欧拉角 度: %.2f, %.2f, %.2f）"
				% [rad_to_deg(e.x), rad_to_deg(e.y), rad_to_deg(e.z)])

	# 挂上去之后，枪在各个姿势下的世界位置 —— 重点看 hands_up/kneel_up 是不是真的跟手抬起来了
	print("\n\n===== 用算出来的常量重建一遍，验各姿势 =====")
	var rig2 := HumanoidRig.new()
	root.add_child(rig2)
	rig2.build({
		"cloth": _mat(), "skin": _mat(), "vest": _mat(),
		"helmet": _mat(), "boots": _mat(),
	})
	var gun := Node3D.new()
	gun.name = "WeaponMount"
	# 先按旧挂法摆到 relaxed 的位置，再求局部量（与上面同一套数学）
	gun.set_meta("pending", true)
	rig2.joint("Chest").add_child(gun)
	await process_frame
	rig2.set_pose_named("relaxed")
	_settle(rig2, 1.0)
	gun.position = HumanoidRig.WEAPON_MOUNT
	var hand2: Node3D = rig2.joint("Hand_R")
	var local2 := hand2.global_transform.affine_inverse() \
		* (rig2.joint("Chest").global_transform * Transform3D(Basis.IDENTITY, HumanoidRig.WEAPON_MOUNT))
	# 必须先从 Chest 摘下来：add_child 不会自动改父节点
	gun.get_parent().remove_child(gun)
	hand2.add_child(gun)
	gun.transform = local2
	await process_frame

	for pose in ["relaxed", "aim", "hands_up", "kneel_up", "cuffed"]:
		rig2.set_pose_named(pose)
		_settle(rig2, 1.0)
		print("  %-9s 枪在世界 %s   右手 %s   枪口朝向 %s"
			% [pose,
				str(gun.global_position.snapped(Vector3.ONE * 0.01)),
				str(hand2.global_position.snapped(Vector3.ONE * 0.01)),
				str((-gun.global_transform.basis.z).snapped(Vector3.ONE * 0.01))])
	quit(0)


func _mat() -> StandardMaterial3D:
	return StandardMaterial3D.new()


func _settle(rig: HumanoidRig, seconds: float) -> void:
	for i in int(seconds * 60.0):
		rig.update(1.0 / 60.0, 0.0)