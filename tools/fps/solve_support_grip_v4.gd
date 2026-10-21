extends SceneTree
## 左手护木握持求解（W3c，离线工具，结果写进 assets/fps/ak/hands_v4/{support_grip,grip_shapes}.json）。
## 运行：godot --headless --path . -s res://tools/fps/solve_support_grip_v4.gd   （环境变量见 _param）
## 思路（替换掉 V3 遗留、在 V4 新手型上变成“从左侧翻到枪顶”的爪形握法）：
##   1. 手腕朝向：掌心从护木左下方托住（掌法线绕枪管轴转 THETA），四指沿护木底面斜向前（PHI）横过去；
##   2. 位置：沿掌法线把手掌推近护木，直到掌面（蒙皮后的手套顶点）离护木表面只剩 PAD；
##   3. 四指：MCP/PIP/DIP 同步弯曲，哪一节先碰到护木就锁住它和它近端的关节，远端继续弯（抓握闭合）；
##   4. 拇指：在护木左侧面上搜索掌指关节的摆向，指尖朝前略上，远端两节贴面闭合；
##   5. 输出：腕部在枪本地坐标的位姿 + 每根手指骨相对参考姿态的旋转增量（grip_L）。
## 护木用解析体近似（截面是椭圆，取自 WoodLowerHandguard/WoodUpperHandguard 网格切片）。
const IK := preload("res://scripts/characters/ak_integration/ak_contact_ik.gd")
const PAD := 0.0015
const MAX := {"1": 80.0, "2": 95.0, "3": 70.0}
var view
var sk: Skeleton3D
var skin: Skin
var verts: PackedVector3Array
var vb: PackedInt32Array
var vw: PackedFloat32Array
var per := 4
var bind_bone: Array[int] = []
var dom: Dictionary = {}          # skeleton bone -> Array[int] 顶点（主权重骨骼）
var wrist_i := -1
var T := Transform3D.IDENTITY     # 腕部局部 -> 枪本地

func _param(k: String, d: float) -> float:
	return float(OS.get_environment(k)) if OS.has_environment(k) else d

func _init() -> void:
	view = load("res://scripts/fps/ak/fps_ak_v4_view.gd").new()
	view.automatic = false
	root.add_child(view)
	_run.call_deferred()

# ---------------- 几何 ----------------
static func _sd_ellipse(p: Vector2, r: Vector2) -> float:
	var k0 := (p / r).length()
	var k1 := (p / (r * r)).length()
	return k0 * (k0 - 1.0) / maxf(k1, 1e-9)

static func _extrude(d2: float, z: float, z0: float, z1: float) -> float:
	var w := Vector2(d2, absf(z - (z0 + z1) * 0.5) - (z1 - z0) * 0.5)
	return minf(maxf(w.x, w.y), 0.0) + Vector2(maxf(w.x, 0.0), maxf(w.y, 0.0)).length()

static func sdf(p: Vector3) -> float:
	var lo := _extrude(_sd_ellipse(Vector2(p.x, p.y - 0.038), Vector2(0.028, 0.023)), p.z, -0.290, -0.170)
	var up := _extrude(_sd_ellipse(Vector2(p.x, p.y - 0.084), Vector2(0.021, 0.016)), p.z, -0.274, -0.184)
	var rc := _extrude(_sd_ellipse(Vector2(p.x, p.y - 0.040), Vector2(0.024, 0.036)), p.z, -0.176, 0.070)
	var gas := _extrude(_sd_ellipse(Vector2(p.x, p.y - 0.072), Vector2(0.013, 0.026)), p.z, -0.351, -0.290)
	var brl := _extrude(_sd_ellipse(Vector2(p.x, p.y - 0.054), Vector2(0.009, 0.009)), p.z, -0.500, -0.290)
	return minf(minf(minf(lo, up), minf(rc, gas)), brl)

# ---------------- 蒙皮 ----------------
func _setup_mesh() -> void:
	var g: MeshInstance3D = view.arms.find_child("FPS_Gloves", true, false)
	skin = g.skin
	var a := (g.mesh as ArrayMesh).surface_get_arrays(0)
	verts = a[Mesh.ARRAY_VERTEX]; vb = a[Mesh.ARRAY_BONES]; vw = a[Mesh.ARRAY_WEIGHTS]
	per = vb.size() / verts.size()
	for q in skin.get_bind_count():
		var b := skin.get_bind_bone(q)
		if b < 0: b = sk.find_bone(skin.get_bind_name(q))
		bind_bone.append(b)
	for i in verts.size():
		var best := -1; var bw := -1.0
		for k in per:
			if vw[i * per + k] > bw: bw = vw[i * per + k]; best = bind_bone[vb[i * per + k]]
		var nm := sk.get_bone_name(best)
		if not nm.ends_with(".L"): continue
		if not (nm.begins_with("finger") or nm.begins_with("metacarpal") or nm.begins_with("wrist")): continue
		if not dom.has(best): dom[best] = []
		dom[best].append(i)

## 指定骨骼（主权重）顶点在枪本地坐标下的位置
func _pts(bones: Array) -> PackedVector3Array:
	sk.force_update_all_bone_transforms()
	var winv := sk.get_bone_global_pose(wrist_i).affine_inverse()
	var mats := []
	for q in bind_bone.size():
		mats.append(T * winv * sk.get_bone_global_pose(bind_bone[q]) * skin.get_bind_pose(q))
	var out := PackedVector3Array()
	for b in bones:
		for i in dom.get(b, []):
			var p := Vector3.ZERO
			for k in per:
				var w := vw[i * per + k]
				if w > 0.0: p += w * ((mats[vb[i * per + k]] as Transform3D) * verts[i])
			out.append(p)
	return out

func _min_sdf(bones: Array) -> float:
	var m := 1e9
	for p in _pts(bones): m = minf(m, sdf(p))
	return m

func _head(nm: String) -> Vector3:   # 枪本地
	var i := sk.find_bone(nm)
	return T * (sk.get_bone_global_pose(wrist_i).affine_inverse() * sk.get_bone_global_pose(i).origin)

func _wl(nm: String) -> Vector3:     # 腕部局部
	return sk.get_bone_global_pose(wrist_i).affine_inverse() * sk.get_bone_global_pose(sk.find_bone(nm)).origin

## 枪本地方向 -> 骨骼父空间方向（铰链轴随父骨转动）
func _axis_parent_local(bone: int, axis_gun: Vector3) -> Vector3:
	var p := sk.get_bone_parent(bone)
	var wl := T.basis.inverse() * axis_gun
	var sk_axis := sk.get_bone_global_pose(wrist_i).basis * wl
	return (sk.get_bone_global_pose(p).basis.inverse() * sk_axis).normalized()

# ---------------- 求解 ----------------
func _run() -> void:
	await process_frame
	sk = view.skeleton
	wrist_i = sk.find_bone("wrist.L")
	view.sample(0.0)
	_setup_mesh()
	var theta := deg_to_rad(_param("THETA", 35.0))
	var phi := deg_to_rad(_param("PHI", 25.0))
	var zc := _param("ZC", -0.232)
	var slide := _param("SLIDE", 0.0)
	var fingers := ["2", "3", "4", "5"]
	# 参考姿态（掌骨用参考，手指全部回到 rest = 平手）
	var ref: Dictionary = view.support_reference_pose
	for i in ref: sk.set_bone_pose_rotation(i, ref[i])
	for i in sk.get_bone_count():
		var nm := sk.get_bone_name(i)
		if nm.begins_with("finger") and nm.ends_with(".L"):
			sk.set_bone_pose_rotation(i, sk.get_bone_rest(i).basis.get_rotation_quaternion())
	sk.force_update_all_bone_transforms()
	# 手的局部坐标系（腕部局部）
	var f_wl := _wl("finger3-1.L").normalized()
	var a_wl := (_wl("finger2-1.L") - _wl("finger5-1.L"))
	a_wl = (a_wl - f_wl * a_wl.dot(f_wl)).normalized()
	var n_wl := a_wl.cross(f_wl).normalized()
	# 掌心朝向：参考姿态里中指是往掌心那侧弯的
	var tip_ref := (sk.get_bone_global_pose(wrist_i).affine_inverse() * (sk.get_bone_global_pose(sk.find_bone("finger3-3.L")) * Transform3D(Basis(), Vector3.ZERO)).origin)
	var palm_c := (_wl("finger2-1.L") + _wl("finger5-1.L")) * 0.5 * 0.55   # 掌心：腕—指根连线 55% 处
	if (_wl("finger2-1.L") - _wl("finger5-1.L")).length() < 0.001: push_error("bad hand frame")
	var src := Basis(f_wl, n_wl, f_wl.cross(n_wl))
	# 目标坐标系（枪本地）
	var n_w := Vector3(sin(theta), cos(theta), 0.0)
	var e := Vector3(cos(theta), -sin(theta), 0.0)
	var f_w := (e * cos(phi) + Vector3(0, 0, -1) * sin(phi)).normalized()
	var flip := _param("FLIP", 0.0) > 0.5
	if flip: n_wl = -n_wl; src = Basis(f_wl, n_wl, f_wl.cross(n_wl))
	var dst := Basis(f_w, n_w, f_w.cross(n_w))
	var B := (dst * src.inverse()).orthonormalized()
	# 掌面贴近：从远处沿 -n_w 逼近
	var palm_bones := []
	for b in dom:
		var nm := sk.get_bone_name(b)
		if nm.begins_with("metacarpal") or nm.begins_with("wrist"): palm_bones.append(b)
	var center := Vector3(0, 0.038, zc) + e * slide
	var lo := 0.0; var hi := 0.12
	for it in 30:
		var mid := (lo + hi) * 0.5
		T = Transform3D(B, center - n_w * mid - B * palm_c)
		if _min_sdf(palm_bones) < PAD: lo = mid
		else: hi = mid
	T = Transform3D(B, center - n_w * hi - B * palm_c)
	var report := {"palm_gap": _min_sdf(palm_bones), "standoff": hi}
	# 并指：rest 姿态五指张得很开，握护木时四指要并拢（各指 MCP 绕掌法线转向中指方向，保留 SPREAD 比例）
	var spread := _param("SPREAD", 0.25)
	var mid_dir := (_head("finger3-2.L") - _head("finger3-1.L")).normalized()
	for fk in ["2", "4", "5"]:
		var b := sk.find_bone("finger%s-1.L" % fk)
		var s := (_head("finger%s-2.L" % fk) - _head("finger%s-1.L" % fk)).normalized()
		var sp := (s - n_w * s.dot(n_w)).normalized()
		var mp := (mid_dir - n_w * mid_dir.dot(n_w)).normalized()
		var ang0 := sp.signed_angle_to(mp, n_w) * (1.0 - spread)
		sk.set_bone_pose_rotation(b, (Quaternion(_axis_parent_local(b, n_w), ang0) * sk.get_bone_pose_rotation(b)).normalized())
	sk.force_update_all_bone_transforms()
	# 四指闭合
	for fk in fingers:
		var chain := []
		for j in 3: chain.append(sk.find_bone("finger%s-%d.L" % [fk, j + 1]))
		var axes := []
		var rest_q := []
		for j in 3:
			var b: int = chain[j]
			var s := (_head("finger%s-%d.L" % [fk, j + 2]) - _head("finger%s-%d.L" % [fk, j + 1])) if j < 2 else (_head("finger%s-3.L" % fk) - _head("finger%s-2.L" % fk))
			var ax_gun := s.normalized().cross(n_w).normalized()
			axes.append(_axis_parent_local(b, ax_gun))
			rest_q.append(sk.get_bone_pose_rotation(b))
		var ang := [0.0, 0.0, 0.0]
		var lock := [false, false, false]
		var N := 90
		for step in range(1, N + 1):
			var u := float(step) / N
			var prev: Array = ang.duplicate()
			for j in 3:
				if not lock[j]: ang[j] = u * deg_to_rad(MAX[str(j + 1)])
			for j in 3: sk.set_bone_pose_rotation(chain[j], (Quaternion(axes[j], ang[j]) * (rest_q[j] as Quaternion)).normalized())
			var hit := -1
			for j in range(2, -1, -1):
				if lock[j]: continue
				var bl := []
				for k in range(j, 3): bl.append(chain[k])
				if _min_sdf([chain[j]]) < PAD: hit = j; break
			if hit >= 0:
				for j in range(0, hit + 1):
					if not lock[j]: ang[j] = prev[j]; lock[j] = true
				for j in 3: sk.set_bone_pose_rotation(chain[j], (Quaternion(axes[j], ang[j]) * (rest_q[j] as Quaternion)).normalized())
			if lock[0] and lock[1] and lock[2]: break
		report["f" + fk] = [rad_to_deg(ang[0]), rad_to_deg(ang[1]), rad_to_deg(ang[2])]
	# 拇指：搜索 finger1-1 的摆向（两轴），远端两节贴面闭合
	report["thumb"] = _thumb(n_w, f_w)
	# 评估
	var all_b := dom.keys()
	var worst := 1e9
	for p in _pts(all_b): worst = minf(worst, sdf(p))
	report["min_sdf_all"] = worst
	print("REPORT ", JSON.stringify(report))
	if _param("WRITE", 0.0) > 0.5: _write(ref)
	quit()

func _thumb(n_w: Vector3, f_w: Vector3) -> Dictionary:
	var c1 := sk.find_bone("finger1-1.L"); var c2 := sk.find_bone("finger1-2.L"); var c3 := sk.find_bone("finger1-3.L")
	var q1: Quaternion = sk.get_bone_pose_rotation(c1)
	var q2: Quaternion = sk.get_bone_pose_rotation(c2)
	var q3: Quaternion = sk.get_bone_pose_rotation(c3)
	var want := Vector3(-0.05, 0.30, -1.0).normalized()      # 指向：朝前、略上
	# THUMB_UP：在此基础上再往上抬的角度（制作人 2026-10-21 第 4 轮：上抬约 10° 后握住护木）
	want = want.rotated(want.cross(Vector3.UP).normalized(), deg_to_rad(_param("THUMB_UP", 0.0))).normalized()
	var tip_max := _param("TIP_MAX", 0.012)
	var step := _param("THUMB_STEP", 6.0)
	var n_step := int(round(72.0 / step))
	var best := {"score": -1e9}
	var s0 := (_head("finger1-2.L") - _head("finger1-1.L")).normalized()
	var ax_a := s0.cross(Vector3(0, 0, -1)).normalized()
	if ax_a.length() < 0.1: ax_a = s0.cross(Vector3.UP).normalized()
	var ax_b := s0.cross(ax_a).normalized()
	var la := _axis_parent_local(c1, ax_a); var lb := _axis_parent_local(c1, ax_b)
	for ia in range(-n_step, n_step + 1):
		for ib in range(-n_step, n_step + 1):
			var qa := (Quaternion(la, deg_to_rad(ia * step)) * Quaternion(lb, deg_to_rad(ib * step)) * q1).normalized()
			sk.set_bone_pose_rotation(c1, qa); sk.set_bone_pose_rotation(c2, q2); sk.set_bone_pose_rotation(c3, q3)
			var m1 := _min_sdf([c1])
			if m1 < PAD: continue
			var d := (_head("finger1-3.L") - _head("finger1-1.L")).normalized()
			# 远端两节朝护木闭合
			var curl := _close_thumb(c2, c3, q2, q3)
			var tip := _tip()
			var gap := _min_sdf([c1, c2, c3])
			var sc := d.dot(want) * 1.0 - absf(gap - PAD) * 60.0 - maxf(0.0, sdf(tip) - tip_max) * 40.0
			if sc > float(best.score):
				best = {"score": sc, "ia": ia, "ib": ib, "q1": qa, "q2": sk.get_bone_pose_rotation(c2), "q3": sk.get_bone_pose_rotation(c3), "dir_dot": d.dot(want), "gap": gap, "curl": curl, "tip": sdf(tip), "elev": rad_to_deg(asin(clampf(d.y, -1.0, 1.0)))}
	if best.has("q1"):
		sk.set_bone_pose_rotation(c1, best.q1); sk.set_bone_pose_rotation(c2, best.q2); sk.set_bone_pose_rotation(c3, best.q3)
	sk.force_update_all_bone_transforms()
	# THUMB_LIFT：整根拇指绕掌指关节再往上抬 N 度（枪本地 +Y 方向），远端两节重新闭合贴住护木
	var lift := _param("THUMB_LIFT", 0.0)
	if absf(lift) > 0.01 and best.has("q1"):
		var d0 := (_head("finger1-3.L") - _head("finger1-1.L")).normalized()
		# 转轴取拇指所在处护木表面法线：拇指沿侧面往上“扫”，不往枪体里压
		var pm := (_head("finger1-2.L") + _head("finger1-3.L")) * 0.5
		var e := 0.0005
		var nrm := Vector3(sdf(pm + Vector3(e, 0, 0)) - sdf(pm - Vector3(e, 0, 0)), sdf(pm + Vector3(0, e, 0)) - sdf(pm - Vector3(0, e, 0)), sdf(pm + Vector3(0, 0, e)) - sdf(pm - Vector3(0, 0, e))).normalized()
		if nrm.cross(d0).y < 0.0: nrm = -nrm
		best["normal"] = [snappedf(nrm.x, 0.01), snappedf(nrm.y, 0.01), snappedf(nrm.z, 0.01)]
		var la2 := _axis_parent_local(c1, nrm)
		sk.set_bone_pose_rotation(c1, (Quaternion(la2, deg_to_rad(lift)) * (best.q1 as Quaternion)).normalized())
		sk.set_bone_pose_rotation(c2, q2); sk.set_bone_pose_rotation(c3, q3)
		var curl2 := _close_thumb(c2, c3, q2, q3)
		if _min_sdf([c2, c3]) < PAD:
			curl2 = _open_thumb(c2, c3, q2, q3)
		sk.force_update_all_bone_transforms()
		var d1 := (_head("finger1-3.L") - _head("finger1-1.L")).normalized()
		best["curl"] = curl2; best["tip"] = sdf(_tip()); best["gap"] = _min_sdf([c1, c2, c3])
		best["elev"] = rad_to_deg(asin(clampf(d1.y, -1.0, 1.0)))
		best["lift_m1"] = _min_sdf([c1]); best["lift_deg"] = rad_to_deg(d0.angle_to(d1))
	return {"ia": best.get("ia"), "ib": best.get("ib"), "dir_dot": best.get("dir_dot"), "gap": best.get("gap"), "curl": best.get("curl"), "tip": best.get("tip"), "elev": best.get("elev"), "lift_m1": best.get("lift_m1"), "lift_deg": best.get("lift_deg"), "normal": best.get("normal")}

func _tip() -> Vector3:
	var pts := _pts([sk.find_bone("finger1-3.L")])
	var h := _head("finger1-3.L"); var far := h; var fd := -1.0
	for p in pts:
		if p.distance_to(h) > fd: fd = p.distance_to(h); far = p
	return far

func _close_thumb(c2: int, c3: int, q2: Quaternion, q3: Quaternion) -> Array:
	var h2 := _head("finger1-2.L"); var h3 := _head("finger1-3.L")
	var s := (h3 - h2).normalized()
	var to_axis := Vector3(0, 0.05, h2.z) - h2
	to_axis = (to_axis - s * to_axis.dot(s)).normalized()
	var ax := s.cross(to_axis).normalized()
	var l2 := _axis_parent_local(c2, ax)
	var l3 := _axis_parent_local(c3, ax)
	var a2 := 0.0; var a3 := 0.0
	var lk2 := false; var lk3 := false
	for step in range(1, 31):
		var u := float(step) / 30.0
		var p2 := a2; var p3 := a3
		if not lk2: a2 = u * deg_to_rad(45.0)
		if not lk3: a3 = u * deg_to_rad(_param("THUMB_C3", 55.0))
		sk.set_bone_pose_rotation(c2, (Quaternion(l2, a2) * q2).normalized())
		sk.set_bone_pose_rotation(c3, (Quaternion(l3, a3) * q3).normalized())
		if not lk3 and _min_sdf([c3]) < PAD: a3 = p3; lk3 = true; lk2 = true; a2 = p2
		elif not lk2 and _min_sdf([c2]) < PAD: a2 = p2; lk2 = true
		sk.set_bone_pose_rotation(c2, (Quaternion(l2, a2) * q2).normalized())
		sk.set_bone_pose_rotation(c3, (Quaternion(l3, a3) * q3).normalized())
		if lk2 and lk3: break
	return [rad_to_deg(a2), rad_to_deg(a3)]

# 上抬后远端两节压进护木：反向张开（远节优先），直到离面 PAD
func _open_thumb(c2: int, c3: int, q2: Quaternion, q3: Quaternion) -> Array:
	var h2 := _head("finger1-2.L"); var h3 := _head("finger1-3.L")
	var sdir := (h3 - h2).normalized()
	var to_axis := Vector3(0, 0.05, h2.z) - h2
	to_axis = (to_axis - sdir * to_axis.dot(sdir)).normalized()
	var ax := sdir.cross(to_axis).normalized()
	var l2 := _axis_parent_local(c2, ax); var l3 := _axis_parent_local(c3, ax)
	var a2 := 0.0; var a3 := 0.0
	for step in range(1, 61):
		if _min_sdf([c2, c3]) >= PAD: break
		if _min_sdf([c3]) < PAD and a3 > deg_to_rad(-25.0): a3 -= deg_to_rad(0.5)
		else: a2 -= deg_to_rad(0.5)
		sk.set_bone_pose_rotation(c2, (Quaternion(l2, a2) * q2).normalized())
		sk.set_bone_pose_rotation(c3, (Quaternion(l3, a3) * q3).normalized())
	return [rad_to_deg(a2), rad_to_deg(a3)]

func _write(ref: Dictionary) -> void:
	var q := T.basis.get_rotation_quaternion()
	var sg := {"format": "cqb-support-grip-v1",
		"wrist_weapon_origin_m": [T.origin.x, T.origin.y, T.origin.z],
		"wrist_weapon_quaternion_xyzw": [q.x, q.y, q.z, q.w],
		"status": "v4 solved (tools/fps/solve_support_grip_v4.gd): palm under-left of the lower handguard, fingers wrap to the right side, thumb along the left side",
		"solver": {"THETA": _param("THETA", 35.0), "PHI": _param("PHI", 25.0), "ZC": _param("ZC", -0.232), "SLIDE": _param("SLIDE", 0.0), "FLIP": _param("FLIP", 0.0), "THUMB_UP": _param("THUMB_UP", 0.0), "TIP_MAX": _param("TIP_MAX", 0.012), "THUMB_STEP": _param("THUMB_STEP", 6.0), "THUMB_LIFT": _param("THUMB_LIFT", 0.0), "THUMB_C3": _param("THUMB_C3", 55.0), "PAD": PAD}}
	var f := FileAccess.open("res://assets/fps/ak/hands_v4/support_grip.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(sg, " ") + "\n"); f.close()
	var shapes = JSON.parse_string(FileAccess.get_file_as_string("res://assets/fps/ak/hands_v4/grip_shapes.json"))
	var gl := {}
	for i in sk.get_bone_count():
		var nm := sk.get_bone_name(i)
		if not (nm.begins_with("finger") and nm.ends_with(".L")): continue
		var base: Quaternion = ref.get(i, sk.get_bone_rest(i).basis.get_rotation_quaternion())
		var d := (base.inverse() * sk.get_bone_pose_rotation(i)).normalized()
		gl[nm] = [snappedf(d.x, 1e-7), snappedf(d.y, 1e-7), snappedf(d.z, 1e-7), snappedf(d.w, 1e-7)]
	shapes["shapes"]["grip_L"] = gl
	shapes["authoring"]["support_L"] = "solved by tools/fps/solve_support_grip_v4.gd against an analytic handguard (elliptic sections); see support_grip.json solver params"
	var f2 := FileAccess.open("res://assets/fps/ak/hands_v4/grip_shapes.json", FileAccess.WRITE)
	f2.store_string(JSON.stringify(shapes, " ") + "\n"); f2.close()
	print("WROTE")
