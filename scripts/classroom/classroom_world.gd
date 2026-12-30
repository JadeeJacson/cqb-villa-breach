extends Node3D
class_name ClassroomCampusWorld
## 放学后教学楼（campus）世界装配。
## 几何来自 ClassroomAfterClass_Godot47 的四个 GLB + 预转换碰撞 JSON
##（tools/build_classroom_data.py 产出，Godot Y-up 坐标，无需运行时换算）。
## 碰撞层约定与 cqb 全图一致：静态 layer 1 mask 0。

const CAMPUS := "res://data/levels/classroom/classroom.campus.json"
const COLLIDERS := "res://data/levels/classroom/classroom.colliders.json"
const ROOM_COLLIDERS := "res://data/levels/classroom/classroom.room-colliders.json"
const MODEL_DIR := "res://assets/environment/classroom/"

const LAYER_STATIC := 1

var build_counts: Dictionary = {}
var _built := false
## 楼梯坡面语义数据（NavLink3D 生成用）：x0/x1/lo_z/hi_z/slope_base/slope_top
var slopes: Array = []


static func _json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("[classroom] 打不开 " + path)
		return {}
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return v if v is Dictionary else {}


func _ready() -> void:
	set_physics_process(false)
	set_process_unhandled_input(false)
	build()


## 全量装配。返回 false 表示致命缺件（GLB/JSON 打不开）。
## 幂等：initialize 显式调用后，入树触发的 _ready 不再重复装配。
func build() -> bool:
	if _built:
		return build_counts.get("failed", 0) == 0
	_built = true
	var t0 := Time.get_ticks_msec()
	var place := _json(CAMPUS)
	var shell_col := _json(COLLIDERS)
	var room_col := _json(ROOM_COLLIDERS)
	if place.is_empty() or shell_col.is_empty() or room_col.is_empty():
		build_counts = {"failed": 1}
		return false

	var stats := {"instances": 0, "shell_statics": 0, "room_statics": 0,
		"rooms": 0, "props": 0}

	# ---- 环境与太阳（GLB 不含灯光；昼间外景，走廊/楼梯塔内靠环境光）----
	add_child(_make_environment(place))

	# ---- 楼体一次 + 世界坐标静态盒 ----
	var building: String = String(place["modules"]["building"])
	var bscene := load(MODEL_DIR + building) as PackedScene
	if bscene == null:
		build_counts = {"failed": 1}
		return false
	add_child(bscene.instantiate())
	stats.instances += 1
	for item in shell_col.get("statics", []):
		_add_static(self, item)
		stats.shell_statics += 1

	# ---- 教室模块：壳体 + 家具变体 + 房间局部静态盒（全部静态）----
	var shell_ps := load(MODEL_DIR + String(place["modules"]["shell"])) as PackedScene
	var furn_ps := {}
	for v in place["modules"]["furniture"]:
		furn_ps[v] = load(MODEL_DIR + String(place["modules"]["furniture"][v])) as PackedScene
	if shell_ps == null:
		build_counts = {"failed": 1}
		return false

	for spec in place["rooms"]:
		var holder := Node3D.new()
		holder.name = "Room_" + String(spec["id"])
		var basis := Basis.IDENTITY
		if not is_zero_approx(float(spec["yaw_deg"])):
			basis = Basis(Vector3.UP, deg_to_rad(float(spec["yaw_deg"])))
		var p: Array = spec["position"]
		holder.transform = Transform3D(basis, Vector3(p[0], p[1], p[2]))
		add_child(holder)
		stats.rooms += 1
		holder.add_child(shell_ps.instantiate())
		stats.instances += 1
		var fps: PackedScene = furn_ps.get(String(spec["variant"]))
		if fps != null:
			holder.add_child(fps.instantiate())
			stats.instances += 1
		var col: Dictionary = room_col.get(String(spec["variant"]), {})
		var tier_a: bool = String(spec.get("tier", "B")) == "A"
		for item in col.get("statics", []):
			# Tier A（V1）房间的小件（水桶/垃圾桶/拖把/扫把）走刚体+接噪：
			# 撞倒/踢飞触发 SoundBus.CONTACT（20m 半径、26 警觉增益），
			# 敌人 heard 进锚点收束——潜行的"别碰教室角落"侧压。
			if tier_a and _is_noise_prop(String(item["name"])):
				if _add_noise_prop(holder, item):
					stats.props += 1
					continue
			_add_static(holder, item)
			stats.room_statics += 1

	stats["instances_ms"] = Time.get_ticks_msec() - t0
	build_counts = stats
	print("[classroom] 装配 %d ms：房间 %d · 实例 %d · 楼体静态 %d · 房间静态 %d · 刚体道具 %d"
		% [stats.instances_ms, stats.rooms, stats.instances,
		stats.shell_statics, stats.room_statics, stats.props])
	return true


const NOISE_PROP_PREFIXES := ["Bin", "Bucket", "Mop", "Broom"]
const LAYER_PROPS := 8


func _is_noise_prop(nm: String) -> bool:
	for p in NOISE_PROP_PREFIXES:
		if nm.begins_with(p) and not nm.begins_with("MopHead") \
				and not nm.begins_with("BroomHead"):
			return true
	return false


## 刚体道具：碰撞盒转 RigidBody3D，并把家具实例里同名网格节点收编为
## 子节点（原点落在物件中心——villa 铁律，防"盒在角落网格在 4m 外"）。
## 接触监听：撞击速度 >0.9 时发 CONTACT 噪声（匿名声源，敌人查的是桶）。
func _add_noise_prop(parent: Node3D, item: Dictionary) -> bool:
	var nm := String(item["name"]).trim_suffix("_frozen")
	var mesh := parent.find_child(nm, true, false) as Node3D
	var c: Array = item["center"]
	var s: Array = item["size"]
	var center := Vector3(c[0], c[1], c[2])
	if mesh == null:
		return false
	var rb := RigidBody3D.new()
	rb.name = nm + "_RB"
	rb.mass = 0.8 if nm.begins_with("Bin") else 0.6
	rb.collision_layer = LAYER_PROPS
	rb.collision_mask = 1 | 4 | LAYER_PROPS
	rb.linear_damp = 0.35
	rb.angular_damp = 1.4
	rb.position = center
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(s[0], s[1], s[2])
	cs.shape = shape
	rb.add_child(cs)
	var pm := PhysicsMaterial.new()
	pm.friction = 0.7
	pm.bounce = 0.1
	rb.physics_material_override = pm
	# 网格收编（保持世界位置：reparent 后相对 rb 取差）
	if mesh.get_parent() != null:
		mesh.get_parent().remove_child(mesh)
	mesh.position = mesh.position - center
	rb.add_child(mesh)
	rb.contact_monitor = true
	rb.max_contacts_reported = 1
	rb.body_entered.connect(func(_body: Node) -> void:
		if rb.linear_velocity.length() > 0.9 and not rb.has_meta("pinged"):
			rb.set_meta("pinged", true)
			SoundBus.ping(rb.global_position, SoundBus.CONTACT, 0.9, null))
	parent.add_child(rb)
	return true


## 世界坐标静态盒（Godot 坐标直接用）。可选 pitch_deg：绕局部 X 轴俯仰
##（楼梯坡面碰撞盒），中心与尺寸仍是未旋转 AABB 的外接参数。
func _add_static(parent: Node3D, item: Dictionary) -> void:
	var body := StaticBody3D.new()
	body.name = String(item["name"]) + "_SH"
	body.collision_layer = LAYER_STATIC
	body.collision_mask = 0
	var c: Array = item["center"]
	var s: Array = item["size"]
	body.position = Vector3(c[0], c[1], c[2])
	if item.has("pitch_deg"):
		body.rotation_degrees = Vector3(float(item["pitch_deg"]), 0.0, 0.0)
		slopes.append({
			"x0": c[0] - s[0] / 2.0, "x1": c[0] + s[0] / 2.0,
			"lo_z": item["lo_z"], "hi_z": item["hi_z"],
			"base": item["slope_base"], "top": item["slope_top"],
		})
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(s[0], s[1], s[2])
	cs.shape = shape
	body.add_child(cs)
	parent.add_child(body)


func _make_environment(_place: Dictionary) -> Node3D:
	var env_root := Node3D.new()
	env_root.name = "CampusEnv"
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.38, 0.55, 0.78)
	mat.sky_horizon_color = Color(0.71, 0.78, 0.85)
	mat.ground_bottom_color = Color(0.28, 0.28, 0.30)
	mat.ground_horizon_color = Color(0.62, 0.65, 0.68)
	sky.sky_material = mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	we.environment = env
	env_root.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_energy = 1.2
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	# 下午斜阳：从西偏南、仰角约 32° 射入（与教室工程 campus 口径一致）
	sun.rotation_degrees = Vector3(-32.0, 130.0, 0.0)
	env_root.add_child(sun)
	return env_root
