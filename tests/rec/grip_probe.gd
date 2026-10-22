extends Node3D
## 握持诊断（沙箱）：打印左手骨骼/护木几何（枪本地坐标），并从多个角度渲染左手特写。
## 环境变量：ADS=0|1  OUT=/data/rec/grip  SHOTS=1(渲染)
const IK=preload("res://scripts/characters/ak_integration/ak_contact_ik.gd")
var view
var cam: Camera3D
func _env(k,d): return OS.get_environment(k) if OS.has_environment(k) else d
func _ready():
	var env := WorldEnvironment.new(); var e := Environment.new()
	e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.46, 0.52, 0.6)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.7,0.7,0.7)
	env.environment = e; add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-45, 35, 0); sun.light_energy = 0.9; add_child(sun)
	cam = Camera3D.new(); cam.fov = 75; cam.near = 0.01; add_child(cam); cam.make_current()
	view = load("res://scripts/fps/ak/fps_ak_v4_view.gd").new()
	view.automatic = false; view.camera = cam
	add_child(view)
	view.arms.position += Vector3(0, float(_env("ARMS_DY","0")), float(_env("ARMS_DZ","0")))
	if OS.has_environment("POLE_L"):
		var pl = _env("POLE_L","").split(",")
		view.pole_offset["L"] = Vector3(float(pl[0]), float(pl[1]), float(pl[2]))
	if OS.has_environment("HIDE"):
		var hn = view.arms.find_child(_env("HIDE",""), true, false)
		if hn: hn.visible = false
	var ads := float(_env("ADS","0"))
	view.sample(ads)
	var w: Node3D = view.weapon
	var inv := w.global_transform.affine_inverse()
	if _env("DUMP","1")=="1":
		print("SUPPORT_L ", inv*view.Asset.find_named(w,"WPN_Support_L").global_position)
		print("GRIP_R ", inv*view.Asset.find_named(w,"WPN_Grip_R").global_position)
		for mi in w.find_children("*","MeshInstance3D",true,false):
			var ab: AABB = mi.get_aabb()
			var g: Transform3D = inv*mi.global_transform
			var ab2: AABB = g*ab
			print("MESH ", mi.name, " ", ab2.position, " ", ab2.end)
		var sk: Skeleton3D = view.skeleton
		for i in sk.get_bone_count():
			var nm := sk.get_bone_name(i)
			if nm.ends_with(".L") and (nm.begins_with("finger") or nm.begins_with("wrist") or nm.begins_with("metacarpal") or nm.begins_with("lowerarm")):
				print("BONE ", nm, " ", inv*IK.world(sk,i).origin)
	var skx: Skeleton3D = view.skeleton
	var la := IK.world(skx, skx.find_bone("lowerarm02.L")).origin
	var wr := IK.world(skx, skx.find_bone("wrist.L")).origin
	var mc := IK.world(skx, skx.find_bone("finger3-1.L")).origin
	print("TWIST ", view.twist_report["L"], " BEND ", rad_to_deg((wr-la).angle_to(mc-wr)), " ERR ", view.contact_error, " FAIL ", view.solver_failures)
	if _env("SHOTS","1")!="1":
		get_tree().quit(); return
	var out: String = _env("OUT","/data/rec/grip")
	DirAccess.make_dir_recursive_absolute(out)
	var sk2: Skeleton3D = view.skeleton
	var hand: Vector3 = IK.world(sk2, sk2.find_bone("metacarpal3.L")).origin
	# 视图相机 + 三个特写机位（相对于枪的坐标轴）
	var wb := w.global_basis
	var shots := [["view", Transform3D.IDENTITY, 75.0]]
	var dirs := {"left": -wb.x, "below": -wb.y + -wb.x*0.4, "front": -wb.z - wb.x*0.6 + wb.y*0.3, "top": wb.y - wb.x*0.5, "back": wb.z - wb.x*0.5 - wb.y*0.2}
	if _env("ONLY_VIEW","0")=="1": dirs = {}
	for k in dirs:
		var d: Vector3 = (dirs[k] as Vector3).normalized()
		var pos: Vector3 = hand + d*0.22
		var up: Vector3 = wb.y if absf(d.dot(wb.y))<0.9 else -wb.z
		shots.append([k, Transform3D(Basis.looking_at(hand-pos, up), pos), 45.0])
	for s in shots:
		cam.global_transform = s[1]; cam.fov = s[2]
		for k in 3: await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, _env("TAG","a"), s[0]])
	get_tree().quit()
