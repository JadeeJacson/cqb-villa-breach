extends Node3D
## 《零号频道》可运行入口：装配电视台（只建图，不刷敌人/人质/物证），
## 接上进程（HorrorProgression）/屏幕（HorrorScreens）/导演（HorrorDirector）三件套，
## 按玩家所在房间驱动 enter_room 事件。玩法真值在数据与三件套里，本脚本只做场景接线。
const Builder = preload("res://scripts/world/site/tv_station_mission_builder.gd")
const GunKit = preload("res://scripts/weapons/gun_kit.gd")
const PromptRow = preload("res://scripts/ui/prompt_row.gd")
const DATA_PATH := "res://data/horror/channel_zero.json"
const DOC_PATH := "res://data/horror/documents.json"
const LEVEL_PATH := "res://data/levels/tv_station/tv_station.level.json"
const LIGHT_FACTORS := {"normal": 1.0, "blackout": 0.05, "broadcast": 0.4}
## 灯具摆件种类（与 tv_station_mission_builder.LIGHT_FIXTURES 同表）：这些摆件的
## 自发光面板纳入灯光状态表——blackout 熄灭、其余状态点亮（M2 灯光做精）。
const LIGHT_FIXTURE_KINDS := ["ceiling_panel_light", "studio_light_hanging", "caged_lamp", "softbox_light"]
## broadcast 分组系数：全楼 0.4 / 2F 层 0.55 / 演播厅 0.85 且点光转红（ON AIR）。
const BROADCAST_F2_FACTOR := 0.55
const BROADCAST_STUDIO_FACTOR := 0.85

var director: HorrorDirector
var progression: HorrorProgression
var screens: HorrorScreens
var stalker: HorrorStalker
var current_room: String = ""
var lighting_state: String = "normal"
var last_subtitle: String = ""
var player: Player
var level_ready: bool = false
var build_error: String = ""
## 手电 flag：有玩家时每帧同步 Player.flashlight_on（玩家自带真手电，见 player.gd），
## mode 的这个值只作无玩家时的回落与测试注入口。
var flashlight_on: bool = true
var horror_difficulty: String = "normal"
## horror 出生配装覆盖：开局无枪（见 _apply_unarmed_start 的能力边界），pickup p17 后置位。
var unarmed: bool = true
var has_pistol: bool = false
var has_shotgun: bool = false
## 资源计数（horror 侧账，存档回滚的最小实现，设计 3.5）：手枪 spare 发数 / 霰弹发数。
var ammo_count: int = 0
var shotgun_ammo: int = 0
## 武器授予接缝（M2 适配层保留）：默认空 = 走 grant_weapon 内置的真授予
## （账 → WeaponManager 真枪同步，M2.5）；外部注入 Callable 可整段覆盖授予动作。
var weapon_grant_handler: Callable
## 存档点快照（抓获回滚）：{room, pos, achieved, ammo, has_pistol, has_shotgun}。
var checkpoint: Dictionary = {}
var caught_count: int = 0
var caught_overlay_alpha: float = 0.0
## 真交互（M2 第一批）：准星指向的交互点与屏幕提示。
var prompt_text: String = ""
var prompt_visible: bool = false
## 当前章节（M3）：由导演已完成章节推导，只进不退；存档/章门槛/继续文案共用。
var current_chapter: String = "prologue"
## 结局（M3）："" 未通关 / "cut" 切断 / "carry" 播出。落盘见 HorrorSave。
var ending: String = ""
## 结局后主播永不再生（cut 的「消散永不再生」在 carry 侧同样成立：
## 它已在演播厅坐下，不再巡猎）。
var stalker_banned: bool = false
## 镜面人影（M3）：化妆间镜面摆件短暂换静电人影贴图的计时状态。
var mirror_figure_on: bool = false
## 设置（M4，HorrorSettings 独立文件 user://channel_zero_settings.json）：
## 启动读入、开场面板改动即写回。难度只经 horror_difficulty 映射主播冷却。
var settings: Dictionary = {}
var subtitles_enabled: bool = true
var guide_enabled: bool = true
var static_strength: String = "standard"
var volume_cap_db: float = -6.0
var no_herald_mode: bool = false
## 遭遇计数（巡猎开始次数）：无预告模式的测试与后续配比复核共用。
var encounter_count: int = 0
## 最近一次 sound 事件的播放账（id/keys/实际音量），测试断言音量钳制读它。
var last_sound: Dictionary = {}
## 开场门（M4）：以主场景身份运行时先停在警告卡/开始面板，玩家点「开始
## 值班」或任一章节按钮才放行；测试/捕获以子节点实例化时不设门。
var start_gate_active: bool = false

var _no_herald_timer: float = -1.0
var _no_herald_room: String = ""
var _prev_stalker_state: String = ""
var _overlay_dim: ColorRect
var _warning_panel: PanelContainer
var _start_panel: PanelContainer
var _chapter_box: VBoxContainer
var _diff_buttons: Dictionary = {}
var _opt_subtitles_btn: Button
var _opt_guide_btn: Button
var _opt_static_btn: Button
var _opt_volume_btn: Button
var _opt_noherald_btn: Button

var _chapter_order: Array = []
var _save_rooms: Array = []
var _lighting_lock: bool = false
var _figures: Dictionary = {}
var _mannequin_count: int = 0
var _mirror_meshes: Array = []
var _mirror_quads: Array = []
var _mirror_mat: StandardMaterial3D
var _mirror_timer: float = 0.0

var _data: Dictionary = {}
var _claimed_heralds: Array = []

var _rooms: Array = []
var _floors: Array = []
var _light_base: Dictionary = {}
var _light_base_color: Dictionary = {}
var _fixture_meshes: Array = []
var fixtures_emissive_on: bool = true
var _fixture_dark_mat: StandardMaterial3D
var _interactables: Array = []
var _consumed_interact: Dictionary = {}
var _aimed_now: Dictionary = {}
var _hero_cards: Dictionary = {}
var _room_labels: Dictionary = {}
## 交互提示：与主 HUD 同一个控件（scripts/ui/prompt_row.gd），键帽样式只有一份。
var _prompt_row: Control
var _subtitle_label: Label
var _caught_rect: TextureRect
## 节目单引导（M5 收口）：data.objectives 表 → 当前该去哪。纯呈现层——
## 不改事件链/门禁，只把既有 spine 折叠成一行「今晚节目单」。
var _objectives: Array = []
var _guide_box: PanelContainer
var _guide_title: Label
var _guide_main: Label
var _guide_next: Label
var _guide_flash: float = 0.0
## 值班装备卡（M5 收口）：已授予武器 + 弹匣/备弹读数 + 切枪提示。
## 恐怖模式没有主线 HUD（弹药是全程稀缺资源，必须能看见）。
var _equip_box: PanelContainer
var _equip_title: Label
var _equip_rows: Array = []
## 无枪期手持手电（M5 补丁）：FpsDirector 装配即点亮步枪视图，无枪期改端手电。
var _torch: HorrorFlashlightHand
## 房间门牌（M5 补丁二）：门洞旁的房名牌（room_plaques.gd），玩家靠它认门。
var _plaques: Array = []
## 表现力轮（M5）：屏幕雪花面 / 纸张 / 监控馈源 / 枪械展示 / 假镜面。
var _screen_fx: Array = []          # [{mat, room, screen, last_state}]
var _papers: Array = []             # [{id, doc, node, label}]
var _paper_textures: Dictionary = {}
var _paper_title_text: Dictionary = {}
var _paper_open: bool = false
var _paper_dim: ColorRect
var _paper_rect: TextureRect
var _paper_title: Label
var _paper_hint: Label
var _feeds: Array = []              # HorrorCctvFeed（走廊×3 + 大厅）
var _feed_quads: Array = []         # [{mat, feed_idx}]
var _gun_displays: Dictionary = {}  # id → {node, pickup_id}
var _mirror_glass_mat: StandardMaterial3D

func _ready() -> void:
	_setup()

func _setup() -> void:
	var data := _load_json(DATA_PATH)
	_data = data
	_load_level_rooms()
	if not data.is_empty():
		progression = HorrorProgression.new(data)
		screens = HorrorScreens.new(data)
		director = HorrorDirector.new(data, progression, screens)
		# 设置先于一切系统读入：难度决定主播初始冷却、无预告决定 screens
		# 是否压预告，都要在主播/事件跑起来之前落位。
		settings = HorrorSettings.load_settings()
		_apply_settings_to_vars()
		screens.heralds_suppressed = no_herald_mode
		director.action_sink = Callable(self, "_on_director_action")
		_interactables = data.get("interactables", [])
		_save_rooms = data.get("save_rooms", [])
		for row in data.get("chapters", []):
			if row is Dictionary:
				_chapter_order.append(String(row.get("id", "")))
	var initialized: Dictionary = await Builder.initialize(self)
	if not bool(initialized.get("ok", false)):
		build_error = String(initialized.get("error", "builder_failed"))
		push_warning("[CHANNELZERO] build failed: " + build_error)
		return
	player = Player.new()
	player.position = Builder.get_player_entry_for(self)
	add_child(player)
	_apply_unarmed_start()
	_setup_stalker(data)
	_setup_fixtures()
	_setup_mirrors()
	_setup_hero_cards()
	_setup_plaques()
	_setup_screen_fx()
	_setup_cctv()
	_setup_gun_displays()
	_setup_ui()
	await _setup_papers()
	await _settle_props()   # 物理同步一帧后把枪/纸贴到真实台面（修漂浮）
	# 存档恢复（M3）：只有主菜单立过「继续」一次性意图时才读盘恢复；
	# 直接跑场景/测试一律新开局，不被旧存档污染。
	var restored := false
	if HorrorSave.consume_continue_request():
		var prog := HorrorSave.progress_of(HorrorSave.read_save())
		if not prog.is_empty():
			_restore_progress(prog)
			restored = true
	if not restored:
		capture_checkpoint("street")
	# 恢复可能改了难度/act4（读盘难度与面板设置以恢复值为准），主播冷却在此
	# 统一对齐一次（act4 下限/无预告补偿都在 stalker_cooldown_target 里收口）。
	apply_difficulty()
	_apply_static_strength()
	level_ready = true
	print("[CHANNELZERO] level ready, entry=", player.position)
	call_deferred("_maybe_activate_start_gate")


# ============================================================
#  设置（M4）：HorrorSettings 文件 ↔ 运行时。每个 setter 同步三处——
#  本类变量、settings 字典（写回文件）、运行时落点（主播冷却/字幕
#  可见性/静电强度/screens 压预告）。reload_settings 是整表重读入口
#  （启动与测试用），面板按钮走单个 setter。
# ============================================================

func _apply_settings_to_vars() -> void:
	var tiers: Dictionary = (_data.get("meta", {}) as Dictionary).get("stalker_cooldown_sec", {})
	var d := String(settings.get("difficulty", "normal"))
	if tiers.has(d):
		horror_difficulty = d
	subtitles_enabled = bool(settings.get("subtitles", true))
	guide_enabled = bool(settings.get("guide", true))
	static_strength = String(settings.get("static_strength", "standard"))
	volume_cap_db = float(settings.get("volume_cap_db", -6.0))
	no_herald_mode = bool(settings.get("no_herald", false))


func reload_settings() -> void:
	settings = HorrorSettings.load_settings()
	_apply_settings_to_vars()
	if screens != null:
		screens.heralds_suppressed = no_herald_mode
	apply_difficulty()
	_apply_static_strength()
	_push_subtitle_label()


func _save_settings() -> void:
	settings["difficulty"] = horror_difficulty
	settings["subtitles"] = subtitles_enabled
	settings["guide"] = guide_enabled
	settings["static_strength"] = static_strength
	settings["volume_cap_db"] = volume_cap_db
	settings["no_herald"] = no_herald_mode
	HorrorSettings.save_settings(settings)


## 主播冷却的唯一真源：无预告模式取三档上限（没有预告预警，用更长的
## 冷却补难度）；act4（节目接管）取三档下限（M3 既定口径）；其余按难度档。
func stalker_cooldown_target() -> float:
	var tiers: Dictionary = (_data.get("meta", {}) as Dictionary).get("stalker_cooldown_sec", {})
	if tiers.is_empty():
		return 45.0
	if no_herald_mode:
		var hi := -1.0
		for k in tiers.keys():
			hi = maxf(hi, float(tiers[k]))
		return hi
	if progression != null and progression.act4_mode():
		var lo := -1.0
		for k in tiers.keys():
			lo = float(tiers[k]) if lo < 0.0 else minf(lo, float(tiers[k]))
		return lo
	return float(tiers.get(horror_difficulty, 45.0))


func apply_difficulty() -> void:
	if stalker != null:
		stalker.cooldown_sec = stalker_cooldown_target()


## 难度只改主播冷却一个数（设计纪律：不动伤害/弹药/遭遇数）。
func set_difficulty(key: String) -> void:
	var tiers: Dictionary = (_data.get("meta", {}) as Dictionary).get("stalker_cooldown_sec", {})
	if not tiers.has(key):
		return
	horror_difficulty = key
	_save_settings()
	apply_difficulty()


func set_subtitles(on: bool) -> void:
	subtitles_enabled = on
	_save_settings()
	_push_subtitle_label()


func set_guide(on: bool) -> void:
	guide_enabled = on
	_save_settings()
	_push_guide_label()


func set_static_strength(strength: String) -> void:
	if strength != "standard" and strength != "low":
		return
	static_strength = strength
	_save_settings()
	_apply_static_strength()


func set_volume_cap_db(db: float) -> void:
	volume_cap_db = db
	_save_settings()


func set_no_herald(on: bool) -> void:
	no_herald_mode = on
	_save_settings()
	if screens != null:
		screens.heralds_suppressed = on
	apply_difficulty()


func warning_required() -> bool:
	return not bool(settings.get("photo_ack", false))


func acknowledge_photosensitivity() -> void:
	settings["photo_ack"] = true
	HorrorSettings.save_settings(settings)


## 静电强度系数：标准 1.0 / 低 0.45。英雄屏卡、主播消散、抓获覆膜、
## 镜面人影的静电强度都读它——只收演出，不管规则（凝滞/消散阈值不动）。
func static_fx_scale() -> float:
	return 0.45 if static_strength == "low" else 1.0


func _apply_static_strength() -> void:
	if stalker != null:
		stalker.fx_static_scale = static_fx_scale()
	if _mirror_mat != null:
		_mirror_mat.emission_energy_multiplier = 0.8 * static_fx_scale()
	# 雪花量跟无障碍档：清 last_state 让屏幕面按新档重落 uniform。
	for row in _screen_fx:
		row["last_state"] = ""


# ============================================================
#  章节选择（M4）：解锁规则——通关过（本局 ending 或存档 ending 非空）
#  全章可选；否则只到已到达过的最高章（本局当前章与存档 progress 章
#  取高）。开局资源走 data.chapter_start_kits（该章起始应有量：此前
#  章节进程键全达成、弹药按分章账累计、此前点位全标记已消费），
#  经 _restore_progress 同一条恢复路径生效，不新开后门。
# ============================================================

func chapter_kit(chapter: String) -> Dictionary:
	for row in _data.get("chapter_start_kits", []):
		if row is Dictionary and String(row.get("chapter", "")) == chapter:
			return row
	return {}


func chapter_title(chapter: String) -> String:
	for row in _data.get("chapters", []):
		if row is Dictionary and String(row.get("id", "")) == chapter:
			return String(row.get("title", chapter))
	return chapter


func available_chapters() -> Array:
	if ending != "" or HorrorSave.ending_of(HorrorSave.read_save()) != "":
		return _chapter_order.duplicate()
	var top := _chapter_order.find(current_chapter)
	var prog := HorrorSave.progress_of(HorrorSave.read_save())
	if not prog.is_empty():
		top = maxi(top, _chapter_order.find(String(prog.get("chapter", "prologue"))))
	return _chapter_order.slice(0, top + 1)


func start_at_chapter(chapter: String) -> bool:
	if ending != "" or director == null or progression == null:
		return false
	if not available_chapters().has(chapter):
		return false
	var kit := chapter_kit(chapter)
	if kit.is_empty():
		return false
	var room := String(kit.get("start_room", ""))
	var at := Builder.get_player_entry_for(self) if room == "street" else _room_center(room)
	if not at.is_finite():
		return false
	for key in _figures.keys():
		_despawn_figure(key)
	if stalker != null:
		stalker.reset_to_dormant()
	_no_herald_timer = -1.0
	var prog := {
		"chapter": chapter, "room": room, "pos": [at.x, at.y, at.z],
		"achieved": kit.get("achieved", []), "act4": bool(kit.get("act4", false)),
		"ammo": int(kit.get("ammo", 0)), "shotgun_ammo": int(kit.get("shotgun_ammo", 0)),
		"has_pistol": bool(kit.get("has_pistol", false)), "has_shotgun": bool(kit.get("has_shotgun", false)),
		"difficulty": horror_difficulty, "consumed": kit.get("consumed", []),
	}
	_restore_progress(prog)
	# 选章开局同样落盘：退出重进可从这章继续（与存档点同一份 progress）。
	HorrorSave.store_progress(_progress_dict(room, at))
	print("[CHANNELZERO] chapter select: ", chapter, " @ ", room)
	return true

## 主播接线：依赖全部以 ctx 注入（导航走 SiteLevel.nav_path、房间/楼层/中心点走本类
## 对 level.json 的读法、gaze 在本类按玩家相机+真手电判定），状态机本体不碰场景细节。
func _setup_stalker(data: Dictionary) -> void:
	if data.is_empty():
		return
	var state: Dictionary = Builder.state(self)
	var level: Object = state.get("level", null)
	var meta: Dictionary = data.get("meta", {})
	var cooldowns: Dictionary = meta.get("stalker_cooldown_sec", {})
	stalker = HorrorStalker.new()
	stalker.name = "Stalker"
	add_child(stalker)
	stalker.setup({
		"cfg": data.get("stalker", {}),
		"cooldown_sec": float(cooldowns.get(horror_difficulty, 45.0)),
		"screens": screens,
		"progression": progression,
		"player": player,
		"screens_data": data.get("screens", []),
		"nav_path": Callable(level, "nav_path") if level != null else Callable(),
		"nav_snap": Callable(self, "_nav_snap"),
		"caught": Callable(self, "_on_stalker_caught"),
		"gaze": Callable(self, "_stalker_gaze"),
		"room_at": Callable(self, "_room_at"),
		"room_center": Callable(self, "_room_center"),
		"floor_of_room": Callable(self, "_floor_of_room"),
	})
	# 命中接线（M2.5）：主线 Weapon 每发弹丸的最终落点经 EventBus.shot_landed
	# 广播（weapon.gd 注明只在玩家武器路径发）；落点归因在 _on_shot_landed。
	if not EventBus.shot_landed.is_connected(_on_shot_landed):
		EventBus.shot_landed.connect(_on_shot_landed)


## 命中归因：用真弹丸的真实落点判「打中主播」——不另算射线，散布/穿透/遮挡
## 全部沿用主线弹道结论。主播身上的受击 Area（Hitboxes.LAYER）会让弹丸停在
## 体表，落点天然贴身；判据 = 落点落在主播身体圆柱内（以脚下为原点，
## 半径 0.5、高 0..2.05）。霰弹逐丸广播、逐丸计数：近距离一发多丸命中
## 自然凑满消散阈值，与设计「1 发 M870 近距离消散」同义。
func _on_shot_landed(at: Vector3, _normal: Vector3) -> void:
	if stalker == null or not is_instance_valid(stalker):
		return
	if stalker.state != HorrorStalker.HUNTING and stalker.state != HorrorStalker.FROZEN:
		return
	var local := at - stalker.global_position
	if local.y < -0.1 or local.y > 2.05:
		return
	if Vector2(local.x, local.z).length() > 0.5:
		return
	stalker.register_hit()

## horror 出生配装覆盖（M2.5 起走 WeaponManager 正式 API，方案见
## docs/CHANNEL-ZERO-CLOSEOUT.md#channel-zero-m2 主线协调节）：四类槽位全禁用（切枪被拒、持枪不开火、
## 刀不算装备）+ 全槽视图隐藏 + 弹匣/备弹清零，开局即无枪可打。
## M1 的逐帧压制已删——禁用位是状态而非每帧覆盖，授予时逐类放开即可。
func _apply_unarmed_start() -> void:
	unarmed = true
	if player == null or player.weapon_mgr == null:
		return
	var wm := player.weapon_mgr
	for kind in ["pistol", "rifle", "shotgun", "knife"]:
		wm.set_slot_enabled(kind, false)
	for w in wm.weapons:
		w.visible = false
		w.ammo_in_mag = 0
		w.mags.clear()
	_refresh_unarmed_view()


## 无枪期手持手电（M5）：`w.visible=false` 只藏旧路径 Weapon 节点，FpsDirector
## 的手臂+枪视图在 setup 时就被 _enter 点亮了——无枪期把 holder 下全部枪件
## 收起、换程序化手持手电（flashlight_hand.gd）；持枪后只收手电，真视图由
## 切枪机构（_commit_switch→on_weapon_changed→_enter）自己点亮——本函数绝不
## 代它亮视图（多枪视图同亮就是事故），只做减法。
func _refresh_unarmed_view() -> void:
	if player == null or not is_instance_valid(player) or player.weapon_mgr == null:
		return
	var wm := player.weapon_mgr
	if wm.vm == null:
		return
	unarmed = not has_pistol and not has_shotgun
	if _torch == null and unarmed:
		_torch = HorrorFlashlightHand.new()
		wm.vm.holder.add_child(_torch)
	if _torch != null:
		_torch.visible = unarmed
		_torch.set_on(flashlight_on)
		if not unarmed:
			return
	for child in wm.vm.holder.get_children():
		if child == _torch:
			continue
		if child is Node3D:
			(child as Node3D).visible = false


## 手持状态（测试直读）：{torch: 手电在手, gun_views: 可见枪件数}。
func handheld_state() -> Dictionary:
	var guns := 0
	var torch := _torch != null and _torch.visible
	if player != null and is_instance_valid(player) and player.weapon_mgr != null and player.weapon_mgr.vm != null:
		for child in player.weapon_mgr.vm.holder.get_children():
			if child != _torch and child is Node3D and (child as Node3D).visible:
				guns += 1
	return {"torch": torch, "gun_views": guns}

## 测试/调试驱动口：直接给主播下预告（走 stalker 自己的 submit_herald 路径）。
func debug_force_herald(room: String) -> bool:
	if stalker == null:
		return false
	return stalker.start_herald(room)

## gaze 判定：手电开（玩家真手电状态）且主播在相机前向锥角内、距离内。
func _stalker_gaze() -> bool:
	if stalker == null or player == null or not is_instance_valid(player) or player.cam == null:
		return false
	flashlight_on = player.flashlight_on
	if not flashlight_on:
		return false
	var cam := player.cam
	var origin := cam.global_position
	var target := stalker.global_position + Vector3(0.0, 1.6, 0.0)
	var to := target - origin
	if to.length() > stalker.gaze_max_dist or to.length() < 0.01:
		return false
	var forward := -cam.global_transform.basis.z
	if rad_to_deg(forward.angle_to(to.normalized())) >= stalker.gaze_cone_deg:
		return false
	# 遮挡（M2 修正 M1 捕获发现）：视线被世界几何挡住就不算「看着它」——隔墙凝滞作废。
	# 碰撞层 1 = site 静态几何（site_level_builder 的 LAYER_STATIC）；玩家在层 2、
	# 主播无碰撞体，都不会自挡。关着的门挡视线是正确行为（门体在静态/门层被命中即挡）。
	return not gaze_line_blocked(origin, target)


## 相机→目标点的视线遮挡查询（只取世界几何层 1）。测试可直接调用做正反证。
func gaze_line_blocked(from: Vector3, to: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return not space.intersect_ray(query).is_empty()


## 导航最近点吸附（主播出生贴网格用，注入 stalker 的 ctx.nav_snap）。
func _nav_snap(at: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, at)


## 主播抓获回调（状态机已回 DORMANT）：全屏静电占位 + 回存档点 + 资源回滚。
func _on_stalker_caught() -> void:
	apply_caught()

## 房间中心点（bounds 中心 + 楼层标高）；未知房返回非有限值，调用方据此跳过。
func _room_center(room: String) -> Vector3:
	for row in _rooms:
		if not (row is Dictionary) or String(row.get("id", "")) != room:
			continue
		var b: Array = row.get("bounds", [])
		if b.size() != 4:
			return Vector3.INF
		var elev := 0.0
		for f in _floors:
			if f is Dictionary and String(f.get("id", "")) == String(row.get("floor", "")):
				elev = float(f.get("elevation", 0.0))
		return Vector3((float(b[0]) + float(b[1])) * 0.5, elev, (float(b[2]) + float(b[3])) * 0.5)
	return Vector3.INF

func _floor_of_room(room: String) -> String:
	for row in _rooms:
		if row is Dictionary and String(row.get("id", "")) == room:
			return String(row.get("floor", ""))
	return ""

## 导演提交的预告里 figure=="anchor" 的是真实预告（主播意图），由主播认领；
## figure=="player_self"（ev_p_midnight）是玩家自己的未来影像，不生成实体。
## 主播自己 start_herald 的预告带 stalker 标记，已是 HERALDED，不重复认领。
func _claim_director_heralds() -> void:
	if screens == null or stalker == null or stalker_banned:
		return
	for item in screens.pending():
		if not (item is Dictionary):
			continue
		var payload: Variant = item.get("payload", {})
		if not (payload is Dictionary) or String(payload.get("figure", "")) != "anchor":
			continue
		if payload.has("stalker") or bool(payload.get("fake", false)):
			# stalker 标记 = 主播自提的预告，不重复认领；fake = 假预告（信号撒谎，
			# 设计第三章规则 3）：照常在屏幕上播，但主播永不认领、到期不生成。
			continue
		var sig := String(item.get("room", "")) + "|" + str(float(item.get("due", 0.0)))
		if _claimed_heralds.has(sig):
			continue
		_claimed_heralds.append(sig)
		stalker.adopt_herald(String(item.get("room", "")))

func _load_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}

func _load_level_rooms() -> void:
	var level := _load_json(LEVEL_PATH)
	_rooms = level.get("rooms", [])
	_floors = level.get("floors", [])
	_room_labels.clear()
	for row in _rooms:
		if row is Dictionary:
			_room_labels[String(row.get("id", ""))] = String(row.get("label", ""))

func _physics_process(delta: float) -> void:
	if not level_ready or director == null:
		return
	if start_gate_active:
		return  # 开场门未放行：全场静止（玩家物理已单独停，见 _maybe_activate_start_gate）
	if player == null or not is_instance_valid(player):
		return
	flashlight_on = player.flashlight_on
	if _torch != null:
		_torch.set_on(flashlight_on)
	var room := _room_at(player.global_position)
	if room != "" and room != current_room:
		current_room = room
		director.enter_room(room)
		# 存档点（设计 3.5）：楼梯间（主播禁区，天然安全点）+ 数据 save_rooms
		# 指定的休息点（M3：编务办公室=3F 章中第二存档点），进点即刷新快照。
		if (room.begins_with("stairwell") or _save_rooms.has(room)) and String(checkpoint.get("room", "")) != room:
			capture_checkpoint(room)
	elif room == "" and current_room != "":
		# 楼层判定落空（楼梯中段等）时不清空，避免在边界反复重触发。
		pass
	_track_chapter()
	_update_figures()
	_update_interact_prompt()
	_update_guide()
	_update_equipment_card()
	_update_screen_fx()
	_update_cctv()
	_update_gun_displays()
	update_hero_cards()
	_update_hero_feeds()
	if no_herald_mode:
		_poll_no_herald(delta)
	else:
		_claim_director_heralds()
	# 预告时钟由导演推进；到期交付里 figure=="anchor" 且正是主播在等的那条 → 实体生成。
	var due := director.advance(delta)
	if stalker != null:
		for item in due:
			if not (item is Dictionary):
				continue
			var payload: Variant = item.get("payload", {})
			if payload is Dictionary and String(payload.get("figure", "")) == "anchor" \
					and stalker.state == HorrorStalker.HERALDED \
					and stalker.target_room == String(item.get("room", "")):
				stalker.on_herald_due()
		stalker.tick(delta)
		if _prev_stalker_state != HorrorStalker.HUNTING and stalker.state == HorrorStalker.HUNTING:
			encounter_count += 1
		_prev_stalker_state = stalker.state


## 无预告模式（M4）：screens 已把预告提交压进 suppressed 列表（不上屏、
## 英雄屏卡不切预告态）；这里取走真实预告（figure=anchor、非假预告），
## 改按补偿冷却（stalker_cooldown_target 的上限档）排一次直接生成——
## 没有 7 秒未来画面，代价是它出现得更没征兆，所以冷却给足。
func _poll_no_herald(delta: float) -> void:
	if screens != null:
		for item in screens.take_suppressed():
			if not (item is Dictionary):
				continue
			var payload: Variant = item.get("payload", {})
			if not (payload is Dictionary):
				continue
			if String(payload.get("figure", "")) != "anchor" or bool(payload.get("fake", false)):
				continue
			_no_herald_room = String(item.get("room", ""))
			if _no_herald_timer < 0.0:
				_no_herald_timer = stalker_cooldown_target()
	if _no_herald_timer >= 0.0:
		_no_herald_timer -= delta
		if _no_herald_timer <= 0.0:
			_no_herald_timer = -1.0
			if stalker != null and not stalker_banned:
				var st := stalker.state
				if st == HorrorStalker.DORMANT or st == HorrorStalker.HERALDED:
					if not stalker.spawn_now(_no_herald_room):
						_no_herald_timer = 5.0  # 无合格出生房：5 秒后重试，不丢这场遭遇


## 无预告生成计时余量（测试/调试读）：<0 = 未排期。
func no_herald_timer_left() -> float:
	return _no_herald_timer

## 先定楼层（y 最接近的 elevation 且差 <1.7），再在该层 rooms 里做点内判定。
## level.json 的 bounds 是 [x_min, x_max, z_min, z_max]（与 Builder 的读法一致）。
func _room_at(at: Vector3) -> String:
	var best_floor := ""
	var best_diff := 1.7
	for row in _floors:
		if not (row is Dictionary):
			continue
		var diff := absf(at.y - float(row.get("elevation", 0.0)))
		if diff < best_diff:
			best_diff = diff
			best_floor = String(row.get("id", ""))
	if best_floor == "":
		return ""
	for row in _rooms:
		if not (row is Dictionary):
			continue
		if String(row.get("floor", "")) != best_floor:
			continue
		var b: Array = row.get("bounds", [])
		if b.size() != 4:
			continue
		if at.x >= float(b[0]) and at.x <= float(b[1]) and at.z >= float(b[2]) and at.z <= float(b[3]):
			return String(row.get("id", ""))
	return ""

func interact(key: String) -> Array:
	if director == null:
		return []
	return director.notify("interact", key)

func pickup(key: String, amount: int = 0) -> Array:
	if director == null:
		return []
	if key == "p17" or key == "m870":
		grant_weapon(key)
	elif key == "pistol_ammo":
		add_pistol_ammo(amount if amount > 0 else 12)
	elif key == "shotgun_ammo":
		add_shotgun_ammo(amount if amount > 0 else 4)
	return director.notify("pickup", key)


## 武器授予（M2.5 真授予）：账先落 horror 侧（p17 首次 +12 发 / m870 首次 +4 发，
## 与 M1/M2 同口径），再把账同步进 WeaponManager 的真枪（_sync_weapon_state），
## 最后切到刚授予的枪。weapon_grant_handler 仍可由外部注入覆盖整个授予动作
## （M2 适配层接缝保留）；注入时 handler 自理账与同步，本函数直接转交。
func grant_weapon(id: String) -> void:
	if weapon_grant_handler.is_valid():
		weapon_grant_handler.call(id)
		return
	match id:
		"p17":
			if not has_pistol:
				ammo_count += 12  # 第一章配给（设计 3.5 分章账）
			has_pistol = true
		"m870":
			if not has_shotgun:
				shotgun_ammo += 4
			has_shotgun = true
		_:
			return
	unarmed = false
	_sync_weapon_state()
	_switch_to_weapon(id)


## 弹药补给（对齐口径同 _sync_weapon_state：账上加数 → 同步进真枪）。
## 当前数据表尚无弹药拾取点位（45 发是数据层总账），事件表落点时直调本函数；
## pickup("pistol_ammo") 无 amount 时按 p17 本体配给同额（12）走。
func add_pistol_ammo(n: int) -> void:
	if n <= 0:
		return
	ammo_count += n
	if has_pistol:
		_sync_weapon_state()


func add_shotgun_ammo(n: int) -> void:
	if n <= 0:
		return
	shotgun_ammo += n
	if has_shotgun:
		_sync_weapon_state()


## 对齐口径（horror 账 ↔ 真枪）：账上发数恒等于真枪 (ammo_in_mag + 全部备匣发数)。
## 同步方向永远是账 → 枪：授予/补给/抓获回滚改完账后调本函数把枪重写成账面状态——
## 持有：启用该槽、匣内优先装满、余数按满匣拆备匣；未持有：禁用该槽并清空该枪弹药，
## 若正持着它则收起视图（禁用位保证它切不回来、打不响）。
func _sync_weapon_state() -> void:
	if player == null or not is_instance_valid(player) or player.weapon_mgr == null:
		return
	_sync_one_weapon("p17", "pistol", has_pistol, ammo_count)
	_sync_one_weapon("m870", "shotgun", has_shotgun, shotgun_ammo)
	_refresh_unarmed_view()


func _sync_one_weapon(id: String, kind: String, owned: bool, total_rounds: int) -> void:
	var wm := player.weapon_mgr
	var idx := _weapon_index(id)
	if owned:
		if idx < 0:
			idx = wm.grant_weapon(id, [])
		if idx < 0:
			return
		wm.set_slot_enabled(kind, true)
		var w := wm.weapons[idx]
		var in_mag := mini(total_rounds, w.data.mag_size)
		w.ammo_in_mag = in_mag
		w.mags.clear()
		var rest := total_rounds - in_mag
		while rest > 0:
			var chunk := mini(rest, w.data.mag_size)
			w.mags.append(chunk)
			rest -= chunk
	else:
		wm.set_slot_enabled(kind, false)
		if idx >= 0:
			var w := wm.weapons[idx]
			w.ammo_in_mag = 0
			w.mags.clear()
			if wm.current_index == idx:
				w.visible = false


func _weapon_index(id: String) -> int:
	if player == null or not is_instance_valid(player) or player.weapon_mgr == null:
		return -1
	var wm := player.weapon_mgr
	for i in wm.weapons.size():
		if wm.weapons[i].data != null and String(wm.weapons[i].data.id) == id:
			return i
	return -1


func _switch_to_weapon(id: String) -> void:
	var idx := _weapon_index(id)
	if idx >= 0 and player != null and is_instance_valid(player) and player.weapon_mgr != null:
		player.weapon_mgr._switch_to(idx)

## 灯光三态（M2 做精）：按组落——全楼系数 + 楼层组系数 + 演播厅红调，
## 叠加灯具摆件自发光开关（blackout 熄灭灯板，只剩屏幕类自发光与手电）。
## 系数乘在每盏灯的初始能量/颜色上（首次调用时逐灯记录，防重复相乘/叠色）。
func apply_lighting_state(state: String) -> void:
	if _lighting_lock:
		return  # 结局收束后灯光定格（cut 的全楼断电 / carry 的全楼直播），不再响应事件
	lighting_state = state
	for light in _collect_lights(self):
		var key: int = light.get_instance_id()
		if not _light_base.has(key):
			_light_base[key] = light.light_energy
			_light_base_color[key] = light.light_color
		var room := String(light.name).trim_prefix("room_light_")
		var factor := float(LIGHT_FACTORS.get(state, 1.0))
		var color: Color = _light_base_color[key]
		if state == "broadcast":
			if _floor_of_room(room) == "f2":
				factor = BROADCAST_F2_FACTOR
			if room == "studio":
				factor = BROADCAST_STUDIO_FACTOR
				color = Color(1.0, 0.22, 0.16)  # ON AIR 红：只染演播厅的点光
		light.light_energy = float(_light_base[key]) * factor
		light.light_color = color
	_set_fixtures_emissive(state != "blackout")


## 抽样查询（测试/调试）：某房间的代表点光当前能量与颜色。
func room_light_sample(room: String) -> Dictionary:
	for light in _collect_lights(self):
		if String(light.name) == "room_light_" + room:
			return {"energy": light.light_energy, "color": light.light_color}
	return {}

func _collect_lights(node: Node) -> Array:
	var out: Array = []
	for child in node.get_children():
		if child is OmniLight3D:
			out.append(child)
		out.append_array(_collect_lights(child))
	return out

func _show_subtitle(text: String) -> void:
	last_subtitle = text
	_push_subtitle_label()
	print("[CHANNELZERO] ", text)


## 字幕落 UI 的唯一出口：字幕关时 last_subtitle 照常记录（导演/日志
## 不受影响），只是 Label 不显示——关的是呈现，不是叙事真值。
func _push_subtitle_label() -> void:
	if _subtitle_label != null:
		_subtitle_label.text = last_subtitle
		_subtitle_label.visible = subtitles_enabled and last_subtitle != ""


func subtitle_label_visible() -> bool:
	return _subtitle_label != null and _subtitle_label.visible


func _on_director_action(action: Dictionary, _event_id: String) -> void:
	match String(action.get("type", "")):
		"subtitle":
			_show_subtitle(String(action.get("text", "")))
		"lighting":
			apply_lighting_state(String(action.get("state", "normal")))
		"sound":
			play_sound_event(String(action.get("id", "")))
		"spawn_shadow":
			_spawn_shadow_figure(action)
		"mirror_figure":
			show_mirror_figure()
		"act4_start":
			_enter_act4()
		"recap_subtitle":
			_show_subtitle(_recap_text())
		"final_stand":
			_spawn_figure("final_stand", "roof", "standing", "final")
		"ending":
			_apply_ending(String(action.get("id", "")))
		_:
			print("[CHANNELZERO] action: ", action)


## sound 事件接真音频（M4 销 M2 留账 4）：主线 AudioManager 的程序合成
## 音库里有可复用的现成键（金属撞击/弹壳/抽带/软物落地/带噪呼啸/心跳，
## 全部主线既有资产，不新造）。映射口径：事件 id → 音库键 + 基准音量；
## 实际播放音量 = min(基准, 设置的突发音量上限 volume_cap_db)——钳制
## 只压突发声、不放大安静声。录音棚求救声（player_sos_future）没有合适
## 的「玩家本人声线」素材（主线语音全是搭档/敌方台词，借用即穿帮），
## 按工单口径用静电带噪（whiz）+ 低鸣心跳（heartbeat）组合代偿，
## 真人声素材列入 M4 结账的缺素材清单。
const SOUND_MAP := {
	"distant_metal": {"keys": ["impact_metal"], "db": -18.0},
	"keys_clatter": {"keys": ["casing_metal"], "db": -12.0},
	"tape_rewind": {"keys": ["reload_slide"], "db": -10.0},
	"mannequin_head": {"keys": ["impact_soft"], "db": -8.0},
	"player_sos_future": {"keys": ["whiz", "heartbeat"], "db": -9.0},
}

func play_sound_event(id: String) -> Dictionary:
	var spec: Dictionary = SOUND_MAP.get(id, {})
	var keys: Array = spec.get("keys", [])
	var vol := minf(float(spec.get("db", -8.0)), volume_cap_db)
	last_sound = {"id": id, "keys": keys.duplicate(), "volume_db": vol, "cap_db": volume_cap_db}
	for key in keys:
		AudioManager.play_2d(String(key), vol)
	print("[CHANNELZERO] sound: ", id, " keys=", keys, " vol_db=", vol)
	return last_sound


## 第四章开场（ev_c4_start）：进程表切 act4 模式 + 环境重排。
func _enter_act4() -> void:
	if progression != null:
		progression.set_act4_mode(true)
	_apply_act4_environment()
	print("[CHANNELZERO] act4: 节目接管电力")


## act4 环境（存档恢复到 act4 时同样走这里，保证读档与直达同态）：
## 屏幕全黑只剩英雄屏 ●REC（设计第四章：不再预告）；主播冷却取难度表
## 全档下限（无预告的下行用更密的遭遇补节奏，meta 口径见数据注释）。
func _apply_act4_environment() -> void:
	if screens != null:
		screens.set_all("off")
		for row in _data.get("screens", []):
			if row is Dictionary and String(row.get("tier", "")) == "hero":
				screens.set_screen(String(row.get("id", "")), "rec")
	apply_difficulty()  # act4 冷却取下限在 stalker_cooldown_target 里收口（M4）


## 演播厅回访的动线回顾（ev_c4_studio）：字幕文本不在数据里写死，
## 按进程真值拼玩家真实走过的关键站——预告过你的节目，现在复述你。
func _recap_text() -> String:
	var marks := [["power_f1_main", "复电"], ["tape_guard_log", "值班日志"], ["power_f2_main", "二楼合闸"],
		["tape_hdd", "导播间硬盘"], ["tape_mother", "母带"], ["power_f3_main", "机房重启"], ["tape_image", "镜像盘"]]
	var stops: Array = []
	for pair in marks:
		if progression != null and progression.is_achieved(String(pair[0])):
			stops.append(String(pair[1]))
	if stops.is_empty():
		return "提词器滚动着今晚的节目单。嘉宾栏，还是空的。"
	return "提词器滚动着你今晚的动线：" + "、".join(stops) + "。——它全都记得。"


## 结局收束（ev_f_cut / ev_f_carry）：一次性的终局状态，此后灯光锁定、
## 主播永不再生、结局落盘（progress 清空，主菜单角标读 ending）。
func _apply_ending(id: String) -> void:
	if ending != "" or (id != "cut" and id != "carry"):
		return
	ending = id
	stalker_banned = true
	if stalker != null:
		stalker.reset_to_dormant()
	_despawn_figure("final_stand")
	if id == "cut":
		apply_lighting_state("blackout")
	else:
		apply_lighting_state("broadcast")
		if screens != null:
			screens.set_all("programme")
		_spawn_figure("ending_guest", "studio", "seated", "final")
	_lighting_lock = true
	HorrorSave.store_ending(id)
	print("[CHANNELZERO] ending: ", id)


## 章节推导：当前章 = 最后一个已完成章的下一章（只进不退）。
func _track_chapter() -> void:
	if director == null or _chapter_order.is_empty():
		return
	var idx := 0
	for ch in director.completed_chapters():
		idx = maxi(idx, _chapter_order.find(ch) + 1)
	if idx > _chapter_order.find(current_chapter) and idx < _chapter_order.size():
		current_chapter = String(_chapter_order[idx])


# ============================================================
#  灯具摆件自发光（M2）：blackout 时给灯具网格盖一层无自发光的暗材质当「熄灭」，
#  恢复时清掉 override 回到目录原材质。屏幕类摆件不在灯具表里，永远自发光——
#  这正是 blackout 态「只剩屏幕光」的构造来源。
# ============================================================

func _setup_fixtures() -> void:
	_fixture_dark_mat = StandardMaterial3D.new()
	_fixture_dark_mat.albedo_color = Color(0.05, 0.05, 0.06)
	_fixture_dark_mat.roughness = 0.95
	var state: Dictionary = Builder.state(self)
	var level: Object = state.get("level", null)
	if level == null or level.get("props_builder") == null or level.get("props_data") == null:
		return
	var by_id: Dictionary = level.props_builder.by_id
	for rec in level.props_data.get("props", []):
		if not (rec is Dictionary) or not LIGHT_FIXTURE_KINDS.has(String(rec.get("kind", ""))):
			continue
		var node: Node = by_id.get(String(rec.get("id", "")), null)
		if node != null:
			_collect_meshes(node)


func _collect_meshes(node: Node) -> void:
	if node is MeshInstance3D and node.mesh != null:
		_fixture_meshes.append({"mi": node, "surfaces": node.mesh.get_surface_count()})
	for child in node.get_children():
		_collect_meshes(child)


func fixture_count() -> int:
	return _fixture_meshes.size()


func _set_fixtures_emissive(on: bool) -> void:
	fixtures_emissive_on = on
	for row in _fixture_meshes:
		var mi: MeshInstance3D = row["mi"]
		if not is_instance_valid(mi):
			continue
		for s in int(row["surfaces"]):
			mi.set_surface_override_material(s, null if on else _fixture_dark_mat)


# ============================================================
#  英雄屏预告卡（M2 第一版 + M4 视觉收口）：定位到真实摆件（演播厅
#  led_wall_curved / 导播间 monitor_wall）朝向房间中心放一块程序化屏面；
#  有本层 pending 预告时切「预告卡」态（红调自发光 + 目标房名 Label3D），
#  否则待机。真第二相机渲染只做记录不做实现（性能账见结账），本版是状态卡。
#  M4 形态裁决（销 M2 留账 5）：led_wall_curved 是 ±27° 分段曲面，平卡
#  贴面必然与斜段穿插；两块英雄屏统一改「全息投影」语言——卡面带细
#  边框、卡下方地面立投影基座、一道淡光锥从基座罩向卡面，悬空即设计。
# ============================================================

const HERO_CARD_PROPS := {"scr_studio_wall": "studio.led_wall_curved1", "scr_control_wall": "control_room.monitor_wall1"}

func _setup_hero_cards() -> void:
	var state: Dictionary = Builder.state(self)
	var level: Object = state.get("level", null)
	if level == null or level.get("props_builder") == null:
		return
	var by_id: Dictionary = level.props_builder.by_id
	for screen_id in HERO_CARD_PROPS.keys():
		var node: Node = by_id.get(String(HERO_CARD_PROPS[screen_id]), null)
		if node == null or not (node is Node3D):
			continue
		var room := ""
		for row in _data.get("screens", []):
			if row is Dictionary and String(row.get("id", "")) == screen_id:
				room = String(row.get("room", ""))
		var center := _room_center(room)
		var at: Vector3 = (node as Node3D).global_position
		var flat_center := Vector3(center.x, at.y, center.z)
		var dir := flat_center - Vector3(at.x, at.y, at.z)
		dir.y = 0.0
		var card := Node3D.new()
		card.name = "HeroCard_" + screen_id
		add_child(card)
		card.global_position = at + (dir.normalized() * 0.9 if dir.length() > 0.01 else Vector3.ZERO) + Vector3(0, 0.4, 0)
		if dir.length() > 0.01:
			card.look_at(Vector3(center.x, card.global_position.y, center.z), Vector3.UP)
			card.rotate_y(PI)  # QuadMesh/Label3D 的正面是 +Z，look_at 的朝向是 -Z
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.05, 0.07, 0.1)
		mat.emission_enabled = true
		mat.emission = Color(0.25, 0.45, 0.8)
		mat.emission_energy_multiplier = 0.7
		var quad := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(2.2, 1.1)
		qm.material = mat
		quad.mesh = qm
		card.add_child(quad)
		# 细边框（M4）：比卡面大一圈的暗底亮边四边形垫在卡后，边缘露出一线
		# 自发光——全息卡的「框」，不再是裸四边形浮在空中。
		var frame_mat := StandardMaterial3D.new()
		frame_mat.albedo_color = Color(0.01, 0.012, 0.016)
		frame_mat.emission_enabled = true
		frame_mat.emission = Color(0.35, 0.5, 0.75)
		frame_mat.emission_energy_multiplier = 0.5
		var frame := MeshInstance3D.new()
		var fm := QuadMesh.new()
		fm.size = Vector2(2.34, 1.24)
		fm.material = frame_mat
		frame.mesh = fm
		frame.position = Vector3(0, 0, -0.008)
		card.add_child(frame)
		var label := Label3D.new()
		label.text = "零号频道"
		label.font_size = 128
		label.pixel_size = 0.0022  # 字高 ≈0.28m：6 字预告文案收进 2.2m 卡面（首拍实测过大已修）
		label.modulate = Color(0.9, 0.95, 1.0)
		label.position = Vector3(0, 0, 0.03)
		card.add_child(label)
		# 投影基座 + 光锥（M4）：基座落在卡正下方的地面上（本房楼层标高），
		# 光锥从基座向上张开罩住卡面。锥体材质逐卡一份，随卡态变色。
		var floor_y := 0.0
		for f in _floors:
			if f is Dictionary and String(f.get("id", "")) == _floor_of_room(room):
				floor_y = float(f.get("elevation", 0.0))
		var card_y := card.global_position.y
		var base_mat := StandardMaterial3D.new()
		base_mat.albedo_color = Color(0.05, 0.05, 0.06)
		base_mat.roughness = 0.55
		base_mat.metallic = 0.45
		var pedestal := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.5, 0.1, 0.32)
		bm.material = base_mat
		pedestal.mesh = bm
		pedestal.position = Vector3(0, floor_y + 0.05 - card_y, 0)
		card.add_child(pedestal)
		var cone_mat := StandardMaterial3D.new()
		cone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		cone_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		cone_mat.albedo_color = Color(0.45, 0.65, 1.0, 0.09)  # 0.055 实拍几乎不可见，审图后提到 0.09
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 1.0
		cm.bottom_radius = 0.05
		cm.height = maxf(card_y - floor_y - 0.1, 0.1)
		cm.material = cone_mat
		cone.mesh = cm
		cone.position = Vector3(0, (floor_y + 0.1 - card_y) * 0.5, 0)
		card.add_child(cone)
		card.set_meta("card_state", "idle")
		# P2 英雄屏真第二相机：预告态渲染主播意图幻影站在预告房间的真画面。
		# 复用 cctv_feed 三闸成本口径（256p/阴影0/cull限制）；意图卡保留为回落。
		var feed := HorrorHeroFeed.new()
		feed.setup(get_world_3d(), self)
		add_child(feed.viewport)
		_hero_cards[screen_id] = {"node": card, "mat": mat, "label": label, "room": room,
			"cone_mat": cone_mat, "idle_energy": 0.7, "herald_energy": 1.6,
			"feed": feed, "cam_pos": at}


func hero_card_state(screen_id: String) -> String:
	if not _hero_cards.has(screen_id):
		return ""
	return String(_hero_cards[screen_id]["node"].get_meta("card_state", "idle"))


func update_hero_cards() -> void:
	if screens == null:
		return
	var pending := screens.pending()
	for screen_id in _hero_cards.keys():
		var card: Dictionary = _hero_cards[screen_id]
		var floor_id := _floor_of_room(String(card["room"]))
		var target := ""
		for item in pending:
			if item is Dictionary and _floor_of_room(String(item.get("room", ""))) == floor_id:
				target = String(item.get("room", ""))
				break
		var node: Node3D = card["node"]
		var mat: StandardMaterial3D = card["mat"]
		var label: Label3D = card["label"]
		var cone_mat: StandardMaterial3D = card.get("cone_mat", null)
		var fx := static_fx_scale()  # 静电强度档（M4）：卡面亮度与光锥浓度同读
		var feed: HorrorHeroFeed = card.get("feed", null)
		if target != "":
			node.set_meta("card_state", "herald")
			mat.emission = Color(1.0, 0.3, 0.15)
			mat.emission_energy_multiplier = float(card.get("herald_energy", 1.6)) * fx
			label.text = "预告 ▶ " + String(_room_labels.get(target, target))
			label.modulate = Color(1.0, 0.75, 0.6)
			if cone_mat != null:
				cone_mat.albedo_color = Color(1.0, 0.45, 0.25, 0.09 * fx)
			# P2 真第二相机：幻影站到预告房间，卡面吃馈源纹理（保留发光边框/光锥）。
			if feed != null:
				var center := _room_center(target)
				feed.show_herald(center, card.get("cam_pos", node.global_position))
				mat.albedo_texture = feed.texture()
				mat.emission_texture = feed.texture()
		else:
			node.set_meta("card_state", "idle")
			mat.emission = Color(0.25, 0.45, 0.8)
			mat.emission_energy_multiplier = float(card.get("idle_energy", 0.7)) * fx
			label.text = "零号频道"
			label.modulate = Color(0.9, 0.95, 1.0)
			if cone_mat != null:
				cone_mat.albedo_color = Color(0.45, 0.65, 1.0, 0.09 * fx)
			if feed != null:
				feed.hide_herald()
				mat.albedo_texture = null
				mat.emission_texture = null


# ============================================================
#  房间门牌（M5 补丁二）：门洞旁挂房名牌，任务文本里的房间（配电线缆间/保安
#  值班室/…）从此能被认出来。构建/朝向/探墙全在 HorrorRoomPlaques，本处只接线。
# ============================================================

func _setup_plaques() -> void:
	var level := _load_json(LEVEL_PATH)
	# decor 纯视觉摆件没有碰撞体，挡牌只能靠摆件网格的世界 AABB 判。
	var blocked: Array = []
	var state: Dictionary = Builder.state(self)
	var built: Object = state.get("level", null)
	if built != null and built.props_builder != null:
		for node in built.props_builder.by_id.values():
			blocked.append_array(HorrorRoomPlaques.collect_mesh_boxes(node))
	_plaques = HorrorRoomPlaques.build(self, level, blocked)
	print("[CHANNELZERO] plaques=", _plaques.size())


## 门牌清单（测试直读）：[{text, pos, portal, named, side}]。
func plaque_info() -> Array:
	return _plaques


# ============================================================
#  表现力轮（M5）：屏幕雪花面 / 纸张 / 监控馈源 / 枪械展示 / 假镜面。
#  口径：全部程序化（shader/渲染到纹理/GunKit 拼枪），不引外部素材；
#  屏幕静电只出现在屏面（设计第 6 节红线）。
# ============================================================

## 递归找第一个 MeshInstance3D（P2 真模型摆件的网格在 Model 子节点内）。
func _first_mesh(node: Node) -> MeshInstance3D:
	for child in node.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
			return child as MeshInstance3D
		var found := _first_mesh(child)
		if found != null:
			return found
	return null


## 屏面/镜面贴脸四边形定位（_build_mirror_quad 同口径）：取摆件网格 AABB
## 朝房间中心的一面，返回本地坐标面位 + 偏航 + 尺寸。
func _face_frame(prop: Node3D) -> Dictionary:
	# P2 真模型摆件：网格在 Model 子节点内（PropCatalog._add_model），不在直接子级；
	# 递归找第一个 MeshInstance3D。primitive 摆件的 Visual 仍是第一个直接网格子节点，行为不变。
	var visual: MeshInstance3D = _first_mesh(prop)
	if visual == null:
		return {}
	# AABB 变换到 prop 本地空间（嵌套 Model 有自身变换；直接子网格时 rel≈单位阵，数值不变）。
	var rel := prop.global_transform.affine_inverse() * visual.global_transform
	var aabb := rel * visual.get_aabb()
	var center := aabb.get_center()
	var half_depth := aabb.size.z * 0.5 + 0.012
	var target := _room_center(String(prop.get_meta(&"site_room", "")))
	if not target.is_finite():
		target = prop.global_position
	var fwd: Vector3 = prop.to_global(center + Vector3(0, 0, half_depth))
	var back: Vector3 = prop.to_global(center + Vector3(0, 0, -half_depth))
	var local_z := half_depth
	var yaw := 0.0
	if back.distance_to(target) < fwd.distance_to(target):
		local_z = -half_depth
		yaw = PI
	return {"local": center + Vector3(0, 0, local_z), "yaw": yaw,
		"size": Vector2(aabb.size.x, aabb.size.y)}


func _screen_face_quad(prop: Node3D, scale: float) -> MeshInstance3D:
	var f := _face_frame(prop)
	if f.is_empty():
		return null
	var sz: Vector2 = f["size"]
	var quad := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(sz.x * scale, sz.y * scale)
	quad.mesh = qm
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	quad.position = f["local"]
	quad.rotation.y = float(f["yaw"])
	prop.add_child(quad)
	return quad


## ① 雪花屏面：全部 monitor/monitor_wall/led_wall 实体屏贴脸一张
## screen_fx 面（状态表 off/static/programme/rec → 雪花量/色调）。
## cctv_wall 不在此列（它是监控墙，走 ③ 的真馈源）。
func _setup_screen_fx() -> void:
	var state: Dictionary = Builder.state(self)
	var level: Object = state.get("level", null)
	if level == null or level.get("props_builder") == null or level.get("props_data") == null:
		return
	var room_screen: Dictionary = {}
	for s in _data.get("screens", []):
		if s is Dictionary:
			room_screen[String(s.get("room", ""))] = String(s.get("id", ""))
	var by_id: Dictionary = level.props_builder.by_id
	for rec in level.props_data.get("props", []):
		if not (rec is Dictionary):
			continue
		var kind := String(rec.get("kind", ""))
		# P2 摆件真模型化：monitor 已换 camera_field_monitor_emissive_real 等真模型屏，
		# 识别集随之扩展——它们同样是实体屏，雪花面行为不变（guard.monitor1 按 id 例外不受影响）。
		if kind not in ["monitor", "monitor_wall", "led_wall_curved",
				"camera_field_monitor_emissive_real", "confidence_monitor_emissive_real",
				"studio_floor_monitor_emissive_real", "lower_third_preview_monitor_real",
				"newsroom_tv_emissive_real", "multiview_monitor_wall_emissive_real",
				"studio_tv_wall_array_emissive_real", "studio_tv_55_emissive_real"]:
			continue
		# 保安值班室那台监视器吃真馈源（_setup_cctv），不再叠雪花面——两面同位会 z-fight。
		if String(rec.get("id", "")) == "guard.monitor1":
			continue
		var room := String(rec.get("room", ""))
		if not room_screen.has(room):
			continue
		var node: Node = by_id.get(String(rec.get("id", "")), null)
		if node == null or not (node is Node3D):
			continue
		var quad := _screen_face_quad(node as Node3D, 0.92)
		if quad == null:
			continue
		var mat := HorrorScreenFx.material(static_fx_scale())
		quad.material_override = mat
		_screen_fx.append({"mat": mat, "room": room, "screen": room_screen[room], "last_state": ""})
	print("[CHANNELZERO] screen_fx quads=", _screen_fx.size())


func _update_screen_fx() -> void:
	if screens == null:
		return
	var scale := static_fx_scale()
	for row in _screen_fx:
		var st := screens.screen_state(String(row["screen"]))
		if st == String(row["last_state"]):
			continue
		row["last_state"] = st
		HorrorScreenFx.apply_state(row["mat"], st, scale)


## ③ 监控馈源（低清 160×90 灰白、阴影图归零、cull 只留结构+角色）：
## 走廊×3 + 大厅共 4 路真画面，2×2 挂保安室监控墙；保安值班室监视器给
## 大厅一路。激活门控=玩家在一层（离层 UPDATE_DISABLED 整台停渲）。
func _setup_cctv() -> void:
	var state: Dictionary = Builder.state(self)
	var level: Object = state.get("level", null)
	if level == null or level.get("props_builder") == null:
		return
	var world := get_world_3d()
	var specs := [
		[Vector3(12.5, 2.7, 13.75), Vector3(30.0, 2.2, 13.75)],   # 1F 走廊·东望
		[Vector3(12.5, 6.1, 13.75), Vector3(30.0, 5.6, 13.75)],   # 2F 走廊·东望
		[Vector3(12.5, 9.5, 13.75), Vector3(30.0, 9.0, 13.75)],   # 3F 走廊·东望
		[Vector3(1.8, 2.7, 21.2), Vector3(9.5, 1.6, 13.2)],       # 大厅·看前台/安检口
	]
	for spec in specs:
		var feed := HorrorCctvFeed.new()
		feed.setup(world, spec[0], spec[1])
		add_child(feed.viewport)
		_feeds.append(feed)
	var by_id: Dictionary = level.props_builder.by_id
	var wall: Node3D = by_id.get("security.cctv_wall1", null)
	if wall != null:
		_build_feed_grid(wall, [0, 1, 2, 3])
	var mon: Node3D = by_id.get("guard.monitor1", null)
	if mon != null:
		var quad := _screen_face_quad(mon, 0.92)
		if quad != null:
			var mat := HorrorScreenFx.material(static_fx_scale())
			HorrorScreenFx.apply_feed(mat, _feeds[3].texture(), static_fx_scale())
			quad.material_override = mat
			_feed_quads.append({"mat": mat, "feed_idx": 3})
	print("[CHANNELZERO] cctv feeds=", _feeds.size(), " quads=", _feed_quads.size())


## 监控墙 2×2 馈源网格：贴脸面位上摆 cols×rows 张子面，每面一路馈源。
func _build_feed_grid(prop: Node3D, feed_idx: Array) -> void:
	var f := _face_frame(prop)
	if f.is_empty():
		return
	var holder := Node3D.new()
	holder.position = f["local"]
	holder.rotation.y = float(f["yaw"])
	prop.add_child(holder)
	var sz: Vector2 = f["size"]
	var gap := 0.012
	var w := sz.x * 0.94
	var h := sz.y * 0.94
	for i in feed_idx.size():
		var col := i % 2
		var row := i >> 1
		var mat := HorrorScreenFx.material(static_fx_scale())
		var fi := int(feed_idx[i])
		if fi >= 0 and fi < _feeds.size():
			HorrorScreenFx.apply_feed(mat, _feeds[fi].texture(), static_fx_scale())
		var quad := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(w * 0.5 - gap, h * 0.5 - gap)
		qm.material = mat
		quad.mesh = qm
		quad.position = Vector3((float(col) - 0.5) * (w * 0.5 + gap), (0.5 - float(row)) * (h * 0.5 + gap), 0.001)
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(quad)
		_feed_quads.append({"mat": mat, "feed_idx": fi})


func _update_cctv() -> void:
	if _feeds.is_empty() or player == null or not is_instance_valid(player):
		return
	var want: bool = player.global_position.y < 2.0   # 玩家在一层（监控墙所在层）
	for feed in _feeds:
		feed.set_active(want)


## P2 英雄屏馈源激活门控：只激活玩家所在层的英雄屏（每层 ≤2 块），离层整台停渲。
## 与 cctv 同口径（UPDATE_DISABLED = 一像素都不画），控第二相机渲染预算。
func _update_hero_feeds() -> void:
	if _hero_cards.is_empty() or player == null or not is_instance_valid(player):
		return
	var player_floor := _floor_at_y(player.global_position.y)
	for screen_id in _hero_cards.keys():
		var card: Dictionary = _hero_cards[screen_id]
		var feed: HorrorHeroFeed = card.get("feed", null)
		if feed == null:
			continue
		var card_floor := _floor_of_room(String(card["room"]))
		feed.set_active(card_floor == player_floor)


## 按标高取楼层 id（英雄屏激活门控用）：取 elevation ≤ y 的最高层。
func _floor_at_y(y: float) -> String:
	var best := ""
	var best_e := -INF
	for f in _floors:
		if f is Dictionary:
			var e := float(f.get("elevation", 0.0))
			if e <= y + 0.5 and e > best_e:
				best_e = e
				best = String(f.get("id", ""))
	return best


## 表现层落位（实机缺陷修复）：枪/纸的候选 Y 是硬编码（且抄自隔壁房台面），
## XZ 下方往往是空地 → 悬空。复用 villa_breakable_props 的射线口径：从候选上方
## 向下找最近的上表面（法线朝上的台面或地板），贴到其顶面，绝不留悬空值。
## 返回命中面上表面 y；斜面/未命中返回 INF（调用方保持原位）。
func _surface_top(space: PhysicsDirectSpaceState3D, at: Vector3) -> float:
	var from := Vector3(at.x, at.y + 1.2, at.z)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.2, 1 | 4)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return INF
	if (hit["normal"] as Vector3).dot(Vector3.UP) < 0.90:
		return INF                    # 斜面/墙裙不算可放置面
	return (hit["position"] as Vector3).y


## 一个节点（含子 MeshInstance）的世界 AABB 底面 y。枪零件原点不一，按可见包围盒贴合。
func _world_bottom(node: Node3D) -> float:
	var best := INF
	for c in node.get_children():
		if c is VisualInstance3D:
			var va: AABB = (c as VisualInstance3D).get_global_transform() * (c as VisualInstance3D).get_aabb()
			best = minf(best, va.position.y)
	return best


## 把子树渲染层从视图层复位回世界层 1：GunKit 给每件枪网格打 VM_LAYER(1<<9)
## 是给「视图枪」用的，摆台枪留在该层 → 主相机不画、只被视图相机经 CanvasLayer 贴屏
## → 永远浮在 3D 上穿墙。复位后主相机正常渲染且被墙遮挡。同 villa_living_builder 先例。
func _restore_world_layer(node: Node) -> void:
	for c in node.get_children():
		if c is VisualInstance3D:
			(c as VisualInstance3D).layers = 1
		_restore_world_layer(c)


## 物理碰撞同步一帧后，把枪/纸贴到下方最近的上表面（台面优先、地板兜底），
## 落差限幅 ±1.5m 防跨层误贴。落位在几何/碰撞就绪后做（_ready 里 await）。
func _settle_props() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	for row in _gun_displays.values():
		var node: Node3D = row["node"]
		if not is_instance_valid(node):
			continue
		var bottom := _world_bottom(node)
		if bottom >= INF:
			continue
		var top := _surface_top(space, node.global_position)
		if top >= INF:
			continue
		var dy := (top + 0.004) - bottom
		if absf(dy) <= 1.5:
			node.global_position.y += dy
	for rec in _papers:
		var quad: Node3D = rec["node"]
		if not is_instance_valid(quad):
			continue
		var t := _surface_top(space, quad.global_position)
		if t >= INF:
			continue
		var dy2 := (t + 0.006) - quad.global_position.y
		if absf(dy2) <= 1.5:
			quad.global_position.y += dy2
		rec["pos"] = [quad.global_position.x, quad.global_position.y, quad.global_position.z]


## ④ 枪械展示：P17/M870 世界态模型摆在保安室拾取点桌上（GunKit 主线同款
## 程序化拼枪，不引外部素材）；拾取（interact 点被消费）后收枪。
func _setup_gun_displays() -> void:
	var specs := [
		["p17", "pistol", Vector3(19.0, 1.07, 18.5), -18.0],
		["m870", "shotgun", Vector3(20.5, 1.07, 20.0), 12.0],
	]
	for spec in specs:
		var root := Node3D.new()
		root.name = "GunDisplay_" + String(spec[0])
		GunKit.build(String(spec[1]), root)
		root.position = spec[2]
		# 侧躺桌面：滚转 -90° 把枪放倒（枪口仍水平），再按 yaw 摆点自然偏角
		root.rotation_degrees = Vector3(0.0, float(spec[3]), -90.0)
		add_child(root)
		# 摆台枪复位到世界层：否则留在视图层 VM_LAYER → 主相机不画、被视图相机
		# 经 CanvasLayer 贴屏 → 浮在 3D 上穿墙（实机缺陷）。复位后被墙正常遮挡。
		_restore_world_layer(root)
		_gun_displays[String(spec[0])] = {"node": root, "pickup_id": String(spec[0])}
	print("[CHANNELZERO] gun displays=", _gun_displays.size())


func _update_gun_displays() -> void:
	for row in _gun_displays.values():
		var node: Node3D = row["node"]
		if is_instance_valid(node):
			node.visible = not _consumed_interact.has(String(row["pickup_id"]))


## ② 纸张：documents.json 的文档渲染到纹理（每份一张，运行时零开销），
## 按 papers 表摆桌面/地面薄面；全部注册成 kind=read 交互点（F 全屏读、
## 不消费可反复读）。阅读面板在 _setup_ui 建。
func _setup_papers() -> void:
	var docs := _load_json(DOC_PATH)
	var by_doc: Dictionary = {}
	for d in docs.get("docs", []):
		if d is Dictionary:
			by_doc[String(d.get("id", ""))] = d
	var maker := HorrorPaperTex.new()
	for rec in docs.get("papers", []):
		if not (rec is Dictionary):
			continue
		var doc_id := String(rec.get("doc", ""))
		var doc: Dictionary = by_doc.get(doc_id, {})
		if doc.is_empty():
			continue
		if not _paper_textures.has(doc_id):
			var tex: Texture2D = await maker.make(self, String(doc.get("title", "")), String(doc.get("body", "")))
			_paper_textures[doc_id] = tex
			_paper_title_text[doc_id] = String(doc.get("title", ""))
		var paper_tex: Texture2D = _paper_textures[doc_id]
		if paper_tex == null:
			continue
		var p: Array = rec.get("pos", [])
		if p.size() != 3:
			continue
		var quad := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.30, 0.42)
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = paper_tex
		mat.roughness = 0.92
		mat.emission_enabled = true
		mat.emission = Color(0.9, 0.88, 0.8)
		mat.emission_texture = paper_tex
		mat.emission_energy_multiplier = 0.12
		qm.material = mat
		quad.mesh = qm
		quad.position = Vector3(float(p[0]), float(p[1]), float(p[2]))
		quad.rotation_degrees = Vector3(-90.0 + float(rec.get("tilt_deg", 0.0)), float(rec.get("yaw_deg", 0.0)), 0.0)
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(quad)
		_papers.append({"id": String(rec.get("id", "")), "doc": doc_id, "node": quad})
		_interactables.append({
			"id": String(rec.get("id", "")), "kind": "read", "label": String(doc.get("title", "纸张")),
			"pos": [float(p[0]), float(p[1]), float(p[2])], "room": String(rec.get("room", "")), "doc": doc_id,
		})
	print("[CHANNELZERO] papers=", _papers.size())


func _open_paper(doc_id: String) -> void:
	if _paper_rect == null or not _paper_textures.has(doc_id):
		return
	_paper_rect.texture = _paper_textures[doc_id]
	if _paper_title != null:
		_paper_title.text = String(_paper_title_text.get(doc_id, ""))
	_paper_open = true
	_set_paper_visible(true)


func _close_paper() -> void:
	_paper_open = false
	_set_paper_visible(false)


func _set_paper_visible(on: bool) -> void:
	for node in [_paper_dim, _paper_rect, _paper_title, _paper_hint]:
		if node != null:
			node.visible = on


## 表现力状态（测试直读）：屏幕面/纸张/馈源/枪模/阅读面板的关键计数与状态。
func presentation_state() -> Dictionary:
	var active := 0
	for feed in _feeds:
		if feed.active:
			active += 1
	var atlas := -1
	if not _feeds.is_empty() and _feeds[0].viewport != null:
		atlas = _feeds[0].viewport.positional_shadow_atlas_size
	var gun_visible := 0
	for row in _gun_displays.values():
		if is_instance_valid(row["node"]) and (row["node"] as Node3D).visible:
			gun_visible += 1
	return {
		"screen_quads": _screen_fx.size(), "papers": _papers.size(),
		"feeds": _feeds.size(), "feed_quads": _feed_quads.size(),
		"feeds_active": active, "feed_shadow_atlas": atlas,
		"gun_displays": _gun_displays.size(), "gun_visible": gun_visible,
		"paper_open": _paper_open,
	}


# ============================================================
#  UI（M2 最小 + M5 收口）：字幕条 + 交互提示 + 抓获静电全屏占位 +
#  节目单引导卡 + 值班装备卡。全部代码建，不动主线 HUD。
#  层级契约（M5）：HorrorUI 的 layer=6 —— 视图枪渲染在 CanvasLayer 5
#  （viewmodel_rig.gd），字幕/提示/卡必须压枪；仍低于主线 HUD(10)/命中(11)。
# ============================================================

const HORROR_UI_LAYER := 6

func _setup_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HorrorUI"
	layer.layer = HORROR_UI_LAYER
	add_child(layer)
	# 抓获覆膜（M4 销 M2 留账 3）：程序静电噪点纹理平铺，不再是纯色块；
	# 透明度仍由 caught_overlay_alpha 驱动（_process 里衰减）。
	_caught_rect = TextureRect.new()
	_caught_rect.texture = HorrorStalker._static_full_texture()
	_caught_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_caught_rect.stretch_mode = TextureRect.STRETCH_TILE
	_caught_rect.modulate = Color(0.8, 0.85, 0.9, 0.0)
	_caught_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_caught_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_caught_rect)
	_subtitle_label = Label.new()
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.anchor_left = 0.15
	_subtitle_label.anchor_right = 0.85
	_subtitle_label.anchor_top = 0.68
	_subtitle_label.anchor_bottom = 0.76
	_subtitle_label.add_theme_font_size_override("font_size", 20)
	_outline_label(_subtitle_label, 5)
	_subtitle_label.visible = false
	layer.add_child(_subtitle_label)
	# 落点在字幕（0.68~0.76）下面那一带，和主 HUD 一样是键帽 + 动词 + 次行。
	_prompt_row = PromptRow.new()
	_prompt_row.cx = 640.0
	_prompt_row.top = 562.0
	layer.add_child(_prompt_row)
	_build_guide_card(layer)
	_build_equip_card(layer)
	_build_paper_reader(layer)
	_build_overlay(layer)


## 阅读面板（表现力轮②）：全屏纸样 + 标题 + 收起提示；任意键收起。
func _build_paper_reader(layer: CanvasLayer) -> void:
	_paper_dim = ColorRect.new()
	_paper_dim.color = Color(0.02, 0.02, 0.03, 0.88)
	_paper_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_paper_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper_dim.visible = false
	layer.add_child(_paper_dim)
	_paper_rect = TextureRect.new()
	_paper_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_paper_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_paper_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_paper_rect.offset_left = 240.0
	_paper_rect.offset_right = -240.0
	_paper_rect.offset_top = 28.0
	_paper_rect.offset_bottom = -28.0
	_paper_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper_rect.visible = false
	layer.add_child(_paper_rect)
	_paper_title = Label.new()
	_paper_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_paper_title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_paper_title.offset_top = 8.0
	_paper_title.offset_bottom = 34.0
	_paper_title.add_theme_font_size_override("font_size", 15)
	_paper_title.add_theme_color_override("font_color", Color(0.75, 0.72, 0.62))
	_outline_label(_paper_title, 3)
	_paper_title.visible = false
	layer.add_child(_paper_title)
	_paper_hint = Label.new()
	_paper_hint.text = "按任意键收起"
	_paper_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_paper_hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_paper_hint.offset_top = -32.0
	_paper_hint.offset_bottom = -10.0
	_paper_hint.add_theme_font_size_override("font_size", 12)
	_paper_hint.add_theme_color_override("font_color", Color(0.55, 0.58, 0.62))
	_outline_label(_paper_hint, 3)
	_paper_hint.visible = false
	layer.add_child(_paper_hint)


## 文字描边：字幕/提示压在视图枪（层 5）上必须能读——暗描边比底板更不抢氛围。
func _outline_label(label: Label, width: int) -> void:
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.03, 0.92))
	label.add_theme_constant_override("outline_size", width)


## 卡片底板：低透明深色 + 细边，弱化「游戏 UI 感」、保住暗场可读。
func _card_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.05, 0.07, 0.72)
	style.border_color = Color(0.30, 0.36, 0.44, 0.32)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return panel


# ------------------------------------------------------------
#  节目单引导卡（M5）：data.objectives 折叠成「今晚节目单」一行主线 +
#  一行后续，变化时轻微提亮。定位=广播语境的节目流程，不是任务追踪器。
# ------------------------------------------------------------

func _build_guide_card(layer: CanvasLayer) -> void:
	_objectives = _data.get("objectives", [])
	if _objectives.is_empty():
		return
	_guide_box = _card_panel()
	_guide_box.anchor_left = 0.0
	_guide_box.anchor_top = 0.0
	_guide_box.anchor_right = 0.0
	_guide_box.anchor_bottom = 0.0
	_guide_box.offset_left = 18.0
	_guide_box.offset_top = 14.0
	_guide_box.offset_right = 368.0
	_guide_box.offset_bottom = 130.0
	layer.add_child(_guide_box)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	_guide_box.add_child(vbox)
	_guide_title = Label.new()
	_guide_title.add_theme_font_size_override("font_size", 11)
	_guide_title.add_theme_color_override("font_color", Color(0.60, 0.68, 0.78))
	_outline_label(_guide_title, 3)
	vbox.add_child(_guide_title)
	_guide_main = Label.new()
	_guide_main.add_theme_font_size_override("font_size", 15)
	_guide_main.add_theme_color_override("font_color", Color(0.93, 0.94, 0.96))
	_outline_label(_guide_main, 3)
	vbox.add_child(_guide_main)
	_guide_next = Label.new()
	_guide_next.add_theme_font_size_override("font_size", 12)
	_guide_next.add_theme_color_override("font_color", Color(0.68, 0.74, 0.82))
	_outline_label(_guide_next, 3)
	vbox.add_child(_guide_next)
	_update_guide()


## 单个目标是否完成。done 键的三命名空间（数据表只写键名，不写来源）：
## "ending" 结局伪键 / "ch:x" 章节已越过（current_chapter 推导）/
## 其余 = 进程键 achieved ∪ 已消费交互点 ∪ 已触发事件 id（存档恢复后
## critical 事件由 enter_checkpoint 补发，consumed/achieved 都在盘上）。
func _guide_key_done(key: String) -> bool:
	if key == "ending":
		return ending != ""
	if key.begins_with("ch:"):
		var ch := key.trim_prefix("ch:")
		var at := _chapter_order.find(current_chapter)
		return at > _chapter_order.find(ch) \
			or (director != null and director.completed_chapters().has(ch))
	if progression != null and progression.is_achieved(key):
		return true
	if _consumed_interact.has(key):
		return true
	return director != null and director.has_fired(key)


func _objective_done(row: Dictionary) -> bool:
	for key in row.get("done", []):
		if _guide_key_done(String(key)):
			return true
	return false


## 节目单推导（测试直读）：{chapter, main, next}。chain 顺序即主线脊柱——
## 未完成的第一条是主线，第二条是「接下来」；结局后整卡收起。
func guide_state() -> Dictionary:
	var out := {"chapter": "", "main": "", "next": ""}
	if ending != "":
		return out
	var undone: Array = []
	for row in _objectives:
		if row is Dictionary and not _objective_done(row):
			undone.append(row)
	if undone.is_empty():
		return out
	var first: Dictionary = undone[0]
	out["chapter"] = String(first.get("chapter", ""))
	out["main"] = String(first.get("text", ""))
	if undone.size() > 1:
		out["next"] = String((undone[1] as Dictionary).get("text", ""))
	return out


func _push_guide_label() -> void:
	if _guide_box == null:
		return
	_guide_box.visible = guide_enabled and ending == ""


## 每帧（物理帧）刷新：文本变化时整卡闪一下提亮再落回半透，提示「节目单翻页了」。
func _update_guide() -> void:
	if _guide_box == null:
		return
	_push_guide_label()
	if not _guide_box.visible:
		return
	var state := guide_state()
	var ch := String(state["chapter"])
	_guide_title.text = ("今晚节目单 · " + chapter_title(ch)) if ch != "" else "今晚节目单"
	var main := String(state["main"])
	_guide_main.text = ("▶ " + main) if main != "" else "今晚的节目单，播完了。"
	_guide_next.text = ("　" + String(state["next"])) if String(state["next"]) != "" else ""
	if _guide_main.text != _guide_main.get_meta("last_text", ""):
		_guide_main.set_meta("last_text", _guide_main.text)
		_guide_flash = 1.0
	_guide_flash = maxf(0.0, _guide_flash - 0.012)
	_guide_box.modulate.a = 0.88 + 0.12 * _guide_flash


# ------------------------------------------------------------
#  值班装备卡（M5）：已授予武器 + 弹匣/备弹 + 切枪提示。恐怖模式没有
#  主线 HUD，而弹药是设计 3.5 的稀缺资源——看不见就没法做经济决策。
# ------------------------------------------------------------

func _build_equip_card(layer: CanvasLayer) -> void:
	_equip_box = _card_panel()
	_equip_box.anchor_left = 0.0
	_equip_box.anchor_top = 1.0
	_equip_box.anchor_right = 0.0
	_equip_box.anchor_bottom = 1.0
	_equip_box.offset_left = 18.0
	_equip_box.offset_top = -132.0
	_equip_box.offset_right = 318.0
	_equip_box.offset_bottom = -18.0
	_equip_box.visible = false
	layer.add_child(_equip_box)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
	_equip_box.add_child(vbox)
	_equip_title = Label.new()
	_equip_title.add_theme_font_size_override("font_size", 11)
	_equip_title.add_theme_color_override("font_color", Color(0.52, 0.60, 0.70))
	_outline_label(_equip_title, 3)
	_equip_title.text = "值班装备"
	vbox.add_child(_equip_title)
	for row in [["p17", "P17 手枪"], ["m870", "M870 霰弹"]]:
		var label := Label.new()
		label.add_theme_font_size_override("font_size", 13)
		_outline_label(label, 3)
		vbox.add_child(label)
		_equip_rows.append({"id": row[0], "label": label})


## 装备卡刷新：持有集合变了重建可见行，弹药读数逐帧对齐真枪（账=枪口径）。
## 行首数字 = 该枪的真实键位（weapon_N 的 N，槽位+1），与主线键位逐字一致。
func _update_equipment_card() -> void:
	if _equip_box == null:
		return
	var owned: Array = []
	if has_pistol:
		owned.append("p17")
	if has_shotgun:
		owned.append("m870")
	_equip_box.visible = not owned.is_empty()
	if not _equip_box.visible:
		return
	var wm = player.weapon_mgr if player != null and is_instance_valid(player) else null
	for row in _equip_rows:
		var label: Label = row["label"]
		var id := String(row["id"])
		label.visible = owned.has(id)
		if not label.visible:
			continue
		var idx := _weapon_index(id)
		var w = wm.weapons[idx] if wm != null and idx >= 0 and idx < wm.weapons.size() else null
		var mag := 0
		var reserve := 0
		if w != null:
			mag = int(w.ammo_in_mag)
			reserve = int(w.reserve_rounds())
		var key_num := idx + 1
		var name := "P17 手枪" if id == "p17" else "M870 霰弹"
		label.text = "%d  %s    %d / %d" % [key_num, name, mag, reserve]
		var is_current: bool = wm != null and idx == wm.current_index
		label.add_theme_color_override("font_color",
			Color(0.93, 0.94, 0.96) if is_current else Color(0.58, 0.63, 0.70))


# ============================================================
#  开场面板（M4）：光敏警告卡 → 开始面板（难度三档 / 章节选择 /
#  无障碍与呈现设置 / 无预告开关）。只在以主场景身份运行时经
#  _maybe_activate_start_gate 亮起；子节点实例化（测试/捕获）时
#  面板建成但永不显示，start_gate_active 恒假。
# ============================================================

func _center_panel(layer: CanvasLayer) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -290
	panel.offset_top = -250
	panel.offset_right = 290
	panel.offset_bottom = 250
	panel.visible = false
	layer.add_child(panel)
	return panel


func _panel_vbox(panel: PanelContainer) -> VBoxContainer:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)
	return vbox


func _overlay_label(text: String, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	return label


func _build_overlay(layer: CanvasLayer) -> void:
	_overlay_dim = ColorRect.new()
	_overlay_dim.color = Color(0.02, 0.02, 0.03, 0.78)
	_overlay_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay_dim.visible = false
	layer.add_child(_overlay_dim)
	# 警告卡
	_warning_panel = _center_panel(layer)
	var wbox := _panel_vbox(_warning_panel)
	wbox.add_child(_overlay_label("光 敏 警 告", 26))
	wbox.add_child(_overlay_label("本作包含闪烁的静电画面、突发光影变化与满屏噪点。若你对闪光敏感，请先把开始面板里的「静电强度」调到「低」。", 16))
	var ack := Button.new()
	ack.text = "我知道了"
	ack.pressed.connect(_on_photo_ack)
	wbox.add_child(ack)
	# 开始面板
	_start_panel = _center_panel(layer)
	var sbox := _panel_vbox(_start_panel)
	sbox.add_child(_overlay_label("零 号 频 道", 30))
	sbox.add_child(_overlay_label("深夜电视台 · 第一人称恐怖线性 · 难度只影响主播冷却", 14))
	var drow := HBoxContainer.new()
	drow.add_theme_constant_override("separation", 8)
	drow.add_child(_overlay_label("难度：", 16))
	for key in ["story", "normal", "hard"]:
		var b := Button.new()
		b.text = {"story": "平静", "normal": "标准", "hard": "直播事故"}[key]
		b.pressed.connect(func() -> void:
			set_difficulty(key)
			_refresh_start_panel())
		drow.add_child(b)
		_diff_buttons[key] = b
	sbox.add_child(drow)
	sbox.add_child(_overlay_label("章节选择（以该章起始资源包开局）：", 14))
	_chapter_box = VBoxContainer.new()
	_chapter_box.add_theme_constant_override("separation", 6)
	sbox.add_child(_chapter_box)
	_opt_subtitles_btn = _option_row(sbox, "字幕：", func() -> void:
		set_subtitles(not subtitles_enabled)
		_refresh_start_panel())
	_opt_guide_btn = _option_row(sbox, "节目单引导：", func() -> void:
		set_guide(not guide_enabled)
		_refresh_start_panel())
	_opt_static_btn = _option_row(sbox, "静电强度：", func() -> void:
		set_static_strength("low" if static_strength == "standard" else "standard")
		_refresh_start_panel())
	_opt_volume_btn = _option_row(sbox, "突发音量上限：", func() -> void:
		var steps := [0.0, -6.0, -12.0, -20.0]
		var idx := steps.find(volume_cap_db)
		set_volume_cap_db(float(steps[(idx + 1) % steps.size()]))
		_refresh_start_panel())
	_opt_noherald_btn = _option_row(sbox, "无预告模式：", func() -> void:
		set_no_herald(not no_herald_mode)
		_refresh_start_panel())
	var begin := Button.new()
	begin.text = "开 始 值 班"
	begin.pressed.connect(_begin_play)
	sbox.add_child(begin)


func _option_row(parent: VBoxContainer, caption: String, on_press: Callable) -> Button:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(_overlay_label(caption, 16))
	var b := Button.new()
	b.pressed.connect(on_press)
	row.add_child(b)
	parent.add_child(row)
	return b


func _on_photo_ack() -> void:
	acknowledge_photosensitivity()
	_warning_panel.visible = false
	_show_start_panel()


func _show_start_panel() -> void:
	_refresh_start_panel()
	_overlay_dim.visible = true
	_start_panel.visible = true


## 面板内容随设置/解锁状态重渲染：难度当前档禁用（=选中态）、章节
## 按钮按 available_chapters() 重建、各开关回显当前值。
func _refresh_start_panel() -> void:
	for key in _diff_buttons.keys():
		(_diff_buttons[key] as Button).disabled = key == horror_difficulty
	for child in _chapter_box.get_children():
		child.queue_free()
	for chapter in available_chapters():
		var b := Button.new()
		b.text = chapter_title(String(chapter)) + "（从这一章开始）"
		var target := String(chapter)
		b.pressed.connect(func() -> void:
			if start_at_chapter(target):
				_begin_play())
		_chapter_box.add_child(b)
	_opt_subtitles_btn.text = "开" if subtitles_enabled else "关"
	_opt_guide_btn.text = "开" if guide_enabled else "关"
	_opt_static_btn.text = "低" if static_strength == "low" else "标准"
	_opt_volume_btn.text = ("%d dB" % int(volume_cap_db)) if volume_cap_db < 0.0 else "不限制"
	var noherald_unlocked := ending != "" or HorrorSave.ending_of(HorrorSave.read_save()) != ""
	_opt_noherald_btn.disabled = not noherald_unlocked
	_opt_noherald_btn.text = ("开" if no_herald_mode else "关") if noherald_unlocked else "通关后解锁"


func _maybe_activate_start_gate() -> void:
	if start_gate_active or not level_ready:
		return
	if get_tree().current_scene != self:
		return
	start_gate_active = true
	if player != null and is_instance_valid(player):
		player.set_physics_process(false)
		player.set_process_unhandled_input(false)
		player.set_process_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_overlay_dim.visible = true
	if warning_required():
		_warning_panel.visible = true
	else:
		_show_start_panel()


func _begin_play() -> void:
	if _warning_panel != null:
		_warning_panel.visible = false
	if _start_panel != null:
		_start_panel.visible = false
	if _overlay_dim != null:
		_overlay_dim.visible = false
	if not start_gate_active:
		return
	start_gate_active = false
	if player != null and is_instance_valid(player):
		player.set_physics_process(true)
		player.set_process_unhandled_input(true)
		player.set_process_input(true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	if caught_overlay_alpha > 0.0:
		caught_overlay_alpha = maxf(0.0, caught_overlay_alpha - delta * 1.2)
		if _caught_rect != null:
			_caught_rect.modulate.a = caught_overlay_alpha
	if _mirror_timer > 0.0:
		_mirror_timer -= delta
		if _mirror_timer <= 0.0:
			_restore_mirrors()


func _unhandled_input(event: InputEvent) -> void:
	if not level_ready:
		return
	if _paper_open:
		# 阅读面板吃掉一切按键（含 Esc——先收纸再谈回菜单）。
		if event is InputEventKey and event.pressed and not event.echo:
			_close_paper()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel"):
		return_to_menu()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact") and not _aimed_now.is_empty():
		activate_interactable(_aimed_now)


## 回主菜单：走主线现行路径（main.tscn 冷启 auto_start=false 即落菜单），
## 不改默认入口、不碰存档。
func return_to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/main.tscn")


# ============================================================
#  真交互第一批（M2）：data.interactables 数据化点位；准星（相机前向锥）命中
#  最近点 → 提示；interact 键 → mode.interact/pickup。判定函数可独立测。
# ============================================================

const INTERACT_RANGE := 2.2
const INTERACT_CONE_DEG := 25.0

func interactable_aimed(from: Vector3, forward: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_dist := INTERACT_RANGE
	for row in _interactables:
		if not (row is Dictionary):
			continue
		var id := String(row.get("id", ""))
		if id == "" or _consumed_interact.has(id):
			continue
		# 章门槛（M3）：带 min_chapter 的点位在章节未到之前不存在——
		# 总控切断/手摇柄/楼顶控制台提前摸到会把后续章节的事件链短路。
		var min_ch := String(row.get("min_chapter", ""))
		if min_ch != "" and _chapter_order.find(current_chapter) < _chapter_order.find(min_ch):
			continue
		var p: Array = row.get("pos", [])
		if p.size() != 3:
			continue
		var at := Vector3(float(p[0]), float(p[1]), float(p[2]))
		var to := at - from
		var dist := to.length()
		if dist > INTERACT_RANGE or dist < 0.01 or dist >= best_dist:
			continue
		if rad_to_deg(forward.angle_to(to.normalized())) > INTERACT_CONE_DEG:
			continue
		best = row
		best_dist = dist
	return best


func _update_interact_prompt() -> void:
	if player == null or player.cam == null:
		return
	_aimed_now = interactable_aimed(player.cam.global_position, -player.cam.global_transform.basis.z)
	if _aimed_now.is_empty():
		prompt_text = ""
		if _prompt_row != null:
			_prompt_row.hide_prompt()
	else:
		var kind := String(_aimed_now.get("kind", ""))
		var verb := "拿取" if kind == "pickup" else ("阅读" if kind == "read" else "互动")
		var label := String(_aimed_now.get("label", ""))
		if _prompt_row != null:
			_prompt_row.show_prompt("按", "F", verb, [label] if label != "" else [])
			prompt_text = _prompt_row.text
		else:
			prompt_text = "[F] %s · %s" % [verb, label]
	prompt_visible = prompt_text != ""


func activate_interactable(row: Dictionary) -> void:
	var id := String(row.get("id", ""))
	if id == "" or _consumed_interact.has(id):
		return
	_aimed_now = {}
	prompt_text = ""
	prompt_visible = false
	if _prompt_row != null:
		_prompt_row.hide_prompt()
	if String(row.get("kind", "")) == "read":
		# 阅读不消费：纸留在桌上，可反复读（消费位只给一次性交互/拾取）。
		_open_paper(String(row.get("doc", "")))
		return
	_consumed_interact[id] = true
	if String(row.get("kind", "")) == "pickup":
		# gives/amount（M3 弹药点位）：点位 id 唯一（账面定位），实际入账的
		# 资源键与发数在行里分开写；无 gives 时按点位 id 本身入账（磁带/武器）。
		pickup(String(row.get("gives", id)), int(row.get("amount", 0)))
	else:
		interact(id)


# ============================================================
#  存档点与抓获回滚（M2 最小实现 + M3 落盘，设计 3.5）：快照 = 进程 achieved +
#  资源计数 + 武器持有 + 已消费点位；抓获 = 静电占位 + 送回快照点 + 整体
#  回滚 + 主播回 DORMANT。存档点：出生街道为初始点，之后楼梯间与数据
#  save_rooms 的休息点刷新；快照同时写内存（checkpoint）与磁盘
#  （HorrorSave.progress）——回滚优先读盘（跨会话一致），无盘回落内存。
# ============================================================

func _progress_dict(room: String, pos: Vector3) -> Dictionary:
	return {
		"chapter": current_chapter, "room": room, "pos": [pos.x, pos.y, pos.z],
		"achieved": progression.achieved(), "act4": progression.act4_mode(),
		"ammo": ammo_count, "shotgun_ammo": shotgun_ammo,
		"has_pistol": has_pistol, "has_shotgun": has_shotgun,
		"difficulty": horror_difficulty,
		"consumed": _consumed_interact.keys(),
		"fired": director.fired() if director != null else [],
	}


func capture_checkpoint(room: String) -> void:
	if progression == null:
		return
	var pos := Vector3.INF
	if player != null and is_instance_valid(player):
		pos = player.global_position
	if room != "street":
		var center := _room_center(room)
		if center.is_finite():
			pos = center
	if not pos.is_finite():
		return
	checkpoint = {
		"room": room, "pos": pos,
		"achieved": progression.achieved(),
		"ammo": ammo_count, "shotgun_ammo": shotgun_ammo,
		"has_pistol": has_pistol, "has_shotgun": has_shotgun,
		"consumed": _consumed_interact.keys(),
		"fired": director.fired() if director != null else [],
	}
	HorrorSave.store_progress(_progress_dict(room, pos))


## 存档恢复（继续一局）：进程/资源/武器/已消费点位整体还原，导演用检查点
## 兜底把旧章 critical 标记为已发（其进程动作幂等，与盘面 achieved 一致），
## 顺带提交的旧预告随即清队——恢复的是「站在存档点」的现在，不是过去。
func _restore_progress(prog: Dictionary) -> void:
	current_chapter = String(prog.get("chapter", "prologue"))
	horror_difficulty = String(prog.get("difficulty", horror_difficulty))
	progression.restore(prog.get("achieved", []), bool(prog.get("act4", false)))
	ammo_count = int(prog.get("ammo", 0))
	shotgun_ammo = int(prog.get("shotgun_ammo", 0))
	has_pistol = bool(prog.get("has_pistol", false))
	has_shotgun = bool(prog.get("has_shotgun", false))
	unarmed = not (has_pistol or has_shotgun)
	_consumed_interact.clear()
	for cid in prog.get("consumed", []):
		_consumed_interact[String(cid)] = true
	# 有 fired 键就按快照还原（更保真）；随后 enter_checkpoint 照旧兜底补发
	# 旧章缺失的 critical（快照+强制补发是安全超集）。旧存档无此键=行为不变。
	if director != null and prog.has("fired"):
		director.restore_fired(prog.get("fired", []))
	director.enter_checkpoint(current_chapter)
	screens.clear_pending()
	_claimed_heralds.clear()
	if progression.act4_mode():
		_apply_act4_environment()
	else:
		# 强制补发会把旧章的灯光事件（如母带断电）重演一遍；恢复点以常态开局，
		# 别让玩家读档醒来先摸黑（act4 的重排在上面那支里单独成立）。
		apply_lighting_state("normal")
	_sync_weapon_state()
	var p: Array = prog.get("pos", [])
	var at := Vector3.INF
	if p.size() == 3:
		at = Vector3(float(p[0]), float(p[1]), float(p[2]))
	if at.is_finite() and player != null and is_instance_valid(player):
		player.global_position = at
	current_room = ""
	checkpoint = {
		"room": String(prog.get("room", "")), "pos": at,
		"achieved": progression.achieved(),
		"ammo": ammo_count, "shotgun_ammo": shotgun_ammo,
		"has_pistol": has_pistol, "has_shotgun": has_shotgun,
	}
	print("[CHANNELZERO] restored progress: chapter=", current_chapter, " room=", String(prog.get("room", "")))


## 抓获回滚的事件态回卷（M5 留案兑现）：consumed/fired 必须与 achieved 同点回卷。
## 旧账只回 achieved 不回 fired/consumed——关键节点（合闸/拾枪）成就丢了、
## 交互点已消费、事件永不重发，ev_c1_follow 的 requires 永不满足 = 章节链卡死
## （窗口：互动过关键节点后、走到下一楼梯间存档点前被抓）。旧存档无 fired 键
## 时只回卷 consumed、fired 保持现状（历史行为，留给下一次落盘自愈）。
func _rollback_event_state(snap: Dictionary) -> void:
	_consumed_interact.clear()
	for cid in snap.get("consumed", []):
		_consumed_interact[str(cid)] = true
	if director != null and snap.has("fired"):
		director.restore_fired(snap.get("fired", []))


func apply_caught() -> void:
	caught_count += 1
	# 静电覆膜峰值读无障碍静电档（低档 0.45 倍）：抓获该发生还发生，
	# 只是满屏噪点不那么糊脸。
	caught_overlay_alpha = 0.95 * static_fx_scale()
	if _caught_rect != null:
		_caught_rect.modulate.a = caught_overlay_alpha
	if stalker != null:
		stalker.reset_to_dormant()
	# 回滚源（M3）：最近落盘快照优先——它就是玩家最后站过的存档点。
	var disk := HorrorSave.progress_of(HorrorSave.read_save())
	if not disk.is_empty() and progression != null:
		progression.restore(disk.get("achieved", []), bool(disk.get("act4", false)))
		_rollback_event_state(disk)
		ammo_count = int(disk.get("ammo", 0))
		shotgun_ammo = int(disk.get("shotgun_ammo", 0))
		has_pistol = bool(disk.get("has_pistol", false))
		has_shotgun = bool(disk.get("has_shotgun", false))
		_sync_weapon_state()
		var dp: Array = disk.get("pos", [])
		if dp.size() == 3 and player != null and is_instance_valid(player):
			player.global_position = Vector3(float(dp[0]), float(dp[1]), float(dp[2]))
		current_room = ""
		last_subtitle = "信号噪点吞没了你——你回到了存档点。"
		_push_subtitle_label()
		print("[CHANNELZERO] caught -> disk checkpoint ", String(disk.get("room", "")))
		return
	if checkpoint.is_empty() or progression == null:
		return
	progression.restore(checkpoint.get("achieved", []), false)
	_rollback_event_state(checkpoint)
	ammo_count = int(checkpoint.get("ammo", 0))
	shotgun_ammo = int(checkpoint.get("shotgun_ammo", 0))
	has_pistol = bool(checkpoint.get("has_pistol", false))
	has_shotgun = bool(checkpoint.get("has_shotgun", false))
	_sync_weapon_state()  # 回滚的是账，真枪跟着账一起退回快照状态（M2.5 对齐口径）
	if player != null and is_instance_valid(player):
		player.global_position = checkpoint["pos"]
	current_room = ""
	last_subtitle = "信号噪点吞没了你——你回到了存档点。"
	_push_subtitle_label()
	print("[CHANNELZERO] caught -> checkpoint ", String(checkpoint.get("room", "")))


# ============================================================
#  静态人影（M3，spawn_shadow 实体化第一例）：事件窗内存在的 HorrorFigure。
#  生命周期三类：
#  - "guest"：演播厅嘉宾椅人影，直播事件生、母带被取走（ev_c2_mother）后散；
#  - "room_exit"：人台/绿幕/录音棚类，玩家离开该房间即散；
#  - "final"：楼顶定格与 carry 结局的演播厅座位，不自动散（结局代码管理）。
# ============================================================

func _spawn_shadow_figure(action: Dictionary) -> void:
	var room := String(action.get("room", ""))
	var variant := String(action.get("variant", ""))
	if variant == "guest_chair":
		_spawn_figure("guest_chair", room, "seated", "guest")
	elif variant == "mannequin":
		_mannequin_count += 1
		_spawn_figure("mannequin_%d" % _mannequin_count, room, "standing", "room_exit")
	else:
		_spawn_figure("shadow_" + room, room, "standing", "room_exit")
	print("[CHANNELZERO] spawn_shadow figure: ", room, " variant=", variant)


func _prop_global_pos(prop_id: String) -> Vector3:
	var state: Dictionary = Builder.state(self)
	var level: Object = state.get("level", null)
	if level == null or level.get("props_builder") == null:
		return Vector3.INF
	var node: Variant = level.props_builder.by_id.get(prop_id, null)
	if node != null and node is Node3D:
		return (node as Node3D).global_position
	return Vector3.INF


## 人影落位：优先锚在真实摆件旁（主播台/人台/卫星天线），没有摆件锚的
## 房间用房间中心偏移 + 导航吸附（别站在家具里，M1 会议桌教训）。
func _figure_anchor(room: String, key: String) -> Vector3:
	var center := _room_center(room)
	match key:
		"guest_chair", "ending_guest":
			var desk := _prop_global_pos("studio.news_desk_curved1")
			if desk.is_finite() and center.is_finite():
				var dir := center - desk
				dir.y = 0.0
				return desk + dir.normalized() * 1.15 if dir.length() > 0.01 else desk
			return center
		"final_stand":
			var dish := _prop_global_pos("roof.satellite_dish1")
			if dish.is_finite() and center.is_finite():
				var dir2 := center - dish
				dir2.y = 0.0
				return dish + dir2.normalized() * 2.0 if dir2.length() > 0.01 else dish
			return center
		_:
			if key.begins_with("mannequin"):
				var doll := _prop_global_pos("wardrobe.mannequin1")
				if doll.is_finite():
					var side := 0.85 if key == "mannequin_1" else -0.75
					return doll + Vector3(side, 0.0, 0.35)
			if center.is_finite():
				return _nav_snap(center + Vector3(1.2, 0.0, 0.8))
			return center


func _spawn_figure(key: String, room: String, variant: String, lifetime: String) -> void:
	if _figures.has(key):
		return
	var fig := HorrorFigure.new(variant)
	fig.name = "Figure_" + key
	add_child(fig)
	var pos := _figure_anchor(room, key)
	if pos.is_finite():
		fig.global_position = pos
		var center := _room_center(room)
		if center.is_finite():
			var look := Vector3(center.x, pos.y, center.z)
			if look.distance_to(pos) > 0.05:
				fig.look_at(look, Vector3.UP)
	_figures[key] = {"node": fig, "room": room, "lifetime": lifetime}


func _despawn_figure(key: String) -> void:
	if not _figures.has(key):
		return
	var node: Node = _figures[key]["node"]
	_figures.erase(key)
	if is_instance_valid(node):
		node.queue_free()


func figure_present(key: String) -> bool:
	return _figures.has(key)


func figure_count() -> int:
	return _figures.size()


func _update_figures() -> void:
	if _figures.is_empty():
		return
	var dead: Array = []
	for key in _figures.keys():
		var row: Dictionary = _figures[key]
		match String(row.get("lifetime", "")):
			"guest":
				if director != null and director.has_fired("ev_c2_mother"):
					dead.append(key)
			"room_exit":
				if current_room != "" and current_room != String(row.get("room", "")):
					dead.append(key)
	for key in dead:
		_despawn_figure(key)


# ============================================================
#  化妆间镜面（M3）：mirror_round_lit 摆件的网格在事件窗内整体换成静电
#  人影材质（M4 起贴图带人形剪影，见 HorrorStalker._mirror_texture），
#  计时到点恢复原材质。
#  与灯板同法：override 拉起/清零，不动摆件本体材质。
# ============================================================

func _setup_mirrors() -> void:
	_mirror_mat = StandardMaterial3D.new()
	# M4：镜面贴图换带人形剪影的版本（销 M3「整面噪点无人形轮廓」留账）。
	_mirror_mat.albedo_texture = HorrorStalker._mirror_texture()
	_mirror_mat.emission_enabled = true
	_mirror_mat.emission = Color(0.75, 0.8, 0.85)
	_mirror_mat.emission_texture = _mirror_mat.albedo_texture
	_mirror_mat.emission_energy_multiplier = 0.8  # 1.4 首拍实测整面过曝成白块，压回噪点可读档
	# 假镜面（M5 表现力轮⑤）：贴脸 quad 常驻高反射玻璃面（金属 1.0/粗糙 0.05，
	# 吃房间 ReflectionProbe 的环境反射——Godot 无内置 SSR，探针是黑暗场景里
	# 最像镜子的便宜做法）；镜面人影事件换 _mirror_mat，散场换回玻璃。
	_mirror_glass_mat = StandardMaterial3D.new()
	_mirror_glass_mat.albedo_color = Color(0.045, 0.055, 0.065)
	_mirror_glass_mat.metallic = 1.0
	_mirror_glass_mat.roughness = 0.05
	var state: Dictionary = Builder.state(self)
	var level: Object = state.get("level", null)
	if level == null or level.get("props_builder") == null or level.get("props_data") == null:
		return
	var by_id: Dictionary = level.props_builder.by_id
	for rec in level.props_data.get("props", []):
		if not (rec is Dictionary) or String(rec.get("kind", "")) != "mirror_round_lit":
			continue
		var node: Node = by_id.get(String(rec.get("id", "")), null)
		if node != null:
			_collect_mirror_meshes(node)
			_build_mirror_quad(node as Node3D)
	# 化妆间反射探针（UPDATE_ONCE 静态捕捉一次）：镜面玻璃的反射源。
	var probe := ReflectionProbe.new()
	probe.size = Vector3(11.5, 3.2, 8.0)
	probe.position = Vector3(15.5, 8.3, 8.75)
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(probe)


## 镜面覆盖四边形（M4 审图后加）：摆件网格是图集 UV，自有贴图只采样
## 到一角、剪影落不进可见区（实拍证伪了纯换材质路线）。改在镜面
## 正前方 1.2cm 挂一张全 UV 的 quad 承载剪影贴图（英雄屏卡同法），
## 朝向取「朝向楼层平面中心」的一侧（镜面必朝房间）。事件窗内与
## 原网格 override 同步显隐，窗外隐藏、原样恢复。
func _build_mirror_quad(prop: Node3D) -> void:
	if prop == null:
		return
	var visual: MeshInstance3D = null
	for child in prop.get_children():
		if child is MeshInstance3D and child.mesh != null:
			visual = child
			break
	if visual == null:
		return
	var aabb := visual.get_aabb()
	var quad := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(aabb.size.x * 0.94, aabb.size.y * 0.94)
	quad.mesh = qm
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var center := aabb.get_center()
	var half_depth := aabb.size.z * 0.5 + 0.012
	var plan_center := Vector3(19.0, center.y, 12.0)
	var fwd_pos: Vector3 = prop.to_global(center + Vector3(0, 0, half_depth))
	var back_pos: Vector3 = prop.to_global(center + Vector3(0, 0, -half_depth))
	var face_sign := 1.0
	var local_center := center + Vector3(0, 0, half_depth)
	if back_pos.distance_to(plan_center) < fwd_pos.distance_to(plan_center):
		face_sign = -1.0
		local_center = center + Vector3(0, 0, -half_depth)
	quad.position = local_center
	if face_sign < 0.0:
		quad.rotation.y = PI
	quad.material_override = _mirror_glass_mat
	quad.visible = true
	prop.add_child(quad)
	_mirror_quads.append(quad)


func _collect_mirror_meshes(node: Node) -> void:
	if node is MeshInstance3D and node.mesh != null:
		_mirror_meshes.append({"mi": node, "surfaces": node.mesh.get_surface_count()})
	for child in node.get_children():
		_collect_mirror_meshes(child)


func mirror_mesh_count() -> int:
	return _mirror_meshes.size()


func show_mirror_figure() -> void:
	for row in _mirror_meshes:
		var mi: MeshInstance3D = row["mi"]
		if not is_instance_valid(mi):
			continue
		for s in int(row["surfaces"]):
			mi.set_surface_override_material(s, _mirror_mat)
	for quad in _mirror_quads:
		if is_instance_valid(quad):
			quad.material_override = _mirror_mat
			quad.visible = true
	mirror_figure_on = true
	_mirror_timer = 2.5


func _restore_mirrors() -> void:
	for row in _mirror_meshes:
		var mi: MeshInstance3D = row["mi"]
		if not is_instance_valid(mi):
			continue
		for s in int(row["surfaces"]):
			mi.set_surface_override_material(s, null)
	for quad in _mirror_quads:
		if is_instance_valid(quad):
			quad.material_override = _mirror_glass_mat
			quad.visible = true
	mirror_figure_on = false
