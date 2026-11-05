extends Node3D

## R19 CQB 档开洞原型运行器。
## mode=bench：全验收账（开洞形状/持久对账/确定性双跑哈希/锁定
## 免疫/LOS 穿洞/事件帧成本），headless 跑完打印 BREACHBENCH。
## mode=capture：同输入序列逐帧抓图（霰弹开洞 → 爆破件第二洞）。

const Wall := preload("res://scripts/destruction_pilot/breach/breach_wall.gd")
const SHOOTER := Vector3(0.3, 1.5, 6.0)

var _mode := "bench"
var _outdir := "/tmp/breach_frames"
var _frames := 780
var _imp := 1.0
var _impmode := "impulse"

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", false, 1)
		if kv.size() == 2:
			match kv[0]:
				"mode":
					_mode = kv[1]
				"outdir":
					_outdir = kv[1]
				"frames":
					_frames = int(kv[1])
				"imp":
					_imp = float(kv[1])
				"impmode":
					_impmode = kv[1]
	_setup_stage()
	if _mode == "diag":
		_diag()
		return
	if _mode == "hash":
		_hash_only()
		return
	if _mode == "capture":
		DirAccess.make_dir_recursive_absolute(_outdir)
		_capture()
	else:
		_bench()

func _setup_stage() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.65, 0.75)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.62, 0.65)
	env.ambient_light_energy = 0.7
	we.environment = env
	add_child(we)
	var ground := StaticBody3D.new()
	var gshape := CollisionShape3D.new()
	var gbox := BoxShape3D.new()
	gbox.size = Vector3(30, 0.2, 30)
	gshape.shape = gbox
	ground.add_child(gshape)
	var gmi := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(30, 0.2, 30)
	gmi.mesh = gm
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.45, 0.47, 0.44)
	gmi.material_override = gmat
	ground.add_child(gmi)
	ground.position = Vector3(0, -0.3, 0)
	add_child(ground)
	var cam := Camera3D.new()
	cam.position = Vector3(4.6, 2.4, 7.6)
	add_child(cam)
	cam.look_at(Vector3(0, 1.3, 0))
	cam.make_current()

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	return get_world_3d().direct_space_state.intersect_ray(q)

func _los_clear(from: Vector3, to: Vector3) -> Dictionary:
	var hit := _ray(from, to)
	return {"blocked": not hit.is_empty(),
		"collider": String(hit.get("collider", null).get_meta("panel_id")) \
			if not hit.is_empty() and (hit.get("collider") as Node).has_meta("panel_id") else ""}

## 霰弹序列：8 发、2 发/面板，打在 cols2-3 × rows0-1（确定性散布）
func _shotgun(wall: Node3D, tick: int) -> Array:
	var costs: Array = []
	var targets := {Vector2i(2, 0): 0, Vector2i(3, 0): 0,
		Vector2i(2, 1): 0, Vector2i(3, 1): 0}
	var offs := [Vector2(-0.15, -0.12), Vector2(0.14, 0.13)]
	var keys := targets.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.x < b.x or (a.x == b.x and a.y < b.y))
	for cell in keys:
		for o in offs:
			var aim := Vector3(float(cell.x) - 2.5 + o.x,
				float(cell.y) + 0.5 + o.y, 0)
			var hit := _ray(SHOOTER, SHOOTER + (aim - SHOOTER) * 3.0)
			if hit.is_empty():
				costs.append({"shot": "miss"})
				continue
			var col := hit["collider"] as Node
			if col.has_meta("locked"):
				costs.append(wall.apply_hit("locked:" + String(col.get_meta("locked")), tick))
			elif col.has_meta("panel_id"):
				var pre: int = wall.detach_events.size()
				costs.append(wall.apply_hit(String(col.get_meta("panel_id")), tick))
				# 弹丸动量把刚脱落的面板推入室内（洞口不被瓦砾堵）
				for i in range(pre, wall.detach_events.size()):
					var ev: Dictionary = wall.detach_events[i]
					var rb := wall.panels[String(ev["id"])]["body"] as RigidBody3D
					if rb != null:
						rb.linear_velocity += (aim - SHOOTER).normalized() * 1.5
			else:
				costs.append({"shot": "other"})
	return costs

func _scenario(wall: Node3D) -> Dictionary:
	var out := {}
	out["los_before"] = _los_clear(SHOOTER, Vector3(0.3, 1.5, -3.0))
	out["shot_costs"] = _shotgun(wall, 60)
	out["hole_ledger_1"] = wall.ledger()
	# 脱落体需物理时间掉出射线路径，LOS 复查在 90 tick 后
	for i in 90:
		await get_tree().physics_frame
		wall.settle_step()
	out["los_after_shotgun"] = _los_clear(SHOOTER, Vector3(0.3, 1.5, -3.0))
	out["los_control"] = _los_clear(Vector3(-1.5, 1.5, 6.0), Vector3(-1.5, 1.5, -3.0))
	# 锁定件直击 3 发 + 贴脸爆破（爆心在左柱上）
	for i in 3:
		wall.apply_hit("locked:column", 120)
	out["frame_blast"] = wall.apply_blast(Vector3(-3.15, 1.5, 0), 1.2, 120.0, 150)
	out["locked_after_abuse"] = wall.locked_intact()
	# 第二洞：定向爆破件在右上区（cols 4-5, rows 1-2）
	out["blast2"] = wall.apply_blast(Vector3(1.9, 1.9, 0.3), 1.7, 120.0, 200)
	out["final_ledger_pre_settle"] = wall.ledger()
	return out

func _settle(wall: Node3D, ticks: int) -> void:
	for i in ticks:
		await get_tree().physics_frame
		wall.settle_step()

func _bench() -> void:
	var wall0: Node3D = Wall.new()
	add_child(wall0)
	wall0.build()
	await get_tree().physics_frame
	var first := await _scenario(wall0)
	await _settle(wall0, 1200)
	first["final_ledger"] = wall0.ledger()
	first["locked_final"] = wall0.locked_intact()
	first["hash"] = wall0.state_hash()
	print("BREACHBENCH los_before=", first["los_before"])
	print("BREACHBENCH los_after_shotgun=", first["los_after_shotgun"])
	print("BREACHBENCH los_control(intact_area)=", first["los_control"])
	print("BREACHBENCH hole_ledger_after_shotgun=", first["hole_ledger_1"])
	print("BREACHBENCH frame_blast=", first["frame_blast"],
		" locked_after_abuse=", first["locked_after_abuse"])
	print("BREACHBENCH blast2=", first["blast2"])
	print("BREACHBENCH final_ledger=", first["final_ledger"])
	print("BREACHBENCH locked_final=", first["locked_final"])
	var max_us := 0
	for c in first["shot_costs"]:
		if c.has("us"):
			max_us = maxi(max_us, int(c["us"]))
	print("BREACHBENCH shot_cost_max_us=", max_us,
		" blast_cost_us=", int(first["blast2"].get("us", -1)))
	print("BREACHBENCH shot_costs=", first["shot_costs"])
	var dump: Array = []
	for id in wall0.panels.keys():
		var rec: Dictionary = wall0.panels[id]
		if String(rec["state"]) == "intact":
			continue
		var rb := rec["body"] as RigidBody3D
		dump.append("%s:%s vel=%.3f sleep=%s" % [id, String(rec["state"]),
			rb.linear_velocity.length() if rb else -1.0,
			str(rb.sleeping) if rb else "?"])
	print("BREACHBENCH fallen_dump=", dump)
	print("BREACHBENCH hash=", first["hash"],
		" (determinism: compare across two processes, mode=hash)")
	get_tree().quit()

## 诊断：blast2 后四片高速面板的轨迹
func _diag() -> void:
	var wall: Node3D = Wall.new()
	add_child(wall)
	wall.build()
	wall.impulse_scale = _imp
	wall.impulse_mode = _impmode
	await get_tree().physics_frame
	await _scenario(wall)
	for id in ["p4_1", "p5_1", "p4_2", "p5_2"]:
		var rec: Dictionary = wall.panels[id]
		var rb := rec["body"] as RigidBody3D
		print("BREACHDIAG probe ", id, " mass=", rb.mass if rb else -1,
			" vel=", rb.linear_velocity if rb else Vector3.ZERO,
			" pos=", rb.global_position if rb else Vector3.ZERO)
	await get_tree().physics_frame
	for id in ["p4_1", "p5_1", "p4_2", "p5_2"]:
		var rec2: Dictionary = wall.panels[id]
		var rb2 := rec2["body"] as RigidBody3D
		print("BREACHDIAG probe+1tick ", id, " vel=",
			rb2.linear_velocity if rb2 else Vector3.ZERO)
	for t in 13:
		for i in 100:
			await get_tree().physics_frame
			wall.settle_step()
		var parts: Array = []
		for id in ["p4_1", "p5_1", "p4_2", "p5_2", "p3_1"]:
			var rec: Dictionary = wall.panels[id]
			var rb := rec["body"] as Node3D
			parts.append("%s %s pos=%s vel=%.1f" % [id, String(rec["state"]),
				str(rb.global_position), (rb as RigidBody3D).linear_velocity.length() \
					if rb is RigidBody3D else -1.0])
		print("BREACHDIAG t+", (t + 1) * 100, " ", " | ".join(parts))
	get_tree().quit()

## 确定性口径：独立进程各跑一遍同序列，比对终局哈希
func _hash_only() -> void:
	var wall: Node3D = Wall.new()
	add_child(wall)
	wall.build()
	await get_tree().physics_frame
	await _scenario(wall)
	await _settle(wall, 1200)
	print("BREACHHASH ", wall.state_hash(), " ledger=", wall.ledger())
	get_tree().quit()

func _capture() -> void:
	var wall: Node3D = Wall.new()
	add_child(wall)
	wall.build()
	var frame := 0
	var did_shot := false
	var did_blast := false
	while frame < _frames:
		await RenderingServer.frame_post_draw
		if not did_shot and frame >= 60:
			did_shot = true
			_shotgun(wall, 60)
		if not did_blast and frame >= 300:
			did_blast = true
			wall.apply_blast(Vector3(1.9, 1.9, 0.3), 1.7, 120.0, 300)
		wall.settle_step()
		var img := get_viewport().get_texture().get_image()
		img.save_png(_outdir + "/frame_%04d.png" % frame)
		frame += 1
	print("BREACHCAPTURE frames=", frame, " ledger=", wall.ledger(),
		" locked=", wall.locked_intact())
	get_tree().quit()
