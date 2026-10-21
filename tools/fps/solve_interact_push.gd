extends SceneTree
## 互动“手掌前推”关键帧求解（离线工具）：读握持时左手在视图空间的朝向，
## 求出把掌心转向正前方（-z）、四指朝上（略向内）所需的视图空间欧拉角与腕部位移。
## 运行：godot --headless --path . -s res://tools/fps/solve_interact_push.gd
## 环境变量：PALM="x,y,z"（推到最远时掌心在视图空间的位置）  TILT（四指向内倾，度）
const IK=preload("res://scripts/characters/ak_integration/ak_contact_ik.gd")
func _env(k: String, d: String) -> String:
	return OS.get_environment(k) if OS.has_environment(k) else d
func _v(s: String) -> Vector3:
	var a := s.split(","); return Vector3(float(a[0]), float(a[1]), float(a[2]))
func _init() -> void:
	var root := Node3D.new(); get_root().add_child(root)
	var cam := Camera3D.new(); root.add_child(cam)
	var v = load("res://scripts/fps/ak/fps_ak_v4_view.gd").new()
	v.automatic = false; v.camera = cam
	root.add_child(v)
	await process_frame
	v.sample(0.0)
	var sk: Skeleton3D = v.skeleton
	var inv: Transform3D = v.global_transform.affine_inverse()
	var wr: Vector3 = inv * IK.world(sk, sk.find_bone("wrist.L")).origin
	var m3: Vector3 = inv * IK.world(sk, sk.find_bone("finger3-1.L")).origin
	var i2: Vector3 = inv * IK.world(sk, sk.find_bone("finger2-1.L")).origin
	var p5: Vector3 = inv * IK.world(sk, sk.find_bone("finger5-1.L")).origin
	var sh := Vector3.ZERO
	for i in sk.get_bone_count():
		var bn := sk.get_bone_name(i)
		if bn.ends_with(".L") and (bn.begins_with("upperarm") or bn.begins_with("shoulder") or bn.begins_with("clavicle")):
			print("ARMBONE ", bn, " ", inv * IK.world(sk, i).origin)
			if bn.begins_with("upperarm") and sh == Vector3.ZERO: sh = inv * IK.world(sk, i).origin
	var f := (m3 - wr).normalized()
	var s := (p5 - i2).normalized()
	var n := f.cross(s).normalized()
	if n.y < 0.0: n = -n
	print("WRIST ", wr, " SHOULDER ", sh, " F ", f, " N ", n, " S ", s)
	var tilt := deg_to_rad(float(_env("TILT", "12")))
	var ft := Vector3(sin(tilt), cos(tilt), 0.0)
	var nt := Vector3(0, 0, -1)
	var bc := Basis(f, n, f.cross(n)).orthonormalized()
	var bt := Basis(ft, nt, ft.cross(nt)).orthonormalized()
	var r := bt * bc.inverse()
	var e := r.get_euler()
	print("ANGLE_DEG ", rad_to_deg(r.get_rotation_quaternion().get_angle()))
	print("EULER_DEG ", Vector3(rad_to_deg(e.x), rad_to_deg(e.y), rad_to_deg(e.z)))
	# 掌心中心（相对腕）：沿四指 0.045，沿掌法线 0.015
	var palm_off := ft * 0.045 + nt * 0.015
	for nm in ["PALM", "PALM_PRE"]:
		var palm := _v(_env(nm, "-0.09,-0.07,-0.42" if nm == "PALM" else "-0.10,-0.09,-0.33"))
		var wt := palm - palm_off
		print(nm, " WRIST_T ", wt, " DPOS ", wt - wr, " REACH ", (wt - sh).length())
	quit()
