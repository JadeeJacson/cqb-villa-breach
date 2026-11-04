extends Node3D
## 《零号频道》可运行入口：装配电视台（只建图，不刷敌人/人质/物证），
## 接上进程（HorrorProgression）/屏幕（HorrorScreens）/导演（HorrorDirector）三件套，
## 按玩家所在房间驱动 enter_room 事件。玩法真值在数据与三件套里，本脚本只做场景接线。
const Builder = preload("res://scripts/world/site/tv_station_mission_builder.gd")
const DATA_PATH := "res://data/horror/channel_zero.json"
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

var _chapter_order: Array = []
var _save_rooms: Array = []
var _lighting_lock: bool = false
var _figures: Dictionary = {}
var _mannequin_count: int = 0
var _mirror_meshes: Array = []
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
var _prompt_label: Label
var _subtitle_label: Label
var _caught_rect: ColorRect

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
	_setup_ui()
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
	level_ready = true
	print("[CHANNELZERO] level ready, entry=", player.position)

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
## docs/CHANNEL-ZERO-M2.md 主线协调节）：四类槽位全禁用（切枪被拒、持枪不开火、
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
	if player == null or not is_instance_valid(player):
		return
	flashlight_on = player.flashlight_on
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
	update_hero_cards()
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
	if _subtitle_label != null:
		_subtitle_label.text = text
	print("[CHANNELZERO] ", text)


func _on_director_action(action: Dictionary, _event_id: String) -> void:
	match String(action.get("type", "")):
		"subtitle":
			_show_subtitle(String(action.get("text", "")))
		"lighting":
			apply_lighting_state(String(action.get("state", "normal")))
		"sound":
			print("[CHANNELZERO] sound: ", String(action.get("id", "")))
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
	if stalker != null:
		var tiers: Dictionary = (_data.get("meta", {}) as Dictionary).get("stalker_cooldown_sec", {})
		var floor_sec := -1.0
		for k in tiers.keys():
			var v := float(tiers[k])
			if floor_sec < 0.0 or v < floor_sec:
				floor_sec = v
		if floor_sec > 0.0:
			stalker.cooldown_sec = floor_sec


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
#  英雄屏预告卡（M2 第一版）：定位到真实摆件（演播厅 led_wall_curved /
#  导播间 monitor_wall）朝向房间中心放一块程序化屏面；有本层 pending 预告时
#  切「预告卡」态（红调自发光 + 目标房名 Label3D），否则待机。
#  真第二相机渲染只做记录不做实现（性能账见结账），本版是状态卡。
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
		var label := Label3D.new()
		label.text = "零号频道"
		label.font_size = 128
		label.pixel_size = 0.0022  # 字高 ≈0.28m：6 字预告文案收进 2.2m 卡面（首拍实测过大已修）
		label.modulate = Color(0.9, 0.95, 1.0)
		label.position = Vector3(0, 0, 0.03)
		card.add_child(label)
		card.set_meta("card_state", "idle")
		_hero_cards[screen_id] = {"node": card, "mat": mat, "label": label, "room": room}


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
		if target != "":
			node.set_meta("card_state", "herald")
			mat.emission = Color(1.0, 0.3, 0.15)
			mat.emission_energy_multiplier = 1.6
			label.text = "预告 ▶ " + String(_room_labels.get(target, target))
			label.modulate = Color(1.0, 0.75, 0.6)
		else:
			node.set_meta("card_state", "idle")
			mat.emission = Color(0.25, 0.45, 0.8)
			mat.emission_energy_multiplier = 0.7
			label.text = "零号频道"
			label.modulate = Color(0.9, 0.95, 1.0)


# ============================================================
#  UI（M2 最小）：字幕条 + 交互提示 + 抓获静电全屏占位。全部代码建，不动主线 HUD。
# ============================================================

func _setup_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HorrorUI"
	add_child(layer)
	_caught_rect = ColorRect.new()
	_caught_rect.color = Color(0.8, 0.85, 0.9, 0.0)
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
	layer.add_child(_subtitle_label)
	_prompt_label = Label.new()
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.anchor_left = 0.25
	_prompt_label.anchor_right = 0.75
	_prompt_label.anchor_top = 0.78
	_prompt_label.anchor_bottom = 0.84
	_prompt_label.add_theme_font_size_override("font_size", 18)
	_prompt_label.visible = false
	layer.add_child(_prompt_label)


func _process(delta: float) -> void:
	if caught_overlay_alpha > 0.0:
		caught_overlay_alpha = maxf(0.0, caught_overlay_alpha - delta * 1.2)
		if _caught_rect != null:
			_caught_rect.color.a = caught_overlay_alpha
	if _mirror_timer > 0.0:
		_mirror_timer -= delta
		if _mirror_timer <= 0.0:
			_restore_mirrors()


func _unhandled_input(event: InputEvent) -> void:
	if not level_ready:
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
	else:
		var verb := "拿取" if String(_aimed_now.get("kind", "")) == "pickup" else "互动"
		prompt_text = "[F] %s · %s" % [verb, String(_aimed_now.get("label", ""))]
	prompt_visible = prompt_text != ""
	if _prompt_label != null:
		_prompt_label.text = prompt_text
		_prompt_label.visible = prompt_visible


func activate_interactable(row: Dictionary) -> void:
	var id := String(row.get("id", ""))
	if id == "" or _consumed_interact.has(id):
		return
	_consumed_interact[id] = true
	_aimed_now = {}
	prompt_text = ""
	prompt_visible = false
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


func apply_caught() -> void:
	caught_count += 1
	caught_overlay_alpha = 0.95
	if _caught_rect != null:
		_caught_rect.color.a = caught_overlay_alpha
	if stalker != null:
		stalker.reset_to_dormant()
	# 回滚源（M3）：最近落盘快照优先——它就是玩家最后站过的存档点。
	var disk := HorrorSave.progress_of(HorrorSave.read_save())
	if not disk.is_empty() and progression != null:
		progression.restore(disk.get("achieved", []), bool(disk.get("act4", false)))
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
		if _subtitle_label != null:
			_subtitle_label.text = last_subtitle
		print("[CHANNELZERO] caught -> disk checkpoint ", String(disk.get("room", "")))
		return
	if checkpoint.is_empty() or progression == null:
		return
	progression.restore(checkpoint.get("achieved", []), false)
	ammo_count = int(checkpoint.get("ammo", 0))
	shotgun_ammo = int(checkpoint.get("shotgun_ammo", 0))
	has_pistol = bool(checkpoint.get("has_pistol", false))
	has_shotgun = bool(checkpoint.get("has_shotgun", false))
	_sync_weapon_state()  # 回滚的是账，真枪跟着账一起退回快照状态（M2.5 对齐口径）
	if player != null and is_instance_valid(player):
		player.global_position = checkpoint["pos"]
	current_room = ""
	last_subtitle = "信号噪点吞没了你——你回到了存档点。"
	if _subtitle_label != null:
		_subtitle_label.text = last_subtitle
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
#  人影材质（「延迟人影」占位实现，工单口径），计时到点恢复原材质。
#  与灯板同法：override 拉起/清零，不动摆件本体材质。
# ============================================================

func _setup_mirrors() -> void:
	_mirror_mat = StandardMaterial3D.new()
	_mirror_mat.albedo_texture = HorrorStalker._face_texture()
	_mirror_mat.emission_enabled = true
	_mirror_mat.emission = Color(0.75, 0.8, 0.85)
	_mirror_mat.emission_texture = _mirror_mat.albedo_texture
	_mirror_mat.emission_energy_multiplier = 0.8  # 1.4 首拍实测整面过曝成白块，压回噪点可读档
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
	mirror_figure_on = true
	_mirror_timer = 2.5


func _restore_mirrors() -> void:
	for row in _mirror_meshes:
		var mi: MeshInstance3D = row["mi"]
		if not is_instance_valid(mi):
			continue
		for s in int(row["surfaces"]):
			mi.set_surface_override_material(s, null)
	mirror_figure_on = false
