extends Node
## 画质与性能设置层（autoload 名：GraphicsSettings）。
##
## 这一层管三件事：
##   1. 一张**设置表**（SCHEMA）：玩家能调的每一项都在这张表里，UI 由表生成 ——
##      不再出现「面板上有的项在表里没有」或「表里有、面板上没有」这种两处口径。
##   2. **六档预设**：极致性能 / 低画质 / 中 / 高 / 最高画质 / 自定义。
##      预设就是一张「键 → 值」表，不是另一套分支逻辑。
##   3. **运行时落地**：改一项立刻生效，并落盘到 user://graphics_settings.cfg。
##
## 跨地图（2026-10-27 补）：这一层是**全局**的，不能只在 main.gd 建的图上生效。
##   * main.gd 对北仓·重置与商场·重制是「换完场景直接 return」，建关路径走不到
##     apply_scene() —— 所以 autoload 实例侧自己盯着场景切换（_process）与
##     新节点进树（node_added），任何一张图的 WorldEnvironment 都会被落到。
##   * 阴影预算采「地图自带优先、没有才补、跟随场景不补」：
##     默认档必须逐字等于每张图今天的样子（别墅外景本来就有限额 4 盏，
##     商场/北仓本来全灯投影），补一个节点反而会改掉它们。
##   * 房间灯限流与房间遮挡剔除**不补节点**：这两个是地图自带机制，地图没有就是没有。
##
## 纪律（2026-10-27 立）：
##   * 默认档逐字等于今天的样子。「跟随场景 / 跟随项目」是默认值：已验收的观感不动。
##   * 只改运行期内存值，**绝不**调用 ProjectSettings.save() —— 玩家选择不回写工程文件。
##   * 引擎启动期才决定的东西（渲染方法、线程模型）不做成玩家项：运行期改会让已加载的
##     材质与着色器跟设置对不上，比不给玩家调更糟。
##   * 敌人骨骼相关只开放**不碰判定**的旋钮（视觉剔除、远景表现 LOD）。
##     「骨骼推进降频」曾因命中框陈旧改变弹道判定被回退（见 gameplay_rig.gd 的 update 注释），
##     所以被缚敌人的刷新率不进设置层 —— 这里只暴露静止远景那一档（eligible 要求真的不动）。
##
## 取值约定：
##   * enum  存**下标**；引擎真值在 schema 的 "meta" 数组里，meta[0] == FOLLOW 表示「跟随场景」。
##   * bool  存 true/false。
##   * float 存浮点。
##
## 函数全部是 static：autoload 实例只负责开机跑一次 boot()，其余脚本用 preload 引用即可，
## 不必依赖 autoload 名字（headless 的 --script 模式不实例化 autoload）。

const PATH := "user://graphics_settings.cfg"

const ShadowBudget := preload("res://scripts/world/shadow_budget.gd")
const LightBudget := preload("res://scripts/world/light_budget.gd")
const OcclusionCuller := preload("res://scripts/world/occlusion.gd")
const UpdateBudget := preload("res://scripts/characters/locomotion/character_update_budget.gd")
const PostFX := preload("res://scripts/ui/post_fx.gd")

const GROUPS: Array = [
	{"id": "display", "name": "显示与分辨率"},
	{"id": "render", "name": "渲染与抗锯齿"},
	{"id": "shadow", "name": "阴影"},
	{"id": "env", "name": "环境效果"},
	{"id": "perf", "name": "性能预算"},
	{"id": "actor", "name": "敌人与骨骼"},
]

## 「跟随场景 / 跟随项目」：meta[0] == FOLLOW 时应用层**不动**那一位，
## 而是回到基准值（基准在启动时抓一次，见 _baseline / 环境基准存在节点自己的 meta 上）。
const FOLLOW := -1

## 环境项的作者值基准存在 WorldEnvironment 节点的 meta 里（见 apply_environment_to）。
const ENV_BASELINE_META := "gfx_env_baseline"
## 阴影总开关关掉时，灯自己原来的 shadow_enabled 记在这里，还的时候用。
const SHADOW_ORIG_META := "gfx_shadow_enabled_orig"

const SCHEMA: Array = [
	# ---------------- 显示与分辨率 ----------------
	{"key": "resolution_scale", "name": "渲染分辨率", "group": "display", "type": "enum",
	 "options": ["50%", "60%", "70%", "80%", "90%", "100%"], "meta": [0.5, 0.6, 0.7, 0.8, 0.9, 1.0],
	 "hint": "3D 按这个比例渲染，再放大到窗口。降到 70% 通常是帧率最划算的一刀。"},
	{"key": "upscale_filter", "name": "放大算法", "group": "display", "type": "enum",
	 "options": ["双线性", "FSR 1", "FSR 2"], "meta": [0, 1, 2],
	 "hint": "分辨率低于 100% 时用哪种算法放大。FSR 2 在低分辨率下边缘比双线性干净。"},
	{"key": "vsync", "name": "垂直同步", "group": "display", "type": "enum",
	 "options": ["关闭", "开启", "自适应"], "meta": [0, 1, 2],
	 "hint": "关掉垂直同步后帧率上限才是真的上限；想压延迟又要稳帧就留着它。"},
	{"key": "max_fps", "name": "帧率上限", "group": "display", "type": "enum",
	 "options": ["30", "60", "90", "120", "144", "不限制"], "meta": [30, 60, 90, 120, 144, 0],
	 "hint": "锁帧省电、手更稳；不限制就是能跑多快跑多快。"},

	# ---------------- 渲染与抗锯齿 ----------------
	{"key": "msaa", "name": "抗锯齿 MSAA", "group": "render", "type": "enum",
	 "options": ["关闭", "2×", "4×", "8×"], "meta": [0, 1, 2, 3],
	 "hint": "几何边缘的锯齿。8× 在 4060 上仍有余量，但吃带宽。"},
	{"key": "taa", "name": "时间抗锯齿 TAA", "group": "render", "type": "bool",
	 "hint": "靠多帧累积去锯齿：便宜，但高速移动时会有拖影。"},
	{"key": "fxaa", "name": "屏幕空间抗锯齿 FXAA", "group": "render", "type": "bool",
	 "hint": "纯后处理，几乎不要钱，边缘偏软。"},
	{"key": "anisotropic", "name": "各向异性过滤", "group": "render", "type": "enum",
	 "options": ["关闭", "2×", "4×", "8×", "16×"], "meta": [0, 1, 2, 4, 8],
	 "hint": "斜着看地面时的清晰度。这个项目开 8× 是因为掠射角地面会闪。"},
	{"key": "vrs", "name": "可变速率着色 VRS", "group": "render", "type": "enum",
	 "options": ["关闭", "开启"], "meta": [0, 1],
	 "hint": "暗部降采样换帧率。只在 Vulkan 下生效。开启 = 用引擎默认的四档纹理分层。"},

	# ---------------- 阴影 ----------------
	{"key": "shadows_enabled", "name": "阴影", "group": "shadow", "type": "bool",
	 "hint": "总开关。关掉后所有点/聚光都不投影，月光那盏平行光也一并关掉 —— 这是别墅里最大的一笔性能账。"},
	{"key": "shadow_filter", "name": "软阴影过滤", "group": "shadow", "type": "enum",
	 "options": ["跟随项目", "硬阴影", "极低", "低", "中", "高", "极致"],
	 "meta": [FOLLOW, 0, 1, 2, 3, 4, 5],
	 "hint": "阴影边缘的软硬。「跟随项目」= 保留别墅各图自己的设定。"},
	{"key": "shadow_atlas", "name": "阴影贴图尺寸", "group": "shadow", "type": "enum",
	 "options": ["1024", "2048", "4096", "8192"], "meta": [1024, 2048, 4096, 8192],
	 "hint": "越大阴影越锐利，占的显存也越多。"},
	{"key": "shadow_casters", "name": "同时投影的灯", "group": "shadow", "type": "enum",
	 "options": ["跟随场景", "0（无投影）", "1", "2", "3", "4", "6", "8", "12", "16"],
	 "meta": [FOLLOW, 0, 1, 2, 3, 4, 6, 8, 12, 16],
	 "hint": "离镜头最近的几盏灯才投影，其余只照明。别墅实测这一项就是四万 draw 的开关。「跟随场景」= 每张图保持它今天的样子（有的图本来就没有这个机制）。"},
	{"key": "directional_shadow_filter", "name": "平行光阴影", "group": "shadow", "type": "enum",
	 "options": ["跟随项目", "硬阴影", "极低", "低", "中", "高", "极致"],
	 "meta": [FOLLOW, 0, 1, 2, 3, 4, 5],
	 "hint": "月光那一盏的方向光阴影。"},
	{"key": "directional_shadow_size", "name": "平行光阴影精度", "group": "shadow", "type": "enum",
	 "options": ["1024", "2048", "4096", "8192"], "meta": [1024, 2048, 4096, 8192],
	 "hint": "月光影子的贴图尺寸。"},

	# ---------------- 环境效果 ----------------
	{"key": "ssao", "name": "环境光遮蔽 SSAO", "group": "env", "type": "enum",
	 "options": ["跟随场景", "开", "关"], "meta": [FOLLOW, 1, 0],
	 "hint": "墙角与家具底下的接触阴影。很吃帧率，夜晚场景里又很值。"},
	## 「SSAO 质量」这一项**被删掉了**（2026-10-27 实测）：Godot 4.7 的 Environment
	## 已经没有 ssao_quality 属性（实测 class_get_property_list 里只有
	## ssao_enabled / radius / intensity / power / detail / horizon / sharpness /
	## light_affect / ao_channel_affect），质量挪到了
	## RenderingServer.environment_set_ssao_quality —— 那是个**渲染服务器级**的调用，
	## 还要一并写 half_size / adaptive_target / blur_passes / fadeout_from /
	## fadeout_to 五个读不回来的参数。摆一个「只改质量、实际会把采样参数一起改掉」
	## 的假旋钮给玩家，比不给更糟。
	{"key": "glow", "name": "辉光 Glow", "group": "env", "type": "enum",
	 "options": ["跟随场景", "开", "关"], "meta": [FOLLOW, 1, 0],
	 "hint": "灯光与手电的溢光。夜战里它同时是氛围与帧数。"},
	{"key": "glow_intensity", "name": "辉光强度", "group": "env", "type": "enum",
	 "options": ["跟随场景", "0.15", "0.25", "0.32", "0.50", "0.80"],
	 "meta": [FOLLOW, 0.15, 0.25, 0.32, 0.50, 0.80],
	 "hint": "别墅的作者值是 0.32。"},
	{"key": "fog", "name": "雾", "group": "env", "type": "enum",
	 "options": ["跟随场景", "开", "关"], "meta": [FOLLOW, 1, 0],
	 "hint": "别墅默认没有雾，老图有。关掉能省一截填充率。"},
	{"key": "fog_density", "name": "雾浓度", "group": "env", "type": "enum",
	 "options": ["跟随场景", "0.005", "0.010", "0.020", "0.040"],
	 "meta": [FOLLOW, 0.005, 0.01, 0.02, 0.04],
	 "hint": "只在雾打开时有意义。"},
	{"key": "volumetric_fog", "name": "体积雾", "group": "env", "type": "bool",
	 "hint": "手电光柱里的真实散射。很贵，只有 Forward+ 支持。"},
	{"key": "ssr", "name": "屏幕空间反射 SSR", "group": "env", "type": "bool",
	 "hint": "地面上的反射。别墅默认没开，因为要硬件预算。"},
	{"key": "tonemap", "name": "色调映射", "group": "env", "type": "enum",
	 "options": ["跟随场景", "线性", "Reinhard", "电影", "ACES", "AgX"],
	 "meta": [FOLLOW, 0, 1, 2, 3, 4],
	 "hint": "别墅用 ACES，老图用电影。"},

	# ---------------- 性能预算 ----------------
	{"key": "occlusion_culling", "name": "引擎遮挡剔除", "group": "perf", "type": "bool",
	 "hint": "墙后的东西不画。别墅实测：不开时主线程被剔除+提交占满。"},
	{"key": "room_culling", "name": "房间遮挡剔除", "group": "perf", "type": "bool",
	 "hint": "按房间整块隐藏家具。曾因闪烁被制作人判关，默认关着。只对有房间数据的老图生效。"},
	{"key": "light_budget", "name": "房间灯限流", "group": "perf", "type": "bool",
	 "hint": "只点亮离镜头最近的几盏房间灯。省得多，但灯会一间一间亮起来。只对把灯编进「villa_lights」组的图生效 —— 停电变体靠关灯实现，绝不能在这里开。"},
	{"key": "light_budget_count", "name": "限流点亮盏数", "group": "perf", "type": "enum",
	 "options": ["跟随场景", "4 盏", "6 盏", "8 盏", "12 盏"], "meta": [FOLLOW, 4, 6, 8, 12],
	 "hint": "限流开启时同时点亮的房间灯上限；跟随场景 = 用图自带值（现行 6 盏）。与「同时投影的灯」分工：那个管投影，这个管点亮。"},
	{"key": "low_processor_mode", "name": "低处理器模式", "group": "perf", "type": "bool",
	 "hint": "让出 CPU 给别的程序。会让引擎自己降频，帧率上限跟着变。"},
	{"key": "post_grain", "name": "胶片颗粒", "group": "perf", "type": "enum",
	 "options": ["关闭", "弱", "标准"], "meta": [0.0, 0.015, 0.03],
	 "hint": "全屏颗粒。再大就抢敌人剪影的注意力。"},
	{"key": "post_vignette", "name": "暗角", "group": "perf", "type": "enum",
	 "options": ["关闭", "弱", "标准"], "meta": [0.0, 0.17, 0.34],
	 "hint": "夜里压暗四角。太大屋里会糊成一团黑。"},

	# ---------------- 敌人与骨骼 ----------------
	{"key": "actor_visibility", "name": "敌人视觉剔除距离", "group": "actor", "type": "enum",
	 "options": ["不剔除", "60 米", "45 米", "30 米", "20 米"], "meta": [0.0, 60.0, 45.0, 30.0, 20.0],
	 "hint": "超过这个距离的敌人**只藏外形**：判定、命中框、AI 一概不动。蒙皮与 draw call 直接省掉。"},
	{"key": "actor_lod", "name": "敌人表现 LOD", "group": "actor", "type": "bool",
	 "hint": "远处且静止的敌人降低骨骼推进频率。移动、交战、被抓的一律全速。"},
	{"key": "actor_far_rate", "name": "远景敌人刷新率", "group": "actor", "type": "enum",
	 "options": ["30 Hz", "15 Hz", "10 Hz", "6 Hz", "4 Hz"], "meta": [30, 15, 10, 6, 4],
	 "hint": "只作用于「远处 + 静止 + 不在画面里」的敌人。被缚敌人永远全速 —— 打断腿谈判术要准。"},
]

## 六档预设。默认值（"high"）逐字等于本层落地前的观感。
const PRESETS: Array = [
	{"id": "ultra_performance", "name": "极致性能", "values": {
		"resolution_scale": 0, "upscale_filter": 2, "vsync": 0, "max_fps": 5,
		"msaa": 0, "taa": false, "fxaa": false, "anisotropic": 0, "vrs": 1,
		"shadows_enabled": false, "shadow_filter": 1, "shadow_atlas": 0,
		"shadow_casters": 1, "directional_shadow_filter": 1, "directional_shadow_size": 0,
		"ssao": 2, "glow": 2, "glow_intensity": 1,
		"fog": 2, "fog_density": 1, "volumetric_fog": false, "ssr": false, "tonemap": 0,
		"occlusion_culling": true, "room_culling": false, "light_budget": true, "light_budget_count": 1,
		"low_processor_mode": true, "post_grain": 0, "post_vignette": 0,
		"actor_visibility": 4, "actor_lod": true, "actor_far_rate": 4}},
	{"id": "low", "name": "低画质", "values": {
		"resolution_scale": 3, "upscale_filter": 2, "vsync": 1, "max_fps": 5,
		"msaa": 0, "taa": false, "fxaa": true, "anisotropic": 1, "vrs": 1,
		"shadows_enabled": true, "shadow_filter": 2, "shadow_atlas": 1,
		"shadow_casters": 2, "directional_shadow_filter": 2, "directional_shadow_size": 1,
		"ssao": 2, "glow": 1, "glow_intensity": 1,
		"fog": 2, "fog_density": 1, "volumetric_fog": false, "ssr": false, "tonemap": 0,
		"occlusion_culling": true, "room_culling": false, "light_budget": false, "light_budget_count": 1,
		"low_processor_mode": false, "post_grain": 1, "post_vignette": 1,
		"actor_visibility": 3, "actor_lod": true, "actor_far_rate": 3}},
	{"id": "medium", "name": "中", "values": {
		"resolution_scale": 5, "upscale_filter": 0, "vsync": 1, "max_fps": 5,
		"msaa": 1, "taa": false, "fxaa": false, "anisotropic": 2, "vrs": 0,
		"shadows_enabled": true, "shadow_filter": 2, "shadow_atlas": 2,
		"shadow_casters": 4, "directional_shadow_filter": 2, "directional_shadow_size": 2,
		"ssao": 1, "glow": 1, "glow_intensity": 3,
		"fog": 0, "fog_density": 0, "volumetric_fog": false, "ssr": false, "tonemap": 0,
		"occlusion_culling": true, "room_culling": false, "light_budget": false, "light_budget_count": 0,
		"low_processor_mode": false, "post_grain": 2, "post_vignette": 2,
		"actor_visibility": 0, "actor_lod": true, "actor_far_rate": 2}},
	{"id": "high", "name": "高", "values": {
		"resolution_scale": 5, "upscale_filter": 0, "vsync": 1, "max_fps": 5,
		"msaa": 2, "taa": false, "fxaa": false, "anisotropic": 3, "vrs": 0,
		"shadows_enabled": true, "shadow_filter": 0, "shadow_atlas": 2,
		"shadow_casters": 0, "directional_shadow_filter": 0, "directional_shadow_size": 2,
		"ssao": 0, "glow": 0, "glow_intensity": 0,
		"fog": 0, "fog_density": 0, "volumetric_fog": false, "ssr": false, "tonemap": 0,
		"occlusion_culling": true, "room_culling": false, "light_budget": false, "light_budget_count": 0,
		"low_processor_mode": false, "post_grain": 2, "post_vignette": 2,
		"actor_visibility": 0, "actor_lod": true, "actor_far_rate": 1}},
	{"id": "ultra", "name": "最高画质", "values": {
		"resolution_scale": 5, "upscale_filter": 0, "vsync": 1, "max_fps": 5,
		"msaa": 3, "taa": true, "fxaa": false, "anisotropic": 4, "vrs": 0,
		"shadows_enabled": true, "shadow_filter": 5, "shadow_atlas": 3,
		"shadow_casters": 8, "directional_shadow_filter": 5, "directional_shadow_size": 3,
		"ssao": 1, "glow": 1, "glow_intensity": 4,
		"fog": 0, "fog_density": 0, "volumetric_fog": true, "ssr": true, "tonemap": 0,
		"occlusion_culling": true, "room_culling": false, "light_budget": false, "light_budget_count": 3,
		"low_processor_mode": false, "post_grain": 2, "post_vignette": 2,
		"actor_visibility": 0, "actor_lod": true, "actor_far_rate": 0}},
]

## 运行时真值。static：autoload 实例与被 preload 的脚本共用同一份。
static var values: Dictionary = {}
static var preset_id: String = "high"
## 「跟随场景」要回到作者写的值，那就得先记住作者写的是什么。
static var _baseline: Dictionary = {}
static var _booted := false
## 设置层自己补的阴影预算节点：地图自带时它就让位（见 _apply_shadow_budget）。
static var _own_shadow_budget: Node = null
## 设置层自己补的环境节点：地图自带 WorldEnvironment 时它就让位（见 _ensure_environment）。
static var _own_environment: Node = null
## 影子两张牌（软阴影过滤质量 / 位置阴影贴图尺寸）我们**上次写进去**的值。
## 引擎里的活值与它不一致 = 是**地图自己**改的（别墅 ShadowLease 会把过滤提到
## SOFT_HIGH、贴图钉到 4096），这时要把玩家的选择压回去，见 _shadow_drift_guard。
static var _filter_written := -999
static var _atlas_written := -999
## autoload 实例侧的「场景换了吗」追踪
var _last_scene: Node = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	boot()
	_last_scene = current_scene()
	var tree := get_tree()
	if tree != null:
		tree.node_added.connect(_on_node_added)


## 每帧两件事：
##   1. 场景换了吗？换了就把环境/预算/角色重新落一遍。
##      **这是「适配所有地图」的关键**：main.gd 对北仓与商场是换完场景直接 return，
##      建关路径根本走不到 apply_scene()，所以这条兜底必须有。
##   2. 影子那两张牌有没有被地图自己改回去？（见 _shadow_drift_guard）
func _process(_delta: float) -> void:
	var scene := current_scene()
	if scene != _last_scene:
		_last_scene = scene
		if scene != null:
			apply_scene()
	_shadow_drift_guard()


## 新节点进树：
##   * WorldEnvironment → 把环境效果落上去（延一帧，等 builder 把 environment 赋完）。
##   * 阴影预算节点 → 重跑一次预算：地图自带预算时，设置层自己补的那个要让位。
func _on_node_added(node: Node) -> void:
	if node == _own_shadow_budget:
		return   # 设置层自己补的那个 —— 别把它当成「地图自带」，否则自己把自己顶掉
	if node is WorldEnvironment:
		var world := node as WorldEnvironment
		if world != _own_environment:
			_drop_own_environment()   # 地图自己建了环境 → 我们补的那个让位
		_apply_env_next_frame(world)
	elif node.get_script() == ShadowBudget:
		_apply_budgets_next_frame()
	elif node is Light3D:
		# 阴影总开关关着时，月光那盏平行光也得跟着关（它不在 shadow_budget 的账里）。
		_apply_shadow_to_light(node as Light3D)


func _apply_env_next_frame(world: WorldEnvironment) -> void:
	await get_tree().process_frame
	if is_instance_valid(world) and world.environment != null:
		apply_environment_to(world)


func _apply_budgets_next_frame() -> void:
	await get_tree().process_frame
	apply_budgets()


## 影子两张牌会被**地图自己**改回去：别墅的 ShadowLease 在建关时把软阴影过滤提到
## SOFT_HIGH、位置阴影贴图钉到 4096（离场时还原成它进来时的值）。
## 玩家在面板里选的值必须压过它 —— 所以每帧对一次账：
##   * 活值 ≠ 我们写下的值 → 是地图自己动过了 → 把玩家的选择重新落回去；
##   * 过滤质量顺带把活值记成「这张图的作者值」——「跟随项目」回到的正是它，
##     而不是工程出厂值（出厂是 2，别墅的 lease 是 4，回到 2 就把别墅的观感改了）。
static func _shadow_drift_guard() -> void:
	var live_filter := int(ProjectSettings.get_setting(
		"rendering/lights_and_shadows/positional_shadow/soft_shadow_filter_quality", 2))
	var vp := root_viewport()
	var live_atlas := vp.positional_shadow_atlas_size if vp != null else _atlas_written
	if live_filter == _filter_written and live_atlas == _atlas_written:
		return
	if live_filter != _filter_written:
		_baseline["positional_shadow_filter"] = live_filter
		_filter_written = live_filter
	if live_atlas != _atlas_written:
		_atlas_written = live_atlas
	apply_shadow()


## 开机：抓基准 → 读存档 → 全量落地。
static func boot() -> void:
	if _booted:
		return
	_booted = true
	capture_baseline()
	load_settings()
	apply_all()


# ============================================================
#  取值
# ============================================================

static func schema_of(key: String) -> Dictionary:
	for entry in SCHEMA:
		if String(entry["key"]) == key:
			return entry
	return {}


static func meta_of(key: String) -> Array:
	var e := schema_of(key)
	return e.get("meta", []) as Array


static func group_entries(group_id: String) -> Array:
	var out: Array = []
	for entry in SCHEMA:
		if String(entry["group"]) == group_id:
			out.append(entry)
	return out


## 存的是下标 / 布尔 / 浮点，取决于设置类型。
static func value_of(key: String, fallback: Variant = null) -> Variant:
	if values.has(key):
		return values[key]
	return fallback


## 引擎真值：enum 查 meta，别的原样返回。
static func engine_value(key: String) -> Variant:
	var e := schema_of(key)
	if e.is_empty():
		return null
	var raw: Variant = values.get(key, null)
	if raw == null:
		return null
	if String(e.get("type", "")) != "enum":
		return raw
	var meta := e.get("meta", []) as Array
	var idx := clampi(int(raw), 0, meta.size() - 1)
	return meta[idx]


## 「跟随场景 / 跟随项目」判定：这一项的第一档是 FOLLOW 哨兵，且当前正停在第一档。
## 注意判的是**下标**（0），不是 engine_value —— engine_value 在这一档返回的正是
## FOLLOW 哨兵本身，用它去比会永远不相等。
static func is_follow(key: String) -> bool:
	var e := schema_of(key)
	if String(e.get("type", "")) != "enum":
		return false
	var meta := e.get("meta", []) as Array
	if meta.is_empty() or int(meta[0]) != FOLLOW:
		return false
	return int(value_of(key, 0)) == 0


static func preset_by_id(id: String) -> Dictionary:
	for p in PRESETS:
		if String(p["id"]) == id:
			return p
	return {}


static func preset_name(id: String) -> String:
	if id == "custom":
		return "自定义"
	var p := preset_by_id(id)
	return String(p.get("name", id))


# ============================================================
#  写入
# ============================================================

## 改一项：落值 → 记成自定义（或恰好等于某一档预设）→ 立刻生效 → 落盘。
static func set_value(key: String, raw: Variant) -> void:
	var e := schema_of(key)
	if e.is_empty():
		return
	match String(e.get("type", "")):
		"enum":
			var meta := e.get("meta", []) as Array
			values[key] = clampi(int(raw), 0, meta.size() - 1)
		"bool":
			values[key] = bool(raw)
		"float":
			values[key] = float(raw)
		_:
			values[key] = raw
	refresh_preset_id()
	apply_all()
	save()


## 套一档预设。预设里没写的键保持原样（这样老预设加新键也不会把新键打回默认）。
static func apply_preset(id: String) -> void:
	var p := preset_by_id(id)
	if p.is_empty():
		return
	for key in (p["values"] as Dictionary):
		values[key] = (p["values"] as Dictionary)[key]
	preset_id = id
	apply_all()
	save()


static func reset_to_defaults() -> void:
	apply_preset("high")


## 改完一项之后，它还等于某一档预设吗？等于就不是「自定义」。
static func refresh_preset_id() -> void:
	for p in PRESETS:
		if matches_preset(p):
			preset_id = String(p["id"])
			return
	preset_id = "custom"


static func matches_preset(p: Dictionary) -> bool:
	var table := p["values"] as Dictionary
	for key in table:
		if not values.has(key):
			return false
		# 布尔按 0/1 参与数值比较，所以这一条对 bool / int / float 一样成立。
		if not is_equal_approx(float(values[key]), float(table[key])):
			return false
	return true


# ============================================================
#  落盘
# ============================================================

static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "preset", preset_id)
	for key in values:
		cfg.set_value("graphics", String(key), values[key])
	cfg.save(PATH)


static func load_settings() -> void:
	# 先填一遍出厂值（= "high" 档），再让存档覆盖 —— 这样新增的设置项对老存档自动有值。
	var high := preset_by_id("high")
	for key in (high["values"] as Dictionary):
		values[key] = (high["values"] as Dictionary)[key]
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		preset_id = "high"
		return
	for entry in SCHEMA:
		var key := String(entry["key"])
		if not cfg.has_section_key("graphics", key):
			continue
		var raw: Variant = cfg.get_value("graphics", key, values.get(key))
		match String(entry.get("type", "")):
			"enum":
				var meta := entry.get("meta", []) as Array
				values[key] = clampi(int(raw), 0, meta.size() - 1)
			"bool":
				values[key] = bool(raw)
			"float":
				values[key] = float(raw)
			_:
				values[key] = raw
	# 存档里的档名只是线索：真值以逐项为准，档名由真值反推（对不上就落回「自定义」）。
	refresh_preset_id()


# ============================================================
#  落地
# ============================================================

static func root_viewport() -> Viewport:
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		return (loop as SceneTree).root
	return null


static func apply_all() -> void:
	# 存档还没读进来之前不许落地：那时 engine_value 全是 null，float(null)=0
	# 会把渲染缩放写成 0。
	if values.is_empty():
		return
	# 场景只解析一次，一路传下去：解析点不同（调用方拿得到自己的场景根节点），
	# 免得同一轮落地里前后两个场景。
	var scene := current_scene()
	apply_display()
	apply_render()
	apply_shadow(scene)
	apply_post_fx()
	apply_low_processor()
	apply_scene(scene)


## 场景相关的部分（环境、预算、角色）。建关之后要再跑一次。
##
## **为什么场景要显式传进来**：SceneTree 在新场景的 `_ready` 期间，`current_scene`
## 还是**上一张图**（Godot 是先 add_child 再改 current_scene）。
## 谁在新场景的 `_ready` 里调 apply_scene()，不传参就会把设置落到刚被换掉的那张图上。
## 调用方拿得到自己的场景根节点（self），就传进来。
static func apply_scene(scene_override: Node = null) -> void:
	apply_environment(scene_override)
	apply_budgets(scene_override)
	apply_actors(scene_override)


static func apply_display() -> void:
	var vp := root_viewport()
	if vp == null:
		return
	var scale := float(engine_value("resolution_scale"))
	vp.scaling_3d_scale = scale
	vp.scaling_3d_mode = int(engine_value("upscale_filter"))
	ProjectSettings.set_setting("rendering/scaling_3d/scale", scale)
	ProjectSettings.set_setting("rendering/scaling_3d/mode", int(engine_value("upscale_filter")))
	DisplayServer.window_set_vsync_mode(int(engine_value("vsync")))
	Engine.max_fps = int(engine_value("max_fps"))


static func apply_render() -> void:
	var vp := root_viewport()
	if vp == null:
		return
	var msaa := int(engine_value("msaa"))
	vp.msaa_3d = msaa
	ProjectSettings.set_setting("rendering/anti_aliasing/quality/msaa_3d", msaa)
	var taa := bool(value_of("taa", false))
	vp.use_taa = taa
	ProjectSettings.set_setting("rendering/anti_aliasing/quality/use_taa", taa)
	# FXAA：工程设置只对**新建**视口生效，运行期要自己写视口这一位。
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if bool(value_of("fxaa", false)) \
		else Viewport.SCREEN_SPACE_AA_DISABLED
	ProjectSettings.set_setting("rendering/anti_aliasing/quality/screen_space_aa",
		int(vp.screen_space_aa))
	# VRS：Viewport.vrs_mode = 关闭 / 纹理分级 / XR。
	# 4.7 的枚举只有这三档（实测 hint：Disabled,Texture,XR），
	# 所谓「几档」由 vrs_texture 的渐变决定，所以这里用引擎默认纹理。
	vp.vrs_mode = int(engine_value("vrs"))
	ProjectSettings.set_setting("rendering/vrs/vrs_mode", vp.vrs_mode)
	apply_anisotropy(int(engine_value("anisotropic")))


## 低处理器模式：让出 CPU 给别的程序。
## 4.7 的 OS.LowProcessorMode 枚举**没有**暴露给 GDScript（实测 ClassDB 里查不到），
## 只剩 set_low_processor_usage_mode(int)。实测：0 = 不进入低处理器模式，
## 1/2/3 都进入。这里取最温和的 1（进程优先级降一档），并把可观测的结果
## （is_in_low_processor_usage_mode）留给回归断言。
static func apply_low_processor() -> void:
	var on := bool(value_of("low_processor_mode", false))
	OS.set_low_processor_usage_mode(1 if on else 0)


## 各向异性：项目设置只对**新建**材质生效，场景里已有的材质要当场换。
## 只碰「带 mipmap 的线性过滤」这一类 —— 像素风与 UI 语义故意用 NEAREST/LINEAR 的不动。
static func apply_anisotropy(level: int) -> void:
	ProjectSettings.set_setting("rendering/textures/default_filters/anisotropic_filtering_level", level)
	var want := BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if level >= 2:
		want = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var scene := current_scene()
	if scene == null:
		return
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var node := mi as MeshInstance3D
		if node == null or node.mesh == null:
			continue
		for mat in materials_of(node):
			if mat == null:
				continue
			# 只碰 StandardMaterial3D / ORMMaterial3D 这类 BaseMaterial3D：
			# ShaderMaterial 没有 texture_filter 属性，硬读会报
			# "Invalid access to property or key 'texture_filter'"（跨图实测在别墅抓到的）。
			if not mat is BaseMaterial3D:
				continue
			if mat.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST \
					or mat.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR:
				continue
			mat.texture_filter = want


static func materials_of(node: MeshInstance3D) -> Array:
	var out: Array = []
	if node.material_override != null:
		out.append(node.material_override)
	for i in node.mesh.get_surface_count():
		var override: Material = node.get_surface_override_material(i)
		if override != null:
			out.append(override)
		var builtin: Material = node.mesh.surface_get_material(i)
		if builtin != null:
			out.append(builtin)
	return out


static func apply_shadow(scene_override: Node = null) -> void:
	var scene := scene_override if scene_override != null else current_scene()
	var vp := root_viewport()
	var atlas := int(engine_value("shadow_atlas"))
	if vp != null:
		vp.positional_shadow_atlas_size = atlas
	ProjectSettings.set_setting("rendering/lights_and_shadows/positional_shadow/atlas_size", atlas)
	_atlas_written = atlas
	var filter := int(engine_value("shadow_filter"))
	if filter == FOLLOW:
		filter = int(_baseline.get("positional_shadow_filter", 2))
	ProjectSettings.set_setting("rendering/lights_and_shadows/positional_shadow/soft_shadow_filter_quality", filter)
	RenderingServer.positional_soft_shadow_filter_set_quality(filter)
	_filter_written = filter
	var dfilter := int(engine_value("directional_shadow_filter"))
	if dfilter == FOLLOW:
		dfilter = int(_baseline.get("directional_shadow_filter", 2))
	ProjectSettings.set_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality", dfilter)
	RenderingServer.directional_soft_shadow_filter_set_quality(dfilter)
	RenderingServer.directional_shadow_atlas_set_size(int(engine_value("directional_shadow_size")), true)
	_apply_directional_shadow(scene)


## 阴影总开关里的**平行光**那一半。
## 点/聚光的投影是 shadow_budget 的活（预算归零就全灭）；
## 平行光不在那本账里（单级联，预算化=户外影子整体消失，shadow_budget 明确不碰它），
## 所以这一项亲自把月光影关掉，恢复时还回作者写的值（存在节点的 meta 里）。
static func _apply_directional_shadow(scene: Node) -> void:
	if scene == null:
		return
	for l in scene.find_children("*", "DirectionalLight3D", true, false):
		_apply_shadow_to_light(l as Light3D)


static func _apply_shadow_to_light(light: Light3D) -> void:
	if light == null:
		return
	var off := not bool(value_of("shadows_enabled", true))
	if off:
		if not light.has_meta(SHADOW_ORIG_META):
			light.set_meta(SHADOW_ORIG_META, light.shadow_enabled)
		light.shadow_enabled = false
	elif light.has_meta(SHADOW_ORIG_META):
		light.shadow_enabled = bool(light.get_meta(SHADOW_ORIG_META))
		light.remove_meta(SHADOW_ORIG_META)


static func apply_environment(scene_override: Node = null) -> void:
	var scene := scene_override if scene_override != null else current_scene()
	if scene == null:
		return
	var found := false
	for we in scene.find_children("*", "WorldEnvironment", true, false):
		found = true
		apply_environment_to(we as WorldEnvironment)
	if not found:
		_ensure_environment(scene)


## 这张图本来没有 WorldEnvironment（双环旅馆就没有）→ 环境项没有落点。
## 两条规矩：
##   1. **玩家没动过环境项就不补** —— 那张图今天长什么样，今天还长什么样（默认档逐字不变）。
##   2. 补出来的环境与「图里没有 WorldEnvironment」时的**引擎默认环境等价**：
##      背景走视口清屏色、环境光取背景色、反射取背景色、线性色调映射。
##      所以补一个节点不改变观感，只是让 SSAO/辉光/雾/色调映射这几项有了落点。
static func _ensure_environment(scene: Node) -> void:
	if _own_environment != null and is_instance_valid(_own_environment):
		if _own_environment.get_parent() == scene:
			apply_environment_to(_own_environment as WorldEnvironment)
			return
		_drop_own_environment()
	if not _env_touched():
		return
	var world := WorldEnvironment.new()
	world.name = "GraphicsSettingsEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.background_color = ProjectSettings.get_setting(
		"environment/defaults/default_clear_color", Color(0.03, 0.04, 0.06, 1))
	env.ambient_light_source = Environment.AMBIENT_SOURCE_BG
	env.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	world.environment = env
	scene.add_child(world)
	_own_environment = world
	apply_environment_to(world)


## 玩家动过环境项吗？（与出厂档「高」逐项比）
## 只动过「非环境组」的项不算 —— 那些项与有没有 WorldEnvironment 无关。
static func _env_touched() -> bool:
	var high := preset_by_id("high")
	var table := high["values"] as Dictionary
	for entry in SCHEMA:
		if String(entry["group"]) != "env":
			continue
		var key := String(entry["key"])
		if not table.has(key):
			continue
		if not is_equal_approx(float(value_of(key, 0)), float(table[key])):
			return true
	return false


static func _drop_own_environment() -> void:
	if _own_environment != null and is_instance_valid(_own_environment):
		_own_environment.queue_free()
	_own_environment = null


## 把环境效果落到**某一个** WorldEnvironment 上。
## 「跟随场景」= 回到作者写的值（基准在第一次见到这个环境时抓下）。
##
## 基准存在**节点自己的 meta** 里，不放在静态字典里：
## 静态字典要拿实例 id 当键，而 Godot 的实例 id 是**回收复用**的 ——
## 上一张图的环境被释放后，下一张图的环境很可能拿到同一个 id，
## 于是基准串台（实测：双环旅馆拿到了北仓的基准，色调映射显示 FILMIC）。
## 存在节点上，生命周期就跟着节点走，串不了台。
static func apply_environment_to(world: WorldEnvironment) -> void:
	if world == null or world.environment == null:
		return
	var env := world.environment
	if not world.has_meta(ENV_BASELINE_META):
		world.set_meta(ENV_BASELINE_META, capture_env(env))
	var base: Dictionary = world.get_meta(ENV_BASELINE_META)
	# SSAO
	env.ssao_enabled = bool(base["ssao_enabled"]) if is_follow("ssao") \
		else (int(engine_value("ssao")) == 1)
	# 辉光
	env.glow_enabled = bool(base["glow_enabled"]) if is_follow("glow") \
		else (int(engine_value("glow")) == 1)
	env.glow_intensity = float(base["glow_intensity"]) if is_follow("glow_intensity") \
		else float(engine_value("glow_intensity"))
	# 雾
	env.fog_enabled = bool(base["fog_enabled"]) if is_follow("fog") \
		else (int(engine_value("fog")) == 1)
	env.fog_density = float(base["fog_density"]) if is_follow("fog_density") \
		else float(engine_value("fog_density"))
	# 体积雾 / SSR：场景里没有就是没有，跟随也没地方跟
	env.volumetric_fog_enabled = bool(value_of("volumetric_fog", false))
	env.ssr_enabled = bool(value_of("ssr", false))
	env.tonemap_mode = int(base["tonemap_mode"]) if is_follow("tonemap") \
		else int(engine_value("tonemap"))


static func capture_env(env: Environment) -> Dictionary:
	return {
		"ssao_enabled": env.ssao_enabled,
		"glow_enabled": env.glow_enabled,
		"glow_intensity": env.glow_intensity,
		"fog_enabled": env.fog_enabled,
		"fog_density": env.fog_density,
		"tonemap_mode": env.tonemap_mode,
	}


## 这张图的作者值基准（环境项）—— 「跟随场景」回到的就是它。
## 跨图回归要拿它对账：切回「跟随场景」后环境必须逐字回到这份基准。
## 参数不写死类型：传进来一个已释放的对象时，写死类型会直接报 "previously freed"，
## 而这里要的是「拿不到就返回空字典」。
static func env_baseline_of(world: Variant) -> Dictionary:
	if world == null or not is_instance_valid(world):
		return {}
	if not world.has_meta(ENV_BASELINE_META):
		return {}
	return world.get_meta(ENV_BASELINE_META) as Dictionary


static func apply_budgets(scene_override: Node = null) -> void:
	var scene := scene_override if scene_override != null else current_scene()
	_apply_shadow_budget(scene)
	LightBudget.cutting = bool(value_of("light_budget", false))
	var lb_count: Variant = engine_value("light_budget_count")
	LightBudget.budget = LightBudget.BUDGET if lb_count == null or int(lb_count) == FOLLOW else int(lb_count)
	OcclusionCuller.enabled = bool(value_of("room_culling", false))
	# 引擎级遮挡剔除：--cull / --no-cull 是诊断开关，别抢。
	var vp := root_viewport()
	if vp != null and not ("--cull" in OS.get_cmdline_user_args()) \
			and not ("--no-cull" in OS.get_cmdline_user_args()):
		vp.use_occlusion_culling = bool(value_of("occlusion_culling", true))


## 阴影预算：作用范围是**整个当前场景**（节点自己扫 current_scene 的灯），所以节点挂哪儿都行。
##   * 地图自带（别墅外景 builder 会建一个）→ 用它的，参数照玩家的设置改；
##     同时把自己先前补的那个收掉，免得两个节点抢同一批灯。
##   * 地图没有 → 只有玩家**显式**设了上限才补一个；
##     「跟随场景」= 不补 = 这张图保持今天的样子（该图所有灯都投影）。
##
## 房间灯限流与房间剔除**不补节点**：这两个是地图自带机制，节点要么收集该场景的
## 房间数据（房间剔除），要么会跟图里「故意关着的灯」打架（灯限流会把停电变体
## 关掉的灯重新点亮）。地图没有就是没有，那张图上这两个开关不生效。
static func _apply_shadow_budget(scene: Node) -> void:
	var map_node := _find_by_script(scene, ShadowBudget)
	var follow := is_follow("shadow_casters")
	var explicit := int(engine_value("shadow_casters"))
	# 阴影总开关关掉 = 一盏都不投影（不管这一项在第几档）
	if not bool(value_of("shadows_enabled", true)):
		follow = false
		explicit = 0
	if map_node != null:
		_drop_own_shadow_budget()
		if not ("--no-shadow-budget" in OS.get_cmdline_user_args()):
			ShadowBudget.enabled = true
		# 跟随 = 还给节点它自己的默认（-1 → 节点常量 4），那正是这张图今天的样子
		ShadowBudget.budget_override = -1 if follow else explicit
		return
	if follow:
		_drop_own_shadow_budget()
		return
	# 自己补的那个节点必须**在这张图里**才算数：
	# 上一张图留下的、或者建关途中 current_scene() 还没切过来时留下的残骸，都不算。
	if _own_shadow_budget != null and is_instance_valid(_own_shadow_budget) \
			and _own_shadow_budget.get_parent() != scene:
		_drop_own_shadow_budget()
	if _own_shadow_budget == null or not is_instance_valid(_own_shadow_budget):
		_own_shadow_budget = ShadowBudget.new()
		_own_shadow_budget.name = "ShadowBudget设置层"
		if scene != null:
			scene.add_child(_own_shadow_budget)
	ShadowBudget.enabled = true
	ShadowBudget.budget_override = explicit


## 收掉设置层自己补的阴影预算节点。
## 先 set_process(false)：queue_free 要等到帧末才真正释放，这一帧里它还会
## 按 current_scene 再扫一遍灯、把投影开关拨一次 —— 那是别的图的灯。
static func _drop_own_shadow_budget() -> void:
	if _own_shadow_budget != null and is_instance_valid(_own_shadow_budget):
		_own_shadow_budget.set_process(false)
		_own_shadow_budget.queue_free()
	_own_shadow_budget = null


## 回归/排障用：设置层自己补的阴影预算节点现在挂在哪。
## 「没补」= 这张图自带预算节点，或者玩家停在「跟随场景」。
static func own_shadow_budget_state() -> Dictionary:
	if _own_shadow_budget == null or not is_instance_valid(_own_shadow_budget):
		return {"exists": false, "name": "", "parent": ""}
	var parent := _own_shadow_budget.get_parent()
	return {
		"exists": true,
		"name": String(_own_shadow_budget.name),
		"parent": String(parent.name) if parent != null else "<未进树>",
	}


## 当前场景里有没有**这个脚本**的节点（find_children 的 type 要传 "" 才匹配得到）。
## **设置层自己补的那个要排除**：它不是「地图自带」，当成自带的话，
## 下一轮 apply 会把它当成地图的节点收掉，然后不再补 —— 节点就没了
## （跨图实测：六张图都报「这张图没有阴影预算节点」）。
static func _find_by_script(scene: Node, script: GDScript) -> Node:
	if scene == null:
		return null
	for n in scene.find_children("*", "", true, false):
		if n == _own_shadow_budget:
			continue
		if n.get_script() == script:
			return n
	return null


static func apply_actors(scene_override: Node = null) -> void:
	UpdateBudget.lod_enabled = bool(value_of("actor_lod", true))
	UpdateBudget.far_interval = 1.0 / maxf(1.0, float(engine_value("actor_far_rate")))
	var scene := scene_override if scene_override != null else current_scene()
	if scene != null:
		apply_actor_visual_range_to_scene(scene)


# ============================================================
#  敌人视觉剔除（只藏外形，不碰判定）
# ============================================================

## 敌人视觉剔除距离。**只改 MeshInstance3D.visibility_range_end**：
## 骨骼、碰撞体、命中框、AI 一概不动 —— 弹道判定与命中判定逐位不变。
static func apply_actor_visual_range(meshes: Array) -> void:
	var end := 0.0
	var meta := meta_of("actor_visibility")
	if not meta.is_empty() and values.has("actor_visibility"):
		end = float(meta[clampi(int(values["actor_visibility"]), 0, meta.size() - 1)])
	for m in meshes:
		var mi := m as MeshInstance3D
		if mi != null:
			mi.visibility_range_end = end


## 场景里所有已建好的角色视觉都刷一遍（玩家改设置后调用）。
static func apply_actor_visual_range_to_scene(root: Node) -> void:
	if root == null:
		return
	for actor in root.find_children("SkinnedCharacter", "", true, false):
		var meshes: Variant = actor.get("meshes")
		if meshes is Array:
			apply_actor_visual_range(meshes as Array)


# ============================================================
#  后期处理（PostFX 读这里的值）
# ============================================================

static func apply_post_fx() -> void:
	PostFX.vignette_amount = float(engine_value("post_vignette"))
	PostFX.grain_amount = float(engine_value("post_grain"))


# ============================================================
#  基准与场景
# ============================================================

## 引擎/工程的出厂值。抓一次，之后「跟随项目」就回到这里，而不是回到别人改过的值。
static func capture_baseline() -> void:
	_baseline = {
		"positional_shadow_filter": int(ProjectSettings.get_setting(
			"rendering/lights_and_shadows/positional_shadow/soft_shadow_filter_quality", 2)),
		"directional_shadow_filter": int(ProjectSettings.get_setting(
			"rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality", 2)),
		"shadow_atlas": int(ProjectSettings.get_setting(
			"rendering/lights_and_shadows/positional_shadow/atlas_size", 4096)),
		"msaa": int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d", 2)),
		"anisotropic": int(ProjectSettings.get_setting(
			"rendering/textures/default_filters/anisotropic_filtering_level", 8)),
		"vsync": int(ProjectSettings.get_setting("display/window/vsync/vsync_mode", 1)),
		"max_fps": int(ProjectSettings.get_setting("application/run/max_fps", 0)),
	}


static func current_scene() -> Node:
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		return (loop as SceneTree).current_scene
	return null
